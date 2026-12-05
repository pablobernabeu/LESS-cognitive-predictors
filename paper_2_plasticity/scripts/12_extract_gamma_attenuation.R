# =============================================================================
# paper_2_plasticity/scripts/12_extract_gamma_attenuation.R
# How much genuine 30-45 Hz power survives the acquisition low-pass?
# =============================================================================
#
# WHY THIS EXISTS
# ---------------
# The offline preprocessing applied a zero-phase-shift Butterworth low-pass at 30 Hz, and
# the nominal gamma band (30-45 Hz) lies entirely at or beyond that corner. The manuscript
# therefore declines to interpret the gamma predictor, and quantifies the point: the share
# of each participant's aperiodic (1/f) background power in 30-45 Hz that the filter lets
# through, and how the power actually observed in the band compares with that filtered
# background. Those figures were first computed ad hoc and typed into the prose; this
# script persists the computation so the manuscript injects them instead.
#
# THE FILTER AS IT WAS APPLIED
# ----------------------------
# Every resting-state history (data/raw data/EEG/Session 2/History/rs-<id>.ehst2, node
# ".../New Reference/Filters") records BrainVision Analyzer's "IIR Filters" transform:
# zero-phase-shift Butterworth, high cutoff 30 Hz at order 4 (Slope24), low cutoff 0.1 Hz
# at order 4, no notch. It is the node the Session-2 task exports pass through, and
# paper_1_transfer/scripts/eeg_reconstruction/filters.py established how Analyzer realises
# it by rebuilding Session-2 and Session-3 exports to export quantisation: a SECOND-order
# Butterworth designed by the pre-warped bilinear transform, run forwards and backwards (so
# order 4 in total), with the single-pass cutoff moved so that the two-pass response is
# -3 dB at the nominal corner. At 500 Hz sampling that puts the single-pass cutoff at
# 37.15 Hz, and the net power response is
#
#     T(f) = [1 + (tan(pi f / fs) / tan(pi f' / fs))^4]^-2 ,   f' = 37.154 Hz, fs = 500 Hz,
#
# which passes 0.50 of the power at 30 Hz, 0.32 at 35 Hz, 0.18 at 40 Hz and 0.10 at 45 Hz.
# An earlier version of this script read "fourth order, zero phase" as a fourth-order
# design applied in each direction, [1 + (f/30)^8]^-2, with the single-pass [1 + (f/30)^8]^-1
# as an upper bound. Both are steeper than the filter the data went through (they pass 0.008
# and 0.09 at 40 Hz), so both understated the retained power. The 0.1 Hz high-pass changes
# T(f) by less than 1e-5 above 2 Hz and is left out.
#
# WHAT IT COMPUTES
# ----------------
# For each participant, on the eyes-closed occipito-parietal spectrum written by
# 10_extract_descriptives.R (results/_resting_state_psd.csv):
#
# 1. The aperiodic background, fitted to the FILTER-CORRECTED spectrum log10(P / T) over
#    LES_AP_SETTINGS$fit_range (2-40 Hz as reported), with 07's robust outlier-trimmed
#    fixed-mode fit (.fit_aperiodic, sourced from 07). Dividing by the known response
#    undoes the roll-off before the fit, so the upper bins no longer drag the background
#    down. This is a single robust fit with no peak-removal refit, and it is fitted to the
#    corrected spectrum, so its offset and exponent are NOT 07's aperiodic parameters; the
#    columns are named background_* so that the two are not joined as one quantity.
#
# 2. retained_fraction, the share of that background's 30-45 Hz power the filter passes,
#
#        integral_{30}^{45} T(f) Phat(f) df  /  integral_{30}^{45} Phat(f) df ,
#
#    with Phat(f) = 10^(offset - exponent * log10 f). The offset cancels, so the fraction
#    depends on the exponent alone, and only weakly over the plausible range.
#
# 3. observed_over_transmitted, the observed 30-45 Hz power over the power the filter
#    would pass of that background, sum(P) / sum(T * Phat) over the band's bins. A value
#    near 1 means the band holds the filtered tail of the background and nothing more; a
#    value well above 1 would point to energy the background does not account for (line
#    noise, muscle). observed_over_transmitted_passband is the same ratio with the
#    background fitted instead to the uncorrected spectrum over the filter's passband only
#    (2 Hz up to the last bin where T(f) >= LES_PASSBAND_MIN_T, 18 Hz), which needs no
#    filter model in the fit but extrapolates the background over a factor of 2.5 in
#    frequency. The two backgrounds bracket the ratio; the comparison it supports depends
#    on how the background is extrapolated, which is why both are written.
#
#    The ratio this replaces divided the observed power by the background extrapolated from
#    a fit to the filtered spectrum itself and set that against the retained fraction. That
#    fit's upper bins are attenuated, so its background was too low at 30-45 Hz and the
#    ratio was inflated roughly sixfold (ISSUES.md G12-01).
#
# 4. extract_filter_sensitivity(): 07's decomposition of each spectrum as recorded and
#    with T(f) divided out, so supplement S4 can say how far the filter conditions the
#    reported aperiodic parameters (see the function's comment).
#
# INPUT   results/_resting_state_psd.csv   (per participant x condition spectra)
# OUTPUT  results/_gamma_attenuation<tag>.csv, one row per participant:
#         participant_lab_ID, background_offset, background_exponent, retained_fraction,
#         observed_over_transmitted, observed_over_transmitted_passband.
#         results/_aperiodic_filter_sensitivity<tag>.csv, one row per participant (columns
#         in the comment of extract_filter_sensitivity()).
#         results/_rseeg_settings<tag>.csv, this script's rows: the low-pass model, the
#         passband and the background fit range, which both documents print
#         (.les_gamma_settings_rows()).
#         <tag> is "" at the reported 2-40 Hz fit range. LES_AP_FIT_MAX_HZ, the passband
#         sensitivity switch of 07, moves the upper bound of the background fit here too,
#         and then tags the file "_fit<max>hz" (les_ap_range_tag() from 07) so that the
#         reported table is never overwritten by a sensitivity run.
#
# USAGE   Rscript paper_2_plasticity/scripts/12_extract_gamma_attenuation.R
#         On the cluster it runs after 10 inside hpc/10_descriptives.slurm. It reads only
#         the results table above, so it also runs on a checkout that has that file.
# =============================================================================

