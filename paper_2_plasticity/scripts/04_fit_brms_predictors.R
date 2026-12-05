# =============================================================================
# paper_2_plasticity/scripts/04_fit_brms_predictors.R
# Phase 3b -- Part A: predictors of the learning trajectory (JOINT model)  [HPC]
# =============================================================================
#
# MODEL (established 2026-06-10 from a methods review; see README.md, Part A)
# ---------------------------------------------------------------------------
# A SINGLE Bayesian multilevel Bernoulli model of trial-level grammaticality-
# judgement accuracy, in which the learning RATE is the by-participant random slope
# for session/time and the baseline individual-difference predictors enter as
# INTERACTIONS with time -- NOT a two-stage "extract a slope then regress it"
# design (which biases predictor effects via regression dilution and understates
# uncertainty; Gelman 2005; Humberg, Grund & Nestler 2024; Barrett et al. 2019).
#
#   POOLED:   correct ~ z_session_time * grammatical_property
#                     + z_session_time * (cognitive + rs-EEG predictors)
#                     + (1 + z_session_time | participant_lab_ID)
#   GENDER-ONLY companion model (LES_P2_SENSITIVITY_PROPERTY): drop the property terms.
#     Gender agreement is the property sampled at every judgement session, so the
#     predictor pattern can be read on an outcome free of the cumulative design. Its
#     trajectory declines across sessions and is not monotone.
#
# We report BOTH the learning RATE (the predictor x time interactions) and
# ATTAINMENT (modelled end-of-training accuracy) at the summary stage (06), and
# assess the reliability of the by-participant rate/attainment there.
#
# PREDICTORS
#   Cognitive (baseline S1, from 02): z_digit_span, z_stroop, z_asrt.
#   Resting-state EEG (baseline S2, from 03): z_alpha, z_theta, z_beta, z_delta,
#     z_gamma, z_iaf.
# Every predictor is required. The script stops when resting_state_eeg.rds is absent, or
# when any predictor is missing from the data or takes a single value across the fitted
# participants, rather than fitting a smaller model under the reported id: that would
# overwrite the cached reference fit with a different model, fitted to a larger sample.
# Run 03 before this script.
#
# PRIORS
#   INFORMATIVE, tiered, established from a citation-verified review (see
#   les_p2_partA_priors below for the per-predictor magnitudes + DOIs). Because every
#   cited effect is an ATTAINMENT correlation (not a learning-rate effect), the small
#   informative prior sits on each predictor's MAIN effect and is shrunk near-zero on
#   its x time (learning-rate) interaction. The weakly-informative baseline is retained
#   as the sensitivity analysis (run with LES_PRIOR_SET=weak; file names are then tagged
#   so the two runs never clash). Sampler/backend/threading: _shared/R/01_bayesian_settings.R.
#
# USAGE (HPC)
#   Rscript 04_fit_brms_predictors.R          # pooled + gender-only sensitivity
#   Rscript 04_fit_brms_predictors.R pooled   # pooled only
#   Rscript 04_fit_brms_predictors.R gender   # gender-only only
#   Rscript 04_fit_brms_predictors.R aperiodic         # de-confounded (specparam) pooled
#   Rscript 04_fit_brms_predictors.R aperiodic_gender  # de-confounded gender-only
#   LES_P2_SDT=1 Rscript 04_fit_brms_predictors.R      # signal-detection variant ("_sdt")
# The two aperiodic variants are opt-in and are NOT fitted when no argument is given.
# hpc/09_aperiodic_model.slurm passes both.
#
# OPT-IN SIGNAL-DETECTION VARIANT (LES_P2_SDT=1, model tag "_sdt"; added 2026-10-03)
# ---------------------------------------------------------------------------------
# The reported model predicts `correct` with no grammaticality term, so each of its
# coefficients mixes discrimination with response bias: a participant who drifts towards
# answering "grammatical" gains accuracy on grammatical trials and loses it on
# ungrammatical ones, and the model cannot tell that from a change in discrimination.
# This matters here. The trajectory is balanced on grammaticality in every session and
# property, and at Session 2 accuracy is about .91 on both sentence types, but by Session 6
# it is about .78 on grammatical and .55 on ungrammatical sentences, the pattern of a
# criterion moving towards "grammatical"; Paper 1's accuracy models, which carry the
# grammaticality term, read it in these terms (paper_1_transfer/scripts/04_fit_brms_accuracy.R).
#
# LES_P2_SDT=1 adds the trial's grammaticality, recoded_grammaticality (grammatical = +0.5,
# ungrammatical = -0.5, as Paper 1's 02_extract_accuracy.R codes it and 02 here carries it),
# crossed with every fixed term of the reported model (session, property and session x
# property where the model has them, each predictor and each predictor x session), and
# by-participant slopes for grammaticality and for grammaticality x session (the second
# added on 2026-10-08; see les_p2_partA_formula). Write the linear predictor as
# eta = s + g * b, where g is the code, s collects every term without g and b every
# coefficient multiplying it.
# With `correct` as the response, a grammatical trial is correct when the answer is
# "grammatical" (hit rate H) and an ungrammatical one when it is not (1 - FA, FA being the
# false-alarm rate), so
#     logit H = s + b/2   and   logit(1 - FA) = -logit FA = s - b/2,
# which gives
#     s = (logit H - logit FA) / 2   half the logistic sensitivity, and
#     b =  logit H + logit FA        the bias towards answering "grammatical" (-2c),
# the logistic signal-detection model in its regression form (DeCarlo, 1998,
# https://doi.org/10.1037/1082-989X.3.2.186). Every term without grammaticality therefore
# indexes sensitivity, on a scale close to the reported model's while the bias is small,
# and its twin with grammaticality indexes response bias: recoded_grammaticality is the
# bias at the mean session, its interaction with z_session_time the change in bias over
# training, and its interactions with a predictor (and with predictor x session) how that
# predictor relates to bias (and to the change in bias). The informative priors stay on
# the sensitivity terms, which are the attainment quantities the cited literature
# measures; no study bears on predictors of response bias, so the bias x predictor terms
# take the near-zero regularising tier of the evidence-gap predictors (les_p2_partA_priors).
# The switch composes with the stratum arguments, LES_P2_IAF_RESOLVED and LES_PRIOR_SET
# (tag order iaf -> sdt -> prior), and with the switch unset every path below is unchanged,
# so the reported fits keep their formulas, priors, data and cache names byte for byte.
#
# DE-CONFOUNDED (APERIODIC) VARIANT -- pre-specification note (added 2026-07-02)
# -------------------------------------------------------------------------------
# `aperiodic = TRUE` fits a SECOND Part A reference model that replaces raw rs-EEG
# band power with the specparam/aperiodic decomposition (07_extract_aperiodic.R;
# Donoghue et al. 2020's argument that raw band power conflates periodic and
# aperiodic/1-over-f activity). Honesty check: the raw-band model's result (band
# powers largely uninformative, with a suggestive individual-alpha-frequency signal)
# was already known and written into the manuscript before this variant's code was
# written. The variant is a robustness check motivated by Donoghue et al.'s
# de-confounding argument, which holds independently of what the raw-band model showed.
# It is not a blinded pre-registration.
#
# To keep this an honest robustness check rather than a second, unacknowledged
# "sweep" for a nicer story (an internal audit, 2026-07-02, flagged exactly this
# researcher-degrees-of-freedom risk), THREE commitments apply whenever this
# variant's results are drafted into the manuscript:
#   (1) Report the raw and aperiodic models' predictor estimates AND their
#       08_projpred_selection.R rankings side by side (main text + SI), regardless
#       of which looks more favourable -- never let the choice of which to show be
#       made silently.
#   (2) Run 09b_compare_aperiodic_commonsample.R (PSIS-LOO comparison, within each of
#       the pooled and gender-only strata, on the aperiodic model's common
#       50-participant sample (50 as of 2026-07, and the current common-sample n is
#       n_participants in results/_aperiodic_kfold_compare.csv); it supersedes
#       09_compare_aperiodic.R, whose comparison spanned different row sets) and report
#       its elpd_diff/preferred_model as the
#       primary, quantified basis for which characterisation the Discussion
#       emphasises, rather than an implicit author judgement call.
#   (3) Frame any aperiodic-model predictor ranking as relative to the raw-band
#       ranking and the loo_compare verdict (e.g. "under the loo-preferred
#       [raw/de-confounded] characterisation, ..."), never as a standalone finding.
#
# AMENDMENT TO COMMITMENT (2), 2026-08-12
# ---------------------------------------
# 09b's PSIS-LOO comparison is still run and still reported, as committed. It is no
# longer the sole basis for the Discussion, because it leaves out one TRIAL at a time
# while the two models differ only in predictors that are constant within a participant,
# so it is close to blind to the difference under test (the reasoning and the measured
# near-zero differences are set out in 09c_compare_aperiodic_grouped.R). On the date
# above, 09c_compare_aperiodic_grouped.R was added to compare the same two models by
# participant-grouped K-fold cross-validation, the criterion matched to the
# between-participant estimand, and the manuscript reports both, anchoring the
# characterisation to the grouped comparison. The amendment is recorded here so the
# departure from the commitment as first written is visible rather than silent.
#
# AMENDMENT TO COMMITMENTS (1) AND (3), 2026-10-07
# ------------------------------------------------
# On the date above the author withdrew the 08_projpred_selection.R rankings from
# commitment (1), and withdrew commitment (3), which concerns rankings only. The order
# diagnostic 08c_projpred_order_diagnostic.R (HTC 8976038, ISSUES.md G13-01) found that
# once the by-participant intercept and session slope are in a submodel, every
# participant-level predictor gives the same projection criterion, to within rounding
# error. Those two terms can absorb, in the projection, any predictor that is constant
# within a participant, together with its interaction with session. In the pooled
# raw-band and aperiodic models the forward search therefore admitted the predictors in
# the order they were supplied, and in the gender-agreement model in an order set by
# rounding error. The suggested size inherits that order. The rankings of both models are
# withdrawn alike, so the withdrawal cannot favour either characterisation, and (1) still
# applies to the predictor estimates. Supplement S5 discloses that the selection was run,
# reports the diagnostic and gives the reason no ranking or suggested size is reported.
# The amendment is recorded here so that the departure from the commitments as first
# written is visible.
# =============================================================================

