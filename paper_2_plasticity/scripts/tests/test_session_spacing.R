# =============================================================================
# paper_2_plasticity/scripts/tests/test_session_spacing.R
# -----------------------------------------------------------------------------
# Checks the realised session spacing the article prints and guards (ISSUES.md R2-65,
# R1-03), from the companion's record, paper_1_transfer/results/_session_intervals.csv,
# written by paper_1_transfer/scripts/00_extract_participants.R:
#   1. manuscript_setup.R reads the record from the companion's results folder, and gives
#      NULL without it.
#   2. session_battery_sentence() and session_spacing_guard() print nothing without the
#      record. With a consistent record the sentence gives the Session 1 to 5 interval and
#      the guard is silent. The guard marks each typed phrase a median contradicts, at and
#      beyond the edges of each band, in one marker. A record that lacks the Session 1 to 5
#      row, another interval or a column, or a pair nobody attended, gives a marker and
#      never an error, as does a participant who attended the home sessions in reverse
#      order, whom the interval leaves out but the sentence's count includes.
#   3. The article calls each helper once, where the Participants paragraph and the Part A
#      Method expect it, the supplement calls neither, and every place the marker names
#      still types its phrase, with no other place typing one.
# Only the named definitions of manuscript_setup.R are evaluated, so nothing is rendered.
# LES_STORE points into tempdir(), so the records lie there and no results file of the
# repository is read or written. The documents are compared byte by byte, because the
# suite also runs in a C locale.
#
# Run from the project root:
#   Rscript --vanilla paper_2_plasticity/scripts/tests/test_session_spacing.R
# =============================================================================

suppressPackageStartupMessages(library(here))
tmp <- file.path(tempdir(), "p2_session_spacing_test")
unlink(tmp, recursive = TRUE)
dir.create(tmp, recursive = TRUE)
Sys.setenv(LES_STORE = file.path(tmp, "store"))
# paper1_results() with the store in tempdir(), LES_P2_COG_SESSIONS, and the shared helpers
# the spacing helpers call (.read_csv_if(), apa_num(), les_session_interval(),
# les_spacing_check(), les_days()).
invisible(capture.output(suppressPackageStartupMessages(suppressMessages({
  source(here::here("_shared", "R", "00_paths.R"))
  source(here::here("paper_2_plasticity", "scripts", "_config.R"))
  source(here::here("_shared", "R", "06_manuscript_helpers.R"))
}))))

ok <- function(cond, msg) {
  if (!isTRUE(cond)) stop("FAIL: ", msg, call. = FALSE)
  cat("PASS:", msg, "\n")
}
has <- function(x, pattern) grepl(pattern, x, fixed = TRUE)
# Evaluate the named top-level assignments of an R file, and nothing else in it. Returns the
# names found.
eval_named <- function(path, want, env = globalenv()) {
  got <- character()
  for (e in parse(path, keep.source = FALSE)) {
    if (is.call(e) && identical(e[[1]], as.name("<-")) && is.name(e[[2]]) &&
        as.character(e[[2]]) %in% want) {
      eval(e, env)
      got <- c(got, as.character(e[[2]]))
    }
  }
  got
}
setup <- here::here("paper_2_plasticity", "manuscript_setup.R")

# =============================================================================
# 1. Reading the record
# =============================================================================
record <- paper1_results("_session_intervals.csv")
ok(startsWith(record, file.path(tmp, "store")) &&
     endsWith(record, file.path("paper_1_transfer", "results", "_session_intervals.csv")),
   "the record is read from the companion's results folder, here in the temporary store")
want <- c(".p2_word", "sess_int_tbl", "session_battery_sentence", "session_spacing_guard")
ok(setequal(eval_named(setup, want), want), "the spacing helpers are defined in manuscript_setup.R")
ok(is.null(sess_int_tbl) && identical(session_battery_sentence(), "") &&
     identical(session_spacing_guard(), ""),
   "without the record both helpers print nothing")
ok(identical(as.numeric(LES_P2_COG_SESSIONS), c(1, 5)),
   "the battery's sessions, whose interval the sentence gives, are Sessions 1 and 5")

