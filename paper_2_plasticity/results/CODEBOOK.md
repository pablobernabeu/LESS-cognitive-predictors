# Codebook for `paper_2_plasticity/results`

This file is machine-written by `_shared/R/write_codebook.R` and is not edited by hand. It lists every manuscript-facing CSV in this folder and, for each column, the R class that `read.csv()` infers from the first 200 rows (a column that is entirely NA within those rows reads as `logical`), a description taken from `_shared/R/codebook_descriptions.csv`, and the script that writes the file. To regenerate it after pulling the CSVs from the cluster, run `Rscript _shared/R/write_codebook.R` from the project root. Descriptions are added or corrected in `_shared/R/codebook_descriptions.csv`; a column still marked `(description pending)` needs one. The row counts are those of the files present when the codebook was generated.

## `07_aperiodic_features.csv`

60 data row(s), 16 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `participant_lab_ID` | integer | Lab ID parsed from the resting-state file name ('<id>_RS_eyes_closed.vhdr'). One row per decomposed eyes-closed recording. | paper_2_plasticity/scripts/07_extract_aperiodic.R |
| `session` | integer | Session of the recording, parsed from its folder name and kept only when it is in LES_P2_NEURAL_SESSIONS (2 or 6). Only Session 2 was recorded. | paper_2_plasticity/scripts/07_extract_aperiodic.R |
| `condition` | character | Resting-state condition decomposed, always 'eyes_closed' (LES_AP_CONDITION). | paper_2_plasticity/scripts/07_extract_aperiodic.R |
| `aperiodic_offset` | numeric | Offset of the aperiodic fit to the log10 Welch power spectrum averaged over the occipito-parietal channels (O1, Oz, O2, P3, Pz, P4, P7, P8), fitted over 2 to 40 Hz and refitted after the fitted peaks are removed: the log10 power at 1 Hz in log10 P(f) = offset - exponent * log10 f. | paper_2_plasticity/scripts/07_extract_aperiodic.R |
| `aperiodic_exponent` | numeric | Exponent of that fit (the slope of log10 power against log10 frequency, sign reversed). | paper_2_plasticity/scripts/07_extract_aperiodic.R |
| `aperiodic_knee` | logical | Knee of the aperiodic fit. NA throughout this file, which holds the fixed (knee-free) decomposition. The knee-mode sensitivity run writes 07_aperiodic_features_knee.csv. | paper_2_plasticity/scripts/07_extract_aperiodic.R |
| `r_squared` | numeric | R-squared of the full model (aperiodic fit plus Gaussian peaks) against the observed log10 power over the fit range. | paper_2_plasticity/scripts/07_extract_aperiodic.R |
| `fit_error` | numeric | Root mean squared error of that model, in log10 power. | paper_2_plasticity/scripts/07_extract_aperiodic.R |
| `n_peaks` | integer | Number of Gaussian peaks fitted to the flattened spectrum, at most 6. | paper_2_plasticity/scripts/07_extract_aperiodic.R |
| `theta_adj` | numeric | Oscillation-adjusted theta power: the summed heights, in log10 power above the flattened spectrum, of the fitted peaks centred in 4 to 8 Hz. It is 0 when no peak is centred in the band. | paper_2_plasticity/scripts/07_extract_aperiodic.R |
| `alpha_adj` | numeric | Oscillation-adjusted alpha power, defined as for theta_adj over 8 to 13 Hz. | paper_2_plasticity/scripts/07_extract_aperiodic.R |
| `beta_adj` | numeric | Oscillation-adjusted beta power, defined as for theta_adj over 13 to 30 Hz. | paper_2_plasticity/scripts/07_extract_aperiodic.R |
| `specparam_iaf` | numeric | Centre frequency in Hz of the tallest fitted peak centred within the 7 to 13 Hz individual-alpha search window (LES_P2_IAF_SEARCH_HZ). NA when no peak is fitted there. | paper_2_plasticity/scripts/07_extract_aperiodic.R |
| `theta_raw` | numeric | Absolute theta power in squared microvolts: the same occipito-parietal Welch spectrum integrated over 4 to 8 Hz by the trapezoidal rule, the reduction step 03 uses. | paper_2_plasticity/scripts/07_extract_aperiodic.R |
| `alpha_raw` | numeric | Absolute alpha power, computed as for theta_raw over 8 to 13 Hz. | paper_2_plasticity/scripts/07_extract_aperiodic.R |
| `beta_raw` | numeric | Absolute beta power, computed as for theta_raw over 13 to 30 Hz. | paper_2_plasticity/scripts/07_extract_aperiodic.R |

## `_accuracy_trajectory_descriptives.csv`

650 data row(s), 8 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `level` | character | Aggregation level of the row: 'group_cell' (session x property x mini-language), 'participant_cell' (participant x session x property x mini-language) or 'participant' (participant x session, properties pooled). | paper_2_plasticity/scripts/10_extract_descriptives.R |
| `session` | integer | ERP session (2, 3, 4 or 6). | paper_2_plasticity/scripts/10_extract_descriptives.R |
| `grammatical_property` | character | snake_case property key; NA on 'participant' rows. | paper_2_plasticity/scripts/10_extract_descriptives.R |
| `mini_language` | character | 'Mini-English' or 'Mini-Norwegian'. | paper_2_plasticity/scripts/10_extract_descriptives.R |
| `participant_lab_ID` | integer | Lab ID; NA on 'group_cell' rows. | paper_2_plasticity/scripts/10_extract_descriptives.R |
| `n` | integer | Scored judgement trials in the cell; on 'group_cell' rows the sum over participants. | paper_2_plasticity/scripts/10_extract_descriptives.R |
| `mean_accuracy` | numeric | Proportion of correct judgements; on 'group_cell' rows the mean of the participant means. | paper_2_plasticity/scripts/10_extract_descriptives.R |
| `se` | numeric | Standard error: on 'group_cell' rows the SD of the participant means divided by the square root of the number of participants; on participant rows the binomial sqrt(p (1 - p) / n). | paper_2_plasticity/scripts/10_extract_descriptives.R |

## `_aperiodic_filter_sensitivity.csv`