suppressPackageStartupMessages({
  source(here::here("_shared", "R", "00_paths.R"))
  source(here::here("_shared", "R", "01_bayesian_settings.R"))
  source(here::here("_shared", "R", "02_diagnostics.R"))
  source(here::here("_shared", "R", "04_provenance.R"))
  source(here::here("_shared", "R", "06_helpers.R"))           # les_zscore()
  source(here::here("paper_2_plasticity", "scripts", "_config.R"))
  library(dplyr)
})

# The resting-state predictors in the order the fitted formula lists them. This order is
# kept as it is, and not taken from LES_P2_RS_MEASURES, because it fixes the column order
# of the design matrix and with it the coefficient indices in the generated Stan code, on
# which brms's file_refit = "on_change" cache keys; a reordering would refit every cached
# model. The set is asserted against the config so a renamed measure cannot drift.
.les_p2_rs_terms <- c("alpha", "theta", "beta", "delta", "gamma", "iaf")
stopifnot(setequal(.les_p2_rs_terms, LES_P2_RS_MEASURES))

# --- Opt-in: IAF-resolved sensitivity refit (LES_P2_IAF_RESOLVED=1) -----------
#
# 03_extract_resting_state_eeg.R keeps the plain argmax as the IAF estimator, and
# defends that choice against the specparam peak frequency, but records one residual
# problem it cannot solve at the estimator level. specparam fits no alpha peak for six
# eyes-closed recordings (12, 20, 28, 41, 51 and 65), so the argmax IAF has no fitted peak
# behind it for any of them. For four it lands on an interior value; for 12 and 41 it is
# pinned at the 7 Hz floor, at the extreme of the predictor's range, where an unsupported
# value carries the most leverage. That script asks for IAF-based claims to be checked for
# sensitivity to excluding those two rather than silently resting on an imputed boundary
# value. The refit's scope is the floor-pinned pair alone, the intersection that
# les_p2_check_iaf_unresolved() below derives from the artefacts.
#
# This switch is that check. Participant 23 is deliberately NOT excluded: they also sit
# at 7 Hz, but specparam puts their peak at 7.21 Hz, so their low argmax is correct and
# dropping them would remove a genuine observation.
#
# Scope. The filter applies to the GENDER-ONLY stratum only, which is the stratum the
# switch is specified for, and the fits it produces are tagged "_iafres" so they can
# neither overwrite nor shadow the reported ones. With the variable unset every path
# below is unchanged, so the default run is byte-identical.
#
# The predictors are deliberately NOT re-standardised after the exclusion. z-scoring
# runs over every recording that has the measure (see les_p2_load_partA_data), before
# the join, the listwise deletion and the gender-only filter, so a coefficient is per
# standard deviation of the measured sample. Keeping that convention is what makes the
# refit's coefficients directly comparable with the reported ones instead of merely
# similar-looking numbers on a silently rescaled predictor.
LES_P2_IAF_UNRESOLVED <- c(12L, 41L)

