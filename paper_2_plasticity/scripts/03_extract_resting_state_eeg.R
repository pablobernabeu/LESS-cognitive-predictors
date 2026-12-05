# =============================================================================
# paper_2_plasticity/scripts/03_extract_resting_state_eeg.R
# Phase 3a -- Resting-state EEG band power + IAF for Paper 2  [HPC]
# =============================================================================
#
# DATA (established 2026-06-13 by direct reconnaissance of the actual recordings)
# ---------------------------------------------------------------------------
# Resting-state EEG was recorded at SESSION 2 ONLY (there is no Session-6 resting
# recording on ARC or OSF), so it serves as a BASELINE neural predictor of learning
# in Part A; the S2-vs-S6 neural pre/post is not possible and is not attempted.
# The recordings already live in the task-EEG tree, exported per condition:
#   data/raw data/EEG/Session 2/Export/<lab_ID>_RS_eyes_{closed,open}.vhdr (+ .txt)
# These are BrainVision Analyzer ASCII exports (DataFormat=ASCII, DecimalSymbol=",",
# DataOrientation=VECTORIZED, SkipColumns=1 -> a leading per-row channel-label column),
# 32 EEG + 3 accelerometer + FCz channels at 500 Hz. eegUtils' import_raw does NOT
# read ASCII, so we parse them directly in base R (fast via data.table::fread) and
# compute the PSD with a self-contained Welch estimator (validated against the Berger
# effect: posterior alpha is higher eyes-closed than eyes-open). IAF is the peak of the
# posterior PSD over a 7-13 Hz search window, which reaches below the 8 Hz lower edge of
# the alpha band in _config.R; see the note above les_iaf() for the boundary cases and
# the cross-check against the specparam peak frequency.
#
# OUTPUT
#   data_derived/resting_state_eeg.rds: one row per participant x condition with
#   posterior (occipito-parietal) band power (delta/theta/alpha/beta/gamma; bands from
#   _config.R) and the individual alpha frequency (IAF). Consumed by 04 (Part A) as a
#   baseline (S2) predictor -- eyes-closed by convention, alpha being suppressed
#   eyes-open. (Part B rs-EEG pre/post auto-skips: only one neural session exists.)
#   results/_rseeg_settings.csv: this script's rows, the electrode set and the Welch
#   settings, which both documents print (.les_rs_settings_rows()).
#
# USAGE (HPC):  Rscript 03_extract_resting_state_eeg.R
# =============================================================================

suppressPackageStartupMessages({
  source(here::here("_shared", "R", "00_paths.R"))
  source(here::here("_shared", "R", "03_data_manifest.R"))
  source(here::here("paper_2_plasticity", "scripts", "_config.R"))
  library(dplyr)
})

# Posterior / occipito-parietal channels: where the resting alpha rhythm and IAF are
# maximal (Klimesch, 1999) -- the ROI for band power + IAF here.
LES_RS_POSTERIOR <- c("O1", "Oz", "O2", "P3", "Pz", "P4", "P7", "P8")

# -----------------------------------------------------------------------------
# BrainVision header + ASCII data readers (base R; no eegUtils -- ASCII unsupported there)
# -----------------------------------------------------------------------------
# Read the fields of a BrainVision header that the ASCII reader needs.
#   vhdr  character scalar, path to a .vhdr file
# Returns a list: srate (Hz, from SamplingInterval in microseconds), channels (character,
# in header order), orientation, datafile (the data file's name, relative to the header),
# skiplines and skipcols (integer, NA when absent) and decimal (the decimal symbol).
# 07 and 10 call it as well.
.parse_vhdr <- function(vhdr) {
  L <- readLines(vhdr, warn = FALSE)
  g <- function(key) {
    v <- grep(paste0("^", key, "="), L, value = TRUE)
    if (length(v)) sub(paste0("^", key, "="), "", v[1]) else NA_character_
  }
  # [Channel Infos] and [Coordinates] both match "Ch<n>=", so the coordinate lines
  # (Ch1=1,-90,-72) are dropped afterwards.
  ch <- grep("^Ch[0-9]+=", L, value = TRUE)
  ch <- ch[!grepl("^Ch[0-9]+=[0-9-]", ch)]
  list(srate       = 1e6 / as.numeric(g("SamplingInterval")),
       channels    = sub("^Ch[0-9]+=([^,]*),.*", "\\1", ch),
       orientation = g("DataOrientation"),
       datafile    = g("DataFile"),
       skiplines   = suppressWarnings(as.integer(g("SkipLines"))),
       skipcols    = suppressWarnings(as.integer(g("SkipColumns"))),
       decimal     = g("DecimalSymbol"))
}

