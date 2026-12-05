# =============================================================================
# paper_2_plasticity/scripts/tests/test_rseeg_settings.R
# -----------------------------------------------------------------------------
# Checks the record of the resting-state spectral settings, results/_rseeg_settings.csv
# (ISSUES.md R2-08), which steps 03, 07 and 12 write and both documents print:
#   1. The writer in scripts/_config.R, on a temporary results folder: the rows a script
#      builds, a rerun of one script replacing only its own rows, the tagged copy, the
#      lock, a malformed record, and a failed build that only warns.
#   2. The row builders of 03, 07 and 12, evaluated from their code: the values they
#      record, a changed Welch statement or an undocumented specparam setting stopping the
#      builder, and the passband on synthetic frequency grids.
#   3. The steps themselves, run as separate processes on synthetic recordings and spectra
#      into a temporary store: each adds its rows and keeps the others', a sensitivity run
#      writes a tagged copy, 12's outputs are unchanged from HEAD's, and the cluster job's
#      R code writes the same record as the three steps.
#   4. The manuscript helpers in manuscript_setup.R: rss() prints the current text while
#      the record is absent and the record's values once it exists, and
#      rseeg_settings_guard() is silent while the text, the scripts and the record agree and
#      marks each kind of disagreement.
# Only the named definitions are evaluated from each file, and every input is synthetic.
# Everything is written under tempdir() (or LES_TEST_TMP). HEAD's script 12 is read with `git show`; that
# comparison is skipped when git cannot reach the repository's history.
#
# Run from the project root:
#   Rscript --vanilla paper_2_plasticity/scripts/tests/test_rseeg_settings.R
# =============================================================================

suppressPackageStartupMessages({
  library(here)
  # paper2_results() and les_assert_readonly_data(), which the writer calls.
  source(here::here("_shared", "R", "00_paths.R"))
  source(here::here("_shared", "R", "03_data_manifest.R"))
})
root_dir <- here::here()
# LES_TEST_TMP keeps the synthetic inputs, the stores and the logs after the run.
tmp <- Sys.getenv("LES_TEST_TMP", unset = file.path(tempdir(), "p2_rseeg_settings_test"))
unlink(tmp, recursive = TRUE)
dir.create(tmp, recursive = TRUE)

ok <- function(cond, msg) {
  if (!isTRUE(cond)) stop("FAIL: ", msg, call. = FALSE)
  cat("PASS:", msg, "\n")
}
err_of <- function(expr) tryCatch({ force(expr); "" }, error = function(e) conditionMessage(e))
has <- function(x, pattern) grepl(pattern, x, fixed = TRUE)
md5 <- function(f) unname(tools::md5sum(f))

# Evaluate the named top-level assignments of an R file in `env`, in file order, and stop
# unless every name was found.
defs <- function(file, names, env = globalenv()) {
  got <- character()
  for (e in parse(file, keep.source = FALSE)) {
    if (is.call(e) && identical(e[[1]], as.name("<-")) && is.name(e[[2]]) &&
        as.character(e[[2]]) %in% names) {
      eval(e, env)
      got <- c(got, as.character(e[[2]]))
    }
  }
  if (length(miss <- setdiff(names, got))) stop(basename(file), " lacks ", toString(miss))
  invisible(env)
}
scripts_dir <- here::here("paper_2_plasticity", "scripts")
script <- function(f) file.path(scripts_dir, f)
S03 <- "03_extract_resting_state_eeg.R"
S07 <- "07_extract_aperiodic.R"
S12 <- "12_extract_gamma_attenuation.R"

# =============================================================================
# 1. The writer
# =============================================================================
defs(script("_config.R"), c("LES_P2_RSEEG_SETTINGS_COLS", "les_p2_rseeg_rows",
                            "les_p2_write_rseeg_settings", "les_p2_record_rseeg_settings"))

r_a <- les_p2_rseeg_rows("03_a.R", list(chans = c("O1", "Oz"), seg = 2, overlap = 50),
                         c(chans = "", seg = "s", overlap = "%"))
