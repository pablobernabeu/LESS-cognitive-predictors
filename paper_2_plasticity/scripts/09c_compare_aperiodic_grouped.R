# =============================================================================
# 09c_compare_aperiodic_grouped.R
# -----------------------------------------------------------------------------
# Raw band power vs. aperiodic Part A reference model, compared by
# PARTICIPANT-GROUPED K-fold cross-validation on the common sample.
#
# WHY THIS EXISTS: the estimand, not the arithmetic
# -------------------------------------------------
# 09b already makes the comparison *valid*, by refitting the raw-band model on the
# aperiodic model's participants so both are scored on identical observations. What it
# cannot fix is that its criterion is PSIS-LOO, which leaves out one TRIAL at a time.
#
# The two models differ only in six resting-state predictors, and every one of those is
# constant within a participant (09b joins them on by participant and asserts it). Holding
# out a single trial therefore leaves the participant's other trials (about 660 each in the
# pooled common sample) in the
# training set, and those carry that participant's resting-state values exactly. The
# held-out trial's neural predictors are effectively already known, so the comparison is
# close to blind to the thing under test: it would return a near-zero difference for
# informative and uninformative neural predictors alike. The measured differences behave
# accordingly: under one nat in each stratum, over about 29,000 pooled and 14,000
# gender-agreement trials (results/_aperiodic_loo_compare.csv). That is a precise answer to
# the wrong question.
#
# Leaving out a whole PARTICIPANT removes their resting-state values from training
# altogether, so the model must predict that participant's learning trajectory from
# neural characteristics it has never seen. That is the quantity the manuscript's claim
# is about, and it is what grouped CV estimates (Roberts et al., 2017,
# doi:10.1111/ecog.02881, on dependence structure in CV; Vehtari, Gelman & Gabry, 2017,
# doi:10.1007/s11222-016-9696-4, for elpd and its standard error).
#
# WHY NOT REUSE THE PROJPRED cvfits
# ----------------------------------
# 08_projpred_selection.R already caches K genuine participant-grouped refits per
# reference model (<model>_cvfits.rds). They cannot be used for THIS comparison: the raw
# and aperiodic reference models are fit to different samples (see
# results/_pooled_fit_metadata.csv), which is the whole reason 09b exists, so their
# cvfits rest on different rows and on different fold assignments. A comparison needs both
# models refit on the SAME rows under the SAME folds, which is what this script does.
#
# WHAT IT COSTS
# -------------
# K refits per model, 2 models per stratum, so K = 10 over two strata is 40 refits.
# brms::kfold() runs them one after another within a model, each with its four chains
# concurrent. Measured on HTC 8826758 (16-17 September 2026): about 52 min per refit for
# the pooled raw-band model and 42 min for the pooled aperiodic one, 12 and 9 min for the
# gender-only pair, 19 h 10 min in all. The walltime sized from these is in the header of
# hpc/09c_compare_grouped.slurm.
#
# REPRODUCIBILITY
# ---------------
# Each model's refits are seeded explicitly: the Stan sampler of every fold gets
# seed = LES_SEED, as les_brm() gives the reported fits, and the global RNG is set to
# LES_SEED immediately before kfold(), because kfold() derives each fold's random stream
# from it (future.seed = TRUE) and log_lik() draws the held-out participants' new levels
# from that stream (sample_new_levels = "gaussian"). Before October 2026 neither was set,
# so the refits' seeds depended on what had consumed the RNG first, including whether the
# other model's kfold had been read from cache. With reduce_sum threading, Stan's results
# are reproducible only for the same thread count and build, so the seed fixes the run
# for a given environment, not across machines.
#
# RELATION TO THE OTHER TWO SCRIPTS
# ----------------------------------
#   09  -- superseded, invalid (different samples). Do not run.
#   09b -- valid but leave-one-TRIAL-out. Still reported; this script complements it.
#   09c -- this one: leave-participants-out. Writes a SEPARATE artefact so neither
#          overwrites the other and the manuscript can report both criteria.
#
# Outputs (under paper2_results()):
#   _aperiodic_kfold_compare.csv   one row per stratum:
#     elpd_diff_aperiodic_minus_raw, se_diff, preferred_model, k, n_obs, n_participants,
#     and seed, the seed of the refits (absent from files written before October 2026,
#     whose refits were unseeded).
#     Each run rewrites it from the strata that run completes, so a partial run leaves
#     only those rows, and the manuscript then prints its pending sentence.
#   _kfold_<model>.rds             the cached kfold of one model (see kf_cached below),
#                                  for <raw_id>_commonsample and <aper_id> in each stratum.
#
# Submit AFTER 09b has cached the common-sample raw refits:
#   sbatch --clusters=htc --account=educ-intract paper_2_plasticity/hpc/09c_compare_grouped.slurm
# (Standard QoS only -- never --qos=priority.)
#
# The driver runs only under `if (sys.nframe() == 0L)`, so sourcing this file defines
# compare_grouped() and starts nothing.
# =============================================================================