# The two ids above are a fact derived from two artefacts: script 07 finds no specparam
# alpha peak for them, and script 03's argmax sits at the floor of the search window.
# They are typed, so a re-run of 07 or 03 under different settings could invalidate the
# refit's definition without any script noticing. This check derives the same set from
# the artefacts on disk and stops on disagreement. It is called where the list is used
# (the IAF-resolved branch of fit_paper2_partA), and it is skipped when either artefact
# is absent, so the default run is unchanged.
les_p2_check_iaf_unresolved <- function() {
  ap_path <- paper2_results("07_aperiodic_features.csv")
  rs_path <- paper2_derived("resting_state_eeg.rds")
  if (!file.exists(ap_path) || !file.exists(rs_path)) {
    message("[p2-partA] IAF-unresolved list not checked: an artefact it derives from is ",
            "absent (", basename(ap_path), ", ", basename(rs_path), ").")
    return(invisible(FALSE))
  }
  ap <- utils::read.csv(ap_path, stringsAsFactors = FALSE)
  ap <- ap[ap$session == LES_P2_NEURAL_SESSIONS[1] & ap$condition == "eyes_closed", ]
  rs <- readRDS(rs_path)
  rs <- rs[rs$session == LES_P2_NEURAL_SESSIONS[1] & rs$condition == "eyes_closed", ]
  no_peak <- ap$participant_lab_ID[is.na(ap$specparam_iaf)]
  floored <- rs$participant_lab_ID[is.finite(rs$iaf) &
                                     abs(rs$iaf - LES_P2_IAF_SEARCH_HZ[1]) < 1e-9]
  derived <- sort(as.integer(intersect(no_peak, floored)))
  if (!setequal(derived, LES_P2_IAF_UNRESOLVED)) {
    stop("[p2-partA] LES_P2_IAF_UNRESOLVED = {", paste(LES_P2_IAF_UNRESOLVED, collapse = ", "),
         "} but the artefacts give {", paste(derived, collapse = ", "),
         "} (no specparam alpha peak and argmax IAF at the floor of the search window). ",
         "Re-derive the list before running the IAF-resolved refit.", call. = FALSE)
  }
  invisible(TRUE)
}

# TRUE when LES_P2_IAF_RESOLVED=1, and the model-id tag that goes with it ("_iafres", or
# "" when the switch is unset).
les_p2_iaf_resolved <- function() identical(Sys.getenv("LES_P2_IAF_RESOLVED"), "1")
les_p2_iaf_tag      <- function() if (les_p2_iaf_resolved()) "_iafres" else ""

# TRUE when LES_P2_SDT=1 (the signal-detection variant; see the header), and its tag
# ("_sdt", or "" when the switch is unset).
les_p2_sdt     <- function() identical(Sys.getenv("LES_P2_SDT"), "1")
les_p2_sdt_tag <- function() if (les_p2_sdt()) "_sdt" else ""

