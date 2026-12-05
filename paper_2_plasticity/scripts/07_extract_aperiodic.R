# =============================================================================
# paper_2_plasticity/scripts/07_extract_aperiodic.R
# Phase 3a -- Aperiodic (1/f) spectral parameterisation of resting-state EEG  [HPC]
# =============================================================================
#
# WHAT THIS DOES
# --------------
# A specparam / FOOOF-style decomposition of the Session-2 (baseline) resting-state
# power spectrum, implemented ENTIRELY IN R (no Python / no `fooof`). For each
# participant it separates the power spectral density (PSD) into
#   (i)  an APERIODIC ("1/f", scale-free) background, parameterised by an OFFSET and
#        an EXPONENT (and, optionally, a KNEE), and
#   (ii) a small number of periodic OSCILLATORY peaks (Gaussians) sitting above it,
# following the iterative algorithm of Donoghue et al. (2020, Nat. Neurosci.,
# 10.1038/s41593-020-00744-x). The aperiodic exponent indexes the excitation/
# inhibition balance and cortical "state" (Gao et al. 2017, NeuroImage,
# 10.1016/j.neuroimage.2017.06.078; Voytek et al. 2015, J. Neurosci.,
# 10.1523/JNEUROSCI.2332-14.2015), and flattens/steepens with development, arousal
# and task (Ouyang et al. 2020, NeuroImage, 10.1016/j.neuroimage.2019.116304).
#
# WHY THIS MATTERS FOR PAPER 2
# ----------------------------
# Script 03 already reduces each recording to ABSOLUTE band power, which conflates
# genuine oscillatory power with the 1/f background: a steeper 1/f alone inflates
# "theta/delta" and deflates "beta/gamma" with no oscillation present. Parameterising
# the spectrum yields (a) the aperiodic exponent/offset as neural predictors in their
# own right and (b) oscillation-ADJUSTED band power (peak height ABOVE the fitted 1/f),
# which is the quantity the band-power literature intends. These features are written
# to a tidy CSV and are LATER added, standardised, as baseline (S2) predictors to the
# existing Part A brms model (04); this script itself is only feature extraction.
#
# REUSE / NO DOUBLE PARSING
# -------------------------
# We SOURCE 03_extract_resting_state_eeg.R purely for its validated readers and PSD
# estimator (.parse_vhdr / .read_bv_ascii / welch_psd) -- sourcing does not trigger its
# driver (it is guarded by `if (sys.nframe() == 0L)`). We reconstruct the SAME
# posterior-ROI-averaged PSD (Welch, Hann, 2 s, 50% overlap; ROI LES_RS_POSTERIOR)
# that 03 computes, then fit the aperiodic model on it. Eyes-CLOSED by convention
# (alpha maximal, matching the predictor 03 hands to 04).
#
# FIT-RANGE / ALGORITHM CHOICES (all cited)
# -----------------------------------------
#   * Fit range 2-40 Hz: avoids the sub-2 Hz drift and the >40 Hz line-noise/EMG
#     region, per Gerster et al. (2022, Neuroinformatics,
#     10.1007/s12021-022-09581-8), who benchmark specparam settings and recommend
#     restricting the fit and using a "fixed" (knee-free) aperiodic model unless the
#     spectrum is plainly bent on a log-log plot. We fit "fixed" by default and expose
#     a "knee" mode for a sensitivity pass.
#     KNOWN LIMITATION OF THIS RANGE. The offline preprocessing low-passed these
#     recordings at 30 Hz (BrainVision Analyzer's zero-phase low-pass, realised as a
#     second-order Butterworth run forwards and backwards with a 37.15 Hz single-pass cutoff,
#     so that the combined response is -3 dB at 30 Hz; see 12_extract_gamma_attenuation.R),
#     so much of the fitted range sits in the filter's roll-off, where power is attenuated
#     increasingly with frequency. Attenuation starts well below the 30 Hz corner: the
#     filter passes at least 90% of the power only below about 18 Hz, 80% below about 22 Hz,
#     and half of it at 30 Hz, 32% at 35 Hz and 18% at 40 Hz. The robust fit below trims
#     only points ABOVE the fit, so the attenuated bins are always retained and pull the
#     high-frequency end of the log-log line down: the fitted exponent is steeper, and the
#     offset correspondingly shifted, relative to a fit to the unfiltered spectrum.
#     The bias is NOT a constant that the z-scoring before modelling removes. The robust
#     trimming and the peak search respond to the roll-off differently for each
#     participant, so between-participant differences change too.
#     12_extract_gamma_attenuation.R measures this (extract_filter_sensitivity(), written to
#     results/_aperiodic_filter_sensitivity.csv and reported in supplement S4): run with the
#     realised response divided out, this decomposition flattens the exponent by 0.52 on
#     average, the exponents correlate r = .955 with the reported ones, the z-scored
#     exponent moves by a median 0.12 SD and at most 1.0 SD, alpha_adj correlates r = .90,
#     and the peak count changes for 1 of 59 participants (October 2026). Figures measured
#     in September under an earlier, steeper model of the filter (r = .88, peak counts
#     changed for 29) are superseded. Fitting 2-30 Hz instead gave r = .91 and up to 1.8 SD
#     (not re-measured). The aperiodic variant of Part A, its projpred ranking, the peak
#     counts and the IAF-resolved exclusion list all rest on the 2-40 Hz decomposition and
#     carry this dependence. Script 12's gamma figures do not: it fits its own background to
#     the filter-corrected spectrum. Changing the range or correcting for the filter would
#     change every exponent and offset, and with them the Part A aperiodic variant, so the
#     setting is left as it stands and the limitation recorded.
#     OPT-IN SENSITIVITY. Setting LES_AP_FIT_MAX_HZ (a number above 2 and at most 45)
#     replaces the upper bound of the fit range and tags every output file with
#     "_fit<max>hz", so a decomposition over a narrower range can be produced beside the
#     reported one without touching it. No bound removes the roll-off: 30 Hz is the
#     filter's -3 dB (single-pass) or -6 dB (two-pass) point, and a fit with negligible
#     attenuation has to end near 20 Hz. The tagged output is descriptive only: 04, 12 and
#     the manuscript read the untagged files, and 12 sources this file, so it must not run
#     with the variable set. With the variable unset the range, the file names and every
#     value are exactly as before; a value that is set but not a number in (2, 45] stops
#     the script rather than falling back to 40 Hz under the reported file names.
#   * max_n_peaks, peak_width_limits, min_peak_height, peak_threshold: guards in the
#     spirit of specparam's, so noise ripples are not fit as oscillations. The values and
#     the way they are applied are this project's own, not specparam's defaults or
#     algorithm; see LES_AP_SETTINGS and .fit_peaks() below.
#   * Robust aperiodic regression: this project's adaptation of the approach of
#     Donoghue et al. (2020), which fits, excludes the points that peaks raise above the
#     fit, and refits, so peaks do not bias the 1/f estimate. Here the rule is iterative:
#     drop every point more than one SD (of the current residuals) above the current fit
#     and refit, at most max_iter times, stopping early when the kept set no longer
#     changes and never keeping fewer than max(5, 25% of the bins). specparam's own robust
#     fit instead keeps the points below a percentile threshold of the flattened spectrum
#     and refits once. The final aperiodic fit, after the peaks are removed, is robust in
#     the same way. See .fit_aperiodic().
#
# GUARDING AGAINST DOUBLE-DIPPING / OPTIMISTIC ESTIMATES
# ------------------------------------------------------
# This is an unsupervised, per-participant DESCRIPTIVE decomposition -- there is no
# classifier and no cross-validation here, so the decoding-style leakage the project
# warns about (class balancing, CV optimism, item codes reused across languages)
# cannot arise at THIS step. The one relevant hazard is circularity when these
# features later feed the brms model: the adjusted band power and the exponent are
# partly redundant (both derive from the same PSD), so 04/06 must not treat them as
# independent evidence. We therefore (a) emit BOTH raw and adjusted band power, and
# (b) never select features by their association with the outcome here. r_squared and
# fit_error are written as diagnostics of each decomposition, not as a selection
# criterion: no recording is excluded on them, here or in 04, and no cut-off was set
# before the data were seen, so adopting one now would be a post hoc exclusion. The QC
# plots show the fits with the lowest, median and highest R^2, so that poor fits are
# looked at too.
#
# OUTPUT
#   paper2_results("07_aperiodic_features.csv"): one row per participant with
#     aperiodic_exponent, aperiodic_offset, aperiodic_knee (NA in fixed mode),
#     r_squared, fit_error, adjusted alpha/theta/beta power (peak height above 1/f),
#     specparam IAF (centre freq of the fitted alpha peak), n_peaks, and the raw
#     band power for reference. Also a per-participant peak table (long) as .rds and
#     three QC fit plots (observed PSD + aperiodic fit) under paper2_figures().
#   paper2_results("_rseeg_settings.csv"): this script's rows, the settings in
#     LES_AP_SETTINGS, which both documents print (.les_ap_settings_rows()). A knee-mode or
#     narrower-range run writes them to a tagged copy instead, as it does its other outputs.
#
# USAGE (HPC)
#   Rscript 07_extract_aperiodic.R                # fixed (knee-free) aperiodic model
#   Rscript 07_extract_aperiodic.R knee           # sensitivity: knee model
# =============================================================================

