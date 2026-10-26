# =============================================================================
# 11_extract_predictor_reliability.R
# -----------------------------------------------------------------------------
# PURPOSE
# Estimate the internal-consistency reliability of the three baseline cognitive
# predictors, and write results/_predictor_reliability.csv.
#
# WHY
# The manuscript reports the reliability of its OUTCOME (the by-participant
# attainment and learning rate) but not of its PREDICTORS, while simultaneously
# citing Hedge, Powell and Sumner (2018, https://doi.org/10.3758/s13428-017-0935-1)
# on the low reliability of difference scores. Two of the three predictors --
# Stroop interference and ASRT learning -- ARE difference scores. An
# individual-differences claim is bounded by the reliability of both sides of the
# association, so reporting one and not the other is an asymmetry a reviewer will
# notice, and it leaves the reader unable to judge how much attenuation a null
# predictor effect might reflect.
#
# METHOD
# Permutation-based split-half: repeatedly split each participant's trials into two
# halves, recompute the index on each half, correlate the halves across
# participants, and apply the Spearman-Brown prophecy formula to project the
# correlation back to full test length. Averaging over many random splits avoids
# the arbitrariness of a single odd/even split (Parsons, Kruijt & Fox, 2019,
# https://doi.org/10.1177/2515245919879695).
#
# The preprocessing here MIRRORS 01_extract_cognitive_indices.R exactly: the same
# file de-duplication, the same reaction-time bounds, the same minimum-observation
# rules and the same within-cell 3-SD trim. The Stroop's trials are not mirrored but
# taken from 01's les_p2_stroop_trials(), which carries the practice rule and the
# task-performance screen (since 17 October 2026). Mirroring is
# a risk, because the two could silently drift apart, so the script SELF-VALIDATES: it
# first recomputes each index on the FULL trial set and checks that it covers the same
# participants as the indices file 01 wrote (data_derived/cognitive_indices<tag>.rds,
# with <tag> as under OUTPUT) and reproduces every one of their values. If either check
# fails, the split-half numbers would be computed on a different trial set or sample from
# the modelled indices, so the script stops rather than emitting a misleading
# reliability.
#
# SCOPE
# Reliability is estimated at the baseline session (Session 1, LES_P2_COG_SESSIONS[1]),
# whose values enter the predictor models. Digit span is a sum of correct responses, so
# its split-half is a conventional internal consistency; the two difference scores are
# the cases the Hedge et al. argument is about. The sample is every enrolled participant
# with a finite index, the participant excluded for a protocol deviation included: the
# deviation concerns the training sessions, not the baseline battery, and the manuscript's
# table note defines n that way.
#
# OUTPUT
#   paper_2_plasticity/results/_predictor_reliability<tag>.csv: one row per predictor,
#   with the session, the Stroop scoring policy of the run (stroop_scoring: test_only or
#   with_practice; stroop_screen: screened or unscreened), the number
#   of participants with a finite full-set index (n_participants), the split-half
#   correlation averaged over the random splits (r_half), its Spearman-Brown corrected
#   value (reliability_sb), the number of splits that entered that average (n_splits)
#   and the seed the splits were drawn under (seed). <tag> is les_p2_stroop_tag():
#   "_stroop_withpractice" under LES_P2_STROOP_KEEP_PRACTICE=1 and "_stroop_noscreen"
#   under LES_P2_STROOP_NO_SCREEN=1. A session other than the baseline appends
#   "_s<session>", so neither can overwrite the table the manuscript reads.
#
# USAGE
#   Rscript --vanilla paper_2_plasticity/scripts/11_extract_predictor_reliability.R
# It reads raw data, so on the cluster it runs through hpc/11_predictor_reliability.slurm,
# after 01.
#
# Env knobs
#   LES_REL_SPLITS   number of random split-halves drawn (default below, 500)
#   LES_REL_SEED     seed of the splits, fixed so the reported reliabilities are
#                    reproducible (default below; the value used is written to `seed`)
#   LES_P2_STROOP_KEEP_PRACTICE=1
#                    score the Stroop with its practice rows, as 01 does under the same
#                    switch: reads cognitive_indices_stroop_withpractice.rds and writes
#                    _predictor_reliability_stroop_withpractice.csv
#   LES_P2_STROOP_NO_SCREEN=1
#                    score the Stroop without its task-performance screen, over correct
#                    and incorrect trials, as 01 does under the same switch: reads
#                    cognitive_indices_stroop_noscreen.rds and writes
#                    _predictor_reliability_stroop_noscreen.csv
# =============================================================================

