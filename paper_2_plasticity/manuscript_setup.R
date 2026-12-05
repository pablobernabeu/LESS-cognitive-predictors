# =============================================================================
# paper_2_plasticity/manuscript_setup.R  --  Results loading and reporting helpers
# =============================================================================
#
# Sourced by the setup chunk of paper_2_neuroplasticity.qmd and by supplement.qmd, after
# _shared/R/00_paths.R, scripts/_config.R and _shared/R/06_manuscript_helpers.R (the
# article also sources _shared/R/05_funnel.R for its flow diagram, les_flow()), so that
# the two documents read the same artefacts
# through the same accessors. Render-anytime: before the HPC models exist every accessor
# returns a clearly marked placeholder; once results/_pooled_*.csv are present every
# number is populated from those artefacts (Marwick, Boettiger & Mullen, 2018,
# https://doi.org/10.1080/00031305.2017.1375986). The shared helpers this file relies on
# (.read_csv_if, apa_num, prov, flow_n, pstat, les_theme, les_div) come from
# 06_manuscript_helpers.R; paper2_results() from 00_paths.R; LES_P2_MODELS,
# les_p2_model_id(), LES_P2_RS_MEASURES and les_p2_drop_protocol_deviation() from
# scripts/_config.R. flow_n() and pstat() read the cohort tables loaded below.
# LES_FIG_BASE_SIZE and has_depictr are set by the setup chunk.
# =============================================================================

# --- Collinearity among the Part A baseline predictors -------------------------
# The band powers are entered simultaneously, so each coefficient is a partial effect.
# Variance inflation factors quantify how much that costs in precision, and are computed
# here from the actual predictor frame rather than transcribed. VIF_j = 1/(1 - R^2_j) from
# regressing predictor j on the others; sqrt(VIF) is the factor by which the coefficient's
# interval is widened relative to an orthogonal predictor.
# Computed lazily on first use and then cached, so this does not depend on being placed
# after the CSV loaders below.
.les_vif_cache <- NULL
.les_vif_n     <- NULL   # participants in the complete-case frame the factors are computed on
.les_vif <- function() {
  if (!is.null(.les_vif_cache)) return(.les_vif_cache)
  f <- paper2_results("_predictor_values.csv")
  if (!file.exists(f)) return(NULL)
  pv <- utils::read.csv(f, stringsAsFactors = FALSE)
  w <- stats::reshape(pv, idvar = "participant_lab_ID", timevar = "predictor",
                      direction = "wide")
  names(w) <- sub("^value[.]", "", names(w))
  keep <- intersect(c("digit_span", "stroop_interference", "asrt_learning",
                      LES_P2_RS_MEASURES), names(w))
  d <- w[, keep, drop = FALSE]
  d <- d[stats::complete.cases(d), , drop = FALSE]
  if (nrow(d) < length(keep) + 2) return(NULL)
  .les_vif_n <<- nrow(d)
  v <- vapply(names(d), function(p) {
    r2 <- summary(stats::lm(stats::as.formula(paste(p, "~ .")), data = d))$r.squared
    1 / (1 - r2)
  }, numeric(1))
  .les_vif_cache <<- v
  v
}
vif_n <- function() { .les_vif(); if (is.null(.les_vif_n)) "NN" else as.character(.les_vif_n) }
vif_of <- function(p) {
  v <- .les_vif()
  if (is.null(v) || is.na(v[p])) "NN" else formatC(v[[p]], format = "f", digits = 2)
}
vif_range <- function(ps) {
  v <- .les_vif(); if (is.null(v)) return("NN")
  v <- v[intersect(ps, names(v))]; if (!length(v)) return("NN")
  paste0(formatC(min(v), format = "f", digits = 1), " to ",
         formatC(max(v), format = "f", digits = 1))
}
vif_widen <- function(ps) {
  v <- .les_vif(); if (is.null(v)) return("NN")
  v <- sqrt(v[intersect(ps, names(v))]); if (!length(v)) return("NN")
  paste0(formatC(min(v), format = "f", digits = 1), " to ",
         formatC(max(v), format = "f", digits = 1), " times")
}

# A count as a word from zero to nine and as digits above, for counts in running prose.
.p2_word <- function(n) {
  if (length(n) != 1L || !is.finite(n)) return("NN")
  if (n >= 0 && n <= 9) c("zero", "one", "two", "three", "four", "five", "six", "seven",
                          "eight", "nine")[n + 1] else as.character(n)
}

post_tbl       <- .read_csv_if(paper2_results("_pooled_posterior_summaries.csv"))
conv_tbl       <- .read_csv_if(paper2_results("_pooled_convergence.csv"))
attainment_tbl <- .read_csv_if(paper2_results("_attainment.csv"))
reliability_tbl<- .read_csv_if(paper2_results("_reliability.csv"))
sens_tbl       <- .read_csv_if(paper2_results("_prior_sensitivity.csv"))
results_ready  <- !is.null(post_tbl)

# Table note of tbl-convergence (the appendix), built from conv_tbl so that its summary
# sentence cannot outlive the diagnostics it describes. When every model passed the gate,
# the note says so. Otherwise that sentence gives way to the specific note (^a^) that the
# failing models carry on their labels, stated at the end of the note. The criteria stated
# are the whole gate (_shared/R/02_diagnostics.R), divergent transitions included. Stated
# without them, the ^a^ note told a reader that the Stroop pre/post model, which failed on a
# single divergence alone, had missed criteria it met. It is a single string: Quarto passes
# a vector option to apaquarto JSON-encoded, which would double the backslash of the R-hat.
p2_conv_note <- function() {
  crit <- "$\\widehat{R}$ < 1.01, bulk and tail ESS > 400 and no divergent transitions"
  n <- if (is.null(conv_tbl)) 0L else nrow(conv_tbl)
  n_word <- if (n >= 1 && n <= 9)
    c("one", "two", "three", "four", "five", "six", "seven", "eight", "nine")[n] else n
  passed <- n > 0 && all(conv_tbl$passed %in% TRUE)
  failed <- n > 0 && any(conv_tbl$passed %in% FALSE)
  any_div <- n > 0 && any(conv_tbl$n_divergent > 0, na.rm = TRUE)
  paste0(
    "$\\widehat{R}$ = maximum rank-normalised split $\\widehat{R}$; Bulk and Tail = minimum ",
    "bulk and tail effective sample size (ESS), each over all parameters of the model.",
    if (any_div) " Divergences = divergent transitions after warm-up." else "",
    if (passed) sprintf(" All %s models met the convergence criteria (%s).", n_word, crit) else "",
    " Primary = the reported model, under the informative priors; weakly informative ",
    "priors = the prior-sensitivity refit (see Priors); aperiodic parameterisation = the ",
    "specparam refit of the resting-state predictors; floor-pinned IAF excluded = the refit ",
    "without the ", iaf_unresolved_n(), " recordings whose individual alpha frequency (IAF) ",
    "lies at the ", LES_P2_IAF_SEARCH_HZ[1], intToUtf8(0xA0), "Hz search floor with no fitted ",
    "alpha peak; signal-detection refit = the refit that crosses every ",
    "term with each trial's grammaticality to separate sensitivity from response bias (see ",
    "Method)",
    if (!is.null(conv_tbl) && any(grepl("_rtslow", conv_tbl$model)))
      "; judgements below 4,000 ms = the refit without the slow judgements (Section S9)" else "",
    ". ASRT = alternating serial reaction time.",
    if (failed) sprintf(" ^a^ Did not meet the convergence criteria (%s).", crit) else "")
}

# Column alignment for the tables written by les_grid_table(): the first `text` columns
# flush left and the rest numeric, which _shared/lua/apa-table-heads.lua centres and
# aligns on the decimal point under their centred heads.
.p2_num_align <- function(body, text = 1L) c(rep("l", text), rep("r", ncol(body) - text))

# --- Raw-data descriptives shared with Paper 1 (participant flow + demographics,
# written by paper_1_transfer/scripts/00_extract_participants.R to both papers'
# results/) plus Paper-2 predictor/outcome descriptives (10_extract_descriptives.R).
# Injected inline so no count, demographic or task specification is transcribed.
# flow_tbl and parts_tbl are read by the shared flow_n() and pstat().
flow_tbl        <- .read_csv_if(paper2_results("_sample_flow.csv"))
parts_tbl       <- .read_csv_if(paper2_results("_participants.csv"))
task_spec_tbl   <- .read_csv_if(paper2_results("_task_specs.csv"))
task_duration_home <- .read_csv_if(paper2_results("_task_durations_home.csv"))
task_duration_lab  <- .read_csv_if(paper2_results("_task_durations_lab.csv"))
predictor_desc  <- .read_csv_if(paper2_results("_predictor_descriptives.csv"))
predictor_corr  <- .read_csv_if(paper2_results("_predictor_correlations.csv"))
psd_tbl         <- .read_csv_if(paper2_results("_resting_state_psd.csv"))
acc_traj_tbl    <- .read_csv_if(paper2_results("_accuracy_trajectory_descriptives.csv"))

# Resting-state descriptives (03/10). Carries the count of eyes-closed recordings whose
# argmax individual alpha frequency lies strictly inside the 7-13 Hz search range. The
# argmax estimator returns the lower bound of that range for a spectrum that merely decays
# across it, so a value at the bound is not necessarily a measured peak. The count of
# recordings in which the specparam decomposition fits an alpha peak is a different
# quantity and is read from that decomposition's own artefact (specparam_peak_n below).
rseeg_desc <- .read_csv_if(paper2_results("_rseeg_descriptives.csv"))
aper_feat  <- .read_csv_if(paper2_results("07_aperiodic_features.csv"))
# The specparam artefact is written from every recording; the counts below describe the
# analysed sample, so the protocol-deviation exclusion (scripts/_config.R) applies here too.
if (!is.null(aper_feat)) aper_feat <- les_p2_drop_protocol_deviation(aper_feat)
# The counts are of baseline eyes-closed recordings, one per participant. Step 07 writes only
# those today; the filter keeps the counts right if it ever writes another session or
# condition, and a repeated participant stops the render rather than being counted twice.
if (!is.null(aper_feat) && all(c("session", "condition") %in% names(aper_feat))) {
  aper_feat <- aper_feat[aper_feat$session %in% LES_P2_NEURAL_SESSIONS[1] &
                           aper_feat$condition %in% "eyes_closed", , drop = FALSE]
  stopifnot(!anyDuplicated(aper_feat$participant_lab_ID))
}
specparam_rec_n  <- function() if (is.null(aper_feat)) "NN" else as.character(nrow(aper_feat))
specparam_peak_n <- function() {
  if (is.null(aper_feat) || !"specparam_iaf" %in% names(aper_feat)) return("NN")
  as.character(sum(!is.na(aper_feat$specparam_iaf)))
}
# Recordings in which a peak was fitted in a band: the adjusted power of a band is the
# summed height of the fitted peaks centred in it, so it is zero wherever none was fitted.
n_peak_band <- function(col) {
  if (is.null(aper_feat) || !col %in% names(aper_feat)) return("NN")
  as.character(sum(aper_feat[[col]] > 0, na.rm = TRUE))
}
# The same count in words, for prose where no number of 10 or more stands beside it.
n_peak_band_word <- function(col) .p2_word(suppressWarnings(as.numeric(n_peak_band(col))))
# S5 says the selection's fold screen had to remove the adjusted theta power because its one
# peak makes it constant across the other folds whenever that peak's fold is held out. Empty
# while a single recording has a theta peak, a marker if the decomposition changes that.
p2_theta_screen_guard <- function() {
  n <- n_peak_band("theta_adj")
  if (n %in% c("1", "NN")) return("")
  " **[Check: the adjusted theta power no longer has a peak in exactly one recording. Revise the fold-screen paragraph of S5.]**"
}
# Eyes-closed recordings whose argmax individual alpha frequency sits at the lower bound of
# the search range and in which the specparam decomposition fitted no alpha peak, so that
# the value is the bound and not a measured peak (ISSUES.md G15-12). The refit that drops
# them is iafres_sentence(), below. Spelled as a word for the prose.
iaf_unresolved_ids <- function() {
  f <- paper2_results("_predictor_values.csv")
  if (is.null(aper_feat) || !"specparam_iaf" %in% names(aper_feat) || !file.exists(f)) return(NULL)
  pv <- utils::read.csv(f, stringsAsFactors = FALSE)
  pv <- pv[pv$predictor == "iaf", , drop = FALSE]
  at_floor <- pv$participant_lab_ID[abs(pv$value - LES_P2_IAF_SEARCH_HZ[1]) < 1e-9]
  sort(intersect(at_floor, aper_feat$participant_lab_ID[is.na(aper_feat$specparam_iaf)]))
}
iaf_unresolved_n <- function() {
  ids <- iaf_unresolved_ids()
  if (is.null(ids)) "NN" else .p2_word(length(ids))
}

# Guard on "the one adjusted band with a fitted peak in most recordings", which the Results
# and the Discussion say of the adjusted alpha power to explain why the aperiodic test bears
# on it alone. It returns "" while more than half of the decomposed recordings carry an alpha
# peak and at most half carry a theta or a beta peak, and a marker otherwise. Silent before
# the decomposition's artefact exists, when the Method's peak counts print "NN".
p2_alpha_peak_guard <- function() {
  if (is.null(aper_feat)) return("")
  n <- nrow(aper_feat)
  k <- vapply(c("theta_adj", "alpha_adj", "beta_adj"), function(b)
    if (b %in% names(aper_feat)) as.numeric(sum(aper_feat[[b]] > 0, na.rm = TRUE)) else NA_real_,
    numeric(1))
  if (n > 0 && !anyNA(k) && k[["alpha_adj"]] > n / 2 &&
      all(k[c("theta_adj", "beta_adj")] <= n / 2)) return("")
  " **[Check: the adjusted alpha power is no longer the one adjusted band with a fitted peak in most recordings. Revise this sentence.]**"
}
rseeg_peak <- function(what = c("resolvable", "recorded"), condition_ = "eyes_closed") {
  what <- match.arg(what)
  if (is.null(rseeg_desc) ||
      !all(c("condition", "n_participants_with_resolvable_alpha_peak") %in% names(rseeg_desc)))
    return("NN")
  r <- rseeg_desc[rseeg_desc$condition == condition_ &
                    !is.na(rseeg_desc$n_participants_with_resolvable_alpha_peak), , drop = FALSE]
  if (nrow(r) < 1) return("NN")
  as.character(if (what == "resolvable")
    r$n_participants_with_resolvable_alpha_peak[1] else r$n[1])
}

# Raw pre/post means of the three cognitive indices in their own task units
# (10_extract_descriptives.R). Part B otherwise reports only standardised posteriors,
# which leaves a reader unable to see the size of the change on the measured scale.
cog_desc <- .read_csv_if(paper2_results("_cognitive_descriptives.csv"))
cog_mean <- function(index_, session_) {
  if (is.null(cog_desc)) return("NN")
  r <- cog_desc[cog_desc$index == index_ & cog_desc$session == session_, , drop = FALSE]
  if (nrow(r) != 1 || is.na(r$mean[1])) return("NN")
  apa_num(r$mean[1], digits = 1)
}
# The number of participants behind one session's mean. The two sessions' means are taken
# over different sets of participants (everyone with a score at that session), so the
# sentence that sets them side by side states both counts and does not call the difference
# a change; a paired summary would need 10_extract_descriptives.R to write one.
cog_n <- function(index_, session_) {
  if (is.null(cog_desc)) return("NN")
  r <- cog_desc[cog_desc$index == index_ & cog_desc$session == session_, , drop = FALSE]
  if (nrow(r) != 1 || is.na(r$n[1])) return("NN")
  as.character(r$n[1])
}

# Model identifiers of the Part B pre/post fits, composed from the ids in _config.R so
# the manuscript names a model in exactly one place: the single-index models carry the
# index as a suffix, and the joint model has its own entry in LES_P2_MODELS.
.prepost_id <- function(index) les_p2_model_id("cog_prepost", paste0("_", index))

# Per-model, per-session participant and observation counts for the Part B pre/post
# models, written by the cluster summaries job. Until that artefact lands, the
# Participants sentence prints a clearly-marked pending phrase.
prepost_tbl <- .read_csv_if(paper2_results("_prepost_ns.csv"))
prepost_n <- function(model_, session_) {
  if (is.null(prepost_tbl)) return("NN")
  r <- prepost_tbl[prepost_tbl$model == model_ & prepost_tbl$session == session_, , drop = FALSE]
  if (nrow(r) != 1 || is.na(r$n_participants[1])) return("NN")
  as.character(r$n_participants[1])
}
prepost_ns_phrase <- function() {
  if (is.null(prepost_tbl)) return("*[per-model session counts pending the summaries run]*")
  sprintf(paste0("%s at Session 1 and %s at Session 5 for digit span, %s and %s for ",
                 "Stroop interference, and %s and %s for statistical learning"),
          prepost_n(.prepost_id("digit_span"), "pre"),
          prepost_n(.prepost_id("digit_span"), "post"),
          prepost_n(.prepost_id("stroop_interference"), "pre"),
          prepost_n(.prepost_id("stroop_interference"), "post"),
          prepost_n(.prepost_id("asrt_learning"), "pre"),
          prepost_n(.prepost_id("asrt_learning"), "post"))
}

# Gamma-band retained-power fractions under the 30 Hz low-pass, from
# scripts/12_extract_gamma_attenuation.R. Injected so the attenuation quantiles are
# computed from the stored per-participant artefact rather than transcribed; written
# defensively so the prose falls back to a marked approximation if the artefact is
# absent or its columns change.
gamma_att_tbl <- .read_csv_if(paper2_results("_gamma_attenuation.csv"))
gamma_att <- function(what = c("median", "q25", "q75"),
                      col = "retained_fraction") {
  what <- match.arg(what)
  if (is.null(gamma_att_tbl) || !col %in% names(gamma_att_tbl)) return(NA_character_)
  v <- gamma_att_tbl[[col]]
  if (!length(v) || all(is.na(v))) return(NA_character_)
  q <- stats::quantile(v, c(.25, .5, .75), na.rm = TRUE)
  val <- switch(what, q25 = q[[1]], median = q[[2]], q75 = q[[3]])
  # Plain "%" (not "\\%"): the value lands in markdown prose, where Pandoc escapes it.
  paste0(formatC(100 * val, format = "f", digits = 1), "%")
}
gamma_att_ready <- function() !is.na(gamma_att("median"))
gamma_att_clause <- function() {
  if (gamma_att_ready()) {
    sprintf(paste0("the filter passes a median of %s of the power the aperiodic background ",
                   "carries in that band (interquartile range %s to %s), its response falling ",
                   "from a half at 30 Hz to a tenth at 45 Hz"),
            gamma_att("median"), gamma_att("q25"), gamma_att("q75"))
  } else {
    paste0("the filter passes a fraction of the power the aperiodic background carries in ",
           "that band *[pending the gamma-attenuation artefact]*")
  }
}

# Companion clause: the observed 30-45 Hz power relative to what the filter would pass of
# the aperiodic background, fitted once over 2-40 Hz after the filter's response is divided
# out and once to the passband alone. Values near or below 1 mean the band holds no more
# than the attenuated tail of the broadband spectrum; values well above 1 would point to
# energy the low-pass did not remove in proportion (mains, EMG, the noise floor).
gamma_att_obs_clause <- function() {
  if (!gamma_att_ready() ||
      !all(c("observed_over_transmitted", "observed_over_transmitted_passband") %in%
           names(gamma_att_tbl))) {
    return("*[observed-band ratio pending the gamma-attenuation artefact]*")
  }
  # Both values are medians: the calling sentence (supplement S3) opens with "At the median".
  sprintf("%s of that amount, and %s when the background is fitted to the passband alone",
          gamma_att("median", col = "observed_over_transmitted"),
          gamma_att("median", col = "observed_over_transmitted_passband"))
}

# The article's comparison of the observed gamma-band power with what the filter would pass
# of the aperiodic background: the median ratio and the number of recordings above 1, so
# that the sentence claims no more than S3, which qualifies it the same way. A marker when
# the median itself exceeds 1.
gamma_obs_sentence <- function() {
  v <- if (is.null(gamma_att_tbl)) NULL else gamma_att_tbl$observed_over_transmitted
  if (is.null(v) || !any(is.finite(v))) {
    return("*[The observed gamma-band ratio will appear here once step 12 has run.]*")
  }
  v <- v[is.finite(v)]
  if (stats::median(v) > 1) {
    return("**[Check: at the median, the observed gamma-band power exceeds what the filter would pass of the background. Revise this passage.]**")
  }
  k <- sum(v > 1)
  sprintf(paste0("The power observed there is, at the median, %s of what the filter would pass ",
                 "of that background, and exceeds it in %s of the %s recordings (Section S3), ",
                 "so the gamma predictor is not a valid index of gamma-band activity."),
          gamma_att("median", col = "observed_over_transmitted"),
          if (k == 0) "none" else .odiag_word(k), .odiag_word(length(v)))
}

