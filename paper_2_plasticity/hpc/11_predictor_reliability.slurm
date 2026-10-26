#!/bin/bash
# =============================================================================
# 11_predictor_reliability.slurm  --  split-half reliability of the three baseline
# cognitive predictors (ARC). Reads the Session 1 Gorilla exports and
# $LES_STORE/paper_2_plasticity/data_derived/cognitive_indices.rds, and writes
# $LES_STORE/paper_2_plasticity/results/_predictor_reliability.csv, the table behind
# the manuscript's predictor-reliability appendix. Light (CSV parsing and resampling).
# Submit AFTER 01, whose indices the script self-validates against.
# Submit: sbatch paper_2_plasticity/hpc/11_predictor_reliability.slurm
# =============================================================================
#SBATCH --job-name=p2_predrel
#SBATCH --partition=short
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=2
#SBATCH --mem-per-cpu=8G
#SBATCH --time=02:00:00
#SBATCH -o paper_2_plasticity/hpc/logs/11_predictor_reliability.out

source _shared/hpc/arc_env.sh
set -o errexit
set -o nounset
mkdir -p paper_2_plasticity/hpc/logs

# The two env knobs of the script itself (LES_REL_SPLITS, LES_REL_SEED) carry defaults
# that reproduce the reported table, so neither is exported here.
#
# The Stroop index is scored on the test block alone, as the other two indices are. The
# superseded index that included the practice block runs through the same job under
# LES_P2_STROOP_KEEP_PRACTICE=1, which tags its output and leaves the reported artefact
# alone; it needs the matching tagged indices file, so run 01 under the same switch
# first:
#   JID=$(sbatch --parsable --export=ALL,LES_P2_STROOP_KEEP_PRACTICE=1 \
#                paper_2_plasticity/hpc/01_extract_cognitive.slurm)
#   sbatch --dependency=afterok:$JID --export=ALL,LES_P2_STROOP_KEEP_PRACTICE=1 \
#          paper_2_plasticity/hpc/11_predictor_reliability.slurm
# The unscreened index (LES_P2_STROOP_NO_SCREEN=1, all trials, no task-performance screen;
# ISSUES.md G10-01) runs the same way, with that switch in place of the practice one.

# The variant writes its own log, so the two runs can be submitted side by side without
# one truncating the other's.
TAG=""
[ "${LES_P2_STROOP_KEEP_PRACTICE:-0}" = "1" ] && TAG="_stroop_withpractice"
[ "${LES_P2_STROOP_NO_SCREEN:-0}" = "1" ] && TAG="${TAG}_stroop_noscreen"

Rscript "paper_2_plasticity/scripts/11_extract_predictor_reliability.R" \
    > "paper_2_plasticity/hpc/logs/11_predictor_reliability${TAG}.Rout" 2>&1

echo "11 predictor reliability finished $(date)"
