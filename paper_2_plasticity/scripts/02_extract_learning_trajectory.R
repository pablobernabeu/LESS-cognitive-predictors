# =============================================================================
# paper_2_plasticity/scripts/02_extract_learning_trajectory.R
# Phase 3a -- Assemble the longitudinal LEARNING-OUTCOME dataset for Paper 2.
# =============================================================================
#
# LEARNING OUTCOME (established 2026-06-10 from a dedicated methods review + user
# confirmation): the learning outcome is the longitudinal grammaticality-JUDGEMENT
# accuracy across sessions (S2/3/4/6) -- the scored test of what was learned -- to
# be modelled JOINTLY (not reduced to a per-participant slope). The training/feedback
# phase is NOT cleanly row-logged in the OpenSesame logs (it survives only as summary
# counters), whereas the judgement-test accuracy is clean and already validated by
# Paper 1. See the Part A section of paper_2_plasticity/README.md for the full rationale
# and citations.
#
# WHY REUSE build_paper1_accuracy()
# ---------------------------------
# Paper 1's 02_extract_accuracy.R already isolates and validates the scored
# judgement trials (rows with an explicit grammatical_property), with de-duplication,
# canonical property/grammaticality mapping, language-by-
# parity coding and 0/1/2/3 growth-curve session coding. Sourcing it only defines
# build_paper1_accuracy() (its .run() is guarded by `if (sys.nframe() == 0L)`), so we
# reuse the validated extraction verbatim and POOL across properties here (property
# enters the Part A model as a factor). It calls the builder with write_side_files = FALSE,
# so it writes none of Paper 1's results files. Until October 2026 every run rewrote three
# of them (_accuracy_input_gaps.csv, _accuracy_rt_screen.csv and
# _accuracy_language_check.csv), and a run against a different deployed copy of the Paper 1
# extractor could have replaced files Paper 1's manuscript reads (ISSUES.md G10-02).
#
# The trajectory also inherits the builder's exclusions, three of which a reader of this
# paper would not otherwise see:
#   * participant 14 (LES_P1_PROTOCOL_DEVIATION in paper_1_transfer/scripts/_config.R),
#     trained in the wrong mini-language at Session 2;
#   * the trials without a finite, positive response time, counted in
#     paper_1_transfer/results/_accuracy_rt_screen.csv. Until 19 October 2026 the builder
#     also applied the legacy reaction-time screen LES_P1_ACC_RT_MS (200-4000 ms), which
#     removed about a fifth of the trials. Paper 1 now applies it only as a sensitivity
#     analysis (LES_P1_ACC_RT_SCREEN=1; ISSUES.md G06-03), and this paper does not apply it;
#     the Part A fits on the screened trials are frozen under a _rtscreen tag;
#   * two gaps in the Session-4 input, documented at "TWO GAPS IN THE SESSION-4 INPUT" in
#     paper_1_transfer/scripts/02_extract_accuracy.R. The runs of participants 6 and 20
#     are split across two files the logfile pattern does not match, and the logs of
#     participants 3 and 5 are semicolon-delimited and parse as one column. Those four
#     participants contribute no Session-4 judgement trials, here as in Paper 1. The census
#     is paper_1_transfer/results/_accuracy_input_gaps.csv, whose split_export and
#     semicolon_delimited rows name them (its unread_extra_export rows are duplicates of
#     runs that are read, and lose nothing).
#
# WHAT THIS PRODUCES
# ------------------
# paper_2_plasticity/data_derived/learning_trajectory.rds: one row per scored
# judgement trial, carrying `correct` (0/1), the session/time index, property,
# grammaticality, language, and the participant's z-scored BASELINE (Session 1)
# cognitive predictors (digit span, Stroop interference, ASRT learning). This is the
# analysis-ready DV+predictor table for the joint Part A model in step 04:
#   correct ~ z_session_time * grammatical_property
#           + z_session_time * (z_digit_span + z_stroop + z_asrt + <rs-EEG bands>)
#           + (1 + z_session_time | participant_lab_ID)
# The rs-EEG band predictors are merged at fit time by 04, from the
# resting_state_eeg.rds that 03 writes. The by-participant learning rate and intercept
# are checked for within-sample reliability at the modelling stage (06); a test-retest
# value is not available from a single measurement wave.
#
# USAGE
#   Rscript --vanilla paper_2_plasticity/scripts/02_extract_learning_trajectory.R
# =============================================================================