# --- Load the trajectory DV + baseline predictors (cognition and rs-EEG) ----------
# aperiodic = TRUE additionally joins the specparam-decomposed rs-EEG predictors
# (07_extract_aperiodic.R): the aperiodic exponent/offset and the 1/f-ADJUSTED
# oscillatory band power, which replace the raw band power in the de-confounded
# Part A variant. Raw band power conflates periodic and aperiodic (1/f) activity, so
# the parameterised quantities are the scientifically correct neural predictors
# (Donoghue et al. 2020). The raw-model path is unchanged when aperiodic = FALSE.
#   aperiodic  logical scalar
# Returns the trial-level trajectory (learning_trajectory.rds) left-joined by
# participant_lab_ID, held as character, to the z-scored resting-state predictors and,
# under aperiodic = TRUE, to the z-scored specparam predictors. Stops when
# resting_state_eeg.rds is absent, or under aperiodic = TRUE when
# 07_aperiodic_features.csv is.
les_p2_load_partA_data <- function(aperiodic = FALSE) {
  # learning_trajectory_rtslow.rds under Paper 1's slow-bound switch (see les_p2_trajectory_rds)
  traj <- readRDS(les_p2_trajectory_rds())

  # Every Part A model includes the resting-state predictors, and the model id does not
  # depend on the predictor set. Fitting without them would therefore overwrite the
  # cached reference fit with a cognitive-only model, fitted to a larger sample because
  # no resting-state listwise deletion applies, under the reported id.
  rseeg_path <- paper2_derived("resting_state_eeg.rds")
  if (!file.exists(rseeg_path)) {
    stop("[p2-partA] ", basename(rseeg_path), " not found. Every Part A model includes the ",
         "resting-state predictors; run 03_extract_resting_state_eeg.R first.", call. = FALSE)
  }
  # Baseline (S2) EYES-CLOSED resting-state band power + IAF -- eyes-closed is the
  # standard resting measure (alpha/IAF are suppressed and unreliable eyes-open) --
  # z-scored across participants -> between-participant predictors (x time).
  # As with the cognitive predictors in 02, the z-scoring runs over every recording
  # that has the measure, before the join, the listwise deletion below and the
  # gender-only filter, so a coefficient is per standard deviation of the measured
  # sample rather than of the fitted subsample. les_zscore(all_na = "zero") turns an
  # all-NA measure into zeros, which is what this pipeline has always done; such a column
  # then fails les_p2_assert_predictors_vary() below rather than entering the model.
  rs <- les_p2_drop_protocol_deviation(readRDS(rseeg_path)) %>%
    filter(session == LES_P2_NEURAL_SESSIONS[1], condition == "eyes_closed") %>%  # S2 baseline
    group_by(participant_lab_ID) %>%
    summarise(across(dplyr::all_of(LES_P2_RS_MEASURES), ~ mean(.x, na.rm = TRUE)),
              .groups = "drop") %>%
    mutate(across(dplyr::all_of(LES_P2_RS_MEASURES), ~ les_zscore(.x, all_na = "zero"),
                  .names = "z_{.col}")) %>%
    select(participant_lab_ID, dplyr::starts_with("z_"))
  # Harmonise the join-key type: the trajectory stores participant_lab_ID as a factor,
  # while 03 writes integer IDs; coerce both to character so the merge is type-safe.
  rs$participant_lab_ID   <- as.character(rs$participant_lab_ID)
  traj$participant_lab_ID <- as.character(traj$participant_lab_ID)
  traj <- left_join(traj, rs, by = "participant_lab_ID")

  # --- De-confounded (specparam) rs-EEG predictors, for the aperiodic variant ----
  # 07_extract_aperiodic.R parses participant_lab_ID from the same _RS_eyes_*.vhdr
  # filenames as 03, so this join keys identically to the raw rs-EEG join above.
  if (aperiodic) {
    ap_path <- paper2_results("07_aperiodic_features.csv")
    if (!file.exists(ap_path))
      stop("[p2-partA] aperiodic = TRUE but ", basename(ap_path), " not found -- ",
           "run 07_extract_aperiodic.R on the HPC first.")
    ap <- les_p2_drop_protocol_deviation(utils::read.csv(ap_path, stringsAsFactors = FALSE)) %>%
      filter(session == LES_P2_NEURAL_SESSIONS[1], condition == "eyes_closed") %>%  # S2 baseline
      group_by(participant_lab_ID) %>%
      summarise(across(dplyr::all_of(LES_P2_APERIODIC_MEASURES), ~ mean(.x, na.rm = TRUE)),
                .groups = "drop") %>%
      mutate(across(dplyr::all_of(LES_P2_APERIODIC_MEASURES), ~ les_zscore(.x, all_na = "zero"),
                    .names = "z_{.col}")) %>%
      select(participant_lab_ID, dplyr::starts_with("z_"))
    ap$participant_lab_ID   <- as.character(ap$participant_lab_ID)
    traj$participant_lab_ID <- as.character(traj$participant_lab_ID)
    traj <- left_join(traj, ap, by = "participant_lab_ID")
  }

  traj
}

