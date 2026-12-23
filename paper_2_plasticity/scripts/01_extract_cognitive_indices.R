# =============================================================================
# paper_2_plasticity/scripts/01_extract_cognitive_indices.R
# Phase 3a -- Extract the executive-function / statistical-learning indices
#             (Stroop interference, digit span, ASRT learning) for Paper 2.
# =============================================================================
#
# WHAT THIS PRODUCES
# ------------------
# One tidy row per (participant x session) with the three cognitive indices, for
# the cognitive pre/post sessions (S1 baseline, S5 post), written to
# paper_2_plasticity/data_derived/cognitive_indices.rds. Linked to participant_lab_ID
# and language (Mini-English / Mini-Norwegian) via the participant key.
#
# RELATION TO THE LEGACY SCRIPTS
# ------------------------------
# The index formulas and the trimming thresholds come from the validated legacy scripts
#   data/importation and preprocessing/preprocess {Stroop, digit span,
#   alternating serial reaction time} task.R
# but those scripts are top-level, run-on-source, and hard-coded to Session 1.
# Paper 2 needs the SAME indices for BOTH S1 and S5, so the logic is refactored
# here into session-parameterised functions (the Paper-1 pattern: a fresh,
# unit-runnable extraction rather than sourcing fragile legacy code). The index
# formulas are the legacy ones:
#   * stroop_interference = mean RT(incongruent) - mean RT(congruent)
#   * digit_span          = sum(Correct) over digit-span response trials
#   * asrt_learning       = mean RT(low-prob) - mean RT(high-prob)
# So are the trimming thresholds (RT 50-5000 ms; >=50 obs Stroop / >=100 obs ASRT; 3 SD
# within cells; see _config.R). The digit-span and ASRT means average correct and
# incorrect responses alike, as in the legacy scripts.
#
# Three deliberate departures from the legacy scripts follow: the batch-priority
# de-duplication described next, scoring the Stroop on the test block alone (see the
# note above .les_drop_practice() below), and the Stroop's task-performance screen. The
# legacy Stroop script averaged correct and incorrect responses alike and checked nowhere
# that a participant did the task, which is to name the ink colour. Seven sessions did not
# (ISSUES.md G10-01). Four Session-1 participants responded to the word (73-98% of their
# incongruent responses gave the word's colour, against about 90% correct on congruent
# trials), and three sessions, two at Session 1 and one at Session 5, had low accuracy
# on both trial types. Their reaction-time difference still looked like an ordinary
# interference score, so they entered the index unflagged. The index is now scored on
# correct trials only, judged against the ink colour read from the stimulus name, and a
# session with incongruent accuracy below LES_P2_STROOP_MIN_ACC gets no score (see
# les_p2_stroop_trials()). LES_P2_STROOP_NO_SCREEN=1 restores the superseded rule under a
# "_stroop_noscreen" tag. The legacy Stroop script keeps the practice rows,
# because its response-zone filter selects them along with the test rows although its
# comment says practice trials are removed.
#
# DEPARTURE 1: BATCH-PRIORITY DE-DUPLICATION
# ------------------------------------------
# The Session-1 export folder mixes per-participant files ("<home ID> Stroop.csv") with
# batch files ("Stroop 1.csv") AND a duplicate "Mini English/" subfolder; at least
# one participant (lab ID 20) appears in BOTH a named and a numbered export. Reading all
# files would double-count that participant -- harmless for a mean (Stroop, ASRT) but
# WRONG for a sum (digit span). We therefore (a) list files NON-recursively, ignoring
# the "Mini English/" subfolder, and (b) apply a BATCH-PRIORITY rule: take every row of
# the numbered batch exports, then add rows from the named exports only for participants
# the batch does not cover, and finally `distinct()` to collapse identical re-exports.
# `distinct()` on its own is not enough, because the two export kinds differ in trailing
# metadata columns; see .les_read_bind() below. Any residual duplication stops the run:
# no participant may have more digit-span or Stroop test trials than the design holds
# (LES_P2_DS_TRIALS, LES_P2_STROOP_TEST_TRIALS in _config.R), and no participant may have
# two rows for one session in the indices file.
#
# USAGE
#   Rscript --vanilla paper_2_plasticity/scripts/01_extract_cognitive_indices.R
# =============================================================================