# A record as script 00 writes it: one row per pair, the Session 1 to 5 pair last.
rec <- data.frame(from_session = c(2L, 3L, 4L, 1L), to_session = c(3L, 4L, 6L, 5L),
                  n_participants = c(57L, 56L, 36L, 52L), median_days = c(7, 7, 141, 29),
                  q1_days = c(7, 7, 123, 26), q3_days = c(7, 8, 163, 33),
                  min_days = c(6, 5, 70, 21), max_days = c(14, 15, 218, 45))
utils::write.csv(rec, record, row.names = FALSE)
invisible(eval_named(setup, "sess_int_tbl"))
ok(identical(sess_int_tbl, utils::read.csv(record, stringsAsFactors = FALSE)),
   "with the record present the helpers read it")
# A table as the helpers would read it from a file, NA cells and column types included.
as_read <- function(t) {
  f <- file.path(tmp, "case.csv")
  utils::write.csv(t, f, row.names = FALSE)
  utils::read.csv(f, stringsAsFactors = FALSE)
}

# =============================================================================
# 2. The sentence and the guard
# =============================================================================
sentence <- paste0(" Among the 52 participants who attended both home sessions, Session 5 ",
                   "followed Session 1 by a median of 29 days (range 21--45).")
s <- session_battery_sentence()
ok(identical(s, sentence), "with a consistent record the sentence gives the Session 1 to 5 median and range")
ok(identical(session_spacing_guard(), ""), "the guard is silent while every median fits the typed spacing")
ok(all(charToRaw(s) < as.raw(0x80)) && !has(s, ";") &&
     length(strsplit(trimws(s), "\\s+")[[1]]) <= 25,
   "the sentence is ASCII (pandoc sets the en dash), has no semicolon and at most 25 words")

with_value <- function(from, col, value) {
  t <- rec; t[[col]] <- as.numeric(t[[col]]); t[[col]][t$from_session == from] <- value; as_read(t)
}
sess_int_tbl <- with_value(1, "median_days", 29.5)
ok(has(session_battery_sentence(), "by a median of 29.5 days (range 21--45)"),
   "a median that falls between two days is printed to one decimal")
sess_int_tbl <- with_value(1, "n_participants", 7)
ok(has(session_battery_sentence(), " Among the seven participants who attended both home sessions,"),
   "a count below ten is spelled out")
with_reversed <- function(from) { t <- rec; t$n_reversed <- 0L; t$n_reversed[t$from_session == from] <- 1L; as_read(t) }
sess_int_tbl <- with_reversed(1)
ok(identical(session_battery_sentence(),
             paste0(" **[Check: 1 participant(s) attended Session 5 before Session 1. The ",
                    "interval leaves them out, and the sentence must say so.]**")),
   "a participant who attended the home sessions in reverse order gives a marker")
sess_int_tbl <- with_reversed(3)
ok(identical(session_battery_sentence(), sentence),
   "a reversal in another pair leaves the sentence alone")
sess_int_tbl <- with_value(1, "median_days", 300)
ok(has(session_battery_sentence(), "a median of 300 days") && identical(session_spacing_guard(), ""),
   "the Session 1 to 5 interval, which no phrase types, does not enter the guard")

# The marker's frame: one marker, and the places it names.
places <- paste0("the session spacing typed here, in the note of the accuracy-trajectory figure, ",
                 "in the Discussion and in the note of the supplement's laboratory-phase figure")
off_marker <- function(off) paste0(" **[Check: ", places, " no longer describes the stored medians: ",
                                   off, ".]**")
for (from in c(2, 3)) {
  for (days in c(5, 9)) {
    sess_int_tbl <- with_value(from, "median_days", days)
    ok(identical(session_spacing_guard(), ""),
       sprintf("a step from Session %s of %s days still counts as one week", from, days))
  }
  for (days in c(4.5, 9.5, 14)) {
    sess_int_tbl <- with_value(from, "median_days", days)
    ok(identical(session_spacing_guard(),
                 off_marker(sprintf("one week from Session %s to Session %s (median %s)",
                                    from, from + 1, les_days(days)))),
       sprintf("a step from Session %s of %s days is flagged against 'one week apart'", from, days))
  }
}
for (days in c(122, 152, 152.1)) {
  sess_int_tbl <- with_value(4, "median_days", days)
  ok(identical(session_spacing_guard(), ""),
     sprintf("a retention interval of %s days still counts as about four and a half months", days))
}
# Just outside the band the months round to 4.0 or 5.0, so the marker gives the days too.
flagged <- c("60" = "60 days, 2.0 months", "121" = "121 days, 4.0 months",
             "121.5" = "121.5 days, 4.0 months", "153" = "153 days, 5.0 months")
