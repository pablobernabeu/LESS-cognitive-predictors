# =============================================================================
# paper_2_plasticity/scripts/10_extract_descriptives.R
# Phase 3 -- Raw-data DESCRIPTIVES for the Paper 2 manuscript.
# =============================================================================
#
# PURPOSE
# -------
# This script extracts observed, raw-data descriptives that the manuscript
# (paper_2_neuroplasticity.qmd) injects into its text and tables and uses for the
# descriptive figures (predictor distributions, correlation heatmap, resting-state PSD,
# and the observed grammaticality-judgement accuracy trajectory), independently of the
# Bayesian models.
#
# INPUTS (all read-only; produced by scripts 01-03)
#   paper_2_plasticity/data_derived/cognitive_indices.rds     (01: S1/S5 indices)
#   paper_2_plasticity/data_derived/resting_state_eeg.rds     (03: S2 band power + IAF)
#   paper_2_plasticity/data_derived/learning_trajectory.rds   (02: trial-level accuracy)
#   data/raw data/executive functions/Session 1/*.csv         (task-structure specs)
#   data/raw data/EEG/Session 2/Export/*_RS_eyes_*.{vhdr,txt} (ROI-averaged PSD)
#   the participant key (participant_key_csv())               (enrolled participants)
#
# OUTPUTS (paper2_results(); all prefixed "_" like the other results tables)
#   _cognitive_descriptives.csv
#   _predictor_descriptives.csv
#   _predictor_values.csv          long-format raw predictor values, one row per
#                                  participant x predictor, for the distribution figure
#   _predictor_correlations.csv
#   _rseeg_descriptives.csv
#   _resting_state_psd.csv
#   _accuracy_trajectory_descriptives.csv
#   _task_specs.csv
# Each write_* function below writes one of these files and returns list(path, tbl), with
# write_rseeg_descriptives() adding the peak counts (peak) and write_accuracy_trajectory()
# saying which keys the trajectory carried (has_prop, has_lang); .run() prints them.
#
# DESIGN NOTES
# ------------
# * The ROI-averaged Welch PSD (which script 03 computes then discards, keeping only
#   band integrals + IAF) is re-computed here from the SAME base-R BrainVision reader
#   and the SAME Welch estimator (2-s Hann window, 50% overlap) that 03 uses, so the
#   persisted PSD is exactly the spectrum underlying 03's band powers. 03 is not
#   modified destructively; its reader/Welch helpers are sourced without side effects.
#   The reduction to the ROI average is repeated in 03, 07 and here (ISSUES.md G12-09),
#   so write_resting_state_psd() recomputes 03's band powers and IAF from the spectra it
#   is about to write and stops if they disagree with resting_state_eeg.rds: a change to
#   one copy, or a stale 03 output, then fails here instead of reaching script 12.
# * The task specifications read the Session-1 exports through 01's reader
#   (.les_read_bind(): batch exports first, a named export only for a participant the
#   batch lacks, then distinct()) and keep enrolled participants only, so they describe
#   the participant set the cognitive indices are computed on.
# * "Predictors" here are the baseline (Session 1 cognitive; Session 2 = the only
#   resting session, eyes-closed) Part-A predictors; eyes-closed is the analysed
#   resting condition (alpha suppressed eyes-open), matching 03/04 and the Methods.
#
# USAGE
#   Rscript --vanilla paper_2_plasticity/scripts/10_extract_descriptives.R
# It reads raw data, so it runs where the data tree is: on the cluster through
# hpc/10_descriptives.slurm, which runs 12_extract_gamma_attenuation.R after it.
# =============================================================================

suppressPackageStartupMessages({
  source(here::here("_shared", "R", "00_paths.R"))
  source(here::here("_shared", "R", "03_data_manifest.R"))
  source(here::here("paper_2_plasticity", "scripts", "_config.R"))
  library(dplyr)
  library(tidyr)
  library(readr)
})

# -----------------------------------------------------------------------------
# Reuse 03's readers + Welch estimator WITHOUT running its extraction. 03 guards
# its driver with `if (sys.nframe() == 0L)`, so sourcing it here only defines the
# helper functions (.parse_vhdr, .read_bv_ascii, welch_psd, les_band_power, les_iaf,
# LES_RS_POSTERIOR); nothing is written.
# -----------------------------------------------------------------------------
source(here::here("paper_2_plasticity", "scripts", "03_extract_resting_state_eeg.R"))
# 01's export reader (.les_p2_files, .les_read_bind, .les_drop_practice) for the task
# specifications; its driver is guarded the same way, so sourcing writes nothing.
source(here::here("paper_2_plasticity", "scripts", "01_extract_cognitive_indices.R"))