suppressPackageStartupMessages({
  source(here::here("_shared", "R", "00_paths.R"))
  source(here::here("_shared", "R", "03_data_manifest.R"))
  source(here::here("paper_2_plasticity", "scripts", "_config.R"))
  # Reuse 03's validated BrainVision readers + Welch PSD. Sourcing does NOT run its
  # driver (guarded by `if (sys.nframe() == 0L)`), so no re-parse / no side effects.
  source(here::here("paper_2_plasticity", "scripts", "03_extract_resting_state_eeg.R"))
  library(dplyr)
})

# --- Which resting-state condition feeds the aperiodic features --------------
# Eyes-CLOSED Session 2, matching the baseline predictor 03 supplies to Part A.
LES_AP_CONDITION <- "eyes_closed"

# --- Aperiodic fit settings (Donoghue 2020; Gerster 2022) --------------------
# Upper bound of the fit range. The reported decomposition uses 40 Hz (see the header).
# LES_AP_FIT_MAX_HZ overrides it for the opt-in narrower-range sensitivity pass and, when
# set, tags every output file so the reported artefacts are never overwritten. A value
# that is set but is not a number above the 2 Hz lower bound and at most 45 Hz (the top of
# the highest band, below the 50 Hz line noise) stops here, so a typo such as "30Hz"
# cannot silently rewrite the reported, untagged files at 40 Hz.
.les_ap_fit_max_hz <- local({
  raw <- Sys.getenv("LES_AP_FIT_MAX_HZ", unset = "")
  v <- if (nzchar(raw)) suppressWarnings(as.numeric(raw)) else 40
  if (!is.finite(v) || v <= 2 || v > 45) {
    stop("[aperiodic] LES_AP_FIT_MAX_HZ = '", raw, "' is not a number in (2, 45] Hz; ",
         "unset it for the reported 2-40 Hz decomposition.", call. = FALSE)
  }
  v
})
# Returns the file-name tag for the fit range, "" at the reported 40 Hz and "_fit<max>hz"
# otherwise. .les_ap_fit_max_hz is read from LES_AP_FIT_MAX_HZ once, when this file is
# sourced, so the tag and LES_AP_SETTINGS$fit_range follow the variable as it was then.
les_ap_range_tag <- function() {
  if (identical(.les_ap_fit_max_hz, 40)) "" else sprintf("_fit%ghz", .les_ap_fit_max_hz)
}