for (days in names(flagged)) {
  sess_int_tbl <- with_value(4, "median_days", as.numeric(days))
  ok(identical(session_spacing_guard(),
               off_marker(sprintf("about four and a half months from Session 4 to Session 6 (median %s)",
                                  flagged[[days]]))),
     sprintf("a retention interval of %s days is flagged against 'about four and a half months', in days and months", days))
}
t <- rec; t$median_days <- c(12, 14, 75, 29); sess_int_tbl <- as_read(t)
ok(identical(session_spacing_guard(),
             off_marker(paste0("one week from Session 2 to Session 3 (median 12 days), one week ",
                               "from Session 3 to Session 4 (median 14 days) and about four and ",
                               "a half months from Session 4 to Session 6 (median 75 days, 2.5 months)"))) &&
     identical(session_battery_sentence(), sentence),
   "every band violated gives one marker naming the three medians, and the sentence stays")

# Records the helpers cannot use: a marker, never an error.
lack15 <- " **[Check: the stored session intervals lack the interval from Session 1 to Session 5.]**"
unchecked <- function(spans) {
  paste0(" **[Check: the stored session intervals lack the interval", if (grepl(" and ", spans)) "s",
         " ", spans, ", so ", places, " is unchecked.]**")
}
all3 <- "from Session 2 to Session 3, from Session 3 to Session 4 and from Session 4 to Session 6"
safe <- function(f) tryCatch(f(), error = function(e) "ERROR")
sess_int_tbl <- as_read(rec[rec$from_session != 1, ])
ok(identical(safe(session_battery_sentence), lack15) && identical(safe(session_spacing_guard), ""),
   "a record without the Session 1 to 5 row gives the sentence's marker, and the guard still checks")
sess_int_tbl <- as_read(rec[c(1:4, 4), ])
ok(identical(safe(session_battery_sentence), lack15), "a pair given twice is not printed")
sess_int_tbl <- as_read(rec[rec$from_session != 2, ])
ok(identical(safe(session_spacing_guard), unchecked("from Session 2 to Session 3")) &&
     identical(safe(session_battery_sentence), sentence),
   "a record without a training step leaves the spacing unchecked, in one marker")
sess_int_tbl <- as_read(rec[rec$from_session %in% c(3, 1), ])
ok(identical(safe(session_spacing_guard),
             unchecked("from Session 2 to Session 3 and from Session 4 to Session 6")),
   "the marker names every interval the record lacks")
t <- rec[rec$from_session != 2, ]; t$median_days[t$from_session == 4] <- 75; sess_int_tbl <- as_read(t)
ok(identical(safe(session_spacing_guard),
             paste0(" **[Check: ", places, " no longer describes the stored medians: about four ",
                    "and a half months from Session 4 to Session 6 (median 75 days, 2.5 months). Also, the ",
                    "stored session intervals lack the interval from Session 2 to Session 3.]**")),
   "a contradicted phrase and a missing interval are named in one marker")
for (col in names(rec)) {
  sess_int_tbl <- as_read(rec[setdiff(names(rec), col)])
  s <- safe(session_battery_sentence); g <- safe(session_spacing_guard)
  read <- !col %in% c("q1_days", "q3_days")
  ok(identical(s, if (read) lack15 else sentence) && identical(g, if (read) unchecked(all3) else ""),
     sprintf("a record without its %s column gives %s", col,
             if (read) "both markers and no error" else "no marker, since it is not read"))
}
# A pair nobody attended, as script 00 writes it: n_participants 0 and no statistics.
none <- function(from) {
  t <- rec; i <- t$from_session == from
  t$n_participants[i] <- 0L
  t[i, c("median_days", "q1_days", "q3_days", "min_days", "max_days")] <- NA
  as_read(t)
}
sess_int_tbl <- none(1)
ok(identical(safe(session_battery_sentence), lack15) && identical(safe(session_spacing_guard), ""),
   "nobody attending both home sessions gives the sentence's marker, not 'NA days'")
