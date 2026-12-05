# =============================================================================
# 14_extract_retest_materials.R
# -----------------------------------------------------------------------------
# PURPOSE
# Records whether the cognitive tasks at Session 5 ran the materials of Session 1
# (ISSUES.md R2-65), for the Method's account of the retest. For each task it gives the
# Gorilla task version and the stimulus spreadsheet at each session. For the ASRT, whose
# exports carry no spreadsheet, it compares each participant's pattern sequence across the
# two sessions. A pattern sequence is a cycle of the four positions ('2134' repeats as
# 2-1-3-4-2-1-3-4...), so two sequences that are rotations of each other ('2134' and
# '1342') give the same pattern and count as the same sequence.
#
# INPUTS (read-only)
#   cognitive_ef_path("Session 1") and cognitive_ef_path("Session 5")
#       Gorilla exports of the Stroop, digit-span and ASRT tasks, read with the readers
#       of 01_extract_cognitive_indices.R (batch exports take priority over named ones).
#       Only the task version, the spreadsheet, and for the ASRT the participant ID, the
#       triplet type and the sequence are used.
#   participant_key_csv()
#       links Gorilla public IDs to enrolled participants. As in step 01, records the key
#       cannot link are left out.
# The ASRT comparison covers the participants with an ASRT learning score
# (les_p2_asrt()) at both sessions, the participants whose change Part B models. Their
# scored trials (high- and low-probability triplets) give the sequence of each session.
# A participant whose exports at one session hold more than one sequence (a restarted
# run) is counted as having the same sequence only when the two sessions hold the same
# set, and as partly the same when the sets overlap.
#
# OUTPUT
#   paper_2_plasticity/results/_retest_materials.csv
#       one row per task: task, task_version_s1, task_version_s5, spreadsheet_s1,
#       spreadsheet_s5 (several values joined with ';', empty for the ASRT), and for the
#       ASRT n_both, n_same_sequence, n_partly_same_sequence and n_different_sequence
#       (empty for the other tasks). Nothing participant-level is written.
#
# USAGE (from the project root; a few minutes)
#   Rscript paper_2_plasticity/scripts/14_extract_retest_materials.R
# or on the cluster
#   sbatch --clusters=htc --account=educ-intract --partition=short --time=00:20:00 \
#     --mem=8G --wrap "source _shared/hpc/arc_env.sh && \
#     Rscript paper_2_plasticity/scripts/14_extract_retest_materials.R"
# =============================================================================

suppressPackageStartupMessages({
  library(here)
  library(dplyr)
  source(here::here("_shared", "R", "00_paths.R"))
  source(here::here("paper_2_plasticity", "scripts", "_config.R"))
  # The readers and the ASRT scorer; the script runs only when executed directly.
  source(here::here("paper_2_plasticity", "scripts", "01_extract_cognitive_indices.R"))
})

# A four-position sequence rotated to start at its smallest position, so that rotations
# of one cycle compare equal. Other strings are returned unchanged.
.les_p2_cycle <- function(s) {
  vapply(s, function(x) {
    ch <- strsplit(x, "", fixed = TRUE)[[1]]
    if (length(ch) != 4L) return(x)
    k <- which.min(ch)
    paste(c(ch[k:4], ch[seq_len(k - 1L)]), collapse = "")
  }, character(1), USE.NAMES = FALSE)
}

# Compares two sessions' sets of sequences per participant: "same" when the sets are
# equal, "partly" when they overlap, "different" otherwise.
#   s1, s5  named lists of character vectors (canonical sequences), named by participant
.les_p2_sequence_match <- function(s1, s5) {
  ids <- intersect(names(s1), names(s5))
  vapply(ids, function(id) {
    a <- unique(s1[[id]]); b <- unique(s5[[id]])
    if (setequal(a, b)) "same" else if (length(intersect(a, b))) "partly" else "different"
  }, character(1))
}

.les_p2_values <- function(x) {
  x <- sort(unique(as.character(x[!is.na(x) & nzchar(as.character(x))])))
  paste(x, collapse = ";")
}

extract_retest_materials <- function() {
  key <- suppressWarnings(readr::read_csv(participant_key_csv(), show_col_types = FALSE,
                                          progress = FALSE))
  linked <- unique(as.character(key$participant_home_ID))
  rows <- lapply(names(LES_P2_COG_TASKS), function(task) {
    pat <- LES_P2_COG_TASKS[[task]]$pattern
    # As in step 01, the digit-span Response column is read as text, since its type differs
    # between exports.
    raw <- lapply(c(1, 5), function(s) .les_read_bind(.les_p2_files(s, pat), pat,
                                                      response_as_char = task == "digit_span"))
    ver <- vapply(raw, function(d) .les_p2_values(d$`Task Version`), character(1))
    sheet <- vapply(raw, function(d) if ("Spreadsheet" %in% names(d)) .les_p2_values(d$Spreadsheet) else "",
                    character(1))
    out <- data.frame(task = task, task_version_s1 = ver[1], task_version_s5 = ver[2],
                      spreadsheet_s1 = sheet[1], spreadsheet_s5 = sheet[2],
                      n_both = NA_integer_, n_same_sequence = NA_integer_,
                      n_partly_same_sequence = NA_integer_, n_different_sequence = NA_integer_,
                      stringsAsFactors = FALSE)
    if (task == "asrt") {
      scored <- lapply(c(1, 5), function(s) {
        ids <- les_p2_asrt(.les_p2_files(s, pat))$participant_home_ID
        intersect(ids, linked)
      })
      seqs <- lapply(raw, function(d) {
        d <- d[d$triplet_type %in% c("H", "L") & !is.na(d$sequence) &
                 nzchar(as.character(d$sequence)), , drop = FALSE]
        split(.les_p2_cycle(as.character(d$sequence)), d$`Participant Public ID`)
      })
      both <- intersect(scored[[1]], scored[[2]])
      m <- .les_p2_sequence_match(seqs[[1]][intersect(both, names(seqs[[1]]))],
                                  seqs[[2]][intersect(both, names(seqs[[2]]))])
      if (length(m) != length(both)) {
        stop("[retest] ", length(both) - length(m), " participant(s) with an ASRT score at both ",
             "sessions have no sequence in the exports of one of them.", call. = FALSE)
      }
      out$n_both <- length(both)
      out$n_same_sequence <- sum(m == "same")
      out$n_partly_same_sequence <- sum(m == "partly")
      out$n_different_sequence <- sum(m == "different")
    }
    out
  })
  tbl <- do.call(rbind, rows)
  path <- paper2_results("_retest_materials.csv")
  les_assert_readonly_data(path)
  utils::write.csv(tbl, path, row.names = FALSE, na = "")
  message("[retest] wrote ", path)
  print(tbl, row.names = FALSE)
  invisible(tbl)
}

if (sys.nframe() == 0L) extract_retest_materials()