suppressPackageStartupMessages({
  source(here::here("_shared", "R", "00_paths.R"))
  source(here::here("_shared", "R", "03_data_manifest.R"))
  source(here::here("paper_2_plasticity", "scripts", "_config.R"))
  library(dplyr)
  library(tidyr)
  library(readr)
})

# --- File listing: non-recursive, so the duplicate "Mini English/" subfolder is
#     ignored; matches the legacy non-recursive list.files() ---------------------
# A missing session folder is a warning by default, and the indices file is then written
# without that session's rows, so a staging error in the data tree would surface only as
# pending markers in the manuscript. With LES_STRICT_INPUTS=1, an opt-in the cluster job
# documents, a missing folder for a session the design requires stops the run instead.
#   session  numeric scalar, the session number (folder "Session <n>")
#   pattern  character scalar, the file-name regular expression of one task
#            (LES_P2_COG_TASKS$<task>$pattern)
# Returns a character vector of full paths, empty when the folder is missing. Reads
# LES_STRICT_INPUTS. 10 and 11 call it as well.
.les_p2_files <- function(session, pattern) {
  dir <- cognitive_ef_path(paste0("Session ", session))
  if (!dir.exists(dir)) {
    msg <- paste0("Missing EF session folder: ", dir)
    if (session %in% LES_P2_COG_SESSIONS &&
        identical(Sys.getenv("LES_STRICT_INPUTS"), "1")) stop(msg, call. = FALSE)
    warning(msg)
    return(character(0))
  }
  list.files(dir, pattern = pattern, full.names = TRUE, recursive = FALSE)
}

# Read a task's exports with BATCH-PRIORITY participant de-duplication. The numbered
# "batch" exports (e.g. "Stroop 1.csv") are the systematic export; the per-participant
# "named" exports (e.g. "<home ID> Stroop.csv") are early individual extracts. A few
# participants (e.g. lab ID 20) appear in BOTH, so reading all files double-counts them --
# harmless for a mean but WRONG for the digit-span sum, and `distinct()` alone fails to
# collapse them because the two exports differ in trailing metadata columns. We therefore
# take all batch rows and add named-file rows ONLY for participants absent from the batch,
# then distinct() to collapse any identical re-exports.
#   files             character vector of export paths, from .les_p2_files()
#   task_pattern      character scalar, the task's file-name pattern; a file named
#                     "<pattern> <n>.csv" is a batch export
#   response_as_char  logical; TRUE reads `Response` as character, which the digit-span
#                     text entries need so that the batch and named files bind
# Returns NULL when `files` is empty, and otherwise a tibble of the raw export rows with
# the export's own column names. 10 and 11 call it as well.
.les_read_bind <- function(files, task_pattern, response_as_char = FALSE) {
  if (length(files) == 0) return(NULL)
  id_col   <- "Participant Public ID"
  is_batch <- grepl(paste0("^", task_pattern, " [0-9]+\\.csv$"), basename(files),
                    ignore.case = TRUE)
  read1 <- function(f) {
    d <- suppressWarnings(readr::read_csv(f, show_col_types = FALSE, progress = FALSE))
    if (response_as_char && "Response" %in% names(d)) d$Response <- as.character(d$Response)
    d
  }
  batch <- if (any(is_batch))  dplyr::bind_rows(lapply(files[is_batch],  read1)) else NULL
  named <- if (any(!is_batch)) dplyr::bind_rows(lapply(files[!is_batch], read1)) else NULL
  if (!is.null(batch) && !is.null(named) &&
      id_col %in% names(batch) && id_col %in% names(named)) {
    named <- named[!(named[[id_col]] %in% unique(batch[[id_col]])), , drop = FALSE]
  }
  dplyr::distinct(dplyr::bind_rows(batch, named))
}