ok(identical(names(r_a), LES_P2_RSEEG_SETTINGS_COLS) && nrow(r_a) == 3 &&
     identical(r_a$value, c("O1;Oz", "2", "50")) && identical(r_a$unit, c("", "s", "%")) &&
     all(r_a$script == "03_a.R"),
   "a script's rows: one per setting, several values joined with ';', units kept")
r_b <- les_p2_rseeg_rows("07_b.R", list(range = c(2, 40), height = 0.05, cut = 37.15442479235262,
                                        mode = "fixed", n = 6L),
                         c(range = "Hz", height = "log10 power", cut = "Hz", mode = "", n = ""))
ok(identical(r_b$value, c("2;40", "0.05", "37.1544247923526", "fixed", "6")),
   "numbers are written with 15 significant digits and no padding")
ok(abs(as.numeric(r_b$value[3]) - 37.15442479235262) < 1e-12,
   "a written number reads back as the number used")
ok(has(err_of(les_p2_rseeg_rows("x.R", list(a = 1, b = 2), c(a = ""))), "no unit for b"),
   "a setting without a unit stops the builder")
ok(has(err_of(les_p2_rseeg_rows("x.R", list(a = NA_real_), c(a = ""))), "empty or not finite") &&
     has(err_of(les_p2_rseeg_rows("x.R", list(a = numeric()), c(a = ""))), "empty or not finite") &&
     has(err_of(les_p2_rseeg_rows("x.R", list(a = Inf), c(a = ""))), "empty or not finite"),
   "an empty, missing or infinite setting stops the builder")
ok(nzchar(err_of(les_p2_rseeg_rows("x.R", list(1), c(a = "")))) &&
     nzchar(err_of(les_p2_rseeg_rows("x.R", list(a = 1, a = 2), c(a = "")))),
   "unnamed or duplicated settings stop the builder")

res <- file.path(tmp, "results")
dir.create(res)
rec <- file.path(res, "_rseeg_settings.csv")
read_rec <- function(f = rec) utils::read.csv(f, colClasses = "character", na.strings = character())
r_c <- les_p2_rseeg_rows("12_c.R", list(lp = 30), c(lp = "Hz"))
invisible(les_p2_write_rseeg_settings(r_b, path = rec))
ok(file.exists(rec) && identical(read_rec(), r_b), "the first script's rows start the record")
invisible(les_p2_write_rseeg_settings(r_c, path = rec))
invisible(les_p2_write_rseeg_settings(r_a, path = rec))
got <- read_rec()
same_rows <- function(x, y) identical(unname(as.list(x)), unname(as.list(y)))
ok(identical(got$script, c(rep("03_a.R", 3), rep("07_b.R", 5), "12_c.R")) &&
     same_rows(got[got$script == "07_b.R", ], r_b),
   "each script adds its rows, ordered by script, keeping the others'")
r_a2 <- les_p2_rseeg_rows("03_a.R", list(chans = "O1", seg = 4), c(chans = "", seg = "s"))
before_others <- got[got$script != "03_a.R", ]
invisible(les_p2_write_rseeg_settings(r_a2, path = rec))
got <- read_rec()
ok(identical(got$value[got$script == "03_a.R"], c("O1", "4")) &&
     !"overlap" %in% got$setting &&
     same_rows(got[got$script != "03_a.R", ], before_others),
   "a rerun of one script replaces all its earlier rows and only those")
m_untagged <- md5(rec)
invisible(les_p2_write_rseeg_settings(r_c, tag = "_knee", path = file.path(res, "_rseeg_settings_knee.csv")))
ok(identical(md5(rec), m_untagged) && file.exists(file.path(res, "_rseeg_settings_knee.csv")),
   "a tagged write goes to its own copy and leaves the record alone")
ok(!dir.exists(paste0(rec, ".lock")) && !length(list.files(res, pattern = "^\\.rseeg_settings_")),
   "the lock folder and the temporary file are gone after a write")
dir.create(paste0(rec, ".lock"))
t0 <- Sys.time()
e <- err_of(les_p2_write_rseeg_settings(r_a, path = rec, wait = 1))
ok(has(e, "has been held") && identical(md5(rec), m_untagged) &&
     as.numeric(difftime(Sys.time(), t0, units = "secs")) >= 1,
   "a held lock makes the writer wait, then stop with the record unchanged")
