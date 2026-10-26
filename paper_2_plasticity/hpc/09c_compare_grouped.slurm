#!/bin/bash
# =============================================================================
# 09c_compare_grouped.slurm  --  participant-grouped K-fold comparison of the
# raw-band and aperiodic Part A reference models.
# -----------------------------------------------------------------------------
# Complements 09b, which compares the same two models by PSIS-LOO. That criterion
# leaves out one trial at a time, and the six predictors distinguishing the models
# are constant within a participant, so it is close to blind to what is being
# compared. This job leaves out whole participants instead. See the long note at
# the top of 09c_compare_aperiodic_grouped.R.
#
# COST, measured from real runs. K refits per model, two models per stratum, two strata:
# 40 brms refits at K = 10, run one after another with each refit's 4 chains concurrent.
#
# HTC 8826758 (16-17 September 2026, 49 participants) took 19 h 10 min: the pooled
# raw-band refits about 52 min each (8.75 h for ten), the pooled aperiodic ones about 42
# min (7 h), and the gender-only pair 12 and 9 min (2 h and 1.5 h). The pooled refits
# dominate; the August measurement of about an hour per refit ("Chain 1 finished in
# 3426.1 seconds") was of a pooled refit and overstated the gender ones about fivefold. Peak
# memory was 51 GB of the 128 GB requested; keeping each model's ten fits in memory long
# enough to check their convergence adds about a gigabyte.
#
# Two ways of underestimating that cost are easy to repeat, so both are recorded:
#   1. A resubmission of the Part A fitting job completes in about 18 minutes, which is
#      not the cost of fitting the Part A set: les_brm() uses file_refit = "on_change", so
#      such a run is almost entirely cache hits. A fresh fit of this model samples 32,000
#      post-warmup draws (4 chains, iter 10,000, warmup 2,000) over the 25,845
#      observations of the pooled common sample.
#   2. brms::kfold() refits through update(), which does NOT inherit les_brm()'s cores
#      setting and defaults to getOption("mc.cores", 1), so without the script's
#      options(mc.cores = LES_CHAINS) the chains run one after another, a fourfold cost.
#
# The CV refits deliberately keep the production sampler settings, so the models being
# cross-validated are exactly the models the manuscript reports. Lighter refits would be
# defensible for an elpd, which is a posterior expectation, but the comparison is easier to
# defend if nothing about the fits differs.
#
# 3 days against a measured 19 h leaves ample headroom. Raise LES_KFOLD_GROUPED_K only with
# the walltime raised to match. The script writes each stratum's row as soon as that
# stratum finishes, so a walltime kill during the second stratum does not destroy the
# first one's result; but each run rewrites the CSV from its own rows, so such a run leaves
# the file without the second stratum until a complete run replaces it.
#
# CACHES: each model's kfold is cached in _kfold_<model>.rds with the folds, a hash of the
# fitted model, the seed and the per-fold convergence rows, and is reused only when all
# three keys match. Caches written before October 2026 lack the model hash and the seed,
# so the first run of this version recomputes all 40 refits (about 19 h). That rerun is
# intended: the earlier refits were unseeded, and their convergence was never checked.
#
# PREREQUISITE: 09b must have cached the common-sample raw refits
# (<raw_id>_commonsample.rds). This job skips a stratum, with a message, if not.
#
# SUBMIT (standard QoS only -- never --qos=priority):
#   sbatch --clusters=htc --account=educ-intract paper_2_plasticity/hpc/09c_compare_grouped.slurm
# =============================================================================
#SBATCH --job-name=p2_grouped_cv
#SBATCH --partition=long
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=8
#SBATCH --mem-per-cpu=16G
#SBATCH --time=3-00:00:00
#SBATCH -o paper_2_plasticity/hpc/logs/09c_compare_grouped_%j.out

source _shared/hpc/arc_env.sh
set -o errexit
set -o nounset
mkdir -p paper_2_plasticity/hpc/logs

# Job-specific R log. A fixed log name is truncated by the next submission, which would
# destroy the previous run's timings, the very measurements that size this job. The slurm
# .out carries %j and the R log does too, so a failed run's evidence survives the attempt
# that replaces it.
Rscript "paper_2_plasticity/scripts/09c_compare_aperiodic_grouped.R" \
    > "paper_2_plasticity/hpc/logs/09c_compare_grouped_${SLURM_JOB_ID}.Rout" 2>&1

echo "Participant-grouped comparison finished at $(date)"