suppressPackageStartupMessages({
  library(here)
  source(here::here("_shared", "R", "00_paths.R"))
  source(here::here("_shared", "R", "03_data_manifest.R"))
  source(here::here("paper_2_plasticity", "scripts", "01_extract_cognitive_indices.R"))
  library(dplyr); library(tidyr)
})

LES_REL_SPLITS <- as.integer(Sys.getenv("LES_REL_SPLITS", unset = "500"))
LES_REL_SEED   <- as.integer(Sys.getenv("LES_REL_SEED",   unset = "20260724"))
# A split whose two halves leave fewer participants than this with both half-indices is
# skipped. A correlation over 10 pairs already has a Fisher-z standard error of 0.38, so
# fewer would add noise, not information, to the average; with about 60 participants per
# index and halves stratified within participant, the floor only catches a degenerate
# split and is not expected to bind.
LES_REL_MIN_PAIRS <- 10

# Spearman-Brown correction for a half-length test; undefined at r = -1, so NA there.
.sb <- function(r) if (is.finite(r) && r > -1) (2 * r) / (1 + r) else NA_real_

# --- Index recomputation on an arbitrary subset of trials ---------------------
# Each takes the ALREADY-TRIMMED trial frame produced below and a logical vector
# selecting the trials to use, and returns one value per participant
# (participant_home_ID, v), v being NA where the subset leaves a contrast undefined.
.idx_digit_span <- function(d, keep) {
  d[keep, ] |> group_by(participant_home_ID) |>
    summarise(v = sum(Correct, na.rm = TRUE), .groups = "drop")
}
.idx_stroop <- function(d, keep) {
  d[keep, ] |> group_by(participant_home_ID, Congruency) |>
    summarise(m = mean(rt, na.rm = TRUE), .groups = "drop") |>
    pivot_wider(names_from = Congruency, values_from = m) |>
    mutate(v = incongruent - congruent) |> select(participant_home_ID, v)
}
.idx_asrt <- function(d, keep) {
  d[keep, ] |> group_by(participant_home_ID, triplet_type) |>
    summarise(m = mean(cumulative_RT, na.rm = TRUE), .groups = "drop") |>
    pivot_wider(names_from = triplet_type, values_from = m) |>
    mutate(v = L - H) |> select(participant_home_ID, v)
}

# --- Trimmed trial frames, mirroring 01_extract_cognitive_indices.R ------------
# Each takes a session number, reads that session's exports with 01's reader and returns
# the trial frame 01 summarises into the index (the columns its .idx_* function needs),
# or NULL when the session has no export for the task. The steps follow 01's
# les_p2_digit_span(), les_p2_stroop() and les_p2_asrt() line for line.
.trials_digit_span <- function(session) {
  raw <- .les_read_bind(.les_p2_files(session, LES_P2_COG_TASKS$digit_span$pattern),
                        LES_P2_COG_TASKS$digit_span$pattern, response_as_char = TRUE)
  if (is.null(raw)) return(NULL)
  raw <- raw |> rename(participant_home_ID = `Participant Public ID`,
                       Zone.Type = `Zone Type`) |>
    filter(Zone.Type == "response_text_entry") |> distinct()
  names(raw) <- make.names(names(raw), unique = TRUE)
  raw |> filter(!is.na(participant_home_ID), participant_home_ID != "") |>
    select(participant_home_ID, Correct)
}