unlink(paste0(rec, ".lock"), recursive = TRUE)
bad <- file.path(res, "_rseeg_settings_bad.csv")
utils::write.csv(data.frame(a = 1, b = 2), bad, row.names = FALSE)
m_bad <- md5(bad)
ok(has(err_of(les_p2_write_rseeg_settings(r_a, path = bad)), "does not have the columns") &&
     identical(md5(bad), m_bad) && !dir.exists(paste0(bad, ".lock")),
   "a file without the record's columns is left as it was, and the lock is released")
ok(has(err_of(les_p2_write_rseeg_settings(rbind(r_a, r_c), path = rec)), "for one script") &&
     has(err_of(les_p2_write_rseeg_settings(r_a[0, ], path = rec)), "for one script"),
   "rows of two scripts, or none, are refused")
w <- NULL
val <- withCallingHandlers(
  les_p2_record_rseeg_settings(stop("builder broke"), label = "[x]"),
  warning = function(cond) { w <<- conditionMessage(cond); invokeRestart("muffleWarning") })
ok(is.null(val) && has(w, "[x] the settings record was not written: builder broke") &&
     identical(md5(rec), m_untagged),
   "a failed build is a warning, and nothing is written")
ok(has(err_of(les_p2_write_rseeg_settings(r_a, path = file.path(data_path(), "x.csv"))),
       "read-only data"),
   "the record cannot be written inside the read-only data tree")

# =============================================================================
# 2. The row builders, from the scripts' code
# =============================================================================
env <- new.env(parent = globalenv())
defs(script(S03), c("LES_RS_POSTERIOR", "welch_psd", ".les_rs_settings_rows"), env)
rows03 <- env$.les_rs_settings_rows()
ok(identical(rows03$setting, c("roi_channels", "welch_window", "welch_segment_s",
                               "welch_overlap", "welch_detrend")) &&
     identical(rows03$value, c("O1;Oz;O2;P3;Pz;P4;P7;P8", "hann", "2", "50", "mean")) &&
     identical(rows03$unit, c("", "", "s", "%", "")) && all(rows03$script == S03),
   "03 records the eight channels and the Welch settings (Hann, 2 s, 50%, mean removal)")
w2 <- env$welch_psd
formals(w2)$seconds <- 4
ok(env$.les_rs_settings_rows(fun = w2)$value[3] == "4",
   "03 reads the segment length from welch_psd()'s default")
mutate_body <- function(from, to) {
  f <- env$welch_psd
  body(f) <- str2lang(sub(from, to, paste(deparse(body(f), width.cutoff = 500L), collapse = "\n"),
                          fixed = TRUE))
  f
}
e_ov <- err_of(env$.les_rs_settings_rows(fun = mutate_body("floor(nper/2)", "floor(nper/4)")))
e_win <- err_of(env$.les_rs_settings_rows(fun = mutate_body("0.5 - 0.5 * cos", "0.54 - 0.46 * cos")))
e_det <- err_of(env$.les_rs_settings_rows(fun = mutate_body("(seg - mean(seg)) * win", "seg * win")))
ok(has(e_ov, "welch_overlap") && has(e_win, "welch_window") && has(e_det, "welch_detrend"),
   "a changed overlap, window or mean removal in welch_psd() stops 03's builder")

env07 <- new.env(parent = globalenv())
env07$Sys.getenv <- function(x = NULL, unset = "", names = NA) unset
defs(script(S07), c(".les_ap_fit_max_hz", "LES_AP_SETTINGS", ".les_ap_settings_rows"), env07)
rows07 <- env07$.les_ap_settings_rows()
ok(identical(rows07$setting, names(env07$LES_AP_SETTINGS)) &&
     identical(rows07$value, c("2;40", "6", "1;12", "0.05", "2", "fixed", "25")) &&
     all(rows07$script == S07),
   "07 records every element of LES_AP_SETTINGS")
s_knee <- env07$LES_AP_SETTINGS; s_knee$aperiodic_mode <- "knee"
ok(env07$.les_ap_settings_rows(s_knee)$value[6] == "knee",
   "07 records the settings it was run with, the knee mode included")