suppressPackageStartupMessages({
  library(dplyr)
})

source(here::here("_shared", "R", "00_paths.R"))
source(here::here("_shared", "R", "03_data_manifest.R"))
# Defines .fit_aperiodic(), LES_AP_SETTINGS and les_ap_range_tag(); its driver is
# guarded by `if (sys.nframe() == 0L)`, so sourcing runs nothing.
source(here::here("paper_2_plasticity", "scripts", "07_extract_aperiodic.R"))

LES_GAMMA_BAND  <- LES_P2_EEG_BANDS$gamma   # Hz (30-45); the band the low-pass truncates
# The low-pass as the resting-state histories record it (see the header).
LES_LOWPASS_HZ  <- 30    # "High cutoff: 30 Hz": the -3 dB point of the two-pass response
LES_LOWPASS_ORD <- 4     # "order 4" (Slope24): the two-pass total, so 2 per pass
LES_RS_SRATE_HZ <- 500   # SamplingInterval=2000 (microseconds) in every _RS_eyes_*.vhdr
# Lowest power transfer counted as passband for the passband-only background.
LES_PASSBAND_MIN_T <- 0.9

# Single-pass cutoff (Hz) of a forward-backward Butterworth whose two-pass response is
# -3 dB at `fc`, with the shift made on the bilinear (tan-warped) axis, as Analyzer does
# (compensated_cutoff() in paper_1_transfer/scripts/eeg_reconstruction/filters.py).
#   fc  nominal corner in Hz;  fs  sampling rate in Hz;  n  Butterworth order of one pass
# Returns a numeric scalar in Hz.
.lp_single_pass_hz <- function(fc = LES_LOWPASS_HZ, fs = LES_RS_SRATE_HZ,
                               n = LES_LOWPASS_ORD / 2) {
  atan(tan(pi * fc / fs) / (sqrt(2) - 1)^(1 / (2 * n))) * fs / pi
}