# --- Resting-state spectral settings (results/_rseeg_settings.csv) -----------------
# Steps 03, 07 and 12 record the electrode set and the Welch, specparam and low-pass
# settings they compute with (les_p2_write_rseeg_settings() in scripts/_config.R). rss()
# prints each setting the two documents state from that record, and from P2_RSEEG_TYPED,
# the values the text has stated, while the record is absent, so the text is unchanged
# until the record is pulled. Some phrases stay typed: the table and figure notes, which
# cannot hold inline code, 'mean correction' (welch_detrend) in S2, and the transmission
# figures that follow from the low-pass settings. rseeg_settings_guard() covers them by
# checking P2_RSEEG_TYPED against the settings the scripts would record now and against
# the record once it exists.
P2_RSEEG_TYPED <- list(
  roi_channels = c("O1", "Oz", "O2", "P3", "Pz", "P4", "P7", "P8"),
  welch_window = "hann", welch_segment_s = 2, welch_overlap = 50, welch_detrend = "mean",
  fit_range = c(2, 40), max_n_peaks = 6, peak_width_limits = c(1, 12),
  min_peak_height = 0.05, peak_threshold = 2, aperiodic_mode = "fixed",
  lowpass_hz = 30, lowpass_order = 4, lowpass_pass_order = 2, srate_hz = 500,
  passband_min_t = 0.9, passband = c(2, 18), background_fit_range = c(2, 40))

# The record as read, or why it cannot be used. A record that cannot be read as one row
# per setting is set aside, so that the text falls back to P2_RSEEG_TYPED and the guard
# names the problem.
#   path  the record's path
# Returns list(tbl, problem): tbl a data.frame of character columns or NULL, problem a
# character scalar or NULL.
.rseeg_read_record <- function(path = paper2_results("_rseeg_settings.csv")) {
  if (!file.exists(path)) return(list(tbl = NULL, problem = NULL))
  d <- tryCatch(utils::read.csv(path, colClasses = "character", na.strings = character()),
                error = function(e) NULL)
  if (is.data.frame(d) && identical(names(d), LES_P2_RSEEG_SETTINGS_COLS) &&
      !anyDuplicated(d$setting)) return(list(tbl = d, problem = NULL))
  list(tbl = NULL,
       problem = paste0("results/_rseeg_settings.csv cannot be read as one row per ",
                        "setting with script, setting, value and unit"))
}
.rseeg_record <- .rseeg_read_record()

# One setting's value from a table of rows (the record, or the scripts' rows below), split
# at ";" and numeric when every element is a number. NULL when the table is absent or has
# no row for the setting.
.rseeg_value <- function(setting, tbl = .rseeg_record$tbl) {
  if (!is.data.frame(tbl)) return(NULL)
  v <- tbl$value[tbl$setting == setting]
  if (length(v) != 1L) return(NULL)
  .rseeg_as_num(strsplit(v, ";", fixed = TRUE)[[1]])
}
.rseeg_as_num <- function(v) {
  n <- suppressWarnings(as.numeric(v))
  if (length(v) && !anyNA(n)) n else v
}
# TRUE when two values agree: numbers within a relative 1e-9, anything else exactly.
.rseeg_same <- function(a, b) {
  if (is.null(a) || is.null(b) || length(a) != length(b)) return(FALSE)
  a <- .rseeg_as_num(a); b <- .rseeg_as_num(b)
  if (is.numeric(a) && is.numeric(b)) return(all(abs(a - b) <= 1e-9 * pmax(1, abs(b))))
  identical(as.character(a), as.character(b))
}

# One setting formatted for the prose, from the record when it holds the setting and from
# P2_RSEEG_TYPED otherwise.
#   setting  a name in P2_RSEEG_TYPED
#   as       "num" (a number as digits), "range" ("2--40", which Pandoc sets as an en
#            dash), "max" (the upper end), "word" (a whole number up to nine in words),
#            "count" (the number of elements in words), "ordinal" ("fourth"), "pct" (a
#            fraction as a percentage, without the sign), "list" (comma-separated),
#            "label" (capitalised) or "mode" (the aperiodic mode as the text names it)
# Returns a character scalar.
rss <- function(setting, as = c("num", "range", "max", "word", "count", "ordinal", "pct",
                                "list", "label", "mode")) {
  as <- match.arg(as)
  if (!setting %in% names(P2_RSEEG_TYPED)) stop("rss(): no typed value for ", setting)
  v <- .rseeg_value(setting)
  if (is.null(v)) v <- P2_RSEEG_TYPED[[setting]]
  num <- function(x) if (is.numeric(x)) sprintf("%.15g", x) else as.character(x)
  whole <- is.numeric(v) && length(v) == 1L && v == round(v)
  switch(as,
         num   = paste(num(v), collapse = ", "),
         range = paste0(num(v[1]), "--", num(v[length(v)])),
         max   = num(if (is.numeric(v)) max(v) else v[length(v)]),
         word  = if (whole && v >= 0 && v <= 9) .p2_word(v) else num(v[1]),
         count = .p2_word(length(v)),
         ordinal = if (whole && v >= 1 && v <= 10) {
           c("first", "second", "third", "fourth", "fifth", "sixth", "seventh", "eighth",
             "ninth", "tenth")[v]
         } else paste0(num(v[1]), "th"),
         pct   = num(if (is.numeric(v)) round(100 * v, 10) else v),
         list  = paste(v, collapse = ", "),
         label = paste0(toupper(substring(v[1], 1, 1)), substring(v[1], 2)),
         mode  = if (identical(as.character(v), "fixed")) "fixed (knee-free)" else
           num(v[1]))
}

# The rows steps 03, 07 and 12 would record if they ran now, built by the scripts' own row
# builders from the definitions parsed out of the scripts. Only the named definitions are
# evaluated, so no package is loaded and no data are read. LES_AP_FIT_MAX_HZ reads as
# unset, because the text states the reported decomposition. 12's passband ends on a bin of
# the spectra's frequency grid, which only the stored spectra hold. Here the grid is
# welch_psd()'s at the sampling rate 12 assumes, which is the spectra's grid when every
# recording has that rate.
#   dir  the scripts folder
# Returns the rows as a data.frame, or the error message as a character scalar.
.rseeg_parse_scripts <- function(dir = here::here("paper_2_plasticity", "scripts")) {
  want <- list(
    "03_extract_resting_state_eeg.R" = c("LES_RS_POSTERIOR", "welch_psd",
                                         ".les_rs_settings_rows"),
    "07_extract_aperiodic.R" = c(".les_ap_fit_max_hz", "LES_AP_SETTINGS",
                                 ".les_ap_settings_rows"),
    "12_extract_gamma_attenuation.R" = c("LES_LOWPASS_HZ", "LES_LOWPASS_ORD",
                                         "LES_RS_SRATE_HZ", "LES_PASSBAND_MIN_T",
                                         ".lp_single_pass_hz", ".lowpass_power",
                                         ".les_passband_hz", ".les_gamma_settings_rows"))
  tryCatch({
    env <- new.env(parent = globalenv())
    env$Sys.getenv <- function(x = NULL, unset = "", names = NA) unset
    for (f in names(want)) {
      got <- character()
      for (e in parse(file.path(dir, f), keep.source = FALSE)) {
        if (is.call(e) && identical(e[[1]], as.name("<-")) && is.name(e[[2]]) &&
            as.character(e[[2]]) %in% want[[f]]) {
          eval(e, env)
          got <- c(got, as.character(e[[2]]))
        }
      }
      if (length(miss <- setdiff(want[[f]], got))) {
        stop(f, " no longer defines ", paste(miss, collapse = ", "))
      }
    }
    fs <- env$LES_RS_SRATE_HZ
    fr <- env$LES_AP_SETTINGS$fit_range
    grid <- env$welch_psd(numeric(10 * fs), fs)$freqs
    rbind(env$.les_rs_settings_rows(), env$.les_ap_settings_rows(),
          env$.les_gamma_settings_rows(env$.les_passband_hz(grid, fr), fr))
  }, error = function(e) conditionMessage(e))
}
.rseeg_scripts_now <- .rseeg_parse_scripts()

# The settings each document states, for the guard placed in it. The article states the
# electrode count, the low-pass corner (in the Method and in two notes) and the peak
# threshold. Its gamma clause quotes the filter's transmission at 30 and 45 Hz, which also
# rests on the filter's order and the sampling rate.
.P2_RSEEG_DOC <- list(
  article = c("roi_channels", "lowpass_hz", "lowpass_order", "lowpass_pass_order",
              "srate_hz", "peak_threshold"),
  supplement = names(P2_RSEEG_TYPED))

# Guard on the typed settings, placed after the sentence on the Welch estimate in the
# article's Method and in S2. It returns "" while every setting the document states, as
# P2_RSEEG_TYPED holds it, agrees with the settings the scripts would record now (so a
# changed script is caught before its next run) and, once the record exists, with the
# record, and while the record agrees with the scripts on every setting they record.
# Otherwise it returns a marker naming each disagreement. Numbers agree within a relative
# 1e-9, text exactly.
#   doc       "article" or "supplement", which selects the settings checked
#   scripts   the scripts' rows, or the message of a failed parse
#   record    the record as .rseeg_read_record() returns it
rseeg_settings_guard <- function(doc = c("article", "supplement"),
                                 scripts = .rseeg_scripts_now, record = .rseeg_record) {
  doc <- match.arg(doc)
  keys <- .P2_RSEEG_DOC[[doc]]
  txt <- function(v) paste(v, collapse = ";")
  differ <- function(tbl, what) {
    bad <- keys[!vapply(keys, function(k)
      .rseeg_same(P2_RSEEG_TYPED[[k]], .rseeg_value(k, tbl)), logical(1))]
    if (!length(bad)) return(character())
    paste0(what, " ", paste(vapply(bad, function(k) {
      v <- .rseeg_value(k, tbl)
      sprintf("%s %s (typed %s)", k, if (is.null(v)) "missing" else txt(v),
              txt(P2_RSEEG_TYPED[[k]]))
    }, character(1)), collapse = ", "))
  }
  issues <- character()
  if (is.character(scripts)) {
    issues <- c(issues, paste0("the settings of scripts 03, 07 and 12 could not be read ",
                               "from their code (", scripts, ")"))
  } else {
    issues <- c(issues, differ(scripts, "the scripts now give"))
  }
  if (!is.null(record$problem)) issues <- c(issues, record$problem)
  if (is.data.frame(record$tbl)) {
    issues <- c(issues, differ(record$tbl, "results/_rseeg_settings.csv gives"))
    if (is.data.frame(scripts)) {
      stale <- scripts$setting[!vapply(seq_len(nrow(scripts)), function(i)
        .rseeg_same(.rseeg_value(scripts$setting[i], scripts),
                    .rseeg_value(scripts$setting[i], record$tbl)), logical(1))]
      if (length(stale)) {
        issues <- c(issues, paste0("results/_rseeg_settings.csv no longer matches the ",
                                   "scripts on ", paste(stale, collapse = ", "),
                                   ", so the step that records them should be rerun"))
      }
    }
  }
  if (!length(issues)) return("")
  sprintf(paste0(" **[Check: %s. Revise P2_RSEEG_TYPED in manuscript_setup.R and every ",
                 "phrase that states these settings, the table and figure notes among ",
                 "them.]**"), paste(issues, collapse = "; "))
}

# Session 4 judgement trials that Paper 1's accuracy extraction cannot read, which the Part A
# trajectory inherits through build_paper1_accuracy() (ISSUES.md G10-03). Counted as Paper 1
# counts them: split exports and semicolon-delimited logs, not the unread duplicate of a run
# that is read.
.s4_gap_tbl <- .read_csv_if(paper1_results("_accuracy_input_gaps.csv"))
# Only the participants in the fitted Part A models are counted: the trajectory sample less
# those the pooled model's listwise deletion removed, as its fit record lists them.
s4_gap_sentence <- function() {
  if (is.null(.s4_gap_tbl)) return("*[Session 4 input gaps pending the accuracy extraction]*")
  ids <- unique(.s4_gap_tbl$participant_lab_ID[
    .s4_gap_tbl$reason %in% c("split_export", "semicolon_delimited")])
  fm <- .p2_fitmeta
  if (!is.null(fm) && "listwise_dropped" %in% names(fm)) {
    dropped <- fm$listwise_dropped[fm$model_tag == LES_P2_MODELS[["predictive"]]]
    dropped <- if (length(dropped) == 1L && !is.na(dropped))
      as.integer(sub(" .*", "", trimws(strsplit(dropped, ";")[[1]]))) else integer()
    ids <- setdiff(ids, c(dropped, as.integer(LES_P1_PROTOCOL_DEVIATION$participant_lab_ID)))
  }
  n <- length(ids)
  if (!n) return("")
  word <- if (n <= 9) c("One participant in these models contributes",
                        "Two participants in these models contribute",
                        "Three participants in these models contribute",
                        "Four participants in these models contribute",
                        "Five participants in these models contribute",
                        "Six participants in these models contribute",
                        "Seven participants in these models contribute",
                        "Eight participants in these models contribute",
                        "Nine participants in these models contribute")[n] else
    paste(n, "participants in these models contribute")
  paste0(word, " no Session 4 judgements, because their Session 4 logs were exported in a ",
         "form the extraction does not read [@lesstransfer2026]. They enter the models ",
         "through their other sessions.")
}

# The Participants prose counts trajectories with Paper 1's usable_accuracy stage, which
# carries the language split, while the flow figure draws Paper 2's trajectory stage, which
# does not. The two count the same participants (Part A's trajectory is built from Paper
# 1's accuracy files); the guard prints a marker if a re-extraction ever separates them
# (ISSUES.md G15-24).
traj_guard <- function() {
  a <- flow_n("usable_accuracy"); t <- flow_n("trajectory")
  if (identical(a, "NN") || identical(t, "NN") || identical(a, t)) return("")
  sprintf(" **[Check: %s participants have usable judgement data but %s contributed a trajectory; the counts here and in the flow figure differ.]**", a, t)
}

# Realised spacing of the sessions, from the companion's _session_intervals.csv (written by
# paper_1_transfer/scripts/00_extract_participants.R from the session dates in the
# participant key; ISSUES.md R2-65, R1-03). NULL until that script next runs, and until then
# the Method reads as before.
sess_int_tbl <- .read_csv_if(paper1_results("_session_intervals.csv"))
# The Participants paragraph's sentence on the interval between the two home sessions of the
# battery, whose change Part B models: its median and range in days over the participants
# who attended both. "" without the record, and a marker when the record cannot give the
# interval or when someone attended the two in reverse order, whom the statistics leave out
# but the count includes (les_session_interval(), _shared/R/06_manuscript_helpers.R).
session_battery_sentence <- function() {
  if (is.null(sess_int_tbl)) return("")
  p <- LES_P2_COG_SESSIONS
  r <- les_session_interval(sess_int_tbl, p)
  if (is.null(r)) {
    return(sprintf(" **[Check: the stored session intervals lack the interval from Session %s to Session %s.]**",
                   p[1], p[2]))
  }
  if (r$n_reversed > 0) {
    return(sprintf(paste0(" **[Check: %s participant(s) attended Session %s before Session %s. ",
                          "The interval leaves them out, and the sentence must say so.]**"),
                   r$n_reversed, p[2], p[1]))
  }
  sprintf(paste0(" Among the %s participants who attended both home sessions, Session %s ",
                 "followed Session %s by a median of %s (range %s--%s)."),
          .p2_word(r$n_participants), p[2], p[1], les_days(r$median_days),
          les_days(r$min_days, FALSE), les_days(r$max_days, FALSE))
}
# Guard on the spacing this paper types, 'one week apart' and 'about four and a half months', in the
# Part A Method, where the guard stands, in the note of the accuracy-trajectory figure, in
# the Discussion and in the note of the supplement's laboratory-phase figure, against the
# bands Paper 1 applies (les_spacing_check()). "" without the record and while every stored
# median lies in its band, and otherwise one marker naming each contradicted phrase and any
# interval the record lacks.
session_spacing_guard <- function() {
  chk <- les_spacing_check(sess_int_tbl)
  if (!length(chk$off) && !length(chk$missing)) return("")
  places <- paste0("the session spacing typed here, in the note of the accuracy-trajectory ",
                   "figure, in the Discussion and in the note of the supplement's ",
                   "laboratory-phase figure")
  lack <- if (length(chk$missing)) paste0("the stored session intervals lack the interval",
                                          if (length(chk$missing) > 1L) "s", " ",
                                          .les_and(chk$missing))
  if (!length(chk$off)) return(paste0(" **[Check: ", lack, ", so ", places, " is unchecked.]**"))
  paste0(" **[Check: ", places, " no longer describes the stored medians: ", .les_and(chk$off),
         ".", if (!is.null(lack)) paste0(" Also, ", lack, "."), "]**")
}

# The record that step 04 writes beside each fit and step 06 pools into
# _pooled_fit_metadata.csv. The Participants section, the flow figure, the descriptive
# overview, the PSIS-LOO paragraph and the Limitations take their fitted samples from it
# through fit_n(), because a sample size belongs to the fit whose posterior is reported. They
# were read from the projection-predictive paths, where 08 recounted the participants in the
# fit's data and 08b could only transcribe the count, until the article stopped reporting
# those paths (ISSUES.md G15-02, G13-01). A model without exactly one row prints "NN".
.p2_fitmeta <- .read_csv_if(paper2_results("_pooled_fit_metadata.csv"))
fit_n <- function(model_id) {
  if (is.null(.p2_fitmeta) ||
      !all(c("model_tag", "n_participants") %in% names(.p2_fitmeta))) return("NN")
  n <- .p2_fitmeta$n_participants[.p2_fitmeta$model_tag == model_id]
  if (length(n) != 1L || !is.finite(n)) "NN" else as.character(n)
}

# The participants a model loses to a missing Stroop score alone, read from the listwise
# deletion its fit recorded ("<id> [<columns>]; ..."): those whose only missing column is
# z_stroop. NA when the record is absent.
p2_stroop_only_dropped <- function(model_id = LES_P2_MODELS[["predictive"]]) {
  if (is.null(.p2_fitmeta) || !all(c("model_tag", "listwise_dropped") %in% names(.p2_fitmeta)))
    return(NA_integer_)
  x <- .p2_fitmeta$listwise_dropped[.p2_fitmeta$model_tag == model_id]
  if (length(x) != 1L || is.na(x)) return(NA_integer_)
  cols <- sub("^[^[]*\\[(.*)\\]$", "\\1", trimws(strsplit(as.character(x), ";", fixed = TRUE)[[1]]))
  sum(cols == "z_stroop")
}
# The Participants section's sentence on the gap between the candidates with usable
# resting-state EEG and the fitted raw-band sample. Since the Stroop screen of 17 October
# 2026 that gap is several participants, not the one it was. The sentence states the
# participants missing only a Stroop score and prints a marker when they do not account for
# the gap.
p2_rseeg_gap_sentence <- function() {
  k <- p2_stroop_only_dropped()
  gap <- suppressWarnings(as.integer(flow_n("usable_rseeg")) -
                            as.integer(fit_n(LES_P2_MODELS[["predictive"]])))
  if (is.na(k) || is.na(gap)) return(" *[The participants listwise deletion removes will appear here.]*")
  if (k != gap) {
    return(paste0(" **[Check: the participants missing only a Stroop score no longer account ",
                  "for the gap between the resting-state candidates and the fitted sample. ",
                  "Revise this sentence.]**"))
  }
  sprintf(paste0(" The difference is %s with usable resting-state EEG and no valid baseline ",
                 "Stroop score, whom listwise deletion removes."),
          if (k == 1L) "one participant" else paste(.odiag_word(k), "participants"))
}