# The six-number descriptive summary reused by every table below.
.six <- function(x) {
  x <- x[is.finite(x)]
  tibble(n = length(x),
         mean = mean(x), sd = stats::sd(x),
         median = stats::median(x),
         min = suppressWarnings(min(x)), max = suppressWarnings(max(x)))
}

# The eyes-closed / eyes-open band-power + IAF variables, in a fixed order.
.RS_VARS <- LES_P2_RS_MEASURES

# The three cognitive indices in reporting order (working memory, inhibition,
# statistical learning), which also fixes the row and column order of the tables below.
.COG_VARS <- unname(LES_P2_COG_INDICES[c("digit_span", "stroop", "asrt")])
stopifnot(!anyNA(.COG_VARS))

# =============================================================================
# (1) _cognitive_descriptives.csv  --  per session x index six-number summary
# =============================================================================
#   cog  cognitive_indices.rds as read by the driver (one row per participant x session)
# Writes paper2_results("_cognitive_descriptives.csv"), one row per session x index for
# the sessions in LES_P2_COG_SESSIONS.
write_cognitive_descriptives <- function(cog) {
  long <- cog %>%
    filter(session %in% LES_P2_COG_SESSIONS) %>%
    select(session, all_of(.COG_VARS)) %>%
    pivot_longer(-session, names_to = "index", values_to = "value")
  out <- long %>%
    group_by(session, index) %>%
    group_modify(~ .six(.x$value)) %>%
    ungroup() %>%
    arrange(match(index, .COG_VARS), session)
  f <- paper2_results("_cognitive_descriptives.csv")
  les_assert_readonly_data(f); readr::write_csv(out, f)
  list(path = f, tbl = out)
}

# =============================================================================
# (2) _predictor_descriptives.csv  --  baseline Part-A predictors
#     (S1 cognition + S2 eyes-closed rs-EEG bands + IAF), six-number summary
# =============================================================================
# The joint baseline predictor frame: one row per participant with a baseline battery and
# an eyes-closed resting-state recording, keyed on an integer participant_lab_ID.
#   cog    cognitive_indices.rds as read by the driver
#   rseeg  resting_state_eeg.rds as read by the driver
# Returns a tibble with participant_lab_ID, the three indices and LES_P2_RS_MEASURES.
.build_predictor_frame <- function(cog, rseeg) {
  # Baseline cognition = the first cognitive session (Session 1), keyed on participant_lab_ID.
  cog_s1 <- cog %>%
    filter(session == LES_P2_COG_SESSIONS[1], !is.na(participant_lab_ID)) %>%
    mutate(participant_lab_ID = as.integer(participant_lab_ID)) %>%
    select(participant_lab_ID, all_of(.COG_VARS))
  # Baseline rs-EEG = eyes-closed (the analysed resting condition).
  rs_ec <- rseeg %>%
    filter(condition == "eyes_closed") %>%
    mutate(participant_lab_ID = as.integer(participant_lab_ID)) %>%
    select(participant_lab_ID, all_of(.RS_VARS))
  # Inner join: participants with BOTH a baseline battery and eyes-closed rs-EEG
  # (this is the joint predictor frame the Part-A model conditions on).
  inner_join(cog_s1, rs_ec, by = "participant_lab_ID")
}

#   pred  the frame from .build_predictor_frame()
# Writes paper2_results("_predictor_descriptives.csv"), one six-number row per predictor.
write_predictor_descriptives <- function(pred) {
  vars <- c(.COG_VARS, .RS_VARS)
  out <- pred %>%
    select(all_of(vars)) %>%
    pivot_longer(everything(), names_to = "predictor", values_to = "value") %>%
    group_by(predictor) %>%
    group_modify(~ .six(.x$value)) %>%
    ungroup() %>%
    arrange(match(predictor, vars))
  f <- paper2_results("_predictor_descriptives.csv")
  les_assert_readonly_data(f); readr::write_csv(out, f)
  list(path = f, tbl = out)
}

