# =============================================================================
# paper_2_plasticity/scripts/tests/test_extraction_guards.R
# -----------------------------------------------------------------------------
# Checks the guards and records added to Paper 2's stages 01-07 on 3 October 2026, and
# that they leave the reported outputs unchanged:
#   1. On synthetic Gorilla exports, 01 writes a cognitive_indices.rds byte-identical to
#      the one the committed (HEAD) 01 writes, and stops on a duplicated export, on more
#      trials than the design holds and on a Stroop export with no practice markers.
#   2. On synthetic BrainVision recordings, 03 writes a resting_state_eeg.rds and 07 a
#      features CSV and peak table byte-identical to HEAD's, and both stop on a
#      duplicated recording; 03 warns on a missing ROI channel.
#   3. The Part A helpers of 04: the informative priors equal HEAD's for the raw and the
#      aperiodic predictor sets, an unpriored predictor stops, a missing or constant
#      predictor stops, and listwise deletion is recorded.
#   4. The fit record keeps its fit-time fields when a fit is reloaded from its cache.
#   5. 06b refuses to run without LES_FORCE_RECOVER=1, and 07 refuses a malformed
#      LES_AP_FIT_MAX_HZ.
#   6. When the committed results are present, 07's decomposition of
#      results/_resting_state_psd.csv still reproduces results/07_aperiodic_features.csv.
# Everything is written under tempdir(); neither the store nor the data tree is touched.
# HEAD's scripts are read with `git show`, so git must be on the path.
#
# Run from the project root:
#   Rscript --vanilla paper_2_plasticity/scripts/tests/test_extraction_guards.R
# =============================================================================

suppressPackageStartupMessages(library(here))
root_dir <- here::here()
# LES_TEST_TMP keeps the synthetic trees and logs after the run, for debugging.
tmp <- Sys.getenv("LES_TEST_TMP", unset = file.path(tempdir(), "p2_guard_test"))
unlink(tmp, recursive = TRUE)
dir.create(tmp, recursive = TRUE)

ok <- function(cond, msg) {
  if (!isTRUE(cond)) stop("FAIL: ", msg, call. = FALSE)
  cat("PASS:", msg, "\n")
}
rscript <- file.path(R.home("bin"), "Rscript")

# A committed copy of a script, written to tempdir(): HEAD's by default.
head_copy <- function(rel, rev = "HEAD") {
  out <- file.path(tmp, paste0(rev, "_", basename(rel)))
  txt <- suppressWarnings(system2("git", c("-C", shQuote(root_dir), "show", paste0(rev, ":", rel)),
                                  stdout = TRUE, stderr = FALSE))
  if (!is.null(attr(txt, "status"))) stop("git show ", rev, ":", rel, " failed", call. = FALSE)
  writeLines(txt, out)
  out
}
# TRUE when a commit is in this clone's history. The standalone repository's history is
# shorter than the project's, so a check that needs an older commit is skipped there.
has_commit <- function(rev) {
  system2("git", c("-C", shQuote(root_dir), "cat-file", "-e", paste0(rev, "^{commit}")),
          stdout = FALSE, stderr = FALSE) == 0
}
# The last commit whose 01 scores the Stroop without the task-performance screen (ISSUES.md
# G10-01). Its index is what LES_P2_STROOP_NO_SCREEN=1 must reproduce.
PRESCREEN_COMMIT <- "73aba84"
# Run a script as its own process against a given data root and store, from the project
# root, so that here::here() resolves. `env` is a named character vector of further
# variables. They are set in this process for the call and restored afterwards, because
# system2()'s own env argument is not honoured on Windows. Returns the exit status, with
# the output in `log`.
run_script <- function(script, data_root, store, log, env = character()) {
  vars <- c(LES_DATA_ROOT = data_root, LES_STORE = store, env)
  saved <- Sys.getenv(names(vars), unset = NA)
  on.exit({
    for (v in names(saved)) {
      if (is.na(saved[[v]])) Sys.unsetenv(v) else do.call(Sys.setenv, as.list(saved[v]))
    }
  })
  do.call(Sys.setenv, as.list(vars))
  old <- setwd(root_dir); on.exit(setwd(old), add = TRUE)
  system2(rscript, c("--vanilla", shQuote(script)), stdout = log, stderr = log)
}
same_file <- function(a, b) {
  file.exists(a) && file.exists(b) &&
    identical(unname(tools::md5sum(a)), unname(tools::md5sum(b)))
}
log_has <- function(log, pattern) any(grepl(pattern, readLines(log, warn = FALSE)))

