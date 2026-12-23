# =============================================================================
# paper_2_plasticity/scripts/_config.R
# Analysis grid & constants for Paper 2
#   "Cognitive and Resting-State EEG Predictors of Multilingual Learning"
# =============================================================================
#
# Paper 2 relates baseline executive-function, statistical-learning and resting-state
# EEG measures to artificial-language learning (Part A) and tests pre/post change in
# cognition, Sessions 1 vs 5 (Part B). Resting-state EEG exists for Session 2 only, so
# no neural pre/post is estimated.
# This file is the single source of truth for the indices, sessions and naming the
# pipeline shares; it is kept separate from the numbered extraction/fitting scripts.
# =============================================================================

if (!exists("data_path"))            source(here::here("_shared", "R", "00_paths.R"))
if (!exists("cognitive_ef_path"))    source(here::here("_shared", "R", "03_data_manifest.R"))

# --- Sessions (reuse the shared single-source-of-truth from the data manifest) --
# Cognitive pre/post = S1 vs S5. Resting-state EEG was recorded at S2 only, and
# LES_P2_NEURAL_SESSIONS = c(2, 6) names the pair a neural pre/post would use. In practice
# it acts as the S2 session filter in scripts 03, 04, 07 and 10, and the S2-vs-S6 models in
# 05 exit at the two-session guard (see LES_NEURAL_PREPOST in _shared/R/03_data_manifest.R).
LES_P2_COG_SESSIONS    <- LES_COG_PREPOST       # c(1, 5)
LES_P2_NEURAL_SESSIONS <- LES_NEURAL_PREPOST    # c(2, 6), S6 not recorded

# --- Executive-function / statistical-learning tasks -------------------------
# Each task's raw Gorilla exports live in cognitive_ef_path("Session <n>"); the
# file-name glob matches BOTH the per-participant ("<home ID> Stroop.csv") and the
# batch ("Stroop 1.csv") exports. Files are read NON-recursively so the duplicate
# "Mini English/" subfolder under Session 1 is ignored, and rows are de-duplicated
# (some participants, e.g. lab ID 20, appear in both a named and a numbered export).
LES_P2_COG_TASKS <- list(
  stroop     = list(pattern = "Stroop",               index = "stroop_interference"),
  digit_span = list(pattern = "digit span",           index = "digit_span"),
  asrt       = list(pattern = "serial reaction time", index = "asrt_learning")
)
# The three index names, in task order, named by task key. Scripts that need a different
# order (digit span first as a reference level or a reporting order) index this vector by
# key, so a renamed index changes in one place.
LES_P2_COG_INDICES <- vapply(LES_P2_COG_TASKS, function(t) t$index, character(1))
# The cognitive predictors as Part A names them, "z_" plus each task key, in the order the
# fitted formula lists them: digit span, Stroop, ASRT. That order fixes the columns of the
# design matrix and with them the generated Stan code, on which les_brm()'s
# file_refit = "on_change" cache keys, so it is spelled out here rather than taken from
# LES_P2_COG_TASKS. The check keeps the two sets equal.
LES_P2_COG_PREDICTORS <- paste0("z_", c("digit_span", "stroop", "asrt"))
stopifnot(setequal(sub("^z_", "", LES_P2_COG_PREDICTORS), names(LES_P2_COG_TASKS)))

# --- Trimming policy (carried over verbatim from the validated legacy
#     data/importation and preprocessing/preprocess *.R scripts) ----------------
LES_P2_RT_MIN          <- 50      # ms
LES_P2_RT_MAX          <- 5000    # ms
LES_P2_SD_CUTOFF       <- 3       # within-cell SD trim (Berger & Kiefer style; 3 SD)
LES_P2_MIN_OBS_STROOP  <- 50      # min retained trials per participant (Stroop)
LES_P2_MIN_OBS_ASRT    <- 100     # min retained trials per participant (ASRT)

# --- Design trial counts per participant and session ---------------------------
# From session_materials/README.md: 24 forward plus 24 backward digit-span trials, and 50
# congruent plus 50 incongruent Stroop test trials. 01 stops when an export holds more
# than these for one participant, which only a duplicated export can produce, and which
# would inflate the digit-span sum without any other symptom.
LES_P2_DS_TRIALS          <- 48
LES_P2_STROOP_TEST_TRIALS <- 100