LES_AP_SETTINGS <- list(
  # Hz; Gerster 2022: avoid the <2 Hz drift and the >40 Hz line-noise/EMG region
  fit_range        = c(2, .les_ap_fit_max_hz),
  max_n_peaks      = 6,           # caps the peak model far below the number of ripples in
                                  #   a noisy spectrum, so noise is not fit as oscillation
  peak_width_limits = c(1, 12),   # Hz, as FWHM; clamps the initial width guess and gates
                                  #   whether a least-squares refinement is accepted. A
                                  #   peak whose refinement leaves these limits is kept at
                                  #   its unrefined guess, not rejected (see .fit_peaks())
  min_peak_height  = 0.05,        # log10 power above the flattened spectrum
  peak_threshold   = 2,           # in SD of the flattened spectrum (relative guard)
  aperiodic_mode   = "fixed",     # "fixed" (offset - exp*log10 f) or "knee"
  max_iter         = 25           # max outlier-trim/refit iterations for the aperiodic fit
)

# This script's rows of results/_rseeg_settings.csv (les_p2_rseeg_rows() in _config.R):
# every element of the settings list the decomposition was run with, so a setting added to
# LES_AP_SETTINGS without a unit here stops the builder instead of going unrecorded.
#   s  a list shaped like LES_AP_SETTINGS, as passed to specparam_decompose()
# Returns the data.frame of rows, one per element of `s`.
.les_ap_settings_rows <- function(s = LES_AP_SETTINGS) {
  les_p2_rseeg_rows(
    "07_extract_aperiodic.R", s,
    c(fit_range = "Hz", max_n_peaks = "", peak_width_limits = "Hz",
      min_peak_height = "log10 power", peak_threshold = "SD", aperiodic_mode = "",
      max_iter = ""))
}

# Canonical bands for oscillation-adjusted power (reuse the project's definitions).
LES_AP_BANDS <- LES_P2_EEG_BANDS[c("theta", "alpha", "beta")]
# Alpha search window for the specparam IAF, the same window les_iaf() in 03 searches, so
# the two IAF estimates are taken over the same range. It reaches below the 8 Hz lower
# edge of the alpha band; the note above les_iaf() records the low-peak cases this covers.
LES_AP_IAF_RANGE <- LES_P2_IAF_SEARCH_HZ

# =============================================================================
# Aperiodic model in log10-log10 space
# =============================================================================
# FIXED : L(f) = offset - exponent * log10(f)
# KNEE  : L(f) = offset - log10(knee + f^exponent)   (Donoghue 2020, eq. for knee)
#   fit on log10(power). Returned parameters are on the natural (Hz / log10-power)
#   scale used throughout specparam.

# The aperiodic component in log10 power at frequencies `f`.
#   params  numeric c(offset, knee, exponent), as .fit_aperiodic() returns
#   f       numeric frequencies in Hz, positive
#   mode    "knee", or anything else for the fixed model (the knee is then ignored)
# Returns a numeric vector the length of `f`.
.ap_predict <- function(params, f, mode) {
  lf <- log10(f)
  if (mode == "knee") {
    # params = c(offset, knee, exponent); the knee is floored at 0 with pmax() rather
    # than reparameterised, so the optimiser searches the natural scale.
    params[1] - log10(pmax(params[2], 0) + f^params[3])
  } else {
    params[1] - params[3] * lf          # params[2] (knee) ignored in fixed mode
  }
}