# Returns a time x channel numeric matrix with channel names as column names.
# Uses data.table::fread when available (fast); otherwise falls back to a base-R
# reader so the pipeline runs on a minimal install (e.g. a dev box without
# data.table). Both branches yield the identical time x channel matrix.
#   vhdr  character scalar, path to a .vhdr file
#   h     its parsed header (.parse_vhdr())
# The values are in the units of the export, microvolts for these recordings. Stops when
# the data file named in the header is absent. 07 and 10 call it as well.
.read_bv_ascii <- function(vhdr, h = .parse_vhdr(vhdr)) {
  txt <- file.path(dirname(vhdr), h$datafile)
  if (!file.exists(txt)) stop("data file not found: ", txt)
  skipc <- ifelse(is.na(h$skipcols), 0L, h$skipcols)   # leading column(s) = channel labels
  skipl <- ifelse(is.na(h$skiplines), 0L, h$skiplines)
  dec   <- ifelse(is.na(h$decimal), ".", h$decimal)

  if (requireNamespace("data.table", quietly = TRUE)) {
    dt <- data.table::fread(txt, header = FALSE, showProgress = FALSE,
                            skip = skipl, dec = dec)
    labels <- if (skipc >= 1) as.character(dt[[1]]) else h$channels
    mat <- as.matrix(dt[, (skipc + 1L):ncol(dt), with = FALSE])
    storage.mode(mat) <- "numeric"
  } else {
    # base-R fallback (no data.table)
    lines <- readLines(txt, warn = FALSE)
    if (skipl > 0) lines <- lines[-seq_len(skipl)]
    lines <- lines[nzchar(trimws(lines))]
    parts <- strsplit(trimws(lines), "[[:space:]]+")
    labels <- if (skipc >= 1) vapply(parts, `[`, character(1), 1L) else h$channels
    nums   <- if (skipc >= 1) lapply(parts, `[`, -seq_len(skipc)) else parts
    if (identical(dec, ",")) nums <- lapply(nums, function(v) gsub(",", ".", v, fixed = TRUE))
    ncols <- max(lengths(nums))
    mat <- matrix(NA_real_, nrow = length(nums), ncol = ncols)
    for (i in seq_along(nums)) {
      v <- suppressWarnings(as.numeric(nums[[i]]))
      mat[i, seq_along(v)] <- v
    }
  }
  if (grepl("VECTORIZED", h$orientation, ignore.case = TRUE)) {
    # rows = channels -> time x channel
    rownames(mat) <- labels[seq_len(nrow(mat))]; mat <- t(mat)
  } else {
    # MULTIPLEXED: rows already = time
    colnames(mat) <- labels[seq_len(ncol(mat))]
  }
  mat
}

# -----------------------------------------------------------------------------
# Welch PSD (Hann window, 50% overlap, per-segment mean removal) + reductions
# -----------------------------------------------------------------------------
# One-sided Welch power spectral density of one channel.
#   x        numeric vector, the channel's samples in microvolts. Non-finite samples are
#            dropped before segmentation, so the segments splice across any gap.
#   fs       numeric scalar, the sampling rate in Hz
#   seconds  segment length in seconds (default 2). Each segment has its mean removed and
#            a Hann window applied, and segments overlap by half.
# Returns list(freqs, power): freqs in Hz on a grid of fs / round(seconds * fs), which is
# 0.5 Hz for these 500 Hz recordings, from 0 to fs/2, and power in microvolts squared per
# Hz, the density scaled by the window's mean square and doubled at every frequency
# except 0 and fs/2. Returns NULL when fewer than fs finite samples (one second) remain.
# 07 and 10 call it as well, so a change to the window, overlap or scaling changes the
# aperiodic features and the descriptive spectra too.
welch_psd <- function(x, fs, seconds = 2) {
  x <- x[is.finite(x)]; if (length(x) < fs) return(NULL)
  nper <- min(round(seconds * fs), length(x)); nover <- floor(nper / 2)
  win  <- 0.5 - 0.5 * cos(2 * pi * (0:(nper - 1)) / (nper - 1)); U <- mean(win^2)
  starts <- seq(1, length(x) - nper + 1, by = nper - nover)
  nf <- floor(nper / 2) + 1; acc <- numeric(nf)
  for (s in starts) {
    seg <- x[s:(s + nper - 1)]; seg <- (seg - mean(seg)) * win
    P <- (Mod(fft(seg))^2)[1:nf] / (fs * nper * U); P[2:(nf - 1)] <- 2 * P[2:(nf - 1)]
    acc <- acc + P
  }
  list(freqs = (0:(nf - 1)) * fs / nper, power = acc / length(starts))
}