# --- Stroop scoring: test block only, with an opt-in for the superseded index ----
# The Gorilla export records the Stroop practice block in the same response zone as the
# test block. 01 drops the practice rows (see the note above .les_drop_practice() there),
# and LES_P2_STROOP_KEEP_PRACTICE=1 restores the superseded with-practice index under a
# "_stroop_withpractice" tag. Only 01 and 11 honour the switch; 02 and 05 read the
# untagged indices and write the reported artefacts, so they refuse to run while it is
# set (les_p2_refuse_stroop_variant below).
les_p2_stroop_keep_practice <- function() {
  identical(Sys.getenv("LES_P2_STROOP_KEEP_PRACTICE"), "1")
}

# --- Stroop scoring: the task-performance screen, decided 17 October 2026 --------
# The task is to name the ink colour. Seven sessions did not do it: four Session-1
# participants responded to the word, and three sessions had low accuracy on both trial
# types (ISSUES.md G10-01). 01 therefore scores each response against the ink colour read
# from the stimulus name, excludes a session whose accuracy on incongruent trials is below
# LES_P2_STROOP_MIN_ACC, and averages reaction times over correct trials only. The
# threshold sits in the gap of the observed distribution: the screened sessions score .04
# to .54, and every other session .78 or above. LES_P2_STROOP_NO_SCREEN=1 restores the
# superseded index, all trials and no screen, under a "_stroop_noscreen" tag. Like the
# practice switch it is scoped to 01 and 11, and 02 and 05 refuse to run under it.
LES_P2_STROOP_MIN_ACC <- 0.70
LES_P2_STROOP_COLOURS <- c("red", "green", "blue", "yellow")
les_p2_stroop_no_screen <- function() {
  identical(Sys.getenv("LES_P2_STROOP_NO_SCREEN"), "1")
}
# File-name tag of the Stroop scoring: "" by default, "_stroop_withpractice" and
# "_stroop_noscreen" under the two switches, in that order when both are set.
les_p2_stroop_tag <- function() {
  paste0(if (les_p2_stroop_keep_practice()) "_stroop_withpractice" else "",
         if (les_p2_stroop_no_screen()) "_stroop_noscreen" else "")
}
# Which rows of a Stroop export are practice rows: those flagged Practice = 1, or whose
# `display` names a practice screen. A column the export lacks marks nothing, so callers
# check first that at least one of the two is present (as .les_drop_practice() in 01 does).
#   raw  data.frame of Stroop export rows
# Returns a logical vector, one element per row of `raw`.
les_p2_stroop_is_practice <- function(raw) {
  prac <- rep(FALSE, nrow(raw))
  if ("Practice" %in% names(raw)) prac <- prac | raw$Practice %in% c(1, "1", TRUE, "TRUE")
  if ("display" %in% names(raw))  prac <- prac | grepl("practice", raw$display, ignore.case = TRUE)
  prac
}
# Stop a stage that reads the untagged cognitive indices while the with-practice switch is
# set, because it would write the reported, untagged artefacts from whichever index file is
# in the store.
#   stage  character scalar naming the stage in the message
# Returns invisible NULL when the switch is unset.
les_p2_refuse_stroop_variant <- function(stage) {
  if (les_p2_stroop_keep_practice()) {
    stop("[", stage, "] LES_P2_STROOP_KEEP_PRACTICE=1 is set, but this stage reads the ",
         "untagged cognitive_indices.rds and writes untagged artefacts. The with-practice ",
         "variant is scoped to 01 and 11; unset the variable to run this stage.", call. = FALSE)
  }
  if (les_p2_stroop_no_screen()) {
    stop("[", stage, "] LES_P2_STROOP_NO_SCREEN=1 is set, but this stage reads the ",
         "untagged cognitive_indices.rds and writes untagged artefacts. The unscreened ",
         "variant is scoped to 01 and 11; unset the variable to run this stage.", call. = FALSE)
  }
  invisible(NULL)
}

# --- Index orientation (for prior signs and interpretation) ------------------
# stroop_interference = mean RT(incongruent) - mean RT(congruent)
#                       [higher = worse inhibition]
# digit_span          = sum of correct forward+backward trials
#                       [higher = better WM]
# asrt_learning       = mean RT(low-prob) - mean RT(high-prob)
#                       [higher = more statistical learning]