# Robust aperiodic fit: initial OLS on log10 power, then iteratively DROP points that
# sit ABOVE the fit (oscillatory peaks) and refit, so the 1/f is estimated from the
# spectral "floor" only. This is this project's adaptation of the approach of Donoghue et
# al. (2020), not specparam's procedure, which refits once on the points below a
# percentile threshold: here every point more than one residual SD above the current fit
# is dropped and the line refitted, at most max_iter times, stopping when the kept set no
# longer changes and never keeping fewer than max(5, 25% of the bins). The one-SD
# threshold and the 25% floor are this project's choices and have no published source.
# Returns c(offset, knee, exponent).
#   f         numeric frequencies in Hz, positive
#   logp      numeric log10 power, the same length as f
#   mode      "fixed" or "knee" (any other value fits the fixed model)
#   max_iter  maximum number of trim-and-refit iterations
# The knee element is 0 in fixed mode. The function trims points above the fit but fits
# and subtracts no Gaussian peaks.
# The exponent and offset this script reports come from the second call in
# specparam_decompose(), on the peak-removed spectrum. Script 12 calls this function
# directly on the observed spectrum.
.fit_aperiodic <- function(f, logp, mode = "fixed", max_iter = 25) {
  lf <- log10(f)
  # initial guess: simple line through the endpoints
  b1 <- (logp[length(logp)] - logp[1]) / (lf[length(lf)] - lf[1])
  init_exp <- max(-b1, 0.1)
  init_off <- logp[1] + init_exp * lf[1]
  fit_line <- function(keep) {
    if (mode == "knee") {
      obj <- function(p) sum((logp[keep] - (p[1] - log10(pmax(p[2], 0) + f[keep]^p[3])))^2)
      start <- c(init_off, 0, init_exp)
      opt <- tryCatch(stats::optim(start, obj, method = "Nelder-Mead",
                                   control = list(maxit = 2000)),
                      error = function(e) NULL)
      if (is.null(opt)) c(init_off, 0, init_exp) else c(opt$par[1], max(opt$par[2], 0), opt$par[3])
    } else {
      d <- data.frame(y = logp[keep], x = lf[keep])
      cf <- stats::lm(y ~ x, data = d)$coefficients
      c(cf[[1]], 0, -cf[[2]])            # offset, knee=0, exponent
    }
  }
  keep <- rep(TRUE, length(f))
  params <- fit_line(keep)
  for (i in seq_len(max_iter)) {
    resid <- logp - .ap_predict(params, f, mode)
    # keep the spectral floor: drop points > 1 SD ABOVE the current fit (the peaks).
    thr <- stats::sd(resid)
    new_keep <- resid <= thr
    if (sum(new_keep) < max(5, 0.25 * length(f))) break   # never over-trim
    if (identical(new_keep, keep)) break
    keep <- new_keep
    params <- fit_line(keep)
  }
  params
}

# =============================================================================
# Peak fitting on the flattened (aperiodic-removed) spectrum
# =============================================================================
# After Donoghue 2020: iteratively find the tallest residual peak, fit a Gaussian,
# subtract, repeat until the tallest remaining peak falls below threshold or max_n_peaks
# is reached. min_peak_height and peak_threshold stop the search at noise ripples.
# peak_width_limits does not reject a peak: it clamps the initial width guess, and a
# least-squares refinement that ends outside it (or below min_peak_height, or with its
# centre outside the fitted range) is discarded in favour of that unrefined guess, which
# is the argmax bin's frequency, the residual height there and the clamped half-maximum
# width. specparam bounds the refinement instead. On the reported spectra 23 of 59
# recordings keep at least one unrefined peak, and 20 of the 53 specparam IAFs sit on the
# 0.5 Hz bin grid for that reason. Bounding this per-peak refinement (nls "port", widths
# held to the limits, centres to +/-2 SD of the guess) is not a neutral repair: on the same
# spectra it moves many alpha-band peaks above 13 Hz (alpha peaks 51 -> 36, beta 9 -> 22,
# no specparam IAF for 22 recordings instead of 6), so the choice is left to the author
# (ISSUES.md G12-05). The count of unrefined peaks is logged.

# A Gaussian of height `hgt` and SD `wid` (Hz) centred on `ctr` (Hz), at frequencies `f`;
# all numeric, `f` a vector. Returns a numeric vector the length of `f`.
.gaussian <- function(f, ctr, hgt, wid) hgt * exp(-(f - ctr)^2 / (2 * wid^2))