# The Stroop task-performance screen (ISSUES.md G10-01, decided 17 October 2026). Step 01
# writes its counts per cognitive session to _stroop_screen.csv: the sessions with Stroop
# test trials, those kept, and those excluded for too few trials, for answering with the
# word (at least half of the incongruent responses) or for low accuracy otherwise, with the
# threshold, the lowest accuracy kept and the highest screened out.
stroop_screen_tbl <- .read_csv_if(paper2_results("_stroop_screen.csv"))
.stroop_scr <- function(session, col) {
  if (is.null(stroop_screen_tbl) || !col %in% names(stroop_screen_tbl)) return(NA_real_)
  v <- stroop_screen_tbl[[col]][stroop_screen_tbl$session == session]
  if (length(v) != 1L) NA_real_ else v
}
# The Method's sentences on the screen.
stroop_screen_sentence <- function() {
  s1 <- LES_P2_COG_SESSIONS[1]; s5 <- LES_P2_COG_SESSIONS[2]
  v <- c(thr = .stroop_scr(s1, "min_accuracy"), w1 = .stroop_scr(s1, "n_responded_to_word"),
         l1 = .stroop_scr(s1, "n_low_accuracy"), w5 = .stroop_scr(s5, "n_responded_to_word"),
         l5 = .stroop_scr(s5, "n_low_accuracy"))
  if (anyNA(v)) return(" *[The counts of the Stroop screen will appear here once step 01 has run.]*")
  sprintf(paste0(
    " The Stroop index averages correct trials only, each response being scored against the ",
    "ink colour, and a session in which fewer than %d%% of the incongruent trials were ",
    "answered with the ink colour received no Stroop score. The screen withheld the Stroop ",
    "score, but not the other two indices, of %s Session-1 batteries, %s from participants ",
    "who answered with the word and %s with low accuracy on both trial types, and of %s at ",
    "Session 5 (Section S1)."),
    as.integer(round(100 * v[["thr"]])), .odiag_word(v[["w1"]] + v[["l1"]]),
    .odiag_word(v[["w1"]]), .odiag_word(v[["l1"]]), .odiag_word(v[["w5"]] + v[["l5"]])) |>
    paste0(stroop_too_few_sentence(detail = FALSE))
}
# The batteries that kept too few Stroop trials within the reaction-time window to be scored,
# which the screen does not count. Without this sentence the Method's count of baseline
# batteries and its Session 1 Stroop n would differ by one more than the screen accounts for.
# "" when no battery fell short at either session. The article gives the count alone, and S1
# also the threshold and the window (detail = TRUE).
stroop_too_few_sentence <- function(detail = TRUE) {
  n <- vapply(LES_P2_COG_SESSIONS, function(s) .stroop_scr(s, "n_too_few_trials"), 0)
  if (anyNA(n)) {
    return(" *[The count of Stroop batteries with too few trials will appear here once step 01 has run.]*")
  }
  cap <- function(x) paste0(toupper(substr(x, 1L, 1L)), substring(x, 2L))
  out <- vapply(seq_along(n), function(i) {
    if (n[i] == 0) return("")
    who <- sprintf("%s further Session %d %s", cap(.odiag_word(n[i])),
                   as.integer(LES_P2_COG_SESSIONS[i]), if (n[i] == 1) "battery" else "batteries")
    if (!detail) return(sprintf(" %s had too few Stroop trials to be scored.", who))
    sprintf(" %s kept fewer than %d Stroop trials within the %d--%d ms window and received no Stroop score.",
            who, as.integer(LES_P2_MIN_OBS_STROOP), as.integer(LES_P2_RT_MIN), as.integer(LES_P2_RT_MAX))
  }, "")
  paste(out, collapse = "")
}

# --- The Session 5 materials (results/_retest_materials.csv, step 14) ------------------
# Whether the retest at Session 5 ran the Session 1 materials (ISSUES.md R2-65). The Method's
# sentence and the paragraph of S1 print the record, and give a marker when it no longer
# bears them out: a task whose version or stimulus list changed between the sessions, ASRT
# counts that do not add up, or no participant with a different sequence.
retest_tbl <- .read_csv_if(paper2_results("_retest_materials.csv"))
.retest_state <- function(tbl = retest_tbl) {
  if (is.null(tbl)) {
    return(list(msg = " *[The record of the Session 5 materials will appear here once step 14 has run.]*"))
  }
  need <- c("task", "task_version_s1", "task_version_s5", "spreadsheet_s1", "spreadsheet_s5",
            "n_both", "n_same_sequence", "n_partly_same_sequence", "n_different_sequence")
  if (!all(need %in% names(tbl))) {
    return(list(msg = " **[Check: the record of the Session 5 materials lacks one of its columns.]**"))
  }
  r <- lapply(stats::setNames(nm = c("stroop", "digit_span", "asrt")),
              function(k) tbl[tbl$task == k, , drop = FALSE])
  if (any(vapply(r, nrow, 1L) != 1L)) {
    return(list(msg = " **[Check: the record of the Session 5 materials lacks a task.]**"))
  }
  same <- function(a, b) {
    a <- as.character(a); b <- as.character(b)
    !is.na(a) && !is.na(b) && nzchar(a) && identical(a, b)
  }
  unchanged <- all(vapply(r, function(x) same(x$task_version_s1, x$task_version_s5), NA)) &&
    same(r$stroop$spreadsheet_s1, r$stroop$spreadsheet_s5) &&
    same(r$digit_span$spreadsheet_s1, r$digit_span$spreadsheet_s5)
  a <- r$asrt
  n <- c(both = a$n_both, same = a$n_same_sequence, partly = a$n_partly_same_sequence,
         diff = a$n_different_sequence)
  if (!unchanged || anyNA(n) || sum(n[-1]) != n[["both"]] || n[["diff"]] == 0) {
    return(list(msg = " **[Check: the record of the Session 5 materials no longer bears out this passage. Revise it.]**"))
  }
  list(msg = "", n = n)
}
# The Method's sentences, which follow the pointer to S1.
retest_sentence <- function(tbl = retest_tbl) {
  st <- .retest_state(tbl)
  if (nzchar(st$msg)) return(st$msg)
  sprintf(paste0(
    " At Session 5, the three tasks ran the versions of Session 1, and the Stroop and ",
    "digit-span tasks the same stimulus lists. The ASRT pattern sequence, however, varied ",
    "between runs, so %s of the %s participants with an ASRT score at both sessions were ",
    "given a new sequence at Session 5 (Section S1)."),
    .odiag_word(st$n[["diff"]]), .odiag_word(st$n[["both"]]))
}
# S1's paragraph. A sequence and its rotations give the same repeating pattern, so step 14
# counts them as one, which leaves 4!/4 = 6 distinct sequences, and random assignment would
# give each participant the same sequence again with probability 1/6.
retest_s1_paragraph <- function(tbl = retest_tbl) {
  st <- .retest_state(tbl)
  if (nzchar(st$msg)) return(trimws(st$msg))
  n <- st$n
  partly <- if (n[["partly"]] > 0) {
    sprintf(", %s, whose exports at one session held more than one sequence, met part of it again,",
            .odiag_word(n[["partly"]]))
  } else ""
  sprintf(paste0(
    "Session 5 ran the same versions of the three tasks as Session 1, and the Stroop and ",
    "digit-span tasks presented the same stimulus lists (`14_extract_retest_materials.R`). The ",
    "ASRT pattern sequence varied between runs. A sequence and its rotations, such as 2-1-3-4 ",
    "and 1-3-4-2, make the same repeating pattern, so we counted them as one, which leaves six ",
    "distinct sequences of the four positions. Of the %s participants with an ASRT score at both ",
    "sessions, %s met their Session 1 sequence again at Session 5%s and %s met a different one. ",
    "If each run had drawn one of the six sequences at random, about %s would have met theirs ",
    "again."),
    .odiag_word(n[["both"]]), .odiag_word(n[["same"]]), partly, .odiag_word(n[["diff"]]),
    .odiag_word(round(n[["both"]] / 6)))
}

# The Part A fits on the judgement trials of the companion paper's earlier reaction-time
# screen. Until 19 October 2026 the trajectory inherited that screen (200-4000 ms) from
# Paper 1's extraction without this paper saying so. It removed about a fifth of the
# judgements, selected on accuracy, and fell unequally on the two language groups. Both papers
# now keep every judgement (ISSUES.md G06-03). The screened fits, which also carry the
# screened Stroop index, are frozen under a _rtscreen tag: copied from the pooled tables at
# 933279c, and written by no stage. They are compared below with the fits in results/.
.p2_rtscreen_post <- .read_csv_if(paper2_results("_pooled_posterior_summaries_rtscreen.csv"))
.p2_rtscreen_meta <- .read_csv_if(paper2_results("_pooled_fit_metadata_rtscreen.csv"))
# The sensitivity analysis the author asked for: the Part A fits on the unscreened Stroop
# index, frozen at 724d946 under a _stroop_noscreen tag (no stage writes them). Those fits are
# on the reaction-time-screened trials, so they are compared with the screened-index fits on
# the same trials, the frozen _rtscreen table, and with the fits in results/ only while that
# table is missing.
.p2_noscreen_post <- .read_csv_if(paper2_results("_pooled_posterior_summaries_stroop_noscreen.csv"))
.p2_noscreen_meta <- .read_csv_if(paper2_results("_pooled_fit_metadata_stroop_noscreen.csv"))
.p2_noscreen_rel  <- .read_csv_if(paper2_results("_predictor_reliability_stroop_noscreen.csv"))
.p2_partA_keys <- c("predictive", "predictive_gender", "predictive_aperiodic",
                    "predictive_aperiodic_gender")
.p2_stroop_ref_post <- function() if (is.null(.p2_rtscreen_post)) post_tbl else .p2_rtscreen_post
.p2_stroop_ref_n <- function(model_id) {
  if (is.null(.p2_rtscreen_meta)) return(fit_n(model_id))
  n <- .p2_rtscreen_meta$n_participants[.p2_rtscreen_meta$model_tag == model_id]
  if (length(n) != 1L || !is.finite(n)) "NN" else as.character(n)
}
# TRUE for the individual-difference terms of a Part A model, the predictors' main effects
# and their interactions with session, and FALSE for the design terms. The session slope
# itself (z_session_time) matches the z_ prefix but is a design term.
.p2_is_predictor_term <- function(parameter) {
  grepl("^(z_session_time:)?z_", parameter) & parameter != "z_session_time" &
    !grepl("grammatical_property", parameter)
}
# Per term of the four Part A models: the median under both indices and whether the 95%
# interval excludes zero under each. predictor is TRUE for the individual-difference terms
# (main effects and their interactions with session) and FALSE for the design terms. NULL
# while either table is missing.
.p2_stroop_sens <- function() {
  if (is.null(.p2_noscreen_post) || is.null(.p2_stroop_ref_post())) return(NULL)
  ids <- unname(LES_P2_MODELS[.p2_partA_keys])
  a <- .p2_noscreen_post[.p2_noscreen_post$model %in% ids, , drop = FALSE]
  ref <- .p2_stroop_ref_post()
  b <- ref[ref$model %in% ids, , drop = FALSE]
  j <- merge(a, b, by = c("model", "parameter"), suffixes = c(".u", ".s"))
  if (!nrow(j)) return(NULL)
  j$cred.u <- j$ci_low.u > 0 | j$ci_high.u < 0
  j$cred.s <- j$ci_low.s > 0 | j$ci_high.s < 0
  j$predictor <- .p2_is_predictor_term(j$parameter)
  j
}
# The sentence naming the design terms whose 95% interval excludes zero in only one of the
# two fits a comparison table from .p2_stroop_sens() or .p2_rt_sens() holds. `when_u` and
# `when_s` complete "excluded zero only ..." for a term that does so in the .u or the .s fit
# alone. Terms that change in opposite directions print a marker, since one phrase cannot
# describe both.
.p2_design_change_txt <- function(j, when_u, when_s) {
  design <- j[!j$predictor & j$cred.u != j$cred.s, , drop = FALSE]
  if (!nrow(design)) return(" No design term changed either.")
  if (!all(design$cred.u) && !all(design$cred.s)) {
    return(" **[Check: design terms changed their relation to zero in both directions. Name them.]**")
  }
  rp <- LES_P2_MODELS[["predictive"]]; rg <- LES_P2_MODELS[["predictive_gender"]]
  lab <- ifelse(design$parameter == "z_session_time", "the session slope",
           ifelse(grepl("verb_object_number_agreement", design$parameter),
                  "the session-by-property term of verb--object number agreement",
                  ifelse(grepl("gender_agreement", design$parameter),
                         "the session-by-property term of gender agreement", "a design term")))
  where <- ifelse(design$model == rp, "the pooled raw-band model",
                  ifelse(design$model == rg, "the gender-agreement model", "an aperiodic model"))
  paste0(" Among the design terms, ", paste(unique(paste0(lab, " in ", where)), collapse = " and "),
         " excluded zero only ", if (all(design$cred.u)) when_u else when_s, ".")
}
# The article points to this comparison through partA_sens_pointer(), below, together with
# the reaction-time comparison. Supplement S1's paragraph on it:
stroop_sens_sentence <- function() {
  j <- .p2_stroop_sens()
  if (is.null(j) || is.null(.p2_noscreen_meta)) {
    return("*[The comparison with the unscreened Stroop index will appear here.]*")
  }
  rp <- LES_P2_MODELS[["predictive"]]; rg <- LES_P2_MODELS[["predictive_gender"]]
  n_u <- .p2_noscreen_meta$n_participants[.p2_noscreen_meta$model_tag == rp]
  ref <- .p2_stroop_ref_post()
  est <- function(tab, m) report_effect(m, "z_digit_span", tbl = tab)
  pred_change <- sum(j$cred.u[j$predictor] != j$cred.s[j$predictor])
  dmax <- max(abs(j$median.u[j$predictor] - j$median.s[j$predictor]))
  design_txt <- .p2_design_change_txt(j, "without the screen", "with the screen")
  paste0(
    "The Part A models were also fitted without the screen. ",
    if (is.null(.p2_rtscreen_post)) "" else
      paste0("Both fits compared here are on the judgement trials of the companion paper's ",
             "earlier reaction-time screen (Section S9), so the Stroop index is all that ",
             "differs between them. "),
    "Fitted to the unscreened index, the raw-band model comprised ",
    if (length(n_u) == 1L) n_u else "NN", " participants, against ", .p2_stroop_ref_n(rp),
    " with the screen. Working memory's association with overall accuracy was ",
    est(.p2_noscreen_post, rp), " in the pooled model and ", est(.p2_noscreen_post, rg),
    " for gender agreement, against ", est(ref, rp), " and ", est(ref, rg),
    " with the screen. ",
    if (pred_change == 0L) "No individual-difference term of the four Part A models changed its relation to zero" else
      paste0(.odiag_word(pred_change), " individual-difference terms changed their relation to zero **[Check: name them.]**"),
    ", and the largest change in such a term's median was ", apa_num(dmax, digits = 2), ".",
    design_txt)
}
# TRUE while the fits in results/ are still the ones on the reaction-time-screened trials:
# the pooled Part A model has no more trials than its frozen copy.
p2_rt_switch_pending <- function() {
  rp <- LES_P2_MODELS[["predictive"]]
  if (is.null(.p2_rtscreen_meta) || is.null(.p2_fitmeta)) return(TRUE)
  a <- .p2_rtscreen_meta$n_obs[.p2_rtscreen_meta$model_tag == rp]
  b <- .p2_fitmeta$n_obs[.p2_fitmeta$model_tag == rp]
  !(length(a) == 1L && length(b) == 1L && isTRUE(b > a))
}
# Per term of the four Part A models, on every judgement (results/) and on the screened
# trials (the frozen _rtscreen table), as .p2_stroop_sens() gives them for the two Stroop
# indices. NULL while the frozen table is missing or the refits on every judgement are not
# pulled.
.p2_rt_sens <- function() {
  if (is.null(.p2_rtscreen_post) || is.null(post_tbl) || p2_rt_switch_pending()) return(NULL)
  ids <- unname(LES_P2_MODELS[.p2_partA_keys])
  a <- .p2_rtscreen_post[.p2_rtscreen_post$model %in% ids, , drop = FALSE]
  b <- post_tbl[post_tbl$model %in% ids, , drop = FALSE]
  j <- merge(a, b, by = c("model", "parameter"), suffixes = c(".u", ".s"))
  if (!nrow(j)) return(NULL)
  # .u = the screened trials, .s = every judgement, matching .p2_stroop_sens()'s columns.
  j$cred.u <- j$ci_low.u > 0 | j$ci_high.u < 0
  j$cred.s <- j$ci_low.s > 0 | j$ci_high.s < 0
  j$predictor <- .p2_is_predictor_term(j$parameter)
  j
}
# Per term of the two raw-band Part A models, on every judgement (results/) and on the
# judgements below the screen's upper bound (the _rtslow refits, Paper 1's slow-bound switch,
# the second sensitivity analysis, added on 27 October 2026 with its role fixed before it was
# fitted). Columns as .p2_rt_sens() gives them: .u = below the bound, .s = every judgement.
# NULL until both refits are pooled.
.p2_rtslow_sens <- function() {
  if (is.null(post_tbl)) return(NULL)
  ids <- unname(LES_P2_MODELS[c("predictive", "predictive_gender")])
  if (!all(paste0(ids, "_rtslow") %in% post_tbl$model)) return(NULL)
  a <- post_tbl[post_tbl$model %in% paste0(ids, "_rtslow"), , drop = FALSE]
  a$model <- sub("_rtslow$", "", a$model)
  b <- post_tbl[post_tbl$model %in% ids, , drop = FALSE]
  j <- merge(a, b, by = c("model", "parameter"), suffixes = c(".u", ".s"))
  if (!nrow(j)) return(NULL)
  j$cred.u <- j$ci_low.u > 0 | j$ci_high.u < 0
  j$cred.s <- j$ci_low.s > 0 | j$ci_high.s < 0
  j$predictor <- .p2_is_predictor_term(j$parameter)
  j
}
# The article's one pointer to the Part A sensitivity analyses: the Stroop index without its
# screen, the judgement trials with the companion paper's earlier reaction-time screen, and
# those below that screen's upper bound. It says the conclusions are unchanged only while no
# individual-difference term changes its relation to zero in any comparison, and prints a
# marker otherwise.
partA_sens_pointer <- function() {
  js <- .p2_stroop_sens(); jr <- .p2_rt_sens(); jl <- .p2_rtslow_sens()
  if (is.null(js) || is.null(jr) || is.null(jl)) {
    return(" *[The Part A sensitivity analyses (Stroop screen, reaction-time screen and its upper bound) will be summarised here.]*")
  }
  ch <- function(j) any(j$cred.u[j$predictor] != j$cred.s[j$predictor])
  if (ch(js) || ch(jr) || ch(jl)) {
    return(paste0(" **[Check: an individual-difference term changes its relation to zero ",
                  if (ch(js)) "without the Stroop screen" else if (ch(jr))
                    "on the reaction-time-screened trials" else "below the screen's upper bound",
                  ". Report it here.]**"))
  }
  paste0(" No individual-difference term of the Part A models changed its relation to zero ",
         "without the Stroop task-performance screen, on the companion paper's ",
         "reaction-time-screened trials or on the judgements below ", .p2_slow_ms(), " ms ",
         "(Sections S1 and S9).")
}
# The screen's upper bound, as Paper 1's slow-bound extraction recorded it, or the legacy
# screen's own upper bound while that record is missing.
.p1_rt_slow <- .read_csv_if(paper1_results("_accuracy_rt_screen_rtslow.csv"))
.p2_slow_ms <- function() {
  v <- if (!is.null(.p1_rt_slow)) .p1_rt_slow$rt_max_ms[1] else
    if (!is.null(.p1_rt_sc)) .p1_rt_sc$rt_max_ms[1] else 4000
  format(v, big.mark = ",")
}
# Supplement S9's paragraph on the second sensitivity analysis: the two raw-band Part A
# models refitted to the judgements below the screen's upper bound.
rt_slow_sens_sentence <- function() {
  j <- .p2_rtslow_sens()
  if (is.null(j) || is.null(.p1_rt_slow) || is.null(.p1_rt_all)) {
    return(sprintf("*[The comparison with the judgements below %s ms will appear here once those refits are pulled.]*",
                   .p2_slow_ms()))
  }
  rp <- LES_P2_MODELS[["predictive"]]; rg <- LES_P2_MODELS[["predictive_gender"]]
  n_of <- function(id) {
    v <- if (is.null(.p2_fitmeta)) NULL else .p2_fitmeta$n_obs[.p2_fitmeta$model_tag == id]
    if (length(v) != 1L || !is.finite(v)) "NN" else format(v, big.mark = ",")
  }
  est <- function(m) report_effect(m, "z_digit_span", tbl = post_tbl)
  pred_change <- sum(j$cred.u[j$predictor] != j$cred.s[j$predictor])
  dmax <- max(abs(j$median.u[j$predictor] - j$median.s[j$predictor]))
  n_all <- .p1_rt_all$n_kept[1]; n_sl <- .p1_rt_slow$n_kept[1]
  # The refits postdate the provenance record, which the article's sentences on it leave them
  # out of (.p2_fit_records_partA()), so their date and versions are given here.
  fm <- if (is.null(.p2_fitmeta)) NULL else
    .p2_fitmeta[.p2_fitmeta$model_tag %in% paste0(c(rp, rg), "_rtslow"), , drop = FALSE]
  same <- !is.null(fm) && nrow(fm) == 2L && all(fm$r_version %in% prov("R")) &&
    all(fm$brms_version %in% prov("brms")) && all(fm$cmdstan_version %in% prov("CmdStan"))
  date_txt <- if (same) {
    sprintf(" Both refits were fitted on %s, with the R, brms and CmdStan versions the article reports.",
            paste(.p2_date_words(sort(unique(substr(as.character(fm$fitted_utc), 1, 10)))),
                  collapse = " and "))
  } else " **[Check: the refits below the upper bound lack fit records, or used other versions. State them.]**"
  paste0(
    "A second sensitivity analysis, added once these results were known and with its role ",
    "fixed before it was fitted, applies only the screen's upper bound. It removes the ",
    "judgements of ", .p2_slow_ms(), " ms or more, ", apa_num(100 * (n_all - n_sl) / n_all, digits = 1),
    "% of the total. Refitted to the judgements below that bound, the pooled raw-band model ",
    "comprised ", n_of(paste0(rp, "_rtslow")), " trials, against ", n_of(rp), " on every ",
    "judgement. Working memory's association with overall accuracy was ",
    est(paste0(rp, "_rtslow")), " in the pooled model and ", est(paste0(rg, "_rtslow")),
    " for gender agreement. ",
    if (pred_change == 0L) "No individual-difference term of the two raw-band models changed its relation to zero" else
      paste0(.odiag_word(pred_change), " individual-difference terms changed their relation to zero **[Check: name them.]**"),
    ", and the largest change in such a term's median was ", apa_num(dmax, digits = 2), ".",
    .p2_design_change_txt(j, paste0("below ", .p2_slow_ms(), " ms"), "on every judgement"),
    date_txt)
}
# Supplement S9's paragraph on the reaction-time screen: what it removed, from Paper 1's
# artefacts, and the Part A fits with and without it.
# The Method's clause on the companion paper's refits with a crossed by-item term, from its
# signal-detection contrasts. It makes the comparison byitem_sentence() makes in that
# manuscript (each by-item refit against the refit with the same by-participant structure
# and no item term) and gives how many comparisons change credibility, how many of those are
# for gender agreement, and how near zero the interval that excludes it lies. Until 22 October
# 2026 the clause was typed as "changed none of its gender-agreement conclusions", which the
# refits on every judgement no longer support.
.p1_sdt <- .read_csv_if(paper1_results("_accuracy_sdt_contrasts.csv"))
p1_byitem_clause <- function() {
  pairs <- c("_byitem" = "", "_maxranef_byitem" = "_maxranef")
  props <- names(LES_P1_PROPERTIES)
  need  <- c(outer(paste0("accuracy_", props), c(names(pairs), pairs), paste0))
  if (is.null(.p1_sdt) || !all(need %in% .p1_sdt$model)) {
    return("*[the companion paper's by-item comparison is pending]*")
  }
  d <- .p1_sdt[.p1_sdt$contrast != "value", , drop = FALSE]
  k <- c("measure", "contrast", "mini_language", "session")
  m <- do.call(rbind, lapply(props, function(p) do.call(rbind, lapply(names(pairs), function(tg) {
    x <- merge(d[d$model == paste0("accuracy_", p, pairs[[tg]]), ],
               d[d$model == paste0("accuracy_", p, tg), ], by = k, suffixes = c("", "_item"))
    if (nrow(x)) x$property <- p
    x
  }))))
  a <- m$ci_low > 0 | m$ci_high < 0
  b <- m$ci_low_item > 0 | m$ci_high_item < 0
  f <- m[a != b, , drop = FALSE]
  if (!nrow(f)) {
    return(sprintf("changed the credibility of none of %d signal-detection comparisons", nrow(m)))
  }
  # How far the interval that excludes zero stays from it, as in byitem_sentence().
  margin <- ifelse(a[a != b], pmin(abs(f$ci_low), abs(f$ci_high)),
                   pmin(abs(f$ci_low_item), abs(f$ci_high_item)))
  n_g <- sum(f$property == "gender_agreement")
  sprintf(paste0("changed the credibility of %s of %d signal-detection comparisons (%s for ",
                 "gender agreement), all within %s logits of zero"),
          .odiag_word(nrow(f)), nrow(m),
          if (n_g == nrow(f)) "all" else if (n_g == 0L) "none" else .odiag_word(n_g),
          apa_num(ceiling(100 * max(margin)) / 100, digits = 2))
}
.p1_rt_all   <- .read_csv_if(paper1_results("_accuracy_rt_screen.csv"))
.p1_rt_sc    <- .read_csv_if(paper1_results("_accuracy_rt_screen_rtscreen.csv"))
.p1_rt_bands <- .read_csv_if(paper1_results("_accuracy_rt_bands.csv"))
rt_sens_sentence <- function() {
  j <- .p2_rt_sens()
  if (is.null(j) || is.null(.p1_rt_all) || is.null(.p1_rt_sc) || is.null(.p1_rt_bands)) {
    return("*[The comparison with the reaction-time-screened trials will appear here once the refits on every judgement are pulled.]*")
  }
  b <- .p1_rt_bands[.p1_rt_bands$band != "no_time", , drop = FALSE]
  share <- function(lang) {
    d <- b[b$mini_language == lang, , drop = FALSE]
    100 * sum(d$n_trials[d$band != "kept"]) / sum(d$n_trials)
  }
  acc_of <- function(band) 100 * sum(b$n_correct[b$band == band]) / sum(b$n_trials[b$band == band])
  rp <- LES_P2_MODELS[["predictive"]]; rg <- LES_P2_MODELS[["predictive_gender"]]
  meta_of <- function(tab, col) {
    v <- tab[[col]][tab$model_tag == rp]
    if (length(v) != 1L || !is.finite(v)) "NN" else format(v, big.mark = ",")
  }
  est <- function(tab, m) report_effect(m, "z_digit_span", tbl = tab)
  pred_change <- sum(j$cred.u[j$predictor] != j$cred.s[j$predictor])
  dmax <- max(abs(j$median.u[j$predictor] - j$median.s[j$predictor]))
  n_all <- .p1_rt_all$n_kept[1]; n_sc <- .p1_rt_sc$n_kept[1]
  paste0(
    "Until October 2026, the judgement trials of Part A were those that survive a reaction-time ",
    "screen carried over from the project's earlier preprocessing, which discards judgements of ",
    .p1_rt_sc$rt_min_ms[1], " ms or less or of ", format(.p1_rt_sc$rt_max_ms[1], big.mark = ","),
    " ms or more. The screen has no recorded rationale. It removes ",
    apa_num(100 * (n_all - n_sc) / n_all, digits = 1), "% of the judgements, and it selects on ",
    "accuracy: the fast judgements it removes were ", apa_num(acc_of("fast"), digits = 1),
    "% correct and the slow ones ", apa_num(acc_of("slow"), digits = 1), "%, against ",
    apa_num(acc_of("kept"), digits = 1), "% for those it keeps. It also falls unequally on the ",
    "two language groups (", apa_num(share("Mini-English"), digits = 1), "% of the Mini-English ",
    "group's judgements against ", apa_num(share("Mini-Norwegian"), digits = 1), "% of the ",
    "Mini-Norwegian group's), as @lesstransfer2026 report. Excluding a judgement for being fast or slow ",
    "treats it as an outlier, although nothing marks it as an error, and automatic outlier ",
    "exclusion can bias estimates, including the difference between groups when one rule is ",
    "applied to every group [@miller2023; @karch2023]. Both papers therefore analyse every ",
    "judgement. ",
    "Fitted to the screened trials, the pooled raw-band model comprised ",
    meta_of(.p2_rtscreen_meta, "n_obs"), " trials, against ", meta_of(.p2_fitmeta, "n_obs"),
    " on every judgement. Working memory's association with overall accuracy was ",
    est(.p2_rtscreen_post, rp), " in the pooled model and ", est(.p2_rtscreen_post, rg),
    " for gender agreement on the screened trials, against ", est(post_tbl, rp), " and ",
    est(post_tbl, rg), " on every judgement. ",
    if (pred_change == 0L) "No individual-difference term of the four Part A models changed its relation to zero" else
      paste0(.odiag_word(pred_change), " individual-difference terms changed their relation to zero **[Check: name them.]**"),
    ", and the largest change in such a term's median was ", apa_num(dmax, digits = 2), ".",
    .p2_design_change_txt(j, "on the screened trials", "on every judgement"))
}
# The split-half reliability of the unscreened index, from the frozen table: the step
# between the practice-block change and the screen.
predrel_noscreen <- function(p) {
  if (is.null(.p2_noscreen_rel)) return("*[pending]*")
  r <- .p2_noscreen_rel[.p2_noscreen_rel$predictor == p, , drop = FALSE]
  if (nrow(r) != 1L || is.na(r$reliability_sb[1])) return("NN")
  sub("^0", "", formatC(r$reliability_sb[1], format = "f", digits = 2))
}