# --- Model identifiers the manuscript references -----------------------------
# Part A is a JOINT multilevel model of the judgement-accuracy trajectory (NOT a derived
# slope; see README.md, Part A). It is fit on the pooled 3-property data and, as a companion
# model, restricted to gender agreement, the property sampled at every judgement session, so
# that the predictor pattern can be read on an outcome free of the cumulative design. Its
# trajectory declines across sessions and is not monotone.
LES_P2_MODELS <- c(
  # Part A: correct ~ time * (cognition + rs-EEG bands) + REs
  predictive        = "p2_predictive_trajectory",
  # Part A sensitivity: gender agreement only
  predictive_gender = "p2_predictive_trajectory_gender",
  # Part A de-confounded variant: raw band power replaced by 1/f-adjusted oscillatory
  # power + aperiodic exponent/offset (specparam; Donoghue et al. 2020), from 07.
  predictive_aperiodic        = "p2_predictive_trajectory_aperiodic",
  predictive_aperiodic_gender = "p2_predictive_trajectory_aperiodic_gender",
  # Part B: cognitive index ~ session (S1 vs S5), one model per index, suffixed "_<index>"
  cog_prepost       = "p2_cognition_prepost",
  # Part B: the three indices in one model, session * measure, digit span as reference
  cog_prepost_joint = "p2_cognition_prepost_joint",
  # INACTIVE: resting-state EEG was recorded at Session 2 only (there is no Session-6
  # resting recording; see 03_extract_resting_state_eeg.R and the manifest), so no rs-EEG
  # pre/post is estimated and neither manuscript reports one. This identifier is retained
  # only so the pipeline degrades gracefully if a Session-6 resting recording is ever added.
  eeg_prepost       = "p2_restingstate_prepost"           # (not fitted: single neural session)
)
# Fewest participants a Part B pre/post model is fitted to (05_fit_brms_prepost.R). It
# guards against fitting an empty or degenerate frame and is not a power or estimability
# criterion; every reported Part B model has more than ten times as many participants.
LES_P2_PREPOST_MIN_PARTICIPANTS <- 5L

# A model id with its variant tags appended, so the suffixes a sensitivity refit adds
# ("_iafres", "_weakprior", "_signaligned") are composed in one place. `tags` are
# concatenated in the order given; an empty vector returns the bare id.
#   key   character scalar, a name in LES_P2_MODELS (stops on an unknown key)
#   tags  character vector of suffixes, where an "" entry adds nothing
# Returns a character scalar.
les_p2_model_id <- function(key, tags = character()) {
  id <- LES_P2_MODELS[[key]]
  if (is.null(id)) stop("[paper2/_config] unknown model key: ", key)
  paste0(id, paste(tags, collapse = ""))
}
# Property for the Part A gender-only sensitivity analysis (guards against the pooled
# trajectory being an artefact of difficulty-confounded property composition).
LES_P2_SENSITIVITY_PROPERTY <- "gender_agreement"

# --- Participants excluded for a protocol deviation -----------------------------
# Participant 14 was trained in Mini-English at Session 2 and in Mini-Norwegian afterwards
# (the Spanish site's experiment file was launched in Tromso), so their learning
# trajectory belongs to neither group. The table and its full rationale live in Paper 1's
# _config.R (LES_P1_PROTOCOL_DEVIATION), which both papers read, so the two cannot
# disagree about who is excluded. The Part A trajectory inherits the exclusion from
# build_paper1_accuracy(). Every other Paper 2 input applies les_p2_drop_protocol_deviation()
# as soon as it is read, before any z-scoring, so the excluded participant also leaves the
# standardisation frames and Part B.
if (!exists("LES_P1_PROTOCOL_DEVIATION")) {
  source(here::here("paper_1_transfer", "scripts", "_config.R"))
}
les_p2_drop_protocol_deviation <- function(d) les_p1_drop_protocol_deviation(d)
# The excluded ids as one sorted, comma-separated string, recorded in each fit's record
# (les_p2_write_fit_meta below) and compared with the current value by 06_summaries.R.
les_p2_excluded_ids <- function() {
  paste(sort(unique(as.integer(LES_P1_PROTOCOL_DEVIATION$participant_lab_ID))), collapse = ",")
}

