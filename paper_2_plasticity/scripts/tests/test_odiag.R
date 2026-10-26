# =============================================================================
# paper_2_plasticity/scripts/tests/test_odiag.R
# -----------------------------------------------------------------------------
# Exercises every guard of odiag_sentence() in manuscript_setup.R, the supplement S5
# paragraph that reports 08c's order diagnostic, on modified copies of the six
# diagnostic files in results/diagnostics/. Each case writes its files to a fresh folder
# under tempdir(), reloads the two tables from it and checks what S5 prints and what the
# article's flag (odiag_flag()) prints beside its typed sentence. The first case pins the
# paragraph on the real files, so a rerun of 08c that changes a verdict fails it.
# Any warning fails a case, because the render hides warnings and a silent -Inf once
# passed the tolerance test.
#
# Skips (exit 0) when the diagnostic files are absent. Exits 1 when a case fails.
#
# Run from the project root:
#   Rscript --vanilla paper_2_plasticity/scripts/tests/test_odiag.R
# =============================================================================

suppressPackageStartupMessages(library(here))
# The manuscript renders from its own folder, and manuscript_setup.R is sourced there.
setwd(here::here("paper_2_plasticity"))
LES_FIG_BASE_SIZE <- 10
suppressPackageStartupMessages({
  source(here::here("_shared", "R", "00_paths.R"))
  source(here::here("_shared", "R", "05_funnel.R"))
  source(here::here("paper_2_plasticity", "scripts", "_config.R"))
  source(here::here("_shared", "R", "06_manuscript_helpers.R"))
  library(dplyr); library(ggplot2)
  has_depictr <- requireNamespace("depictr", quietly = TRUE)
  if (has_depictr) { library(depictr); depictr_options(base_size = LES_FIG_BASE_SIZE) }
  source(here::here("_shared", "R", "07_task_durations.R"))
})
source(here::here("paper_2_plasticity", "manuscript_setup.R"))

real <- file.path(paper2_results(), "diagnostics")
real_files <- unlist(lapply(c("ties", "order"), function(test)
  file.path(real, paste0("projpred_", test, "_", unlist(.odiag_models), ".csv"))))
if (!all(file.exists(real_files))) {
  cat("SKIP: the six 08c diagnostic files are not all in", real, "\n")
  quit(status = 0)
}
rd <- function(test, key) utils::read.csv(file.path(real, paste0("projpred_", test, "_",
                                          .odiag_models[[key]], ".csv")), stringsAsFactors = FALSE)
base <- list(ties = lapply(setNames(nm = names(.odiag_models)), function(k) rd("ties", k)),
             order = lapply(setNames(nm = names(.odiag_models)), function(k) rd("order", k)))
work <- file.path(tempdir(), "odiag_cases")
n_case <- 0L; n_pass <- 0L
run_case <- function(label, files, expect) {
  n_case <<- n_case + 1L
  dir <- file.path(work, sprintf("%02d", n_case))
  unlink(dir, recursive = TRUE); dir.create(dir, recursive = TRUE)
  for (test in names(files)) for (k in names(files[[test]])) {
    utils::write.csv(files[[test]][[k]], row.names = FALSE,
                     file.path(dir, paste0("projpred_", test, "_", .odiag_models[[k]], ".csv")))
  }
  warned <- FALSE
  out <- withCallingHandlers({
    odiag_ties_tbl <<- .odiag_read("ties", dir); odiag_runs_tbl <<- .odiag_read("order", dir)
    odiag_sentence()
  }, warning = function(w) { warned <<- TRUE; invokeRestart("muffleWarning") })
  # The article's flag is empty while S5 prints its paragraph, a Check marker when S5
  # prints one, and a pending marker while the files are absent (S5's pending marker),
  # because the article's typed sentence otherwise stands with no artefact behind it.
  flag <- odiag_flag()
  flag_ok <- if (startsWith(out, "**[Check")) startsWith(flag, " **[Check") else
    if (grepl("will appear here", out, fixed = TRUE)) startsWith(flag, " *[pending") else identical(flag, "")
  ok <- expect(out) && flag_ok && !warned
  n_pass <<- n_pass + ok
  cat(sprintf("[%s] %02d %s\n      -> %s\n      article flag: '%s'\n", if (ok) "PASS" else "FAIL",
              n_case, label, if (nchar(out) > 160) paste0(substr(out, 1, 160), " ...") else out, flag))
  invisible(out)
}
is_par   <- function(out) !grepl("\\[", out) && grepl("^A diagnostic", out)
is_check <- function(out) grepl("Check: the order diagnostic no longer supports", out, fixed = TRUE)