# Absolute band power: the trapezoidal integral of the PSD over the frequency bins that
# fall in each band's half-open interval [lo, hi). With 0.5 Hz bins the integral therefore
# runs from lo to hi - 0.5 Hz, and the top half-bin of every band, between hi - 0.5 Hz and
# hi, belongs to no band. Integrating over the closed [lo, hi] instead would close those
# gaps; on the reported eyes-closed spectra it raises theta power by a median 19% and delta
# by 10%, through the rising alpha flank and the steep low end, but correlates above .997
# with the current values in every band, so the half-open rule is kept and documented.
#   freqs, power  as returned by welch_psd()
#   bands         named list of c(lo, hi) in Hz (default LES_P2_EEG_BANDS)
# Returns a named numeric vector of absolute band power in microvolts squared, NA for a
# band with fewer than two bins. 07 and 10 call it as well.
les_band_power <- function(freqs, power, bands = LES_P2_EEG_BANDS) {
  vapply(bands, function(b) {
    sel <- which(freqs >= b[[1]] & freqs < b[[2]])
    if (length(sel) < 2) return(NA_real_)
    sum(diff(freqs[sel]) * (utils::head(power[sel], -1) + utils::tail(power[sel], -1)) / 2)
  }, numeric(1))
}

# Individual alpha frequency = frequency of peak power within the alpha search range.
#
# WHY THE PLAIN ARGMAX IS KEPT. A concern was raised that this returns the lowest bin
# (7 Hz) for any spectrum that merely decays across the range, floor-pinning participants
# with no resolvable alpha peak at the extreme of the predictor range as high-leverage
# points. Three eyes-closed recordings (participants 12, 23 and 41) do sit at exactly
# 7 Hz, so the concern is not hypothetical. An alternative estimator requiring an interior
# local maximum was implemented and tested against the specparam peak frequency from
# script 07, which locates the alpha peak AFTER removing the aperiodic 1/f background and
# is therefore the appropriate external reference. It performed worse:
#
#   agreement with specparam_iaf (eyes-closed, n = 54 with a fitted alpha peak)
#     plain argmax            r = +0.83, mean |diff| = 0.44 Hz, max |diff| = 2.82 Hz
#     interior-local-maximum  r = +0.66, mean |diff| = 0.48 Hz, max |diff| = 4.30 Hz
#
# Decisively, participant 23 -- one of the three pinned at 7 Hz -- has a specparam peak at
# 7.21 Hz. Their alpha peak really is that low; the argmax was right, and the interior-peak
# rule wrongly relocated them to 11.5 Hz. The rule skips genuine peaks lying at or near the
# lower boundary in favour of a smaller high-frequency bump.
#
# The residual issue is narrower than first supposed and is one of MISSINGNESS, not of the
# estimator. specparam fits no peak in the alpha search window for six eyes-closed
# recordings (participants 12, 20, 28, 41, 51 and 65; specparam_iaf is NA for them in
# results/07_aperiodic_features.csv). For four of them the argmax lands on an interior
# value (10.5-11 Hz), within the bulk of the distribution. For 12 and 41 it is pinned at
# the 7 Hz floor, so their value is both unsupported by a fitted peak and at the extreme of
# the predictor range, where it carries the most leverage. IAF-based claims should
# therefore be checked for sensitivity to excluding those two rather than silently resting
# on an imputed boundary value, which is what the IAF-resolved refit in
# 04_fit_brms_predictors.R (LES_P2_IAF_RESOLVED=1) does; it derives the same pair from the
# two artefacts before it runs. The resting-state descriptives in 10_extract_descriptives.R
# count a different quantity, the recordings whose argmax lies strictly inside 7-13 Hz,
# which leaves out 23 along with 12 and 41 although 23's low peak is genuine.
# specparam_iaf is retained as the independent cross-check; it is deliberately NOT
# substituted here, because the raw-band and aperiodic parameterisations are kept as
# separate arms (04_fit_brms_predictors.R).
#   freqs, power  as returned by welch_psd()
#   rng           c(lo, hi) search window in Hz, inclusive (default LES_P2_IAF_SEARCH_HZ)
# Returns the frequency in Hz of the largest power in the window, the lowest such bin on
# a tie, or NA when no bin falls in the window. 10 calls it as well.
les_iaf <- function(freqs, power, rng = LES_P2_IAF_SEARCH_HZ) {
  sel <- which(freqs >= rng[1] & freqs <= rng[2])
  if (!length(sel)) NA_real_ else freqs[sel][which.max(power[sel])]
}