# --- The Stroop index is scored on the test block only -------------------------
# The Gorilla export records the practice block in the same response zone as the test
# block, so a reader that selects on the zone alone picks up both. The practice
# responses are dropped here, which is what the other two indices already do: the ASRT
# reader keeps only triplets typed H or L, and a practice triplet carries neither, while
# the digit-span reader takes the scored response_text_entry trials, of which the design
# has 48. Dropping them also settles a disagreement inside this paper, because
# 10_extract_descriptives.R has always excluded practice when counting Stroop trials
# ("modal test trials/participant, excluding practice (expected 100)") while the index
# included them. It is the more reliable index as well: at Session 1 the Spearman-Brown
# corrected permutation split-half rises from .16 to .32 when practice is excluded, the
# other two indices being unaffected (results/_predictor_reliability_stroop_withpractice.csv
# against results/_predictor_reliability.csv, both written by
# 11_extract_predictor_reliability.R, which mirrors this reader so the two agree).
#
# LES_P2_STROOP_KEEP_PRACTICE=1 restores the earlier behaviour and writes its artefacts
# under a "_stroop_withpractice" tag, so the superseded index, which the first submitted
# drafts reported, stays reproducible without overwriting anything. The switch, its tag and
# the practice-row rule live in _config.R (les_p2_stroop_keep_practice(),
# les_p2_stroop_tag(), les_p2_stroop_is_practice()), so that 10 and 11 apply the same rule.
#
# .les_drop_practice() removes the practice rows from a Stroop export.
#   raw  data.frame of Stroop export rows, with the export's `Practice` and `display`
#        columns
# Returns `raw` without its practice rows, with a message giving the count. Stops when
# the export carries neither column: the practice rows could then not be told from the
# test block, and the index would silently revert to the with-practice scoring. 10 and
# 11 call it as well.
.les_drop_practice <- function(raw) {
  if (!any(c("Practice", "display") %in% names(raw))) {
    stop("[cog] the Stroop export has neither a `Practice` nor a `display` column, so its ",
         "practice rows cannot be told from the test block. Check the export's columns ",
         "before scoring the Stroop.", call. = FALSE)
  }
  prac <- les_p2_stroop_is_practice(raw)
  message("[cog] Stroop: dropping ", sum(prac), " practice rows")
  raw[!prac, , drop = FALSE]
}

# Stop when any participant has more export rows than the design holds, which only a
# duplicated export can produce (see DEPARTURE 1 in the header).
#   d      data.frame with participant_home_ID, one row per trial
#   max_n  integer, the design count (LES_P2_DS_TRIALS or LES_P2_STROOP_TEST_TRIALS)
#   what   character scalar naming the trials in the message
# Returns invisible NULL.
.les_stop_if_over_design <- function(d, max_n, what) {
  ids <- d$participant_home_ID[!is.na(d$participant_home_ID) & d$participant_home_ID != ""]
  n <- table(ids)
  over <- n[n > max_n]
  if (length(over)) {
    stop(sprintf("[cog] more %s trials than the design's %d for: %s. A participant is in two ",
                 what, max_n, paste(sprintf("%s (%d)", names(over), as.integer(over)),
                                        collapse = ", ")),
         "exports that de-duplication did not collapse; resolve it in the data tree.",
         call. = FALSE)
  }
  invisible(NULL)
}

# A blank `Correct` counts as incorrect, as in the legacy scripts. The digit-span sum adds
# only 1s. The Stroop scores its responses against the ink colour and does not read
# `Correct`, except under LES_P2_STROOP_NO_SCREEN=1, where a blank `Correct` only forms a
# 3 SD trim cell of its own. That is right for an export that leaves errors blank
# (Stroop 3.csv does) and wrong for one that leaves a trial unscored. Where the export
# carries an `Answer` column, the rows with a blank `Correct` are checked against it, and
# a blank row whose response matches its answer, which would be a correct trial counted as
# an error, raises a warning naming the count.
#   raw   data.frame of export rows with `Correct` and `Response`
#   what  character scalar naming the task in the messages
# Returns invisible NULL.
.les_check_blank_correct <- function(raw, what) {
  if (!all(c("Correct", "Response") %in% names(raw))) return(invisible(NULL))
  blank <- is.na(raw$Correct) | trimws(as.character(raw$Correct)) == ""
  if (!any(blank)) return(invisible(NULL))
  if (!"Answer" %in% names(raw)) {
    message(sprintf(paste0("[cog] %s: %d row(s) with a blank Correct, scored as incorrect (no ",
                           "Answer column to check them against)"), what, sum(blank)))
    return(invisible(NULL))
  }
  norm <- function(x) gsub("[[:space:]]", "", tolower(as.character(x)))
  match_answer <- blank & !is.na(raw$Response) & !is.na(raw$Answer) &
    norm(raw$Response) == norm(raw$Answer)
  message(sprintf("[cog] %s: %d row(s) with a blank Correct, scored as incorrect",
                  what, sum(blank)))
  if (any(match_answer)) {
    warning(sprintf(paste0("[cog] %s: %d row(s) with a blank Correct have a response equal ",
                           "to their Answer, so a correct trial may be scored as an error"),
                    what, sum(match_answer)), call. = FALSE)
  }
  invisible(NULL)
}