# =============================================================================
# 1. Stage 01 on synthetic Gorilla exports
# =============================================================================
set.seed(1)
make_ef_tree <- function(data_root, ids, extra = NULL) {
  ef <- file.path(data_root, "raw data", "executive functions")
  key <- data.frame(participant_home_ID = ids,
                    participant_lab_ID = seq_along(ids) + 100L,
                    language = rep(c("Mini-English", "Mini-Norwegian"), length.out = length(ids)))
  dir.create(data_root, recursive = TRUE, showWarnings = FALSE)
  utils::write.csv(key, file.path(data_root, "Participant IDs and session progress.csv"),
                   row.names = FALSE)
  for (sess in c(1, 5)) {
    d <- file.path(ef, paste("Session", sess))
    dir.create(d, recursive = TRUE, showWarnings = FALSE)
    # Stimuli follow the task's <INK><word>.jpg naming, keyed to the ink. An error answers
    # with a colour that is neither the ink nor the word, about one trial in eight, so
    # every synthetic participant passes the Stroop screen.
    cols <- c("red", "green", "blue", "yellow")
    stroop <- do.call(rbind, lapply(ids, function(id) {
      n <- 110
      prac <- c(rep(1, 10), rep(0, 100))
      cong <- sample(rep(0:1, length.out = n))
      ink  <- sample(cols, n, replace = TRUE)
      word <- ifelse(cong == 1, ink, vapply(ink, function(k) sample(setdiff(cols, k), 1), ""))
      corr <- sample(c(rep(1, 13), 0, NA), n, replace = TRUE)
      other <- vapply(seq_len(n), function(i) sample(setdiff(cols, c(ink[i], word[i])), 1), "")
      resp <- ifelse(is.na(corr) | corr == 0, other, ink)
      data.frame(`Participant Public ID` = id, `Trial Number` = seq_len(n),
                 `Zone Type` = "response_keyboard",
                 `Reaction Time` = round(500 + 120 * (cong == 0) + stats::rnorm(n, 0, 90)),
                 Correct = corr, Congruency = cong, Practice = prac,
                 display = ifelse(prac == 1, "Practice Trials", "Trials"),
                 Stimulus = paste0(toupper(ink), word, ".jpg"),
                 Response = resp, Answer = ink, check.names = FALSE)
    }))
    # A fixation row per participant, which the response-zone filter removes.
    fix <- stroop[!duplicated(stroop$`Participant Public ID`), ]
    fix$`Zone Type` <- "fixation"
    stroop <- rbind(stroop, fix)
    utils::write.csv(stroop, file.path(d, "Stroop 1.csv"), row.names = FALSE, na = "")
    ds <- do.call(rbind, lapply(ids, function(id) {
      data.frame(`Participant Public ID` = id, `Zone Type` = "response_text_entry",
                 Correct = sample(c(0, 1), 48, replace = TRUE),
                 Response = as.character(sample(100:999, 48)), check.names = FALSE)
    }))
    utils::write.csv(ds, file.path(d, "digit span 1.csv"), row.names = FALSE)
    asrt <- do.call(rbind, lapply(ids, function(id) {
      n <- 400
      tt <- sample(c("H", "L", "X"), n, replace = TRUE, prob = c(.6, .3, .1))
      data.frame(`Participant Public ID` = id, p_or_r = sample(c("P", "R"), n, TRUE),
                 block = rep(1:5, each = n / 5), triplet_type = tt, trial_number = seq_len(n),
                 cumulative_RT = round(400 + 30 * (tt == "L") + stats::rnorm(n, 0, 60)),
                 check.names = FALSE)
    }))
    utils::write.csv(asrt, file.path(d, "serial reaction time 1.csv"), row.names = FALSE)
  }
  if (!is.null(extra)) extra(ef)
  data_root
}
ids <- c("aaaa1", "bbbb2", "cccc3", "dddd4", "eeee5", "ffff6")
ef_ok <- make_ef_tree(file.path(tmp, "ef_ok"), ids)
# Since 17 October 2026 the reported Stroop index carries a task-performance screen. The
# superseded rule survives under LES_P2_STROOP_NO_SCREEN=1, and that path must reproduce the
# pre-screen commit's index byte for byte. The default path is compared with HEAD's once
# HEAD has the screen, which a working tree that is adding it does not yet have.
rel01 <- "paper_2_plasticity/scripts/01_extract_cognitive_indices.R"
st_pre <- file.path(tmp, "store_01_prescreen"); st_noscr <- file.path(tmp, "store_01_noscreen")
st_head <- file.path(tmp, "store_01_head"); st_new <- file.path(tmp, "store_01_new")
s1 <- run_script(here::here(rel01), ef_ok, st_noscr, file.path(tmp, "01_noscreen.log"),
                 env = c(LES_P2_STROOP_NO_SCREEN = "1"))