# Posterior-averaged PSD -> band power + IAF for one recording.
#   vhdr  character scalar, path to one resting-state .vhdr
# Returns a named list of the LES_P2_RS_MEASURES (the band powers in microvolts squared and
# iaf in Hz), from the PSD averaged over the LES_RS_POSTERIOR channels the recording holds
# with at least one second of finite samples. Stops when no such channel is left, so the
# driver records the recording as skipped. When some ROI channels are missing or unusable
# it warns, naming them, because the average then covers a different scalp region from
# the other recordings; under LES_STRICT_INPUTS=1 it stops instead.
.summarise_recording <- function(vhdr) {
  h   <- .parse_vhdr(vhdr)
  sig <- .read_bv_ascii(vhdr, h)
  post <- intersect(LES_RS_POSTERIOR, colnames(sig))
  psds <- lapply(stats::setNames(post, post), function(ch) welch_psd(sig[, ch], h$srate))
  psds <- Filter(Negate(is.null), psds)
  if (!length(psds)) stop("no usable posterior channel")
  lost <- setdiff(LES_RS_POSTERIOR, names(psds))
  if (length(lost)) {
    msg <- sprintf("[rs-eeg] %s: ROI average over %d of %d channels (missing or unusable: %s)",
                   basename(vhdr), length(psds), length(LES_RS_POSTERIOR),
                   paste(lost, collapse = ", "))
    if (identical(Sys.getenv("LES_STRICT_INPUTS"), "1")) stop(msg, call. = FALSE)
    warning(msg, call. = FALSE)
  }
  freqs <- psds[[1]]$freqs
  pw <- rowMeans(matrix(unlist(lapply(psds, `[[`, "power")), ncol = length(psds)))
  bp <- les_band_power(freqs, pw)
  c(as.list(bp), iaf = les_iaf(freqs, pw))
}

# Stop unless a table of per-recording rows has one row per participant, session and
# condition, each with a lab ID. The recordings are listed recursively and the ID parsed
# from the file name, so a re-export copied into a subfolder, or a file named outside the
# <lab_ID>_RS_eyes_<condition> pattern, would otherwise add a second or an unattributed
# row with no error, which 04 would average into the participant's predictor.
#   tbl    data.frame with participant_lab_ID, session and condition
#   label  character scalar prefixed to the message
# Returns invisible NULL. 07 calls it as well.
.les_rs_assert_one_per_recording <- function(tbl, label) {
  if (anyNA(tbl$participant_lab_ID)) {
    stop(label, " a recording's file name gave no lab ID", call. = FALSE)
  }
  key <- tbl[c("participant_lab_ID", "session", "condition")]
  dup <- duplicated(key)
  if (any(dup)) {
    stop(label, " more than one recording for: ",
         paste(unique(sprintf("%s (S%s, %s)", key$participant_lab_ID[dup], key$session[dup],
                              key$condition[dup])), collapse = "; "),
         call. = FALSE)
  }
  invisible(NULL)
}

# This script's rows of results/_rseeg_settings.csv (les_p2_rseeg_rows() in _config.R),
# read from the objects the reduction uses, so that the record cannot drift from the code:
# the electrode set, welch_psd()'s default segment length (every caller relies on it), and
# the window, overlap and per-segment mean removal, recognised as the statements of
# welch_psd() that implement them. Any change to one of those statements stops the builder
# with a request to update it, so a setting is never recorded under its old value.
#   fun  the Welch estimator (default welch_psd)
#   roi  the channels averaged (default LES_RS_POSTERIOR)
# Returns the data.frame of five rows.
.les_rs_settings_rows <- function(fun = welch_psd, roi = LES_RS_POSTERIOR) {
  code <- trimws(deparse(body(fun), width.cutoff = 500L))
  rule <- c(
    welch_window  = "win <- 0.5 - 0.5 * cos(2 * pi * (0:(nper - 1))/(nper - 1))",  # Hann
    welch_overlap = "nover <- floor(nper/2)",                                         # 50%
    welch_detrend = "seg <- (seg - mean(seg)) * win")                                 # mean
  if (length(miss <- names(rule)[!rule %in% code])) {
    stop("[rs-eeg] welch_psd() no longer contains the statement behind ",
         paste(miss, collapse = ", "), ". Update .les_rs_settings_rows() to match.",
         call. = FALSE)
  }
  les_p2_rseeg_rows(
    "03_extract_resting_state_eeg.R",
    list(roi_channels = roi, welch_window = "hann",
         welch_segment_s = eval(formals(fun)$seconds, environment(fun)),
         welch_overlap = 50, welch_detrend = "mean"),
    c(roi_channels = "", welch_window = "", welch_segment_s = "s", welch_overlap = "%",
      welch_detrend = ""))
}