s_new <- c(env07$LES_AP_SETTINGS, list(new_guard = 1))
ok(has(err_of(env07$.les_ap_settings_rows(s_new)), "no unit for new_guard"),
   "a setting added to LES_AP_SETTINGS without a unit stops 07's builder")

env12 <- new.env(parent = env07)
defs(script(S12), c("LES_LOWPASS_HZ", "LES_LOWPASS_ORD", "LES_RS_SRATE_HZ", "LES_PASSBAND_MIN_T",
                    ".lp_single_pass_hz", ".lowpass_power", ".les_passband_hz",
                    ".les_gamma_settings_rows"), env12)
# The passband rule as 12 wrote it inline before it became .les_passband_hz().
old_passband <- function(bins, fit_range) {
  c(fit_range[1], max(bins[bins <= fit_range[2] &
                             env12$.lowpass_power(bins) >= env12$LES_PASSBAND_MIN_T]))
}
grids <- list(seq(1, 45, by = 0.5), seq(0, 250, by = 0.5), seq(1, 45, by = 0.25),
              seq(1, 45, by = 1 / 3))
same_pb <- vapply(grids, function(g) {
  all(vapply(list(c(2, 40), c(2, 30), c(2, 15)), function(fr)
    identical(env12$.les_passband_hz(g, fr), old_passband(g, fr)), logical(1)))
}, logical(1))
ok(all(same_pb), "12's passband function gives what the inline rule gave, on four grids and three ranges")
ok(identical(env12$.les_passband_hz(seq(1, 45, by = 0.5), c(2, 40)), c(2, 18)),
   "on the 0.5 Hz grid the passband is 2-18 Hz")
rows12 <- env12$.les_gamma_settings_rows(c(2, 18), c(2, 40))
ok(identical(rows12$setting, c("lowpass_hz", "lowpass_order", "lowpass_pass_order",
                               "lowpass_single_pass_hz", "srate_hz", "passband_min_t",
                               "passband", "background_fit_range")) &&
     identical(rows12$value[-4], c("30", "4", "2", "500", "0.9", "2;18", "2;40")) &&
     abs(as.numeric(rows12$value[4]) - 37.154425) < 1e-5 && all(rows12$script == S12),
   "12 records the low-pass model, the passband and the background fit range")

# =============================================================================
# 3. The steps on synthetic inputs, each in its own process
# =============================================================================
rscript <- file.path(R.home("bin"), "Rscript")
# Run an R file from the project root against a data root and store, with further
# variables in `env_add` set for the call and restored afterwards (system2()'s env argument
# is not honoured on Windows). Returns the exit status, with the output in `log`.
run_r <- function(file, data_root, store, log, args = character(), env_add = character()) {
  vars <- c(LES_DATA_ROOT = data_root, LES_STORE = store, env_add)
  saved <- Sys.getenv(names(vars), unset = NA)
  on.exit(for (v in names(saved)) {
    if (is.na(saved[[v]])) Sys.unsetenv(v) else do.call(Sys.setenv, as.list(saved[v]))
  })
  do.call(Sys.setenv, as.list(vars))
  old <- setwd(root_dir); on.exit(setwd(old), add = TRUE)
  system2(rscript, c("--vanilla", shQuote(file), args), stdout = log, stderr = log)
}
log_has <- function(log, pattern) any(grepl(pattern, readLines(log, warn = FALSE), fixed = TRUE))