# Fit up to s$max_n_peaks Gaussian peaks to a flattened spectrum.
#   f     numeric frequencies in Hz
#   flat  numeric log10 power above the aperiodic fit, the same length as f
#   s     a list shaped like LES_AP_SETTINGS
# Returns NULL when no peak passes the guards, and otherwise a matrix with columns center
# (Hz), height (log10 power) and width (the Gaussian SD in Hz), one row per peak in the
# order found, with attribute n_unrefined, the number of rows kept at their unrefined
# guess.
.fit_peaks <- function(f, flat, s) {
  peaks <- list()
  resid <- flat
  noise_sd <- stats::sd(flat)
  n_unrefined <- 0L
  for (k in seq_len(s$max_n_peaks)) {
    i <- which.max(resid)
    hgt <- resid[i]
    if (hgt < s$min_peak_height || hgt < s$peak_threshold * noise_sd) break
    ctr <- f[i]
    # initial width from the half-max crossing, clamped to the allowed limits
    half <- hgt / 2
    lo <- i; while (lo > 1 && resid[lo] > half) lo <- lo - 1
    hi <- i; while (hi < length(resid) && resid[hi] > half) hi <- hi + 1
    fwhm <- max(f[hi] - f[lo], s$peak_width_limits[1])
    wid0 <- fwhm / 2.355
    wid0 <- min(max(wid0, s$peak_width_limits[1] / 2.355), s$peak_width_limits[2] / 2.355)
    # refine the Gaussian by least squares in a local window
    win <- which(abs(f - ctr) <= 3 * fwhm)
    fit <- tryCatch(stats::nls(
      resid ~ .gaussian(f, ctr, hgt, wid),
      data = data.frame(resid = resid[win], f = f[win]),
      start = list(ctr = ctr, hgt = hgt, wid = wid0),
      control = stats::nls.control(maxiter = 200, warnOnly = TRUE)),
      error = function(e) NULL)
    refined <- FALSE
    if (!is.null(fit)) {
      co <- as.list(stats::coef(fit))
      if (is.finite(co$hgt) && co$hgt >= s$min_peak_height &&
          co$wid * 2.355 >= s$peak_width_limits[1] &&
          co$wid * 2.355 <= s$peak_width_limits[2] &&
          co$ctr >= min(f) && co$ctr <= max(f)) {
        ctr <- co$ctr; hgt <- co$hgt; wid0 <- abs(co$wid)
        refined <- TRUE
      }
    }
    # Kept at the unrefined guess (see the note above .gaussian()).
    if (!refined) n_unrefined <- n_unrefined + 1L
    peaks[[length(peaks) + 1]] <- c(center = ctr, height = hgt, width = wid0)
    resid <- resid - .gaussian(f, ctr, hgt, wid0)   # subtract before next search
  }
  if (!length(peaks)) return(NULL)
  out <- do.call(rbind, peaks)
  attr(out, "n_unrefined") <- n_unrefined
  out
}

# =============================================================================
# Full specparam decomposition for one posterior-averaged PSD
# =============================================================================
# Returns a one-row list of features + the peak table. `power` is linear PSD, `freqs`
# in Hz. Follows Donoghue 2020: fit aperiodic, flatten, fit peaks, then REFIT the
# aperiodic on the peak-removed spectrum for the final exponent/offset.
#   freqs  numeric frequencies in Hz
#   power  numeric linear PSD, the same length as freqs
#   s      a list shaped like LES_AP_SETTINGS (fit_range, max_n_peaks, peak_width_limits,
#          min_peak_height, peak_threshold, aperiodic_mode, max_iter)
# Returns NULL when fewer than 10 positive, finite bins fall in s$fit_range. Otherwise it
# returns a list with `features` (a named list of ten scalars), `peaks` (a matrix with
# columns center, height and width, or NULL when no peak passes the guards) and `fit`
# (f, logp, model and aperiodic, for the QC plot). It also reads the globals LES_AP_BANDS
# and LES_AP_IAF_RANGE, and writes nothing.