# =============================================================================
# Index 1: Stroop interference  =  mean RT(incongruent) - mean RT(congruent)
# =============================================================================
# The ink colour and the word of each Stroop trial, read from the stimulus file name. The
# task's 16 images are named <INK><word>.jpg with the ink in capitals ("REDgreen.jpg" is
# the word "green" printed in red), and the keyed answer is the ink. Responses are scored
# against the ink read here and not against the export's `Correct`, because spreadsheet row
# 114 (BLUEyellow.jpg) is keyed to the word, "yellow", which marks every ink response to
# that trial as an error, and congruency is read here too, rows 70 and 85 being coded
# the wrong way round (ISSUES.md G10-01).
#   stimulus  character vector of `Stimulus` values
# Returns a data.frame with columns ink and word, in lower case, one row per element. Stops
# on a name outside that scheme or a colour outside LES_P2_STROOP_COLOURS, so that a changed
# stimulus set cannot be scored silently.
.les_stroop_ink_word <- function(stimulus) {
  m <- regmatches(stimulus, regexec("^([A-Z]+)([a-z]+)\\.(jpg|jpeg|png)$", stimulus))
  ok <- lengths(m) == 4L
  if (!all(ok)) {
    stop("[cog] Stroop stimulus names outside the <INK><word>.jpg scheme: ",
         paste(utils::head(unique(stimulus[!ok]), 5), collapse = ", "), call. = FALSE)
  }
  ink  <- tolower(vapply(m, `[`, "", 2L))
  word <- vapply(m, `[`, "", 3L)
  bad <- setdiff(c(ink, word), LES_P2_STROOP_COLOURS)
  if (length(bad)) {
    stop("[cog] Stroop stimulus colours outside the task's four: ",
         paste(unique(bad), collapse = ", "), call. = FALSE)
  }
  data.frame(ink = ink, word = word, stringsAsFactors = FALSE)
}

