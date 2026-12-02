# =============================================================================
# 06b_recover_provenance.R  --  Recover the fit-time environment record for Paper 2
# =============================================================================
#
# WHAT THIS IS FOR
# ----------------
# results/_provenance.csv is written by 04_fit_brms_predictors.R at fit time, through
# les_write_provenance() in _shared/R/04_provenance.R, and the manuscript injects its
# version fields inline. This script was written for Part A fits produced before that
# mechanism existed (commit 4d4a5a0, 25 July 2026): it recovers the record from what the
# fitted objects themselves carry, so that the manuscript could report the environment
# that produced them. It was run once for that purpose, on 6 September 2026.
#
# THAT PREMISE NO LONGER HOLDS. The reported Part A models were refitted after the mechanism
# existed, and the run that sampled them wrote results/_provenance.csv at fit time (its
# recorded_utc column and models_sampled row say when and which, and it has no record_source row). Running this script now would replace an authentic
# fit-time record with a recovered one, and the manuscript, which reads record_source,
# would then state that the reported models were fitted before the mechanism existed,
# which is false. The script therefore stops unless LES_FORCE_RECOVER=1 is set, and even
# then warns about any fit written after the mechanism was in place.
#
# If a later stage-04 variant run or stage 09 overwrites the reported record (they write
# it whenever they sample, unless LES_PROVENANCE_SKIP=1 is set), restore the fit-time
# record kept in version control (git show HEAD:paper_2_plasticity/results/_provenance.csv,
# or the copy on the store made right after the reference run) instead of rebuilding it
# here.
#
# WHERE EACH VERSION COMES FROM
# -----------------------------
#   * brms stamps every brmsfit with the versions of brms, rstan, StanHeaders, cmdstanr
#     and CmdStan in force when the object was created (the $version element). Those are
#     fit-time values by construction and are taken from the fits.
#   * The R version is read from the serialisation header of each fitted object's .rds
#     file, which records the R version that wrote it.
#   * projpred, loo, posterior and bayesplot leave no stamp in a brmsfit. Their versions
#     are read from the project library the job runs under, which is the pinned library
#     the fits were produced from (renv.lock), and each such row is marked as read from
#     the library.
# Every row carries a `source` column saying which of the three it is, and a
# `record_source` row says the file was recovered. The manuscript reads that row and
# describes the record accordingly. A run of script 04 that samples overwrites this file
# with a record written at fit time, which is the intended end state.
#
# The script reads the fitted objects and writes one CSV. It refits nothing and changes
# no other artefact. Opt-in: nothing in the pipeline calls it.
#
# USAGE (HPC), only for fits that predate the provenance mechanism
#   sbatch --clusters=htc --account=educ-intract --export=ALL,LES_FORCE_RECOVER=1 \
#          paper_2_plasticity/hpc/06b_recover_provenance.slurm
# =============================================================================

suppressPackageStartupMessages({
  source(here::here("_shared", "R", "00_paths.R"))
  source(here::here("_shared", "R", "04_provenance.R"))   # LES_PROVENANCE_PKGS
  source(here::here("paper_2_plasticity", "scripts", "_config.R"))
})

# The fits whose environment the manuscript reports: the Part A reference models and
# their gender-only and aperiodic variants, in LES_P2_MODELS.
.les_prov_models <- unname(LES_P2_MODELS[c("predictive", "predictive_gender",
                                           "predictive_aperiodic",
                                           "predictive_aperiodic_gender")])

# R version stamped in an .rds serialisation header. The header is "X\n" followed by
# three big-endian integers: the serialisation format, the writing R version and the
# minimal reading R version, each packed as major * 65536 + minor * 256 + patch.
# Returns NA_character_ when the file does not start with that "X\n" header.
.les_rds_r_version <- function(path) {
  con <- gzfile(path, "rb")
  on.exit(close(con))
  magic <- readBin(con, "raw", n = 2L)
  if (!identical(rawToChar(magic), "X\n")) return(NA_character_)
  ints <- readBin(con, "integer", n = 3L, size = 4L, endian = "big")
  v <- ints[2]
  sprintf("%d.%d.%d", v %/% 65536L, (v %/% 256L) %% 256L, v %% 256L)
}

# brms's own version stamp, as component/version rows. The element names differ across
# brms releases (stanHeaders/StanHeaders, cmdstan/CmdStan), so they are normalised here to
# the component names les_write_provenance() uses. Returns NULL when the fit carries no
# $version.
.les_fit_version_rows <- function(fit) {
  v <- fit$version
  if (is.null(v)) return(NULL)
  nm_map <- c(brms = "brms", rstan = "rstan", stanheaders = "StanHeaders",
              cmdstanr = "cmdstanr", cmdstan = "CmdStan")
  rows <- lapply(names(v), function(n) {
    comp <- nm_map[tolower(n)]
    if (is.na(comp)) return(NULL)
    data.frame(component = unname(comp), version = as.character(v[[n]]),
               stringsAsFactors = FALSE)
  })
  do.call(rbind, Filter(Negate(is.null), rows))
}

# When the provenance mechanism was committed (4d4a5a0, 2026-07-25 17:21:12 +0100). A fit
# written after it could have carried a fit-time record of its own.
.LES_PROVENANCE_MECHANISM_UTC <- as.POSIXct("2026-07-25 16:21:12", tz = "UTC")