# --- The Part A trajectory file ----------------------------------------------------
# 02 writes the trial-level trajectory and 04 reads it. Under Paper 1's slow-bound switch
# (LES_P1_ACC_RT_SLOW=1, les_p1_acc_rt_slow_tag()) both use learning_trajectory_rtslow.rds,
# the judgements below 4000 ms, so the sensitivity extraction can never overwrite the
# reported trajectory.
#   tag  "" or "_rtslow"; by default the tag of the switch as set now
# Returns paper2_derived("learning_trajectory<tag>.rds").
les_p2_trajectory_rds <- function(tag = les_p1_acc_rt_slow_tag()) {
  paper2_derived(paste0("learning_trajectory", tag, ".rds"))
}

# --- Upstream inputs of each fitted model, and their content digest -------------
# The files a fit's data are built from, by model family. Part A reads the trajectory and
# the resting-state table, and the aperiodic variants and 09b's common-sample refits also
# rest on the specparam features. Part B reads the cognitive indices. The resting-state
# pre/post family (never fitted; see LES_P2_MODELS) reads the resting-state table. An id
# of no known family returns character(0).
#   model_id  character scalar, a model id with or without variant tags
# Returns a character vector of paths, which need not exist.
les_p2_fit_inputs <- function(model_id) {
  if (startsWith(model_id, LES_P2_MODELS[["predictive"]])) {
    c(les_p2_trajectory_rds(if (grepl("_rtslow", model_id)) "_rtslow" else ""),
      paper2_derived("resting_state_eeg.rds"),
      if (grepl("_aperiodic|_commonsample", model_id)) paper2_results("07_aperiodic_features.csv"))
  } else if (startsWith(model_id, LES_P2_MODELS[["cog_prepost"]])) {
    paper2_derived("cognitive_indices.rds")
  } else if (startsWith(model_id, LES_P2_MODELS[["eeg_prepost"]])) {
    paper2_derived("resting_state_eeg.rds")
  } else {
    character(0)
  }
}
# MD5 digest of each input, as one string "name=md5;name=md5" in byte order of the file
# names, with "absent" for a file that does not exist. saveRDS() writes no timestamp, so
# rewriting a file with identical content leaves its digest unchanged.
#   paths  character vector of file paths
# Returns a character scalar, NA when `paths` is empty.
les_p2_input_digest <- function(paths) {
  if (!length(paths)) return(NA_character_)
  md5 <- unname(tools::md5sum(paths))
  md5[is.na(md5)] <- "absent"
  key <- basename(paths)
  o <- order(key, method = "radix")
  paste0(key[o], "=", md5[o], collapse = ";")
}

# --- Resting-state EEG frequency bands (Hz) ----------------------------------
LES_P2_EEG_BANDS <- list(
  delta = c(1, 4), theta = c(4, 8), alpha = c(8, 13),
  beta  = c(13, 30), gamma = c(30, 45)
)
# The resting-state measures script 03 writes per recording: the five band powers, in
# band order, plus the individual alpha frequency.
LES_P2_RS_MEASURES <- c(names(LES_P2_EEG_BANDS), "iaf")
# The specparam features of 07_extract_aperiodic.R that the de-confounded Part A variant
# enters in place of raw band power, each as "z_" plus the name, in the order the fitted
# formula lists them (fixed for the reason given at LES_P2_COG_PREDICTORS).
LES_P2_APERIODIC_MEASURES <- c("aperiodic_exponent", "aperiodic_offset",
                               "theta_adj", "alpha_adj", "beta_adj", "specparam_iaf")
# Search window (Hz, inclusive) for the individual alpha frequency, shared by the argmax
# estimator in 03, the specparam peak in 07 and the resolvable-peak count in 10. It reaches
# below the 8 Hz lower edge of the alpha band; the note above les_iaf() in 03 says why.
LES_P2_IAF_SEARCH_HZ <- c(7, 13)

# --- The record of the resting-state spectral settings -----------------------------
# Steps 03, 07 and 12 each record the settings they compute with in
# results/_rseeg_settings.csv: 03 its Welch estimator and electrode set, 07 its specparam
# settings, and 12 its model of the offline low-pass and the passband it derives from it.
# Both documents print these settings from the record (rss() in ../manuscript_setup.R).
# A row is (script, setting, value, unit). A setting with several values, such as a range
# or the channel list, is one row whose value joins them with ";". Each step replaces only
# its own rows, so a rerun of one step keeps the rows of the others.
LES_P2_RSEEG_SETTINGS_COLS <- c("script", "setting", "value", "unit")