# One session's Stroop trials as the index uses them, shared with
# 11_extract_predictor_reliability.R so that the split-half is computed on exactly these
# trials. The steps are:
#   1. Read the response rows of the test block (of both blocks under
#      LES_P2_STROOP_KEEP_PRACTICE=1).
#   2. Trim reaction times to LES_P2_RT_MIN-LES_P2_RT_MAX ms, and keep participants with
#      LES_P2_MIN_OBS_STROOP rows left.
#   3. Screen out a participant whose accuracy on incongruent trials, scored against the
#      ink colour over every test trial, is below LES_P2_STROOP_MIN_ACC.
#   4. Keep that participant's correct trials and trim them at LES_P2_SD_CUTOFF SD.
# Under LES_P2_STROOP_NO_SCREEN=1, steps 3 and 4 give way to the superseded rule: no
# screen, and the SD trim within participant by `Correct` over correct and incorrect trials
# alike.
#   files  character vector of one session's Stroop export paths (.les_p2_files())
# Returns a data.frame with participant_home_ID, rt and Congruency (a factor, "incongruent"
# and "congruent"), or NULL when `files` is empty. Without the switch it carries the screen
# as attribute "screen": one row per participant with test trials, giving n_window (rows
# left after step 2), acc_incongruent and word_incongruent (shares of incongruent trials
# answered with the ink and with the word), and screen. screen is "" when kept,
# "too_few_trials" (step 2), "responded_to_word" (at least half of the incongruent
# responses gave the word) or "low_accuracy". Without the switch, congruency is read from
# the stimulus, not from the export's code. Stops on more test rows than the design holds.
les_p2_stroop_trials <- function(files) {
  raw <- .les_read_bind(files, LES_P2_COG_TASKS$stroop$pattern)
  if (is.null(raw)) return(NULL)
  raw <- raw %>%
    rename(participant_home_ID = `Participant Public ID`,
           rt = `Reaction Time`, trial_number = `Trial Number`) %>%
    mutate(across(c(rt, trial_number), as.numeric)) %>%
    filter(`Zone Type` == "response_keyboard") %>%
    distinct()                                   # de-dup named-vs-numbered re-exports
  names(raw) <- make.names(names(raw), unique = TRUE)
  if (!les_p2_stroop_keep_practice()) {
    raw <- .les_drop_practice(raw)
    .les_stop_if_over_design(raw, LES_P2_STROOP_TEST_TRIALS, "Stroop test")
  }
  .les_check_blank_correct(raw, "Stroop")
  tidy <- function(d) {
    d %>%
      select(participant_home_ID, rt, Congruency) %>%
      drop_na(rt, Congruency) %>%
      mutate(Congruency = factor(Congruency, levels = c(0, 1),
                                 labels = c("incongruent", "congruent"))) %>%
      filter(!is.na(participant_home_ID), participant_home_ID != "")
  }
  sd_trim <- function(d) {
    d %>% group_modify(~ {
      m <- mean(.x$rt, na.rm = TRUE); s <- sd(.x$rt, na.rm = TRUE)
      .x %>% filter(rt > (m - LES_P2_SD_CUTOFF * s), rt < (m + LES_P2_SD_CUTOFF * s))
    }) %>% ungroup()
  }

  if (les_p2_stroop_no_screen()) {
    trimmed <- raw %>%
      filter(rt >= LES_P2_RT_MIN, rt <= LES_P2_RT_MAX) %>%
      group_by(participant_home_ID) %>% filter(n() >= LES_P2_MIN_OBS_STROOP) %>% ungroup() %>%
      group_by(participant_home_ID, Correct) %>% sd_trim()
    return(tidy(trimmed))
  }

  iw <- .les_stroop_ink_word(raw$Stimulus)
  resp <- tolower(trimws(as.character(raw$Response)))
  raw$ink_correct <- !is.na(resp) & resp == iw$ink
  raw$word_answer <- !is.na(resp) & resp == iw$word
  # Congruency is taken from the stimulus as well: spreadsheet rows 70 (BLUEblue.jpg, coded
  # incongruent) and 85 (GREENblue.jpg, coded congruent) carry the wrong code, one trial of
  # each cell for every participant.
  incong <- iw$ink != iw$word
  recoded <- sum(incong != (raw$Congruency %in% c(0, "0")))
  if (recoded) {
    message(sprintf(paste0("[cog] Stroop: %d trial(s) whose Congruency code disagrees with ",
                           "their stimulus, recoded from the stimulus"), recoded))
  }
  raw$Congruency <- ifelse(incong, 0, 1)
  raw$incongruent <- incong

  windowed <- raw %>% filter(rt >= LES_P2_RT_MIN, rt <= LES_P2_RT_MAX)
  n_win <- windowed %>% count(participant_home_ID, name = "n_window")
  screen <- raw %>%
    group_by(participant_home_ID) %>%
    summarise(acc_incongruent  = mean(ink_correct[incongruent]),
              word_incongruent = mean(word_answer[incongruent]), .groups = "drop") %>%
    left_join(n_win, by = "participant_home_ID") %>%
    mutate(n_window = dplyr::coalesce(n_window, 0L),
           screen = dplyr::case_when(
             n_window < LES_P2_MIN_OBS_STROOP          ~ "too_few_trials",
             acc_incongruent >= LES_P2_STROOP_MIN_ACC  ~ "",
             word_incongruent >= 0.5                   ~ "responded_to_word",
             TRUE                                      ~ "low_accuracy")) %>%
    filter(!is.na(participant_home_ID), participant_home_ID != "")
  kept <- screen$participant_home_ID[screen$screen == ""]

  trimmed <- windowed %>%
    filter(participant_home_ID %in% kept, ink_correct) %>%
    group_by(participant_home_ID) %>% sd_trim()
  out <- tidy(trimmed)
  attr(out, "screen") <- as.data.frame(screen)
  out
}

