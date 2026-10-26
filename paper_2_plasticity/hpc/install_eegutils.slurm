#!/bin/bash
# =============================================================================
# install_eegutils.slurm  --  install the renv.lock commit of eegUtils from GitHub (ARC)
# -----------------------------------------------------------------------------
# eegUtils is no longer on CRAN for current R ("not available for this version of
# R"), so install.packages() from CRAN cannot find it. renv.lock pins eegUtils 0.8.0 at
# GitHub commit 2b2dbe123b1fabaac414aa0f62b8259194d40e5f, and this job installs that
# commit with remotes::install_github(). It does not use the maintainer's R-universe,
# which serves whatever it currently builds. The install is skipped when the installed
# copy already records that commit. The job exits non-zero, so SLURM marks it FAILED,
# when eegUtils is missing or at another commit afterwards. The SHA is typed here a
# second time and must be changed together with renv.lock.
#
# STANDALONE FALLBACK, not a prerequisite. The shared 00 installer
# (_shared/install_bayesian_dependencies.R) installs an unpinned eegUtils from R-universe,
# _shared/hpc/00_restore_environment.slurm restores the pinned one from renv.lock, and
# neither pipeline loads eegUtils: the resting-state step (03) reads the BrainVision
# ASCII exports in base R because eegUtils::import_raw() cannot read ASCII. The only
# remaining consumers are the reconnaissance scripts under
# _shared/hpc/reconnaissance/ and an optional check in check_arc_env.R. Use this
# script when 00 has already run and only eegUtils is missing or not at the pinned commit.
#   sbatch paper_2_plasticity/hpc/install_eegutils.slurm
# =============================================================================
#SBATCH --job-name=les_eegutils
#SBATCH --partition=short
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=4
#SBATCH --mem-per-cpu=4G
#SBATCH --time=01:00:00
#SBATCH -o paper_2_plasticity/hpc/logs/install_eegutils.out

source _shared/hpc/arc_env.sh
set -o errexit
set -o nounset
mkdir -p paper_2_plasticity/hpc/logs

Rscript -e '
  sha <- "2b2dbe123b1fabaac414aa0f62b8259194d40e5f"   # eegUtils RemoteSha in renv.lock
  installed_sha <- function() {
    if (!nzchar(system.file(package = "eegUtils"))) return(NA_character_)
    s <- utils::packageDescription("eegUtils")$RemoteSha
    if (is.null(s)) NA_character_ else s
  }
  if (identical(installed_sha(), sha)) {
    cat("eegUtils already installed at commit", sha, "\n")
  } else {
    if (!requireNamespace("remotes", quietly = TRUE))
      install.packages("remotes", repos = "https://cloud.r-project.org")
    tryCatch(remotes::install_github(paste0("craddm/eegUtils@", sha), upgrade = "never"),
             error = function(e) cat("github install failed:", conditionMessage(e), "\n"))
  }
  got <- installed_sha()
  cat("eegUtils:", if (is.na(got)) "MISSING or without a recorded commit" else
        paste(as.character(utils::packageVersion("eegUtils")), "at commit", got), "\n")
  if (!identical(got, sha)) quit(status = 1)
'
echo "eegUtils install attempt finished $(date)"