# =============================================================================
# (3) _predictor_correlations.csv  --  Pearson r over the z-scored joint frame
#     (long: var1, var2, r, n). Pairwise-complete, computed on the standardised
#     predictors; standardising does not change Pearson r but matches how the
#     predictors enter the model and keeps the frame self-documenting.
# =============================================================================
#   pred  the frame from .build_predictor_frame()
# Writes paper2_results("_predictor_correlations.csv"), one row per ordered predictor pair.
write_predictor_correlations <- function(pred) {
  vars <- c(.COG_VARS, .RS_VARS)
  Z <- pred %>% select(all_of(vars)) %>% mutate(across(everything(), ~ as.numeric(scale(.))))
  R <- suppressWarnings(stats::cor(Z, use = "pairwise.complete.obs", method = "pearson"))
  # pairwise n per cell (count of jointly non-missing rows)
  Nmat <- outer(vars, vars, Vectorize(function(a, b)
    sum(is.finite(Z[[a]]) & is.finite(Z[[b]]))))
  out <- expand.grid(var1 = vars, var2 = vars, stringsAsFactors = FALSE) %>%
    mutate(r = as.numeric(R[cbind(match(var1, vars), match(var2, vars))]),
           n = as.integer(Nmat[cbind(match(var1, vars), match(var2, vars))]))
  f <- paper2_results("_predictor_correlations.csv")
  les_assert_readonly_data(f); readr::write_csv(out, f)
  list(path = f, tbl = out)
}

# =============================================================================
# (4) _rseeg_descriptives.csv  --  band power + IAF for eyes-closed AND eyes-open,
#     plus the count of recordings whose IAF argmax lies strictly inside 7-13 Hz.
# =============================================================================
#   rseeg  resting_state_eeg.rds as read by the driver
# Writes paper2_results("_rseeg_descriptives.csv"): a six-number row per condition x
# measure, then one alpha_peak_count row per condition. Also returns the counts as `peak`.
write_rseeg_descriptives <- function(rseeg) {
  out <- rseeg %>%
    filter(condition %in% c("eyes_closed", "eyes_open")) %>%
    select(condition, all_of(.RS_VARS)) %>%
    pivot_longer(-condition, names_to = "band", values_to = "value") %>%
    group_by(condition, band) %>%
    group_modify(~ .six(.x$value)) %>%
    ungroup() %>%
    arrange(match(condition, c("eyes_closed", "eyes_open")),
            match(band, .RS_VARS))

  # The count is of recordings whose IAF lies strictly inside the search range
  # (LES_P2_IAF_SEARCH_HZ, 7-13 Hz). les_iaf() returns the argmax frequency in that range,
  # NA only when no bin falls in it, so a spectrum that merely decays across the range is
  # pinned to an edge and is not counted. The criterion is about the argmax, not about
  # whether a peak exists: participant 23, whose eyes-closed argmax sits at 7 Hz, is left
  # out although 07 fits a genuine alpha peak at 7.2 Hz for them (see the note above
  # les_iaf() in 03). The manuscript words the count as argmax-inside-the-range for that
  # reason, and takes the fitted-peak count from 07.
  peak <- rseeg %>%
    filter(condition %in% c("eyes_closed", "eyes_open")) %>%
    mutate(has_peak = is.finite(iaf) & iaf > LES_P2_IAF_SEARCH_HZ[1] &
             iaf < LES_P2_IAF_SEARCH_HZ[2]) %>%
    group_by(condition) %>%
    summarise(n_participants_with_resolvable_alpha_peak = sum(has_peak),
              n = dplyr::n(), .groups = "drop")
  # Emit peak counts as extra rows (band == "alpha_peak_count"); value carries the count.
  peak_rows <- peak %>%
    transmute(condition, band = "alpha_peak_count",
              n = n,
              mean = NA_real_, sd = NA_real_, median = NA_real_,
              min = NA_real_, max = NA_real_,
              n_participants_with_resolvable_alpha_peak) %>%
    select(condition, band, n, mean, sd, median, min, max,
           n_participants_with_resolvable_alpha_peak)

  out <- out %>%
    mutate(n_participants_with_resolvable_alpha_peak = NA_integer_) %>%
    bind_rows(peak_rows)

  f <- paper2_results("_rseeg_descriptives.csv")
  les_assert_readonly_data(f); readr::write_csv(out, f)
  list(path = f, tbl = out, peak = peak)
}