s2 <- run_script(here::here(rel01), ef_ok, st_new, file.path(tmp, "01_new.log"))
ok(s1 == 0 && s2 == 0, "01 runs on clean synthetic exports, with and without the Stroop screen")
if (has_commit(PRESCREEN_COMMIT)) {
  s0 <- run_script(head_copy(rel01, PRESCREEN_COMMIT), ef_ok, st_pre, file.path(tmp, "01_pre.log"))
  ok(s0 == 0, "the pre-screen commit's 01 runs on the same exports")
  ok(same_file(file.path(st_pre, "paper_2_plasticity", "data_derived", "cognitive_indices.rds"),
               file.path(st_noscr, "paper_2_plasticity", "data_derived",
                         "cognitive_indices_stroop_noscreen.rds")),
     "01's unscreened index (LES_P2_STROOP_NO_SCREEN=1) is byte-identical to the pre-screen commit's")
} else {
  cat("SKIP: the pre-screen commit", PRESCREEN_COMMIT, "is not in this repository's history\n")
}
head01 <- system2("git", c("-C", shQuote(root_dir), "show", paste0("HEAD:", rel01)), stdout = TRUE)
if (any(grepl("les_p2_stroop_trials", head01, fixed = TRUE))) {
  sh <- run_script(head_copy(rel01), ef_ok, st_head, file.path(tmp, "01_head.log"))
  ok(sh == 0 && same_file(file.path(st_head, "paper_2_plasticity", "data_derived", "cognitive_indices.rds"),
                          file.path(st_new, "paper_2_plasticity", "data_derived", "cognitive_indices.rds")),
     "01's screened index is byte-identical to HEAD's")
} else {
  cat("SKIP: HEAD's 01 predates the Stroop screen, so its screened index has no HEAD to match\n")
}
ok(log_has(file.path(tmp, "01_new.log"), "blank Correct, scored as incorrect"),
   "01 reports the blank-Correct rows")

# --- The Stroop task-performance screen (ISSUES.md G10-01) ---------------------
idx_of <- function(store, file = "cognitive_indices.rds") {
  readRDS(file.path(store, "paper_2_plasticity", "data_derived", file))
}
screen_of <- function(store) {
  utils::read.csv(file.path(store, "paper_2_plasticity", "results", "_stroop_screen.csv"))
}
base_idx <- idx_of(st_new)
base_scr <- screen_of(st_new)
ok(all(is.finite(base_idx$stroop_interference)) && all(base_scr$n_scored == length(ids)) &&
     !any(grepl("participant|_ID$", names(base_scr))),
   "the screen keeps every synthetic participant, and its record holds counts and no identifier")

# Rewrite Session 1's Stroop export through `edit`, a function of the test-trial rows.
edit_stroop <- function(edit) function(ef) {
  f <- file.path(ef, "Session 1", "Stroop 1.csv")
  st <- utils::read.csv(f, check.names = FALSE, colClasses = "character")
  test <- st$`Zone Type` == "response_keyboard" & st$Practice == "0"
  st[test, ] <- edit(st[test, ])
  utils::write.csv(st, f, row.names = FALSE, na = "")
}
ink_of  <- function(d) tolower(sub("^([A-Z]+).*$", "\\1", d$Stimulus))
word_of <- function(d) sub("^[A-Z]+([a-z]+)\\..*$", "\\1", d$Stimulus)

# aaaa1 answers incongruent trials with the word; bbbb2 answers at random.
ef_scr <- make_ef_tree(file.path(tmp, "ef_scr"), ids, extra = edit_stroop(function(d) {
  a <- d$`Participant Public ID` == "aaaa1" & d$Congruency == "0"
  d$Response[a] <- word_of(d[a, ]); d$Correct[a] <- "0"
  b <- d$`Participant Public ID` == "bbbb2"
  d$Response[b] <- sample(c("red", "green", "blue", "yellow"), sum(b), replace = TRUE)
  d
}))
st_scr <- file.path(tmp, "store_01_scr")
s_scr <- run_script(here::here(rel01), ef_scr, st_scr, file.path(tmp, "01_scr.log"))
ix <- idx_of(st_scr); sc <- screen_of(st_scr)
s1r <- ix[ix$session == 1, ]
ok(s_scr == 0 &&
     is.na(s1r$stroop_interference[s1r$participant_home_ID == "aaaa1"]) &&
     is.na(s1r$stroop_interference[s1r$participant_home_ID == "bbbb2"]) &&
     all(is.finite(s1r$stroop_interference[!s1r$participant_home_ID %in% c("aaaa1", "bbbb2")])) &&
     is.finite(s1r$digit_span[s1r$participant_home_ID == "aaaa1"]),
   "the screen removes a word reader and a random responder from the Stroop index alone")