# Net power transfer T(f) of the low-pass as applied: one pass of an order-n digital
# Butterworth has |H|^2 = 1 / (1 + (tan(pi f / fs) / tan(pi f' / fs))^(2n)), and the
# backward pass squares it.
#   f  numeric vector of frequencies in Hz, below fs / 2
# Returns a numeric vector of the same length, between 0 and 1.
.lowpass_power <- function(f, fc = LES_LOWPASS_HZ, fs = LES_RS_SRATE_HZ,
                           n = LES_LOWPASS_ORD / 2) {
  w <- tan(pi * f / fs) / tan(pi * .lp_single_pass_hz(fc, fs, n) / fs)
  (1 + w^(2 * n))^-2
}
# The two values filters.py validated: the design is -3 dB at the corner, and the
# single-pass cutoff matches the one the reconstruction fitted to the exports.
stopifnot(abs(.lowpass_power(LES_LOWPASS_HZ) - 0.5) < 1e-12,
          abs(.lp_single_pass_hz() - 37.154425) < 1e-5)

# The passband of the low-pass on the spectra's frequency grid: from the lower bound of the
# fit range to the last bin, at or below its upper bound, that the filter passes at
# LES_PASSBAND_MIN_T or more (18 Hz on the 0.5 Hz grid of these spectra).
#   bins       numeric vector of the spectra's frequencies in Hz
#   fit_range  numeric c(lo, hi) in Hz
# Returns numeric c(lo, hi) in Hz.
.les_passband_hz <- function(bins, fit_range) {
  c(fit_range[1],
    max(bins[bins <= fit_range[2] & .lowpass_power(bins) >= LES_PASSBAND_MIN_T]))
}

# This script's rows of results/_rseeg_settings.csv (les_p2_rseeg_rows() in _config.R):
# the low-pass as modelled, with the sampling rate the model assumes and the single-pass
# cutoff it derives, and the fit ranges of the two backgrounds, from the objects
# extract_gamma_attenuation() computes with.
#   passband   c(lo, hi) in Hz, from .les_passband_hz() on the spectra's grid
#   fit_range  c(lo, hi) in Hz, the range of the filter-corrected background fit
# Returns the data.frame of eight rows.
.les_gamma_settings_rows <- function(passband, fit_range = LES_AP_SETTINGS$fit_range) {
  les_p2_rseeg_rows(
    "12_extract_gamma_attenuation.R",
    list(lowpass_hz = LES_LOWPASS_HZ, lowpass_order = LES_LOWPASS_ORD,
         lowpass_pass_order = LES_LOWPASS_ORD / 2,
         lowpass_single_pass_hz = .lp_single_pass_hz(), srate_hz = LES_RS_SRATE_HZ,
         passband_min_t = LES_PASSBAND_MIN_T, passband = passband,
         background_fit_range = fit_range),
    c(lowpass_hz = "Hz", lowpass_order = "", lowpass_pass_order = "",
      lowpass_single_pass_hz = "Hz", srate_hz = "Hz", passband_min_t = "power fraction",
      passband = "Hz", background_fit_range = "Hz"))
}

# Share of a fixed-mode aperiodic background's power in LES_GAMMA_BAND that the filter
# passes.
#   exponent  aperiodic exponent, the negated log10-log10 slope of the background
#   response  function of f in Hz returning the power transfer T(f)
# Both integrals are Riemann sums over a 0.01 Hz grid, whose bin width cancels in the
# ratio, as does the offset. Returns a unitless fraction between 0 and 1.
.retained_fraction <- function(exponent, response = .lowpass_power) {
  f <- seq(LES_GAMMA_BAND[1], LES_GAMMA_BAND[2], by = 0.01)
  p <- f^(-exponent)
  sum(response(f) * p) / sum(p)
}

