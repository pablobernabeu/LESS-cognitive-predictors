#!/bin/bash
# =============================================================================
# 08_projpred.slurm  --  Projection-predictive variable selection for Part A
# -----------------------------------------------------------------------------
# Runs projpred::cv_varsel on the cached Part A reference fits
# (p2_predictive_trajectory + p2_predictive_trajectory_gender, or the strata named on
# the command line), with PARTICIPANT-GROUPED K-fold CV and validate_search=TRUE.
#
# COST NOTE -- this is the heaviest Paper 2 job. validate_search=TRUE repeats the
# WHOLE forward search inside EVERY fold, and each search step projects the
# reference posterior onto a submodel of a trial-level Bernoulli model (tens of
# thousands of rows). Cost ~ nfolds x nterms x per-projection, and it is borne almost
# entirely by cv_varsel, which 08_projpred_selection.R runs SEQUENTIALLY: every parallel
# cv_varsel backend it tried either exhausted memory or deadlocked (see the note on
# parallelism in that script). Hence long-partition wall time. The allocation's cores are
# used by the one step that does run in parallel: the four chains of each of the K
# reference refits inside run_cvfun, which run concurrently through mc.cores =
# LES_PROJPRED_CORES while the folds themselves run one after another.
#
# The reference fits themselves are RELOADED (brms file= cache) and never re-sampled here.
# The K fold refits inside run_cvfun do sample, but only once per reference fit: they are
# cached to <model_id>_cvfits.rds with a stamp of the fit, folds and seed they were built
# from, so a resubmission against the same reference fit goes straight to the projections
# and a refitted reference model gets fresh refits.
#
# Submit AFTER 04 has produced the reference fits:
#   sbatch --clusters=htc --account=educ-intract paper_2_plasticity/hpc/08_projpred.slurm
# (Standard QoS only -- never --qos=priority. See paper_2_plasticity/hpc/README.md.)
# =============================================================================
#SBATCH --job-name=p2_projpred
#SBATCH --partition=long
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=6
#SBATCH --mem-per-cpu=28G
# Wall time. Path length is set per reference model in 08_projpred_selection.R
# (.les_nterms_for): projpred's default cap of 19 terms for the pooled and aperiodic
# models, the full candidate set for the gender-agreement model, which is how the
# reported paths were run. LES_PROJPRED_NTERMS, if exported, overrides it for every model
# in the job. Measured, September 2026, one stratum per job: pooled 3 d 11 h (HTC
# 8826760: about 15 h of run_cvfun refits, then 68 h of cv_varsel), gender 22 h (8826761:
# 3 h of refits, 19 h of cv_varsel), aperiodic 1 d 19 h with its refits cached (8910229).
# Seven days covers the pooled and gender strata together, with the refits redone.
#SBATCH --time=7-00:00:00
#SBATCH -o paper_2_plasticity/hpc/logs/08_projpred.out

# Memory: the peak is cv_varsel's, not the refits': 128 GB for the pooled model
# (8826760) and 113-118 GB for the aperiodic one even with its refits cached
# (8826762, 8910229). 6 cores x 28G = 168G leaves headroom for it. Earlier runs OOM'd
# because a parallel cv_varsel gave every worker its own copy of the reference model +
# K-fold cvfits; cv_varsel is now sequential.

source _shared/hpc/arc_env.sh
set -o errexit
set -o nounset
mkdir -p paper_2_plasticity/hpc/logs

# The chains of each run_cvfun refit run concurrently over this many cores (mc.cores).
# cv_varsel ignores it and runs sequentially.
export LES_PROJPRED_CORES="${SLURM_CPUS_PER_TASK:-6}"
# Ten participant-grouped folds by default, the same default as 09_aperiodic_model.slurm,
# so the raw-band and aperiodic selections partition at the same granularity. The script
# records the count it used in <model>_projpred_summary.rds and prints it to the log.
export LES_PROJPRED_NFOLDS="${LES_PROJPRED_NFOLDS:-10}"
# The search's clustered draws (20) and the evaluation draws (400) are set in the script
# alone, overridable with LES_PROJPRED_NDRAWS and LES_PROJPRED_NDRAWS_PRED, and both are
# written into every path CSV and summary.

# Forward any arguments through to the script, which accepts "pooled", "gender",
# "aperiodic" and "aperiodic_gender" and runs the pooled and gender strata when given
# none. Without this the slurm file could only ever run the full set, so a single missing
# stratum could not be filled in without re-running the ones that already exist -- and at
# one to three days per reference model that is the difference between a job that
# finishes and one that hits its wall part-way through.
#   sbatch paper_2_plasticity/hpc/08_projpred.slurm gender
STRATA=("$@")
# Build the log suffix in its own step: a nested substitution inside ${x:+...} is not
# applied, so joining the array there leaves a space in the filename when more than
# one stratum is given.
LOG_SUFFIX=""
if [ "${#STRATA[@]}" -gt 0 ]; then
  LOG_SUFFIX="_$(IFS=_; echo "${STRATA[*]}")"
fi
echo "[08] strata requested: ${STRATA[*]:-<all>}"
Rscript "paper_2_plasticity/scripts/08_projpred_selection.R" "${STRATA[@]}" \
    > "paper_2_plasticity/hpc/logs/08_projpred${LOG_SUFFIX}.Rout" 2>&1

echo "08 projpred selection finished $(date)"
