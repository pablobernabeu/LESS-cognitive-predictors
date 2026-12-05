# =============================================================================
# paper_2_plasticity/scripts/tests/test_prose_records.R
# -----------------------------------------------------------------------------
# Checks the helpers that print Paper 2's statements from their records, on the committed
# results and on modified copies of them:
#   * the slow-bound comparison (.p2_rtslow_sens()) and the two other Part A sensitivity
#     comparisons class the session slope as a design term, so S9's largest change in an
#     individual-difference term is not the session slope's;
#   * the Session 5 materials (retest_sentence(), retest_s1_paragraph()) from
#     _retest_materials.csv;
#   * the observed gamma-band power against what the filter passes (gamma_obs_sentence());
#   * the Discussion's comparison of rate and level terms under the weakly informative
#     priors (sens_rate_level_sentence());
#   * the convergence of the common-sample refits (cs_conv_sentence());
#   * the Stroop batteries with too few trials (stroop_too_few_sentence());
#   * and that the article carries these helpers and no query to the authors.
#
# Run from the project root:
#   Rscript --vanilla paper_2_plasticity/scripts/tests/test_prose_records.R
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
  if (requireNamespace("depictr", quietly = TRUE)) {
    library(depictr); depictr_options(base_size = LES_FIG_BASE_SIZE)
  }
  source(here::here("_shared", "R", "07_task_durations.R"))
})
source(here::here("paper_2_plasticity", "manuscript_setup.R"))

.pass <- 0L; .fail <- 0L
ok <- function(cond, label) {
  cond <- isTRUE(cond)
  if (cond) .pass <<- .pass + 1L else .fail <<- .fail + 1L
  cat(sprintf("[%s] %s\n", if (cond) "PASS" else "FAIL", label))
}
has <- function(x, s) grepl(s, x, fixed = TRUE)
marked <- function(x) has(x, "[Check:")

# --- the session slope is a design term in every sensitivity comparison -----------------
for (fn in c(".p2_stroop_sens", ".p2_rt_sens", ".p2_rtslow_sens")) {
  j <- get(fn)()
  if (is.null(j)) { cat(sprintf("[SKIP] %s: its tables are not committed\n", fn)); next }
  ok(any(j$parameter == "z_session_time") &&
       !any(j$predictor[j$parameter == "z_session_time"]) &&
       all(j$predictor[grepl("^z_session_time:z_", j$parameter)]),
     sprintf("%s classes the session slope as a design term and its interactions as individual-difference terms", fn))
}
j <- .p2_rtslow_sens()
if (!is.null(j)) {
  shift <- abs(j$median.u - j$median.s)
  ok(max(shift[j$predictor]) < max(shift[j$parameter == "z_session_time"]),
     "the largest individual-difference shift in the slow-bound refits is smaller than the session slope's")
}

# --- the Session 5 materials --------------------------------------------------------------
rt0 <- retest_tbl
ok(!is.null(rt0), "the record of the Session 5 materials is committed")
s <- retest_sentence()
ok(has(s, "the three tasks ran the versions of Session 1") &&
     has(s, sprintf("%s of the %s participants", rt0$n_different_sequence[rt0$task == "asrt"],
                    rt0$n_both[rt0$task == "asrt"])) && !marked(s),
   "the Method prints the ASRT counts from the record")
p1 <- retest_s1_paragraph()
ok(has(p1, "met their Session 1 sequence again") && has(p1, "about nine would have met theirs") &&
     !marked(p1), "S1 prints the matches and the number random assignment would give")
x <- rt0; x$spreadsheet_s5[x$task == "stroop"] <- "spreadsheet_stroop_other"
ok(marked(retest_sentence(x)) && marked(retest_s1_paragraph(x)), "a changed stimulus list is marked")
x <- rt0; x$task_version_s5[x$task == "asrt"] <- 38L
ok(marked(retest_sentence(x)), "a changed task version is marked")
x <- rt0; x$n_same_sequence[x$task == "asrt"] <- x$n_same_sequence[x$task == "asrt"] + 1L
ok(marked(retest_sentence(x)), "counts that do not add up are marked")
x <- rt0; k <- x$task == "asrt"
x$n_same_sequence[k] <- x$n_both[k]; x$n_different_sequence[k] <- 0L
ok(marked(retest_sentence(x)), "a retest with no new sequence is marked")
ok(has(retest_sentence(rt0[rt0$task != "digit_span", ]), "lacks a task"), "a missing task is marked")
ok(has(retest_sentence(NULL), "once step 14 has run"), "without the record the sentence is pending")
x <- rt0; x$n_partly_same_sequence[k] <- 1L; x$n_different_sequence[k] <- x$n_different_sequence[k] - 1L
ok(has(retest_s1_paragraph(x), "one, whose exports at one session held more than one sequence, met part of it again,"),
   "a participant with several sequences is described")