# The standardised Part A predictors, in the order the formula lists them: the three
# cognitive ones, then the six resting-state ones, or under aperiodic = TRUE the six
# specparam ones (aperiodic exponent/offset, 1/f-adjusted theta/alpha/beta power and
# specparam IAF) in place of raw band power. Each is required, so a predictor missing from
# `dat` stops the fit rather than leaving a smaller model to run under the reported id.
#   dat        data.frame from les_p2_load_partA_data()
#   aperiodic  logical scalar
# Returns the character vector of predictor names.
les_p2_partA_predictors <- function(dat, aperiodic = FALSE) {
  cand <- c(LES_P2_COG_PREDICTORS,
            paste0("z_", if (aperiodic) LES_P2_APERIODIC_MEASURES else .les_p2_rs_terms))
  absent <- setdiff(cand, names(dat))
  if (length(absent)) {
    stop("[p2-partA] predictor(s) missing from the data: ", paste(absent, collapse = ", "),
         call. = FALSE)
  }
  cand
}

# Stop unless every predictor takes at least two distinct values across the participants
# in `dat`. les_zscore(all_na = "zero") turns an all-NA or constant measure into a column
# of zeros, and a join that matches no participant leaves one all NA; either would enter
# the model as a coefficient identified only by its prior, and a near-zero informative
# prior would then be reported as a null. The predictors are constant within a
# participant, so distinct values across rows are distinct values across participants.
#   dat    the data.frame about to be fitted, after listwise deletion
#   preds  character vector of predictor names
# Returns invisible NULL.
les_p2_assert_predictors_vary <- function(dat, preds) {
  flat <- preds[vapply(preds, function(p) length(unique(stats::na.omit(dat[[p]]))) < 2,
                       logical(1))]
  if (length(flat)) {
    stop("[p2-partA] predictor(s) with fewer than two distinct values across the fitted ",
         "participants: ", paste(flat, collapse = ", "), call. = FALSE)
  }
  invisible(NULL)
}

# One line per participant that listwise deletion removes entirely, naming the columns it
# lacked, as "<id> [<column> <column>]" joined by "; ", for the fit record and the job log.
#   before  the data.frame just before deletion
#   after   the same after deletion
#   cols    character vector of the columns the deletion ran over
# Returns a character scalar, "" when nobody is removed.
les_p2_listwise_dropped <- function(before, after, cols) {
  gone <- setdiff(unique(as.character(before$participant_lab_ID)),
                  unique(as.character(after$participant_lab_ID)))
  if (!length(gone)) return("")
  gone <- gone[order(suppressWarnings(as.integer(gone)), gone)]
  ids <- as.character(before$participant_lab_ID)
  paste(vapply(gone, function(id) {
    rows <- before[ids == id, cols, drop = FALSE]
    sprintf("%s [%s]", id, paste(cols[vapply(rows, anyNA, logical(1))], collapse = " "))
  }, character(1)), collapse = "; ")
}

# The Part A formula. `predictors` (character vector of column names) enter as main
# effects and in interaction with z_session_time. include_property (logical) adds
# z_session_time * grammatical_property and is FALSE for the gender-only stratum.
# sdt (logical, default FALSE) crosses every fixed term with recoded_grammaticality and
# adds by-participant slopes for grammaticality and for grammaticality x session (the
# LES_P2_SDT variant; see the header).
# Returns a formula with the correlated by-participant intercept and slope(s).
les_p2_partA_formula <- function(predictors, include_property, sdt = FALSE) {
  pred_term <- paste(predictors, collapse = " + ")
  prop_term <- if (include_property) "z_session_time * grammatical_property + " else ""
  if (sdt) {
    # The by-participant terms cover every within-participant term the predictors interact
    # with, the change in bias over sessions included. Without that last slope, each
    # learner's own drift in bias is attributed to the between-participant predictor x
    # session x grammaticality terms. The first fit (HTC 8976036, 4 October 2026) left it
    # out, and 7 of those 18 terms excluded zero across the two strata, against none of the
    # 18 predictor x session terms, whose drift the by-participant session slope absorbs
    # (Barr et al., 2013, https://doi.org/10.1016/j.jml.2012.11.001).
    return(stats::as.formula(paste0(
      "correct ~ recoded_grammaticality * (", prop_term,
      "z_session_time * (", pred_term, "))",
      " + (1 + z_session_time * recoded_grammaticality | participant_lab_ID)"
    )))
  }
  stats::as.formula(paste0(
    "correct ~ ", prop_term,
    "z_session_time * (", pred_term, ")",
    " + (1 + z_session_time | participant_lab_ID)"
  ))
}