# Synthetic BrainVision ASCII exports: 20 s at 500 Hz, the eight ROI channels and Fz, an
# alpha rhythm stronger with the eyes closed over a random walk and white noise.
make_rs_tree <- function(data_root, pids) {
  exp_dir <- file.path(data_root, "raw data", "EEG", "Session 2", "Export")
  dir.create(exp_dir, recursive = TRUE, showWarnings = FALSE)
  chans <- c("O1", "Oz", "O2", "P3", "Pz", "P4", "P7", "P8", "Fz")
  fs <- 500; n <- fs * 20; t <- seq_len(n) / fs
  for (pid in pids) for (cond in c("eyes_closed", "eyes_open")) {
    base <- paste0(pid, "_RS_", cond)
    writeLines(c("Brain Vision Data Exchange Header File Version 1.0", "[Common Infos]",
                 paste0("DataFile=", base, ".txt"), "DataFormat=ASCII",
                 "DataOrientation=VECTORIZED", paste0("NumberOfChannels=", length(chans)),
                 "SamplingInterval=2000", "[ASCII Infos]", "DecimalSymbol=.", "SkipLines=0",
                 "SkipColumns=1", "[Channel Infos]",
                 sprintf("Ch%d=%s,,1,uV", seq_along(chans), chans)),
               file.path(exp_dir, paste0(base, ".vhdr")))
    amp <- if (cond == "eyes_closed") 6 else 2
    iaf <- 8.5 + (as.integer(pid) %% 5) * 0.5
    lines <- vapply(chans, function(ch) {
      x <- cumsum(stats::rnorm(n)) * 0.05 + stats::rnorm(n, 0, 2) +
        amp * sin(2 * pi * iaf * t + stats::runif(1, 0, 2 * pi))
      x <- x - stats::filter(x, rep(1 / 250, 250), sides = 2, circular = TRUE)
      paste(ch, paste(sprintf("%.4f", x), collapse = " "))
    }, character(1))
    writeLines(lines, file.path(exp_dir, paste0(base, ".txt")))
  }
  data_root
}
# Synthetic spectra in the layout of results/_resting_state_psd.csv: 0.5 Hz bins from 1 to
# 45 Hz, a 1/f background with an alpha peak, attenuated by the low-pass as modelled.
make_psd <- function(pids) {
  f <- seq(1, 45, by = 0.5)
  tf <- env12$.lowpass_power(f)
  do.call(rbind, lapply(pids, function(p) do.call(rbind, lapply(c("eyes_closed", "eyes_open"),
    function(cond) {
      bg <- 10^(1.2 - (1 + 0.1 * p) * log10(f))
      pk <- (if (cond == "eyes_closed") 1.5 else 0.3) * exp(-(f - 10)^2 / 2)
      data.frame(participant_lab_ID = p, condition = cond, freq_hz = f,
                 power = bg * (1 + pk) * tf * exp(stats::rnorm(length(f), 0, 0.05)))
    }))))
}

set.seed(11)
data_root <- make_rs_tree(file.path(tmp, "data"), c("3", "4", "5"))
store <- file.path(tmp, "store")
store_res <- file.path(store, "paper_2_plasticity", "results")
srec <- file.path(store_res, "_rseeg_settings.csv")
lg <- function(name) file.path(tmp, paste0(name, ".log"))

s03 <- run_r(script(S03), data_root, store, lg("03"))
ok(s03 == 0 && file.exists(srec) && identical(read_rec(srec), rows03) &&
     log_has(lg("03"), "[rs-eeg] recorded in _rseeg_settings.csv: roi_channels = O1;Oz;O2;P3;Pz;P4;P7;P8"),
   "03 writes its five rows after its extraction, and logs them")
s07 <- run_r(script(S07), data_root, store, lg("07"))
got <- read_rec(srec)
ok(s07 == 0 && same_rows(got[got$script == S03, ], rows03) &&
     same_rows(got[got$script == S07, ], rows07) &&
     nrow(got) == 12,
   "07 adds its seven rows and keeps 03's")
m12 <- md5(srec)
s07k <- run_r(script(S07), data_root, store, lg("07_knee"), args = "knee")
knee <- file.path(store_res, "_rseeg_settings_knee.csv")
ok(s07k == 0 && identical(md5(srec), m12) && file.exists(knee) &&
     identical(read_rec(knee)$value, c("2;40", "6", "1;12", "0.05", "2", "knee", "25")),
   "07 in knee mode writes a tagged copy and leaves the record alone")
s03b <- run_r(script(S03), data_root, store, lg("03_rerun"))
ok(s03b == 0 && identical(md5(srec), m12), "a rerun of 03 leaves the record byte-identical")

utils::write.csv(make_psd(c(3L, 4L, 5L)), file.path(store_res, "_resting_state_psd.csv"),
                 row.names = FALSE)