specparam_decompose <- function(freqs, power, s = LES_AP_SETTINGS) {
  sel <- which(freqs >= s$fit_range[1] & freqs <= s$fit_range[2] & power > 0 & is.finite(power))
  if (length(sel) < 10) return(NULL)
  f <- freqs[sel]; logp <- log10(power[sel])

  # (1) initial aperiodic fit on the full (restricted) spectrum
  ap <- .fit_aperiodic(f, logp, s$aperiodic_mode, s$max_iter)
  # (2) flatten and fit oscillatory peaks
  flat <- logp - .ap_predict(ap, f, s$aperiodic_mode)
  pk <- .fit_peaks(f, flat, s)
  # (3) remove all peaks and REFIT the aperiodic (final exponent/offset)
  logp_noosc <- logp
  if (!is.null(pk)) for (r in seq_len(nrow(pk)))
    logp_noosc <- logp_noosc - .gaussian(f, pk[r, "center"], pk[r, "height"], pk[r, "width"])
  ap <- .fit_aperiodic(f, logp_noosc, s$aperiodic_mode, s$max_iter)

  # (4) goodness of fit: full model = aperiodic + peaks vs. observed log10 power
  model_fit <- .ap_predict(ap, f, s$aperiodic_mode)
  if (!is.null(pk)) for (r in seq_len(nrow(pk)))
    model_fit <- model_fit + .gaussian(f, pk[r, "center"], pk[r, "height"], pk[r, "width"])
  ss_res <- sum((logp - model_fit)^2)
  ss_tot <- sum((logp - mean(logp))^2)
  r2 <- if (ss_tot > 0) 1 - ss_res / ss_tot else NA_real_
  fit_err <- sqrt(mean((logp - model_fit)^2))     # RMSE in log10 power

  # (5) oscillation-ADJUSTED band power = summed peak height (above 1/f) in each band.
  #     This is the peak-model contribution only; the aperiodic background is excluded.
  band_adj <- vapply(LES_AP_BANDS, function(b) {
    if (is.null(pk)) return(0)
    inb <- pk[, "center"] >= b[[1]] & pk[, "center"] < b[[2]]
    if (!any(inb)) 0 else sum(pk[inb, "height"])
  }, numeric(1))

  # (6) specparam IAF = centre frequency of the tallest peak in the alpha window.
  iaf <- NA_real_
  if (!is.null(pk)) {
    ina <- pk[, "center"] >= LES_AP_IAF_RANGE[1] & pk[, "center"] <= LES_AP_IAF_RANGE[2]
    if (any(ina)) { a <- pk[ina, , drop = FALSE]; iaf <- a[which.max(a[, "height"]), "center"] }
  }

  list(
    features = list(
      aperiodic_offset   = ap[1],
      aperiodic_knee     = if (s$aperiodic_mode == "knee") ap[2] else NA_real_,
      aperiodic_exponent = ap[3],
      r_squared          = r2,
      fit_error          = fit_err,
      n_peaks            = if (is.null(pk)) 0L else nrow(pk),
      theta_adj          = band_adj[["theta"]],
      alpha_adj          = band_adj[["alpha"]],
      beta_adj           = band_adj[["beta"]],
      specparam_iaf      = iaf
    ),
    peaks = pk,
    fit   = list(f = f, logp = logp, model = model_fit,
                 aperiodic = .ap_predict(ap, f, s$aperiodic_mode))
  )
}

# =============================================================================
# Posterior-ROI-averaged eyes-closed PSD for one recording (reusing 03's readers)
# =============================================================================
# Mirrors 03's `.summarise_recording` up to the posterior-averaged PSD, but RETURNS
# that PSD (freqs + linear power) instead of collapsing it to band power, so we can
# parameterise it. LES_RS_POSTERIOR / welch_psd come from the sourced script 03.
#   vhdr  character scalar, path to one resting-state .vhdr
# Returns list(freqs in Hz, power in microvolts squared per Hz, raw_band, the
# les_band_power() of that PSD), or NULL when the recording holds no ROI channel (with a
# warning) or no ROI channel with a second of finite samples; the driver then records the
# recording as skipped.

.posterior_psd <- function(vhdr) {
  h   <- .parse_vhdr(vhdr)
  sig <- .read_bv_ascii(vhdr, h)
  post <- intersect(LES_RS_POSTERIOR, colnames(sig))
  if (!length(post)) { warning("no posterior channels in ", basename(vhdr)); return(NULL) }
  psds <- Filter(Negate(is.null), lapply(post, function(ch) welch_psd(sig[, ch], h$srate)))
  if (!length(psds)) return(NULL)
  freqs <- psds[[1]]$freqs
  power <- rowMeans(matrix(unlist(lapply(psds, `[[`, "power")), ncol = length(psds)))
  # raw absolute band power for reference (same reduction 03 reports).
  list(freqs = freqs, power = power, raw_band = les_band_power(freqs, power))
}

# =============================================================================
# QC: example fit plots (observed PSD + aperiodic fit + full model), log-log
# =============================================================================
# Draw one recording's decomposition: the PSD over the fit range with the aperiodic and
# full-model fits (left), and the flattened spectrum with the fitted peak centres (right).
#   dec                   a specparam_decompose() result
#   raw_freqs, raw_power  the recording's full PSD
#   pid                   the lab ID, for the titles
#   out_png               the PNG path to write
# Returns out_png invisibly, or invisible NULL with a message when the cairo device is
# unavailable.
.plot_example_fit <- function(dec, raw_freqs, raw_power, pid, out_png) {
  # HPC compute nodes are headless: the default png() device needs X11 and writes a
  # 0-byte file. Use cairo (renders without a display); skip cleanly if unavailable.
  # capabilities() is a base function; grDevices does not export it, and calling it as
  # grDevices::capabilities() made every plot fail, so no QC plot had been drawn.
  if (!isTRUE(base::capabilities("cairo"))) {
    message("  [qc] cairo device unavailable; skipping example fit plot for ppt ", pid)
    return(invisible(NULL))
  }
  grDevices::png(out_png, width = 1100, height = 700, res = 130, type = "cairo")
  on.exit(grDevices::dev.off(), add = TRUE)
  f <- dec$fit$f
  op <- graphics::par(mfrow = c(1, 2)); on.exit(graphics::par(op), add = TRUE)
  # left: full spectrum (log-log) with fit range shaded
  in_rng <- raw_freqs >= LES_AP_SETTINGS$fit_range[1] &
    raw_freqs <= LES_AP_SETTINGS$fit_range[2] & raw_power > 0
  plot(log10(raw_freqs[in_rng]), log10(raw_power[in_rng]), type = "l", col = "grey40",
       xlab = "log10 frequency (Hz)", ylab = "log10 power",
       main = sprintf("ppt %s: PSD + aperiodic fit", pid))
  graphics::lines(log10(f), dec$fit$aperiodic, col = "firebrick", lwd = 2, lty = 2)
  graphics::lines(log10(f), dec$fit$model,     col = "steelblue", lwd = 2)
  graphics::legend("topright", bty = "n", lwd = 2, lty = c(2, 1),
                   col = c("firebrick", "steelblue"), legend = c("aperiodic", "aperiodic + peaks"))
  # right: flattened spectrum (peaks above the 1/f background)
  plot(f, dec$fit$logp - dec$fit$aperiodic, type = "l", col = "grey40",
       xlab = "frequency (Hz)", ylab = "log10 power above 1/f",
       main = sprintf("flattened (exp=%.2f, R2=%.2f)",
                      dec$features$aperiodic_exponent, dec$features$r_squared))
  graphics::abline(h = 0, col = "grey70", lty = 3)
  if (!is.null(dec$peaks)) graphics::abline(v = dec$peaks[, "center"], col = "firebrick", lty = 3)
  invisible(out_png)
}

