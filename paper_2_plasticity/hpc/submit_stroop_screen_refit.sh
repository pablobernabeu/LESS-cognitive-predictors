#!/bin/bash
# =============================================================================
# submit_stroop_screen_refit.sh  --  every Paper 2 stage the Stroop screen changes (HTC)
# -----------------------------------------------------------------------------
# On 17 October 2026 the author decided (ISSUES.md G10-01) that the Stroop index is
# screened for task performance and scored on correct trials, and that the participants
# the screen removes leave Part A. Part A carries the Stroop as a predictor and Part B
# models its change, so every stage downstream of 01 that reads it has to be rerun from
# the one new index. This script does that in one submission. Run it on the login node from
# the code root:
#
#   bash paper_2_plasticity/hpc/submit_stroop_screen_refit.sh             # dry run: prints everything
#   LES_SUBMIT=1 LES_CODE_COMMIT=<deployed commit> \
#     bash paper_2_plasticity/hpc/submit_stroop_screen_refit.sh           # archive, then submit
#
# WHAT IT SUBMITS (HTC, standard QoS, alternating educ-lift and educ-intract)
#   01  cognitive indices, screened             -> 02, 05, 11
#   02  learning trajectory                     -> 04, 10
#   11  predictor reliability
#   10  descriptives and gamma attenuation (12)
#   04  Part A: raw (writes _provenance.csv), aperiodic, signal-detection, weak priors,
#       IAF-resolved gender stratum
#   05  Part B, and its sign-aligned joint variant
#   09b common-sample comparison                -> 09c, 08c, 06
#   09c participant-grouped comparison
#   08c projpred order diagnostic (supplement S5). The withdrawn selection (08) is not rerun.
#   06  summaries, after every fit and 09b
# 08c waits for 09b because 09b writes its criteria back into the aperiodic fit, which 08c
# reads. 09c's fold caches are stamped with the fit they came from and recompute after a
# refit, so they need no archiving (ISSUES.md G13-06).
#
# TIME LIMITS. Each job asks for a limit that covers its runtime in the refit of 16
# September 2026 (8826747-8826761) with a margin, instead of its script's own (three days
# for 04, 08c and 09c). A job is started only when its limit ends before a maintenance
# reservation, so the long default would hold every one of them back until the reservation
# had passed.
#
# BEFORE SUBMITTING it moves the fits the screen supersedes (every Part A fit, and the
# Stroop and joint Part B fits) and the two derived files 01 and 02 rewrite into
# results|data_derived/_archive_<date>_stroop_unscreened/. Moves only; nothing is deleted.
# 06 lists results/ non-recursively, so archived fits are never pooled. The digit-span and
# ASRT Part B fits keep their data and stay where they are.
# =============================================================================
set -o errexit
set -o nounset
cd "${LES_CODE_ROOT:-$HOME/new_LESS}"
source _shared/hpc/arc_env.sh >/dev/null

SUBMIT="${LES_SUBMIT:-0}"
HPC=paper_2_plasticity/hpc
STORE="${LES_STORE}/paper_2_plasticity"
ARCH="_archive_$(date +%F)_stroop_unscreened"

# The jobs export the submitting shell's environment, so a variant switch left set would
# reach every stage. Each variant is set below on the one job it belongs to.
unset LES_P2_STROOP_NO_SCREEN LES_P2_STROOP_KEEP_PRACTICE LES_P2_SDT LES_PRIOR_SET \
      LES_P2_IAF_RESOLVED LES_P2_SIGN_ALIGNED LES_PROVENANCE_SKIP LES_P2_DERIVED_CONTRASTS

# --- Preconditions -------------------------------------------------------------
if squeue --clusters=htc,arc -u "$USER" -h -o '%j' | grep -q '^p2_'; then
  echo "[stroop-refit] FATAL: a Paper 2 job is live; this chain must start from a quiet queue" >&2
  exit 1
fi
grep -q 'les_p2_stroop_trials' paper_2_plasticity/scripts/01_extract_cognitive_indices.R || {
  echo "[stroop-refit] FATAL: the deployed 01 has no Stroop screen; deploy first" >&2; exit 1; }

# --- Archive -------------------------------------------------------------------
archive() {   # archive <dir> <glob...>: move matching top-level entries into <dir>/$ARCH
  local dir="$1"; shift
  local n=0
  for g in "$@"; do
    for f in "${dir}"/$g; do
      [ -e "$f" ] || continue
      # The withdrawn selection's path tables are not regenerated (08 is not rerun), and the
      # manuscript still reads its settings from them, so they stay.
      case "$f" in *_projpred_path.csv) continue ;; esac
      n=$((n + 1))
      [ "$SUBMIT" = "1" ] && { mkdir -p "${dir}/${ARCH}"; mv -n "$f" "${dir}/${ARCH}/"; }
    done
  done
  echo "[stroop-refit] archive ${dir#${LES_STORE}/}: ${n} entries -> ${ARCH}$([ "$SUBMIT" = "1" ] || echo ' (dry run)')"
}
archive "${STORE}/results" 'p2_predictive_trajectory*' 'p2_cognition_prepost_stroop_interference*' \
        'p2_cognition_prepost_joint*'