suppressPackageStartupMessages({
  source(here::here("_shared", "R", "00_paths.R"))
  source(here::here("_shared", "R", "03_data_manifest.R"))
  source(here::here("_shared", "R", "06_helpers.R"))           # les_zscore()
  source(here::here("paper_2_plasticity", "scripts", "_config.R"))
  # defines build_paper1_accuracy()
  source(here::here("paper_1_transfer", "scripts", "02_extract_accuracy.R"))
  library(dplyr)
})

# Build the trial-level Part A table and write it to data_derived/. Takes no arguments.
# Inputs are the behavioural logfiles, through build_paper1_accuracy(), and the baseline
# (first LES_P2_COG_SESSIONS, Session 1) rows of paper2_derived("cognitive_indices.rds").
# Returns, invisibly, a data.frame with one row per scored judgement trial and the columns
# participant_lab_ID (factor), session (integer 2/3/4/6), session_time (0-3),
# grammatical_property (factor), grammaticality, recoded_grammaticality (+/-0.5),
# mini_language (factor), correct (0/1), z_digit_span, z_stroop and z_asrt (NA where a
# participant has no Session 1 value), and z_session_time.
# Side effects: writes paper2_derived("learning_trajectory.rds") and nothing else; the
# builder is called with write_side_files = FALSE. LES_P1_ACC_DIVERSITY=1 (which the job
# script unsets) only adds a column, which the select() below drops, so the returned table
# is the same either way. LES_P1_ACC_RT_SCREEN=1 would change the trials themselves, so
# the job script unsets it too and this function stops while it is set (the builder itself
# stops on the retired LES_P1_ACC_NO_RT_SCREEN). LES_P1_ACC_RT_SLOW=1, the slow bound
# alone, is honoured: the builder drops the judgements of 4000 ms or more, and the table
# goes to learning_trajectory_rtslow.rds for the Part A sensitivity fits (27 October 2026),
# leaving the reported trajectory untouched. Stops while
# LES_P2_STROOP_KEEP_PRACTICE=1 is set (les_p2_refuse_stroop_variant() in _config.R), when
# a lab ID has two baseline rows, or when the join changes the number of trials.
build_learning_trajectory <- function() {
  les_p2_refuse_stroop_variant("traj")
  if (les_p1_acc_rt_screen()) {
    stop("[traj] LES_P1_ACC_RT_SCREEN=1 applies Paper 1's legacy reaction-time screen, which ",
         "would change Paper 2's judgement trials. Unset it.", call. = FALSE)
  }
  # (1) Pooled, validated trial-level grammaticality-judgement accuracy (S2/3/4/6).
  acc <- build_paper1_accuracy(write_side_files = FALSE) %>%
    mutate(participant_lab_ID = as.integer(as.character(participant_lab_ID)),
           session            = as.integer(as.character(session)),
           session_time       = recoded_session) %>%   # 0,1,2,3 growth-curve coding (S2,3,4,6)
    select(participant_lab_ID, session, session_time, grammatical_property,
           grammaticality, recoded_grammaticality, mini_language, correct)

  # (2) Baseline (Session 1) cognitive predictors, z-scored across participants.
  #
  # STANDARDISATION FRAME. The z-scoring below runs over every participant with a
  # Session-1 battery record, and z_session_time below over the pooled trial frame,
  # both before the join and before step 04's listwise deletion. The frames are
  # therefore slightly wider than the samples the models are fitted to, so "per
  # standard deviation of the predictor" and "the average session" refer to the
  # measured sample rather than to each fitted subset. Restandardising within each
  # fitted frame would change every reported coefficient, so the frame is recorded
  # here rather than changed.
  #
  # les_zscore(all_na = "zero") turns an all-NA column into zeros, which is what this
  # pipeline has always done; the shared helper makes that choice visible at the call.
  cog <- les_p2_drop_protocol_deviation(readRDS(paper2_derived("cognitive_indices.rds")))
  base_cog <- cog %>%
    filter(session == LES_P2_COG_SESSIONS[1], !is.na(participant_lab_ID)) %>%
    transmute(participant_lab_ID = as.integer(participant_lab_ID),
              z_digit_span = les_zscore(digit_span, all_na = "zero"),
              z_stroop     = les_zscore(stroop_interference, all_na = "zero"),
              z_asrt       = les_zscore(asrt_learning, all_na = "zero"))
  # The three columns are typed out above so that the table stays byte-identical; this
  # keeps them in step with the names 04 fits (LES_P2_COG_PREDICTORS in _config.R).
  stopifnot(identical(setdiff(names(base_cog), "participant_lab_ID"), LES_P2_COG_PREDICTORS))
  # One baseline row per participant, or the left join below would copy every one of
  # that participant's trials and double their weight in Part A.
  dup <- base_cog$participant_lab_ID[duplicated(base_cog$participant_lab_ID)]
  if (length(dup)) {
    stop("[traj] more than one baseline cognitive row for lab ID ",
         paste(unique(dup), collapse = ", "), call. = FALSE)
  }

  traj <- acc %>%
    left_join(base_cog, by = "participant_lab_ID") %>%
    mutate(z_session_time         = les_zscore(session_time, all_na = "zero"),
           grammatical_property   = factor(grammatical_property),
           participant_lab_ID     = factor(participant_lab_ID))
  stopifnot(nrow(traj) == nrow(acc))

  out <- les_p2_trajectory_rds()   # learning_trajectory[_rtslow].rds
  les_assert_readonly_data(out)
  saveRDS(traj, out)
  message(sprintf("[traj] wrote %s (%d judgement trials, %d participants)",
                  out, nrow(traj), dplyr::n_distinct(traj$participant_lab_ID)))
  invisible(traj)
}