# Recover results/_provenance.csv from the fitted objects.
#   models  character vector of model ids, defaulting to .les_prov_models
#   force   logical, TRUE to run at all; defaults to LES_FORCE_RECOVER=1
# Stops unless `force` is TRUE, because the reported fits now carry a fit-time record (see
# the header). Fits that are absent are skipped. Stops if none of the fits exists, or if
# the fits disagree on any stamped version or on the R version, and warns when a fit's file
# is newer than the provenance mechanism, since a file copy can reset that time and so it
# is advisory only. Reads the global LES_SEED, which the driver below sources from
# 01_bayesian_settings.R. Overwrites results/_provenance.csv and returns the written
# data.frame invisibly.
les_recover_provenance <- function(models = .les_prov_models,
                                   force = identical(Sys.getenv("LES_FORCE_RECOVER"), "1")) {
  if (!isTRUE(force)) {
    stop("[provenance] not run: the reported Part A fits were refitted after the provenance ",
         "mechanism existed (see the recorded_utc column of results/_provenance.csv), and ",
         "results/_provenance.csv is their fit-time record. A recovered record would make the manuscript say they predate the ",
         "mechanism. To restore an overwritten record, check out the committed file; set ",
         "LES_FORCE_RECOVER=1 only for fits that genuinely predate the mechanism.",
         call. = FALSE)
  }
  # One call per model: the path helper creates directories on demand and takes a
  # single path, so it is not vectorised.
  paths <- vapply(models, function(m) paper2_results(paste0(m, ".rds")), character(1))
  have  <- file.exists(paths)
  if (!any(have)) stop("[provenance] none of the fitted objects is present: ",
                       paste(basename(paths), collapse = ", "))
  paths <- paths[have]; models <- models[have]
  late <- file.mtime(paths) > .LES_PROVENANCE_MECHANISM_UTC
  if (any(late)) {
    warning("[provenance] written after the provenance mechanism existed, so a fit-time ",
            "record may exist for: ", paste(basename(paths[late]), collapse = ", "),
            ". The recovered record will say these fits predate it.", call. = FALSE)
  }

  stamps <- list(); r_vers <- character(0); mtimes <- character(0)
  for (i in seq_along(paths)) {
    message("[provenance] reading ", basename(paths[i]))
    r_vers[i] <- .les_rds_r_version(paths[i])
    mtimes[i] <- format(file.info(paths[i])$mtime, tz = "UTC", usetz = TRUE)
    fit <- readRDS(paths[i])
    stamps[[models[i]]] <- .les_fit_version_rows(fit)
    rm(fit); invisible(gc())
  }

  # The fits must agree with one another on every stamped version, or the record would
  # describe an environment none of them came from. Disagreement stops the run so it can
  # be looked at, which is preferable to a silently averaged record.
  st <- do.call(rbind, Map(function(m, d) { d$model <- m; d }, names(stamps), stamps))
  agg <- aggregate(version ~ component, data = st,
                   FUN = function(x) paste(sort(unique(x)), collapse = " | "))
  bad <- agg[grepl(" | ", agg$version, fixed = TRUE), , drop = FALSE]
  if (nrow(bad)) stop("[provenance] the fitted objects disagree on: ",
                      paste(sprintf("%s = %s", bad$component, bad$version), collapse = "; "))
  r_agree <- unique(r_vers[!is.na(r_vers)])
  if (length(r_agree) > 1) stop("[provenance] the fitted objects were written by ",
                                "different R versions: ", paste(r_agree, collapse = ", "))

  from_fits <- data.frame(component = c("R", agg$component),
                          version   = c(if (length(r_agree)) r_agree else NA_character_,
                                        agg$version),
                          source    = "fitted object", stringsAsFactors = FALSE)
  from_fits <- from_fits[!is.na(from_fits$version), , drop = FALSE]

  # Packages that leave no stamp: read from the pinned project library the job runs under.
  unstamped <- setdiff(LES_PROVENANCE_PKGS, from_fits$component)
  from_lib <- do.call(rbind, lapply(unstamped, function(p) {
    v <- tryCatch(as.character(utils::packageVersion(p)), error = function(e) NA_character_)
    if (is.na(v)) NULL else data.frame(component = p, version = v,
                                       source = "project library", stringsAsFactors = FALSE)
  }))

  meta <- data.frame(
    component = c("platform", "seed:LES_SEED", "record_source", "fits_written_utc",
                  "fits_recorded"),
    version   = c(R.version$platform, as.character(LES_SEED),
                  "recovered from the fitted objects; see 06b_recover_provenance.R",
                  paste(range(mtimes), collapse = " to "),
                  paste(models, collapse = "; ")),
    source    = c("job environment", "shared settings", "this script", "file system",
                  "this script"),
    stringsAsFactors = FALSE)

  out <- rbind(from_fits, from_lib, meta)
  out$recorded_utc <- format(Sys.time(), tz = "UTC", usetz = TRUE)
  f <- paper2_results("_provenance.csv")
  if (exists("les_assert_readonly_data")) les_assert_readonly_data(f)
  utils::write.csv(out, f, row.names = FALSE)
  message("[provenance] wrote ", nrow(out), " rows to ", f)
  invisible(out)
}

if (sys.nframe() == 0L) {
  suppressPackageStartupMessages(source(here::here("_shared", "R", "01_bayesian_settings.R")))  # LES_SEED
  les_recover_provenance()
}