s12 <- run_r(script(S12), data_root, store, lg("12"))
got <- read_rec(srec)
ok(s12 == 0 && nrow(got) == 20 &&
     same_rows(got[got$script == S12, ], rows12) &&
     identical(got$script, c(rep(S03, 5), rep(S07, 7), rep(S12, 8))),
   "12 adds its eight rows, with the passband found on the spectra's grid, and keeps the others'")
m20 <- md5(srec)
s12n <- run_r(script(S12), data_root, store, lg("12_fit30"), env_add = c(LES_AP_FIT_MAX_HZ = "30"))
n30 <- file.path(store_res, "_rseeg_settings_fit30hz.csv")
ok(s12n == 0 && identical(md5(srec), m20) && file.exists(n30) &&
     identical(read_rec(n30)$value[7:8], c("2;18", "2;30")),
   "12 under the narrower fit range writes a tagged copy and leaves the record alone")

# 12's own outputs are unchanged by the passband function and the record call.
head12 <- file.path(tmp, "HEAD_12.R")
txt <- suppressWarnings(system2("git", c("-C", shQuote(root_dir), "show",
                                         paste0("HEAD:paper_2_plasticity/scripts/", S12)),
                                stdout = TRUE, stderr = FALSE))
if (is.null(attr(txt, "status")) && length(txt)) {
  writeLines(txt, head12)
  store_h <- file.path(tmp, "store_head")
  dir.create(file.path(store_h, "paper_2_plasticity", "results"), recursive = TRUE)
  invisible(file.copy(file.path(store_res, "_resting_state_psd.csv"),
                      file.path(store_h, "paper_2_plasticity", "results")))
  sh <- run_r(head12, data_root, store_h, lg("12_head"))
  same <- vapply(c("_gamma_attenuation.csv", "_aperiodic_filter_sensitivity.csv"), function(f)
    identical(md5(file.path(store_res, f)), md5(file.path(store_h, "paper_2_plasticity", "results", f))),
    logical(1))
  ok(sh == 0 && all(same), "12's two tables are byte-identical to HEAD's on the same spectra")
} else {
  cat("SKIP: git cannot read HEAD's script 12\n")
}

# The cluster job's R code, run against the same store with no record, writes the record
# the three steps wrote.
job <- readLines(here::here("paper_2_plasticity", "hpc", "rseeg_settings_record.slurm"))
from <- grep("^Rscript -e '$", job); to <- grep("^' > ", job)
ok(length(from) == 1 && length(to) == 1 && to > from + 1,
   "the job holds one Rscript -e block")
job_r <- file.path(tmp, "job_body.R")
writeLines(job[(from + 1):(to - 1)], job_r)
m_full <- md5(srec)
invisible(file.remove(srec))
sj <- run_r(job_r, data_root, store, lg("job"))
ok(sj == 0 && identical(md5(srec), m_full),
   "the cluster job writes, without extracting, the record the three steps wrote")

# =============================================================================
# 4. The manuscript helpers
# =============================================================================
ms <- here::here("paper_2_plasticity", "manuscript_setup.R")
defs(ms, c(".p2_word", "P2_RSEEG_TYPED", ".rseeg_read_record", ".rseeg_value", ".rseeg_as_num",
           ".rseeg_same", "rss", ".rseeg_parse_scripts", ".P2_RSEEG_DOC",
           "rseeg_settings_guard"))
now <- .rseeg_parse_scripts()
ok(is.data.frame(now) && same_rows(now, read_rec(srec)),
   "the settings parsed from the scripts equal the record the steps write")
Sys.setenv(LES_AP_FIT_MAX_HZ = "30")
now30 <- .rseeg_parse_scripts()
Sys.unsetenv("LES_AP_FIT_MAX_HZ")
ok(identical(now30, now), "the parse reads the reported fit range whatever LES_AP_FIT_MAX_HZ says")