# Which fits carry their own record of the versions they were fitted with
# (<model>_fitmeta.rds, pooled into results/_pooled_fit_metadata.csv by step 06), for the
# availability statement. Until October 2026 the statement said the pre/post models wrote
# no record, although they have since 16 September (ISSUES.md G15-11). The projection-
# predictive selection and the participant-grouped cross-validation refit inside their run
# and write none, whatever the table holds.
fitmeta_sentence <- function() {
  tail_txt <- paste0("The projection-predictive selection and the participant-grouped ",
                     "cross-validation refitted their models within the run and wrote no separate ",
                     "record, but they ran in the same environment as the fits.")
  m <- if (is.null(.p2_fitmeta)) character(0) else .p2_fitmeta$model_tag
  has_pp <- any(startsWith(m, LES_P2_MODELS[["cog_prepost"]]))
  has_cs <- any(grepl("_commonsample$", m))
  if (!has_pp && !has_cs) {
    return(paste0("The pre/post models and the common-sample refits ran in the same ",
                  "environment, and the fits reported here predate the per-fit record. ", tail_txt))
  }
  what <- c(if (has_pp) "each of the pre/post models",
            if (has_cs) "each common-sample refit behind the PSIS-LOO comparison")
  paste0("Each Part A fit, as well as ", paste(what, collapse = " and "), ", also carries ",
         "its own record of the R, brms, cmdstanr and CmdStan versions it was fitted with. ",
         tail_txt)
}

# How far the low-pass conditions the reported aperiodic decomposition, for supplement S4:
# 07's decomposition of each eyes-closed spectrum as recorded and with the filter's response
# divided out (12_extract_gamma_attenuation.R, extract_filter_sensitivity()). The sentence
# says by how much the exponent flattens, how closely the participants' standardised
# exponents and alpha peak heights keep their order, and how many peak counts change.
ap_fs_tbl <- .read_csv_if(paper2_results("_aperiodic_filter_sensitivity.csv"))
ap_filter_sentence <- function() {
  need <- c(paste0(c("aperiodic_exponent", "alpha_adj", "n_peaks"), "_recorded"),
            paste0(c("aperiodic_exponent", "alpha_adj", "n_peaks"), "_corrected"))
  d <- ap_fs_tbl
  if (is.null(d) || !all(need %in% names(d))) {
    return(paste0("*[The decomposition with the filter's response divided out is pending; ",
                  "its comparison with the reported one will appear here.]*"))
  }
  d <- d[stats::complete.cases(d[need]), , drop = FALSE]
  z <- function(x) (x - mean(x)) / stats::sd(x)
  dz <- abs(z(d$aperiodic_exponent_corrected) - z(d$aperiodic_exponent_recorded))
  dz_a <- abs(z(d$alpha_adj_corrected) - z(d$alpha_adj_recorded))
  # A correlation can be negative, so the sign is kept when the leading zero goes (ISSUES.md
  # G15-17); the other strippers in this file format quantities that cannot be.
  r2 <- function(a, b) sub("^(-?)0\\.", "\\1.", formatC(stats::cor(a, b), format = "f", digits = 2))
  n_chg <- sum(d$n_peaks_corrected != d$n_peaks_recorded)
  sprintf(paste0("Dividing the filter's response out of each spectrum before the same ",
                 "decomposition flattens the exponent by %s on average but largely preserves ",
                 "the differences between participants: the exponents correlate $r = %s$ ",
                 "with the reported ones, and the median participant moves by %s SD and the ",
                 "furthest by %s SD. The adjusted alpha peak heights correlate $r = %s$ (largest ",
                 "shift %s SD), and the number of fitted peaks changes for %s of the %d ",
                 "participants."),
          formatC(mean(d$aperiodic_exponent_recorded - d$aperiodic_exponent_corrected),
                  format = "f", digits = 2),
          r2(d$aperiodic_exponent_recorded, d$aperiodic_exponent_corrected),
          formatC(stats::median(dz), format = "f", digits = 2),
          formatC(max(dz), format = "f", digits = 1),
          r2(d$alpha_adj_recorded, d$alpha_adj_corrected),
          formatC(max(dz_a), format = "f", digits = 1),
          if (n_chg < 10) c("none", "one", "two", "three", "four", "five", "six", "seven",
                            "eight", "nine")[n_chg + 1] else n_chg,
          nrow(d))
}

# Split-half (Spearman-Brown) internal consistency of the three baseline cognitive
# predictors, from scripts/11_extract_predictor_reliability.R.
predrel_tbl <- .read_csv_if(paper2_results("_predictor_reliability.csv"))
predrel <- function(p) {
  if (is.null(predrel_tbl)) return("NN")
  r <- predrel_tbl[predrel_tbl$predictor == p, , drop = FALSE]
  if (nrow(r) != 1 || is.na(r$reliability_sb[1])) return("NN")
  if (identical(p, "stroop_interference") &&
      (!("stroop_scoring" %in% names(r)) ||
       !identical(as.character(r$stroop_scoring[1]), "test_only") ||
       !("stroop_screen" %in% names(r)) ||
       !identical(as.character(r$stroop_screen[1]), "screened"))) {
    return("*[screened test-only Stroop reliability pending]*")
  }
  sub("^0", "", formatC(r$reliability_sb[1], format = "f", digits = 2))
}
stroop_rel_report <- function() {
  value <- predrel("stroop_interference")
  if (grepl("pending", value, fixed = TRUE) || identical(value, "NN")) {
    return(paste0("Its test-only split-half reliability is ", value, "."))
  }
  sprintf("Its Spearman--Brown reliability is %s, which is low for individual-differences inference.",
          value)
}
# The same quantity for the superseded Stroop index that included the practice block,
# written under a "_stroop_withpractice" tag by a run with LES_P2_STROOP_KEEP_PRACTICE=1.
# The supplement quotes it beside the reported value to say what the change bought. It is
# the one figure here that comes from a variant artefact, so it prints a visible marker
# rather than "NN" when that run has not been made: a missing comparison should be
# obvious in the rendered page, not silently blank.
predrel_prev_tbl <- .read_csv_if(paper2_results("_predictor_reliability_stroop_withpractice.csv"))
predrel_prev <- function(p) {
  if (is.null(predrel_prev_tbl)) return("*[pending the practice-block variant run]*")
  r <- predrel_prev_tbl[predrel_prev_tbl$predictor == p, , drop = FALSE]
  if (nrow(r) != 1 || is.na(r$reliability_sb[1]) ||
      !("stroop_scoring" %in% names(r)) ||
      !identical(as.character(r$stroop_scoring[1]), "with_practice")) {
    return("*[pending the practice-block variant run]*")
  }
  sub("^0", "", formatC(r$reliability_sb[1], format = "f", digits = 2))
}

# Number of random splits behind the split-half estimates, for the appendix text.
predrel_splits <- function() {
  if (is.null(predrel_tbl) || !"n_splits" %in% names(predrel_tbl)) return("NN")
  v <- unique(predrel_tbl$n_splits)
  if (length(v) != 1L) return(paste(range(v), collapse = " to "))
  formatC(v, format = "d", big.mark = ",")
}

# Table note of tbl-predictor-reliability, the general note and the specific one (^a^) as
# the two paragraphs of a list-form apa-note. Quarto passes a vector option to apaquarto
# JSON-encoded, which doubles any backslash and escapes any double quote, so neither may
# appear here.
p2_predrel_note <- function() {
  c(paste0("*n* = enrolled participants with usable Session 1 trials on the task, including ",
           "the participant excluded from the other analyses (see Participants), a wider frame ",
           "than the descriptive sample. Split-half *r* = correlation of the two ",
           "half-test indices across participants, averaged over ", predrel_splits(),
           " random splits of each participant's trials (permutation split-half). ",
           "Spearman–Brown *r* = that correlation corrected to full test length. ",
           "ASRT = alternating serial reaction time."),
    paste0("^a^ Difference score: incongruent minus congruent mean reaction time (Stroop) ",
           "and low- minus high-probability triplet mean reaction time (ASRT)."))
}

# Computational provenance recorded at fit time by _shared/R/04_provenance.R and read by
# the shared prov(), so the reported versions are those of the run that produced these
# results rather than of the machine rendering the document. Absent until the pipeline
# is next run.
.prov_tbl <- .read_csv_if(paper2_results("_provenance.csv"))
# A date for running text, "16 September 2026", as the article writes its other dates.
# month.name keeps the month in English whatever the locale of the machine that renders. A
# value that does not parse as a date is returned unchanged.
.p2_date_words <- function(x) {
  d <- as.Date(substr(as.character(x), 1, 10), format = "%Y-%m-%d")
  ifelse(is.na(d), as.character(x),
         paste(as.integer(format(d, "%d")), month.name[as.integer(format(d, "%m"))],
               format(d, "%Y")))
}
# The sentence on the Part A fits dated after the day the provenance record was written,
# which the record does not describe, or "" when there are none. Script 04 writes the record
# with the primary fits, and the refits of the same chain can finish after midnight: on 21
# and 22 October 2026 the signal-detection, weak-prior and common-sample refits were dated
# the day after the record. Each fit carries its own record (.p2_fitmeta), so the sentence
# names those refits, gives their dates and says that their R, brms and CmdStan versions are
# the record's, the versions the Method prints. A late fit outside the refit families below,
# or a version that differs, prints a marker, because the sentence would not cover it. When
# the late fits are all dated the day after the record, prov_record_sentence() gives both
# days in its lead instead (.p2_chain_days()), which the 9,000-word cap favours.
.p2_refit_families <- c(sdt = "signal-detection", weakprior = "weak-prior",
                        commonsample = "common-sample", iafres = "IAF-resolved")
# The Part A fit records the article's provenance sentences account for. The refits on the
# judgements below the screen's upper bound (_rtslow) are reported in supplement S9, which
# dates them and checks their versions itself (rt_slow_sens_sentence()), so they are left
# out here and the article's sentence keeps to the fits the article reports.
.p2_fit_records_partA <- function() {
  a <- .p2_fitmeta[startsWith(.p2_fitmeta$model_tag, LES_P2_MODELS[["predictive"]]), , drop = FALSE]
  a[!grepl("_rtslow$", a$model_tag), , drop = FALSE]
}
.p2_late_fits_sentence <- function() {
  need <- c("model_tag", "fitted_utc", "r_version", "brms_version", "cmdstan_version")
  if (is.null(.p2_fitmeta) || !all(need %in% names(.p2_fitmeta))) {
    # Without the fit records the lead sentence would claim that the record covers the
    # signal-detection refits the Discussion reports, so a marker stands in until the records
    # are readable.
    return(if (!is.null(post_tbl) && any(.p2_sdt_ids %in% post_tbl$model))
      " *[Pending: the fit records that date the signal-detection refits]*" else "")
  }
  rec  <- substr(.prov_tbl$recorded_utc[1], 1, 10)
  a    <- .p2_fit_records_partA()
  late <- a[substr(as.character(a$fitted_utc), 1, 10) != rec, , drop = FALSE]
  if (!nrow(late)) return("")
  # A refit's tag is its stratum's model id followed by the family suffix.
  strata <- c(pooled = LES_P2_MODELS[["predictive"]], gender = LES_P2_MODELS[["predictive_gender"]])
  fam_of <- function(tag) {
    f <- names(.p2_refit_families)[vapply(names(.p2_refit_families), function(f)
      any(paste0(strata, "_", f) == tag), logical(1))]
    if (length(f) == 1L) f else NA_character_
  }
  fam <- vapply(late$model_tag, fam_of, character(1))
  if (anyNA(fam)) {
    return(" **[Check: some Part A fits postdate the provenance record and are not described here. Revise this sentence.]**")
  }
  same <- all(late$r_version %in% prov("R")) && all(late$brms_version %in% prov("brms")) &&
    all(late$cmdstan_version %in% prov("CmdStan"))
  if (!same) {
    return(" **[Check: the refits dated after the provenance record were fitted with versions other than its own. State them.]**")
  }
  # One phrase per family: "refits" when every refit of that family on record is late,
  # otherwise the stratum of the one that is.
  fams <- intersect(names(.p2_refit_families), fam)
  all_late <- vapply(fams, function(f) {
    on_rec <- a$model_tag[vapply(a$model_tag, function(t) identical(fam_of(t), f), logical(1))]
    all(on_rec %in% late$model_tag)
  }, logical(1))
  stratum_of <- function(f) {
    t <- late$model_tag[fam == f]
    c(pooled = "pooled", gender = "gender-agreement")[[names(strata)[match(sub(paste0("_", f, "$"), "", t), strata)]]]
  }
  and_list <- function(x) if (length(x) == 1L) x else
    paste(paste(x[-length(x)], collapse = ", "), "and", x[length(x)])
  who <- if (all(all_late)) {
    paste0("The ", and_list(unname(.p2_refit_families[fams])), " refit",
           if (nrow(late) > 1L) "s" else "")
  } else {
    sub("^t", "T", and_list(vapply(fams, function(f) if (all_late[[f]])
      paste0("the ", .p2_refit_families[[f]], " refits") else
        paste0("the ", stratum_of(f), " ", .p2_refit_families[[f]], " refit"), character(1))))
  }
  days <- .p2_date_words(sort(unique(substr(as.character(late$fitted_utc), 1, 10))))
  sprintf(" %s %s fitted on %s with the same R, brms and CmdStan versions.",
          who, if (nrow(late) > 1L) "were" else "was", paste(days, collapse = " and "))
}
# The days of the fitting chain for the lead of prov_record_sentence(), "21 and 22 October
# 2026", when every Part A fit dated after the record is one that .p2_late_fits_sentence()
# accepts and is dated the day after it, which is a chain that ran past midnight. NULL
# otherwise, and the lead then gives the record's day and the sentence above follows it.
.p2_chain_days <- function() {
  s <- .p2_late_fits_sentence()
  if (!nzchar(s) || grepl("[", s, fixed = TRUE)) return(NULL)
  rec <- as.Date(substr(.prov_tbl$recorded_utc[1], 1, 10))
  a   <- .p2_fit_records_partA()
  d   <- as.Date(substr(as.character(a$fitted_utc), 1, 10))
  if (!all(d[d != rec] == rec + 1)) return(NULL)
  if (format(rec, "%Y-%m") == format(rec + 1, "%Y-%m")) {
    paste(as.integer(format(rec, "%d")), "and", .p2_date_words(rec + 1))
  } else {
    paste(.p2_date_words(rec), "and", .p2_date_words(rec + 1))
  }
}
# How the provenance record came to exist, for the availability statement. Three states:
# absent (the placeholders print), written at fit time by script 04, or recovered from the
# fitted objects' own version stamps by 06b_recover_provenance.R, which marks the file
# with a record_source row. The sentence is emitted from the artefact so that it cannot
# describe a state the file is no longer in. The record says when it was written, and the
# primary Part A models were fitted that day, so the lead names them whenever a later Part A
# fit exists (.p2_late_fits_sentence()).
prov_record_sentence <- function() {
  if (is.null(.prov_tbl) || !nrow(.prov_tbl)) {
    return(paste0("That record has not yet been written for this paper, which is why the ",
                  "version fields under *Sampler, diagnostics and inference* print as ",
                  "pending. They populate from it automatically once the Part A predictor ",
                  "models are next fitted."))
  }
  when <- .p2_date_words(.prov_tbl$recorded_utc[1])
  src  <- prov("record_source", fallback = "")
  if (!nzchar(src)) {
    late <- .p2_late_fits_sentence()
    chain <- .p2_chain_days()
    if (!is.null(chain)) { when <- chain; late <- "" }
    return(paste0("It was written when ",
                  if (nzchar(late)) "the primary Part A models" else "those models",
                  " were fitted, on ", when, ", and it supplies the version fields under ",
                  "*Sampler, diagnostics and inference*.", late))
  }
  fits <- prov("fits_written_utc", fallback = "")
  fits <- if (nzchar(fits)) paste0(" The fitted objects were written between ",
                                   .p2_date_words(fits), " and ",
                                   .p2_date_words(sub("^.* to ", "", fits)), ".") else ""
  paste0("The Part A models were fitted before that mechanism was in place, so the record ",
         "was recovered from the fitted objects on ", when, ": the versions of `brms`, ",
         "`rstan`, `StanHeaders`, `cmdstanr` and CmdStan are the stamps `brms` stores in ",
         "each fitted object at fit time, the R version is the one stamped in each object's ",
         "serialisation header, and the versions of `projpred`, `loo`, `posterior` and ",
         "`bayesplot`, which leave no such stamp, are those of the pinned project library ",
         "the fits were produced from.", fits, " The record supplies the version fields ",
         "under *Sampler, diagnostics and inference*.")
}