# Fixed-mode robust background fit, c(offset, knee = 0, exponent), to log10 power over
# the bins of `f` within `range`. The fixed mode is named here, not taken from
# LES_AP_SETTINGS$aperiodic_mode: the background 10^(offset - exponent * log10 f) used
# below, and the closed form in .retained_fraction(), are the fixed model's.
#   f, logp  numeric vectors of frequency (Hz) and log10 power
#   range    numeric c(lo, hi) in Hz, inclusive
.fit_background <- function(f, logp, range) {
  sel <- f >= range[1] & f <= range[2]
  if (sum(sel) < 10) stop("[gamma-att] fewer than 10 bins in ", paste(range, collapse = "-"), " Hz")
  .fit_aperiodic(f[sel], logp[sel], mode = "fixed", max_iter = LES_AP_SETTINGS$max_iter)
}

# The eyes-closed rows of results/_resting_state_psd.csv with finite positive power. Stops
# if there are none, if a row lacks its participant ID, or if a participant x frequency bin
# is duplicated (two recordings pooled under one ID).
.eyes_closed_psd <- function() {
  psd <- readr::read_csv(paper2_results("_resting_state_psd.csv"),
                         show_col_types = FALSE, progress = FALSE) %>%
    filter(condition == "eyes_closed", is.finite(power), power > 0)
  if (!nrow(psd)) stop("[gamma-att] no eyes-closed spectra in _resting_state_psd.csv")
  if (anyNA(psd$participant_lab_ID))
    stop("[gamma-att] eyes-closed spectra with a missing participant_lab_ID")
  dup <- duplicated(psd[c("participant_lab_ID", "freq_hz")])
  if (any(dup))
    stop("[gamma-att] more than one eyes-closed spectrum for participant(s) ",
         paste(sort(unique(psd$participant_lab_ID[dup])), collapse = ", "))
  psd
}

# Takes no arguments. Reads the eyes-closed rows of results/_resting_state_psd.csv, fits the
# two backgrounds per participant and writes results/_gamma_attenuation<tag>.csv with the
# six columns listed in the header (<tag> from les_ap_range_tag()), then records its
# low-pass and fit-range settings in results/_rseeg_settings<tag>.csv
# (.les_gamma_settings_rows()). Returns the table invisibly. Stops if the spectra carry a
# missing participant ID, a duplicated participant x frequency bin (two recordings pooled
# under one ID), or a band that is not covered in full, since each would silently change
# the band sums.
extract_gamma_attenuation <- function() {
  fit_range <- LES_AP_SETTINGS$fit_range
  psd <- .eyes_closed_psd()
  band_bins <- psd %>%
    filter(freq_hz >= LES_GAMMA_BAND[1], freq_hz <= LES_GAMMA_BAND[2]) %>%
    count(participant_lab_ID)
  n_band <- max(band_bins$n)
  short <- setdiff(unique(psd$participant_lab_ID),
                   band_bins$participant_lab_ID[band_bins$n == n_band])
  if (length(short))
    stop("[gamma-att] incomplete ", paste(LES_GAMMA_BAND, collapse = "-"),
         " Hz band for participant(s) ", paste(sort(short), collapse = ", "))

  # The passband ends at the last whole bin the filter passes at LES_PASSBAND_MIN_T or more.
  bins <- sort(unique(psd$freq_hz))
  passband <- .les_passband_hz(bins, fit_range)

  rows <- psd %>%
    group_by(participant_lab_ID) %>%
    group_modify(~ {
      f <- .x$freq_hz
      Tf <- .lowpass_power(f)
      bg   <- .fit_background(f, log10(.x$power / Tf), fit_range)  # filter-corrected
      bg_p <- .fit_background(f, log10(.x$power), passband)         # passband only
      inb  <- f >= LES_GAMMA_BAND[1] & f <= LES_GAMMA_BAND[2]
      transmitted <- function(p) sum(Tf[inb] * 10^(p[1] - p[3] * log10(f[inb])))
      tibble(
        background_offset   = bg[1],
        background_exponent = bg[3],
        retained_fraction   = .retained_fraction(bg[3]),
        observed_over_transmitted          = sum(.x$power[inb]) / transmitted(bg),
        observed_over_transmitted_passband = sum(.x$power[inb]) / transmitted(bg_p)
      )
    }) %>%
    ungroup()

  f <- paper2_results(sprintf("_gamma_attenuation%s.csv", les_ap_range_tag()))
  les_assert_readonly_data(f)
  readr::write_csv(rows, f)
  qs <- function(x) sprintf("median %.3f (IQR %.3f-%.3f)", stats::median(x),
                            stats::quantile(x, 0.25), stats::quantile(x, 0.75))
  message(sprintf(paste0(
    "[gamma-att] wrote %s: %d participants | background fit %g-%g Hz on the ",
    "filter-corrected spectrum; passband fit %g-%g Hz\n",
    "  retained fraction %s\n  observed / transmitted %s\n",
    "  observed / transmitted (passband background) %s"),
    basename(f), nrow(rows), fit_range[1], fit_range[2], passband[1], passband[2],
    qs(rows$retained_fraction), qs(rows$observed_over_transmitted),
    qs(rows$observed_over_transmitted_passband)))
  les_p2_record_rseeg_settings(.les_gamma_settings_rows(passband, fit_range),
                               les_ap_range_tag(), "[gamma-att]")
  invisible(rows)
}