# The Stroop's trials come from 01's own builder, les_p2_stroop_trials(), so that its screen
# (incongruent accuracy against the ink colour, correct trials only) and both switches
# apply here exactly as there. The two other tasks are still mirrored line by line.
.trials_stroop <- function(session) {
  les_p2_stroop_trials(.les_p2_files(session, LES_P2_COG_TASKS$stroop$pattern))
}
.trials_asrt <- function(session) {
  raw <- .les_read_bind(.les_p2_files(session, LES_P2_COG_TASKS$asrt$pattern),
                        LES_P2_COG_TASKS$asrt$pattern)
  if (is.null(raw)) return(NULL)
  raw <- raw |>
    rename(participant_home_ID = `Participant Public ID`, pattern_or_random = p_or_r) |>
    mutate(pattern_or_random = case_when(pattern_or_random == "P" ~ "pattern_ASRT",
                                         pattern_or_random == "R" ~ "random_ASRT",
                                         TRUE ~ NA_character_),
           across(c(cumulative_RT, trial_number), as.numeric)) |>
    filter(triplet_type %in% c("H", "L")) |>
    drop_na(participant_home_ID, pattern_or_random, block, triplet_type, cumulative_RT) |>
    distinct()
  raw |>
    filter(cumulative_RT >= LES_P2_RT_MIN, cumulative_RT <= LES_P2_RT_MAX) |>
    group_by(participant_home_ID) |> filter(n() >= LES_P2_MIN_OBS_ASRT) |> ungroup() |>
    group_by(participant_home_ID, pattern_or_random, block, triplet_type) |>
    group_modify(~ { m <- mean(.x$cumulative_RT, na.rm = TRUE)
                     s <- sd(.x$cumulative_RT, na.rm = TRUE)
                     .x |> filter(cumulative_RT > (m - LES_P2_SD_CUTOFF * s),
                                  cumulative_RT < (m + LES_P2_SD_CUTOFF * s)) }) |> ungroup() |>
    filter(!is.na(participant_home_ID), participant_home_ID != "") |>
    select(participant_home_ID, cumulative_RT, triplet_type)
}

# --- Permutation split-half ---------------------------------------------------
# Splits are stratified within participant (and, for the difference scores, within
# the condition being contrasted), so each half contains both conditions and the
# half-indices are computable.
#   d            trimmed trial frame from a .trials_* function
#   idx_fun      the matching .idx_* function
#   strata_cols  character vector of columns to stratify on besides participant_home_ID
#   n_splits     number of random splits to draw
# Re-seeds with LES_REL_SEED, so every index is split from the same RNG state. Returns
# c(r_half, r_sb, n_used): the mean split-half correlation over the splits that met
# LES_REL_MIN_PAIRS, its Spearman-Brown value, and how many splits that was. Warns when
# fewer than n_splits qualified.
.split_half <- function(d, idx_fun, strata_cols, n_splits = LES_REL_SPLITS) {
  set.seed(LES_REL_SEED)
  strata <- interaction(d[, c("participant_home_ID", strata_cols), drop = FALSE], drop = TRUE)
  rs <- vapply(seq_len(n_splits), function(i) {
    keep <- unsplit(lapply(split(seq_len(nrow(d)), strata), function(ix) {
      n <- length(ix); s <- rep(FALSE, n); s[sample.int(n, floor(n / 2))] <- TRUE; s
    }), strata)
    a <- idx_fun(d,  keep); b <- idx_fun(d, !keep)
    m <- merge(a, b, by = "participant_home_ID")
    m <- m[is.finite(m$v.x) & is.finite(m$v.y), ]
    if (nrow(m) < LES_REL_MIN_PAIRS) return(NA_real_)
    suppressWarnings(stats::cor(m$v.x, m$v.y))
  }, numeric(1))
  rs <- rs[is.finite(rs)]
  if (length(rs) < n_splits)
    warning(sprintf("[reliability] only %d of %d splits gave a correlation over >= %d participants",
                    length(rs), n_splits, LES_REL_MIN_PAIRS))
  if (!length(rs)) return(c(r_half = NA_real_, r_sb = NA_real_, n_used = 0))
  c(r_half = mean(rs), r_sb = .sb(mean(rs)), n_used = length(rs))
}