# =============================================================================
# Entry point + validation
# =============================================================================
# Runs build_learning_trajectory() and prints, for the job log, the trial and participant
# counts, mean accuracy by session and by property x session, baseline-predictor coverage
# and the per-participant x session trial counts.
.run <- function() {
  traj <- build_learning_trajectory()
  cat("\n--- learning_trajectory.rds ---\n")
  cat("trials:", nrow(traj), " participants:", dplyr::n_distinct(traj$participant_lab_ID), "\n")

  cat("\nmean judgement accuracy by session (pooled over properties):\n")
  print(traj %>% group_by(session) %>%
          summarise(n = n(), mean_acc = round(mean(correct), 3), .groups = "drop"))

  cat("\nmean accuracy by property x session:\n")
  print(traj %>% group_by(grammatical_property, session) %>%
          summarise(mean_acc = round(mean(correct), 3), .groups = "drop") %>%
          tidyr::pivot_wider(names_from = session, values_from = mean_acc))

  cat("\nbaseline (S1) cognitive-predictor coverage among trajectory participants:\n")
  print(traj %>% distinct(participant_lab_ID, z_digit_span, z_stroop, z_asrt) %>%
          summarise(participants = n(),
                    have_digit_span = sum(!is.na(z_digit_span)),
                    have_stroop = sum(!is.na(z_stroop)),
                    have_asrt = sum(!is.na(z_asrt))))

  cat("\nper-participant x session trial counts (reliability context):\n")
  print(traj %>% count(participant_lab_ID, session) %>%
          summarise(min = min(n), median = stats::median(n), max = max(n)))
  message("[traj] done.")
}

if (sys.nframe() == 0L) .run()
