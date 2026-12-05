#!/bin/bash
# =============================================================================
# rseeg_settings_record.slurm  --  write results/_rseeg_settings.csv in the store (HTC)
# -----------------------------------------------------------------------------
# Writes the record of the resting-state spectral settings that both documents print:
# the electrode set and Welch settings of 03, the specparam settings of 07, and the
# low-pass model, passband and background fit range of 12. It extracts nothing. Sourcing
# 12 defines the functions of 12, 07 and 03 and runs none of their drivers, and each
# script's own row builder then writes that script's rows, as the script does at the end
# of a run. Only 12's rows read data: the passband ends on a bin of the spectra's frequency
# grid, which comes from the stored eyes-closed spectra (results/_resting_state_psd.csv,
# written by 10_descriptives.slurm). No other file is read or rewritten. Runtime is under a
# minute.
#
#   sbatch --clusters=htc --account=educ-intract paper_2_plasticity/hpc/rseeg_settings_record.slurm
# (Standard QoS only -- never --qos=priority.) Then, from the dev box:
#   LES_PULL_APPLY=1 bash _shared/hpc/pull_results.sh paper_2_plasticity _rseeg_settings.csv
# =============================================================================
#SBATCH --job-name=p2_rseeg_settings
#SBATCH --partition=short
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=1
#SBATCH --mem-per-cpu=4G
#SBATCH --time=00:15:00
#SBATCH -o paper_2_plasticity/hpc/logs/rseeg_settings_record.out

source _shared/hpc/arc_env.sh
set -o errexit
set -o nounset
mkdir -p paper_2_plasticity/hpc/logs

# The record holds the reported settings. sbatch exports the submitting shell's
# environment, and 07's passband switch would otherwise shorten the fit range and send the
# rows of 07 and 12 to a tagged copy.
unset LES_AP_FIT_MAX_HZ

Rscript -e '
source("paper_2_plasticity/scripts/12_extract_gamma_attenuation.R")
les_p2_write_rseeg_settings(.les_rs_settings_rows())
les_p2_write_rseeg_settings(.les_ap_settings_rows())
fr <- LES_AP_SETTINGS$fit_range
bins <- sort(unique(.eyes_closed_psd()$freq_hz))
les_p2_write_rseeg_settings(.les_gamma_settings_rows(.les_passband_hz(bins, fr), fr))
options(width = 160)
print(utils::read.csv(paper2_results("_rseeg_settings.csv")), right = FALSE)
' > "paper_2_plasticity/hpc/logs/rseeg_settings_record.Rout" 2>&1

echo "rseeg settings record finished $(date)"
