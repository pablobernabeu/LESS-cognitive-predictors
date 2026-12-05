#!/bin/bash
# =============================================================================
# 07_aperiodic.slurm  --  aperiodic (1/f) spectral parameterisation of rs-EEG (HTC)
# -----------------------------------------------------------------------------
# Reuses 03's validated BrainVision readers + Welch PSD to reconstruct the SAME
# posterior-ROI-averaged eyes-closed Session-2 PSD, then runs a specparam / FOOOF-style
# decomposition ENTIRELY IN R (no Python) to extract, per participant, the aperiodic
# exponent/offset (+knee in the sensitivity pass), oscillation-ADJUSTED theta/alpha/beta
# power, and a specparam IAF. Writes:
#   $LES_STORE/paper_2_plasticity/results/07_aperiodic_features.csv   (+ _peaks.rds)
#   $LES_STORE/paper_2_plasticity/figures/07_aperiodic_fit_<ppt>.png  (QC)
#   $LES_STORE/paper_2_plasticity/results/_rseeg_settings.csv         (its rows only)
# Pure base R (data.table read + self-contained PSD + lm/optim/nls) -- no OSF download,
# no eegUtils, no network. Independent step; run any time after the data are staged.
# The features are LATER added as baseline (S2) predictors to the Part A brms model (04).
#
# Submit (HTC):  sbatch --clusters=htc --account=educ-intract paper_2_plasticity/hpc/07_aperiodic.slurm
#   sensitivity (knee model):
#                sbatch --clusters=htc --account=educ-intract paper_2_plasticity/hpc/07_aperiodic.slurm knee
#   sensitivity (narrower fit range, outputs tagged "_fit<hz>hz", read by no stage):
#                sbatch --clusters=htc --account=educ-intract --export=ALL,LES_AP_FIT_MAX_HZ=30 \
#                       paper_2_plasticity/hpc/07_aperiodic.slurm
#   LES_AP_FIT_MAX_HZ must be a number above 2 and at most 45, or the script stops. 30 Hz is
#   the low-pass filter's -3 dB (single-pass) or -6 dB (two-pass) point, not the edge of the
#   passband; see the header of 07_extract_aperiodic.R. 12_extract_gamma_attenuation.R
#   sources 07, so do not run it with the variable set.
#   LES_STRICT_INPUTS=1 makes a missing recording tree, or any recording that cannot be read
#   or decomposed, fail the job instead of being reported and left out.
# =============================================================================
#SBATCH --job-name=p2_aperiodic
#SBATCH --partition=short
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=4
#SBATCH --mem-per-cpu=8G
#SBATCH --time=02:00:00
#SBATCH -o paper_2_plasticity/hpc/logs/07_aperiodic.out

source _shared/hpc/arc_env.sh
set -o errexit
set -o nounset
mkdir -p paper_2_plasticity/hpc/logs

MODE="${1:-fixed}"   # "fixed" (default) or "knee" (sensitivity pass)

# 07_extract_aperiodic.R falls back to the fixed model for any other argument and writes
# the fixed-mode features file, so a mistyped mode would run the reported decomposition
# under a log named for the typo. Refuse it here.
case "$MODE" in
  fixed|knee) ;;
  *) echo "unknown mode '$MODE' (expected fixed or knee)" >&2; exit 1 ;;
esac

# A narrower-range run logs under its own name, as its outputs are tagged, so that it does
# not overwrite the reported run's log.
LOG_TAG="${MODE}"
if [ -n "${LES_AP_FIT_MAX_HZ:-}" ]; then
  LOG_TAG="${LOG_TAG}_fit${LES_AP_FIT_MAX_HZ}hz"
fi

Rscript "paper_2_plasticity/scripts/07_extract_aperiodic.R" "${MODE}" \
    > "paper_2_plasticity/hpc/logs/07_aperiodic_${LOG_TAG}.Rout" 2>&1

echo "07 extract aperiodic (${MODE}) finished $(date)"
