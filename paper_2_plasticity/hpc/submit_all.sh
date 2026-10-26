#!/bin/bash
# =============================================================================
# submit_all.sh  --  submit the Paper 2 Bayesian pipeline with SLURM afterok chaining.
# -----------------------------------------------------------------------------
# Stage graph:
#   01 extract cognitive --\
#   02 extract trajectory --+--> 04 fit Part A (predictive) --\
#   03 extract rs-EEG ------/      01 ----------> 05 fit Part B -+--> 06 summaries
#
# 04 fits the cognitive and Session-2 resting-state predictors together and stops when 03's
# resting_state_eeg.rds is absent, rather than fit a cognitive-only model under the
# reported id, so it waits for 03. LES_SKIP_RSEEG=1 skips 03 when its output is already in
# the store. 05 fits cognition only: there is no Session-6 resting-state recording to pair
# with Session 2.
#
# Usage:
#   bash paper_2_plasticity/hpc/submit_all.sh                # assumes deps present
#   bash paper_2_plasticity/hpc/submit_all.sh with_restore   # restore the pinned
#                                                            # environment first
#   bash paper_2_plasticity/hpc/submit_all.sh with_install   # bootstrap an unpinned
#                                                            # library first
#
# `with_restore` chains the pipeline on _shared/hpc/00_restore_environment.slurm, which
# runs renv::restore() against renv.lock and installs the pinned CmdStan; it is the
# reproduction route. `with_install` chains on 00_install_dependencies.slurm, which
# bootstraps a library from CRAN where none exists and pins nothing.
#
# Three environment settings, the first two with the values this project actually uses:
#   LES_CLUSTER   cluster to submit to        (default htc)
#   LES_ACCOUNT   account to charge           (default educ-intract)
#   LES_SKIP_RSEEG=1  do not resubmit stage 03, so 04 starts without waiting for it. 03
#                 rewrites data_derived/resting_state_eeg.rds, which 04 reads, so skip it
#                 only when that file is in the store and the recordings have not
#                 changed, which is whenever the reason for re-running is anything
#                 downstream of them.
# Set LES_CLUSTER to an empty string to submit to the site default instead, which is
# what this script did before the setting existed.
# =============================================================================
set -o errexit
set -o nounset

HPC_DIR="paper_2_plasticity/hpc"
mkdir -p "${HPC_DIR}/logs"

LES_CLUSTER="${LES_CLUSTER-htc}"
LES_ACCOUNT="${LES_ACCOUNT-educ-intract}"
CLUSTER_ARGS=""
if [[ -n "${LES_CLUSTER}" ]]; then
  CLUSTER_ARGS="--clusters=${LES_CLUSTER} --account=${LES_ACCOUNT}"
fi

# With --clusters, sbatch --parsable returns "<jobid>;<cluster>" rather than a bare
# number, and a dependency spec will not take the suffix, so it is trimmed here. The id is
# checked rather than piped through cut, because a pipe would hide a failed sbatch from
# errexit and let the chain carry on with an empty dependency.
submit() {
  local out id
  out=$(sbatch --parsable ${CLUSTER_ARGS} "$@") || { echo "sbatch failed: $*" >&2; exit 1; }
  id=${out%%;*}
  [[ "$id" =~ ^[0-9]+$ ]] || { echo "unexpected sbatch output: '$out'" >&2; exit 1; }
  printf '%s\n' "$id"
}

DEP_INSTALL=""
if [[ "${1:-}" == "with_restore" ]]; then
  # The shared restore job logs under Paper 1's folder; Slurm opens that file before the
  # job's own mkdir runs, so it has to exist first.
  mkdir -p paper_1_transfer/hpc/logs
  JID_INSTALL=$(submit "_shared/hpc/00_restore_environment.slurm")
  echo "00 restore environment  : ${JID_INSTALL}"
  DEP_INSTALL="--dependency=afterok:${JID_INSTALL}"
elif [[ "${1:-}" == "with_install" ]]; then
  JID_INSTALL=$(submit "${HPC_DIR}/00_install_dependencies.slurm")
  echo "00 install dependencies : ${JID_INSTALL}"
  DEP_INSTALL="--dependency=afterok:${JID_INSTALL}"
elif [[ -n "${1:-}" ]]; then
  # A mistyped option would otherwise submit the whole chain unprovisioned.
  echo "unknown option: $1 (expected with_restore or with_install)" >&2; exit 1
fi

JID_COG=$(submit ${DEP_INSTALL} "${HPC_DIR}/01_extract_cognitive.slurm")
echo "01 extract cognitive    : ${JID_COG}"
# 02 reads 01's cognitive_indices.rds (baseline cognition), so it must wait for 01.
JID_TRAJ=$(submit --dependency=afterok:${JID_COG} "${HPC_DIR}/02_extract_trajectory.slurm")
echo "02 extract trajectory   : ${JID_TRAJ}"
if [[ "${LES_SKIP_RSEEG:-0}" == "1" ]]; then
  echo "03 extract rs-EEG       : skipped (LES_SKIP_RSEEG=1)"
else
  JID_EEG=$(submit ${DEP_INSTALL} "${HPC_DIR}/03_extract_rseeg.slurm")
  echo "03 extract rs-EEG       : ${JID_EEG}  (Session-2 recordings, base R)"
fi

# 04 needs 03's resting_state_eeg.rds and stops without it, so it waits for 03 when 03 is
# submitted; with LES_SKIP_RSEEG=1 the file must already be in the store.
JID_FITA=$(submit --dependency=afterok:${JID_COG}:${JID_TRAJ}${JID_EEG:+:${JID_EEG}} "${HPC_DIR}/04_fit_predictors.slurm")
echo "04 fit Part A           : ${JID_FITA}"
JID_FITB=$(submit --dependency=afterok:${JID_COG} "${HPC_DIR}/05_fit_prepost.slurm")
echo "05 fit Part B           : ${JID_FITB}"
JID_SUM=$(submit --dependency=afterok:${JID_FITA}:${JID_FITB} "${HPC_DIR}/06_summaries.slurm")
echo "06 summaries            : ${JID_SUM}"

echo
echo "All jobs queued. Track with:  squeue -M htc,arc -u \$USER"