# One script's rows of the record.
#   script  character scalar, the script's file name
#   values  named list of settings, each a non-empty numeric or character vector with no
#           missing or non-finite element
#   units   named character vector with a unit ("" for none) for every name in `values`
# Returns a data.frame with the columns LES_P2_RSEEG_SETTINGS_COLS, one row per setting in
# the order of `values`. Numbers are written with 15 significant digits, so a value reads
# back as the number the script used. Stops on a setting without a unit, so that a setting
# added to a script's list cannot reach the record undocumented.
les_p2_rseeg_rows <- function(script, values, units) {
  nm <- names(values)
  if (!length(values) || is.null(nm) || any(!nzchar(nm)) || anyDuplicated(nm)) {
    stop("[rseeg-settings] ", script, ": settings must be a non-empty list with unique names",
         call. = FALSE)
  }
  if (length(miss <- setdiff(nm, names(units)))) {
    stop("[rseeg-settings] ", script, ": no unit for ", paste(miss, collapse = ", "),
         call. = FALSE)
  }
  val <- vapply(nm, function(k) {
    v <- values[[k]]
    ok <- length(v) > 0 && (is.character(v) || is.numeric(v)) && !anyNA(v) &&
      (!is.numeric(v) || all(is.finite(v)))
    if (!ok) stop("[rseeg-settings] ", script, ": setting ", k, " is empty or not finite",
                  call. = FALSE)
    if (is.numeric(v)) v <- sprintf("%.15g", as.double(v))
    paste(v, collapse = ";")
  }, character(1))
  data.frame(script = script, setting = nm, value = unname(val), unit = unname(units[nm]),
             stringsAsFactors = FALSE)
}

# Merge one script's rows into the record, replacing that script's earlier rows and
# keeping every other script's. The three steps run as separate jobs, so the read, merge
# and write happen under a lock folder (<path>.lock, whose creation is atomic), and the
# merged table is written to a temporary file that is then renamed over the record.
#   rows  data.frame from les_p2_rseeg_rows(), all of one script
#   tag   "" for the reported settings; a sensitivity run passes its file-name tag, so its
#         settings go to a copy that nothing reads (_rseeg_settings_knee.csv, for example)
#   path  the record (default paper2_results("_rseeg_settings<tag>.csv"))
#   wait  seconds to wait for the lock before stopping
# Returns the merged table invisibly, ordered by script and, within a script, as given.
# Stops, leaving the record as it was, when the lock cannot be taken in time (a lock left
# by a killed job has to be removed by hand) or when an existing record lacks the columns.
les_p2_write_rseeg_settings <- function(rows, tag = "",
                                        path = paper2_results(paste0("_rseeg_settings", tag,
                                                                     ".csv")),
                                        wait = 120) {
  if (!is.data.frame(rows) || !identical(names(rows), LES_P2_RSEEG_SETTINGS_COLS) ||
      !nrow(rows) || length(unique(rows$script)) != 1L) {
    stop("[rseeg-settings] the rows must come from les_p2_rseeg_rows() for one script",
         call. = FALSE)
  }
  les_assert_readonly_data(path)
  lock <- paste0(path, ".lock")
  t0 <- Sys.time()
  while (!dir.create(lock, showWarnings = FALSE)) {
    if (as.numeric(difftime(Sys.time(), t0, units = "secs")) > wait) {
      stop("[rseeg-settings] ", lock, " has been held for over ", wait, " s. Another step ",
           "may be writing the record. If none is, remove the folder and rerun.", call. = FALSE)
    }
    Sys.sleep(1)
  }
  on.exit(unlink(lock, recursive = TRUE), add = TRUE)
  old <- if (file.exists(path)) {
    utils::read.csv(path, colClasses = "character", na.strings = character())
  } else NULL
  if (!is.null(old) && !identical(names(old), LES_P2_RSEEG_SETTINGS_COLS)) {
    stop("[rseeg-settings] ", path, " does not have the columns ",
         paste(LES_P2_RSEEG_SETTINGS_COLS, collapse = ", "), "; it was left as it was",
         call. = FALSE)
  }
  keep <- if (is.null(old)) NULL else old[old$script != rows$script[1], , drop = FALSE]
  out <- rbind(keep, rows)
  out <- out[order(out$script, method = "radix"), , drop = FALSE]   # stable within a script
  rownames(out) <- NULL
  tmp <- tempfile(".rseeg_settings_", tmpdir = dirname(path), fileext = ".csv")
  on.exit(unlink(tmp), add = TRUE)
  utils::write.csv(out, tmp, row.names = FALSE)
  if (!file.rename(tmp, path)) stop("[rseeg-settings] could not replace ", path, call. = FALSE)
  invisible(out)
}