# How far the low-pass conditions 07's decomposition (supplement S4). 07 decomposes each
# filtered spectrum as it was recorded, so the upper part of its 2-40 Hz fit range lies in
# the roll-off. Here 07's own decomposition, specparam_decompose() with LES_AP_SETTINGS, is
# run on each eyes-closed spectrum twice: as recorded, which reproduces
# 07_aperiodic_features.csv, and with T(f) divided out. The second is not a better
# estimate to substitute; it bounds how much of each participant's parameters, and of
# their ordering across participants, the filter accounts for.
# Takes no arguments. Writes results/_aperiodic_filter_sensitivity<tag>.csv, one row per
# participant: participant_lab_ID, then aperiodic_exponent, aperiodic_offset, alpha_adj,
# n_peaks, theta_peak and beta_peak (whether a theta or beta peak was fitted), each with
# the suffix _recorded or _corrected. Returns the table invisibly.
extract_filter_sensitivity <- function() {
  psd <- .eyes_closed_psd()
  .one <- function(f, p) {
    dec <- specparam_decompose(f, p, LES_AP_SETTINGS)
    if (is.null(dec)) return(rep(NA_real_, 6))
    ft <- dec$features
    c(ft$aperiodic_exponent, ft$aperiodic_offset, ft$alpha_adj, ft$n_peaks,
      ft$theta_adj > 0, ft$beta_adj > 0)
  }
  cols <- c("aperiodic_exponent", "aperiodic_offset", "alpha_adj", "n_peaks",
            "theta_peak", "beta_peak")
  rows <- psd %>%
    arrange(participant_lab_ID, freq_hz) %>%
    group_by(participant_lab_ID) %>%
    group_modify(~ {
      rec <- .one(.x$freq_hz, .x$power)
      cor <- .one(.x$freq_hz, .x$power / .lowpass_power(.x$freq_hz))
      tibble::as_tibble(as.list(stats::setNames(c(rec, cor),
                                                c(paste0(cols, "_recorded"),
                                                  paste0(cols, "_corrected")))))
    }) %>%
    ungroup() %>%
    mutate(across(c(starts_with("n_peaks_")), as.integer),
           across(c(starts_with("theta_peak_"), starts_with("beta_peak_")), as.logical))

  f <- paper2_results(sprintf("_aperiodic_filter_sensitivity%s.csv", les_ap_range_tag()))
  les_assert_readonly_data(f)
  readr::write_csv(rows, f)
  message(sprintf(paste0("[gamma-att] wrote %s: %d participants | exponent r = %.3f between ",
                         "the recorded and filter-corrected decompositions; peak count ",
                         "changed for %d"),
                  basename(f), nrow(rows),
                  stats::cor(rows$aperiodic_exponent_recorded, rows$aperiodic_exponent_corrected,
                             use = "complete.obs"),
                  sum(rows$n_peaks_recorded != rows$n_peaks_corrected, na.rm = TRUE)))
  invisible(rows)
}

if (sys.nframe() == 0L) {
  extract_gamma_attenuation()
  extract_filter_sensitivity()
}