# A departure that honours projpred's tie-break: in each named run, the first predictor
# admitted keeps rank 1 and the later ranks are reversed. The admitted order is left as it
# was, so runs that were supplied different orders depart differently.
depart <- function(d, runs) {
  for (o in runs) {
    r <- which(d$order == o & !is.na(d$supplied_rank) & !grepl(":", d$term, fixed = TRUE))
    r <- r[order(d$step[r])]
    d$supplied_rank[r] <- c(1L, rev(seq_along(r)[-1]))
  }
  d
}
all_runs <- c("formula", "reversed", "permuted")
# The opposite: each named run's supplied ranks become its order of admission, so the run
# follows the supplied order. follow() does this for all three runs.
relabel <- function(d, o) {
  r <- d$order == o & !is.na(d$supplied_rank)
  me <- r & !grepl(":", d$term, fixed = TRUE)
  ord <- order(d$step[me]); terms <- d$term[me][ord]
  new_rank <- setNames(seq_along(terms), terms)
  base_of <- sub("^z_session_time:", "", d$term[r])
  d$supplied_rank[r] <- new_rank[base_of]
  d
}
follow <- function(d) { for (o in all_runs) d <- relabel(d, o); d }

# The run of 23 and 24 October 2026 on every judgement (HTC 9149498): the pooled search
# follows the supplied order, the gender-agreement and aperiodic searches depart from it
# differently in each run, and the gender-agreement criterion differs in the sixteenth
# digit, so the criterion sentence reads "to within rounding error".
full <- run_case("real files", base, function(o) is_par(o) &&
  grepl(paste0("The pooled raw-band search admitted the individual-difference predictors in ",
               "exactly the order listed, in every run, whereas the gender-agreement and ",
               "aperiodic searches departed from that order, differently in each run. "), o, fixed = TRUE) &&
  grepl("to within rounding error (largest relative difference $1.8 \\times 10^{-16}$)", o, fixed = TRUE) &&
  grepl("and by rounding error, so", o, fixed = TRUE) &&
  grepl("nine candidates of the pooled raw-band model, the nine of the gender-agreement model and the seven", o, fixed = TRUE))
# The pattern of the run of 4 and 5 October: gender alone departing, differently in each
# run. The two verdicts are joined by "whereas", and the departing clause refers back to
# "that order".
f <- base; f$order$aperiodic <- follow(f$order$aperiodic)
f$order$gender <- depart(f$order$gender, all_runs)
run_case("gender departs differently in each run", f, function(o) is_par(o) &&
  grepl("The pooled raw-band and aperiodic searches admitted", o, fixed = TRUE) &&
  grepl("in every run, whereas the gender-agreement search departed from that order, differently in each run", o, fixed = TRUE) &&
  grepl("and by rounding error", o, fixed = TRUE))
f <- base; f$ties$gender$rel_diff[] <- 0; f$ties$pooled$rel_diff[2] <- 1e-16
run_case("a relative difference of 1e-16 reads as rounding error", f, function(o) is_par(o) &&
  grepl("to within rounding error (largest relative difference $1.0 \\times 10^{-16}$)", o, fixed = TRUE))
run_case("no files at all", list(), function(o) grepl("will appear here", o, fixed = TRUE))
run_case("pooled files only", list(ties = base$ties["pooled"], order = base$order["pooled"]),
         function(o) grepl("will appear here", o, fixed = TRUE))
run_case("order files missing", list(ties = base$ties), function(o) grepl("will appear here", o, fixed = TRUE))

f <- base; f$ties$pooled$rel_diff[2] <- 1e-3
run_case("pooled criterion difference of 1e-3", f, is_check)

f <- base; f$ties$pooled$step <- 5L
run_case("ties step differs from the runs' first participant-level step", f, is_check)

f <- base; g <- f$ties$gender; f$ties$gender <- g[g$candidate != "z_gamma", ]
run_case("ties test compared a different candidate set",
         f, function(o) grepl("describe different searches", o, fixed = TRUE))

# The session slope entering after a participant-level predictor in the pooled formula run.
f <- base; d <- f$order$pooled; i <- which(d$order == "formula")
s3 <- i[d$step[i] == 3]; s6 <- i[d$step[i] == 6]; d$step[s3] <- 6L; d$step[s6] <- 3L
f$order$pooled <- d
run_case("by-participant slope entering after a participant-level predictor", f, is_check)