# =============================================================================
# (5) _resting_state_psd.csv  --  ROI-averaged Welch PSD that 03 discards.
#     Re-computed here with 03's reader + welch_psd() (2-s Hann, 50% overlap),
#     averaged over the 8 occipito-parietal channels, per participant x condition,
#     restricted to 1 Hz up to the top of the highest band (45 Hz). This is exactly
#     the spectrum underlying 03's bands.
# =============================================================================
# ROI-averaged Welch PSD of one recording, the reduction 03's .summarise_recording()
# applies before collapsing to band power.
#   vhdr  path to a BrainVision header;  fmax  upper frequency kept, in Hz
# Returns a tibble (freq_hz, power) over 1 Hz to fmax, or NULL when the recording has no
# posterior channel or no channel long enough for one Welch segment.
.roi_psd_one <- function(vhdr, fmax = max(unlist(LES_P2_EEG_BANDS))) {
  h   <- .parse_vhdr(vhdr)
  sig <- .read_bv_ascii(vhdr, h)
  post <- intersect(LES_RS_POSTERIOR, colnames(sig))
  if (!length(post)) return(NULL)
  psds <- Filter(Negate(is.null), lapply(post, function(ch) welch_psd(sig[, ch], h$srate)))
  if (!length(psds)) return(NULL)
  freqs <- psds[[1]]$freqs
  pw <- rowMeans(matrix(unlist(lapply(psds, `[[`, "power")), ncol = length(psds)))
  keep <- which(freqs >= 1 & freqs <= fmax)
  tibble(freq_hz = freqs[keep], power = pw[keep])
}

# Recomputes 03's band powers and IAF from the spectra in `psd` and stops unless they
# match resting_state_eeg.rds recording for recording, over the same participant x
# condition set. The PSD keeps 1-45 Hz, which holds every bin les_band_power() and
# les_iaf() use, so the two agree exactly when they come from the same exports through
# the same reduction; the tolerance only absorbs floating-point noise.
#   psd    the spectra about to be written (participant_lab_ID, condition, freq_hz, power)
#   rseeg  the baseline-session rows of resting_state_eeg.rds
.check_psd_against_rseeg <- function(psd, rseeg, tol = 1e-9) {
  rec <- psd %>%
    group_by(participant_lab_ID, condition) %>%
    group_modify(~ tibble::as_tibble(as.list(c(les_band_power(.x$freq_hz, .x$power),
                                               iaf = les_iaf(.x$freq_hz, .x$power))))) %>%
    ungroup()
  ref <- rseeg %>%
    mutate(participant_lab_ID = as.integer(participant_lab_ID)) %>%
    select(participant_lab_ID, condition, all_of(.RS_VARS))
  key <- function(d) paste(d$participant_lab_ID, d$condition)
  only_psd <- setdiff(key(rec), key(ref))
  only_rds <- setdiff(key(ref), key(rec))
  if (length(only_psd) || length(only_rds))
    stop("[descriptives] the spectra and resting_state_eeg.rds cover different recordings; ",
         "only in the spectra: ", paste(only_psd, collapse = ", "), "; only in the .rds: ",
         paste(only_rds, collapse = ", "), ". Re-run 03 or check the export tree.")
  m <- inner_join(rec, ref, by = c("participant_lab_ID", "condition"), suffix = c(".psd", ".rds"))
  bad <- Filter(function(v) {
    a <- m[[paste0(v, ".psd")]]; b <- m[[paste0(v, ".rds")]]
    any(is.na(a) != is.na(b)) ||
      any(abs(a - b) > tol * pmax(abs(b), 1), na.rm = TRUE)
  }, .RS_VARS)
  if (length(bad))
    stop("[descriptives] the spectra do not reproduce 03's ", paste(bad, collapse = ", "),
         " (resting_state_eeg.rds); the PSD reduction in 03 and in this script have diverged, ",
         "or the .rds predates the current exports.")
  message("[descriptives] spectra reproduce 03's band powers and IAF for ", nrow(m), " recordings")
  invisible(TRUE)
}