# --- Informative Part A priors (standardised logit scale) ---------------------
# Established from a citation-verified review. All cited effects are ATTAINMENT/concurrent
# correlations, NOT learning-rate effects, so the (small) informative prior sits on the
# predictor MAIN effect and is SHRUNK toward zero on its x time interaction (the
# learning-rate term):
#   * Working memory / digit span -- small POSITIVE; meta rho = .255 overall, but
#     simple/storage (digit) span is the weak end, r ~= .15 (Linck, Osthus, Koeth &
#     Bunting 2014, doi:10.3758/s13423-013-0565-2; Kurokawa 2026,
#     doi:10.1075/itl.25009.kur).
#   * Statistical learning (ASRT) -- small POSITIVE; meta r ~= .16 (Zhou, Boeve &
#     Bogaerts 2024, doi:10.3917/anpsy1.243.0283; Misyak & Christiansen 2012,
#     doi:10.1111/j.1467-9922.2010.00626.x).
#   * Inhibition (Stroop) -- NEAR-ZERO regularising; preregistered replication failure +
#     large nulls (Huensch 2024, doi:10.1017/S0272263124000238; Dick et al. 2019,
#     doi:10.1038/s41562-019-0609-3; Linck & Weiss 2015, doi:10.1177/2158244015607352).
#   * Resting-state EEG bands / IAF -- EVIDENCE GAP in the verified review -> near-zero
#     regularising, direction not established.
# (DOIs are from the review and are Crossref-verified before entering references.bib.)
#   predictors  character vector of the model's predictor names (les_p2_partA_predictors())
#   sdt         logical; TRUE adds priors for the response-bias twins of the predictor
#               terms (the LES_P2_SDT variant), after every row the reported model has
# Returns the brmsprior. Stops when a predictor, or its interaction with z_session_time
# (or, under sdt, either bias twin), has no coefficient-specific prior, which would
# otherwise leave it on the class-wide normal(0, 1) and make the Method's statement of the
# priors false without any error.
les_p2_partA_priors <- function(predictors, sdt = FALSE) {
  pr <- c(
    brms::prior(normal(1, 1),         class = "Intercept"),  # accuracy well above chance
    brms::prior(normal(0, 1),         class = "b"),           # property, time, property x time
    brms::prior(student_t(3, 0, 2.5), class = "sd"),          # generous by-participant SDs
    brms::prior(lkj(2),               class = "cor")
  )
  add <- function(coef, m, s) {
    brms::prior_string(sprintf("normal(%s, %s)", m, s), class = "b", coef = coef)
  }
  if ("z_digit_span" %in% predictors)
    pr <- c(pr, add("z_digit_span", 0.10, 0.25), add("z_session_time:z_digit_span", 0.05, 0.15))
  if ("z_asrt" %in% predictors)
    pr <- c(pr, add("z_asrt", 0.10, 0.20),       add("z_session_time:z_asrt", 0.05, 0.15))
  if ("z_stroop" %in% predictors)
    pr <- c(pr, add("z_stroop", 0.00, 0.15),     add("z_session_time:z_stroop", 0.00, 0.10))
  # rs-EEG bands / IAF -- raw AND specparam-decomposed (aperiodic exponent/offset,
  # 1/f-adjusted band power): all EVIDENCE-GAP predictors, so near-zero regularising,
  # direction not established. The aperiodic names are absent in the raw model, so
  # adding them here leaves the raw-model priors unchanged. The order is the formula's
  # (.les_p2_rs_terms), so the prior rows keep their positions.
  for (b in intersect(paste0("z_", c(.les_p2_rs_terms, LES_P2_APERIODIC_MEASURES)),
                      predictors))
    pr <- c(pr, add(b, 0.00, 0.25), add(paste0("z_session_time:", b), 0.00, 0.15))
  # Signal-detection variant: no study bears on baseline predictors of judgement bias, so
  # every predictor's bias term, and its change over sessions, takes the evidence-gap tier.
  # The bias terms without a predictor (grammaticality, its session and property
  # interactions) keep the class-level normal(0, 1) above.
  bias <- if (sdt) {
    c(paste0("recoded_grammaticality:", predictors),
      paste0("recoded_grammaticality:z_session_time:", predictors))
  } else {
    character()
  }
  if (sdt) for (b in predictors)
    pr <- c(pr, add(paste0("recoded_grammaticality:", b), 0.00, 0.25),
            add(paste0("recoded_grammaticality:z_session_time:", b), 0.00, 0.15))
  unpriored <- setdiff(c(predictors, paste0("z_session_time:", predictors), bias), pr$coef)
  if (length(unpriored)) {
    stop("[p2-partA] no informative prior for: ", paste(unpriored, collapse = ", "),
         ". Add it to les_p2_partA_priors().", call. = FALSE)
  }
  pr
}