# --- Part A projection-predictive selection settings and the aperiodic-vs-raw PSIS-LOO
# comparison. The searches ran in 08_projpred_selection.R as HTC 8826760, 8826761 and
# 8910229 (grouped 10-fold, validate_search = TRUE), and 08b_recover_projpred_path.R
# rewrote the path files from their cached varsel objects on 3 October 2026 (HTC 8976037),
# adding the setting columns S5 reads. The LOO comparison comes from
# 09b_compare_aperiodic_commonsample.R (09_compare_aperiodic.R is superseded). Neither
# document reports a ranking or a suggested size from the paths, for the reason supplement
# S5 gives from the order diagnostic (ISSUES.md G13-01, odiag_sentence() below), so the
# paths are read only for the fold count and the draw settings S5 states for the selection.
# The path files are named after the model ids.
projpath_raw  <- .read_csv_if(paper2_results(paste0(LES_P2_MODELS[["predictive"]], "_projpred_path.csv")))
projpath_aper <- .read_csv_if(paper2_results(paste0(LES_P2_MODELS[["predictive_aperiodic"]], "_projpred_path.csv")))
projpath_gender <- .read_csv_if(paper2_results(paste0(LES_P2_MODELS[["predictive_gender"]], "_projpred_path.csv")))
aper_loo_tbl  <- .read_csv_if(paper2_results("_aperiodic_loo_compare.csv"))

# The participant-grouped fold count of the projection-predictive searches, read from
# the path artefacts so that S5 cannot drift from the runs. One value across every
# stratum is spelled out as a word, and anything else prints a visible marker. S5 names all
# three selections in typed words, which used to be computed from these files, so this and
# projpred_setting() print their marker unless all three files are present, because a value
# read from fewer would let that list outlive a missing selection.
projpred_nfolds_word <- function() {
  if (any(vapply(list(projpath_raw, projpath_aper, projpath_gender), is.null, logical(1))))
    return("*[fold count pending the selection artefacts]*")
  k <- unique(unlist(lapply(list(projpath_raw, projpath_aper, projpath_gender), function(p)
    if (!is.null(p) && "n_folds" %in% names(p)) p$n_folds else NULL)))
  k <- k[is.finite(k)]
  if (length(k) != 1L) return("*[fold count pending the selection artefacts]*")
  # Words below ten and numerals from ten, as APA 7 asks of counts in running text.
  words <- c("one", "two", "three", "four", "five", "six", "seven", "eight", "nine")
  if (k >= 1 && k <= 9) words[k] else as.character(k)
}

# Task specification value (e.g. ASRT blocks / trials-per-block) from _task_specs.csv.
task_spec <- function(task_, spec_) {
  if (is.null(task_spec_tbl)) return("NN")
  r <- task_spec_tbl[task_spec_tbl$task == task_ & task_spec_tbl$spec == spec_, , drop = FALSE]
  if (nrow(r) < 1 || is.na(r$value[1])) return("NN")
  as.character(r$value[1])
}
# By-participant reliability (.NN style) of an effect from _reliability.csv.
# (Named relv, not rel, so that a data frame named `rel` in a chunk cannot mask it.)
relv <- function(model_id, effect_) {
  if (is.null(reliability_tbl)) return("NN")
  r <- reliability_tbl[reliability_tbl$model == model_id & reliability_tbl$effect == effect_, , drop = FALSE]
  if (nrow(r) != 1 || is.na(r$reliability)) return("NN")
  sub("^0", "", formatC(r$reliability, format = "f", digits = 2))
}

# A projpred setting the three selections share, read from the path files, with a marker if
# they disagree or if any of the three files is absent (see projpred_nfolds_word()). The
# setting columns hold the values each cv_varsel object carries, which 08b wrote into the
# files when it rewrote them on 3 October 2026 (HTC 8976037).
projpred_setting <- function(col) {
  if (any(vapply(list(projpath_raw, projpath_aper, projpath_gender), is.null, logical(1))))
    return("*[setting pending the selection artefacts]*")
  v <- unique(unlist(lapply(list(projpath_raw, projpath_aper, projpath_gender), function(p)
    if (!is.null(p) && col %in% names(p)) p[[col]] else NULL)))
  v <- v[is.finite(v)]
  if (length(v) != 1L) "*[setting pending the selection artefacts]*" else format(v, big.mark = ",")
}

# --- Supplement S5: the order diagnostic of the projection-predictive selection ----------
# The article reports no ranking of the individual-difference predictors from the
# selection, and S5 gives the reason from the two files that 08c_projpred_order_diagnostic.R
# (ISSUES.md G13-01) writes for each reference model under results/diagnostics/. Like every
# loader here they fail soft, so absent files leave the tables NULL and S5 prints a marker.
# projpred_ties_<model>.csv holds the criterion the forward search minimises (ce) for each
# participant-level predictor added to the submodel the search holds just before its first
# participant-level step. projpred_order_<model>.csv holds the full-data search re-run with
# the candidates supplied in formula order, reversed and in a seeded permutation. Every verdict
# S5 states is computed here, so that none can outlive a rerun that changes it (ISSUES.md
# G15-04). The keys are the model names 08c takes on its command line.
.odiag_models <- c(pooled    = LES_P2_MODELS[["predictive"]],
                   gender    = LES_P2_MODELS[["predictive_gender"]],
                   aperiodic = LES_P2_MODELS[["predictive_aperiodic"]])
.odiag_labels <- c(pooled = "pooled raw-band", gender = "gender-agreement",
                   aperiodic = "aperiodic")

# The files of one test, bound into one table with a `key` column, or NULL when none is
# present. The folder is joined onto paper2_results() and not passed to it, because
# paper2_results() creates the parent folder of any file path it is given, and a render in a
# clone without these files would then leave an empty diagnostics/ behind (ISSUES.md G01-14).
# The files are bound on the columns they share. 08c can rerun one model alone, and a file
# written by a later 08c with a column the others lack would otherwise stop rbind(), and with
# it the sourcing of this file, so that neither document would render. The helpers below
# address their columns by name. They need step, candidate and ce_minus_min from the ties
# files and order, step, term and supplied_rank from the order files, and rel_diff is read
# where present (odiag_ties()). Because the binding drops a column that any one file lacks,
# odiag_sentence() checks for the required ones and prints its marker without them.
.odiag_read <- function(test, dir = file.path(paper2_results(), "diagnostics")) {
  tbls <- lapply(names(.odiag_models), function(k) {
    d <- .read_csv_if(file.path(dir, paste0("projpred_", test, "_", .odiag_models[[k]], ".csv")))
    if (is.null(d) || !nrow(d)) NULL else data.frame(key = k, d, stringsAsFactors = FALSE)
  })
  tbls <- Filter(Negate(is.null), tbls)
  if (!length(tbls)) return(NULL)
  cols <- Reduce(intersect, lapply(tbls, names))
  do.call(rbind, lapply(tbls, function(x) x[, cols, drop = FALSE]))
}
odiag_ties_tbl <- .odiag_read("ties")
odiag_runs_tbl <- .odiag_read("order")

# One row per model from the ties test: the step the participant-level predictors compete
# for, how many of them there are, and the largest relative difference between their
# criterion values. The difference comes from the column 08c computed before writing,
# because write.csv() keeps 15 significant digits and the ce column as written no longer
# resolves it. NULL until a ties file is present. A file without that column gives NA, which
# the tolerance test in odiag_sentence() reads as a difference it cannot vouch for. max() of
# a missing column gave -Inf, which passed that test.
odiag_ties <- function() {
  if (is.null(odiag_ties_tbl)) return(NULL)
  keys <- intersect(names(.odiag_models), odiag_ties_tbl$key)
  do.call(rbind, lapply(keys, function(k) {
    d <- odiag_ties_tbl[odiag_ties_tbl$key == k, , drop = FALSE]
    data.frame(key = k, step = d$step[1], n_candidates = length(unique(d$candidate)),
               max_rel_diff = if ("rel_diff" %in% names(d)) max(d$rel_diff) else NA_real_,
               stringsAsFactors = FALSE)
  }))
}

# One row per model and supplied order from the order test. The participant-level main
# effects are the terms with no ':' and no '|' that carry a supplied_rank, which 08c leaves NA
# on the scaffold. `follows` is TRUE when they entered in exactly the order supplied, that is
# when their supplied ranks read 1, 2, ..., k down the path. `ranking` is their order of entry
# and `first_step` the step at which the first of them entered. `step_intercept` and
# `step_slope` are the steps of the by-participant intercept and session slope. NULL until an
# order file is present.
odiag_runs <- function() {
  if (is.null(odiag_runs_tbl)) return(NULL)
  rows <- list()
  for (k in intersect(names(.odiag_models), odiag_runs_tbl$key)) {
    dk <- odiag_runs_tbl[odiag_runs_tbl$key == k, , drop = FALSE]
    for (o in unique(dk$order)) {
      d <- dk[dk$order == o, , drop = FALSE]
      d <- d[order(d$step), , drop = FALSE]
      main <- d[!grepl(":", d$term, fixed = TRUE) & !grepl("|", d$term, fixed = TRUE) &
                  !is.na(d$supplied_rank), , drop = FALSE]
      grp <- d[grepl("|", d$term, fixed = TRUE), , drop = FALSE]
      lhs <- trimws(sub("\\|.*$", "", sub("^\\(", "", grp$term)))
      at  <- function(x) if (any(lhs == x)) grp$step[lhs == x][1] else NA_integer_
      rows[[length(rows) + 1L]] <- data.frame(
        key = k, order = o,
        follows = nrow(main) > 0L &&
          identical(as.integer(main$supplied_rank), seq_len(nrow(main))),
        first_step = if (nrow(main)) main$step[1] else NA_integer_,
        ranking = paste(main$term, collapse = " > "),
        step_intercept = at("1"), step_slope = at("z_session_time"),
        stringsAsFactors = FALSE)
    }
  }
  do.call(rbind, rows)
}

# TRUE once both files are present for all three models.
odiag_ready <- function() {
  !is.null(odiag_ties_tbl) && !is.null(odiag_runs_tbl) &&
    all(names(.odiag_models) %in% odiag_ties_tbl$key) &&
    all(names(.odiag_models) %in% odiag_runs_tbl$key)
}
# TRUE when every run admits exactly the participant-level predictors the ties test compared.
# It notices a change in the candidate set only. A rerun of one test after a refit that keeps
# the predictors passes it, which is why odiag_first_listed() also checks each run's first
# choice against the ties, and why 08c is rerun for both tests after any refit. NA until
# odiag_ready().
odiag_consistent <- function() {
  if (!odiag_ready()) return(NA)
  r <- odiag_runs()
  all(vapply(names(.odiag_models), function(k) {
    cand <- sort(unique(odiag_ties_tbl$candidate[odiag_ties_tbl$key == k]))
    all(vapply(strsplit(r$ranking[r$key == k], " > ", fixed = TRUE),
               function(x) identical(sort(x), cand), logical(1)))
  }, logical(1)))
}
# TRUE when, in every run, the first participant-level predictor admitted is the first listed
# of the candidates whose criterion sits exactly at the minimum in the ties file. projpred's
# forward search picks the next term with which.min(), so an exact tie goes to the candidate
# listed first, and a run that breaks this cannot have come from the search the ties file
# describes, whatever the two files' structure says. NA until odiag_ready().
odiag_first_listed <- function() {
  if (!odiag_ready()) return(NA)
  r <- odiag_runs()
  all(vapply(seq_len(nrow(r)), function(i) {
    tk <- odiag_ties_tbl[odiag_ties_tbl$key == r$key[i], , drop = FALSE]
    tied <- if ("ce_minus_min" %in% names(tk)) tk$candidate[tk$ce_minus_min %in% 0] else character(0)
    d <- odiag_runs_tbl[odiag_runs_tbl$key == r$key[i] & odiag_runs_tbl$order == r$order[i] &
                          odiag_runs_tbl$term %in% tied & !is.na(odiag_runs_tbl$supplied_rank), ,
                        drop = FALSE]
    nrow(d) > 0L && identical(d$term[which.min(d$supplied_rank)],
                              strsplit(r$ranking[i], " > ", fixed = TRUE)[[1]][1])
  }, logical(1)))
}

# Counts in words below ten and as numerals from ten, as APA 7 asks in running text.
.odiag_word <- function(n) {
  if (length(n) != 1L || !is.finite(n)) return("NN")
  if (n >= 0 && n <= 9) c("zero", "one", "two", "three", "four", "five", "six", "seven",
                          "eight", "nine")[n + 1] else as.character(n)
}
# Participant-level candidates the ties test compared in one model ("pooled", "gender" or
# "aperiodic").
odiag_n_cand <- function(key) {
  t <- odiag_ties()
  if (is.null(t) || !key %in% t$key) return("NN")
  .odiag_word(t$n_candidates[t$key == key])
}
# Largest relative difference between those candidates' criterion values, for one model or,
# with key = NULL, over all of them. It prints as "0" or in maths mode, such as
# "$1.7 \times 10^{-16}$".
odiag_rel_diff <- function(key = NULL) {
  t <- odiag_ties()
  if (is.null(t) || (!is.null(key) && !key %in% t$key)) return("NN")
  v <- max(if (is.null(key)) t$max_rel_diff else t$max_rel_diff[t$key == key])
  if (!is.finite(v)) return("NN")
  if (v == 0) return("0")
  v <- signif(v, 2)
  e <- floor(log10(v))
  sprintf("$%s \\times 10^{%d}$", formatC(v / 10^e, format = "f", digits = 1), e)
}
# Whether one model's participant-level main effects entered in exactly the supplied order in
# every one of its runs. NA until that model's order file is present.
odiag_follows <- function(key) {
  r <- odiag_runs()
  if (is.null(r) || !key %in% r$key) return(NA)
  all(r$follows[r$key == key])
}

# The S5 paragraph that discloses the diagnostic. Each verdict is emitted only while the files
# support it, and anything that would contradict the reason it gives for reporting no ranking
# prints a marker in its place: a criterion difference beyond rounding error or one that is
# missing or not finite, a run whose first participant-level choice is made at a step other
# than the one the ties test examined, a run whose first choice is not the first listed of the
# exact ties (odiag_first_listed()), a by-participant term entering after a participant-level
# predictor, a model without exactly the three supplied orders the text names, or a search
# that departs from the supplied order in only some runs or repeats a ranking across them
# (ties broken by rounding error give a different ranking each time, and a genuine ranking
# would repeat). The tolerance separates numerical noise in the criterion, at most 1.8e-16
# relative (gender agreement, in the runs of 4 and 5 and of 23 and 24 October 2026), from a
# difference that reflects the data. The search acts on either, which is the point of the
# paragraph, and 1e-12 sits four orders of magnitude above the noise observed.
odiag_sentence <- function() {
  chk <- "**[Check: the order diagnostic no longer supports the account given here. Revise it.]**"
  if (!odiag_ready()) {
    return(paste0("*[The result of the order diagnostic of the projection-predictive ",
                  "selection will appear here once its files are present.]*"))
  }
  # A file without a column the helpers address would stop the render in odiag_ties() or
  # odiag_runs(), where the design is to print the marker, so the columns are checked first.
  if (!all(c("step", "candidate", "ce_minus_min") %in% names(odiag_ties_tbl)) ||
      !all(c("order", "step", "term", "supplied_rank") %in% names(odiag_runs_tbl))) {
    return(chk)
  }
  if (!isTRUE(odiag_consistent())) {
    return(paste0("**[Check: the two order-diagnostic files describe different searches. ",
                  "Rerun 08c for both tests.]**"))
  }
  t <- odiag_ties(); r <- odiag_runs(); keys <- names(.odiag_models)
  fol <- vapply(keys, function(k) isTRUE(odiag_follows(k)), logical(1))
  dep <- keys[!fol]
  dep_ok <- vapply(dep, function(k) {
    rk <- r[r$key == k, , drop = FALSE]
    !any(rk$follows) && length(unique(rk$ranking)) == nrow(rk)
  }, logical(1))
  orders_ok <- all(vapply(keys, function(k) {
    o <- r$order[r$key == k]
    length(o) == 3L && setequal(o, c("formula", "reversed", "permuted"))
  }, logical(1)))
  at_tied_step <- all(r$first_step == t$step[match(r$key, t$key)])
  grp_first <- all(pmax(r$step_intercept, r$step_slope) < r$first_step)
  # all() over a missing or NaN difference is NA, and if (NA) would stop the render where
  # the design is to print the marker, hence the finiteness test before the tolerance.
  within_tol <- all(is.finite(t$max_rel_diff)) && all(t$max_rel_diff <= 1e-12)
  if (!within_tol || !isTRUE(at_tied_step) || !isTRUE(grp_first) ||
      !orders_ok || !all(dep_ok) || !isTRUE(odiag_first_listed())) {
    return(chk)
  }
  lab <- function(ks) {
    x <- unname(.odiag_labels[ks])
    if (length(x) == 1L) x else paste(paste(x[-length(x)], collapse = ", "), "and", x[length(x)])
  }
  searches <- function(ks) if (length(ks) == 1L) "search" else "searches"
  verdicts <- c(
    if (any(fol)) sprintf(paste0("the %s %s admitted the individual-difference predictors in ",
                                 "exactly the order listed, in every run"),
                          lab(keys[fol]), searches(keys[fol])),
    if (length(dep)) sprintf("the %s %s departed from %s, differently in each run",
                             lab(dep), searches(dep),
                             if (any(fol)) "that order" else "the order listed"))
  paste0(
    "A diagnostic (`08c_projpred_order_diagnostic.R`) tested whether the order in which the ",
    "forward search admits the individual-difference predictors carries information. Just before ",
    "the search first admitted one of them, its submodel held the by-participant intercept and ",
    "session slope, and the diagnostic added each candidate to that submodel in turn. ",
    sprintf(paste0("The %s candidates of the pooled raw-band model, the %s of the ",
                   "gender-agreement model and the %s of the aperiodic model gave %s"),
            odiag_n_cand("pooled"), odiag_n_cand("gender"), odiag_n_cand("aperiodic"),
            # Exact ties in the run of 17 and 18 October 2026. In those of 4 and 5 and of
            # 23 and 24 October the gender-agreement criterion differed in the sixteenth digit.
            if (identical(odiag_rel_diff(), "0")) {
              "exactly the same value of the criterion the search minimises. "
            } else {
              paste0("the same value of the criterion the search minimises, to within ",
                     "rounding error (largest relative difference ", odiag_rel_diff(), "). ")
            }),
    "In the projection, the by-participant intercept can absorb any predictor that is constant ",
    "within a participant, and the by-participant slope can absorb that predictor's interaction ",
    "with session. The full-data search was then re-run with the candidates listed in formula ",
    "order, in reverse and in a seeded permutation. ",
    sub("^t", "T", paste(verdicts, collapse = ", whereas ")), ". ",
    "The order of entry is therefore set by the order of listing",
    if (length(dep)) " and by rounding error" else "",
    ", so neither it nor the suggested submodel size, which depends on it, is reported.")
}
# The marker for the article's pointer to S5, which says in typed words that S5 explains why
# no ranking is reported, so that the pointer cannot outlive a rerun that leaves S5 without
# that explanation. It is empty while S5 prints its paragraph and prints a Check marker when
# S5 does. While the files are absent it prints a pending marker, because the article's
# sentence would otherwise stand with no artefact behind it, unmarked, while S5 shows its own
# placeholder.
odiag_flag <- function() {
  if (!odiag_ready()) return(" *[pending the order diagnostic, supplement S5]*")
  if (startsWith(odiag_sentence(), "**[Check"))
    " **[Check: the order diagnostic in supplement S5 no longer supports this sentence.]**" else ""
}