# Reads every _RS_eyes_*.vhdr of the baseline resting session under
# resting_state_eeg_path() and writes paper2_results("_resting_state_psd.csv"), one row per
# participant x condition x frequency bin. Stops, leaving any earlier file in place, when no
# recording qualifies, when a file name carries no lab ID, when two recordings share a
# participant x condition (a re-export copied into a subfolder is listed too, since the
# listing is recursive), or when the spectra do not reproduce 03's band powers and IAF.
#   rseeg  resting_state_eeg.rds as read by the driver, used only for the agreement check
write_resting_state_psd <- function(rseeg) {
  root  <- resting_state_eeg_path()
  vhdrs <- list.files(root, pattern = "_RS_eyes_(open|closed)\\.vhdr$",
                      recursive = TRUE, full.names = TRUE, ignore.case = TRUE)
  # The baseline resting session only (Session 2, the one recorded), so that participant x
  # condition identifies a spectrum: script 12 sums each participant's bins as one spectrum.
  base_sess <- LES_P2_NEURAL_SESSIONS[1]
  rows <- list()
  for (vhdr in vhdrs) {
    sess <- suppressWarnings(as.integer(sub(".*/Session[ _]?([0-9]+)/.*", "\\1", vhdr)))
    if (is.na(sess) || sess != base_sess) next
    pid  <- suppressWarnings(as.integer(sub("^([0-9]+)_RS.*", "\\1", basename(vhdr))))
    if (is.na(pid)) stop("[descriptives] no lab ID in the resting-state file name ", vhdr)
    cond <- if (grepl("eyes_open", vhdr, ignore.case = TRUE)) "eyes_open" else "eyes_closed"
    psd <- tryCatch(.roi_psd_one(vhdr), error = function(e) {
      message("  skip ", basename(vhdr), ": ", conditionMessage(e)); NULL
    })
    if (is.null(psd)) next
    rows[[length(rows) + 1]] <- psd %>%
      mutate(participant_lab_ID = pid, condition = cond) %>%
      select(participant_lab_ID, condition, freq_hz, power)
  }
  # stop(), not an empty write or a return: a stale _resting_state_psd.csv left looking
  # current would be read by script 12.
  if (!length(rows))
    stop("[descriptives] no eligible Session-", base_sess, " resting-state recordings under ", root)
  # The spectra are read straight from the recordings, so the protocol-deviation exclusion
  # (_config.R) is applied here as it is to every other input of the descriptives.
  out <- les_p2_drop_protocol_deviation(bind_rows(rows)) %>%
    arrange(participant_lab_ID, condition, freq_hz)
  dup <- duplicated(out[c("participant_lab_ID", "condition", "freq_hz")])
  if (any(dup))
    stop("[descriptives] more than one resting-state recording for participant x condition: ",
         paste(unique(paste(out$participant_lab_ID[dup], out$condition[dup])), collapse = ", "))
  .check_psd_against_rseeg(out, rseeg %>% filter(session == base_sess))
  f <- paper2_results("_resting_state_psd.csv")
  les_assert_readonly_data(f); readr::write_csv(out, f)
  list(path = f, tbl = out)
}