archive "${STORE}/data_derived" 'cognitive_indices.rds' 'learning_trajectory.rds'

# --- Submission helpers --------------------------------------------------------
: "${LES_CODE_COMMIT:=unknown}"
mkdir -p "${HPC}/logs"
EV="ALL,LES_CODE_COMMIT=${LES_CODE_COMMIT}"
NS="${EV},LES_PROVENANCE_SKIP=1"
COUNT=$(mktemp); trap 'rm -f "$COUNT"' EXIT
sub() {   # sub <name> <sbatch args...>; echoes the job id (or a named placeholder in a dry run)
  local name="$1"; shift
  echo >> "$COUNT"
  if [ "$SUBMIT" = "1" ]; then
    local id; id=$(sbatch --parsable --clusters=htc "$@" | cut -d';' -f1)
    [[ "$id" =~ ^[0-9]+$ ]] || { echo "[stroop-refit] FATAL: sbatch gave '${id}' for ${name}" >&2; exit 1; }
    echo "[stroop-refit] ${name}: ${id}" >&2; echo "$id"
  else
    echo "[stroop-refit] ${name}: sbatch --clusters=htc $*" >&2; echo "<${name// /_}>"
  fi
}
L=--account=educ-lift
I=--account=educ-intract

# --- Extraction ------------------------------------------------------------------
J01=$(sub "01 cognitive indices" $I --export="$EV" --time=01:00:00 "${HPC}/01_extract_cognitive.slurm")
J02=$(sub "02 trajectory" $I --export="$EV" --dependency="afterok:${J01}" "${HPC}/02_extract_trajectory.slurm")
sub "11 reliability" $L --export="$EV" --dependency="afterok:${J01}" \
    "${HPC}/11_predictor_reliability.slurm" >/dev/null
sub "10 descriptives" $L --export="$EV" --dependency="afterok:${J02}" \
    "${HPC}/10_descriptives.slurm" >/dev/null

# --- Part A and Part B -------------------------------------------------------------
D2="--dependency=afterok:${J02}"
A1=$(sub "04 Part A raw, pooled + gender" $L --export="$EV" $D2 --time=10:00:00 "${HPC}/04_fit_predictors.slurm")
A2=$(sub "04 Part A aperiodic" $I --export="$NS" $D2 --time=10:00:00 "${HPC}/04_fit_predictors.slurm" aperiodic aperiodic_gender)
A3=$(sub "04 Part A signal-detection" $L --export="${NS},LES_P2_SDT=1" $D2 --time=12:00:00 "${HPC}/04_fit_predictors.slurm")
A4=$(sub "04 Part A weak priors" $I --export="${NS},LES_PRIOR_SET=weak" $D2 --time=10:00:00 "${HPC}/04_fit_predictors.slurm")
A5=$(sub "04 Part A IAF-resolved gender" $L --export="${NS},LES_P2_IAF_RESOLVED=1" $D2 --time=06:00:00 "${HPC}/04_fit_predictors.slurm" gender)
B1=$(sub "05 Part B" $I --export="$EV" --dependency="afterok:${J01}" --time=04:00:00 "${HPC}/05_fit_prepost.slurm")
B2=$(sub "05 Part B sign-aligned joint" $L --export="${EV},LES_P2_SIGN_ALIGNED=1" --dependency="afterok:${J01}" \
         --time=04:00:00 "${HPC}/05_fit_prepost.slurm" joint)

# --- Comparisons, diagnostic and summaries -----------------------------------------
C1=$(sub "09b common-sample comparison" $I --export="$EV" --dependency="afterok:${A1}:${A2}" \
         "${HPC}/09b_compare_commonsample.slurm")
sub "09c grouped comparison" $L --export="$EV" --dependency="afterok:${C1}" --time=1-04:00:00 \
    "${HPC}/09c_compare_grouped.slurm" >/dev/null
sub "08c order diagnostic" $I --export="$EV" --dependency="afterok:${C1}" --time=1-06:00:00 \
    "${HPC}/08c_order_diagnostic.slurm" >/dev/null
sub "06 summaries" $L --export="$EV" \
    --dependency="afterok:${A1}:${A2}:${A3}:${A4}:${A5}:${B1}:${B2}:${C1}" "${HPC}/06_summaries.slurm" >/dev/null

echo "[stroop-refit] $(wc -l < "$COUNT") submissions$([ "$SUBMIT" = "1" ] || echo ' (dry run: nothing submitted, nothing moved)')"