ok(sc$n_responded_to_word[sc$session == 1] == 1 && sc$n_low_accuracy[sc$session == 1] == 1 &&
     sc$n_scored[sc$session == 1] == length(ids) - 2 && sc$n_scored[sc$session == 5] == length(ids),
   "the screen record counts one word reader and one low-accuracy session, at Session 1 only")

# A trial keyed to the word, as spreadsheet row 114 is, and a trial coded with the wrong
# congruency, as rows 70 and 85 are: the screened index reads both from the stimulus, so
# it must not move.
# ef_ok was the first tree drawn after set.seed(1), so reseeding redraws it exactly and the
# two trees differ only by the edit.
set.seed(1)
ef_key2 <- make_ef_tree(file.path(tmp, "ef_key2"), ids, extra = edit_stroop(function(d) {
  first_incong <- !duplicated(d$`Participant Public ID`[d$Congruency == "0"])
  r <- which(d$Congruency == "0")[first_incong]
  d$Answer[r] <- word_of(d[r, ])
  d$Correct[r] <- ifelse(d$Response[r] == d$Answer[r], "1", "0")
  first_cong <- !duplicated(d$`Participant Public ID`[d$Congruency == "1"])
  q <- which(d$Congruency == "1")[first_cong]
  d$Congruency[q] <- "0"
  d
}))
st_key2 <- file.path(tmp, "store_01_key2")
s_key2 <- run_script(here::here(rel01), ef_key2, st_key2, file.path(tmp, "01_key2.log"))
k2 <- idx_of(st_key2)
ok(s_key2 == 0 && identical(k2$stroop_interference, base_idx$stroop_interference) &&
     log_has(file.path(tmp, "01_key2.log"), "recoded from the stimulus"),
   "a trial keyed to the word and a trial with the wrong congruency code leave the screened index unchanged")

ef_badstim <- make_ef_tree(file.path(tmp, "ef_badstim"), ids, extra = edit_stroop(function(d) {
  d$Stimulus[1] <- "blue_on_red.png"; d
}))
s_bad <- run_script(here::here(rel01), ef_badstim, file.path(tmp, "store_01_badstim"),
                    file.path(tmp, "01_badstim.log"))
ok(s_bad != 0 && log_has(file.path(tmp, "01_badstim.log"), "outside the <INK><word>.jpg scheme"),
   "01 stops on a Stroop stimulus name it cannot read the ink from")

# A second batch export that repeats one participant with an extra trailing column, so
# distinct() cannot collapse it: the digit-span sum would double.
ef_dup <- make_ef_tree(file.path(tmp, "ef_dup"), ids, extra = function(ef) {
  d <- file.path(ef, "Session 1")
  ds <- utils::read.csv(file.path(d, "digit span 1.csv"), check.names = FALSE)
  ds <- ds[ds$`Participant Public ID` == "aaaa1", ]
  ds$`UTC Timestamp` <- 1
  utils::write.csv(ds, file.path(d, "digit span 2.csv"), row.names = FALSE)
})
s3 <- run_script(here::here("paper_2_plasticity", "scripts", "01_extract_cognitive_indices.R"),
                 ef_dup, file.path(tmp, "store_01_dup"), file.path(tmp, "01_dup.log"))
ok(s3 != 0 && log_has(file.path(tmp, "01_dup.log"), "more digit-span trials than the design"),
   "01 stops when a participant has more digit-span trials than the design")

ef_noprac <- make_ef_tree(file.path(tmp, "ef_noprac"), ids, extra = function(ef) {
  for (sess in c(1, 5)) {
    f <- file.path(ef, paste("Session", sess), "Stroop 1.csv")
    st <- utils::read.csv(f, check.names = FALSE)
    st$Practice <- NULL; st$display <- NULL
    utils::write.csv(st, f, row.names = FALSE, na = "")
  }
})
s4 <- run_script(here::here("paper_2_plasticity", "scripts", "01_extract_cognitive_indices.R"),
                 ef_noprac, file.path(tmp, "store_01_noprac"), file.path(tmp, "01_noprac.log"))