# =============================================================================
# (6) _accuracy_trajectory_descriptives.csv  --  observed grammaticality-judgement
#     accuracy. Three blocks in one long table (distinguished by `level`):
#       level == "group_cell": per session x property x language cell means
#                              (n trials, mean_accuracy, se)
#       level == "participant_cell": per participant x session x property x language
#                              means, for a per-property spaghetti layer
#       level == "participant": per participant x session means (for spaghetti),
#                              carrying property/language where they are constant.
#     In every block `n` counts trials. The group cells carry no participant count; the
#     participant_cell rows give it for any cell.
# =============================================================================
#   traj  learning_trajectory.rds (one row per judgement trial)
# Writes paper2_results("_accuracy_trajectory_descriptives.csv").
write_accuracy_trajectory <- function(traj) {
  has_prop <- "grammatical_property" %in% names(traj)
  has_lang <- "mini_language" %in% names(traj)

  # Binomial SE of a proportion, used only for the per-participant blocks (where the
  # trial IS the sampling unit for that participant's own mean).
  se_prop <- function(p, n) ifelse(n > 0, sqrt(p * (1 - p) / n), NA_real_)

  group_by_cols <- c("session", if (has_prop) "grammatical_property", if (has_lang) "mini_language")

  # Per participant x cell means. This is the unit of analysis for any interval placed
  # on a GROUP mean: participants, not trials, are the sampling unit. Also emitted in
  # its own right (level == "participant_cell") so a per-property spaghetti layer is
  # possible -- the pooled "participant" block below carries no property key.
  part_cell <- traj %>%
    group_by(across(all_of(c("participant_lab_ID", group_by_cols)))) %>%
    summarise(n = dplyr::n(),
              mean_accuracy = mean(correct, na.rm = TRUE),
              .groups = "drop")

  # Group cell: mean of participant means, with a BETWEEN-PARTICIPANT standard error.
  # Computing sqrt(p(1-p)/n_trials) here instead would treat ~85 trials from each of
  # ~30 participants as independent Bernoulli draws and understate the interval several-
  # fold (pseudoreplication), manufacturing apparent separation between the two
  # mini-languages. `se` is computed before `mean_accuracy` is overwritten.
  group_cell <- part_cell %>%
    group_by(across(all_of(group_by_cols))) %>%
    summarise(n = sum(n),
              se = stats::sd(mean_accuracy, na.rm = TRUE) / sqrt(dplyr::n()),
              mean_accuracy = mean(mean_accuracy, na.rm = TRUE),
              .groups = "drop") %>%
    mutate(level = "group_cell",
           participant_lab_ID = NA_character_) %>%
    { if (!has_prop) mutate(., grammatical_property = NA_character_) else . } %>%
    { if (!has_lang) mutate(., mini_language = NA_character_) else . }

  # Per-participant per-session means (spaghetti). Property/language attached where a
  # participant contributes only one (language is fixed per participant; property is
  # pooled, so it is left NA at the participant level and read from group_cell instead).
  part <- traj %>%
    group_by(participant_lab_ID, session) %>%
    summarise(n = dplyr::n(),
              mean_accuracy = mean(correct, na.rm = TRUE),
              mini_language = if (has_lang) {
                dplyr::first(as.character(mini_language))
              } else {
                NA_character_
              },
              .groups = "drop") %>%
    mutate(se = se_prop(mean_accuracy, n),
           level = "participant",
           grammatical_property = NA_character_,
           participant_lab_ID = as.character(participant_lab_ID))

  part_cell_out <- part_cell %>%
    mutate(se = se_prop(mean_accuracy, n),
           level = "participant_cell",
           participant_lab_ID = as.character(participant_lab_ID)) %>%
    { if (!has_prop) mutate(., grammatical_property = NA_character_) else . } %>%
    { if (!has_lang) mutate(., mini_language = NA_character_) else . }

  out <- bind_rows(
    group_cell %>% select(level, session, grammatical_property, mini_language,
                          participant_lab_ID, n, mean_accuracy, se),
    part_cell_out %>% select(level, session, grammatical_property, mini_language,
                             participant_lab_ID, n, mean_accuracy, se),
    part %>% select(level, session, grammatical_property, mini_language,
                    participant_lab_ID, n, mean_accuracy, se)
  ) %>% arrange(level, session, grammatical_property, mini_language, participant_lab_ID)

  f <- paper2_results("_accuracy_trajectory_descriptives.csv")
  les_assert_readonly_data(f); readr::write_csv(out, f)
  list(path = f, tbl = out, has_prop = has_prop, has_lang = has_lang)
}

# =============================================================================
# (7) _task_specs.csv  --  OBSERVED task structure from the raw baseline exports.
#     Columns: task, spec, value, note. Values are read from the data wherever possible,
#     so the manuscript can be corrected where it disagrees. One row instead carries a
#     design value and says so in `note`: asrt/trials_per_block, the 85 trials per block
#     of the task as designed. It is not counted from the export, whose rows per block
#     run above it; the observed row count is written separately as
#     modal_trials_per_block.
# =============================================================================
# The most frequent value of x, as numeric. Ties resolve to the smallest value, because
# table() orders its cells by value and the decreasing sort keeps tied cells in that order.
.modal <- function(x) { t <- sort(table(x), decreasing = TRUE); as.numeric(names(t)[1]) }