suppressPackageStartupMessages({
  source(here::here("_shared", "R", "00_paths.R"))
  source(here::here("_shared", "R", "01_bayesian_settings.R"))
  source(here::here("_shared", "R", "02_diagnostics.R"))       # les_check_convergence()
  source(here::here("_shared", "R", "06_helpers.R"))           # les_participant_folds()
  source(here::here("paper_2_plasticity", "scripts", "_config.R"))
  library(brms)
  library(dplyr)
})

if (!requireNamespace("digest", quietly = TRUE)) {
  stop("[grouped-cv] package 'digest' (pinned in renv.lock) is not installed; restore the ",
       "pinned environment with _shared/hpc/00_restore_environment.slurm.", call. = FALSE)
}

# Folds over participants. Default 10, matching LES_PROJPRED_NFOLDS so the grouped
# criterion here and the grouped search in 08 partition at the same granularity.
LES_KFOLD_GROUPED_K <- as.integer(Sys.getenv("LES_KFOLD_GROUPED_K", unset = "10"))

# The fold builder is les_participant_folds() from _shared/R/06_helpers.R, the same
# function 08_projpred_selection.R uses: every row of a participant gets the same fold,
# and participants are dealt round-robin over a seeded shuffle so folds differ by at most
# one participant. The two scripts therefore build folds by the same algorithm. Their
# partitions differ because their samples differ (see WHY NOT REUSE THE PROJPRED cvfits
# above).

# Identity of a fitted model: a hash of its posterior draws, the same key 08 stamps its
# cvfits with. Any refit changes it; re-saving the same fit (09b attaches loo to the
# aperiodic fit's file, moving its mtime) does not.
#   fit  a brmsfit
# Returns a character scalar.
.les_fit_id <- function(fit) digest::digest(as.matrix(fit), algo = "xxhash64")