# Split-half reliability of the three cognitive indices at one session.
#   session  cognitive session number; the default is the baseline, LES_P2_COG_SESSIONS[1]
# Reads participant_key_csv(), the session's Gorilla exports and
# paper2_derived("cognitive_indices<stroop tag>.rds"). Writes
# paper2_results("_predictor_reliability<stroop tag><_s<session> unless baseline>.csv")
# and returns the table invisibly. Stops if the indices file holds a participant twice for
# the session, or if, for any index, the full-set recomputation covers different
# participants from the indices file or differs from any of its values by more than 1e-6.
les_predictor_reliability <- function(session = LES_P2_COG_SESSIONS[1]) {
  shipped <- readRDS(paper2_derived(paste0("cognitive_indices", les_p2_stroop_tag(), ".rds"))) |>
    filter(session == !!session)
  dup <- unique(shipped$participant_home_ID[duplicated(shipped$participant_home_ID)])
  if (length(dup))
    stop("[reliability] the indices file holds more than one Session-", session,
         " row for ", paste(dup, collapse = ", "))

  # Only enrolled participants enter the reliability estimates. The raw Gorilla
  # exports include records from individuals who completed the online battery but
  # never enrolled; 01 keeps a public ID only when the participant key gives it a lab ID,
  # and the trial-level mirror applies the same rule, or n would exceed the enrolled
  # sample.
  key <- suppressWarnings(readr::read_csv(participant_key_csv(), show_col_types = FALSE,
                                          progress = FALSE))
  key_ids <- unique(key$participant_home_ID[!is.na(key$participant_home_ID) &
                                              !is.na(key$participant_lab_ID)])

  specs <- list(
    list(name = "digit_span",          trials = .trials_digit_span, idx = .idx_digit_span,
         strata = character(0)),
    list(name = "stroop_interference", trials = .trials_stroop,     idx = .idx_stroop,
         strata = "Congruency"),
    list(name = "asrt_learning",       trials = .trials_asrt,       idx = .idx_asrt,
         strata = "triplet_type"))

  out <- lapply(specs, function(s) {
    d <- s$trials(session)
    if (!is.null(d)) d <- d[d$participant_home_ID %in% key_ids, , drop = FALSE]
    if (is.null(d) || !nrow(d)) {
      warning("No trials recovered for ", s$name); return(NULL)
    }
    # SELF-VALIDATION: the full-set recomputation must cover the participants the shipped
    # index covers and reproduce every value, or the split-half would describe a different
    # sample or trial set from the modelled one. The participant check comes first,
    # because the value comparison below can only see participants present in both.
    full <- s$idx(d, rep(TRUE, nrow(d)))
    ids_mirror  <- full$participant_home_ID[is.finite(full$v)]
    ids_shipped <- shipped$participant_home_ID[is.finite(shipped[[s$name]])]
    if (!setequal(ids_mirror, ids_shipped))
      stop(sprintf(paste0("[reliability] mirror of %s and the shipped index cover different ",
                          "participants (only in the mirror: %s; only in the shipped index: %s). ",
                          "Refusing to report a split-half computed on a different sample."),
                   s$name, paste(setdiff(ids_mirror, ids_shipped), collapse = ", "),
                   paste(setdiff(ids_shipped, ids_mirror), collapse = ", ")))
    cmp  <- merge(full, shipped[, c("participant_home_ID", s$name)],
                  by = "participant_home_ID")
    names(cmp)[names(cmp) == s$name] <- "shipped"
    cmp <- cmp[is.finite(cmp$v) & is.finite(cmp$shipped), ]
    max_dev <- if (nrow(cmp)) max(abs(cmp$v - cmp$shipped)) else Inf
    if (!nrow(cmp) || max_dev > 1e-6)
      stop(sprintf(paste0("[reliability] mirror of %s does not reproduce the shipped index ",
                          "(n compared = %d, max deviation = %s). Refusing to report a ",
                          "split-half computed on a different trial set."),
                   s$name, nrow(cmp), format(max_dev)))
    message(sprintf("[reliability] %-20s mirror reproduces shipped index for %d participants",
                    s$name, nrow(cmp)))

    r <- .split_half(d, s$idx, s$strata)
    data.frame(predictor = s$name, session = session,
               stroop_scoring = if (les_p2_stroop_keep_practice()) "with_practice" else "test_only",
               stroop_screen = if (les_p2_stroop_no_screen()) "unscreened" else "screened",
               n_participants = length(ids_mirror),
               r_half = unname(r["r_half"]), reliability_sb = unname(r["r_sb"]),
               n_splits = as.integer(r["n_used"]), seed = LES_REL_SEED,
               stringsAsFactors = FALSE)
  })

  res <- do.call(rbind, Filter(Negate(is.null), out))
  sess_tag <- if (identical(as.numeric(session), as.numeric(LES_P2_COG_SESSIONS[1]))) {
    ""
  } else {
    paste0("_s", session)
  }
  f <- paper2_results(paste0("_predictor_reliability", les_p2_stroop_tag(), sess_tag, ".csv"))
  les_assert_readonly_data(f)
  utils::write.csv(res, f, row.names = FALSE)
  message("[reliability] wrote ", nrow(res), " row(s) to ", f)
  invisible(res)
}

if (sys.nframe() == 0L) les_predictor_reliability()