# One task's baseline-session export rows, read as 01 reads them (.les_read_bind) and kept
# for enrolled participants only.
#   task      a name in LES_P2_COG_TASKS
#   enrolled  character vector of the Gorilla public IDs to keep
# Returns a tibble of export rows, or NULL when the task has no export with an ID column.
.baseline_task_rows <- function(task, enrolled) {
  pat <- LES_P2_COG_TASKS[[task]]$pattern
  raw <- .les_read_bind(.les_p2_files(LES_P2_COG_SESSIONS[1], pat), pat,
                        response_as_char = identical(task, "digit_span"))
  if (is.null(raw) || !"Participant Public ID" %in% names(raw)) return(NULL)
  raw[raw$`Participant Public ID` %in% enrolled, , drop = FALSE]
}

# Takes no arguments. Reads the participant key and the baseline-session Gorilla exports
# of the three tasks and writes paper2_results("_task_specs.csv"). The participants are
# those 01 keeps (a public ID with a lab ID in the key), less the protocol-deviation
# exclusion. A count that differs from the task's design value raises a warning, so that a
# change in the exports or in the reader shows in the job log.
write_task_specs <- function() {
  rows <- list()
  add <- function(task, spec, value, note = "", expected = NULL) {
    if (!is.null(expected) && !isTRUE(as.numeric(value) == expected))
      warning(sprintf("[descriptives] %s/%s is %s in the exports; the design gives %s",
                      task, spec, format(value), format(expected)))
    rows[[length(rows) + 1]] <<- tibble(task = task, spec = spec,
                                        value = as.character(value), note = note)
  }
  key <- suppressWarnings(readr::read_csv(participant_key_csv(), show_col_types = FALSE,
                                          progress = FALSE))
  enrolled <- key %>%
    filter(!is.na(participant_home_ID), !is.na(participant_lab_ID)) %>%
    distinct(participant_home_ID, participant_lab_ID) %>%
    les_p2_drop_protocol_deviation()
  enrolled <- unique(as.character(enrolled$participant_home_ID))

  # --- ASRT (alternating serial reaction time) -----------------------------
  asrt <- .baseline_task_rows("asrt", enrolled)
  if (!is.null(asrt) && "block" %in% names(asrt)) {
    # The export flags its practice rows (is_practice == 1), which share the first blocks
    # with the test rows; they are not part of the task's block structure.
    asrt <- asrt %>% filter(!is.na(block))
    if ("is_practice" %in% names(asrt))
      asrt <- asrt %>% filter(!(is_practice %in% c(1, "1", TRUE)))
    tpb <- asrt %>% dplyr::count(`Participant Public ID`, block)
    add("asrt", "n_blocks", dplyr::n_distinct(asrt$block),
        "distinct block values in the test rows of the Session-1 ASRT exports",
        expected = 25)
    add("asrt", "modal_trials_per_block", .modal(tpb$n),
        sprintf(paste0("modal export rows per participant x block, practice rows excluded ",
                       "(range %d-%d); a row count, not the design's trials per block"),
                min(tpb$n), max(tpb$n)))
    add("asrt", "trials_per_block", 85,
        paste0("design value, not counted from the export: 25 blocks of 85 trials ",
               "(session_materials/README.md; preregistration osf.io/tjr54)"))
  }

  # --- Digit span ----------------------------------------------------------
  ds <- .baseline_task_rows("digit_span", enrolled)
  if (!is.null(ds) && "Zone Type" %in% names(ds)) {
    ds_scored <- ds %>% filter(`Zone Type` == "response_text_entry")
    add("digit_span", "scored_trials",
        .modal(dplyr::count(ds_scored, `Participant Public ID`)$n),
        "modal number of scored response_text_entry trials/participant (expected 48)",
        expected = 48)
  }

  # --- Stroop --------------------------------------------------------------
  st <- .baseline_task_rows("stroop", enrolled)
  if (!is.null(st) && "Zone Type" %in% names(st)) {
    # Test trials only, with practice dropped by 01's own rule (.les_drop_practice), so the
    # counts describe the trials the index is scored on.
    st_test <- .les_drop_practice(st %>% filter(`Zone Type` == "response_keyboard"))
    add("stroop", "test_trials", .modal(dplyr::count(st_test, `Participant Public ID`)$n),
        "modal test trials/participant, excluding practice (expected 100)", expected = 100)
    if ("Congruency" %in% names(st_test)) {
      cong <- st_test %>%
        mutate(cong = ifelse(Congruency %in% c(1, "1"), "congruent", "incongruent")) %>%
        group_by(`Participant Public ID`, cong) %>% summarise(n = dplyr::n(), .groups = "drop")
      add("stroop", "congruent_trials", .modal(cong$n[cong$cong == "congruent"]),
          "modal congruent test trials/participant (expected 50)", expected = 50)
      add("stroop", "incongruent_trials", .modal(cong$n[cong$cong == "incongruent"]),
          "modal incongruent test trials/participant (expected 50)", expected = 50)
    }
  }

  out <- dplyr::bind_rows(rows)
  f <- paper2_results("_task_specs.csv")
  les_assert_readonly_data(f); readr::write_csv(out, f)
  list(path = f, tbl = out)
}