# Fit one Part A reference model and write its artefacts.
#   gender_only  logical. TRUE restricts the data to LES_P2_SENSITIVITY_PROPERTY and drops
#                the property terms.
#   aperiodic    logical. TRUE uses the specparam predictors from 07 in place of raw band
#                power.
# Data come from les_p2_load_partA_data(). Returns the brmsfit invisibly, with attributes
# les_model_tag (the tagged id) and les_sampled (FALSE when les_brm() reloaded the cached
# fit unchanged, which .run() uses to decide whether to write the provenance record).
# Stops when resting_state_eeg.rds is absent, when 07_aperiodic_features.csv is absent
# under aperiodic = TRUE, when a predictor is missing or takes a single value across the
# fitted participants, when an informative prior is missing for one, under
# LES_P2_IAF_RESOLVED=1 in the gender-only stratum, when the unresolved-IAF list disagrees
# with the artefacts or neither listed participant is in the data, and, under LES_P2_SDT=1,
# when the trajectory lacks a +/-0.5 recoded_grammaticality.
# Files written, under <model_tag> (the model id plus "_rtslow", "_iafres", "_sdt" and
# "_weakprior" where they apply): paper2_results("<model_tag>.rds") through les_brm()'s file cache,
# <model_tag>_convergence.rds, <model_tag>_summary.rds and <model_tag>_fitmeta.rds beside
# it, and paper2_figures("<model_tag>_ppc.png"), whose failure raises a warning and leaves
# no figure. The fit record
# names the participants listwise deletion removed and what each lacked
# (listwise_dropped), and on a reload keeps the fit-time fields of the record the sampling
# run wrote (les_p2_write_fit_meta() in _config.R).
# Environment read: LES_P1_ACC_RT_SLOW (the trajectory file and the "_rtslow" tag),
# LES_P2_IAF_RESOLVED, LES_P2_SDT and LES_PRIOR_SET. Sampling goes
# through les_brm(), which passes seed = LES_SEED and reuses a cached fit under
# file_refit = "on_change".
fit_paper2_partA <- function(gender_only = FALSE, aperiodic = FALSE) {
  model_key <- if (aperiodic) {
    if (gender_only) "predictive_aperiodic_gender" else "predictive_aperiodic"
  } else {
    if (gender_only) "predictive_gender" else "predictive"
  }
  # Digest the upstream files just before they are read, so the fit record names the
  # inputs this fit actually used (see les_p2_write_fit_meta in _config.R). Under the
  # slow-bound switch the trajectory read is learning_trajectory_rtslow.rds.
  rt_tag <- les_p1_acc_rt_slow_tag()
  inputs <- les_p2_input_digest(les_p2_fit_inputs(paste0(LES_P2_MODELS[[model_key]], rt_tag)))
  dat <- les_p2_load_partA_data(aperiodic = aperiodic)
  if (gender_only) dat <- dat %>% filter(grammatical_property == LES_P2_SENSITIVITY_PROPERTY)

  # Opt-in IAF-resolved sensitivity refit; see LES_P2_IAF_UNRESOLVED above. Applies to
  # the gender-only stratum, and fails closed rather than quietly producing a tagged fit
  # that is identical to the untagged one: if neither participant is in the data, a
  # "_iafres" artefact would misrepresent an unchanged sample as an exclusion refit.
  iaf_tag <- ""
  if (les_p2_iaf_resolved()) {
    if (gender_only) {
      les_p2_check_iaf_unresolved()
      drop <- as.character(dat$participant_lab_ID) %in% as.character(LES_P2_IAF_UNRESOLVED)
      if (!any(drop))
        stop("[p2-partA] LES_P2_IAF_RESOLVED=1 but neither participant ",
             paste(LES_P2_IAF_UNRESOLVED, collapse = " nor "),
             " is present in the gender-only data; the refit would be the reported model ",
             "under a sensitivity-analysis name.")
      message(sprintf("[p2-partA] LES_P2_IAF_RESOLVED=1: dropping %d rows from %d of the %d ",
                      sum(drop),
                      length(unique(as.character(dat$participant_lab_ID)[drop])),
                      length(LES_P2_IAF_UNRESOLVED)),
              "participants with no specparam-resolvable alpha peak.")
      dat <- dat[!drop, , drop = FALSE]
      iaf_tag <- les_p2_iaf_tag()
    } else {
      message("[p2-partA] LES_P2_IAF_RESOLVED=1 is scoped to the gender-only stratum; ",
              "this fit is unaffected and keeps its reported, untagged identity.")
    }
  }

  preds <- les_p2_partA_predictors(dat, aperiodic = aperiodic)

  # Signal-detection variant (LES_P2_SDT=1; see the header). It needs each trial's
  # grammaticality, which 02 carries as recoded_grammaticality (+0.5 / -0.5); without it,
  # or coded otherwise, the bias terms would mean something else, so the fit stops.
  sdt <- les_p2_sdt()
  if (sdt) {
    g <- dat$recoded_grammaticality
    if (is.null(g) || !all(g[!is.na(g)] %in% c(-0.5, 0.5)) ||
        length(unique(g[!is.na(g)])) != 2)
      stop("[p2-partA] LES_P2_SDT=1 needs recoded_grammaticality coded +0.5 (grammatical) / ",
           "-0.5 (ungrammatical) with both levels present; re-run 02 to write it.",
           call. = FALSE)
  }

  # Listwise deletion over the outcome, time and every predictor (and, under LES_P2_SDT,
  # grammaticality). The participants it removes, and what each lacked, are logged and
  # kept in the fit record, so that the manuscript's account of the fitted sample can be
  # checked against the run.
  model_cols <- c("correct", "z_session_time", preds, if (sdt) "recoded_grammaticality")
  before <- dat
  n_missing <- vapply(model_cols, function(p) {
    length(unique(as.character(before$participant_lab_ID[is.na(before[[p]])])))
  }, integer(1))
  dat <- dat %>%
    mutate(participant_lab_ID = factor(participant_lab_ID)) %>%
    tidyr::drop_na(dplyr::all_of(model_cols))
  dropped <- les_p2_listwise_dropped(before, dat, model_cols)
  if (any(n_missing > 0)) {
    message("[p2-partA] participants missing each column before listwise deletion: ",
            paste(sprintf("%s %d", names(n_missing)[n_missing > 0], n_missing[n_missing > 0]),
                  collapse = ", "))
  }
  message(sprintf("[p2-partA] listwise deletion removed %d rows; participants removed: %s",
                  nrow(before) - nrow(dat), if (nzchar(dropped)) dropped else "none"))
  les_p2_assert_predictors_vary(dat, preds)

  # Tag order is rtslow -> iaf -> sdt -> prior, so the data tag comes first, as in Paper 1,
  # and the prior tag stays the LAST component of the name, so anything matching on that
  # suffix keeps working. The rtslow tag is "" or "_rtslow" (the judgements below 4000 ms,
  # LES_P1_ACC_RT_SLOW=1), the prior tag "" (informative) or "_weakprior" (the sensitivity
  # baseline), the sdt tag "" or "_sdt". The tagged id labels the log lines and the
  # convergence record too, so that a variant is never logged under its reference's id.
  model_tag <- les_p2_model_id(model_key, c(rt_tag, iaf_tag, les_p2_sdt_tag(), les_prior_tag()))
  message(sprintf("[p2-partA] fitting %s | %s%s%s | predictors: %s",
                  model_tag, if (gender_only) "gender-only" else "pooled",
                  if (aperiodic) " | de-confounded (specparam)" else "",
                  if (sdt) " | signal-detection (grammaticality terms)" else "",
                  paste(preds, collapse = ", ")))
  # Informative (les_p2_partA_priors) by default; LES_PRIOR_SET=weak selects the
  # weakly-informative sensitivity baseline.
  prior_set <- if (LES_PRIOR_SET() == "weak") {
    les_priors_bernoulli_weak()
  } else {
    les_p2_partA_priors(preds, sdt = sdt)
  }

  cache  <- paper2_results(model_tag)
  before_mtime <- les_p2_cache_mtime(cache)
  fit <- les_brm(
    formula = les_p2_partA_formula(preds, include_property = !gender_only, sdt = sdt),
    data    = dat,
    family  = bernoulli(),
    prior   = prior_set,
    file    = cache
  )
  sampled <- les_p2_cache_sampled(cache, before_mtime)
  if (!sampled) {
    message("[p2-partA] ", model_tag, " reloaded unchanged from its cache (no sampling); ",
            "its record keeps the fit-time date and versions")
  }

  conv <- les_check_convergence(fit, label = model_tag,
                                save_to = paper2_results(paste0(model_tag, "_convergence.rds")))
  les_posterior_summary(fit, save_to = paper2_results(paste0(model_tag, "_summary.rds")))
  # The PPC figure is a diagnostic, so its failure does not stop the fit, but it is
  # reported, and the previous run's figure is removed first so that a failure cannot
  # leave a stale figure beside a new fit.
  ppc <- paper2_figures(paste0(model_tag, "_ppc.png"))
  unlink(ppc)
  tryCatch(les_save_ppc(fit, ppc, type = "bars"),
           error = function(e) warning("[p2] ", model_tag, ": PPC failed: ",
                                       conditionMessage(e), call. = FALSE))
  # Per-fit record of the analysed sample and the fitting environment (see _config.R).
  les_p2_write_fit_meta(dat, model_tag, paper2_results(paste0(model_tag, "_fitmeta.rds")),
                        inputs = inputs, sampled = sampled, fit = fit, cache = cache,
                        dropped = dropped)

  message(sprintf("[p2-partA] %s | converged = %s | max Rhat = %.4f | divergences = %d",
                  model_tag, conv$passed, conv$max_rhat, conv$n_divergent))
  attr(fit, "les_model_tag") <- model_tag
  attr(fit, "les_sampled")   <- sampled
  invisible(fit)
}