# =============================================================================
# Driver: every eligible eyes-closed Session-2 recording -> specparam features CSV
# =============================================================================
#   mode  character, "fixed" or "knee" (default LES_AP_SETTINGS$aperiodic_mode)
# Reads every _RS_eyes_*.vhdr under resting_state_eeg_path() and keeps the eyes-closed
# recordings of the sessions in LES_P2_NEURAL_SESSIONS. With <tag> being "_knee" in knee
# mode followed by les_ap_range_tag(), it writes
# paper2_results("07_aperiodic_features<tag>.csv"), paper2_results("07_aperiodic_peaks<tag>.rds")
# and three QC plots, paper2_figures("07_aperiodic_fit_<pid><tag>.png"), for the recordings
# with the lowest, median and highest R^2, and then records the settings it ran with in
# paper2_results("_rseeg_settings<tag>.csv") (.les_ap_settings_rows()). Returns the
# features table invisibly, or invisible NULL when no recording is found or none
# decomposes. Stops when the table would hold an unattributed or duplicated recording. As in
# 03, LES_STRICT_INPUTS=1 also stops it when no recording is found or when any recording
# cannot be read or decomposed; by default those are reported and the run continues with
# what it has.
extract_aperiodic <- function(mode = LES_AP_SETTINGS$aperiodic_mode) {
  strict <- identical(Sys.getenv("LES_STRICT_INPUTS"), "1")
  s <- LES_AP_SETTINGS; s$aperiodic_mode <- mode
  # The knee tag and the fit-range tag compose, so a knee-mode narrower-range run is
  # distinguishable from either sensitivity pass on its own.
  tag <- paste0(if (mode == "knee") "_knee" else "", les_ap_range_tag())

  root  <- resting_state_eeg_path()
  vhdrs <- list.files(root, pattern = "_RS_eyes_(open|closed)\\.vhdr$",
                      recursive = TRUE, full.names = TRUE, ignore.case = TRUE)
  if (!length(vhdrs)) {
    msg <- paste0("[aperiodic] no resting-state .vhdr under ", root)
    if (strict) stop(msg, call. = FALSE)
    message(msg)
    return(invisible(NULL))
  }

  rows <- list(); peak_rows <- list(); decs <- list(); skipped <- character(0)
  n_unrefined <- 0L
  for (vhdr in vhdrs) {
    # eyes-CLOSED only, Session-2 (baseline) only.
    if (!grepl(LES_AP_CONDITION, vhdr, ignore.case = TRUE)) next
    sess <- suppressWarnings(as.integer(sub(".*/Session[ _]?([0-9]+)/.*", "\\1", vhdr)))
    if (is.na(sess) || !(sess %in% LES_P2_NEURAL_SESSIONS)) next
    pid  <- suppressWarnings(as.integer(sub("^([0-9]+)_RS.*", "\\1", basename(vhdr))))

    psd <- tryCatch(.posterior_psd(vhdr), error = function(e) {
      message("  skip ", basename(vhdr), ": ", conditionMessage(e)); NULL
    })
    if (is.null(psd)) { skipped <- c(skipped, basename(vhdr)); next }
    dec <- tryCatch(specparam_decompose(psd$freqs, psd$power, s), error = function(e) {
      message("  fit fail ", basename(vhdr), ": ", conditionMessage(e)); NULL
    })
    if (is.null(dec)) { skipped <- c(skipped, basename(vhdr)); next }
    if (!is.null(dec$peaks)) n_unrefined <- n_unrefined + attr(dec$peaks, "n_unrefined")

    ft <- dec$features
    rows[[length(rows) + 1]] <- tibble::tibble(
      participant_lab_ID = pid, session = sess, condition = LES_AP_CONDITION,
      aperiodic_offset   = ft$aperiodic_offset,
      aperiodic_exponent = ft$aperiodic_exponent,
      aperiodic_knee     = ft$aperiodic_knee,
      r_squared          = ft$r_squared,
      fit_error          = ft$fit_error,
      n_peaks            = ft$n_peaks,
      theta_adj          = ft$theta_adj,
      alpha_adj          = ft$alpha_adj,
      beta_adj           = ft$beta_adj,
      specparam_iaf      = ft$specparam_iaf,
      # raw absolute band power for reference / redundancy checks downstream
      theta_raw = psd$raw_band[["theta"]], alpha_raw = psd$raw_band[["alpha"]],
      beta_raw  = psd$raw_band[["beta"]])

    if (!is.null(dec$peaks)) peak_rows[[length(peak_rows) + 1]] <- tibble::tibble(
      participant_lab_ID = pid,
      center = dec$peaks[, "center"], height = dec$peaks[, "height"], width = dec$peaks[, "width"])

    # Kept for the QC plots drawn after the loop, which need the whole set's R^2.
    decs[[length(decs) + 1]] <- list(pid = pid, dec = dec, freqs = psd$freqs, power = psd$power)
  }
  if (length(skipped)) {
    msg <- sprintf("[aperiodic] %d recording(s) could not be read or decomposed and are left out: %s",
                   length(skipped), paste(skipped, collapse = ", "))
    if (strict) stop(msg, call. = FALSE)
    warning(msg, call. = FALSE)
  }

  if (!length(rows)) { message("[aperiodic] no recordings decomposed."); return(invisible(NULL)) }
  out_tbl <- dplyr::bind_rows(rows) |> dplyr::arrange(participant_lab_ID)
  .les_rs_assert_one_per_recording(out_tbl, "[aperiodic]")

  # QC plots for the lowest, median and highest R^2, so that the worst fit is looked at
  # alongside a typical and the best one (r_squared is a diagnostic, not a filter).
  r2 <- vapply(decs, function(x) x$dec$features$r_squared, numeric(1))
  ok <- which(is.finite(r2))
  pick <- if (length(ok)) {
    o <- ok[order(r2[ok])]
    unique(o[c(1, ceiling(length(o) / 2), length(o))])
  } else integer(0)
  n_plotted <- 0L
  for (i in pick) {
    x <- decs[[i]]
    png <- paper2_figures(sprintf("07_aperiodic_fit_%s%s.png", x$pid, tag))
    tryCatch({
      .plot_example_fit(x$dec, x$freqs, x$power, x$pid, png)
      n_plotted <- n_plotted + 1L
    }, error = function(e) message("  plot fail ", x$pid, ": ", conditionMessage(e)))
  }
  message(sprintf("[aperiodic] %d fitted peak(s) kept at their unrefined guess (see .fit_peaks())",
                  n_unrefined))

  out_csv <- paper2_results(sprintf("07_aperiodic_features%s.csv", tag))
  les_assert_readonly_data(out_csv)
  utils::write.csv(out_tbl, out_csv, row.names = FALSE)

  peak_tbl <- if (length(peak_rows)) dplyr::bind_rows(peak_rows) else tibble::tibble()
  out_rds <- paper2_results(sprintf("07_aperiodic_peaks%s.rds", tag))
  les_assert_readonly_data(out_rds)
  saveRDS(peak_tbl, out_rds)

  message(sprintf("[aperiodic] wrote %s (%d participants; median exp=%.2f, median R2=%.2f)",
                  out_csv, nrow(out_tbl),
                  stats::median(out_tbl$aperiodic_exponent, na.rm = TRUE),
                  stats::median(out_tbl$r_squared, na.rm = TRUE)))
  message(sprintf("[aperiodic] wrote %s (%d peaks) + %d example fit plots",
                  out_rds, nrow(peak_tbl), n_plotted))
  les_p2_record_rseeg_settings(.les_ap_settings_rows(s), tag, "[aperiodic]")
  invisible(out_tbl)
}

# =============================================================================
# Entry point
# =============================================================================
# Runs extract_aperiodic() in the mode named by the first argument ("fixed" or "knee"). Any
# other value, or none, gives the fixed mode; 07_aperiodic.slurm rejects any other value
# before it gets here.
.run <- function() {
  args <- commandArgs(trailingOnly = TRUE)
  # A mistyped mode used to fall back silently to the default, so a "knee" sensitivity run
  # submitted as "kneee" rewrote the reported fixed-mode files (ISSUES.md G14-20).
  if (length(args) && !args[1] %in% c("fixed", "knee")) {
    stop("[aperiodic] unknown mode '", args[1], "' (expected fixed or knee)", call. = FALSE)
  }
  mode <- if (length(args)) args[1] else LES_AP_SETTINGS$aperiodic_mode
  message(sprintf("[aperiodic] aperiodic_mode = %s", mode))
  extract_aperiodic(mode)
  message("[aperiodic] done.")
}
if (sys.nframe() == 0L) .run()