# =============================================================================
# Driver
# =============================================================================
# Takes no arguments. Reads the three derived files named in the header and writes
# _predictor_values.csv and then each table in turn. Returns a list with one element per
# write_* function plus the joint predictor frame (pred_frame), for .run() to print.
extract_descriptives <- function() {
  # The protocol-deviation exclusion (_config.R) is applied at read, as in the fitting
  # scripts, so the descriptives describe the analysed sample. The trajectory already
  # excludes the participant through build_paper1_accuracy().
  cog   <- les_p2_drop_protocol_deviation(readRDS(paper2_derived("cognitive_indices.rds")))
  rseeg <- les_p2_drop_protocol_deviation(readRDS(paper2_derived("resting_state_eeg.rds")))
  traj  <- readRDS(paper2_derived("learning_trajectory.rds"))
  pred  <- .build_predictor_frame(cog, rseeg)

  # Raw (long) predictor values, so the manuscript can show the distributions.
  pv <- pred %>% tidyr::pivot_longer(-participant_lab_ID, names_to = "predictor",
                                     values_to = "value") %>% dplyr::filter(!is.na(value))
  f <- paper2_results("_predictor_values.csv")
  les_assert_readonly_data(f); readr::write_csv(pv, f)

  list(
    cognitive   = write_cognitive_descriptives(cog),
    predictor   = write_predictor_descriptives(pred),
    correlation = write_predictor_correlations(pred),
    rseeg       = write_rseeg_descriptives(rseeg),
    psd         = write_resting_state_psd(rseeg),
    accuracy    = write_accuracy_trajectory(traj),
    task_specs  = write_task_specs(),
    pred_frame  = pred
  )
}

# =============================================================================
# Entry point + validation
# =============================================================================
.run <- function() {
  res <- extract_descriptives()

  cat("\n================= _cognitive_descriptives.csv =================\n")
  print(as.data.frame(res$cognitive$tbl), digits = 4)

  cat("\n================= _predictor_descriptives.csv =================\n")
  cat("joint predictor frame N =", nrow(res$pred_frame), "\n")
  print(as.data.frame(res$predictor$tbl), digits = 4)

  cat("\n================= _predictor_correlations.csv (head) =========\n")
  print(head(as.data.frame(res$correlation$tbl), 12), digits = 3)

  cat("\n================= _rseeg_descriptives.csv ====================\n")
  print(as.data.frame(res$rseeg$tbl), digits = 4)
  cat("\nResolvable alpha peak (7-13 Hz) by condition:\n")
  print(as.data.frame(res$rseeg$peak))

  cat("\n================= _resting_state_psd.csv =====================\n")
  psd <- res$psd$tbl
  cat("rows:", nrow(psd),
      "| participants:", dplyr::n_distinct(psd$participant_lab_ID),
      "| conditions:", paste(sort(unique(psd$condition)), collapse = "/"),
      "| freq range:", sprintf("%.2f-%.2f Hz", min(psd$freq_hz), max(psd$freq_hz)), "\n")
  print(head(as.data.frame(psd)))

  cat("\n================= _accuracy_trajectory_descriptives.csv =======\n")
  cat("has grammatical_property:", res$accuracy$has_prop,
      "| has mini_language:", res$accuracy$has_lang, "\n")
  cat("group_cell rows (session x property x language):\n")
  print(as.data.frame(res$accuracy$tbl %>% filter(level == "group_cell")), digits = 3)
  cat("\nparticipant-level rows:",
      sum(res$accuracy$tbl$level == "participant"), "\n")

  cat("\n================= _task_specs.csv ============================\n")
  print(as.data.frame(res$task_specs$tbl))

  cat("\n[descriptives] all CSVs written to", paper2_results(), "\n")
  message("[descriptives] done.")
}

if (sys.nframe() == 0L) .run()