ok(s4 != 0 && log_has(file.path(tmp, "01_noprac.log"), "neither a `Practice` nor a `display`"),
   "01 stops on a Stroop export with no practice markers")

# Two home IDs mapped to one lab ID in the key.
ef_key <- make_ef_tree(file.path(tmp, "ef_key"), ids, extra = function(ef) {
  kf <- file.path(dirname(dirname(ef)), "Participant IDs and session progress.csv")
  k <- utils::read.csv(kf); k$participant_lab_ID[2] <- k$participant_lab_ID[1]
  utils::write.csv(k, kf, row.names = FALSE)
})
s5 <- run_script(here::here("paper_2_plasticity", "scripts", "01_extract_cognitive_indices.R"),
                 ef_key, file.path(tmp, "store_01_key"), file.path(tmp, "01_key.log"))
ok(s5 != 0 && log_has(file.path(tmp, "01_key.log"), "more than one row for lab ID x session"),
   "01 stops when two home IDs map to one lab ID")

# =============================================================================
# 2. Stages 03 and 07 on synthetic BrainVision ASCII recordings
# =============================================================================
make_rs_tree <- function(data_root, pids, drop_channel = NULL, duplicate = NULL) {
  exp_dir <- file.path(data_root, "raw data", "EEG", "Session 2", "Export")
  dir.create(exp_dir, recursive = TRUE, showWarnings = FALSE)
  chans <- c("O1", "Oz", "O2", "P3", "Pz", "P4", "P7", "P8", "Fz")
  fs <- 500; n <- fs * 20; t <- seq_len(n) / fs
  write_rec <- function(dir, pid, cond, iaf) {
    use <- setdiff(chans, if (identical(pid, drop_channel)) "Oz")
    base <- paste0(pid, "_RS_", cond)
    hdr <- c("Brain Vision Data Exchange Header File Version 1.0", "[Common Infos]",
             paste0("DataFile=", base, ".txt"), "DataFormat=ASCII",
             "DataOrientation=VECTORIZED", paste0("NumberOfChannels=", length(use)),
             "SamplingInterval=2000", "[ASCII Infos]", "DecimalSymbol=.", "SkipLines=0",
             "SkipColumns=1", "[Channel Infos]",
             sprintf("Ch%d=%s,,1,µV", seq_along(use), use))
    writeLines(hdr, file.path(dir, paste0(base, ".vhdr")))
    amp <- if (cond == "eyes_closed") 6 else 2
    lines <- vapply(use, function(ch) {
      x <- cumsum(stats::rnorm(n)) * 0.05 + stats::rnorm(n, 0, 2) +
        amp * sin(2 * pi * iaf * t + stats::runif(1, 0, 2 * pi))
      x <- x - stats::filter(x, rep(1 / 250, 250), sides = 2, circular = TRUE)
      paste(ch, paste(sprintf("%.4f", x), collapse = " "))
    }, character(1))
    writeLines(lines, file.path(dir, paste0(base, ".txt")))
  }
  for (p in pids) for (cond in c("eyes_closed", "eyes_open")) {
    write_rec(exp_dir, p, cond, iaf = 8.5 + (as.integer(p) %% 5) * 0.5)
  }
  if (!is.null(duplicate)) {
    old <- file.path(exp_dir, "old"); dir.create(old, showWarnings = FALSE)
    write_rec(old, duplicate, "eyes_closed", iaf = 10)
  }
  data_root
}
set.seed(2)
rs_ok <- make_rs_tree(file.path(tmp, "rs_ok"), c("3", "4", "5", "6", "7", "8"), drop_channel = "5")
for (stage in c("03", "07")) {
  rel <- if (stage == "03") "paper_2_plasticity/scripts/03_extract_resting_state_eeg.R" else
    "paper_2_plasticity/scripts/07_extract_aperiodic.R"
  s_head <- run_script(head_copy(rel), rs_ok, file.path(tmp, paste0("store_", stage, "_head")),
                       file.path(tmp, paste0(stage, "_head.log")))
  s_new  <- run_script(here::here(rel), rs_ok, file.path(tmp, paste0("store_", stage, "_new")),
                       file.path(tmp, paste0(stage, "_new.log")))
  ok(s_head == 0 && s_new == 0, paste(stage, "runs, HEAD and current, on synthetic recordings"))
}
p2 <- function(store, ...) file.path(tmp, store, "paper_2_plasticity", ...)
ok(same_file(p2("store_03_head", "data_derived", "resting_state_eeg.rds"),
             p2("store_03_new", "data_derived", "resting_state_eeg.rds")),
   "03's resting_state_eeg.rds is byte-identical to HEAD's")
