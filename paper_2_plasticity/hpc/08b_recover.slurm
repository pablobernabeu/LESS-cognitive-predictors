#!/bin/bash
# =============================================================================
# 08b_recover.slurm  --  Recover projpred path CSV + summary from cached varsel
# -----------------------------------------------------------------------------
# Post-processing ONLY: loads each <model>_projpred_varsel.rds (already computed by
# the multi-day sequential cv_varsel runs) and re-extracts the solution-path CSV +
# summary with 08's helpers, then re-pools _projpred_path.csv. No CV, no sampling. It
# covers the pooled, gender and aperiodic selections, loading one varsel object at a time
# (8-9 GB on disk for the pooled and aperiodic ones), so memory is sized for the largest
# and the wall time for reading all three; the July run, which read two, took minutes.
#
#   sbatch --clusters=htc --account=educ-intract paper_2_plasticity/hpc/08b_recover.slurm
# (Standard QoS only -- never --qos=priority.)
# =============================================================================
#SBATCH --job-name=p2_projpred_recover
#SBATCH --partition=short
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=4
#SBATCH --mem-per-cpu=40G
#SBATCH --time=02:00:00
#SBATCH -o paper_2_plasticity/hpc/logs/08b_recover.out

source _shared/hpc/arc_env.sh
set -o errexit
set -o nounset
mkdir -p paper_2_plasticity/hpc/logs

Rscript "paper_2_plasticity/scripts/08b_recover_projpred_path.R" \
    > "paper_2_plasticity/hpc/logs/08b_recover.Rout" 2>&1

echo "08b projpred path recovery finished $(date)"