f <- base; d <- f$order$aperiodic; d$order[d$order == "permuted"] <- "shuffled"; f$order$aperiodic <- d
run_case("a supplied order other than the three the text names", f, is_check)

f <- base; d <- f$order$pooled; f$order$pooled <- d[d$order != "permuted", ]
run_case("a model with two runs only", f, is_check)

# Gender following the supplied order in its formula run only: neither verdict holds.
f <- base; f$order$gender <- relabel(f$order$gender, "formula")
run_case("gender follows in one run and departs in the others", f, is_check)

# Gender repeating one ranking in every run, whatever order it was supplied in: each run
# admits the formula run's order, under its own supplied ranks.
f <- base; d <- f$order$gender; fo <- d[d$order == "formula", ]
f$order$gender <- do.call(rbind, lapply(all_runs, function(o) {
  x <- fo; x$order <- o
  sr <- d[d$order == o, c("term", "supplied_rank")]
  x$supplied_rank <- sr$supplied_rank[match(x$term, sr$term)]
  x }))
run_case("gender repeats its ranking across runs", f, is_check)

# All three models following the supplied order: one verdict naming all three, and no
# rounding-error clause.
f <- base; f$order$gender <- follow(f$order$gender); f$order$aperiodic <- follow(f$order$aperiodic)
run_case("every model follows the supplied order", f, function(o) is_par(o) &&
  grepl("The pooled raw-band, gender-agreement and aperiodic searches admitted", o, fixed = TRUE) &&
  !grepl("departed", o, fixed = TRUE) && !grepl("rounding error, so", o, fixed = TRUE))

# The aperiodic model departing too: two departing models named in one clause. Reversing
# every supplied rank would make each run admit first the LAST-listed of seven exactly tied
# candidates, which projpred's which.min() cannot do, so odiag_first_listed() rightly prints
# the marker for that (the next case). To test the wording, the first predictor admitted
# keeps rank 1 and only the later ranks are reversed, which departs from the order listed
# while honouring the tie-break.
f <- base; f$order$gender <- depart(f$order$gender, all_runs)
f$order$aperiodic <- depart(f$order$aperiodic, all_runs)
run_case("gender and aperiodic depart in every run", f, function(o) is_par(o) &&
  grepl("The pooled raw-band search admitted", o, fixed = TRUE) &&
  grepl("the gender-agreement and aperiodic searches departed", o, fixed = TRUE))

# A run whose first choice is not the first listed of the exact ties.
f <- base; d <- f$order$aperiodic
for (o in c("formula", "reversed", "permuted")) {
  r <- which(d$order == o & !is.na(d$supplied_rank) & !grepl(":", d$term, fixed = TRUE))
  d$supplied_rank[r] <- rev(d$supplied_rank[r])
}
f$order$aperiodic <- d
run_case("first choice is not the first listed of the exact ties", f, is_check)

# A ties file rerun alone after a refit that kept the candidates: the new run's exact tie
# set no longer contains the predictor each old run admitted first.
f <- base; f$ties$gender$ce_minus_min[f$ties$gender$candidate %in% c("z_digit_span", "z_iaf")] <- 1e-15
run_case("ties file rerun alone, exact ties moved", f, is_check)

f <- base; f$ties$gender$rel_diff[3] <- NaN
run_case("a NaN relative difference", f, is_check)
f <- base; f$ties$pooled$rel_diff[2] <- NA
run_case("an NA relative difference", f, is_check)
f <- base; for (k in names(f$ties)) f$ties[[k]]$rel_diff <- NULL
run_case("ties files without a rel_diff column", f, is_check)

# One model's files written by a later 08c with a column the others lack: sourcing used to
# stop at rbind(), and the paragraph must print as on the real files.
f <- base; f$ties$pooled$fit_md5 <- "abc"; f$order$pooled$fit_md5 <- "abc"
run_case("an extra column in the pooled files only", f, function(o) identical(o, full))

# One file without a column the helpers address drops that column from the bound table,
# which used to stop the render, in odiag_ties() for a ties file without step and in
# odiag_runs() for an order file without it. Both must print the marker.
f <- base; f$ties$pooled$step <- NULL
run_case("a ties file without the step column", f, is_check)
f <- base; f$order$gender$step <- NULL
run_case("an order file without the step column", f, is_check)

unlink(work, recursive = TRUE)
cat(sprintf("\n%d of %d cases pass\n", n_pass, n_case))
cat("\nFull paragraph on the real files:\n", full, "\n")
if (n_pass != n_case) quit(status = 1)