# --- the observed gamma-band power ---------------------------------------------------------
g0 <- gamma_att_tbl
v <- g0$observed_over_transmitted
s <- gamma_obs_sentence()
ok(has(s, "The power observed there is, at the median,") &&
     has(s, sprintf("exceeds it in %s of the %d recordings", .odiag_word(sum(v > 1, na.rm = TRUE)), sum(is.finite(v)))) &&
     !marked(s), "the gamma sentence gives the median and the recordings above it")
gamma_att_tbl <- within(g0, observed_over_transmitted <- observed_over_transmitted * 2)
ok(marked(gamma_obs_sentence()), "a median above what the filter passes is marked")
gamma_att_tbl <- within(g0, observed_over_transmitted <- pmin(observed_over_transmitted, 0.99))
ok(has(gamma_obs_sentence(), "exceeds it in none of the"), "no recording above it reads 'none'")
gamma_att_tbl <- g0

# --- rate and level terms under the weakly informative priors -----------------------------
s0 <- sens_tbl
s <- sens_rate_level_sentence()
ok(identical(s, paste0("Under those priors, however, the largest rate term came close to the ",
                       "working-memory level effect in directional certainty in the gender-agreement ",
                       "model ($p_d = .97$ against .99) and exceeded it in the pooled model ",
                       "($p_d = .97$ against .94).")),
   "the Discussion compares the largest rate term with the working-memory effect in each model")
sens_tbl <- within(s0, pd_weak[parameter == "z_session_time:z_delta" &
                                 model == LES_P2_MODELS[["predictive_gender"]]] <- 0.60)
ok(has(sens_rate_level_sentence(), "fell short of"), "a rate term well below the level effect falls short of it")
sens_tbl <- s0[s0$parameter != "z_session_time:z_iaf", , drop = FALSE]
ok(identical(sens_rate_level_sentence(), "NN"), "a missing rate term prints NN")
sens_tbl <- s0

# --- the common-sample refits ---------------------------------------------------------------
c0 <- cs_conv_tbl
s <- cs_conv_sentence()
ok(has(s, "Both passed the convergence criteria") && has(s, les_int(min(c0$min_ess_tail))) &&
     !marked(s), "Appendix A gives the refits' diagnostics")
x <- c0; x$passed[1] <- FALSE
ok(marked(cs_conv_sentence(x)), "a refit that failed the criteria is marked")
ok(marked(cs_conv_sentence(c0[1, , drop = FALSE])), "a missing refit is marked")
ok(has(cs_conv_sentence(NULL), "once step 09d has run"), "without the record the sentence is pending")

# --- the Stroop batteries with too few trials ----------------------------------------------
ok(identical(stroop_too_few_sentence(),
             " One further Session 1 battery kept fewer than 50 Stroop trials within the 50--5000 ms window and received no Stroop score."),
   "the battery with too few Stroop trials is counted")
ok(has(stroop_screen_sentence(), "(Section S1). One further Session 1 battery had too few Stroop trials to be scored."),
   "the Method's screen sentence carries it, without the detail S1 gives")
st0 <- stroop_screen_tbl
stroop_screen_tbl <- within(st0, n_too_few_trials <- 0L)
ok(identical(stroop_too_few_sentence(), ""), "no such battery prints nothing")
stroop_screen_tbl <- within(st0, n_too_few_trials <- c(2L, 1L))
ok(has(stroop_too_few_sentence(), "Two further Session 1 batteries kept") &&
     has(stroop_too_few_sentence(), "One further Session 5 battery kept"), "counts at both sessions are given")
stroop_screen_tbl <- st0

# --- the article and the supplement ------------------------------------------------------------
art <- paste(readLines(here::here("paper_2_plasticity", "paper_2_neuroplasticity.qmd"), warn = FALSE, encoding = "UTF-8"), collapse = "\n")
sup <- paste(readLines(here::here("paper_2_plasticity", "supplement.qmd"), warn = FALSE, encoding = "UTF-8"), collapse = "\n")
ok(!grepl("To be\\s+confirmed", art) && !grepl("To be\\s+confirmed", sup),
   "neither document carries a query to the authors")
ok(has(art, "`r retest_sentence()`") && has(sup, "`r retest_s1_paragraph()`"),
   "both documents print the Session 5 materials from the record")
ok(has(art, "`r gamma_obs_sentence()`") && has(art, "`r sens_rate_level_sentence()`") &&
     has(art, "`r cs_conv_sentence()`"), "the article prints the other statements from their records")
ok(has(art, "Cognitive Measures Across Training") && has(sup, "Cognitive Measures Across Training"),
   "both titles are in title case")

cat(sprintf("\n%d passed, %d failed\n", .pass, .fail))
if (.fail > 0) quit(status = 1)