sess_int_tbl <- none(4)
ok(identical(safe(session_spacing_guard), unchecked("from Session 4 to Session 6")) &&
     identical(safe(session_battery_sentence), sentence),
   "nobody attending both sessions of a typed pair leaves the spacing unchecked")
sess_int_tbl <- with_value(1, "n_participants", 0)
ok(identical(safe(session_battery_sentence), lack15), "a count of 0 beside statistics is not printed either")
t <- rec; t$median_days <- as.character(t$median_days); t$median_days[2] <- "seven"
sess_int_tbl <- as_read(t)
ok(identical(safe(session_battery_sentence), sentence) &&
     identical(safe(session_spacing_guard), unchecked("from Session 3 to Session 4")),
   "a median that is not a number leaves its interval unchecked, and no error")
sess_int_tbl <- NULL

# =============================================================================
# 3. The documents
# =============================================================================
# The bytes of a document with its line breaks as spaces and runs of spaces squeezed, so
# that a phrase is found across a wrapped line.
doc_bytes <- function(p) {
  b <- readBin(p, "raw", file.size(p))
  b <- b[b != as.raw(0x0d)]
  b[b == as.raw(0x0a)] <- as.raw(0x20)
  b[!(b == as.raw(0x20) & c(FALSE, utils::head(b, -1) == as.raw(0x20)))]
}
# The number of times `phrase`, ASCII text, occurs in `bytes`, compared as bytes.
n_of <- function(bytes, phrase) {
  hits <- grepRaw(charToRaw(phrase), bytes, fixed = TRUE, all = TRUE)
  if (length(hits) == 1L && hits == -1L) 0L else length(hits)
}
art <- doc_bytes(here::here("paper_2_plasticity", "paper_2_neuroplasticity.qmd"))
sup <- doc_bytes(here::here("paper_2_plasticity", "supplement.qmd"))
ok(n_of(art, "session_battery_sentence()") == 1L &&
     n_of(art, "gives the observed durations.`r session_battery_sentence()` `r if (nzchar(minor_age()))") == 1L,
   "the article prints the sentence once, after the Participants paragraph's sentence on durations")
ok(n_of(art, "session_spacing_guard()") == 1L &&
     n_of(art, "(see the companion paper).`r session_spacing_guard()` Session was standardised") == 1L,
   "the article prints the guard once, after the Part A Method's sentence that types the spacing")
ok(n_of(sup, "session_battery_sentence") == 0L && n_of(sup, "session_spacing_guard") == 0L,
   "the supplement calls neither helper, since the article's marker names its figure note")
# The places the marker names, each with the phrase it types.
typed <- list(
  list(art, "Sessions 2 to 4 were one week apart, and Session 6, an unrehearsed retention test, came about four and a half months after Session 4"),
  list(art, "label: fig-accuracy-trajectory"),
  list(art, "an unrehearsed retention interval of about four and a half months, whereas Sessions 2 to 4 were one week apart"),
  list(art, "The final session also follows about four and a half months without exposure"),
  list(sup, "label: fig-s4-lab-phase-duration"),
  list(sup, "Sessions 2, 3 and 4 are training sessions, one week apart, and Session 6 is the retention session, about four and a half months after Session 4"))
for (tp in typed) {
  ok(n_of(tp[[1]], tp[[2]]) == 1L, sprintf("the place the marker names still holds '%s'", tp[[2]]))
}
ok(n_of(art, "one week") == 2L && n_of(art, "four and a half months") == 3L &&
     n_of(sup, "one week") == 1L && n_of(sup, "four and a half months") == 1L &&
     n_of(art, "four months") == 0L && n_of(sup, "four months") == 0L,
   "no other place in either document types 'one week' or the retention interval")

cat("\nAll session-spacing checks passed.\n")