ok(log_has(file.path(tmp, "03_new.log"), "ROI average over 7 of 8 channels"),
   "03 warns when a recording lacks an ROI channel")
ok(same_file(p2("store_07_head", "results", "07_aperiodic_features.csv"),
             p2("store_07_new", "results", "07_aperiodic_features.csv")),
   "07's features CSV is byte-identical to HEAD's")
ok(same_file(p2("store_07_head", "results", "07_aperiodic_peaks.rds"),
             p2("store_07_new", "results", "07_aperiodic_peaks.rds")),
   "07's peak table is byte-identical to HEAD's")
ok(length(list.files(p2("store_07_new", "figures"), pattern = "^07_aperiodic_fit_")) == 3,
   "07 draws three QC plots (lowest, median and highest R^2)")

set.seed(3)
rs_dup <- make_rs_tree(file.path(tmp, "rs_dup"), c("3", "4", "5"), duplicate = "4")
for (stage in c("03", "07")) {
  rel <- if (stage == "03") "paper_2_plasticity/scripts/03_extract_resting_state_eeg.R" else
    "paper_2_plasticity/scripts/07_extract_aperiodic.R"
  log <- file.path(tmp, paste0(stage, "_dup.log"))
  s <- run_script(here::here(rel), rs_dup, file.path(tmp, paste0("store_", stage, "_dup")), log)
  ok(s != 0 && log_has(log, "more than one recording for: 4"),
     paste(stage, "stops on a duplicated recording"))
}
s <- run_script(here::here("paper_2_plasticity", "scripts", "03_extract_resting_state_eeg.R"),
                file.path(tmp, "no_tree"), file.path(tmp, "store_03_none"),
                file.path(tmp, "03_none.log"), env = c(LES_STRICT_INPUTS = "1"))
ok(s != 0 && log_has(file.path(tmp, "03_none.log"), "no resting-state .vhdr"),
   "03 stops on a missing recording tree under LES_STRICT_INPUTS=1")

# =============================================================================
# 3-4. Helpers of 04 and the fit record, in this process
# =============================================================================
Sys.setenv(LES_STORE = file.path(tmp, "store_helpers"), LES_DATA_ROOT = file.path(tmp, "ef_ok"))
suppressMessages(suppressPackageStartupMessages(
  source(here::here("paper_2_plasticity", "scripts", "04_fit_brms_predictors.R"))))

# HEAD's les_p2_partA_priors(), evaluated from the committed file without running it.
head_fun <- function(rel, name) {
  ex <- parse(head_copy(rel))
  hit <- Filter(function(e) is.call(e) && identical(e[[1]], as.name("<-")) &&
                  identical(e[[2]], as.name(name)), as.list(ex))
  env <- new.env(parent = globalenv())
  eval(hit[[1]], env)
  get(name, env)
}
head_priors <- head_fun("paper_2_plasticity/scripts/04_fit_brms_predictors.R", "les_p2_partA_priors")
raw_preds <- c(LES_P2_COG_PREDICTORS, paste0("z_", .les_p2_rs_terms))
ap_preds  <- c(LES_P2_COG_PREDICTORS, paste0("z_", LES_P2_APERIODIC_MEASURES))
ok(identical(raw_preds, c("z_digit_span", "z_stroop", "z_asrt", "z_alpha", "z_theta", "z_beta",
                          "z_delta", "z_gamma", "z_iaf")),
   "the raw-band predictor order is the fitted formula's")
ok(identical(ap_preds, c("z_digit_span", "z_stroop", "z_asrt", "z_aperiodic_exponent",
                         "z_aperiodic_offset", "z_theta_adj", "z_alpha_adj", "z_beta_adj",
                         "z_specparam_iaf")),
   "the aperiodic predictor order is the fitted formula's")
ok(identical(as.data.frame(les_p2_partA_priors(raw_preds)), as.data.frame(head_priors(raw_preds))),
   "the raw-band informative priors equal HEAD's")
ok(identical(as.data.frame(les_p2_partA_priors(ap_preds)), as.data.frame(head_priors(ap_preds))),
   "the aperiodic informative priors equal HEAD's")
ok(inherits(try(les_p2_partA_priors(c(raw_preds, "z_new")), silent = TRUE), "try-error"),
   "a predictor without an informative prior stops")