# Raw-band vs aperiodic comparison within one stratum by participant-grouped K-fold CV.
#   stratum  "pooled" or "gender", copied into the output row
#   raw_id   the raw-band reference model id; its common-sample refit from 09b,
#            <raw_id>_commonsample, is the model compared
#   aper_id  the matching aperiodic reference model id
# Returns a one-row data frame (the columns of _aperiodic_kfold_compare.csv), or NULL with
# a message when either fit is missing. Reads and writes the two kfold caches (kf_cached
# below). Sets the global RNG (les_participant_folds() and kf_cached() both seed it), and
# expects options(mc.cores) to be set by the caller (.run() does).
compare_grouped <- function(stratum, raw_id, aper_id) {
  raw_common_cache <- paper2_results(paste0(raw_id, "_commonsample"))
  aper_cache       <- paper2_results(aper_id)
  if (!file.exists(paste0(raw_common_cache, ".rds"))) {
    message("[grouped-cv] ", stratum, ": no common-sample raw refit -- run 09b first. Skipping.")
    return(NULL)
  }
  if (!file.exists(paste0(aper_cache, ".rds"))) {
    message("[grouped-cv] ", stratum, ": aperiodic fit missing -- skipping.")
    return(NULL)
  }
  fit_raw  <- brms::brm(file = raw_common_cache)
  fit_aper <- brms::brm(file = aper_cache)

  # 09b built the common frame from fit_aper$data, preserving its row order, and fit the
  # raw model to exactly that. Both models therefore hold the same rows in the same order,
  # which is what lets one fold vector serve both and what makes elpd_diff pointwise
  # meaningful. Assert it rather than trust it: a silent mismatch here would produce a
  # number that looks fine and means nothing.
  stopifnot(nrow(fit_raw$data) == nrow(fit_aper$data))
  stopifnot(identical(as.character(fit_raw$data$participant_lab_ID),
                      as.character(fit_aper$data$participant_lab_ID)))

  fd <- les_participant_folds(fit_aper$data, LES_KFOLD_GROUPED_K)
  message(sprintf("[grouped-cv] %s: K = %d over %d participants, %d rows",
                  stratum, fd$k, fd$n_participants, nrow(fit_aper$data)))

  # kfold() refits the model K times, each time holding out one fold of PARTICIPANTS.
  # The result is cached, because a model's kfold costs up to about nine hours and the
  # first attempts at this comparison were killed by the scheduler: an interrupted run
  # resumes at the model boundary. The cache, _kfold_<tag>.rds, holds
  #   list(kf, folds, fit_id, seed, diagnostics)
  # kf is the kfold object with its fits dropped; folds the fold vector; fit_id the
  # .les_fit_id() of the model refitted; seed the seed of the refits; diagnostics one
  # les_check_convergence() row per fold refit. It is reused only when folds, fit_id and
  # seed all match the current run, so neither a changed fold assignment nor a refitted
  # model (the gap the folds-only check of August 2026 left) nor a change of seed can be
  # reused silently. A cache written before October 2026 has no fit_id and is recomputed.
  # The refits' convergence was invisible before: kfold() fits them through update() under
  # suppressWarnings() with refresh = 0, so nothing reached the log. The fits are now kept
  # just long enough to check each against the gate the reported models pass, then
  # dropped, so the cache stays small.
  #   fit  the brmsfit to refit (the common-sample raw refit or the aperiodic reference)
  #   tag  the model id used in the cache name and the messages
  # Returns the kfold object. Writes _kfold_<tag>.rds. Sets the global RNG to LES_SEED
  # before kfold() and puts the previous state back on exit.
  kf_cached <- function(fit, tag) {
    f      <- paper2_results(paste0("_kfold_", tag, ".rds"))
    fit_id <- .les_fit_id(fit)
    if (file.exists(f)) {
      ck <- try(readRDS(f), silent = TRUE)
      if (!inherits(ck, "try-error") && identical(ck$folds, fd$folds) &&
          identical(ck$fit_id, fit_id) && identical(ck$seed, LES_SEED)) {
        message("[grouped-cv] ", tag, ": resumed from cached kfold")
        return(ck$kf)
      }
      message("[grouped-cv] ", tag, ": cached kfold ignored (folds, model or seed differ, ",
              "or written before the cache recorded them); recomputing")
    }
    old_seed <- if (exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE))
      get(".Random.seed", envir = .GlobalEnv, inherits = FALSE) else NULL
    on.exit(if (!is.null(old_seed))
      assign(".Random.seed", old_seed, envir = .GlobalEnv), add = TRUE)
    set.seed(LES_SEED)
    kf <- brms::kfold(fit, folds = fd$folds, save_fits = TRUE, seed = LES_SEED)
    diag <- do.call(rbind, lapply(seq_len(nrow(kf$fits)), function(i) {
      cbind(fold = i, les_check_convergence(kf$fits[[i, "fit"]],
                                            label = paste0(tag, "_fold", i)))
    }))
    kf$fits <- NULL; kf$data <- NULL; kf$data2 <- NULL
    message(sprintf(paste0("[grouped-cv] %s: %d of %d fold refits pass the convergence gate ",
                           "(max R-hat %.4f, min bulk ESS %.0f, min tail ESS %.0f, ",
                           "%d divergent)"),
                    tag, sum(diag$passed %in% TRUE), nrow(diag), max(diag$max_rhat),
                    min(diag$min_ess_bulk), min(diag$min_ess_tail),
                    as.integer(sum(diag$n_divergent))))
    if (!all(diag$passed %in% TRUE))
      warning("[grouped-cv] ", tag, ": ", sum(!diag$passed %in% TRUE), " fold refit(s) fail ",
              "(or could not be checked against) the convergence gate; see the diagnostics ",
              "in ", basename(f), ".", call. = FALSE)
    les_assert_readonly_data(f)
    saveRDS(list(kf = kf, folds = fd$folds, fit_id = fit_id, seed = LES_SEED,
                 diagnostics = diag), f)
    kf
  }
  kf_raw  <- kf_cached(fit_raw,  paste0(raw_id, "_commonsample"))
  kf_aper <- kf_cached(fit_aper, aper_id)

  cmp <- loo::loo_compare(list(raw = kf_raw, aperiodic = kf_aper))
  rn <- rownames(cmp)
  raw_row <- cmp[rn == "raw", , drop = FALSE]
  ap_row  <- cmp[rn == "aperiodic", , drop = FALSE]
  # loo_compare zeroes the better row, so the other row's own elpd_diff is the contrast.
  elpd_diff <- ap_row[, "elpd_diff"] - raw_row[, "elpd_diff"]
  se_naive  <- max(raw_row[, "se_diff"], ap_row[, "se_diff"])

  # --- Participant-clustered standard error -----------------------------------
  # loo_compare's SE treats the pointwise differences as independent. Under grouped CV they
  # are not: each participant contributes several hundred trials that share that participant's neural
  # predictors, their random intercept and their random slope, so the effective sample size
  # is the number of participants, not the number of trials. The naive SE is therefore
  # optimistic, by roughly the square root of the design effect, and reporting the raw ratio
  # would overstate the evidence.
  #
  # Summing the pointwise differences within participant and taking the SE across those
  # totals is the standard cluster-robust correction: the point estimate is unchanged (the
  # sums are identical), while the uncertainty is estimated from the participants, the
  # units that are actually independent. Reported alongside the naive SE rather than instead of it, so the
  # discrepancy is visible.
  # .pw() returns the pointwise elpd column of a kfold object, one value per trial in row
  # order, and stops if kfold() returned no elpd column.
  .pw <- function(kf) {
    m <- kf$pointwise
    j <- grep("^elpd", colnames(m))[1]
    if (is.na(j)) stop("[grouped-cv] no elpd column in kfold pointwise output.")
    m[, j]
  }
  d_i <- .pw(kf_aper) - .pw(kf_raw)
  pid <- as.character(fit_aper$data$participant_lab_ID)
  stopifnot(length(d_i) == length(pid))
  d_p <- tapply(d_i, pid, sum)
  n_p <- length(d_p)
  se_clustered <- sqrt(n_p) * stats::sd(d_p)
  # Point estimate from the pointwise route must equal loo_compare's, up to rounding.
  stopifnot(abs(sum(d_p) - elpd_diff) < 1e-6)

  preferred <- if (abs(elpd_diff) > 2 * se_clustered) {
    if (elpd_diff > 0) "aperiodic" else "raw"
  } else {
    "neither clearly preferred (|elpd_diff| <= 2*clustered SE)"
  }

  # The ratio of the two SEs is the SE inflation from clustering, about the square root of
  # the design effect (a variance ratio), so it is labelled as an SE ratio here.
  message(sprintf(paste0("[grouped-cv] %s: elpd_diff(aperiodic-raw) = %.2f",
                         " | clustered SE %.2f (naive %.2f, SE inflation %.1fx) -> %s"),
                  stratum, elpd_diff, se_clustered, se_naive,
                  se_clustered / se_naive, preferred))
  data.frame(
    stratum = stratum, raw_model = paste0(raw_id, "_commonsample"),
    aperiodic_model = aper_id, criterion = "participant-grouped K-fold",
    k = fd$k, n_obs = nrow(fit_aper$data), n_participants = fd$n_participants,
    elpd_diff_aperiodic_minus_raw = elpd_diff,
    se_diff = se_clustered, se_naive_independent = se_naive,
    se_inflation_from_clustering = se_clustered / se_naive,
    preferred_model = preferred, seed = LES_SEED, stringsAsFactors = FALSE
  )
}

