#!/bin/bash
# =============================================================================
# 02_extract_trajectory.slurm  --  longitudinal learning-outcome dataset (ARC)
# Reads the lab-session behavioural logs (reusing Paper 1's validated extractor) and
# writes $LES_STORE/paper_2_plasticity/data_derived/learning_trajectory.rds
# (judgement accuracy + baseline cognition). It calls the Paper 1 extractor with
# write_side_files = FALSE, so it writes none of Paper 1's results files; Paper 1's own
# 00_descriptives job writes those. Deploy 02_extract_accuracy.R (which defines the
# argument) with the script that passes it.
# Submit: sbatch paper_2_plasticity/hpc/02_extract_trajectory.slurm
# =============================================================================
#SBATCH --job-name=p2_extract_traj
#SBATCH --partition=short
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=2
#SBATCH --mem-per-cpu=8G
#SBATCH --time=02:00:00
#SBATCH -o paper_2_plasticity/hpc/logs/02_extract_trajectory.out

source _shared/hpc/arc_env.sh
set -o errexit
set -o nounset
mkdir -p paper_2_plasticity/hpc/logs

# Paper 1's diversity switch changes only a column this script drops, but under it the
# extractor also writes _diversity-tagged Paper 1 side files, which this job has no
# business producing. Paper 1's 00_descriptives.slurm unsets it for the same reason. The
# unscreened switch would change the trials, and the R script refuses it. Paper 1's
# slow-bound switch (LES_P1_ACC_RT_SLOW=1) is the one screen this job honours: it writes
# learning_trajectory_rtslow.rds for the Part A sensitivity fits, and leaves the reported
# trajectory alone.
unset LES_P1_ACC_DIVERSITY LES_P1_ACC_RT_SCREEN LES_P1_ACC_NO_RT_SCREEN
TAG=""
[ "${LES_P1_ACC_RT_SLOW:-0}" = "1" ] && TAG="_rtslow"

Rscript "paper_2_plasticity/scripts/02_extract_learning_trajectory.R" \
    > "paper_2_plasticity/hpc/logs/02_extract_trajectory${TAG}.Rout" 2>&1

echo "02 extract trajectory finished $(date)"