# =============================================================================
# Entry point
# =============================================================================
# Fits the strata named on the command line (none: pooled and gender-only), then writes
# the run-level provenance record if any of them sampled.
.run <- function() {
  which <- commandArgs(trailingOnly = TRUE)
  none <- length(which) == 0
  # Default (no args) fits ONLY the raw-band models, so existing behaviour is byte-identical.
  # The de-confounded specparam variants are opt-in via the explicit aperiodic* args.
  fits <- list()
  if (none || "pooled" %in% which)
    fits$pooled <- fit_paper2_partA(gender_only = FALSE, aperiodic = FALSE)
  if (none || "gender" %in% which)
    fits$gender <- fit_paper2_partA(gender_only = TRUE,  aperiodic = FALSE)
  if ("aperiodic" %in% which)
    fits$aperiodic <- fit_paper2_partA(gender_only = FALSE, aperiodic = TRUE)
  if ("aperiodic_gender" %in% which)
    fits$aperiodic_gender <- fit_paper2_partA(gender_only = TRUE, aperiodic = TRUE)
  sampled <- unlist(lapply(fits, function(f) {
    if (isTRUE(attr(f, "les_sampled"))) attr(f, "les_model_tag") else NULL
  }), use.names = FALSE)
  # Record the environment that actually produced these fits (see 04_provenance.R), and
  # name them in a models_sampled row. The file is untagged, so a sensitivity run that
  # samples leaves it describing that run unless LES_PROVENANCE_SKIP=1 is set; the per-fit
  # records above are written regardless. A run in which every fit was reloaded from its
  # cache produced no fit, and leaves the file as the fitting run wrote it, so that the
  # manuscript does not date the reported models to a re-run.
  if (identical(Sys.getenv("LES_PROVENANCE_SKIP"), "1")) {
    message("[p2-partA] LES_PROVENANCE_SKIP=1: results/_provenance.csv left as it was")
  } else if (!length(sampled)) {
    message("[p2-partA] no model sampled in this run, so results/_provenance.csv is left ",
            "as the fitting run wrote it")
  } else {
    # Not wrapped in try(): a provenance record that fails to write should fail the job
    # loudly, not leave the previous run's record describing these fits.
    les_write_provenance(paper2_results(), seeds = list(LES_SEED = LES_SEED),
                         extra = list(models_sampled = paste(sampled, collapse = "; ")))
  }
  message("[p2-partA] done.")
}

if (sys.nframe() == 0L) .run()