# aperiodic-vs-raw PSIS-LOO within a stratum: the elpd difference (aperiodic - raw),
# its SE, or the preferred-model verdict. Reads _aperiodic_loo_compare.csv.
aper_loo <- function(stratum_, what = c("verdict", "elpd", "se")) {
  what <- match.arg(what)
  if (is.null(aper_loo_tbl)) return(if (what == "verdict") "*[pending LOO comparison]*" else "NN")
  r <- aper_loo_tbl[aper_loo_tbl$stratum == stratum_, , drop = FALSE]
  if (nrow(r) != 1) return("NN")
  switch(what,
    verdict = {
      p <- as.character(r$preferred_model)
      if (grepl("neither", p, ignore.case = TRUE))
        "neither parameterisation was clearly preferred (the difference was within twice its standard error)"
      else sprintf("the %s parameterisation was preferred", p)
    },
    elpd    = apa_num(r$elpd_diff_aperiodic_minus_raw, digits = 1),
    se      = apa_num(r$se_diff, digits = 1))
}
# TRUE if a stratum's |elpd_diff| <= 2*se (neither parameterisation clearly preferred).
aper_loo_tie <- function(stratum_) {
  if (is.null(aper_loo_tbl)) return(NA)
  r <- aper_loo_tbl[aper_loo_tbl$stratum == stratum_, , drop = FALSE]
  if (nrow(r) != 1) return(NA)
  abs(r$elpd_diff_aperiodic_minus_raw) <= 2 * r$se_diff
}
# Trials per participant in a stratum. This is what makes the trial-level LOO
# comparison uninformative about participant-level predictors: the more trials each
# participant contributes, the more completely their random intercept is pinned by
# their own remaining data when one trial is held out, and the less any
# between-participant predictor can add to predicting it.
aper_loo_tpp <- function(stratum_) {
  if (is.null(aper_loo_tbl)) return("NN")
  r <- aper_loo_tbl[aper_loo_tbl$stratum == stratum_, , drop = FALSE]
  if (nrow(r) != 1 || is.na(r$n_participants[1]) || r$n_participants[1] == 0) return("NN")
  as.character(round(r$n_obs[1] / r$n_participants[1]))
}

# --- Participant-grouped K-fold comparison (09c) ------------------------------
# The same two models scored by leaving out whole PARTICIPANTS rather than single trials,
# which is the criterion the question actually calls for. Its standard error is clustered
# on participants: loo_compare's own SE treats the pointwise differences as independent,
# and under grouped CV they are not, so it understates the uncertainty severalfold. The
# ratio is reported in the artefact and quoted in the text, because the corrected and
# uncorrected numbers support different conclusions and the reader is entitled to see that.
aper_kf_tbl <- .read_csv_if(paper2_results("_aperiodic_kfold_compare.csv"))
aper_kf_ready <- function() !is.null(aper_kf_tbl) && nrow(aper_kf_tbl) >= 2
aper_kf <- function(stratum_, what = c("elpd", "se", "se_naive", "inflation", "k")) {
  what <- match.arg(what)
  if (is.null(aper_kf_tbl)) return("NN")
  r <- aper_kf_tbl[aper_kf_tbl$stratum == stratum_, , drop = FALSE]
  if (nrow(r) != 1) return("NN")
  switch(what,
    elpd      = apa_num(r$elpd_diff_aperiodic_minus_raw, digits = 1),
    se        = apa_num(r$se_diff, digits = 1),
    se_naive  = apa_num(r$se_naive_independent, digits = 1),
    inflation = apa_num(r$se_inflation_from_clustering, digits = 1),
    k         = as.character(r$k[1]))
}
# TRUE only if BOTH strata are ties on the clustered SE, so the sentence below cannot
# describe a split verdict as a single one.
aper_kf_tie <- function() {
  if (!aper_kf_ready()) return(NA)
  all(abs(aper_kf_tbl$elpd_diff_aperiodic_minus_raw) <= 2 * aper_kf_tbl$se_diff)
}
# Guard on the Discussion's typed reading of that comparison, that neither characterisation
# predicted a held-out learner's trajectory detectably better. It returns "" while both
# strata are ties and a marker once a rerun separates them. Before the artefact exists it
# returns "", because the Results then print their pending sentence in its place.
aper_kf_tie_guard <- function() {
  if (!aper_kf_ready() || isTRUE(aper_kf_tie())) return("")
  " **[Check: the participant-grouped comparison now separates the two characterisations in at least one stratum. Revise this sentence.]**"
}
# The sentence reporting the grouped comparison. Emitted only once the artefact exists, so
# the paragraph reads correctly before the job has run and does not have to be remembered
# and edited afterwards.
aper_kf_sentence <- function() {
  if (!aper_kf_ready()) {
    return(paste0(" A direct participant-grouped elpd comparison would complement it and",
                  " is pending."))
  }
  tie <- isTRUE(aper_kf_tie())
  paste0(
    sprintf(paste0(
      "\n\nWe then ran the participant-grouped comparison directly, refitting both models on",
      " the common sample under the %s-fold participant-blocked scheme described in the",
      " Method. The aperiodic-minus-raw difference was $%s$ in the pooled stratum and $%s$ for",
      " gender agreement."),
      aper_kf("pooled", "k"), aper_kf("pooled", "elpd"), aper_kf("gender", "elpd")),
    sprintf(paste0(
      " These are reported with standard errors clustered on participants (%s and %s),",
      " which exceed the naive independent-observation standard errors (%s and %s) by",
      " factors of %s and %s, since the pointwise contributions are dependent within a",
      " participant."),
      aper_kf("pooled", "se"), aper_kf("gender", "se"),
      aper_kf("pooled", "se_naive"), aper_kf("gender", "se_naive"),
      aper_kf("pooled", "inflation"), aper_kf("gender", "inflation")),
    if (tie) {
      # The sign clause is read from the artefact: it was typed as "both differences favour
      # the raw bands" and became false when the seeded rerun put the gender difference on
      # the aperiodic side.
      .kf_sign <- sign(suppressWarnings(as.numeric(aper_kf_tbl$elpd_diff_aperiodic_minus_raw[
        match(c("pooled", "gender"), aper_kf_tbl$stratum)])))
      .kf_dir <- if (all(.kf_sign < 0)) "although both differences favour the raw bands in direction"
                 else if (all(.kf_sign > 0)) "although both differences favour the aperiodic parameterisation in direction"
                 else "as the two differences point in opposite directions"
      # The decisive threshold already says that the tie is not equivalence, which the
      # PSIS-LOO paragraph and the Discussion also say, so no third caveat follows it.
      sprintf(paste0(
        " Neither difference reaches twice its clustered standard error, so neither",
        " characterisation predicts a held-out participant's trajectory detectably better",
        " than the other, and, ", .kf_dir,
        ", we draw no conclusion from the sign. At these standard errors, only a difference",
        " beyond about %s nats in the pooled stratum and %s for gender agreement would be",
        " read as decisive."),
        apa_num(2 * abs(as.numeric(aper_kf_tbl$se_diff[aper_kf_tbl$stratum == "pooled"][1])), digits = 0),
        apa_num(2 * abs(as.numeric(aper_kf_tbl$se_diff[aper_kf_tbl$stratum == "gender"][1])), digits = 0))
    } else {
      # Report the per-stratum verdict in prose. Directing the reader to a CSV would put a
      # repository file path into the Results, and the verdict is a one-clause statement.
      .kf_verdict <- function(s) {
        d <- suppressWarnings(as.numeric(aper_kf_tbl$elpd_diff_aperiodic_minus_raw[
          aper_kf_tbl$stratum == s][1]))
        e <- suppressWarnings(as.numeric(aper_kf_tbl$se_diff[aper_kf_tbl$stratum == s][1]))
        if (is.na(d) || is.na(e)) return("could not be evaluated")
        if (abs(d) > 2 * e)
          sprintf("favours the %s characterisation", if (d > 0) "aperiodic" else "raw-band")
        else "leaves the two indistinguishable"
      }
      sprintf(paste0(" On that corrected scale, the comparison %s in the pooled stratum",
                     " and %s for gender agreement."),
              .kf_verdict("pooled"), .kf_verdict("gender"))
    })
}

# Median widening of credible intervals under weakly-informative vs informative priors.
prior_ci_widening <- function(tbl = sens_tbl) {
  if (is.null(tbl)) return("*[pending sensitivity run]*")
  r <- stats::median(tbl$ci_width_weak / tbl$ci_width_inf, na.rm = TRUE)
  paste0(round(100 * (r - 1)), "%")
}

# Prior-sensitivity inline reporter: an effect's posterior median and interval under
# the weakly-informative ("weak") or the informative ("inf") prior, read from
# _prior_sensitivity.csv rather than transcribed. The Results print only the weak-prior
# estimate of the individual alpha frequency and refer back to the regularising one, reported
# in full a paragraph earlier. Printed side by side at a shared precision, the regularising
# estimate took a different number of decimals from that report, so the same estimate
# appeared at two precisions.
sens_effect <- function(model_id, term, which = c("weak", "inf")) {
  which <- match.arg(which)
  if (is.null(sens_tbl)) return("*[pending sensitivity run]*")
  r <- sens_tbl[sens_tbl$model == model_id & sens_tbl$parameter == term, , drop = FALSE]
  if (nrow(r) != 1) return("NN")
  med <- r[[paste0("median_", which)]]
  lo  <- r[[paste0("ci_low_", which)]]
  hi  <- r[[paste0("ci_high_", which)]]
  d <- .les_digits(med, lo, hi)
  sprintf("$b = %s$, 95%% CrI $[%s, %s]$",
          apa_num(med, digits = d), apa_num(lo, digits = d), apa_num(hi, digits = d))
}
# How an effect's estimate under the weakly informative prior compares with its estimate
# under the regularising prior, as the word the prior-sensitivity sentences print: "larger"
# or "smaller" in magnitude, or "about the same" when the two medians lie within 0.005 of
# each other on the logit scale. Typed as "larger", the comparison would outlive a refit that
# reversed it, as the typed "excluded zero" did (see sens_zero()). An estimate that changes
# sign between the priors prints a marker, because neither word describes it.
sens_cmp <- function(model_id, term) {
  if (is.null(sens_tbl)) return("*[pending sensitivity run]*")
  r <- sens_tbl[sens_tbl$model == model_id & sens_tbl$parameter == term, , drop = FALSE]
  if (nrow(r) != 1) return("NN")
  w <- r$median_weak; i <- r$median_inf
  if (!is.finite(w) || !is.finite(i)) return("NN")
  if (abs(w - i) < 0.005) return("about the same")
  if (w * i < 0) return("**[Check: this estimate changes sign between the two priors]**")
  if (abs(w) > abs(i)) "larger" else "smaller"
}
# Guard on the typed verdict that no resting-state predictor was credible under either prior.
# It returns "" while every resting-state coefficient of the sensitivity table, main effect
# and interaction with session in both strata, has an interval that includes zero under both
# priors, and a marker once one does not. Silent before the sensitivity run, when the same
# paragraph prints its pending markers.
sens_rs_guard <- function() {
  if (is.null(sens_tbl)) return("")
  rs <- paste0("z_", LES_P2_RS_MEASURES)
  r <- sens_tbl[sens_tbl$parameter %in% c(rs, paste0("z_session_time:", rs)), , drop = FALSE]
  excl <- function(lo, hi) is.finite(lo) & is.finite(hi) & (lo > 0 | hi < 0)
  if (nrow(r) && !any(excl(r$ci_low_inf, r$ci_high_inf) | excl(r$ci_low_weak, r$ci_high_weak)))
    return("")
  " **[Check: a resting-state predictor is now credible under one of the priors, or missing from the sensitivity table. Revise this sentence.]**"
}
# Guard on "the regularising priors on the resting-state bands tightened their intervals". It
# returns "" while every resting-state row of the sensitivity table, main effect and
# interaction with session in both strata, has a narrower interval under the regularising
# prior than under the weakly informative one, and a marker otherwise, because the sentence
# states it for all of them. Silent before the sensitivity run.
sens_tighten_guard <- function() {
  if (is.null(sens_tbl)) return("")
  rs <- paste0("z_", LES_P2_RS_MEASURES)
  r <- sens_tbl[sens_tbl$parameter %in% c(rs, paste0("z_session_time:", rs)), , drop = FALSE]
  if (nrow(r) && all(is.finite(r$ci_width_inf) & is.finite(r$ci_width_weak) &
                     r$ci_width_inf < r$ci_width_weak)) return("")
  " **[Check: the regularising priors no longer tighten every resting-state interval. Revise this sentence.]**"
}
# Guard on the verdict that the level-not-rate asymmetry does not depend on the prior, which
# closes the prior-sensitivity paragraph and recurs in the Discussion. It returns "" while
# working memory's gender-agreement main effect excludes zero under the weakly informative
# prior and none of the 18 predictor-by-session interactions of the two sensitivity models,
# nine predictors in each stratum, does, and a marker otherwise, because either change would
# leave the verdict standing over numbers that no longer carry it. The verdict covers all 18,
# so a rate row that is missing, duplicated or without a finite bound also gives the marker.
# Silent before the sensitivity run, when the paragraph prints its pending markers.
sens_asym_guard <- function() {
  if (is.null(sens_tbl)) return("")
  models <- unname(LES_P2_MODELS[c("predictive", "predictive_gender")])
  rate <- paste0("z_session_time:", c(LES_P2_COG_PREDICTORS, paste0("z_", LES_P2_RS_MEASURES)))
  r <- sens_tbl[sens_tbl$model %in% models & sens_tbl$parameter %in% rate, , drop = FALSE]
  complete <- nrow(r) == length(models) * length(rate) &&
    !anyDuplicated(paste(r$model, r$parameter)) &&
    all(is.finite(r$ci_low_weak) & is.finite(r$ci_high_weak))
  rate_ok  <- complete && !any(r$ci_low_weak > 0 | r$ci_high_weak < 0)
  level_ok <- identical(sens_zero(LES_P2_MODELS[["predictive_gender"]], "z_digit_span"),
                        "excluded zero")
  if (rate_ok && level_ok) return("")
  " **[Check: under the weakly informative priors the level-not-rate asymmetry no longer holds as this sentence states. Revise it.]**"
}
# The Discussion's comparison, under the weakly informative priors, of the largest
# predictor-by-session term with the working-memory level effect in each Part A model, by
# probability of direction. The verb follows the values: "matched" at equal printed values,
# "came close to" up to .05 below, "fell short of" further below and "exceeded" above.
sens_rate_level_sentence <- function() {
  if (is.null(sens_tbl)) {
    return("*[The comparison of the rate and level terms under the weakly informative priors will appear here after the sensitivity run.]*")
  }
  rate <- paste0("z_session_time:", c(LES_P2_COG_PREDICTORS, paste0("z_", LES_P2_RS_MEASURES)))
  one <- function(key) {
    r <- sens_tbl[sens_tbl$model == LES_P2_MODELS[[key]], , drop = FALSE]
    lv <- r$pd_weak[r$parameter == "z_digit_span"]
    rt <- r$pd_weak[r$parameter %in% rate]
    if (length(lv) != 1L || length(rt) != length(rate) || !all(is.finite(c(lv, rt)))) return(NULL)
    list(rate = max(rt), level = lv)
  }
  g <- one("predictive_gender"); p <- one("predictive")
  if (is.null(g) || is.null(p)) return("NN")
  verb <- function(x) {
    if (identical(.fmt_pd(x$rate), .fmt_pd(x$level))) "matched"
    else if (x$rate > x$level) "exceeded"
    else if (x$level - x$rate <= 0.05) "came close to" else "fell short of"
  }
  # The first value of a pair carries the symbol, and the one it is set against does not.
  pd <- function(v) paste0("$", .pd_math(v), "$")
  vs <- function(x) paste(pd(x$rate), "against", .fmt_pd(x$level))
  vg <- verb(g); vp <- verb(p)
  if (identical(vg, vp)) {
    sprintf(paste0("Under those priors, however, the largest rate term %s the working-memory ",
                   "level effect in directional certainty in both models (%s in the ",
                   "gender-agreement model and %s in the pooled model)."),
            vg, vs(g), vs(p))
  } else {
    sprintf(paste0("Under those priors, however, the largest rate term %s the working-memory ",
                   "level effect in directional certainty in the gender-agreement model (%s) ",
                   "and %s it in the pooled model (%s)."),
            vg, vs(g), vp, vs(p))
  }
}

# The convergence of the two common-sample refits behind the PSIS-LOO comparisons, which
# Table A1 does not list because they carry no reported coefficient. 09d copies their rows,
# which 09b keeps beside the fits, into results/. A marker when a row is missing or a refit
# failed the criteria the listed models meet.
cs_conv_tbl <- .read_csv_if(paper2_results("_commonsample_convergence.csv"))
cs_conv_sentence <- function(tbl = cs_conv_tbl) {
  if (is.null(tbl)) {
    return("*[The convergence diagnostics of the common-sample refits will appear here once step 09d has run.]*")
  }
  ids <- paste0(unname(LES_P2_MODELS[c("predictive", "predictive_gender")]), "_commonsample")
  r <- tbl[tbl$model %in% ids, , drop = FALSE]
  if (nrow(r) != 2L || anyDuplicated(r$model) || !all(r$passed %in% TRUE) ||
      anyNA(r[c("max_rhat", "min_ess_bulk", "min_ess_tail")]) ||
      any(r$n_divergent > 0, na.rm = TRUE)) {
    return("**[Check: a common-sample refit lacks its diagnostics or failed the convergence criteria. Revise this passage.]**")
  }
  sprintf(paste0("Both passed the convergence criteria of the listed models. Their largest ",
                 "$\\widehat{R}$ was %s and their smallest bulk and tail ESS were %s and %s, ",
                 "with no divergent transitions."),
          les_num(max(r$max_rhat), 3), les_int(min(r$min_ess_bulk)), les_int(min(r$min_ess_tail)))
}
# The Discussion's reading of how one effect responds to the prior, emitted from the
# sensitivity table: whether its interval included zero under each prior, how the estimate
# moved under the weakly informative prior, and which of the two estimates that makes the
# conservative one. It replaced the typed "prior-sensitive", whose basis, an interval that
# excluded zero under one prior only, did not survive the refits of 16 to 18 September.
sens_relax_sentence <- function(model_id, term) {
  if (is.null(sens_tbl)) {
    return("*[How this estimate responds to the prior will appear here after the sensitivity run.]*")
  }
  r <- sens_tbl[sens_tbl$model == model_id & sens_tbl$parameter == term, , drop = FALSE]
  if (nrow(r) != 1) return("NN")
  excl <- function(w) {
    lo <- r[[paste0("ci_low_", w)]]; hi <- r[[paste0("ci_high_", w)]]
    if (!is.finite(lo) || !is.finite(hi)) NA else lo > 0 || hi < 0
  }
  weak <- excl("weak"); inf <- excl("inf")
  if (is.na(weak) || is.na(inf)) return("NN")
  zero <- if (weak == inf) {
    paste(if (weak) "excluded" else "included", "zero under both priors")
  } else {
    paste("excluded zero under the", if (weak) "weakly informative" else "regularising",
          "prior only")
  }
  cmp <- sens_cmp(model_id, term)
  so <- switch(cmp,
    larger           = ", so the regularised estimate is the conservative one",
    smaller          = ", so the regularised estimate is the larger of the two",
    `about the same` = ", so the choice between the two priors makes little difference to it",
    "")
  paste0("The present estimate's interval ", zero, ", and the estimate itself was ", cmp,
         " under the weakly informative prior", so, ".")
}
# Whether an effect's 95% interval under the weakly informative prior excludes zero, as the
# prior-sensitivity paragraph states it. With shift = TRUE the clause also says whether that
# is a change from the regularising prior ("then excluded zero") or not ("still included
# zero"). Typed as "excluded zero", the clause outlived the refits of 16 to 18 September,
# after which both intervals it described reached just past zero.
sens_zero <- function(model_id, term, shift = FALSE) {
  if (is.null(sens_tbl)) return("*[pending sensitivity run]*")
  r <- sens_tbl[sens_tbl$model == model_id & sens_tbl$parameter == term, , drop = FALSE]
  if (nrow(r) != 1) return("NN")
  excl <- function(w) {
    lo <- r[[paste0("ci_low_", w)]]; hi <- r[[paste0("ci_high_", w)]]
    if (!is.finite(lo) || !is.finite(hi)) NA else lo > 0 || hi < 0
  }
  weak <- excl("weak")
  if (is.na(weak)) return("NN")
  out <- if (weak) "excluded zero" else "included zero"
  if (!shift) return(out)
  inf <- excl("inf")
  if (is.na(inf)) return("NN")
  paste(if (weak == inf) "still" else "then", out)
}
# Largest weak-prior probability of direction among the nine predictor-by-session
# interactions, across both Part A models: the value that shows the attainment-not-rate
# asymmetry survives flat priors. Deliberately excludes the design terms
# (session-by-property), whose pd is 1 by construction.
sens_max_rate_pd <- function() {
  if (is.null(sens_tbl)) return("*[pending sensitivity run]*")
  rate_terms <- paste0("z_session_time:z_",
                       c("digit_span", "stroop", "asrt", LES_P2_RS_MEASURES))
  r <- sens_tbl[sens_tbl$parameter %in% rate_terms, , drop = FALSE]
  if (!nrow(r)) return("NN")
  # The whole expression, in the proportion form every other p_d of both papers takes.
  paste0("$", .pd_math(max(r$pd_weak, na.rm = TRUE)), "$")
}

