# =============================================================================
# 13_extract_task_durations.R
# -----------------------------------------------------------------------------
# PURPOSE
# Observed participant-level durations for the home tasks and lab-session phases.
# The artefacts are shared with Paper 1 because the two manuscripts describe the same
# study cohort and session protocol. The work is done by
# les_write_task_duration_artifacts() in _shared/R/07_task_durations.R, which this
# script sources and calls.
#
# INPUTS (read-only)
#   cognitive_ef_path("Session 1") and cognitive_ef_path("Session 5")
#       Gorilla exports of the Stroop, digit span and serial reaction time tasks,
#       batch and named exports alike. Only "Participant Public ID" and
#       "UTC Timestamp" are read.
#   behavioural_lab_path("Session <n>") for Sessions 2, 3, 4 and 6
#       OpenSesame logfiles, from which the time_ phase markers are read.
#   participant_key_csv()
#       the participant key, which links home IDs, lab IDs and mini-language.
# Where a folder or file is absent from disk, as in the sparse checkout used for
# rendering, the reader lists and reads the same path from the HEAD commit through git
# (see the header of _shared/R/07_task_durations.R), so git must then be on the PATH.
#
# OUTPUTS (the same two tables go to both papers)
#   paper_1_transfer/results/_task_durations_home.csv
#   paper_2_plasticity/results/_task_durations_home.csv
#       one row per participant x session x task, with duration_min and n_events. No
#       start or end time is written, for the reason given in
#       les_extract_home_task_durations().
#   paper_1_transfer/results/_task_durations_lab.csv
#   paper_2_plasticity/results/_task_durations_lab.csv
#       one row per participant x session x phase, with start_ms and end_ms (offsets
#       within the session), duration_min, boundary and source_file.
# Both manuscripts read their own copies, and neither runs this step at render time.
# The columns are described in _shared/R/codebook_descriptions.csv.
#
# USAGE (from the project root)
#   Rscript paper_2_plasticity/scripts/13_extract_task_durations.R
# or on the cluster
#   sbatch --clusters=htc --account=educ-intract \
#       paper_2_plasticity/hpc/13_extract_task_durations.slurm
# =============================================================================

suppressPackageStartupMessages({
  source(here::here("_shared", "R", "00_paths.R"))
  source(here::here("_shared", "R", "03_data_manifest.R"))
  source(here::here("_shared", "R", "07_task_durations.R"))
  library(dplyr)
  library(readr)
})

les_write_task_duration_artifacts()