# One session's Stroop index per participant: the incongruent-minus-congruent mean reaction
# time over the trials les_p2_stroop_trials() keeps.
#   files  character vector of one session's Stroop export paths (.les_p2_files())
# Returns a tibble with participant_home_ID and stroop_interference (ms), one row per
# participant the index covers; empty when `files` is. Without LES_P2_STROOP_NO_SCREEN=1 it
# carries les_p2_stroop_trials()'s screen as attribute "screen", which the driver records
# (a join drops it, so it is read before the indices are joined).
les_p2_stroop <- function(files) {
  tr <- les_p2_stroop_trials(files)
  if (is.null(tr)) {
    return(tibble(participant_home_ID = character(), stroop_interference = double()))
  }
  idx <- tr %>%
    group_by(participant_home_ID, Congruency) %>%
    summarise(mean_rt = mean(rt, na.rm = TRUE), .groups = "drop") %>%
    pivot_wider(names_from = Congruency, values_from = mean_rt) %>%
    mutate(stroop_interference = incongruent - congruent) %>%
    select(participant_home_ID, stroop_interference)
  if (!is.null(attr(tr, "screen"))) attr(idx, "screen") <- attr(tr, "screen")
  idx
}
# =============================================================================
# Index 2: Digit span  =  sum of correct forward+backward response trials
# =============================================================================
# One session's digit-span score per participant: the number of response_text_entry
# trials scored correct, forward and backward together, a blank `Correct` counting as
# incorrect (see .les_check_blank_correct()).
#   files  character vector of one session's digit-span export paths (.les_p2_files())
# Returns a tibble with participant_home_ID, digit_span and .n_trials (the response trials
# read), one row per participant; empty when `files` is. Stops when a participant has more
# response trials than the design's LES_P2_DS_TRIALS, which would inflate the sum.
les_p2_digit_span <- function(files) {
  raw <- .les_read_bind(files, LES_P2_COG_TASKS$digit_span$pattern, response_as_char = TRUE)
  if (is.null(raw)) {
    return(tibble(participant_home_ID = character(), digit_span = double(),
                  .n_trials = integer()))
  }
  raw <- raw %>%
    rename(participant_home_ID = `Participant Public ID`, Zone.Type = `Zone Type`) %>%
    filter(Zone.Type == "response_text_entry") %>%
    distinct()                                   # CRITICAL for a sum: collapse re-exports
  names(raw) <- make.names(names(raw), unique = TRUE)
  .les_stop_if_over_design(raw, LES_P2_DS_TRIALS, "digit-span")
  .les_check_blank_correct(raw, "Digit span")
  raw %>%
    group_by(participant_home_ID) %>%
    summarise(digit_span = sum(Correct, na.rm = TRUE), .n_trials = n(), .groups = "drop") %>%
    filter(!is.na(participant_home_ID), participant_home_ID != "")
}

# =============================================================================
# Index 3: ASRT statistical learning  =  mean RT(low-prob) - mean RT(high-prob)
# =============================================================================
# One session's ASRT learning score per participant: the triplets classified H or L
# (practice triplets are neither), trimmed to LES_P2_RT_MIN-LES_P2_RT_MAX ms, kept only
# for participants with LES_P2_MIN_OBS_ASRT rows left, trimmed at LES_P2_SD_CUTOFF SD
# within participant, pattern/random trial, block and triplet type, then mean RT on L
# minus mean RT on H.
#   files  character vector of one session's ASRT export paths (.les_p2_files())
# Returns a tibble with participant_home_ID and asrt_learning (ms), one row per
# participant; empty when `files` is.
les_p2_asrt <- function(files) {
  raw <- .les_read_bind(files, LES_P2_COG_TASKS$asrt$pattern)
  if (is.null(raw)) return(tibble(participant_home_ID = character(), asrt_learning = double()))
  raw <- raw %>%
    rename(participant_home_ID = `Participant Public ID`, pattern_or_random = p_or_r) %>%
    mutate(pattern_or_random = case_when(pattern_or_random == "P" ~ "pattern_ASRT",
                                         pattern_or_random == "R" ~ "random_ASRT",
                                         TRUE ~ NA_character_),
           across(c(cumulative_RT, trial_number), as.numeric)) %>%
    filter(triplet_type %in% c("H", "L")) %>%
    drop_na(participant_home_ID, pattern_or_random, block, triplet_type, cumulative_RT) %>%
    distinct()

  trimmed <- raw %>%
    filter(cumulative_RT >= LES_P2_RT_MIN, cumulative_RT <= LES_P2_RT_MAX) %>%
    group_by(participant_home_ID) %>% filter(n() >= LES_P2_MIN_OBS_ASRT) %>% ungroup() %>%
    group_by(participant_home_ID, pattern_or_random, block, triplet_type) %>%
    group_modify(~ {
      m <- mean(.x$cumulative_RT, na.rm = TRUE); s <- sd(.x$cumulative_RT, na.rm = TRUE)
      .x %>% filter(cumulative_RT > (m - LES_P2_SD_CUTOFF * s),
                    cumulative_RT < (m + LES_P2_SD_CUTOFF * s))
    }) %>% ungroup()

  trimmed %>%
    group_by(participant_home_ID, triplet_type) %>%
    summarise(mean_RT = mean(cumulative_RT, na.rm = TRUE), .groups = "drop") %>%
    pivot_wider(names_from = triplet_type, values_from = mean_RT) %>%
    mutate(asrt_learning = L - H) %>%
    filter(!is.na(participant_home_ID), participant_home_ID != "") %>%
    select(participant_home_ID, asrt_learning)
}