# Decimal precision that keeps a credible interval visibly clear of zero. A bound
# can sit very close to zero without touching it (in the September 2026 fits, the
# aperiodic model's working-memory lower bound was .005), and at a fixed two decimals such
# an interval prints as though
# it reached zero, contradicting the credibility being claimed for it. Widen only
# where that would happen, capped at four decimals; everything else stays at two.
# The companion paper's helper applies the same rule with a higher floor (three
# decimals for quantities below .1, on its within-participant SD scale), so the two
# stay local to their documents.
.les_digits <- function(med, lo, hi, min_d = 2L, max_d = 4L) {
  # The rule is simply that no non-zero quantity may print as zero. That matters most
  # for a credible interval, where a "0.00" bound contradicts the credibility claimed
  # for it in the text, but it applies equally to a median, which would otherwise
  # appear as the signed zero "-0.00". Two decimals is the floor and four the ceiling,
  # so effects large enough to be read at two decimals are unaffected and precision
  # widens only where the alternative is a misleading or malformed number.
  v <- abs(c(med, lo, hi))
  v <- v[is.finite(v) & v > 0]
  if (!length(v)) return(min_d)
  d <- min_d
  while (d < max_d && round(min(v), d) == 0) d <- d + 1L
  d
}

# Inline reporter: "b = m, 95% CrI [lo, hi], pd = .pp", with the pd in the proportion form of
# .fmt_pd() in _shared/R/06_manuscript_helpers.R (ISSUES.md X6-02).
report_effect <- function(model_id, term, tbl = post_tbl) {
  if (is.null(tbl)) return("*[pending model fit]*")
  row <- tbl[tbl$model == model_id & tbl$parameter == term, , drop = FALSE]
  if (nrow(row) != 1) return("*[term not found]*")
  d <- .les_digits(row$median, row$ci_low, row$ci_high)
  sprintf("$b = %s$, 95%% CrI $[%s, %s]$, $%s$",
          apa_num(row$median, digits = d), apa_num(row$ci_low, digits = d),
          apa_num(row$ci_high, digits = d), .pd_math(row$pd))
}

# The posterior median alone, with report_effect()'s digits, for prose that sets an estimate
# beside an external benchmark.
est_of <- function(model_id, term, tbl = post_tbl) {
  if (is.null(tbl)) return("*[pending model fit]*")
  row <- tbl[tbl$model == model_id & tbl$parameter == term, , drop = FALSE]
  if (nrow(row) != 1) return("*[term not found]*")
  apa_num(row$median, digits = .les_digits(row$median, row$ci_low, row$ci_high))
}

# Whether one term's 95% interval excludes zero in one model, as TRUE or FALSE, or NA when
# the summaries lack the row. The guards and the conditional readings below are built on it.
.p2_credible <- function(model_id, term) {
  if (is.null(post_tbl)) return(NA)
  r <- post_tbl[post_tbl$model == model_id & post_tbl$parameter == term, , drop = FALSE]
  if (nrow(r) != 1 || !is.finite(r$ci_low) || !is.finite(r$ci_high)) return(NA)
  r$ci_low > 0 || r$ci_high < 0
}

# Guard on a typed verdict that predictors were not credibly associated with accuracy. It
# returns "" while none of `terms` has an interval that excludes zero in any of `models` (keys
# of LES_P2_MODELS), and a marker once one has, or once none of the terms can be found. The
# defaults are the Discussion's summary of Part A, every predictor's main effect except
# working memory's and every predictor-by-session interaction, in the four reported Part A
# models. Silent before the summaries exist, when the Results print pending markers in place
# of every estimate.
p2_null_guard <- function(models = c("predictive", "predictive_gender", "predictive_aperiodic",
                                     "predictive_aperiodic_gender"),
                          terms = NULL) {
  if (is.null(post_tbl)) return("")
  if (is.null(terms)) {
    preds <- c(LES_P2_COG_PREDICTORS,
               paste0("z_", c(LES_P2_RS_MEASURES, LES_P2_APERIODIC_MEASURES)))
    terms <- c(setdiff(preds, "z_digit_span"), paste0("z_session_time:", preds))
  }
  r <- post_tbl[post_tbl$model %in% unname(LES_P2_MODELS[models]) &
                  post_tbl$parameter %in% terms, , drop = FALSE]
  if (nrow(r) && !any(r$ci_low > 0 | r$ci_high < 0, na.rm = TRUE)) return("")
  " **[Check: a predictor this sentence calls non-credible now has an interval that excludes zero, or is missing from the summaries. Revise it.]**"
}

# Guard on the typed working-memory verdicts of the Results and the Discussion, credible in
# the gender-agreement model and positive with an interval that narrowly included zero in the
# pooled model. It returns "" while the gender-agreement interval excludes zero and the pooled
# one includes zero with its lower bound within 0.05 of it on the logit scale, and a marker
# otherwise, so that neither half of the verdict can outlive a refit. Silent before the
# summaries exist, when the Results print pending markers in place of the estimates.
p2_wm_guard <- function() {
  if (is.null(post_tbl)) return("")
  r <- post_tbl[post_tbl$model == LES_P2_MODELS[["predictive"]] &
                  post_tbl$parameter == "z_digit_span", , drop = FALSE]
  narrow <- nrow(r) == 1L && is.finite(r$ci_low) && r$ci_low > -0.05
  if (isTRUE(.p2_credible(LES_P2_MODELS[["predictive_gender"]], "z_digit_span")) &&
      isFALSE(.p2_credible(LES_P2_MODELS[["predictive"]], "z_digit_span")) && narrow) return("")
  " **[Check: working memory's estimates no longer match this sentence, credible for gender agreement and a pooled interval that narrowly includes zero. Revise it.]**"
}

# Guard on the Discussion's "the one predictor credibly associated with accuracy in the
# gender-agreement model". It returns "" while working memory's main effect excludes zero
# there and no other predictor term does, and a marker otherwise, so that the sentence cannot
# outlive a refit that changes either half of it.
p2_wm_only_guard <- function() {
  if (is.null(post_tbl)) return("")
  wm_ok <- isTRUE(.p2_credible(LES_P2_MODELS[["predictive_gender"]], "z_digit_span"))
  if (wm_ok && !nzchar(p2_null_guard("predictive_gender"))) return("")
  " **[Check: working memory is no longer the one predictor credibly associated with accuracy in the gender-agreement model. Revise this sentence.]**"
}

# Guard on the Results' "The strongest resting-state main effect was that of the individual
# alpha frequency" and the pooled-model clause that follows it. It returns "" while the
# gender-agreement model's z_iaf has the highest probability of direction among the
# resting-state main effects of the two raw-band models (pd .89 on every judgement, against
# .76 for the next, pooled delta) and its interval still includes zero, and while the pooled
# model's z_iaf, which the Results call near zero, has an interval that includes zero and a
# probability of direction of at most .80. It prints a marker once a refit changes any of
# these. The rate interactions are left out: the Results set them apart and interpret none.
p2_iaf_top_guard <- function() {
  if (is.null(post_tbl)) return("")
  ids <- unname(LES_P2_MODELS[c("predictive", "predictive_gender")])
  rs  <- paste0("z_", c("delta", "theta", "alpha", "beta", "gamma", "iaf"))
  r   <- post_tbl[post_tbl$model %in% ids & post_tbl$parameter %in% rs & is.finite(post_tbl$pd), ,
                  drop = FALSE]
  top <- r[which.max(r$pd), , drop = FALSE]
  pooled <- r[r$model == LES_P2_MODELS[["predictive"]] & r$parameter == "z_iaf", , drop = FALSE]
  pooled_near_zero <- nrow(pooled) == 1L && !(pooled$ci_low > 0 | pooled$ci_high < 0) &&
    pooled$pd <= .80
  if (nrow(top) == 1L && top$parameter == "z_iaf" &&
      top$model == LES_P2_MODELS[["predictive_gender"]] &&
      !(top$ci_low > 0 | top$ci_high < 0) && pooled_near_zero) return("")
  " **[Check: the individual alpha frequency is no longer the strongest resting-state main effect, its interval now excludes zero, or the pooled estimate is no longer near zero. Revise this sentence and the pooled-model clause after it.]**"
}

# Guard on the sentences in the Results and the Discussion that name the two
# predictor-by-session interactions nearest credibility, chosen by their probability of
# direction across the four reported Part A models. It returns "" while those two still have
# the highest probabilities of direction, in either order, and a marker once a refit changes
# the pair. `expected` gives each as "model key|term". On every judgement (the fits of 21
# October 2026) the pair is delta by session in the gender-agreement model (pd .96) and
# adjusted alpha by session in its aperiodic refit (.94), with the pooled Stroop-by-session
# term next (.93); on the screened trials it was the two statistical-learning terms.
p2_rate_top_guard <- function(expected = c("predictive_gender|z_session_time:z_delta",
                                           "predictive_aperiodic_gender|z_session_time:z_alpha_adj")) {
  if (is.null(post_tbl)) return("")
  keys <- c("predictive", "predictive_gender", "predictive_aperiodic", "predictive_aperiodic_gender")
  ids <- unname(LES_P2_MODELS[keys])
  r <- post_tbl[post_tbl$model %in% ids & grepl("^z_session_time:z_", post_tbl$parameter) &
                  is.finite(post_tbl$pd), , drop = FALSE]
  r <- r[order(-r$pd), , drop = FALSE]
  top <- paste0(keys[match(r$model, ids)], "|", r$parameter)[seq_along(expected)]
  if (setequal(top, expected)) return("")
  " **[Check: the two predictor-by-session interactions nearest credibility are no longer the two named here. Revise this sentence.]**"
}

# The signal-detection refits of Part A (LES_P2_SDT=1, model tag "_sdt"), fitted in both
# strata. With each trial's grammaticality coded +0.5/-0.5 and crossed with every term, a
# term without it is on the scale of half the difference between the logits of the hit and
# false-alarm rates, and its twin with grammaticality is on the scale of response bias,
# logit H + logit FA, positive towards answering "grammatical". The algebra is in the header
# of scripts/04_fit_brms_predictors.R and the Method states the scale. The Discussion reports
# working memory's terms, the predictor the paper's argument rests on, in both strata, and
# prints a marker until 06 has pooled both fits.
.p2_sdt_ids <- c(pooled = les_p2_model_id("predictive", "_sdt"),
                 gender = les_p2_model_id("predictive_gender", "_sdt"))

# The prior record of every pooled model (brms::prior_summary() rows, written by step 06),
# with the columns prior, class, coef, group, resp, dpar, nlpar, lb, ub, tag, source and
# model. The drift test below reads it, and so does the article's prior-spec-check chunk,
# which compares the fitted priors with supplement S6.
prior_spec_tbl <- .read_csv_if(paper2_results("_prior_specification.csv"))

# What a coefficient's normal prior in the reported raw-band model implies, for S6: the prior
# probability that the coefficient is positive ("p_pos", printed as ".66"), or the odds
# ratios per standard deviation of the predictor that bound the central 95% of the prior
# ("or_lo", "or_hi"). Read from the fitted model's prior record, so a changed prior changes
# the text; "NN" while the record or the coefficient's row is missing.
p2_prior_implied <- function(coef, what = c("p_pos", "or_lo", "or_hi"),
                             model = LES_P2_MODELS[["predictive"]], tbl = prior_spec_tbl) {
  what <- match.arg(what)
  if (is.null(tbl) || !all(c("model", "class", "coef", "prior") %in% names(tbl))) return("NN")
  r <- tbl[tbl$model == model & tbl$class == "b" & tbl$coef == coef &
             !is.na(tbl$prior) & nzchar(tbl$prior), , drop = FALSE]
  if (nrow(r) != 1L) return("NN")
  m <- regmatches(r$prior, regexec("^normal\\(([-0-9.]+), ([0-9.]+)\\)$", r$prior))[[1]]
  if (length(m) != 3L) return("NN")
  mu <- as.numeric(m[2]); s <- as.numeric(m[3]); z <- stats::qnorm(0.975)
  switch(what,
         p_pos = sub("^0", "", formatC(stats::pnorm(mu / s), format = "f", digits = 2)),
         or_lo = formatC(exp(mu - z * s), format = "f", digits = 2),
         or_hi = formatC(exp(mu + z * s), format = "f", digits = 2))
}

# Whether each signal-detection refit has the by-participant grammaticality-by-session slope,
# as TRUE or FALSE, or NA when its prior record is missing or incomplete. Without that slope,
# each learner's own drift in bias falls to the between-participant
# predictor-by-session-by-grammaticality terms. In the first fits (HTC 8976036, 4 October
# 2026), which lack it, 7 of those 18 terms excluded zero, against none of the 18
# predictor-by-session terms, whose drift the by-participant session slope absorbs. Commit
# d55790d (8 October 2026) added the slope to the formula, and in its refit (HTC 9016531,
# 11 October 2026) none of the 18 excluded zero. The test reads the fitted
# structure itself. brms lists the slope's standard deviation as an sd row with coef
# "z_session_time:recoded_grammaticality" under participant_lab_ID, which the formula of
# d55790d produces and the first fits lack. It replaced a test of the fit date, which a fit
# run after that day from a stale formula would have passed. A record with no by-participant
# sd row at all is incomplete and gives NA.
.p2_sdt_has_slope <- function(tbl = prior_spec_tbl) {
  vapply(.p2_sdt_ids, function(id) {
    if (is.null(tbl) || !all(c("model", "class", "coef", "group") %in% names(tbl))) return(NA)
    m  <- tbl[tbl$model %in% id, , drop = FALSE]
    sd <- m$class %in% "sd" & m$group %in% "participant_lab_ID"
    if (!any(sd)) return(NA)
    any(sd & m$coef %in% "z_session_time:recoded_grammaticality")
  }, logical(1))
}
# TRUE once both signal-detection refits have the slope, FALSE while either lacks it, and NA
# when a prior record cannot tell.
p2_sdt_drift_ok <- function() all(.p2_sdt_has_slope())

# The Method's sentence on the refits' by-participant terms, read from the same fitted
# structure as the gate above, so that the Method describes whichever refit is in results/:
# the first fits add a grammaticality slope to the primary models' intercept and session
# slope, and the refit of d55790d also its interaction with session. Mixed or unreadable
# records print a marker, since one sentence cannot then describe both refits.
p2_sdt_re_sentence <- function() {
  has <- .p2_sdt_has_slope()
  lead <- " The refits keep the primary models' by-participant intercept and session slope and add "
  if (anyNA(has) || length(unique(has)) != 1L) {
    return(" *[Pending: the records that give the refits' by-participant structure]*")
  }
  if (all(has)) {
    paste0(lead, "by-participant slopes for grammaticality and for its interaction with session.")
  } else {
    paste0(lead, "a by-participant grammaticality slope.")
  }
}

# The refits' terms for a predictor's association with the change in bias over training
# (predictor by session by grammaticality), counted for the Discussion: how many there are
# across both refits, how many each refit has, and how many have an interval that excludes
# zero. NULL before both refits are in the summaries.
.p2_sdt_drift_counts <- function() {
  if (is.null(post_tbl)) return(NULL)
  r <- post_tbl[post_tbl$model %in% .p2_sdt_ids &
                  grepl("^recoded_grammaticality:z_session_time:z_", post_tbl$parameter), ,
                drop = FALSE]
  per <- table(factor(r$model, levels = .p2_sdt_ids))
  if (any(per == 0L)) return(NULL)
  list(n = nrow(r), per = unique(as.integer(per)),
       excl = sum(r$ci_low > 0 | r$ci_high < 0, na.rm = TRUE))
}
# The sentence on those terms, for a pair of refits that both have the matching slope. It
# states their null while no interval excludes zero, and otherwise gives the count with a
# marker, because a credible drift term would need to be named and read.
.p2_sdt_drift_sentence <- function() {
  k <- .p2_sdt_drift_counts()
  if (is.null(k)) return(" *[Pending: the refits' bias-drift terms]*")
  each <- if (length(k$per) == 1L) paste0(", ", .odiag_word(k$per), " in each refit,") else ""
  if (k$excl == 0L) {
    return(paste0(" None of the ", k$n, " terms for a predictor's association with the change ",
                  "in bias over training", each, " had an interval that excluded zero."))
  }
  paste0(" Of the ", k$n, " terms for a predictor's association with the change in bias over ",
         "training", if (nzchar(each)) each else ",", " ", .odiag_word(k$excl),
         " had an interval that excluded zero.",
         " **[Check: name and interpret the bias-drift terms whose intervals exclude zero.]**")
}

# The Discussion's sentences on the refits. They give working memory's sensitivity and bias
# terms in both strata and do not read them; that reading is the author's to write. The terms
# for the change in bias over training are declared uninterpreted for each refit that lacks
# the slope, with the reason, and reported for a pair of refits that both have it. A missing
# or incomplete prior record prints a pending marker.
p2_sdt_sentence <- function() {
  ids <- .p2_sdt_ids
  if (is.null(post_tbl) || !all(ids %in% post_tbl$model)) {
    return(paste0("*[The results of the refits that separate the two will appear here once ",
                  "both have been fitted and pooled.]*"))
  }
  wm <- "z_digit_span"; bias <- "recoded_grammaticality:z_digit_span"
  lab <- c(pooled = "pooled", gender = "gender-agreement")
  why <- "without which such terms are estimated too confidently [@barr2013]."
  has <- .p2_sdt_has_slope()
  drift <- if (anyNA(has)) {
    " *[Pending: the records that say whether the refits' bias-drift terms can be interpreted]*"
  } else if (isTRUE(p2_sdt_drift_ok())) {
    .p2_sdt_drift_sentence()
  } else if (!any(has)) {
    paste0(" The refits' terms for the change in bias over training are not interpreted, ",
           "because neither refit has the matching by-participant slope, ", why)
  } else {
    paste0(" The ", lab[[names(has)[!has]]], " refit's terms for the change in bias over ",
           "training are not interpreted, because it lacks the matching by-participant slope, ",
           why, " *[Pending: report the ", lab[[names(has)[has]]],
           " refit's bias-drift terms]*")
  }
  paste0(
    "Refits of the pooled and gender-agreement models in signal-detection form separate the ",
    "two (see Method). Their working-memory sensitivity terms ",
    "were ", report_effect(ids[["pooled"]], wm), " in the pooled refit and ",
    report_effect(ids[["gender"]], wm), " in the gender-agreement refit. Their working-memory ",
    "bias terms were ", report_effect(ids[["pooled"]], bias), " in the pooled refit and ",
    report_effect(ids[["gender"]], bias), " in the gender-agreement refit.",
    .p2_sdt_wm_reading(), drift)
}

# The reading of working memory's signal-detection terms, decided on 17 October 2026 (the
# author asked for it to be decided). It holds while both sensitivity terms are positive,
# at least one of them credibly, and both bias intervals include zero. The bias intervals
# are wide, so the sentence does not claim that working memory is unrelated to response
# bias. It gives way to a marker when the estimates no longer fit it, as after a refit.
.p2_sdt_wm_reading <- function() {
  ids <- .p2_sdt_ids
  wm <- "z_digit_span"; bias <- "recoded_grammaticality:z_digit_span"
  med <- function(id, term) {
    r <- post_tbl[post_tbl$model == id & post_tbl$parameter == term, , drop = FALSE]
    if (nrow(r) == 1L) r$median else NA_real_
  }
  sens_pos <- vapply(ids, med, numeric(1), term = wm) > 0
  sens_cred <- vapply(ids, function(id) isTRUE(.p2_credible(id, wm)), logical(1))
  bias_cred <- vapply(ids, function(id) .p2_credible(id, bias), logical(1))
  if (!isTRUE(all(sens_pos)) || !any(sens_cred) || !identical(unname(bias_cred), c(FALSE, FALSE))) {
    return(paste0(" **[Check: working memory's signal-detection terms no longer show positive ",
                  "sensitivity with bias intervals that include zero. Revise the reading.]**"))
  }
  where <- if (all(sens_cred)) "credibly positive in both refits" else
    paste0("positive in both refits, credibly so in the ",
           c(pooled = "pooled", gender = "gender-agreement")[[names(ids)[sens_cred]]], " refit")
  paste0(" On these estimates, working memory relates to how well learners told grammatical ",
         "from ungrammatical sentences apart. Its sensitivity terms were ", where,
         ", whereas both of its bias terms had intervals that included zero, although those ",
         "intervals are too wide to rule out a smaller association with response bias.")
}