# How the three steps call the writer, after their own outputs are written: a failure to
# build or write the rows is a warning, so it cannot undo a finished extraction. A record
# that then misstates a setting is caught when the documents render, where
# rseeg_settings_guard() compares the record with the scripts' current settings.
#   rows   the rows, an unevaluated argument, so that an error while building them is
#          caught here too
#   tag    as for les_p2_write_rseeg_settings()
#   label  the step's log prefix
# Returns the merged table invisibly, or NULL after a warning.
les_p2_record_rseeg_settings <- function(rows, tag = "", label = "[rseeg-settings]") {
  tryCatch({
    out <- les_p2_write_rseeg_settings(rows, tag)
    message(sprintf("%s recorded in _rseeg_settings%s.csv: %s", label, tag,
                    paste(sprintf("%s = %s%s", rows$setting, rows$value,
                                  ifelse(nzchar(rows$unit), paste0(" ", rows$unit), "")),
                          collapse = " | ")))
    invisible(out)
  }, error = function(e) {
    warning(label, " the settings record was not written: ", conditionMessage(e),
            call. = FALSE)
    invisible(NULL)
  })
}

# --- Per-fit record of the analysed sample and the fitting environment --------
#
# Mirrors les_p1_write_fit_meta() in paper_1_transfer/scripts/_config.R without the
# mis-filter exclusion fields, which have no bearing on Paper 2's data, and with the
# reload handling described under fit_record below. Called by the
# fitting scripts with the data frame passed to brms, after all filtering and listwise
# deletion, so n_obs and n_participants measure the analysed sample directly. The
# environment is recorded per fit because results/_provenance.csv is written once per
# invocation and only by script 04, so a fit produced by 05, 09b or a later refit of one
# model would otherwise carry no version record of its own. Script 06 pools these
# records into results/_pooled_fit_metadata.csv.
#   dat        the data.frame passed to brms. It must contain participant_lab_ID, or
#              n_participants is recorded as 0.
#   model_id   character scalar, the tagged id the fit was cached under
#   path       destination .rds path
#   prior_set  character scalar recorded as given, defaulting to LES_PRIOR_SET(), the
#              normalised value that also chooses the cache tag
#   inputs     character scalar from les_p2_input_digest(), taken by the fitting script
#              immediately before it read its inputs. NA (the default) records that no
#              digest was taken, which is how every record written before 16 September
#              2026 reads once pooled.
#   sampled    logical scalar, FALSE when les_brm() reloaded the cached fit unchanged
#              instead of sampling (les_p2_cache_sampled() below). TRUE by default, so a
#              caller that does not track it writes the record as before.
#   fit        the brmsfit, used only when `sampled` is FALSE and no earlier record exists
#   cache      character scalar, the cache path les_brm() was given (without ".rds"), used
#              in that same case
#   dropped    character scalar naming the participants listwise deletion removed and the
#              predictors each lacked, or NA when the caller does not record it
# Two further fields let 06_summaries.R tell a current fit from a stale one. input_md5
# identifies the upstream files the fit read, so a fit left over from an earlier Stroop
# scoring or an earlier trajectory build no longer matches the files on disk.
# excluded_participants lists the protocol-deviation exclusions in force when the record
# was written. The exclusion is applied in code at read time and leaves the upstream files
# untouched, so the input digest alone cannot show whether a fit predates it.
# fit_record says where the fit-time fields (fitted_utc and the four versions) come from.
# "sampled": this run sampled the fit, and they describe this run. "reloaded": brms found
# the Stan code and data unchanged and reloaded the cached fit, so they are carried over
# from the record the sampling run wrote, and only the sample, prior and input fields are
# rewritten (brms has just confirmed that they still describe the fit). "recovered": a
# reloaded fit with no earlier record, so the versions come from the stamp brms stores in
# the fit, fitted_utc from the cache file's modification time (an upper bound, since
# brms::add_criterion(file =) in 09b rewrites the file), and r_version is NA; later
# reloads keep that mark. A re-run that only regenerates a summary therefore no longer
# dates the fit to the re-run. listwise_dropped is described under `dropped` above.
# Returns the one-row record invisibly. Side effects: runs les_assert_readonly_data(path),
# reads an existing record at `path`, overwrites `path` with saveRDS(), and calls
# cmdstanr::cmdstan_version(), recording NA when that call fails.
les_p2_write_fit_meta <- function(dat, model_id, path,
                                  prior_set = LES_PRIOR_SET(),
                                  inputs = NA_character_, sampled = TRUE, fit = NULL,
                                  cache = NULL, dropped = NA_character_) {
  .ver <- function(p) tryCatch(as.character(utils::packageVersion(p)),
                               error = function(e) NA_character_)
  rec <- data.frame(
    model            = model_id,
    n_obs            = nrow(dat),
    n_participants   = length(unique(as.character(dat$participant_lab_ID))),
    prior_set        = prior_set,
    input_md5        = inputs,
    excluded_participants = les_p2_excluded_ids(),
    listwise_dropped = dropped,
    r_version        = paste0(R.version$major, ".", R.version$minor),
    brms_version     = .ver("brms"),
    cmdstanr_version = .ver("cmdstanr"),
    cmdstan_version  = tryCatch(as.character(cmdstanr::cmdstan_version()),
                                error = function(e) NA_character_),
    fitted_utc       = format(Sys.time(), tz = "UTC", usetz = TRUE),
    fit_record       = "sampled",
    stringsAsFactors = FALSE
  )
  if (!isTRUE(sampled)) {
    fit_time <- c("r_version", "brms_version", "cmdstanr_version", "cmdstan_version",
                  "fitted_utc")
    old <- if (file.exists(path)) tryCatch(readRDS(path), error = function(e) NULL) else NULL
    if (is.data.frame(old) && nrow(old) == 1 && all(fit_time %in% names(old))) {
      for (col in fit_time) rec[[col]] <- as.character(old[[col]])
      # A record that was itself recovered stays marked so: its fields are still not
      # the sampling run's own.
      rec$fit_record <- if (identical(old$fit_record, "recovered")) "recovered" else "reloaded"
    } else {
      # brms's stamp names vary in case across releases (cmdstan/CmdStan).
      stamp <- if (is.null(fit)) NULL else fit$version
      if (!is.null(stamp)) names(stamp) <- tolower(names(stamp))
      .stamp <- function(n) if (is.null(stamp[[n]])) NA_character_ else as.character(stamp[[n]])
      cache_rds <- if (is.null(cache)) NA_character_ else paste0(cache, ".rds")
      rec$r_version        <- NA_character_
      rec$brms_version     <- .stamp("brms")
      rec$cmdstanr_version <- .stamp("cmdstanr")
      rec$cmdstan_version  <- .stamp("cmdstan")
      rec$fitted_utc <- if (!is.na(cache_rds) && file.exists(cache_rds)) {
        format(file.mtime(cache_rds), tz = "UTC", usetz = TRUE)
      } else NA_character_
      rec$fit_record <- "recovered"
    }
  }
  les_assert_readonly_data(path)   # defined by 03_data_manifest.R, sourced at the top
  saveRDS(rec, path)
  invisible(rec)
}