# The text as it stands, call by call, with no record.
.rseeg_record <- .rseeg_read_record(file.path(tmp, "absent.csv"))
calls <- unlist(lapply(c("paper_2_neuroplasticity.qmd", "supplement.qmd"), function(f) {
  x <- readLines(here::here("paper_2_plasticity", f), warn = FALSE, encoding = "UTF-8")
  regmatches(x, gregexpr("`r rss\\([^`]*\\)`", x))
}))
calls <- unique(sub("^`r (.*)`$", "\\1", calls))
expected <- c(
  'rss("lowpass_hz")' = "30", 'rss("roi_channels", "count")' = "eight",
  'rss("peak_threshold", "word")' = "two", 'rss("srate_hz")' = "500",
  'rss("lowpass_order", "ordinal")' = "fourth", 'rss("roi_channels", "list")' =
    "O1, Oz, O2, P3, Pz, P4, P7, P8", 'rss("welch_segment_s")' = "2",
  'rss("welch_window", "label")' = "Hann", 'rss("welch_overlap")' = "50",
  'rss("lowpass_pass_order", "ordinal")' = "second",
  'rss("background_fit_range", "range")' = "2--40", 'rss("passband", "range")' = "2--18",
  'rss("passband_min_t", "pct")' = "90", 'rss("fit_range", "range")' = "2--40",
  'rss("max_n_peaks", "word")' = "six", 'rss("peak_width_limits", "range")' = "1--12",
  'rss("min_peak_height")' = "0.05", 'rss("aperiodic_mode", "mode")' = "fixed (knee-free)",
  'rss("passband", "max")' = "18")
extra <- setdiff(calls, names(expected))
ok(setequal(calls, names(expected)),
   sprintf("each of the %d distinct rss() calls in the two documents has an expected text%s",
           length(calls), if (length(extra)) paste0("; unexpected: ", toString(extra)) else ""))
printed <- vapply(names(expected), function(cl) eval(str2lang(cl)), character(1))
ok(identical(unname(printed), unname(expected)),
   "with no record, every call prints the text as it stood")
ok(identical(rseeg_settings_guard("article", now), "") &&
     identical(rseeg_settings_guard("supplement", now), ""),
   "with no record, the guard is silent while the scripts agree with the text")

# A record written by the steps: the same text, and a silent guard.
.rseeg_record <- .rseeg_read_record(srec)
ok(is.data.frame(.rseeg_record$tbl) && is.null(.rseeg_record$problem),
   "the record written by the steps is read")
printed <- vapply(names(expected), function(cl) eval(str2lang(cl)), character(1))
ok(identical(unname(printed), unname(expected)) &&
     identical(rseeg_settings_guard("article", now), "") &&
     identical(rseeg_settings_guard("supplement", now), ""),
   "with the record, every call prints the same text and the guard is silent")

# A record whose settings differ from the text: printed from the record, marked by the guard.
alt <- read_rec(srec)
alt$value[alt$setting == "lowpass_hz"] <- "35"
alt$value[alt$setting == "peak_threshold"] <- "2.5"
alt$value[alt$setting == "roi_channels"] <- "O1;Oz;O2;Pz"
alt$value[alt$setting == "passband"] <- "2;16.5"
alt_f <- file.path(tmp, "alt.csv")
utils::write.csv(alt, alt_f, row.names = FALSE)
.rseeg_record <- .rseeg_read_record(alt_f)
ok(identical(rss("lowpass_hz"), "35") && identical(rss("peak_threshold", "word"), "2.5") &&
     identical(rss("roi_channels", "count"), "four") &&
     identical(rss("roi_channels", "list"), "O1, Oz, O2, Pz") &&
     identical(rss("passband", "range"), "2--16.5") && identical(rss("passband", "max"), "16.5"),
   "a differing record is what the text prints")
g_art <- rseeg_settings_guard("article", now)
g_sup <- rseeg_settings_guard("supplement", now)
ok(startsWith(g_art, " **[Check: ") && endsWith(g_art, ".]**") &&
     has(g_art, "lowpass_hz 35 (typed 30)") && has(g_art, "peak_threshold 2.5 (typed 2)") &&
     has(g_art, "roi_channels O1;Oz;O2;Pz (typed O1;Oz;O2;P3;Pz;P4;P7;P8)") &&
     !has(g_art, "passband 2;16.5"),
   "the article's guard names each of its settings the record contradicts")