# Guard for the Discussion's one-sentence reading of the signal-detection refits, which
# restates the reading .p2_sdt_wm_reading() prints in the Results: positive working-memory
# sensitivity terms in both refits, credible for gender agreement and not pooled, and bias
# intervals that both include zero. Prints nothing while that holds, and a visible marker
# otherwise.
p2_sdt_disc_guard <- function() {
  if (is.null(post_tbl) || !all(.p2_sdt_ids %in% post_tbl$model)) return("")
  if (!startsWith(.p2_sdt_wm_reading(), " **[Check:") &&
      isTRUE(.p2_credible(.p2_sdt_ids[["gender"]], "z_digit_span")) &&
      isFALSE(.p2_credible(.p2_sdt_ids[["pooled"]], "z_digit_span"))) return("")
  " **[Check: the Discussion's reading of the signal-detection refits no longer matches their estimates. Revise it.]**"
}

# Probability of direction alone, as an inline proportion (.fmt_pd()): for the places where the
# prose refers back to an effect already reported in full, so the pd cannot silently
# go stale on a refit.
pd_of <- function(model_id, term, tbl = post_tbl) {
  if (is.null(tbl)) return("NN")
  row <- tbl[tbl$model == model_id & tbl$parameter == term, , drop = FALSE]
  if (nrow(row) != 1 || is.na(row$pd)) return("NN")
  .fmt_pd(row$pd)
}

# The minimum age, read from the participant table, for the one sentence that names it.
# Emitted from the data so that the sentence and the guardian-consent clause disappear by
# themselves if the minimum ever rises to 18 or above.
minor_age <- function() {
  if (is.null(parts_tbl)) return("")
  r <- parts_tbl[parts_tbl$metric == "age_years", , drop = FALSE]
  if (nrow(r) != 1 || is.na(r$vmin) || r$vmin >= 18) return("")
  as.character(as.integer(r$vmin))
}

# The IAF-resolved sensitivity refit (04_fit_brms_predictors.R under LES_P2_IAF_RESOLVED=1)
# drops the recordings iaf_unresolved_ids() lists, at the 7 Hz floor with no fitted peak. Its
# estimate is reported once the pooled summaries carry the tagged model; until then the
# sentence prints a visible pending marker. Step 04 drops a typed list from the
# gender-agreement data. A later run of step 07, which the refit's input digest does not
# cover, or a floor-pinned recording outside the fitted sample can therefore leave the refit
# with a different number of exclusions from the count printed here. A marker stands in for
# the sentence unless the fit records show the refit with exactly that many participants
# fewer than the model it refits.
iafres_sentence <- function() {
  id <- paste0(LES_P2_MODELS[["predictive_gender"]], "_iafres")
  if (is.null(post_tbl) || !any(post_tbl$model == id & post_tbl$parameter == "z_iaf")) {
    return(paste0("A refit of the gender-agreement model that excludes the ", iaf_unresolved_n(),
                  " floor-pinned recordings *[is pending, and its individual-alpha-frequency ",
                  "estimate will appear here once it is fitted]*."))
  }
  ids <- iaf_unresolved_ids()
  drop_n <- suppressWarnings(as.integer(fit_n(LES_P2_MODELS[["predictive_gender"]])) -
                             as.integer(fit_n(id)))
  if (!is.null(ids) && !identical(drop_n, length(ids))) {
    return(paste0("**[Check: the fit records do not show the IAF-resolved refit dropping as many ",
                  "participants as there are floor-pinned recordings. Revise this sentence.]**"))
  }
  paste0("In a refit of the gender-agreement model that excludes the ", iaf_unresolved_n(),
         " floor-pinned recordings, the individual-alpha-frequency association was ",
         report_effect(id, "z_iaf"), ".")
}

# Direct posterior contrast between the working-memory and statistical-learning main
# effects, written by 06_summaries.R only under LES_P2_DERIVED_CONTRASTS=1. The sentence
# prints nothing until that opt-in artefact exists.
contrast_tbl <- .read_csv_if(paper2_results("_predictor_contrasts.csv"))
contrast_sentence <- function() {
  if (is.null(contrast_tbl)) return("")
  sprintf(" The direct contrast between the two coefficients is %s pooled and %s for gender agreement.",
          report_effect(LES_P2_MODELS[["predictive"]], "z_digit_span_minus_z_asrt", tbl = contrast_tbl),
          report_effect(LES_P2_MODELS[["predictive_gender"]], "z_digit_span_minus_z_asrt", tbl = contrast_tbl))
}

# The sign-aligned joint pre/post refit (LES_P2_SIGN_ALIGNED=1 in 05_fit_brms_prepost.R),
# in which the Stroop index is reversed before standardisation so that a positive change
# means improvement on every index. Reported from the pooled summaries once the fit has
# been pooled, so the polarity confound is quantified and not only named.
.signaligned_id <- les_p2_model_id("cog_prepost_joint", "_signaligned")
signaligned_ready <- function() !is.null(post_tbl) && any(post_tbl$model == .signaligned_id)
# How far the Stroop contrast's probability of direction falls once the polarity is aligned
# (the joint model's minus the sign-aligned refit's), NA while either row is missing.
.signaligned_gap <- function() {
  term <- paste0("session_prepost:measure", LES_P2_COG_INDICES[["stroop"]])
  .pd <- function(m) { r <- post_tbl[post_tbl$model == m & post_tbl$parameter == term, ]
    if (nrow(r) == 1) r$pd else NA_real_ }
  .pd(LES_P2_MODELS[["cog_prepost_joint"]]) - .pd(.signaligned_id)
}
signaligned_sentence <- function() {
  if (!signaligned_ready()) return("*[sign-aligned joint refit pending]*")
  term <- paste0("session_prepost:measure", LES_P2_COG_INDICES[["stroop"]])
  # The interpretive clause is emitted only while the artefacts support it: a Stroop
  # contrast whose probability of direction falls by more than a tenth once the polarity is
  # aligned owed that much of its separation to the polarity opposition.
  gap <- .signaligned_gap()
  clause <- if (is.finite(gap) && gap > 0.10) {
    ", so much of the separation in the reported Stroop contrast reflects the polarity opposition"
  } else if (is.finite(gap) && gap < -0.02) {
    ", so the polarity opposition does not account for the separation in the reported Stroop contrast, which grows once it is removed"
  } else ""
  sprintf(paste0(
    "Refitting the joint model with the Stroop index reversed before standardisation, so ",
    "that a positive change means improvement on all three indices, gives a digit-span ",
    "change of %s, a Stroop contrast of %s and a statistical-learning contrast of %s%s. ",
    "The statistical-learning contrast barely changes, since a higher ASRT score already ",
    "means better performance and the alignment leaves those scores as they were."),
    report_effect(.signaligned_id, "session_prepost"),
    report_effect(.signaligned_id, term),
    report_effect(.signaligned_id, "session_prepost:measureasrt_learning"), clause)
}
# Guard on the Discussion's typed "lowered", the fall in the Stroop contrast's probability of
# direction once the polarity is aligned, on which the Discussion rests its reading of that
# contrast as the weaker evidence (ISSUES.md G15-04). It holds the Discussion to the rule
# signaligned_sentence() applies to the Results, returning "" while the fall is more than a
# tenth and a marker otherwise, so that the two sections cannot draw different conclusions
# from one refit. Silent while the refit is absent, when the sentence prints "NN" for its
# probability.
signaligned_guard <- function() {
  if (!signaligned_ready()) return("")
  gap <- .signaligned_gap()
  if (is.finite(gap) && gap > 0.10) return("")
  paste0(" **[Check: aligning the Stroop polarity no longer lowers this contrast's probability ",
         "of direction by more than a tenth. Revise this sentence.]**")
}
# The Discussion's sentence on the digit-span-versus-Stroop contrast, computed from the
# sign-aligned refit since the Stroop screen of 17 October 2026 reversed the direction of
# the change: before it, alignment lowered the contrast's probability of direction, and
# after it, alignment raises it. Either way the index's low reliability weakens it as a
# comparator, which the sentence keeps.
signaligned_disc_sentence <- function() {
  term <- paste0("session_prepost:measure", LES_P2_COG_INDICES[["stroop"]])
  a <- pd_of(LES_P2_MODELS[["cog_prepost_joint"]], term); b <- pd_of(.signaligned_id, term)
  gap <- if (signaligned_ready()) .signaligned_gap() else NA_real_
  if (!is.finite(gap)) return(" *[The sign-aligned comparison will appear here once its refit is pooled.]*")
  if (gap > 0.10) {
    return(sprintf(paste0(" The digit-span-versus-Stroop contrast is weaker evidence, since aligning ",
                          "the Stroop polarity lowered its probability of direction from %s to %s ",
                          "(see Results) and the index's low reliability in any case weakens it as ",
                          "a comparator."), a, b))
  }
  sprintf(paste0(" The digit-span-versus-Stroop contrast is weaker evidence, since the Stroop ",
                 "index's low reliability weakens it as a comparator, although aligning its ",
                 "polarity %s the contrast's probability of direction (from %s to %s; see Results)."),
          if (gap < -0.02) "raised" else "barely moved", a, b)
}

# --- Values the prose used to type -----------------------------------------------
# Each helper below prints a count, a setting or a derived quantity that the article or the
# supplement once typed, from the stored record that holds it, and prints a marker where
# the record is missing or disagrees with what the prose assumes.

# The numbers typed in the abstract, which YAML cannot compute: the enrolled sample and
# the participants the pooled raw-band model was fitted to. Appended to the Participants
# paragraph, where both counts are printed from the same records.
P2_ABSTRACT_COUNTS <- c(enrolled = "65", fitted = "50")
abstract_guard <- function() {
  now <- c(enrolled = flow_n("enrolled"), fitted = fit_n(LES_P2_MODELS[["predictive"]]))
  if (any(now == "NN") || identical(now, P2_ABSTRACT_COUNTS)) return("")
  sprintf(paste0(" **[Check: the abstract says %s enrolled and %s in the predictor model; ",
                 "the stored records now give %s and %s.]**"),
          P2_ABSTRACT_COUNTS[["enrolled"]], P2_ABSTRACT_COUNTS[["fitted"]],
          now[["enrolled"]], now[["fitted"]])
}

# The sampler configuration of the Part A fits, from the provenance record the sampling run
# wrote (results/_provenance.csv). That record is replaced at each Part A sampling run and
# does not cover the Part B fits, which the Method says used the same configuration.
.prov_int <- function(component) {
  v <- suppressWarnings(as.numeric(prov(component, fallback = NA_character_)))
  if (length(v) != 1L || !is.finite(v)) NA_real_ else v
}
sampler_phrase <- function() {
  ch <- .prov_int("chains"); wu <- .prov_int("iter_warmup"); sa <- .prov_int("iter_sampling")
  ad <- prov("adapt_delta", fallback = NA_character_)
  td <- prov("max_treedepth", fallback = NA_character_)
  if (anyNA(c(ch, wu, sa, ad, td))) return("*[sampler settings pending the provenance record]*")
  big <- function(x) formatC(x, format = "d", big.mark = ",")
  sprintf(paste0("%s chains of %s iterations each, the first %s discarded as warm-up, giving ",
                 "%s post-warm-up draws, with `adapt_delta` = %s and `max_treedepth` = %s"),
          .p2_word(ch), big(wu + sa), big(wu), big(ch * sa), ad, td)
}
threads_word <- function() {
  k <- .prov_int("threads_per_chain")
  if (is.na(k)) "*[thread count pending the provenance record]*" else .p2_word(k)
}
gcc_version <- function() {
  m <- regmatches(prov("modules", fallback = ""), regexpr("(^|:)GCC/[0-9.]+", prov("modules", fallback = "")))
  if (!length(m)) "*[compiler version pending the provenance record]*" else sub("^:?GCC/", "", m)
}

# Participants who attended a session after missing an earlier one, from the participant
# matrix the flow figure is drawn from. The flow-figure note explains with it why the
# absences it lists are not cumulative, and drops the sentence when there is none.
.p2_part_matrix <- .read_csv_if(paper2_results("_participant_matrix.csv"))
p2_returning <- function() {
  if (is.null(.p2_part_matrix)) return(NULL)
  cols <- paste0("attended_S", 1:6)
  if (!all(cols %in% names(.p2_part_matrix))) return(NULL)
  a <- as.matrix(.p2_part_matrix[, cols])
  out <- lapply(seq_len(nrow(a)), function(i) {
    w <- which(a[i, ] %in% TRUE)
    if (!length(w)) return(NULL)
    miss <- setdiff(seq_len(max(w)), w)
    if (!length(miss)) return(NULL)
    list(id = .p2_part_matrix$participant_lab_ID[i], missed = miss,
         returned = min(w[w > max(miss)]))
  })
  Filter(Negate(is.null), out)
}
p2_returning_sentence <- function() {
  r <- p2_returning()
  if (is.null(r)) return(" *[attendance pattern pending the participant matrix]*")
  if (!length(r)) return("")
  if (length(r) == 1L && length(r[[1]]$missed) == 1L) {
    return(sprintf(paste0(" Absences are not cumulative, because one participant missed ",
                          "Session %s and returned for Session %s."),
                   r[[1]]$missed, r[[1]]$returned))
  }
  sprintf(" Absences are not cumulative, because %s missed a session and returned for a later one.",
          if (length(r) == 1L) "one participant" else paste(.p2_word(length(r)), "participants"))
}

# Between-participant coefficients of the Part A models: the predictors' main effects and
# their interactions with session, counted in the pooled raw-band model and checked against
# the aperiodic variant, which the Limitations describe in the same sentence.
.p2_coef_n <- function(model_key) {
  if (is.null(post_tbl)) return(NULL)
  p <- post_tbl$parameter[post_tbl$model == LES_P2_MODELS[[model_key]]]
  if (!length(p)) return(NULL)
  c(main = sum(grepl("^z_", p) & !grepl(":", p) & p != "z_session_time"),
    time = sum(grepl("^z_session_time:z_", p)))
}
p2_coef_count <- function(what = c("total", "main", "time")) {
  what <- match.arg(what)
  a <- .p2_coef_n("predictive"); b <- .p2_coef_n("predictive_aperiodic")
  if (is.null(a)) return("NN")
  if (!is.null(b) && !identical(a, b)) {
    return("**[Check: the raw-band and aperiodic models carry different numbers of coefficients.]**")
  }
  n <- switch(what, total = sum(a), main = a[["main"]], time = a[["time"]])
  if (what == "total") as.character(n) else .p2_word(n)
}

# Models the projection-predictive selection was run on, from the pooled path artefact.
projpred_models_n <- function() {
  t <- .read_csv_if(paper2_results("_projpred_path.csv"))
  if (is.null(t) || !"model" %in% names(t)) return("*[number of selections pending the selection artefacts]*")
  .p2_word(length(unique(t$model)))
}
# The participants in the fits the cross-validated selection was run on, in the order
# pooled raw-band, gender-agreement raw-band, pooled aperiodic. The selection ran in
# September 2026 on fits that preceded the Stroop screen and the refits on every judgement
# (ISSUES.md G13-01), and S5 discloses this with these counts. A marker asks for the
# disclosure to be removed once the counts equal those of the reported fits, which a rerun
# of 08 on the reported fits would produce.
projpred_n_list <- function() {
  ps <- list(projpath_raw, projpath_gender, projpath_aper)
  if (any(vapply(ps, function(p) is.null(p) || !"n_participants" %in% names(p), logical(1))))
    return("*[selection samples pending the selection artefacts]*")
  n <- vapply(ps, function(p) { u <- unique(p$n_participants); if (length(u) == 1L) u else NA_real_ },
              numeric(1))
  if (anyNA(n)) return("**[Check: a selection path records more than one sample size.]**")
  fitted <- c(fit_n(LES_P2_MODELS[["predictive"]]), fit_n(LES_P2_MODELS[["predictive_gender"]]),
              fit_n(LES_P2_MODELS[["predictive_aperiodic"]]))
  if (identical(as.character(n), fitted)) {
    return("**[Check: the selection was run on the reported fits. Remove this disclosure.]**")
  }
  paste0(n[1], ", ", n[2], " and ", n[3])
}

# The earlier gamma-attenuation analysis modelled the low-pass as a fourth-order design in
# each direction, [1 + (f/30)^8]^-2. This is the median, across the recorded spectra, of the
# ratio of the fraction of the background's 30-45 Hz power that the filter as applied
# passes to the fraction that the earlier model passed, both on the background exponents in
# _gamma_attenuation.csv (script 12). The current transfer function is restated from script
# 12 and checked against the stored retained fractions, so the two cannot drift apart.
gamma_old_ratio <- function() {
  if (is.null(gamma_att_tbl) ||
      !all(c("background_exponent", "retained_fraction") %in% names(gamma_att_tbl)))
    return("*[ratio pending the gamma-attenuation artefact]*")
  fs <- 500; fc <- 30; n <- 2      # script 12: 500 Hz sampling, -3 dB at 30 Hz, order 2 per pass
  fp <- atan(tan(pi * fc / fs) / (sqrt(2) - 1)^(1 / (2 * n))) * fs / pi
  t_now <- function(f) (1 + (tan(pi * f / fs) / tan(pi * fp / fs))^(2 * n))^-2
  t_old <- function(f) (1 + (f / fc)^8)^-2
  kept <- function(e, tf) { f <- seq(30, 45, by = 0.01); p <- f^(-e); sum(tf(f) * p) / sum(p) }
  e <- gamma_att_tbl$background_exponent
  now <- vapply(e, kept, numeric(1), tf = t_now)
  if (max(abs(now - gamma_att_tbl$retained_fraction), na.rm = TRUE) > 1e-6) {
    return("**[Check: the restated filter response no longer reproduces script 12's retained fractions.]**")
  }
  old <- vapply(e, kept, numeric(1), tf = t_old)
  formatC(stats::median(now / old), format = "f", digits = 1)
}

# The working-memory association of the gender-agreement model on the probability scale:
# predicted accuracy for a learner with the population-level (zero) random effects at the
# average session, with the other predictors at their means, at the mean digit span and one
# standard deviation above it, from the posterior medians. A plug-in of the medians, not a
# posterior summary of the difference. The standard deviation is that of the Session 1
# batteries, the frame the predictor was standardised over (02_extract_learning_trajectory.R).
# The two accuracies are printed to three decimals so that their difference matches the
# printed percentage-point difference (at two decimals they read .92 and .95 against 2.2).
p2_wm_prob <- function(what = c("p0", "p1", "diff", "sd")) {
  what <- match.arg(what)
  if (what == "sd") {
    r <- if (is.null(cog_desc)) NULL else
      cog_desc[cog_desc$index == "digit_span" & cog_desc$session == 1, , drop = FALSE]
    if (is.null(r) || nrow(r) != 1L || is.na(r$sd)) return("NN")
    return(formatC(r$sd, format = "f", digits = 1))
  }
  if (is.null(post_tbl)) return("NN")
  m <- post_tbl[post_tbl$model == LES_P2_MODELS[["predictive_gender"]], , drop = FALSE]
  b0 <- m$median[m$parameter == "Intercept"]; b1 <- m$median[m$parameter == "z_digit_span"]
  if (length(b0) != 1L || length(b1) != 1L) return("NN")
  p0 <- stats::plogis(b0); p1 <- stats::plogis(b0 + b1)
  switch(what,
         p0 = apa_num(p0, digits = 3, gt1 = FALSE),
         p1 = apa_num(p1, digits = 3, gt1 = FALSE),
         diff = formatC(100 * (p1 - p0), format = "f", digits = 1))
}

# The note of the participant-flow figure (fig-flow), built here so that its sentence on
# the participants who returned after missing a session follows the participant matrix
# (p2_returning_sentence(), above). A single string, as Quarto passes a vector option to
# apaquarto JSON-encoded.
p2_flow_note <- function() {
  paste0(
    "Counts are participants. Each attendance line gives the number who attended that ",
    "session and, in parentheses when any were absent, the number of the group's enrolled ",
    "participants who did not.", p2_returning_sentence(),
    " The analysis section follows the Part A predictor model, which pools the two groups. ",
    "Each box is a subset of the one above it, and the box beside each arrow counts the ",
    "participants removed at that step. The final box is the sample the raw-band model is ",
    "fitted to after listwise deletion on the full predictor set, and the italic line ",
    "beneath it gives the sample of the aperiodic-variant model. Because the analysis ",
    "samples pool data across sessions, they are not subsets of any single session's ",
    "attendance. EEG = electroencephalography.")
}