# The record of the Stroop screen for the manuscript: per session, how many enrolled
# participants with Stroop test trials the index kept, and how many each rule removed. It
# holds counts only, never an identifier, because results/ is published.
#   screen    data.frame binding les_p2_stroop_trials()'s "screen" attribute over sessions,
#             with a session column
#   key_slim  the participant key's participant_home_ID and participant_lab_ID
# Writes paper2_results("_stroop_screen<tag>.csv"), the tag being les_p2_stroop_tag(),
# and returns the table invisibly.
.les_write_stroop_screen <- function(screen, key_slim) {
  enrolled <- unique(key_slim$participant_home_ID[!is.na(key_slim$participant_lab_ID)])
  s <- screen[screen$participant_home_ID %in% enrolled, , drop = FALSE]
  tab <- do.call(rbind, lapply(sort(unique(s$session)), function(sess) {
    x <- s[s$session == sess, , drop = FALSE]
    kept <- x$screen == ""
    data.frame(session = sess, min_accuracy = LES_P2_STROOP_MIN_ACC,
               n_with_test_trials = nrow(x),
               n_too_few_trials = sum(x$screen == "too_few_trials"),
               n_responded_to_word = sum(x$screen == "responded_to_word"),
               n_low_accuracy = sum(x$screen == "low_accuracy"),
               n_scored = sum(kept),
               min_accuracy_scored = if (any(kept)) min(x$acc_incongruent[kept]) else NA_real_,
               median_accuracy_scored = if (any(kept)) stats::median(x$acc_incongruent[kept]) else NA_real_,
               max_accuracy_screened = if (any(!kept & x$screen != "too_few_trials")) {
                 max(x$acc_incongruent[!kept & x$screen != "too_few_trials"])
               } else NA_real_)
  }))
  f <- paper2_results(paste0("_stroop_screen", les_p2_stroop_tag(), ".csv"))
  les_assert_readonly_data(f)
  utils::write.csv(tab, f, row.names = FALSE)
  message("[cog] Stroop screen: ", paste(sprintf("S%d kept %d, word %d, low accuracy %d, too few %d",
                                                 tab$session, tab$n_scored, tab$n_responded_to_word,
                                                 tab$n_low_accuracy, tab$n_too_few_trials),
                                         collapse = "; "), " -> ", f)
  invisible(tab)
}
# =============================================================================
# Driver: indices for every cognitive session, linked to the participant key
# =============================================================================
# Takes no arguments. Reads the participant key and the Stroop, digit-span and ASRT
# exports of every session in LES_P2_COG_SESSIONS, and joins the three indices by
# participant_home_ID and the key's participant_lab_ID and language. Rows the key cannot
# link are dropped. Stops if a lab ID has two rows for one session, which a participant
# registered under two home IDs would produce and which would double their weight in 02
# and 05. Writes paper2_derived("cognitive_indices<tag>.rds"), the tag being
# les_p2_stroop_tag(), and returns the table invisibly.
extract_cognitive_indices <- function() {
  key <- suppressWarnings(readr::read_csv(participant_key_csv(), show_col_types = FALSE,
                                          progress = FALSE))
  key_slim <- key %>%
    select(any_of(c("participant_home_ID", "participant_lab_ID", "language"))) %>%
    distinct()

  screens <- list()
  per_session <- lapply(LES_P2_COG_SESSIONS, function(sess) {
    st <- les_p2_stroop(.les_p2_files(sess, LES_P2_COG_TASKS$stroop$pattern))
    # The screen names participants, so it is taken off the index here: dplyr's joins keep
    # the first table's attributes, and it would otherwise be saved with the indices.
    if (!is.null(attr(st, "screen"))) {
      screens[[length(screens) + 1L]] <<- cbind(attr(st, "screen"), session = sess)
      attr(st, "screen") <- NULL
    }
    ds <- les_p2_digit_span(.les_p2_files(sess, LES_P2_COG_TASKS$digit_span$pattern))
    asr <- les_p2_asrt(.les_p2_files(sess, LES_P2_COG_TASKS$asrt$pattern))

    message(sprintf("[cog] Session %d: Stroop n=%d | digit span n=%d | ASRT n=%d",
                    sess, nrow(st), nrow(ds), nrow(asr)))
    # surface any participant whose digit-span trial count is a >1.5x-median outlier
    if (nrow(ds)) {
      med <- stats::median(ds$.n_trials)
      odd <- ds %>% filter(.n_trials > 1.5 * med)
      if (nrow(odd)) message("[cog]   digit-span trial-count outliers (possible residual dup): ",
                             paste(odd$participant_home_ID, collapse = ", "))
    }

    st %>%
      full_join(ds %>% select(-.n_trials), by = "participant_home_ID") %>%
      full_join(asr, by = "participant_home_ID") %>%
      mutate(session = sess)
  })

  indices <- bind_rows(per_session) %>%
    left_join(key_slim, by = "participant_home_ID") %>%
    relocate(participant_home_ID, participant_lab_ID, language, session)

  # Records whose Gorilla public ID has no entry in the participant key are dropped
  # at the source: they cannot be tied to an enrolled, consented participant, so they
  # must not enter any analysis (descriptives, reliability, or the Part B models,
  # whose z-scoring would otherwise absorb them). The raw exports contain three such
  # Session-1-only IDs; their nearest enrolled IDs sit at edit distance >= 3 of 5
  # characters, so they are not plausible typos of enrolled participants.
  unlinked <- indices %>% filter(is.na(participant_lab_ID))
  if (nrow(unlinked) > 0) {
    message("[cog] dropping ", nrow(unlinked),
            " row(s) with no enrolled-participant mapping (home IDs: ",
            paste(unique(unlinked$participant_home_ID), collapse = ", "), ")")
    indices <- indices %>% filter(!is.na(participant_lab_ID))
  }
  dup <- duplicated(indices[c("participant_lab_ID", "session")])
  if (any(dup)) {
    stop("[cog] more than one row for lab ID x session: ",
         paste(unique(sprintf("%s (S%s)", indices$participant_lab_ID[dup],
                              indices$session[dup])), collapse = ", "),
         ". Two home IDs map to one lab ID in the participant key; resolve it there.",
         call. = FALSE)
  }

  if (length(screens)) .les_write_stroop_screen(do.call(rbind, screens), key_slim)

  out <- paper2_derived(paste0("cognitive_indices", les_p2_stroop_tag(), ".rds"))
  les_assert_readonly_data(out)
  saveRDS(indices, out)
  message("[cog] wrote ", out, " (", nrow(indices), " participant x session rows)")
  invisible(indices)
}

