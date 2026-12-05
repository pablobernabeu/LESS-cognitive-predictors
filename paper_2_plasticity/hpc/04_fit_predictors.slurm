#!/bin/bash
# =============================================================================
# 04_fit_predictors.slurm  --  Part A: joint trajectory model (pooled + gender-only, ARC)
# Fits the Bernoulli multilevel model relating the judgement-accuracy trajectory to the
# baseline cognitive and resting-state EEG predictors. Runs BOTH the pooled and the
# gender-only sensitivity fits. 4 chains x 2 within-chain threads = 8 CPUs. The script
# stops when 03's resting_state_eeg.rds is absent rather than fit a cognitive-only model
# under the reported id, and it rewrites results/_provenance.csv only when a model
# actually sampled (a fit reloaded unchanged from its cache leaves the record alone).
# Submit AFTER 01 + 02 + 03:  sbatch paper_2_plasticity/hpc/04_fit_predictors.slurm
# =============================================================================
#SBATCH --job-name=p2_fit_partA
#SBATCH --partition=long
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=8
#SBATCH --mem-per-cpu=12G
#SBATCH --time=3-00:00:00
#SBATCH -o paper_2_plasticity/hpc/logs/04_fit_predictors.out

source _shared/hpc/arc_env.sh
set -o errexit
set -o nounset
mkdir -p paper_2_plasticity/hpc/logs

export LES_THREADS_PER_CHAIN=2   # 4 chains x 2 = 8 CPUs

# Variant fits write their own logs so a sensitivity run never overwrites the mainline
# fit log, and any arguments given to sbatch are passed through to the script, which is
# how a single stratum is selected (e.g. `sbatch ... 04_fit_predictors.slurm gender`).
# With no variant variable set and no arguments both are empty, so an unadorned
# submission behaves exactly as it did before. The log tag spells and orders its suffixes
# as the artefact tags do (slow bound, then IAF, then signal detection, then prior; see
# fit_paper2_partA in the script). The slow-bound variant (LES_P1_ACC_RT_SLOW=1, tag
# "_rtslow") reads learning_trajectory_rtslow.rds, which 02 writes under the same switch.
#
# The signal-detection variant (LES_P2_SDT=1, artefact tag "_sdt") adds each trial's
# grammaticality and its interactions, which roughly doubles the fixed effects. Submit it
# with the provenance guard, since this stage rewrites results/_provenance.csv when it
# samples:
#   sbatch --clusters=htc --account=educ-intract \
#          --export=ALL,LES_P2_SDT=1,LES_PROVENANCE_SKIP=1 \
#          paper_2_plasticity/hpc/04_fit_predictors.slurm
TAG=""
[ "${LES_P1_ACC_RT_SLOW:-}" = "1" ] && TAG="${TAG}_rtslow"
[ "${LES_P2_IAF_RESOLVED:-}" = "1" ] && TAG="${TAG}_iafres"
[ "${LES_P2_SDT:-}" = "1" ] && TAG="${TAG}_sdt"
[ "${LES_PRIOR_SET:-}" = "weak" ] && TAG="${TAG}_weakprior"
# Stratum arguments are appended too, so that a run of one stratum (for example the
# aperiodic fits, submitted beside the mainline run) cannot truncate the mainline log.
# As in 08_projpred.slurm, the suffix is built in its own step.
if [ "$#" -gt 0 ]; then
  TAG="${TAG}_$(IFS=_; echo "$*")"
fi

Rscript "paper_2_plasticity/scripts/04_fit_brms_predictors.R" "$@" \
    > "paper_2_plasticity/hpc/logs/04_fit_predictors${TAG}.Rout" 2>&1

echo "04 fit Part A finished $(date)"