# Entry point: compare both strata by participant-grouped K-fold CV.
# Takes no arguments and returns NULL invisibly. Writes _aperiodic_kfold_compare.csv after
# each stratum, rebuilt from the rows of this run only, and the kfold caches.
.run <- function() {
  # Run the four chains of each refit CONCURRENTLY. les_brm() sets cores = LES_CHAINS for
  # the original fits, but brms::kfold() refits through update(), whose default is
  # cores = getOption("mc.cores", 1) -- so without this the chains run one after another
  # and every refit costs four times what it should. On the first attempt the pooled
  # stratum alone consumed a 6-hour allocation. With 8 CPUs and 2 threads per chain, 4
  # chains x 2 threads exactly fills the request. Set here, not at top level, so sourcing
  # the file leaves the session's options alone.
  old <- options(mc.cores = LES_CHAINS)
  on.exit(options(old), add = TRUE)

  out <- paper2_results("_aperiodic_kfold_compare.csv")

  # Write after EACH stratum as it finishes. The first attempt hit its walltime part-way
  # through and lost everything, because the only write came after both strata had
  # finished. Each stratum is a complete, independently meaningful row, so there is no
  # reason to make the second one's failure destroy the first one's result. Each write
  # holds this run's rows only: a run that stops after the pooled stratum leaves a file
  # without the gender row, even if an earlier run had written one, and the manuscript
  # then prints its pending sentence until a complete run replaces it.
  STRATA <- list(
    list(stratum = "pooled", raw = LES_P2_MODELS[["predictive"]],
         aper = LES_P2_MODELS[["predictive_aperiodic"]]),
    list(stratum = "gender", raw = LES_P2_MODELS[["predictive_gender"]],
         aper = LES_P2_MODELS[["predictive_aperiodic_gender"]])
  )

  res <- NULL
  for (s in STRATA) {
    row <- compare_grouped(s$stratum, s$raw, s$aper)
    if (is.null(row)) next
    res <- dplyr::bind_rows(res, row)
    les_assert_readonly_data(out)
    utils::write.csv(res, out, row.names = FALSE)
    message("[grouped-cv] wrote ", basename(out), " (", nrow(res), " row(s) so far)")
  }

  if (!is.null(res) && nrow(res)) {
    print(res)
  } else {
    message("[grouped-cv] nothing to write -- no strata compared.")
  }
  invisible(NULL)
}

if (sys.nframe() == 0L) .run()