head_formula <- head_fun("paper_2_plasticity/scripts/04_fit_brms_predictors.R",
                         "les_p2_partA_formula")
for (incl in c(TRUE, FALSE)) for (pr in list(raw_preds, ap_preds)) {
  ok(identical(deparse(les_p2_partA_formula(pr, include_property = incl)),
               deparse(head_formula(pr, include_property = incl))),
     sprintf("the default Part A formula equals HEAD's (%s, %s)",
             if (incl) "pooled" else "gender-only", if (identical(pr, raw_preds)) "raw" else "aperiodic"))
}

dat <- data.frame(participant_lab_ID = rep(c("1", "2", "3"), each = 4), correct = 1,
                  z_session_time = rep(c(-1, 0, 1, 2), 3))
for (p in raw_preds) dat[[p]] <- rep(c(-1, 0, 1), each = 4)
ok(identical(les_p2_partA_predictors(dat), raw_preds), "all raw-band predictors are found")
ok(inherits(try(les_p2_partA_predictors(dat[setdiff(names(dat), "z_iaf")]), silent = TRUE),
            "try-error"), "a missing predictor stops")
flat <- dat; flat$z_gamma <- 0
ok(inherits(try(les_p2_assert_predictors_vary(flat, raw_preds), silent = TRUE), "try-error"),
   "a constant predictor stops")
ok(is.null(les_p2_assert_predictors_vary(dat, raw_preds)), "varying predictors pass")
miss <- dat; miss$z_stroop[miss$participant_lab_ID == "2"] <- NA
after <- tidyr::drop_na(miss, dplyr::all_of(c("correct", "z_session_time", raw_preds)))
ok(identical(les_p2_listwise_dropped(miss, after, c("correct", "z_session_time", raw_preds)),
             "2 [z_stroop]"), "listwise deletion is recorded per participant and column")

# Fit record: sampled, then reloaded (fit-time fields kept), then recovered.
cache <- file.path(tmp, "fitcache", "p2_test_fit")
dir.create(dirname(cache), showWarnings = FALSE)
path <- paste0(cache, "_fitmeta.rds")
b0 <- les_p2_cache_mtime(cache)
ok(is.na(b0) && les_p2_cache_sampled(cache, b0), "an absent cache reads as sampled")
saveRDS(list(), paste0(cache, ".rds"))
before <- les_p2_cache_mtime(cache)
ok(!les_p2_cache_sampled(cache, before), "an untouched cache reads as reloaded")
Sys.setFileTime(paste0(cache, ".rds"), before + 60)
ok(les_p2_cache_sampled(cache, before), "a rewritten cache reads as sampled")
first <- les_p2_write_fit_meta(dat, "p2_test_fit", path, inputs = "a=1")
first$fitted_utc <- "2026-09-16 15:38:12 UTC"; first$brms_version <- "2.23.0"
saveRDS(first, path)
again <- les_p2_write_fit_meta(dat[1:8, ], "p2_test_fit", path, inputs = "a=2", sampled = FALSE)
ok(identical(again$fitted_utc, "2026-09-16 15:38:12 UTC") && identical(again$brms_version, "2.23.0") &&
     identical(again$fit_record, "reloaded") && again$n_obs == 8 && identical(again$input_md5, "a=2"),
   "a reloaded fit keeps its fit-time fields and refreshes its sample and inputs")
unlink(path)
fake <- list(version = list(brms = "2.22.0", CmdStan = "2.36.0", cmdstanr = "0.8.1"))
rec <- les_p2_write_fit_meta(dat, "p2_test_fit", path, sampled = FALSE, fit = fake, cache = cache)
ok(identical(rec$fit_record, "recovered") && identical(rec$brms_version, "2.22.0") &&
     identical(rec$cmdstan_version, "2.36.0") && is.na(rec$r_version) &&
     identical(rec$fitted_utc, format(file.mtime(paste0(cache, ".rds")), tz = "UTC", usetz = TRUE)),
   "a reloaded fit with no record takes the brms stamp and the cache time")

# Stroop switch and practice predicate.
raw <- data.frame(Practice = c(1, 0, 0, NA), display = c("Practice Trials", "Trials", "practice", NA))
ok(identical(les_p2_stroop_is_practice(raw), c(TRUE, FALSE, TRUE, FALSE)),
   "the practice predicate marks Practice = 1 or a practice display")