# =============================================================================
# Entry point + validation
# =============================================================================
# Runs extract_cognitive_indices() and prints the participants per session, the
# non-missing count of each index and each index's range, for the job log.
.run <- function() {
  ind <- extract_cognitive_indices()
  cat("\n--- cognitive_indices.rds summary ---\n")
  print(ind %>% count(session, name = "n_participants"))
  cat("\nNon-missing per index x session:\n")
  print(ind %>% group_by(session) %>%
          summarise(stroop = sum(!is.na(stroop_interference)),
                    digit_span = sum(!is.na(digit_span)),
                    asrt = sum(!is.na(asrt_learning)),
                    unlinked_lab_ID = sum(is.na(participant_lab_ID)), .groups = "drop"))
  cat("\nIndex ranges (all sessions):\n")
  print(ind %>% summarise(
    stroop = sprintf("%.0f..%.0f ms", min(stroop_interference, na.rm = TRUE),
                     max(stroop_interference, na.rm = TRUE)),
    digit_span = sprintf("%.0f..%.0f", min(digit_span, na.rm = TRUE),
                         max(digit_span, na.rm = TRUE)),
    asrt = sprintf("%.0f..%.0f ms", min(asrt_learning, na.rm = TRUE),
                   max(asrt_learning, na.rm = TRUE))))
  message("[cog] done.")
}

if (sys.nframe() == 0L) .run()