# -----------------------------------------------------------------------------
# Driver: every Session-2 resting recording -> band power + IAF table.
# -----------------------------------------------------------------------------
# Takes no arguments. Lists every <lab_ID>_RS_eyes_{open,closed}.vhdr under
# resting_state_eeg_path(), recursively, and summarises those of the sessions in
# LES_P2_NEURAL_SESSIONS (in practice Session 2). Writes
# paper2_derived("resting_state_eeg.rds"), one row per participant x session x condition
# with participant_lab_ID, session, condition and the LES_P2_RS_MEASURES, then records its
# Welch and electrode settings in paper2_results("_rseeg_settings.csv")
# (.les_rs_settings_rows()), and returns the table invisibly. Stops when the table would
# hold an unattributed or duplicated recording.
# LES_STRICT_INPUTS=1 also stops it when no recording is found, when any recording cannot
# be summarised, or when a recording lacks an ROI channel; by default those are reported
# (a message when nothing is found, a warning naming the others) and the run continues
# with what it has, writing nothing when nothing is found.
extract_resting_state_eeg <- function() {
  strict <- identical(Sys.getenv("LES_STRICT_INPUTS"), "1")
  root  <- resting_state_eeg_path()
  vhdrs <- list.files(root, pattern = "_RS_eyes_(open|closed)\\.vhdr$",
                      recursive = TRUE, full.names = TRUE, ignore.case = TRUE)
  if (!length(vhdrs)) {
    msg <- paste0("[rs-eeg] no resting-state .vhdr under ", root)
    if (strict) stop(msg, call. = FALSE)
    message(msg)
    return(invisible(NULL))
  }
  message(sprintf("[rs-eeg] %d resting-state recordings found", length(vhdrs)))

  rows <- list(); skipped <- character(0)
  for (vhdr in vhdrs) {
    sess <- suppressWarnings(as.integer(sub(".*/Session[ _]?([0-9]+)/.*", "\\1", vhdr)))
    # S2 (and S6 if it ever exists)
    if (is.na(sess) || !(sess %in% LES_P2_NEURAL_SESSIONS)) next
    pid  <- suppressWarnings(as.integer(sub("^([0-9]+)_RS.*", "\\1", basename(vhdr))))
    cond <- if (grepl("eyes_open", vhdr, ignore.case = TRUE)) "eyes_open" else "eyes_closed"
    s <- tryCatch(.summarise_recording(vhdr), error = function(e) {
      message("  skip ", basename(vhdr), ": ", conditionMessage(e)); NULL
    })
    if (is.null(s)) { skipped <- c(skipped, basename(vhdr)); next }
    # The columns follow LES_P2_RS_MEASURES, so a band added to or renamed in the config
    # cannot silently drop out of the table 04 reads.
    stopifnot(all(LES_P2_RS_MEASURES %in% names(s)))
    rows[[length(rows) + 1]] <- tibble::tibble(
      participant_lab_ID = pid, session = sess, condition = cond,
      !!!s[LES_P2_RS_MEASURES])
  }
  if (length(skipped)) {
    msg <- sprintf("[rs-eeg] %d recording(s) could not be summarised and are left out: %s",
                   length(skipped), paste(skipped, collapse = ", "))
    if (strict) stop(msg, call. = FALSE)
    warning(msg, call. = FALSE)
  }
  out_tbl <- dplyr::bind_rows(rows)
  .les_rs_assert_one_per_recording(out_tbl, "[rs-eeg]")
  out <- paper2_derived("resting_state_eeg.rds")
  les_assert_readonly_data(out)
  saveRDS(out_tbl, out)
  message(sprintf("[rs-eeg] wrote %s (%d recordings x %d participants x conditions %s)",
                  out, nrow(out_tbl), dplyr::n_distinct(out_tbl$participant_lab_ID),
                  paste(sort(unique(out_tbl$condition)), collapse = "/")))
  les_p2_record_rseeg_settings(.les_rs_settings_rows(), label = "[rs-eeg]")
  invisible(out_tbl)
}

# =============================================================================
# Entry point
# =============================================================================
# Runs extract_resting_state_eeg(). Sourcing the file (as 07 and 10 do) defines the
# functions above and runs nothing.
.run <- function() { extract_resting_state_eeg(); message("[rs-eeg] done.") }
if (sys.nframe() == 0L) .run()