# --- Did les_brm() sample, or reload its cache? -----------------------------------
# les_brm() caches each fit with brms's file_refit = "on_change". When the Stan code and
# data are unchanged, brms reloads <cache>.rds and returns it without sampling and without
# rewriting the file. The cache file's modification time, taken before and after the call,
# therefore tells the two cases apart.
#   cache  character scalar, the cache path les_brm() is given (without ".rds")
# les_p2_cache_mtime() returns the POSIXct modification time of <cache>.rds, NA when the
# file is absent.
les_p2_cache_mtime <- function(cache) {
  f <- paste0(cache, ".rds")
  if (file.exists(f)) file.mtime(f) else as.POSIXct(NA)
}
# les_p2_cache_sampled() returns TRUE when the fit sampled: there was no cache before the
# call (`before` is NA), or the cache file has been rewritten since.
#   before  the les_p2_cache_mtime() value taken just before les_brm()
les_p2_cache_sampled <- function(cache, before) {
  after <- les_p2_cache_mtime(cache)
  is.na(before) || (!is.na(after) && after != before)
}

message(sprintf(paste0("[paper2/_config] cognitive sessions S%s; resting-state EEG at S%s ",
                       "only (S%s not recorded); %d EF tasks."),
                paste(LES_P2_COG_SESSIONS, collapse = "/"),
                LES_P2_NEURAL_SESSIONS[1], LES_P2_NEURAL_SESSIONS[2],
                length(LES_P2_COG_TASKS)))
