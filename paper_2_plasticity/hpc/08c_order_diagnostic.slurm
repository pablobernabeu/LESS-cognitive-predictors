#!/bin/bash
# =============================================================================
# 08c_order_diagnostic.slurm  --  is the projpred ranking a candidate-order artefact?
# -----------------------------------------------------------------------------
# Runs 08c_projpred_order_diagnostic.R (ISSUES.md G13-01): for the pooled, gender and
# aperiodic reference models, (ties) the KL loss of each participant-level predictor added
# to the design scaffold, projected as the forward search projects it, and (order) the
# full-data forward search over the same candidate blocks in formula, reversed and
# permuted order. No cross-validation and no sampling; it reads the cached reference fits
# and writes CSVs under results/diagnostics/ in the store. Supplement S5 reads those tables
# once they are copied back (by hand, HPC_RUNBOOK.md section 2), so a rerun changes what
# it prints. After a refit, rerun both tests together, because S5 reads the two tables as
# one account of the same searches.
#
# The measured cost comes from HTC 8976038, which ran both tests on all three models in
# 23 h 23 min (sacct elapsed). Its log times the nine full-data searches at 61 to 159
# minutes each, about 19 hours in all (61 to 106 minutes for the gender model, 148 to 159
# for the pooled and aperiodic models), and the ties test at 9 to 36 s per candidate. Most
# of the remaining four hours went on loading the reference fits and building their latent
# reference models. The runtimes projpred prints in the log estimate only the remaining
# forward search, at under a minute to 48 minutes, and understate each varsel() call
# several-fold. The memory request matches 08's single-process cv_varsel footprint without
# its cvfits, and the batch step peaked at about 65 GiB of the 96 GiB requested (sacct
# MaxRSS). Its CPU time about equalled the elapsed time, so one of the four cores did the
# work.
#
#   sbatch --clusters=htc --account=educ-intract paper_2_plasticity/hpc/08c_order_diagnostic.slurm
#   sbatch --clusters=htc --account=educ-intract paper_2_plasticity/hpc/08c_order_diagnostic.slurm pooled ties
# (Standard QoS only -- never --qos=priority.)
# =============================================================================
#SBATCH --job-name=p2_projpred_orderdiag
#SBATCH --partition=long
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=4
#SBATCH --mem-per-cpu=24G
#SBATCH --time=3-00:00:00
#SBATCH -o paper_2_plasticity/hpc/logs/08c_order_diagnostic_%j.out

source _shared/hpc/arc_env.sh
set -o errexit
set -o nounset
mkdir -p paper_2_plasticity/hpc/logs

# The search settings are 08's (nclusters 20 from LES_PROJPRED_NDRAWS, ten folds for the
# fold-constancy guard), so the diagnostic searches the space the reported selections did.
export LES_PROJPRED_NFOLDS="${LES_PROJPRED_NFOLDS:-10}"

Rscript "paper_2_plasticity/scripts/08c_projpred_order_diagnostic.R" "$@" \
    > "paper_2_plasticity/hpc/logs/08c_order_diagnostic_${SLURM_JOB_ID}.Rout" 2>&1

echo "08c projpred order diagnostic finished $(date)"