59 data row(s), 13 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `participant_lab_ID` | integer | Lab ID. One row per participant with an eyes-closed resting-state spectrum. The table compares script 07's decomposition of each spectrum as recorded (which reproduces 07_aperiodic_features.csv) with the same decomposition after the offline low-pass's power response is divided out. | paper_2_plasticity/scripts/12_extract_gamma_attenuation.R |
| `aperiodic_exponent_recorded` | numeric | Aperiodic exponent from 07's decomposition of the spectrum as recorded (the reported value). | paper_2_plasticity/scripts/12_extract_gamma_attenuation.R |
| `aperiodic_offset_recorded` | numeric | Aperiodic offset from the same decomposition (log10 power at 1 Hz). | paper_2_plasticity/scripts/12_extract_gamma_attenuation.R |
| `alpha_adj_recorded` | numeric | Summed height above the aperiodic fit of the peaks centred in the alpha band (log10 power), as 07's alpha_adj. | paper_2_plasticity/scripts/12_extract_gamma_attenuation.R |
| `n_peaks_recorded` | integer | Number of peaks fitted. | paper_2_plasticity/scripts/12_extract_gamma_attenuation.R |
| `theta_peak_recorded` | logical | TRUE when a peak was fitted in the theta band (07's theta_adj above 0). | paper_2_plasticity/scripts/12_extract_gamma_attenuation.R |
| `beta_peak_recorded` | logical | TRUE when a peak was fitted in the beta band (07's beta_adj above 0). | paper_2_plasticity/scripts/12_extract_gamma_attenuation.R |
| `aperiodic_exponent_corrected` | numeric | Aperiodic exponent from the same decomposition of the spectrum divided by the low-pass's power response (Analyzer's realised filter; see the header of script 12). | paper_2_plasticity/scripts/12_extract_gamma_attenuation.R |
| `aperiodic_offset_corrected` | numeric | Aperiodic offset of the filter-corrected decomposition. | paper_2_plasticity/scripts/12_extract_gamma_attenuation.R |
| `alpha_adj_corrected` | numeric | Alpha peak height of the filter-corrected decomposition. | paper_2_plasticity/scripts/12_extract_gamma_attenuation.R |
| `n_peaks_corrected` | integer | Number of peaks fitted in the filter-corrected decomposition. | paper_2_plasticity/scripts/12_extract_gamma_attenuation.R |
| `theta_peak_corrected` | logical | TRUE when the filter-corrected decomposition fits a theta peak. | paper_2_plasticity/scripts/12_extract_gamma_attenuation.R |
| `beta_peak_corrected` | logical | TRUE when the filter-corrected decomposition fits a beta peak. | paper_2_plasticity/scripts/12_extract_gamma_attenuation.R |

## `_aperiodic_kfold_compare.csv`

2 data row(s), 13 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `stratum` | character | 'pooled' (the three properties) or 'gender' (gender agreement only). One row per stratum. | paper_2_plasticity/scripts/09c_compare_aperiodic_grouped.R |
| `raw_model` | character | Id of the raw band-power model refitted on the common sample ('<id>_commonsample'). | paper_2_plasticity/scripts/09c_compare_aperiodic_grouped.R |
| `aperiodic_model` | character | Id of the specparam (aperiodic) model. | paper_2_plasticity/scripts/09c_compare_aperiodic_grouped.R |
| `criterion` | character | 'participant-grouped K-fold'. | paper_2_plasticity/scripts/09c_compare_aperiodic_grouped.R |
| `k` | integer | Number of participant folds. | paper_2_plasticity/scripts/09c_compare_aperiodic_grouped.R |
| `n_obs` | integer | Judgement trials in the common sample. | paper_2_plasticity/scripts/09c_compare_aperiodic_grouped.R |
| `n_participants` | integer | Participants in the common sample. | paper_2_plasticity/scripts/09c_compare_aperiodic_grouped.R |
| `elpd_diff_aperiodic_minus_raw` | numeric | Difference in K-fold expected log pointwise predictive density, aperiodic minus raw, summed over trials; positive favours the aperiodic model. | paper_2_plasticity/scripts/09c_compare_aperiodic_grouped.R |
| `se_diff` | numeric | Participant-clustered standard error of the difference: the square root of n_participants times the SD of the per-participant sums of the pointwise differences. | paper_2_plasticity/scripts/09c_compare_aperiodic_grouped.R |
| `se_naive_independent` | numeric | Standard error from loo::loo_compare, which treats trials as independent. | paper_2_plasticity/scripts/09c_compare_aperiodic_grouped.R |
| `se_inflation_from_clustering` | numeric | se_diff divided by se_naive_independent. | paper_2_plasticity/scripts/09c_compare_aperiodic_grouped.R |
| `preferred_model` | character | 'aperiodic' or 'raw' when \|elpd_diff\| exceeds twice se_diff, otherwise 'neither clearly preferred (\|elpd_diff\| <= 2*clustered SE)'. | paper_2_plasticity/scripts/09c_compare_aperiodic_grouped.R |
| `seed` | integer | Seed of the refits (LES_SEED), passed to every fold's sampler and set before kfold(). | paper_2_plasticity/scripts/09c_compare_aperiodic_grouped.R |

## `_aperiodic_kfold_compare_stroop_noscreen.csv`

2 data row(s), 13 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `stratum` | character | Frozen copy of _aperiodic_kfold_compare.csv as committed at 724d946 (17 October 2026), from the fits on the unscreened Stroop index, kept for the sensitivity analysis of the Stroop screen (ISSUES.md G10-01); no stage writes it. 'pooled' (the three properties) or 'gender' (gender agreement only). One row per stratum. | paper_2_plasticity/scripts/09c_compare_aperiodic_grouped.R |
| `raw_model` | character | Id of the raw band-power model refitted on the common sample ('<id>_commonsample'). | paper_2_plasticity/scripts/09c_compare_aperiodic_grouped.R |
| `aperiodic_model` | character | Id of the specparam (aperiodic) model. | paper_2_plasticity/scripts/09c_compare_aperiodic_grouped.R |
| `criterion` | character | 'participant-grouped K-fold'. | paper_2_plasticity/scripts/09c_compare_aperiodic_grouped.R |
| `k` | integer | Number of participant folds. | paper_2_plasticity/scripts/09c_compare_aperiodic_grouped.R |
| `n_obs` | integer | Judgement trials in the common sample. | paper_2_plasticity/scripts/09c_compare_aperiodic_grouped.R |
| `n_participants` | integer | Participants in the common sample. | paper_2_plasticity/scripts/09c_compare_aperiodic_grouped.R |
| `elpd_diff_aperiodic_minus_raw` | numeric | Difference in K-fold expected log pointwise predictive density, aperiodic minus raw, summed over trials; positive favours the aperiodic model. | paper_2_plasticity/scripts/09c_compare_aperiodic_grouped.R |
| `se_diff` | numeric | Participant-clustered standard error of the difference: the square root of n_participants times the SD of the per-participant sums of the pointwise differences. | paper_2_plasticity/scripts/09c_compare_aperiodic_grouped.R |
| `se_naive_independent` | numeric | Standard error from loo::loo_compare, which treats trials as independent. | paper_2_plasticity/scripts/09c_compare_aperiodic_grouped.R |
| `se_inflation_from_clustering` | numeric | se_diff divided by se_naive_independent. | paper_2_plasticity/scripts/09c_compare_aperiodic_grouped.R |
| `preferred_model` | character | 'aperiodic' or 'raw' when \|elpd_diff\| exceeds twice se_diff, otherwise 'neither clearly preferred (\|elpd_diff\| <= 2*clustered SE)'. | paper_2_plasticity/scripts/09c_compare_aperiodic_grouped.R |
| `seed` | integer | Seed of the refits (LES_SEED), passed to every fold's sampler and set before kfold(). | paper_2_plasticity/scripts/09c_compare_aperiodic_grouped.R |

## `_aperiodic_loo_compare.csv`

2 data row(s), 8 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `stratum` | character | 'pooled' (the three properties) or 'gender' (gender agreement only). One row per stratum. | paper_2_plasticity/scripts/09b_compare_aperiodic_commonsample.R |
| `raw_model` | character | Id of the raw band-power model refitted on the common sample ('<id>_commonsample'), the model the comparison scores. | paper_2_plasticity/scripts/09b_compare_aperiodic_commonsample.R |
| `aperiodic_model` | character | Id of the specparam (aperiodic) model. | paper_2_plasticity/scripts/09b_compare_aperiodic_commonsample.R |
| `n_obs` | integer | Judgement trials in the common sample. | paper_2_plasticity/scripts/09b_compare_aperiodic_commonsample.R |
| `n_participants` | integer | Participants in the common sample. | paper_2_plasticity/scripts/09b_compare_aperiodic_commonsample.R |
| `elpd_diff_aperiodic_minus_raw` | numeric | Difference in PSIS-LOO expected log pointwise predictive density, aperiodic minus raw, on identical observations; positive favours the aperiodic model. | paper_2_plasticity/scripts/09b_compare_aperiodic_commonsample.R |
| `se_diff` | numeric | Standard error of the difference from loo::loo_compare. | paper_2_plasticity/scripts/09b_compare_aperiodic_commonsample.R |
| `preferred_model` | character | 'aperiodic' or 'raw' when \|elpd_diff\| exceeds twice se_diff, otherwise 'neither clearly preferred (\|elpd_diff\| <= 2*SE)'. | paper_2_plasticity/scripts/09b_compare_aperiodic_commonsample.R |

## `_attainment.csv`

2 data row(s), 5 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `model` | character | Raw band-power Part A model: 'p2_predictive_trajectory' or 'p2_predictive_trajectory_gender'. One row per model. | paper_2_plasticity/scripts/06_summaries.R |
| `quantity` | character | 'end_training_attainment_accuracy'. | paper_2_plasticity/scripts/06_summaries.R |
| `median` | numeric | Posterior median of the population-level expected judgement accuracy (proportion correct) at the maximum z_session_time, with every predictor at 0 (its mean) and averaged over properties. | paper_2_plasticity/scripts/06_summaries.R |
| `ci_low` | numeric | 2.5th percentile of that posterior (lower bound of the equal-tailed 95% credible interval). | paper_2_plasticity/scripts/06_summaries.R |
| `ci_high` | numeric | 97.5th percentile of that posterior (upper bound of the equal-tailed 95% credible interval). | paper_2_plasticity/scripts/06_summaries.R |

## `_cognitive_descriptives.csv`

6 data row(s), 8 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `session` | integer | 1 (baseline) or 5 (post-training). One row per session x index. | paper_2_plasticity/scripts/10_extract_descriptives.R |
| `index` | character | 'digit_span' (number of correct forward and backward trials), 'stroop_interference' (mean incongruent minus congruent response time, in milliseconds) or 'asrt_learning' (mean low- minus high-probability triplet response time, in milliseconds). | paper_2_plasticity/scripts/10_extract_descriptives.R |
| `n` | integer | Participants with a value. | paper_2_plasticity/scripts/10_extract_descriptives.R |
| `mean` | numeric | Mean over those participants. | paper_2_plasticity/scripts/10_extract_descriptives.R |
| `sd` | numeric | Standard deviation over those participants. | paper_2_plasticity/scripts/10_extract_descriptives.R |
| `median` | numeric | Median over those participants. | paper_2_plasticity/scripts/10_extract_descriptives.R |
| `min` | numeric | Minimum over those participants. | paper_2_plasticity/scripts/10_extract_descriptives.R |
| `max` | numeric | Maximum over those participants. | paper_2_plasticity/scripts/10_extract_descriptives.R |

## `_commonsample_convergence.csv`

2 data row(s), 7 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `model` | character | Common-sample refit of a raw-band Part A model ('<model>_commonsample'), fitted by 09b to the observations of the corresponding aperiodic model. One row per refit. | paper_2_plasticity/scripts/09d_record_commonsample_convergence.R |
| `max_rhat` | numeric | Largest rank-normalised split R-hat over every parameter of the refit. | paper_2_plasticity/scripts/09d_record_commonsample_convergence.R |
| `min_ess_bulk` | numeric | Smallest bulk effective sample size over every parameter of the refit. | paper_2_plasticity/scripts/09d_record_commonsample_convergence.R |
| `min_ess_tail` | numeric | Smallest tail effective sample size over every parameter of the refit. | paper_2_plasticity/scripts/09d_record_commonsample_convergence.R |
| `n_divergent` | integer | Divergent transitions after warm-up, summed over chains. | paper_2_plasticity/scripts/09d_record_commonsample_convergence.R |
| `n_treedepth` | logical | Iterations that saturated max_treedepth; NA under the cmdstanr backend, where the ceiling cannot be read from the fit object. | paper_2_plasticity/scripts/09d_record_commonsample_convergence.R |
| `passed` | logical | TRUE when max_rhat < 1.01, min_ess_bulk > 400, min_ess_tail > 400 and n_divergent == 0, the criteria of the reported models. | paper_2_plasticity/scripts/09d_record_commonsample_convergence.R |

## `_flow_inconsistencies.csv`

11 data row(s), 4 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `check` | character | Name of the consistency check that fired: 'data_without_attendance:<stage>', 'non_monotonic_attendance', 'language_parity_mismatch', 'duplicate_lab_ID', 'duplicate_home_ID', 'missing_lab_ID', 'enrolled_no_attendance', 'erp_without_accuracy', 'accuracy_without_erp', 'incomplete_predictor_set' or 'flow_total_mismatch'. One row per detected inconsistency. Written to both papers by Paper 1's flow audit. | paper_1_transfer/scripts/00b_audit_participant_flow.R |
| `severity` | character | 'error', 'warning' or 'info'. | paper_1_transfer/scripts/00b_audit_participant_flow.R |
| `participant_lab_ID` | integer | Lab ID of the participant concerned; NA for 'flow_total_mismatch', which is a property of a stage. | paper_1_transfer/scripts/00b_audit_participant_flow.R |
| `detail` | character | Free-text statement of the inconsistency. | paper_1_transfer/scripts/00b_audit_participant_flow.R |

## `_gamma_attenuation.csv`

59 data row(s), 6 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `participant_lab_ID` | integer | Lab ID. One row per participant with an eyes-closed resting-state spectrum. | paper_2_plasticity/scripts/12_extract_gamma_attenuation.R |
| `background_offset` | numeric | Offset of the aperiodic background: a single robust fixed-mode fit (no peak-removal refit, so not 07's parameters) to the eyes-closed occipito-parietal spectrum divided by the low-pass power response, over 2 to 40 Hz; the log10 power at 1 Hz in log10 P(f) = offset - exponent * log10 f. | paper_2_plasticity/scripts/12_extract_gamma_attenuation.R |
| `background_exponent` | numeric | Exponent of that fit (the slope of log10 power against log10 frequency, sign reversed). | paper_2_plasticity/scripts/12_extract_gamma_attenuation.R |
| `retained_fraction` | numeric | Share of that background's 30 to 45 Hz power the offline low-pass passes: Analyzer's zero-phase filter, realised as a second-order Butterworth run forwards and backwards with a 37.15 Hz single-pass cutoff (-3 dB at 30 Hz). | paper_2_plasticity/scripts/12_extract_gamma_attenuation.R |
| `observed_over_transmitted` | numeric | Observed 30 to 45 Hz power divided by the power the filter would pass of that background. | paper_2_plasticity/scripts/12_extract_gamma_attenuation.R |
| `observed_over_transmitted_passband` | numeric | The same ratio with the background fitted to the uncorrected spectrum over 2 to 18 Hz, where the filter passes at least 90% of the power. | paper_2_plasticity/scripts/12_extract_gamma_attenuation.R |

## `_participant_matrix.csv`

65 data row(s), 15 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `participant_lab_ID` | integer | Integer lab ID from the participant key. One row per participant in the key. Written to both papers by Paper 1's flow audit. | paper_1_transfer/scripts/00b_audit_participant_flow.R |
| `participant_home_ID` | character | Home (online-battery) ID string from the participant key. | paper_1_transfer/scripts/00b_audit_participant_flow.R |
| `language_recorded` | character | Mini-language recorded in the participant key: 'Mini-English' or 'Mini-Norwegian'. | paper_1_transfer/scripts/00b_audit_participant_flow.R |
| `attended_S1` | logical | TRUE when the Session-1 date cell in the participant key is filled. | paper_1_transfer/scripts/00b_audit_participant_flow.R |
| `attended_S2` | logical | TRUE when the Session-2 date cell in the participant key is filled. | paper_1_transfer/scripts/00b_audit_participant_flow.R |
| `attended_S3` | logical | TRUE when the Session-3 date cell in the participant key is filled. | paper_1_transfer/scripts/00b_audit_participant_flow.R |
| `attended_S4` | logical | TRUE when the Session-4 date cell in the participant key is filled. | paper_1_transfer/scripts/00b_audit_participant_flow.R |
| `attended_S5` | logical | TRUE when the Session-5 date cell in the participant key is filled. | paper_1_transfer/scripts/00b_audit_participant_flow.R |
| `attended_S6` | logical | TRUE when the Session-6 date cell in the participant key is filled. | paper_1_transfer/scripts/00b_audit_participant_flow.R |
| `usable_accuracy` | logical | TRUE when the participant appears in any accuracy_<property>.rds (Paper 1 judgement data). | paper_1_transfer/scripts/00b_audit_participant_flow.R |
| `usable_erp` | logical | TRUE when the participant appears in EEG_trial_count_per_condition.csv, in any grammaticality category. | paper_1_transfer/scripts/00b_audit_participant_flow.R |
| `battery_baseline` | logical | TRUE when at least one Session-1 cognitive index is present. | paper_1_transfer/scripts/00b_audit_participant_flow.R |
| `trajectory` | logical | TRUE when the participant appears in learning_trajectory.rds. | paper_1_transfer/scripts/00b_audit_participant_flow.R |
| `joint_predictor` | logical | TRUE when both battery_baseline and trajectory hold. | paper_1_transfer/scripts/00b_audit_participant_flow.R |
| `usable_rseeg` | logical | TRUE when joint_predictor holds and the eyes-closed resting-state record carries every band power and the IAF. | paper_1_transfer/scripts/00b_audit_participant_flow.R |

## `_participants.csv`

18 data row(s), 7 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `metric` | character | Name of the demographic quantity: n_enrolled, n_mini_english, n_mini_norwegian, n_lhq3, age_years, sex_female, sex_male, sex_nonbinary, sex_undisclosed, hand_right, hand_left, hand_reported_n, eng_aoa_listen, eng_aoa_4mod, eng_years, eng_l2_proficiency, multilingual_diversity, n_other_language. The sex_* rows count the answers to the LHQ3 Gender item, which records self-reported gender, not sex; the keys keep their earlier names (ISSUES.md G04-25). One row per metric, computed over the analysed participants with an LHQ3 record unless the note says otherwise. Written to both papers by Paper 1's participant extractor. | paper_1_transfer/scripts/00_extract_participants.R |
| `value` | numeric | A count for the n_*, sex_* and hand_* rows; the mean over participants with a value for the continuous rows (years for age_years, eng_aoa_listen, eng_aoa_4mod and eng_years; a 0 to 1 self-rating for eng_l2_proficiency; the LHQ3 score for multilingual_diversity). | paper_1_transfer/scripts/00_extract_participants.R |
| `sd` | numeric | Standard deviation across participants for the continuous rows; NA for counts. | paper_1_transfer/scripts/00_extract_participants.R |
| `n` | integer | Denominator: participants with a value (continuous rows) or the reference count of a count row (n_lhq3 for the sex rows, participants with a handedness response for the hand rows); NA where no denominator is stated. | paper_1_transfer/scripts/00_extract_participants.R |
| `vmin` | numeric | Minimum across participants for the continuous rows; NA for counts. | paper_1_transfer/scripts/00_extract_participants.R |
| `vmax` | numeric | Maximum across participants for the continuous rows; NA for counts. | paper_1_transfer/scripts/00_extract_participants.R |
| `note` | character | Source and definition of the metric. | paper_1_transfer/scripts/00_extract_participants.R |

## `_participants_other_languages.csv`

8 data row(s), 2 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `language` | character | A language named in LHQ3 item 7 beyond Norwegian and English, with any parenthetical qualifier dropped and in title case. One row per language, ordered by n_participants. Written to both papers by Paper 1's participant extractor. | paper_1_transfer/scripts/00_extract_participants.R |
| `n_participants` | integer | Distinct analysed participants naming that language. | paper_1_transfer/scripts/00_extract_participants.R |

## `_pooled_convergence.csv`

16 data row(s), 7 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `model` | character | Model id from the artefact file name: the Part A trajectory models 'p2_predictive_trajectory', 'p2_predictive_trajectory_gender', 'p2_predictive_trajectory_aperiodic' and 'p2_predictive_trajectory_aperiodic_gender' (with '_weakprior' for the weak-prior sensitivity fits, '_sdt' for the signal-detection refits and '_iafres' for the IAF-resolved gender-agreement refit) and the Part B pre/post models 'p2_cognition_prepost_<index>' and 'p2_cognition_prepost_joint' (with '_signaligned' for the sign-aligned variant). One row per fitted model. | paper_2_plasticity/scripts/06_summaries.R |
| `max_rhat` | numeric | Largest rank-normalised split R-hat over every parameter of the fit. | paper_2_plasticity/scripts/06_summaries.R |
| `min_ess_bulk` | numeric | Smallest bulk effective sample size over every parameter of the fit. | paper_2_plasticity/scripts/06_summaries.R |
| `min_ess_tail` | numeric | Smallest tail effective sample size over every parameter of the fit. | paper_2_plasticity/scripts/06_summaries.R |
| `n_divergent` | integer | Divergent transitions after warm-up, summed over chains. | paper_2_plasticity/scripts/06_summaries.R |
| `n_treedepth` | logical | Iterations that saturated max_treedepth; NA under the cmdstanr backend, where the ceiling cannot be read from the fit object. | paper_2_plasticity/scripts/06_summaries.R |
| `passed` | logical | TRUE when max_rhat < 1.01, min_ess_bulk > 400, min_ess_tail > 400 and n_divergent == 0. | paper_2_plasticity/scripts/06_summaries.R |

## `_pooled_fit_metadata.csv`

18 data row(s), 17 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `model_tag` | character | Full artefact name without the '_fitmeta.rds' suffix, so every variant tag is visible. One row per fit record. | paper_2_plasticity/scripts/06_summaries.R |
| `model` | character | Model id recorded at fit time. | paper_2_plasticity/scripts/06_summaries.R |
| `n_obs` | integer | Rows of the data frame passed to brms after listwise deletion. | paper_2_plasticity/scripts/06_summaries.R |
| `n_participants` | integer | Distinct participants in that data frame. | paper_2_plasticity/scripts/06_summaries.R |
| `prior_set` | character | Value of LES_PRIOR_SET at fit time: 'informative' (Part A's default) or 'weak' (Part B by design, or Part A's sensitivity baseline). | paper_2_plasticity/scripts/06_summaries.R |
| `input_md5` | character | MD5 digests of the upstream files the fit read, as 'name=md5;name=md5', taken immediately before the fitting script read them; NA in records written before 16 September 2026. | paper_2_plasticity/scripts/06_summaries.R |
| `excluded_participants` | integer | Protocol-deviation exclusions in force when the record was written, as sorted comma-separated lab IDs (LES_P1_PROTOCOL_DEVIATION). | paper_2_plasticity/scripts/06_summaries.R |
| `listwise_dropped` | character | Participants that listwise deletion removed entirely from the fitted data, each with the columns it lacked, as '<id> [<column> <column>]' joined by '; ' (for example '18 [z_stroop]'). Empty when nobody was removed. NA for fits whose script does not record it (the Part B fits of step 5 and the common-sample refits of step 9b) and in records written before 3 October 2026. | paper_2_plasticity/scripts/06_summaries.R |
| `r_version` | character | R version loaded by the fitting process. | paper_2_plasticity/scripts/06_summaries.R |
| `brms_version` | character | brms version loaded by the fitting process. | paper_2_plasticity/scripts/06_summaries.R |
| `cmdstanr_version` | character | cmdstanr version loaded by the fitting process. | paper_2_plasticity/scripts/06_summaries.R |
| `cmdstan_version` | character | CmdStan version reported by cmdstanr::cmdstan_version(); NA when that call failed. | paper_2_plasticity/scripts/06_summaries.R |
| `fitted_utc` | character | UTC timestamp at which the fit record was written. | paper_2_plasticity/scripts/06_summaries.R |
| `fit_record` | character | Where the fit-time fields (fitted_utc and the four version fields) come from. 'sampled' means the run that wrote the record sampled the fit, 'reloaded' that brms reloaded the cached fit unchanged and the fields were carried over from the sampling run's record, and 'recovered' that a reloaded fit had no earlier record, so the versions come from the stamp brms stores in the fit, fitted_utc from the cache file's modification time (an upper bound) and r_version is NA. NA in records written before 3 October 2026. | paper_2_plasticity/scripts/06_summaries.R |
| `reference_model` | character | The model whose sample a tagged variant is checked against: the tag with every variant suffix (_weakprior, _iafres, _signaligned, _commonsample, _sdt) removed; the tag itself for a reference model. | paper_2_plasticity/scripts/06_summaries.R |
| `vintage_ok` | logical | TRUE when the fit passes the vintage gate of 06_summaries.R (a fit-time record, the current exclusions, unchanged inputs, and for a variant a passing reference with a consistent sample), so its artefacts are pooled; FALSE leaves it out of every pooled table. | paper_2_plasticity/scripts/06_summaries.R |
| `vintage_note` | logical | Why the gate rejected the fit; empty when vintage_ok is TRUE. | paper_2_plasticity/scripts/06_summaries.R |

## `_pooled_fit_metadata_rtscreen.csv`

16 data row(s), 17 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `model_tag` | character | Frozen copy of _pooled_fit_metadata.csv as committed at 933279c (19 October 2026), from the Part A fits on the judgement trials of the legacy (200, 4000) ms reaction-time screen, with the screened Stroop index, kept for the sensitivity analysis of that screen and as the like-for-like reference of the Stroop comparison (ISSUES.md G06-03; supplement S9); no stage writes it. Full artefact name without the '_fitmeta.rds' suffix, so every variant tag is visible. One row per fit record. | paper_2_plasticity/scripts/06_summaries.R |
| `model` | character | Model id recorded at fit time. | paper_2_plasticity/scripts/06_summaries.R |
| `n_obs` | integer | Rows of the data frame passed to brms after listwise deletion. | paper_2_plasticity/scripts/06_summaries.R |
| `n_participants` | integer | Distinct participants in that data frame. | paper_2_plasticity/scripts/06_summaries.R |
| `prior_set` | character | Value of LES_PRIOR_SET at fit time: 'informative' (Part A's default) or 'weak' (Part B by design, or Part A's sensitivity baseline). | paper_2_plasticity/scripts/06_summaries.R |
| `input_md5` | character | MD5 digests of the upstream files the fit read, as 'name=md5;name=md5', taken immediately before the fitting script read them; NA in records written before 16 September 2026. | paper_2_plasticity/scripts/06_summaries.R |
| `excluded_participants` | integer | Protocol-deviation exclusions in force when the record was written, as sorted comma-separated lab IDs (LES_P1_PROTOCOL_DEVIATION). | paper_2_plasticity/scripts/06_summaries.R |
| `listwise_dropped` | character | Participants that listwise deletion removed entirely from the fitted data, each with the columns it lacked, as '<id> [<column> <column>]' joined by '; ' (for example '18 [z_stroop]'). Empty when nobody was removed. NA for fits whose script does not record it (the Part B fits of step 5 and the common-sample refits of step 9b) and in records written before 3 October 2026. | paper_2_plasticity/scripts/06_summaries.R |
| `r_version` | character | R version loaded by the fitting process. | paper_2_plasticity/scripts/06_summaries.R |
| `brms_version` | character | brms version loaded by the fitting process. | paper_2_plasticity/scripts/06_summaries.R |
| `cmdstanr_version` | character | cmdstanr version loaded by the fitting process. | paper_2_plasticity/scripts/06_summaries.R |
| `cmdstan_version` | character | CmdStan version reported by cmdstanr::cmdstan_version(); NA when that call failed. | paper_2_plasticity/scripts/06_summaries.R |
| `fitted_utc` | character | UTC timestamp at which the fit record was written. | paper_2_plasticity/scripts/06_summaries.R |
| `fit_record` | character | Where the fit-time fields (fitted_utc and the four version fields) come from. 'sampled' means the run that wrote the record sampled the fit, 'reloaded' that brms reloaded the cached fit unchanged and the fields were carried over from the sampling run's record, and 'recovered' that a reloaded fit had no earlier record, so the versions come from the stamp brms stores in the fit, fitted_utc from the cache file's modification time (an upper bound) and r_version is NA. NA in records written before 3 October 2026. | paper_2_plasticity/scripts/06_summaries.R |
| `reference_model` | character | The model whose sample a tagged variant is checked against: the tag with every variant suffix (_weakprior, _iafres, _signaligned, _commonsample, _sdt) removed; the tag itself for a reference model. | paper_2_plasticity/scripts/06_summaries.R |
| `vintage_ok` | logical | TRUE when the fit passes the vintage gate of 06_summaries.R (a fit-time record, the current exclusions, unchanged inputs, and for a variant a passing reference with a consistent sample), so its artefacts are pooled; FALSE leaves it out of every pooled table. | paper_2_plasticity/scripts/06_summaries.R |
| `vintage_note` | logical | Why the gate rejected the fit; empty when vintage_ok is TRUE. | paper_2_plasticity/scripts/06_summaries.R |

## `_pooled_fit_metadata_stroop_noscreen.csv`

16 data row(s), 17 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `model_tag` | character | Frozen copy of _pooled_fit_metadata.csv as committed at 724d946 (17 October 2026), from the fits on the unscreened Stroop index, kept for the sensitivity analysis of the Stroop screen (ISSUES.md G10-01); no stage writes it. Full artefact name without the '_fitmeta.rds' suffix, so every variant tag is visible. One row per fit record. | paper_2_plasticity/scripts/06_summaries.R |
| `model` | character | Model id recorded at fit time. | paper_2_plasticity/scripts/06_summaries.R |
| `n_obs` | integer | Rows of the data frame passed to brms after listwise deletion. | paper_2_plasticity/scripts/06_summaries.R |
| `n_participants` | integer | Distinct participants in that data frame. | paper_2_plasticity/scripts/06_summaries.R |
| `prior_set` | character | Value of LES_PRIOR_SET at fit time: 'informative' (Part A's default) or 'weak' (Part B by design, or Part A's sensitivity baseline). | paper_2_plasticity/scripts/06_summaries.R |
| `input_md5` | character | MD5 digests of the upstream files the fit read, as 'name=md5;name=md5', taken immediately before the fitting script read them; NA in records written before 16 September 2026. | paper_2_plasticity/scripts/06_summaries.R |
| `excluded_participants` | integer | Protocol-deviation exclusions in force when the record was written, as sorted comma-separated lab IDs (LES_P1_PROTOCOL_DEVIATION). | paper_2_plasticity/scripts/06_summaries.R |
| `r_version` | character | R version loaded by the fitting process. | paper_2_plasticity/scripts/06_summaries.R |
| `brms_version` | character | brms version loaded by the fitting process. | paper_2_plasticity/scripts/06_summaries.R |
| `cmdstanr_version` | character | cmdstanr version loaded by the fitting process. | paper_2_plasticity/scripts/06_summaries.R |
| `cmdstan_version` | character | CmdStan version reported by cmdstanr::cmdstan_version(); NA when that call failed. | paper_2_plasticity/scripts/06_summaries.R |
| `fitted_utc` | character | UTC timestamp at which the fit record was written. | paper_2_plasticity/scripts/06_summaries.R |
| `listwise_dropped` | character | Participants that listwise deletion removed entirely from the fitted data, each with the columns it lacked, as '<id> [<column> <column>]' joined by '; ' (for example '18 [z_stroop]'). Empty when nobody was removed. NA for fits whose script does not record it (the Part B fits of step 5 and the common-sample refits of step 9b) and in records written before 3 October 2026. | paper_2_plasticity/scripts/06_summaries.R |
| `fit_record` | character | Where the fit-time fields (fitted_utc and the four version fields) come from. 'sampled' means the run that wrote the record sampled the fit, 'reloaded' that brms reloaded the cached fit unchanged and the fields were carried over from the sampling run's record, and 'recovered' that a reloaded fit had no earlier record, so the versions come from the stamp brms stores in the fit, fitted_utc from the cache file's modification time (an upper bound) and r_version is NA. NA in records written before 3 October 2026. | paper_2_plasticity/scripts/06_summaries.R |
| `reference_model` | character | The model whose sample a tagged variant is checked against: the tag with every variant suffix (_weakprior, _iafres, _signaligned, _commonsample, _sdt) removed; the tag itself for a reference model. | paper_2_plasticity/scripts/06_summaries.R |
| `vintage_ok` | logical | TRUE when the fit passes the vintage gate of 06_summaries.R (a fit-time record, the current exclusions, unchanged inputs, and for a variant a passing reference with a consistent sample), so its artefacts are pooled; FALSE leaves it out of every pooled table. | paper_2_plasticity/scripts/06_summaries.R |
| `vintage_note` | logical | Why the gate rejected the fit; empty when vintage_ok is TRUE. | paper_2_plasticity/scripts/06_summaries.R |

## `_pooled_posterior_summaries.csv`

302 data row(s), 6 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `parameter` | character | brms population-level term with the 'b_' prefix removed. Part A: z_session_time is the z-scored 0 to 3 growth-curve code of Sessions 2, 3, 4 and 6; z_<predictor> are the baseline predictors z-scored across participants; grammatical_property enters as treatment dummies against the reference level 'differential_object_marking'. Part B: session_prepost is -0.5 (pre) or +0.5 (post) and measure enters as dummies against the reference level 'digit_span'. One row per parameter per model. | paper_2_plasticity/scripts/06_summaries.R |
| `median` | numeric | Posterior median: on the logit scale for the Bernoulli Part A models, in SD units of the within-measure z-scored index for the Gaussian Part B models. | paper_2_plasticity/scripts/06_summaries.R |
| `ci_low` | numeric | 2.5th percentile of the posterior (lower bound of the equal-tailed 95% credible interval). | paper_2_plasticity/scripts/06_summaries.R |
| `ci_high` | numeric | 97.5th percentile of the posterior (upper bound of the equal-tailed 95% credible interval). | paper_2_plasticity/scripts/06_summaries.R |
| `pd` | numeric | Probability of direction: the larger of the posterior mass above zero and below zero. | paper_2_plasticity/scripts/06_summaries.R |
| `model` | character | Model id from the artefact file name (see _pooled_convergence.csv). | paper_2_plasticity/scripts/06_summaries.R |

## `_pooled_posterior_summaries_rtscreen.csv`

258 data row(s), 6 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `parameter` | character | Frozen copy of _pooled_posterior_summaries.csv as committed at 933279c (19 October 2026), from the Part A fits on the judgement trials of the legacy (200, 4000) ms reaction-time screen, with the screened Stroop index, kept for the sensitivity analysis of that screen and as the like-for-like reference of the Stroop comparison (ISSUES.md G06-03; supplement S9); no stage writes it. brms population-level term with the 'b_' prefix removed. Part A: z_session_time is the z-scored 0 to 3 growth-curve code of Sessions 2, 3, 4 and 6; z_<predictor> are the baseline predictors z-scored across participants; grammatical_property enters as treatment dummies against the reference level 'differential_object_marking'. Part B: session_prepost is -0.5 (pre) or +0.5 (post) and measure enters as dummies against the reference level 'digit_span'. One row per parameter per model. | paper_2_plasticity/scripts/06_summaries.R |
| `median` | numeric | Posterior median: on the logit scale for the Bernoulli Part A models, in SD units of the within-measure z-scored index for the Gaussian Part B models. | paper_2_plasticity/scripts/06_summaries.R |
| `ci_low` | numeric | 2.5th percentile of the posterior (lower bound of the equal-tailed 95% credible interval). | paper_2_plasticity/scripts/06_summaries.R |
| `ci_high` | numeric | 97.5th percentile of the posterior (upper bound of the equal-tailed 95% credible interval). | paper_2_plasticity/scripts/06_summaries.R |
| `pd` | numeric | Probability of direction: the larger of the posterior mass above zero and below zero. | paper_2_plasticity/scripts/06_summaries.R |
| `model` | character | Model id from the artefact file name (see _pooled_convergence.csv). | paper_2_plasticity/scripts/06_summaries.R |

## `_pooled_posterior_summaries_stroop_noscreen.csv`

258 data row(s), 6 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `parameter` | character | Frozen copy of _pooled_posterior_summaries.csv as committed at 724d946 (17 October 2026), from the fits on the unscreened Stroop index, kept for the sensitivity analysis of the Stroop screen (ISSUES.md G10-01); no stage writes it. brms population-level term with the 'b_' prefix removed. Part A: z_session_time is the z-scored 0 to 3 growth-curve code of Sessions 2, 3, 4 and 6; z_<predictor> are the baseline predictors z-scored across participants; grammatical_property enters as treatment dummies against the reference level 'differential_object_marking'. Part B: session_prepost is -0.5 (pre) or +0.5 (post) and measure enters as dummies against the reference level 'digit_span'. One row per parameter per model. | paper_2_plasticity/scripts/06_summaries.R |
| `median` | numeric | Posterior median: on the logit scale for the Bernoulli Part A models, in SD units of the within-measure z-scored index for the Gaussian Part B models. | paper_2_plasticity/scripts/06_summaries.R |
| `ci_low` | numeric | 2.5th percentile of the posterior (lower bound of the equal-tailed 95% credible interval). | paper_2_plasticity/scripts/06_summaries.R |
| `ci_high` | numeric | 97.5th percentile of the posterior (upper bound of the equal-tailed 95% credible interval). | paper_2_plasticity/scripts/06_summaries.R |
| `pd` | numeric | Probability of direction: the larger of the posterior mass above zero and below zero. | paper_2_plasticity/scripts/06_summaries.R |
| `model` | character | Model id from the artefact file name (see _pooled_convergence.csv). | paper_2_plasticity/scripts/06_summaries.R |

## `_predictor_correlations.csv`

81 data row(s), 4 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `var1` | character | First predictor of the pair: digit_span, stroop_interference, asrt_learning, delta, theta, alpha, beta, gamma or iaf. One row per ordered pair (81 rows). | paper_2_plasticity/scripts/10_extract_descriptives.R |
| `var2` | character | Second predictor of the pair. | paper_2_plasticity/scripts/10_extract_descriptives.R |
| `r` | numeric | Pearson correlation over the joint predictor frame (participants with a baseline battery and an eyes-closed resting-state record), pairwise complete. | paper_2_plasticity/scripts/10_extract_descriptives.R |
| `n` | integer | Participants with both values. | paper_2_plasticity/scripts/10_extract_descriptives.R |

## `_predictor_descriptives.csv`

9 data row(s), 7 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `predictor` | character | Baseline Part A predictor: 'digit_span' (correct trials), 'stroop_interference' (milliseconds), 'asrt_learning' (milliseconds), 'delta', 'theta', 'alpha', 'beta' or 'gamma' (absolute eyes-closed band power in squared microvolts, the occipito-parietal Welch power spectral density integrated over 1-4, 4-8, 8-13, 13-30 and 30-45 Hz) or 'iaf' (individual alpha frequency in Hz, the spectral peak within 7 to 13 Hz). One row per predictor over the joint predictor frame. | paper_2_plasticity/scripts/10_extract_descriptives.R |
| `n` | integer | Participants with a value. | paper_2_plasticity/scripts/10_extract_descriptives.R |
| `mean` | numeric | Mean over those participants. | paper_2_plasticity/scripts/10_extract_descriptives.R |
| `sd` | numeric | Standard deviation over those participants. | paper_2_plasticity/scripts/10_extract_descriptives.R |
| `median` | numeric | Median over those participants. | paper_2_plasticity/scripts/10_extract_descriptives.R |
| `min` | numeric | Minimum over those participants. | paper_2_plasticity/scripts/10_extract_descriptives.R |
| `max` | numeric | Maximum over those participants. | paper_2_plasticity/scripts/10_extract_descriptives.R |

## `_predictor_reliability.csv`

3 data row(s), 9 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `predictor` | character | 'digit_span', 'stroop_interference' or 'asrt_learning'. One row per predictor. | paper_2_plasticity/scripts/11_extract_predictor_reliability.R |
| `session` | integer | Session at which reliability is estimated (1, the baseline). | paper_2_plasticity/scripts/11_extract_predictor_reliability.R |
| `stroop_scoring` | character | Stroop trial policy used for the run: 'test_only' for the reported extraction or 'with_practice' for the tagged historical variant. Applies to the whole run so its three rows can be audited together. | paper_2_plasticity/scripts/11_extract_predictor_reliability.R |
| `stroop_screen` | character | Whether the Stroop index was screened for task performance ('screened', the default) or not ('unscreened', under LES_P2_STROOP_NO_SCREEN=1). | paper_2_plasticity/scripts/11_extract_predictor_reliability.R |
| `n_participants` | integer | Enrolled participants whose index could be recomputed from the trial-level data. | paper_2_plasticity/scripts/11_extract_predictor_reliability.R |
| `r_half` | numeric | Pearson correlation across participants between the index computed on two random halves of each participant's trials, averaged over the random splits. | paper_2_plasticity/scripts/11_extract_predictor_reliability.R |
| `reliability_sb` | numeric | r_half corrected to full test length by the Spearman-Brown formula, 2r / (1 + r). | paper_2_plasticity/scripts/11_extract_predictor_reliability.R |
| `n_splits` | integer | Number of random splits averaged (LES_REL_SPLITS, 500 by default). | paper_2_plasticity/scripts/11_extract_predictor_reliability.R |
| `seed` | integer | Seed the random splits were drawn under (LES_REL_SEED, 20260724 by default), so the table is reproducible. | paper_2_plasticity/scripts/11_extract_predictor_reliability.R |

## `_predictor_reliability_stroop_noscreen.csv`

3 data row(s), 8 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `predictor` | character | Frozen copy of _predictor_reliability.csv as committed at 724d946 (17 October 2026), from the fits on the unscreened Stroop index, kept for the sensitivity analysis of the Stroop screen (ISSUES.md G10-01); no stage writes it. 'digit_span', 'stroop_interference' or 'asrt_learning'. One row per predictor. | paper_2_plasticity/scripts/11_extract_predictor_reliability.R |
| `session` | integer | Session at which reliability is estimated (1, the baseline). | paper_2_plasticity/scripts/11_extract_predictor_reliability.R |
| `stroop_scoring` | character | Stroop trial policy used for the run: 'test_only' for the reported extraction or 'with_practice' for the tagged historical variant. Applies to the whole run so its three rows can be audited together. | paper_2_plasticity/scripts/11_extract_predictor_reliability.R |
| `n_participants` | integer | Enrolled participants whose index could be recomputed from the trial-level data. | paper_2_plasticity/scripts/11_extract_predictor_reliability.R |
| `r_half` | numeric | Pearson correlation across participants between the index computed on two random halves of each participant's trials, averaged over the random splits. | paper_2_plasticity/scripts/11_extract_predictor_reliability.R |
| `reliability_sb` | numeric | r_half corrected to full test length by the Spearman-Brown formula, 2r / (1 + r). | paper_2_plasticity/scripts/11_extract_predictor_reliability.R |
| `n_splits` | integer | Number of random splits averaged (LES_REL_SPLITS, 500 by default). | paper_2_plasticity/scripts/11_extract_predictor_reliability.R |
| `seed` | integer | Seed the random splits were drawn under (LES_REL_SEED, 20260724 by default), so the table is reproducible. | paper_2_plasticity/scripts/11_extract_predictor_reliability.R |

## `_predictor_reliability_stroop_withpractice.csv`

3 data row(s), 8 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `predictor` | character | As in _predictor_reliability.csv, for the superseded Stroop index that kept the practice block (LES_P2_STROOP_KEEP_PRACTICE=1). The file exists only after that variant run. | paper_2_plasticity/scripts/11_extract_predictor_reliability.R |
| `session` | integer | As in _predictor_reliability.csv. | paper_2_plasticity/scripts/11_extract_predictor_reliability.R |
| `stroop_scoring` | character | 'with_practice' for every row of this file. | paper_2_plasticity/scripts/11_extract_predictor_reliability.R |
| `n_participants` | integer | As in _predictor_reliability.csv. | paper_2_plasticity/scripts/11_extract_predictor_reliability.R |
| `r_half` | numeric | As in _predictor_reliability.csv. | paper_2_plasticity/scripts/11_extract_predictor_reliability.R |
| `reliability_sb` | numeric | As in _predictor_reliability.csv. | paper_2_plasticity/scripts/11_extract_predictor_reliability.R |
| `n_splits` | integer | As in _predictor_reliability.csv. | paper_2_plasticity/scripts/11_extract_predictor_reliability.R |
| `seed` | integer | As in _predictor_reliability.csv. | paper_2_plasticity/scripts/11_extract_predictor_reliability.R |

## `_predictor_values.csv`

507 data row(s), 3 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `participant_lab_ID` | integer | Lab ID. One row per participant x predictor with a value. | paper_2_plasticity/scripts/10_extract_descriptives.R |
| `predictor` | character | Predictor name as in _predictor_descriptives.csv. | paper_2_plasticity/scripts/10_extract_descriptives.R |
| `value` | numeric | Raw value in the units given for that predictor in _predictor_descriptives.csv. | paper_2_plasticity/scripts/10_extract_descriptives.R |

## `_prepost_ns.csv`

10 data row(s), 4 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `model` | character | Pre/post model id: 'p2_cognition_prepost_<index>' or 'p2_cognition_prepost_joint' (with '_signaligned' for the sign-aligned variant). One row per model x session. | paper_2_plasticity/scripts/06_summaries.R |
| `session` | character | 'pre' (Session 1) or 'post' (Session 5). | paper_2_plasticity/scripts/06_summaries.R |
| `n_participants` | integer | Distinct participants in the fitted data at that session. | paper_2_plasticity/scripts/06_summaries.R |
| `n_obs` | integer | Rows of the fitted data at that session: one per participant for the per-index models, one per participant x measure for the joint model. | paper_2_plasticity/scripts/06_summaries.R |

## `_prior_sensitivity.csv`

44 data row(s), 13 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `parameter` | character | brms population-level term with the 'b_' prefix removed (see _pooled_posterior_summaries.csv). One row per parameter per informative/weak model pair. Step 6 (collect_prior_sensitivity()) writes the file from each raw-band Part A fit and its '_weakprior' refit, when both pass the vintage gate and their fit records show the same sample and inputs. Its columns follow les_prior_sensitivity() in _shared/R/02_diagnostics.R. | paper_2_plasticity/scripts/06_summaries.R |
| `median_inf` | numeric | Posterior median under the informative priors, on the logit scale. | paper_2_plasticity/scripts/06_summaries.R |
| `ci_low_inf` | numeric | 2.5th percentile of the posterior under the informative priors. | paper_2_plasticity/scripts/06_summaries.R |
| `ci_high_inf` | numeric | 97.5th percentile of the posterior under the informative priors. | paper_2_plasticity/scripts/06_summaries.R |
| `pd_inf` | numeric | Probability of direction under the informative priors. | paper_2_plasticity/scripts/06_summaries.R |
| `median_weak` | numeric | Posterior median under the weakly informative priors (the '_weakprior' fit). | paper_2_plasticity/scripts/06_summaries.R |
| `ci_low_weak` | numeric | 2.5th percentile of the posterior under the weakly informative priors. | paper_2_plasticity/scripts/06_summaries.R |
| `ci_high_weak` | numeric | 97.5th percentile of the posterior under the weakly informative priors. | paper_2_plasticity/scripts/06_summaries.R |
| `pd_weak` | numeric | Probability of direction under the weakly informative priors. | paper_2_plasticity/scripts/06_summaries.R |
| `median_shift` | numeric | median_inf minus median_weak, on the logit scale. | paper_2_plasticity/scripts/06_summaries.R |
| `ci_width_inf` | numeric | ci_high_inf minus ci_low_inf. | paper_2_plasticity/scripts/06_summaries.R |
| `ci_width_weak` | numeric | ci_high_weak minus ci_low_weak. | paper_2_plasticity/scripts/06_summaries.R |
| `model` | character | Id of the informative fit: 'p2_predictive_trajectory' or 'p2_predictive_trajectory_gender'. | paper_2_plasticity/scripts/06_summaries.R |

## `_prior_specification.csv`

414 data row(s), 12 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `prior` | character | Prior distribution as brms::prior_summary() reports it, for example 'normal(0, 1)'; empty when brms uses its flat default for that class. One row per prior per model. | paper_2_plasticity/scripts/06_summaries.R |
| `class` | character | Parameter class: 'b' (population-level coefficient), 'Intercept', 'sd' (group-level standard deviation), 'sigma' (residual standard deviation) or 'L' (Cholesky factor of the group-level correlation matrix). | paper_2_plasticity/scripts/06_summaries.R |
| `coef` | character | Coefficient the prior applies to; empty for a class-wide prior. | paper_2_plasticity/scripts/06_summaries.R |
| `group` | character | Grouping factor for 'sd' and 'L' priors ('participant_lab_ID'); empty otherwise. | paper_2_plasticity/scripts/06_summaries.R |
| `resp` | logical | Response variable the prior belongs to; empty for these single-response models. | paper_2_plasticity/scripts/06_summaries.R |
| `dpar` | logical | Distributional parameter the prior belongs to; empty for these models. | paper_2_plasticity/scripts/06_summaries.R |
| `nlpar` | logical | Non-linear parameter the prior belongs to; empty for these models. | paper_2_plasticity/scripts/06_summaries.R |
| `lb` | integer | Lower bound of the parameter: 0 for 'sd' and 'sigma'; empty otherwise. | paper_2_plasticity/scripts/06_summaries.R |
| `ub` | logical | Upper bound of the parameter; empty for these models. | paper_2_plasticity/scripts/06_summaries.R |
| `tag` | logical | brms prior tag; empty for these models. | paper_2_plasticity/scripts/06_summaries.R |
| `source` | character | 'user' when the prior was set in the fitting script, 'default' when supplied by brms. | paper_2_plasticity/scripts/06_summaries.R |
| `model` | character | Model id (see _pooled_convergence.csv). | paper_2_plasticity/scripts/06_summaries.R |

## `_projpred_path.csv`

62 data row(s), 18 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `model` | character | Reference model whose forward search the row belongs to. One row per submodel size per model. Step 8 builds this file with pool_paths(), which binds every other file in the results folder whose name ends in _projpred_path.csv, so rows from different runs of step 8 or of 08b_recover_projpred_path.R can sit in one table. The manuscript does not read it. It reads the per-model files p2_<model>_projpred_path.csv. | paper_2_plasticity/scripts/08_projpred_selection.R |
| `size` | integer | Number of terms in the submodel; 0 is the intercept-only submodel. | paper_2_plasticity/scripts/08_projpred_selection.R |
| `predictor` | character | Term added at this step of the full-data forward search: '(Intercept)' at size 0; group-level terms appear as '(1 \| participant_lab_ID)' and '(z_session_time \| participant_lab_ID)'. | paper_2_plasticity/scripts/08_projpred_selection.R |
| `elpd` | numeric | Cross-validated expected log pointwise predictive density of the submodel on the response scale, summed over trials. | paper_2_plasticity/scripts/08_projpred_selection.R |
| `elpd_se` | numeric | Standard error of elpd. | paper_2_plasticity/scripts/08_projpred_selection.R |
| `elpd_diff` | numeric | elpd minus the reference model's elpd (the projpred convention); negative means worse than the reference model. | paper_2_plasticity/scripts/08_projpred_selection.R |
| `elpd_diff_se` | numeric | Standard error of elpd_diff. | paper_2_plasticity/scripts/08_projpred_selection.R |
| `acc` | numeric | Cross-validated classification accuracy (proportion of trials predicted correctly) of the submodel; NA where projpred did not return it. | paper_2_plasticity/scripts/08_projpred_selection.R |
| `acc_se` | numeric | Standard error of acc; NA where projpred did not return it. | paper_2_plasticity/scripts/08_projpred_selection.R |
| `acc_diff` | numeric | acc minus the reference model's accuracy; NA where projpred did not return it. | paper_2_plasticity/scripts/08_projpred_selection.R |
| `cv_prop_diag` | numeric | Proportion of cross-validation folds in which the predictor entered at this size occupied the same rank in the fold-wise search, a ranking-stability diagnostic; NA for path files produced without it. For the participant-level predictors, which tie once the by-participant terms are in the submodel, a high value can mean no more than that every fold broke the tie the same way (ISSUES.md G13-01). | paper_2_plasticity/scripts/08_projpred_selection.R |
| `suggested_size` | integer | Submodel size proposed by projpred::suggest_size(stat = 'elpd'): the smallest size whose elpd difference to the reference model is within one standard error of zero; repeated on every row of the model. NA when suggest_size() failed or no submodel came within one SE of the reference model. It depends on the order in which the tied participant-level predictors were supplied, so neither document reports it (ISSUES.md G13-01). | paper_2_plasticity/scripts/08_projpred_selection.R |
| `is_suggested` | logical | TRUE on the row whose size equals suggested_size. | paper_2_plasticity/scripts/08_projpred_selection.R |
| `n_folds` | integer | Participant-grouped cross-validation folds (K). | paper_2_plasticity/scripts/08_projpred_selection.R |
| `n_participants` | integer | Participants in the reference fit. | paper_2_plasticity/scripts/08_projpred_selection.R |
| `nterms_max` | integer | Maximum solution-path size the search ran to, read from the cv_varsel object: projpred's default cap of 19 for the pooled and aperiodic models, all 21 terms for the gender-agreement model. | paper_2_plasticity/scripts/08_projpred_selection.R |
| `nclusters_search` | integer | Clustered posterior draws used in the forward search (cv_varsel's nclusters). | paper_2_plasticity/scripts/08_projpred_selection.R |
| `ndraws_pred` | integer | Posterior draws used to evaluate each submodel (cv_varsel's ndraws_pred). | paper_2_plasticity/scripts/08_projpred_selection.R |

## `_provenance.csv`

38 data row(s), 3 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `component` | character | What the row records: 'R', 'platform', an R package name (brms, cmdstanr, rstan, StanHeaders, posterior, loo, projpred, bayesplot, mgcv, MASS, dplyr), 'CmdStan', 'seed:LES_SEED', and, when the file was recovered by 06b_recover_provenance.R, 'record_source', 'fits_written_utc' and 'fits_recorded'; and, in records written from October 2026, the data-handling packages (tidyr, readr, readxl, data.table, stringr, purrr), the sampling configuration (backend, threads_per_chain, chains, iter_warmup, iter_sampling, adapt_delta, max_treedepth), CXXFLAGS_OPTIM as read from CmdStan's make/local, modules (the loaded environment modules), env:<NAME> for each LES_* switch set for the run (paths left out), lockfile_check and lockfile_differs (the loaded library against renv.lock) and code_md5 and code_files (an MD5 over the analysis code, line endings normalised). One row per component. | paper_2_plasticity/scripts/06b_recover_provenance.R (recovered) or _shared/R/04_provenance.R via 04_fit_brms_predictors.R (fit time) |
| `version` | character | Version string, seed value, or the text of a record row. | paper_2_plasticity/scripts/06b_recover_provenance.R (recovered) or _shared/R/04_provenance.R via 04_fit_brms_predictors.R (fit time) |
| `recorded_utc` | character | UTC time of the write; the same on every row. | paper_2_plasticity/scripts/06b_recover_provenance.R (recovered) or _shared/R/04_provenance.R via 04_fit_brms_predictors.R (fit time) |

## `_reliability.csv`

4 data row(s), 5 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `model` | character | 'p2_predictive_trajectory' or 'p2_predictive_trajectory_gender'. One row per model x by-participant effect. | paper_2_plasticity/scripts/06_summaries.R |
| `effect` | character | By-participant random effect: 'Intercept' (level at the mean session) or 'z_session_time' (learning rate). | paper_2_plasticity/scripts/06_summaries.R |
| `group_sd` | numeric | Posterior mean of the group-level standard deviation (tau) of that effect. | paper_2_plasticity/scripts/06_summaries.R |
| `mean_posterior_se` | numeric | Mean over participants of the posterior standard deviation of the shrunken by-participant deviation. | paper_2_plasticity/scripts/06_summaries.R |
| `reliability` | numeric | Variance of the posterior-mean by-participant deviations divided by tau squared. | paper_2_plasticity/scripts/06_summaries.R |

## `_resting_state_psd.csv`

10502 data row(s), 4 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `participant_lab_ID` | integer | Lab ID. One row per participant x condition x frequency bin. | paper_2_plasticity/scripts/10_extract_descriptives.R |
| `condition` | character | 'eyes_closed' or 'eyes_open'. | paper_2_plasticity/scripts/10_extract_descriptives.R |
| `freq_hz` | numeric | Frequency in Hz, 0.5 Hz bins from 1 to 45 Hz (Welch estimate with 2 s Hann segments and 50% overlap at 500 Hz). | paper_2_plasticity/scripts/10_extract_descriptives.R |
| `power` | numeric | Power spectral density in squared microvolts per Hz, averaged over the eight occipito-parietal channels (O1, Oz, O2, P3, Pz, P4, P7, P8). | paper_2_plasticity/scripts/10_extract_descriptives.R |

## `_retest_materials.csv`

3 data row(s), 9 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `task` | character | Cognitive task: stroop, digit_span or asrt. One row per task; nothing participant-level is written (ISSUES.md R2-65). | paper_2_plasticity/scripts/14_extract_retest_materials.R |
| `task_version_s1` | integer | Gorilla task version in the Session 1 exports of the task (several values joined with ';'). | paper_2_plasticity/scripts/14_extract_retest_materials.R |
| `task_version_s5` | integer | Gorilla task version in the Session 5 exports of the task (several values joined with ';'). | paper_2_plasticity/scripts/14_extract_retest_materials.R |
| `spreadsheet_s1` | character | Stimulus spreadsheet in the Session 1 exports (several values joined with ';'); empty for the ASRT, whose exports carry none. | paper_2_plasticity/scripts/14_extract_retest_materials.R |
| `spreadsheet_s5` | character | Stimulus spreadsheet in the Session 5 exports (several values joined with ';'); empty for the ASRT. | paper_2_plasticity/scripts/14_extract_retest_materials.R |
| `n_both` | integer | ASRT only: participants linked to the participant key with an ASRT learning score at both sessions. Empty for the other tasks. | paper_2_plasticity/scripts/14_extract_retest_materials.R |
| `n_same_sequence` | integer | ASRT only: of n_both, the participants whose pattern sequence at Session 5 was the one they had at Session 1, a sequence and its rotations counting as one. | paper_2_plasticity/scripts/14_extract_retest_materials.R |
| `n_partly_same_sequence` | integer | ASRT only: of n_both, the participants whose exports at one session held more than one sequence and whose two sessions shared at least one. | paper_2_plasticity/scripts/14_extract_retest_materials.R |
| `n_different_sequence` | integer | ASRT only: of n_both, the participants whose Session 5 sequence differed from their Session 1 sequence. | paper_2_plasticity/scripts/14_extract_retest_materials.R |

## `_rseeg_descriptives.csv`

14 data row(s), 9 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `condition` | character | 'eyes_closed' or 'eyes_open'. One row per condition x band, plus one 'alpha_peak_count' row per condition. | paper_2_plasticity/scripts/10_extract_descriptives.R |
| `band` | character | 'delta', 'theta', 'alpha', 'beta' or 'gamma' (band power in squared microvolts), 'iaf' (individual alpha frequency in Hz) or 'alpha_peak_count'. | paper_2_plasticity/scripts/10_extract_descriptives.R |
| `n` | integer | Recordings with a value. | paper_2_plasticity/scripts/10_extract_descriptives.R |
| `mean` | numeric | Mean over recordings; NA on the 'alpha_peak_count' rows. | paper_2_plasticity/scripts/10_extract_descriptives.R |
| `sd` | numeric | Standard deviation over recordings; NA on the 'alpha_peak_count' rows. | paper_2_plasticity/scripts/10_extract_descriptives.R |
| `median` | numeric | Median over recordings; NA on the 'alpha_peak_count' rows. | paper_2_plasticity/scripts/10_extract_descriptives.R |
| `min` | numeric | Minimum over recordings; NA on the 'alpha_peak_count' rows. | paper_2_plasticity/scripts/10_extract_descriptives.R |
| `max` | numeric | Maximum over recordings; NA on the 'alpha_peak_count' rows. | paper_2_plasticity/scripts/10_extract_descriptives.R |
| `n_participants_with_resolvable_alpha_peak` | integer | Recordings whose IAF lies strictly inside 7 to 13 Hz; filled on the 'alpha_peak_count' rows only. | paper_2_plasticity/scripts/10_extract_descriptives.R |

## `_rseeg_settings.csv`

20 data row(s), 4 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `script` | character | The step whose settings the row records: '03_extract_resting_state_eeg.R' (electrode set and Welch estimator), '07_extract_aperiodic.R' (specparam settings) or '12_extract_gamma_attenuation.R' (low-pass model, passband and background fit range). One row per script x setting. Each step rewrites only its own rows. | paper_2_plasticity/scripts/03_extract_resting_state_eeg.R, 07_extract_aperiodic.R and 12_extract_gamma_attenuation.R |
| `setting` | character | Name of the setting, the same name the step's row builder uses (for example welch_segment_s, peak_threshold, lowpass_hz). | paper_2_plasticity/scripts/03_extract_resting_state_eeg.R, 07_extract_aperiodic.R and 12_extract_gamma_attenuation.R |
| `value` | character | The value the step computes with. A setting with several values, such as a range or the channel list, joins them with ';'. Numbers carry 15 significant digits. | paper_2_plasticity/scripts/03_extract_resting_state_eeg.R, 07_extract_aperiodic.R and 12_extract_gamma_attenuation.R |
| `unit` | character | Unit of the value ('Hz', 's', '%', 'SD', 'log10 power' or 'power fraction'), empty when it has none. | paper_2_plasticity/scripts/03_extract_resting_state_eeg.R, 07_extract_aperiodic.R and 12_extract_gamma_attenuation.R |

## `_sample_flow.csv`

13 data row(s), 7 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `stage` | character | Participant-flow stage key: 'enrolled', 'attended_S1' to 'attended_S6', 'usable_accuracy', 'battery_baseline', 'trajectory', 'joint_predictor', 'usable_erp' or 'usable_rseeg'. One row per stage. Written to both papers by Paper 1's participant extractor. | paper_1_transfer/scripts/00_extract_participants.R |
| `order` | integer | Display order of the stage in the flow figure. | paper_1_transfer/scripts/00_extract_participants.R |
| `label` | character | Stage label printed in the flow figure. | paper_1_transfer/scripts/00_extract_participants.R |
| `n_total` | integer | Participants at that stage; NA when the source object is absent. | paper_1_transfer/scripts/00_extract_participants.R |
| `n_mini_english` | integer | Participants at that stage assigned Mini-English; NA where the stage is not split by language. | paper_1_transfer/scripts/00_extract_participants.R |
| `n_mini_norwegian` | integer | Participants at that stage assigned Mini-Norwegian; NA where the stage is not split by language. | paper_1_transfer/scripts/00_extract_participants.R |
| `source` | character | The file or rule the count derives from. | paper_1_transfer/scripts/00_extract_participants.R |

## `_stroop_screen.csv`

2 data row(s), 10 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `session` | integer | Cognitive session (1 or 5). One row per session; the file holds counts only, never an identifier (ISSUES.md G10-01). | paper_2_plasticity/scripts/01_extract_cognitive_indices.R |
| `min_accuracy` | numeric | The screen's threshold, LES_P2_STROOP_MIN_ACC: the share of incongruent test trials that must be answered with the ink colour. | paper_2_plasticity/scripts/01_extract_cognitive_indices.R |
| `n_with_test_trials` | integer | Enrolled participants with Stroop test trials at the session. | paper_2_plasticity/scripts/01_extract_cognitive_indices.R |
| `n_too_few_trials` | integer | Those with fewer than LES_P2_MIN_OBS_STROOP test trials inside the reaction-time window, excluded as before the screen. | paper_2_plasticity/scripts/01_extract_cognitive_indices.R |
| `n_responded_to_word` | integer | Those screened out who answered at least half of the incongruent trials with the colour of the word. | paper_2_plasticity/scripts/01_extract_cognitive_indices.R |
| `n_low_accuracy` | integer | Those screened out for low accuracy otherwise. | paper_2_plasticity/scripts/01_extract_cognitive_indices.R |
| `n_scored` | integer | Those whose Stroop index was computed. | paper_2_plasticity/scripts/01_extract_cognitive_indices.R |
| `min_accuracy_scored` | numeric | Lowest share of incongruent trials answered with the ink colour among the scored participants. | paper_2_plasticity/scripts/01_extract_cognitive_indices.R |
| `median_accuracy_scored` | numeric | Median of that share among the scored participants. | paper_2_plasticity/scripts/01_extract_cognitive_indices.R |
| `max_accuracy_screened` | numeric | Highest share among the participants screened out for accuracy (NA when none was). | paper_2_plasticity/scripts/01_extract_cognitive_indices.R |

## `_task_durations_home.csv`

351 data row(s), 6 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `session` | integer | Home session: 1 (baseline) or 5 (post-training). One row per participant x session x task. Written to both papers by Paper 2's step 13. | paper_2_plasticity/scripts/13_extract_task_durations.R (via _shared/R/07_task_durations.R) |
| `task` | character | 'stroop', 'digit_span' or 'asrt' (the serial reaction time task), matched on the name of the Gorilla export. | paper_2_plasticity/scripts/13_extract_task_durations.R (via _shared/R/07_task_durations.R) |
| `duration_min` | numeric | Elapsed minutes between the first and the last 'UTC Timestamp' of the participant's events in that task and session, (last - first) / 60000, so any idle time between events is included. The timestamps themselves are not written, because beside the participant IDs they would disclose when each participant sat the task. | paper_2_plasticity/scripts/13_extract_task_durations.R (via _shared/R/07_task_durations.R) |
| `n_events` | integer | Events behind that duration: the distinct (Event Index, UTC Timestamp) pairs of the participant's rows in that task and session, so an event repeated in two export files counts once and two events logged in the same millisecond count twice. A participant who appears in both a numbered batch export (for example 'Stroop 1.csv') and a named export is counted from the batch export only. Tables written before October 2026 counted distinct timestamps. | paper_2_plasticity/scripts/13_extract_task_durations.R (via _shared/R/07_task_durations.R) |
| `participant_lab_ID` | integer | Lab ID joined from the participant key on the Gorilla home ID ('Participant Public ID'), which is not itself written: beside the lab ID it would link the row to the timestamped raw exports. Rows whose home ID has no lab ID in the key are dropped. | paper_2_plasticity/scripts/13_extract_task_durations.R (via _shared/R/07_task_durations.R) |
| `language` | character | Mini-language from the participant key: 'Mini-English' or 'Mini-Norwegian'. | paper_2_plasticity/scripts/13_extract_task_durations.R (via _shared/R/07_task_durations.R) |

## `_task_durations_lab.csv`

677 data row(s), 9 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `participant_lab_ID` | integer | Lab ID parsed from the OpenSesame logfile name ('subject-<n>...'). One row per participant x session x phase. Written to both papers by Paper 2's step 13. | paper_2_plasticity/scripts/13_extract_task_durations.R (via _shared/R/07_task_durations.R) |
| `session` | integer | Lab session (2, 3, 4 or 6), from the folder holding the logfile. | paper_2_plasticity/scripts/13_extract_task_durations.R (via _shared/R/07_task_durations.R) |
| `phase` | character | 'pretraining', 'training', 'test' or 'experiment'. A phase appears only when the logfile carries its start marker and an end later than that start. | paper_2_plasticity/scripts/13_extract_task_durations.R (via _shared/R/07_task_durations.R) |
| `start_ms` | integer | Smallest value of the phase's start marker (time_PRETRAINING, time_TRAINING, time_TEST or time_EXPERIMENT) in the logfile, in milliseconds. OpenSesame's time_ values are offsets within the session, so this is not a wall-clock time. | paper_2_plasticity/scripts/13_extract_task_durations.R (via _shared/R/07_task_durations.R) |
| `end_ms` | integer | End of the phase on the same clock, in milliseconds: the earliest start marker of a later phase that falls after start_ms or, when no later phase starts after it, the latest of the phase's own event markers after start_ms. | paper_2_plasticity/scripts/13_extract_task_durations.R (via _shared/R/07_task_durations.R) |
| `duration_min` | numeric | (end_ms - start_ms) / 60000. | paper_2_plasticity/scripts/13_extract_task_durations.R (via _shared/R/07_task_durations.R) |
| `boundary` | character | 'next phase start' when end_ms is a later phase's start marker, or 'last phase event' when it is the phase's own last event. | paper_2_plasticity/scripts/13_extract_task_durations.R (via _shared/R/07_task_durations.R) |
| `source_file` | character | Base name of the OpenSesame logfile. | paper_2_plasticity/scripts/13_extract_task_durations.R (via _shared/R/07_task_durations.R) |
| `language` | character | Mini-language from the participant key: 'Mini-English' or 'Mini-Norwegian'. Empty when the key has no match. | paper_2_plasticity/scripts/13_extract_task_durations.R (via _shared/R/07_task_durations.R) |

## `_task_specs.csv`

7 data row(s), 4 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `task` | character | 'asrt', 'digit_span' or 'stroop'. One row per task x specification. | paper_2_plasticity/scripts/10_extract_descriptives.R |
| `spec` | character | Specification name: 'n_blocks', 'modal_trials_per_block', 'trials_per_block', 'scored_trials', 'test_trials', 'congruent_trials' or 'incongruent_trials'. | paper_2_plasticity/scripts/10_extract_descriptives.R |
| `value` | integer | The value, read from the Session-1 raw exports except where the note says it is the preregistered design value. | paper_2_plasticity/scripts/10_extract_descriptives.R |
| `note` | character | How the value was obtained and what it excludes. | paper_2_plasticity/scripts/10_extract_descriptives.R |

## `_training_gate_flow.csv`

4 data row(s), 7 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `session` | integer | ERP session (2, 3, 4 or 6). One row per session. Written to both papers by Paper 1's gate reconstruction. | paper_1_transfer/scripts/00d_extract_training_gate_flow.R |
| `grammatical_property` | character | Always 'ALL': the comprehension gate was applied per session and cannot be resolved per property. | paper_1_transfer/scripts/00d_extract_training_gate_flow.R |
| `n_attempted` | integer | Subjects with an interpretable gate outcome (n_passed_attempt1 + n_passed_attempt2 + n_failed_gate). At Session 6, which had no gate, subjects with scored judgements. | paper_1_transfer/scripts/00d_extract_training_gate_flow.R |
| `n_passed_attempt1` | integer | Subjects who passed the >80% post-training comprehension test on the first attempt. | paper_1_transfer/scripts/00d_extract_training_gate_flow.R |
| `n_passed_attempt2` | integer | Subjects who failed the first attempt and passed the second. | paper_1_transfer/scripts/00d_extract_training_gate_flow.R |
| `n_failed_gate` | integer | Subjects who failed both attempts. | paper_1_transfer/scripts/00d_extract_training_gate_flow.R |
| `note` | character | Session-specific statement of how the counts were reconstructed and what they exclude. | paper_1_transfer/scripts/00d_extract_training_gate_flow.R |

## `p2_predictive_trajectory_aperiodic_projpred_path.csv`

20 data row(s), 18 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `model` | character | Reference model whose forward search the file records; the file name carries the same value. One row per submodel size. Supplement S5 reads the search settings from these files. Neither document reports the order of entry or the suggested size, because the participant-level predictors tie once the by-participant terms are in the submodel (results/diagnostics/projpred_ties_<model>.csv, ISSUES.md G13-01). | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `size` | integer | Number of terms in the submodel; 0 is the intercept-only submodel. | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `predictor` | character | Term added at this step of the full-data forward search: '(Intercept)' at size 0; group-level terms appear as '(1 \| participant_lab_ID)' and '(z_session_time \| participant_lab_ID)'. | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `elpd` | numeric | Cross-validated expected log pointwise predictive density of the submodel on the response scale, summed over trials. | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `elpd_se` | numeric | Standard error of elpd. | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `elpd_diff` | numeric | elpd minus the reference model's elpd (the projpred convention); negative means worse than the reference model. | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `elpd_diff_se` | numeric | Standard error of elpd_diff. | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `acc` | numeric | Cross-validated classification accuracy (proportion of trials predicted correctly) of the submodel; NA where projpred did not return it. | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `acc_se` | numeric | Standard error of acc; NA where projpred did not return it. | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `acc_diff` | numeric | acc minus the reference model's accuracy; NA where projpred did not return it. | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `cv_prop_diag` | numeric | Proportion of cross-validation folds in which the predictor entered at this size occupied the same rank in the fold-wise search, a ranking-stability diagnostic; NA for path files produced without it. For the participant-level predictors, which tie once the by-participant terms are in the submodel, a high value can mean no more than that every fold broke the tie the same way (ISSUES.md G13-01). | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `suggested_size` | integer | Submodel size proposed by projpred::suggest_size(stat = 'elpd'): the smallest size whose elpd difference to the reference model is within one standard error of zero; repeated on every row. NA when suggest_size() failed or no submodel came within one SE of the reference model. It depends on the order in which the tied participant-level predictors were supplied, so neither document reports it (ISSUES.md G13-01). | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `is_suggested` | logical | TRUE on the row whose size equals suggested_size. | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `n_folds` | integer | Participant-grouped cross-validation folds (K). | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `n_participants` | integer | Participants in the reference fit. | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `nterms_max` | integer | Maximum solution-path size the search ran to, read from the cv_varsel object: projpred's default cap of 19 for the pooled and aperiodic models, all 21 terms for the gender-agreement model. | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `nclusters_search` | integer | Clustered posterior draws used in the forward search (cv_varsel's nclusters). | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `ndraws_pred` | integer | Posterior draws used to evaluate each submodel (cv_varsel's ndraws_pred). | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |

## `p2_predictive_trajectory_gender_projpred_path.csv`

22 data row(s), 18 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `model` | character | Reference model whose forward search the file records; the file name carries the same value. One row per submodel size. Supplement S5 reads the search settings from these files. Neither document reports the order of entry or the suggested size, because the participant-level predictors tie once the by-participant terms are in the submodel (results/diagnostics/projpred_ties_<model>.csv, ISSUES.md G13-01). | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `size` | integer | Number of terms in the submodel; 0 is the intercept-only submodel. | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `predictor` | character | Term added at this step of the full-data forward search: '(Intercept)' at size 0; group-level terms appear as '(1 \| participant_lab_ID)' and '(z_session_time \| participant_lab_ID)'. | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `elpd` | numeric | Cross-validated expected log pointwise predictive density of the submodel on the response scale, summed over trials. | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `elpd_se` | numeric | Standard error of elpd. | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `elpd_diff` | numeric | elpd minus the reference model's elpd (the projpred convention); negative means worse than the reference model. | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `elpd_diff_se` | numeric | Standard error of elpd_diff. | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `acc` | numeric | Cross-validated classification accuracy (proportion of trials predicted correctly) of the submodel; NA where projpred did not return it. | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `acc_se` | numeric | Standard error of acc; NA where projpred did not return it. | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `acc_diff` | numeric | acc minus the reference model's accuracy; NA where projpred did not return it. | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `cv_prop_diag` | numeric | Proportion of cross-validation folds in which the predictor entered at this size occupied the same rank in the fold-wise search, a ranking-stability diagnostic; NA for path files produced without it. For the participant-level predictors, which tie once the by-participant terms are in the submodel, a high value can mean no more than that every fold broke the tie the same way (ISSUES.md G13-01). | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `suggested_size` | integer | Submodel size proposed by projpred::suggest_size(stat = 'elpd'): the smallest size whose elpd difference to the reference model is within one standard error of zero; repeated on every row. NA when suggest_size() failed or no submodel came within one SE of the reference model. It depends on the order in which the tied participant-level predictors were supplied, so neither document reports it (ISSUES.md G13-01). | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `is_suggested` | logical | TRUE on the row whose size equals suggested_size. | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `n_folds` | integer | Participant-grouped cross-validation folds (K). | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `n_participants` | integer | Participants in the reference fit. | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `nterms_max` | integer | Maximum solution-path size the search ran to, read from the cv_varsel object: projpred's default cap of 19 for the pooled and aperiodic models, all 21 terms for the gender-agreement model. | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `nclusters_search` | integer | Clustered posterior draws used in the forward search (cv_varsel's nclusters). | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `ndraws_pred` | integer | Posterior draws used to evaluate each submodel (cv_varsel's ndraws_pred). | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |

## `p2_predictive_trajectory_projpred_path.csv`

20 data row(s), 18 column(s).

| Column | Class | Description | Writer script |
|---|---|---|---|
| `model` | character | Reference model whose forward search the file records; the file name carries the same value. One row per submodel size. Supplement S5 reads the search settings from these files. Neither document reports the order of entry or the suggested size, because the participant-level predictors tie once the by-participant terms are in the submodel (results/diagnostics/projpred_ties_<model>.csv, ISSUES.md G13-01). | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `size` | integer | Number of terms in the submodel; 0 is the intercept-only submodel. | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `predictor` | character | Term added at this step of the full-data forward search: '(Intercept)' at size 0; group-level terms appear as '(1 \| participant_lab_ID)' and '(z_session_time \| participant_lab_ID)'. | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `elpd` | numeric | Cross-validated expected log pointwise predictive density of the submodel on the response scale, summed over trials. | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `elpd_se` | numeric | Standard error of elpd. | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `elpd_diff` | numeric | elpd minus the reference model's elpd (the projpred convention); negative means worse than the reference model. | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `elpd_diff_se` | numeric | Standard error of elpd_diff. | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `acc` | numeric | Cross-validated classification accuracy (proportion of trials predicted correctly) of the submodel; NA where projpred did not return it. | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `acc_se` | numeric | Standard error of acc; NA where projpred did not return it. | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `acc_diff` | numeric | acc minus the reference model's accuracy; NA where projpred did not return it. | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `cv_prop_diag` | numeric | Proportion of cross-validation folds in which the predictor entered at this size occupied the same rank in the fold-wise search, a ranking-stability diagnostic; NA for path files produced without it. For the participant-level predictors, which tie once the by-participant terms are in the submodel, a high value can mean no more than that every fold broke the tie the same way (ISSUES.md G13-01). | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `suggested_size` | integer | Submodel size proposed by projpred::suggest_size(stat = 'elpd'): the smallest size whose elpd difference to the reference model is within one standard error of zero; repeated on every row. NA when suggest_size() failed or no submodel came within one SE of the reference model. It depends on the order in which the tied participant-level predictors were supplied, so neither document reports it (ISSUES.md G13-01). | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `is_suggested` | logical | TRUE on the row whose size equals suggested_size. | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `n_folds` | integer | Participant-grouped cross-validation folds (K). | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `n_participants` | integer | Participants in the reference fit. | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `nterms_max` | integer | Maximum solution-path size the search ran to, read from the cv_varsel object: projpred's default cap of 19 for the pooled and aperiodic models, all 21 terms for the gender-agreement model. | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `nclusters_search` | integer | Clustered posterior draws used in the forward search (cv_varsel's nclusters). | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |
| `ndraws_pred` | integer | Posterior draws used to evaluate each submodel (cv_varsel's ndraws_pred). | paper_2_plasticity/scripts/08_projpred_selection.R (08b_recover_projpred_path.R rebuilds the file from the cached cv_varsel object) |