ok(has(g_sup, "passband 2;16.5 (typed 2;18)") &&
     has(g_sup, "no longer matches the scripts on roi_channels, peak_threshold, lowpass_hz, passband"),
   "the supplement's guard also names the passband and the record's departures from the scripts")

# A record without 12's rows: the text falls back for them, and the guard says so.
part_f <- file.path(tmp, "part.csv")
utils::write.csv(read_rec(srec)[read_rec(srec)$script != S12, ], part_f, row.names = FALSE)
.rseeg_record <- .rseeg_read_record(part_f)
g <- rseeg_settings_guard("supplement", now)
ok(identical(rss("passband", "range"), "2--18") && identical(rss("lowpass_hz"), "30") &&
     has(g, "passband missing (typed 2;18)") && has(g, "lowpass_hz missing (typed 30)"),
   "a record lacking a script's rows falls back to the text and is marked")

# A record that cannot be read as one row per setting.
mal_f <- file.path(tmp, "malformed.csv")
utils::write.csv(data.frame(setting = "lowpass_hz", value = "35"), mal_f, row.names = FALSE)
.rseeg_record <- .rseeg_read_record(mal_f)
g <- rseeg_settings_guard("article", now)
ok(is.null(.rseeg_record$tbl) && identical(rss("lowpass_hz"), "30") &&
     has(g, "cannot be read as one row per setting"),
   "a malformed record is set aside, the text falls back and the guard names it")

# A record that the scripts have moved on from, on a setting the text does not state.
stale <- read_rec(srec)
stale$value[stale$setting == "max_iter"] <- "30"
stale_f <- file.path(tmp, "stale.csv")
utils::write.csv(stale, stale_f, row.names = FALSE)
.rseeg_record <- .rseeg_read_record(stale_f)
g <- rseeg_settings_guard("supplement", now)
ok(has(g, "no longer matches the scripts on max_iter") && !has(g, "gives max_iter"),
   "a stale record is marked even on a setting the text does not state")

# Scripts changed since the text was written, with no record: caught before the next run.
.rseeg_record <- .rseeg_read_record(file.path(tmp, "absent.csv"))
sd2 <- file.path(tmp, "scripts_changed")
dir.create(sd2)
invisible(file.copy(script(c(S03, S07, S12)), sd2))
edit_file <- function(f, from, to) {
  x <- readLines(file.path(sd2, f))
  stopifnot(sum(grepl(from, x, fixed = TRUE)) == 1)
  writeLines(sub(from, to, x, fixed = TRUE), file.path(sd2, f))
}
edit_file(S07, "peak_threshold   = 2,", "peak_threshold   = 2.5,")
edit_file(S12, "LES_PASSBAND_MIN_T <- 0.9", "LES_PASSBAND_MIN_T <- 0.8")
changed <- .rseeg_parse_scripts(sd2)
g_art <- rseeg_settings_guard("article", changed)
g_sup <- rseeg_settings_guard("supplement", changed)
ok(has(g_art, "the scripts now give peak_threshold 2.5 (typed 2)") &&
     has(g_sup, "passband_min_t 0.8 (typed 0.9)") && has(g_sup, "passband 2;22 (typed 2;18)") &&
     !has(g_art, "passband"),
   "a changed script is marked in the documents that state the setting")
edit_file(S03, "nover <- floor(nper / 2)", "nover <- floor(nper / 4)")
broken <- .rseeg_parse_scripts(sd2)
ok(is.character(broken) && has(broken, "welch_overlap") &&
     has(rseeg_settings_guard("article", broken), "could not be read from their code"),
   "a script whose settings cannot be read is marked")
invisible(file.remove(file.path(sd2, S12)))
ok(has(suppressWarnings(.rseeg_parse_scripts(sd2)), "cannot open"), "a missing script is reported")
writeLines("x <- 1", file.path(sd2, S12))
ok(has(.rseeg_parse_scripts(sd2), "no longer defines LES_LOWPASS_HZ"),
   "a script that no longer defines a setting is reported by name")

cat("\nAll resting-state settings checks passed.\n")