Sys.setenv(LES_P2_STROOP_KEEP_PRACTICE = "1")
ok(inherits(try(les_p2_refuse_stroop_variant("test"), silent = TRUE), "try-error") &&
     identical(les_p2_stroop_tag(), "_stroop_withpractice"),
   "02 and 05 refuse to run under LES_P2_STROOP_KEEP_PRACTICE=1")
Sys.unsetenv("LES_P2_STROOP_KEEP_PRACTICE")
Sys.setenv(LES_P2_STROOP_NO_SCREEN = "1")
ok(inherits(try(les_p2_refuse_stroop_variant("test"), silent = TRUE), "try-error") &&
     identical(les_p2_stroop_tag(), "_stroop_noscreen"),
   "02 and 05 refuse to run under LES_P2_STROOP_NO_SCREEN=1, whose tag is _stroop_noscreen")
Sys.unsetenv("LES_P2_STROOP_NO_SCREEN")

# =============================================================================
# 5. 06b's default refusal and 07's fit-range switch
# =============================================================================
s <- run_script(here::here("paper_2_plasticity", "scripts", "06b_recover_provenance.R"),
                file.path(tmp, "ef_ok"), file.path(tmp, "store_06b"), file.path(tmp, "06b.log"))
ok(s != 0 && log_has(file.path(tmp, "06b.log"), "not run: the reported Part A fits"),
   "06b refuses to run without LES_FORCE_RECOVER=1")
probe <- file.path(tmp, "probe_07.R")
writeLines(c('suppressMessages(source(here::here("paper_2_plasticity", "scripts", "07_extract_aperiodic.R")))',
             'cat("TAG=", les_ap_range_tag(), " MAX=", LES_AP_SETTINGS$fit_range[2], "\\n", sep = "")'),
           probe)
s_bad <- run_script(probe, file.path(tmp, "ef_ok"), file.path(tmp, "store_07p"),
                    file.path(tmp, "07_bad.log"), env = c(LES_AP_FIT_MAX_HZ = "30Hz"))
s_30  <- run_script(probe, file.path(tmp, "ef_ok"), file.path(tmp, "store_07p"),
                    file.path(tmp, "07_30.log"), env = c(LES_AP_FIT_MAX_HZ = "30"))
s_def <- run_script(probe, file.path(tmp, "ef_ok"), file.path(tmp, "store_07p"),
                    file.path(tmp, "07_def.log"))
ok(s_bad != 0 && log_has(file.path(tmp, "07_bad.log"), "is not a number in \\(2, 45\\]"),
   "07 stops on a malformed LES_AP_FIT_MAX_HZ")
ok(s_30 == 0 && log_has(file.path(tmp, "07_30.log"), "TAG=_fit30hz MAX=30"),
   "07 tags a 30 Hz fit range")
ok(s_def == 0 && log_has(file.path(tmp, "07_def.log"), "TAG= MAX=40"),
   "07 keeps 40 Hz and no tag when the variable is unset")

# =============================================================================
# 6. The committed aperiodic features still reproduce from the committed spectra
# =============================================================================
psd_f <- file.path(root_dir, "paper_2_plasticity", "results", "_resting_state_psd.csv")
ap_f  <- file.path(root_dir, "paper_2_plasticity", "results", "07_aperiodic_features.csv")
if (file.exists(psd_f) && file.exists(ap_f)) {
  suppressMessages(source(here::here("paper_2_plasticity", "scripts", "07_extract_aperiodic.R")))
  psd <- utils::read.csv(psd_f); psd <- psd[psd$condition == "eyes_closed", ]
  ref <- utils::read.csv(ap_f)
  got <- do.call(rbind, lapply(split(psd, psd$participant_lab_ID), function(d) {
    d <- d[order(d$freq_hz), ]
    ft <- suppressWarnings(specparam_decompose(d$freq_hz, d$power))$features
    data.frame(participant_lab_ID = d$participant_lab_ID[1], exponent = ft$aperiodic_exponent,
               n_peaks = ft$n_peaks, iaf = ft$specparam_iaf)
  }))
  m <- merge(ref, got, by = "participant_lab_ID")
  ok(nrow(m) > 0 && max(abs(m$aperiodic_exponent - m$exponent)) < 1e-6 &&
       all(m$n_peaks.x == m$n_peaks.y) &&
       identical(is.na(m$specparam_iaf), is.na(m$iaf)),
     sprintf("07 reproduces the committed exponents, peak counts and IAF gaps (%d recordings)", nrow(m)))
} else {
  cat("SKIP: committed spectra or features absent\n")
}

cat("\nAll extraction-guard tests passed.\n")
