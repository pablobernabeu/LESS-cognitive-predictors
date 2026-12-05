# Paper 2 — HPC / SLURM submission scripts (Oxford ARC / HTC)

Bayesian model fitting for Paper 2 (*Cognitive and Resting-State EEG Predictors of
Multilingual Learning*) runs on Oxford's SLURM clusters, under environment
modules, with no container involved. The first Part A predictor fits, Part B pre/post fits
and projpred selections ran on ARC. Everything since September 2026 has run on HTC under
the same modules and the same CmdStan tree: the sign-aligned Part B refit
(`p2_cognition_prepost_joint_signaligned`, 2 September), the IAF-resolved Part A refit
(HTC 8699736, 6 September), the selection paths and model comparisons of 16 to 28
September, and the October reruns. Every job here is single-node, which is HTC's
high-throughput remit. To send a job there, submit with
`sbatch --clusters=htc --account=educ-intract <script>.slurm`, standard QoS only and never
`--qos=priority`. `submit_all.sh` does this by default (`LES_CLUSTER`, `LES_ACCOUNT`). A
plain `sbatch` with no `--clusters` goes to the login node's default cluster, which is
ARC, so a recipe below that omits it submits to ARC. The canonical statement of the rule is the "ARC or HTC"
section of [`../../HPC_RUNBOOK.md`](../../HPC_RUNBOOK.md). Each job sources
[`_shared/hpc/arc_env.sh`](../../_shared/hpc/arc_env.sh), which loads the R module,
points `R_LIBS_USER` / `CMDSTAN` / `LES_DATA_ROOT` / `LES_STORE` at the project space
and `cd`s to the `~/new_LESS` code root. CmdStan is built at `-O1` because of a GCC
14.2.0 compiler crash; see the header of `arc_env.sh`.

### Software environment

The exact versions behind whatever sits in `results/` are recorded at fit time in
`results/_provenance.csv` by `_shared/R/04_provenance.R`: the R and platform versions, the
versions of every package in `LES_PROVENANCE_PKGS` (`_shared/R/04_provenance.R`), the
CmdStan version and the seeds. Two stages write it: stage 2a (`04_fit_predictors.slurm`)
and stage 6 (`09_aperiodic_model.slurm`, whose first step re-runs the same script). `05`,
`06`, `07`, `08`, `09b` and `09c` do not, so a run confined to those leaves the file as the
last Part A run left it. The file now in `results/` was written at fit time by the run
that sampled the reported Part A models (its `recorded_utc` column and `models_sampled` row say
when and which). A `04` run rewrites it only when a
model samples, so a run whose fits all reload from cache leaves it alone. Where the file is absent the
manuscript prints `*[version pending a pipeline run]*` in place of each version and
explains it in Data and code availability. Every fit also carries its own record: the
fitting scripts write `<model>_fitmeta.rds` (sample size, prior set, R, brms, cmdstanr and
CmdStan versions), which stage 3 pools into `results/_pooled_fit_metadata.csv`.

The repository's `renv.lock` pins the R side of this environment, snapshotted on the cluster
across both the project library and the R module's own, so `renv::restore()` rebuilds it.
CmdStan, the compiler and the `-O1` pin are not R packages and are not in the lockfile.
`_shared/hpc/00_restore_environment.slurm` runs that restore and installs the pinned
CmdStan, and is the reproduction route (`submit_all.sh with_restore` chains the pipeline
on it). `00_install_dependencies.slurm` installs unpinned from CRAN and only bootstraps a
library where none exists.

## One-time setup

The Bayesian + resting-state-EEG toolchain (brms + cmdstanr + CmdStan, posterior,
bayesplot, loo, projpred, papaja, eegUtils) installs into the project-space
library `$LES_BASE/Rlib/R-4.5` via the shared installer. Run only one of the two `00`
scripts; it is identical to Paper 1's. osfr is pinned in `renv.lock` and loaded only by the
reconnaissance probes, so the installer leaves it out. To reproduce the recorded
environment, submit `_shared/hpc/00_restore_environment.slurm` instead.

```bash
# as written this goes to the default cluster (ARC); prepend
# --clusters=htc --account=educ-intract to build on HTC instead
sbatch paper_2_plasticity/hpc/00_install_dependencies.slurm
```

## Pipeline (in order)

| Stage | Script | Partition | What |
|------:|--------|:---------:|------|
| 1a | `01_extract_cognitive.slurm` | short | Stroop / digit-span / ASRT indices (S1, S5) → `cognitive_indices.rds` |
| 1b | `02_extract_trajectory.slurm` | short | judgement-accuracy trajectory + baseline cognition → `learning_trajectory.rds` |
| 1c | `03_extract_rseeg.slurm` | short | posterior band power + IAF from the Session-2 recordings (S2 only) → `resting_state_eeg.rds`, which stage 2a needs: it stops without the file rather than fit a cognitive-only model under the reported id |
| 2a | `04_fit_predictors.slurm` | long | **Part A** joint trajectory model: pooled + gender-only sensitivity. Trailing sbatch arguments pass straight to the R script, which accepts `pooled`, `gender`, `aperiodic` and `aperiodic_gender`, so `… 04_fit_predictors.slurm gender` fits the gender-only stratum alone (stage 6 below passes the two aperiodic arguments) |
| 2b | `05_fit_prepost.slurm` | medium | **Part B** pre/post: cognition S1↔S5 (rs-EEG S2↔S6 auto-skips — see Part B in the top-level README). Trailing arguments select a subset: `cognition`, `eeg` or `joint` |
| 3  | `06_summaries.slurm` | short | pooled diagnostics/summaries + attainment + reliability CSVs, the pre/post sample sizes, the realised prior specification and the pooled per-fit metadata |
| 4  | `07_aperiodic.slurm` | short | specparam/aperiodic decomposition of the resting-state PSD (exponent/offset + 1/f-adjusted band power) |
| 5  | `08_projpred.slurm` | long | projection-predictive selection over the raw-band Part A reference model (participant-grouped, search-validated K-fold CV). Neither document reports a ranking from it (see `08c_order_diagnostic.slurm` below) |
| 6  | `09_aperiodic_model.slurm` | long | fits the de-confounded (aperiodic) Part A reference model, then runs projpred over it |
| 7  | `09b_compare_commonsample.slurm` | short | refits the raw-band Part A model on the aperiodic model's smaller common sample (its size is recorded in `results/_pooled_fit_metadata.csv`), then compares the two by PSIS-LOO on identical observations, within each of the pooled/gender-only strata |
| 8  | `09c_compare_grouped.slurm` | long | compares the same two models by participant-grouped K-fold CV, the criterion the Discussion rests on. Submit after 09b, whose cached common-sample refits it requires. HTC 8976040 ran all 40 refits in 15 h 48 min (sacct elapsed). Each sampled for 5.5 to 45.5 minutes, the gender-agreement refits at the short end, and the job's three-day request on `long` leaves ample headroom |
| 9  | `10_descriptives.slurm` | short | the descriptive tables the manuscript and the supplement inject: cognitive and predictor descriptives, the raw predictor values, the predictor correlations, the resting-state descriptives and spectra, the accuracy trajectory and the task specifications, then the gamma transmission fractions. Needs stages 1a to 1c only, not the fits |
| 10 | `11_predictor_reliability.slurm` | short | permutation split-half reliability of the three baseline cognitive indices → `_predictor_reliability.csv`. Needs stage 1a only, against whose indices the script self-validates |
| 11 | `13_extract_task_durations.slurm` | short | participant-level elapsed durations for home tasks and laboratory-session phases, written to both papers' `results/` |

Stages 9, 10 and 11 write no fit and invalidate none, so they can be rerun at any point once
their inputs exist. They are the only route to those artefacts: before they existed the
scripts behind them were run by hand. `submit_all.sh` does not submit them, so submit them
by hand, and rerun 9 and 10 whenever stage 1a, 1b or 1c is rerun, or their tables describe
the old extraction. Stage 11 reads only the raw logs and the participant key.

`10_compare_aperiodic.slurm` is superseded and must not be submitted; it exits at once
unless `LES_ALLOW_SUPERSEDED=1` is exported, and then writes only a `_naive` file the
manuscript never reads. See [`../scripts/README.md`](../scripts/README.md) for why.

Five utility scripts sit outside the pipeline:

- `08b_recover.slurm` — re-extracts the projpred solution-path CSV and summary from a
  cached `varsel` object. Minutes, no cross-validation and no sampling. Use it after a
  `08`/`09` run whose CV completed but whose path extraction failed.
- `08c_order_diagnostic.slurm` — asks whether the forward search ranks the
  participant-level predictors or breaks near-ties by their position in the formula
  (ISSUES.md G13-01). It projects each candidate main effect after the design scaffold and
  records its KL loss (`results/diagnostics/projpred_ties_<model>.csv`), and it reruns
  the full-data search with the candidates in the supplied, reversed and a permuted
  order (`projpred_order_<model>.csv`), with a verdict per model in its log. It reads the
  cached reference models only, neither cross-validates nor samples, and runs on `long`.
  Its run of 4 and 5 October 2026 (HTC 8976038) found every candidate tied and the pooled
  and aperiodic searches following the supplied order exactly, which is why neither
  document reports a ranking. Its run on every judgement (HTC 9149498, 23 and 24 October
  2026) found the same ties, with the pooled search following the supplied order and the
  gender-agreement and aperiodic searches departing from it differently in each run.
  Supplement S5 reads its two tables, which
  `pull_results.sh` cannot reach (see *Then render* below).
- `06b_recover_provenance.slurm` — rebuilds `results/_provenance.csv` from the version
  stamps inside the cached Part A fits, for fits that predate the provenance mechanism.
  The reported fits no longer do (the run that refitted them wrote the record at fit
  time), so the script stops unless `LES_FORCE_RECOVER=1` is exported.
  Post-processing only, minutes, no sampling.
- `rseeg_settings_record.slurm` — writes `results/_rseeg_settings.csv`, the record of the
  electrode, Welch, specparam and low-pass settings of `03`, `07` and `12` that both
  documents print, without rerunning those steps. It reads the three scripts' code and,
  for the passband of `12`, the frequency grid of the stored eyes-closed spectra
  (`_resting_state_psd.csv`), and runs in under a minute. Run it before the record is
  first pulled. After that, each run of the three steps rewrites its own rows.
- `install_eegutils.slurm` — a standalone fallback for installing eegUtils, which the
  shared `00` installer already handles. Nothing in either pipeline loads eegUtils (see
  the note on `03` below), so this is only for the reconnaissance scripts in
  `_shared/hpc/reconnaissance/`.

### Submit everything with dependency chaining

```bash
cd ~/new_LESS
bash paper_2_plasticity/hpc/submit_all.sh                # environment already in place
bash paper_2_plasticity/hpc/submit_all.sh with_restore   # restore the pinned environment first
bash paper_2_plasticity/hpc/submit_all.sh with_install   # bootstrap an unpinned library first
```

The chain covers stages 1a to 3 only. Stages 4 to 8 (`07`, `08`, `09`, `09b`, `09c`) are
submitted by hand, in that order, and so are the two descriptive stages 9 and 10 (`10`,
`11`), which the chain does not reach because they depend on stage 1 alone.

`04`/`05` depend (afterok) on the cognitive/trajectory extractions and not on the
resting-state EEG step, so a missing or blocked `03` does not stall the pipeline. The
models are then fit with the cognitive predictors only, and the Session-2 rs-EEG
baseline predictors enter Part A automatically if `resting_state_eeg.rds` exists when
`04` starts. Part B's rs-EEG pre/post models skip either way, there being no
Session-6 recording to pair with.

`submit_all.sh` submits to HTC under `educ-intract` by default, which is where this
project's work runs, and trims the `<jobid>;htc` that `sbatch --parsable` returns under
`--clusters` so that the job id can go into a `--dependency` spec. `LES_CLUSTER` and
`LES_ACCOUNT` override the two, and `LES_CLUSTER=""` restores the old behaviour of
submitting to the site default.

`04` depends on `03`'s `resting_state_eeg.rds` and stops when it is absent, rather than fit
a cognitive-only model under the reported id, so `submit_all.sh` makes `04` wait for `03`
whenever `03` is in the chain. `LES_SKIP_RSEEG=1` leaves `03` out, and `04` then reads the
file already in the store: skip `03` only when that file is there and the resting-state
recordings have not changed, which is whenever the reason for re-running the pipeline lies
downstream of them. Part B's rs-EEG pre/post models skip either way.

## The resting-state EEG step (`03`) — notes

Resting-state recordings (established 2026-06-13 by direct reconnaissance of the
actual data) live in the same task-EEG tree as the other sessions
(`data/raw data/EEG/Session 2/Export/<lab_ID>_RS_eyes_{closed,open}.vhdr`), already
local, so there is no OSF fetch, no `osfr` and no network step. They are BrainVision
Analyzer ASCII exports, which `eegUtils::import_raw()` cannot read, so `03`
parses them directly in base R (`data.table::fread`) and computes the PSD with a
self-contained Welch estimator, validated against the Berger effect (posterior
alpha higher eyes-closed than eyes-open). Resting-state EEG was recorded at
Session 2 only, no Session-6 recording exists, so it serves as a baseline
(S2) predictor in Part A and Part B's rs-EEG pre/post auto-skips accordingly. Part A
requires it: `04` stops when `resting_state_eeg.rds` is absent, so `03` must finish before
`04` starts.

## Outputs

- Derived data → `$LES_STORE/paper_2_plasticity/data_derived/` (`$LES_BASE/store/...`)
- Fitted models + diagnostics → `$LES_STORE/paper_2_plasticity/results/`
- Pooled CSVs read by the manuscript → `…/results/_pooled_*.csv`, `_attainment.csv`, `_reliability.csv`
- The order diagnostic's tables, which supplement S5 reads → `…/results/diagnostics/projpred_{ties,order}_<model>.csv`
- Per-job logs → `paper_2_plasticity/hpc/logs/`

## Analysis-variant switches

Every variant is opt-in through the environment, exported on the submission line
(`sbatch --export=ALL,VAR=value …`). With none set the pipeline reproduces the default
artefacts exactly. Every variant writes its own tagged fit, convergence, summary and
metadata files. One file is not tagged. `results/_provenance.csv` is rewritten by any `04`
run in which a model samples, whatever switches are set, so a sensitivity run leaves it
describing that run, and `recorded_utc` says which run wrote it. **Export
`LES_PROVENANCE_SKIP=1` with every stage-04 variant**, which the recipes below do. If a
variant does overwrite the store's copy, restore it from the copy committed in
`results/`, which the run that sampled the reported models wrote at fit time. Do not
rebuild it with `06b`, which would make the manuscript say the reported fits predate the
mechanism. The cost of missing this is not cosmetic: with a variant's record in place,
the manuscript would state that the reported models were fitted on the day the variant ran.

| Variable | Value | Stage | Artefact tag | What it selects |
|----------|-------|-------|--------------|-----------------|
| `LES_STRICT_INPUTS` | `1` | 1a (`01`), 1c (`03`), 4 (`07`) | none | fail closed. In `01`, when a Session 1 or Session 5 export folder is missing, where the default warns, writes the indices without that session and lets `05` skip Part B with a message: `sbatch --export=ALL,LES_STRICT_INPUTS=1 paper_2_plasticity/hpc/01_extract_cognitive.slurm`. In `03` and `07`, when the recording tree is missing, a recording cannot be read or (`03`) has no ROI channel, where the default reports and leaves it out |
| `LES_P2_DERIVED_CONTRASTS` | `1` | 3 (`06`) | none; writes `_predictor_contrasts.csv` | the working-memory minus statistical-learning main-effect contrast from the raw-band Part A draws, which the Discussion reads: `sbatch --export=ALL,LES_P2_DERIVED_CONTRASTS=1 paper_2_plasticity/hpc/06_summaries.slurm` |
| `LES_FORCE_RECOVER` | `1` | `06b` | none | runs the provenance recovery, which otherwise stops; only for fits that predate the provenance mechanism, which the reported fits no longer do |
| `LES_PROVENANCE_SKIP` | `1` | 2a (`04`) | none | skip the run-level provenance write, so a variant run leaves `results/_provenance.csv` as the reported run left it. The per-fit `<model>_fitmeta.rds` records are written regardless. |
| `LES_PRIOR_SET` | `weak` | 2a (`04`) | `_weakprior` | the weakly-informative sensitivity baseline for Part A. Submit it with the provenance guard, as above: `sbatch --export=ALL,LES_PRIOR_SET=weak,LES_PROVENANCE_SKIP=1 paper_2_plasticity/hpc/04_fit_predictors.slurm`. Part B is weakly-informative by design, there being no verified training-plasticity effect sizes. |
| `LES_P2_IAF_RESOLVED` | `1` | 2a (`04`) | `_iafres` | drop participants 12 and 41, whose alpha peak specparam cannot resolve, from the model. It is scoped to the gender-only stratum, so submit it with that stratum argument, and with the provenance guard, because stage 04 rewrites `results/_provenance.csv` whatever else is set: `sbatch --export=ALL,LES_P2_IAF_RESOLVED=1,LES_PROVENANCE_SKIP=1 paper_2_plasticity/hpc/04_fit_predictors.slurm gender`. Submitted without the guard on 2026-09-06, it left the record describing the sensitivity run, and the manuscript then stated that the reported models had been fitted that day; `06b_recover_provenance.slurm` put it back. Submitted without an argument it also revisits the pooled fit, which the switch leaves untagged and unchanged but whose convergence, summary and posterior-predictive artefacts are rewritten for nothing. |
| `LES_P2_STROOP_KEEP_PRACTICE` | `1` | 1a (`01`), 10 (`11`) | `_stroop_withpractice` | keep the rows the Gorilla export marks as practice in the Stroop index. The default drops them, so that the Stroop is scored on the test block alone as the other two indices are, and this switch reproduces the superseded index that the first drafts reported. Writes `cognitive_indices_stroop_withpractice.rds` and `_predictor_reliability_stroop_withpractice.csv`; the reported artefacts are untouched and the manuscript does not read the variant. Both stages take the switch, and the second needs the tagged indices the first writes, so chain them: `JID=$(sbatch --parsable --export=ALL,LES_P2_STROOP_KEEP_PRACTICE=1 paper_2_plasticity/hpc/01_extract_cognitive.slurm)` then `sbatch --dependency=afterok:$JID --export=ALL,LES_P2_STROOP_KEEP_PRACTICE=1 paper_2_plasticity/hpc/11_predictor_reliability.slurm` |
| `LES_P2_SDT` | `1` | 2a (`04`) | `_sdt` | the signal-detection refit of Part A, which adds each trial's grammaticality, crossed with every fixed term, and by-participant slopes for grammaticality and for grammaticality by session, so its random effects are `(1 + z_session_time * recoded_grammaticality \| participant_lab_ID)`. The terms without grammaticality index sensitivity and their twins response bias. The article's Method defines both scales once, sensitivity on the scale of half the difference between the logits of the hit and false-alarm rates and bias on the scale of their sum, and the algebra is in the header of `scripts/04_fit_brms_predictors.R`. The grammaticality-by-session slope came in with `d55790d` on 8 October 2026, after the first fit (HTC 8976036) had shown what its absence does (`ISSUES.md` N20), and the `_sdt` rows in `results/` stay those of that first fit until the refit lands. Until then, the Discussion reports working memory's sensitivity and bias terms from both strata without interpreting them, and it does not interpret the terms for the change in bias. It asks for those once `_prior_specification.csv` has an `sd` row for `z_session_time:recoded_grammaticality` under `participant_lab_ID` in both models, a row `06` writes only for a fit with the new slope. Needs the `recoded_grammaticality` column step 02 writes. Submit it with the provenance guard: `sbatch --export=ALL,LES_P2_SDT=1,LES_PROVENANCE_SKIP=1 paper_2_plasticity/hpc/04_fit_predictors.slurm`, which fits both strata, as HTC 8976036 did, then rerun `06` so the summaries carry them. The convergence table and the prior check cover both strata. |
| `LES_P1_ACC_RT_SLOW` | `1` | 1b (`02`), 2a (`04`) | `_rtslow` | Paper 1's slow-bound switch, the second sensitivity analysis on the judgement trials (27 October 2026): `02` writes `learning_trajectory_rtslow.rds`, the judgements below 4000 ms, and `04` fits the raw pooled and gender-agreement models to it. `06` pools the fits through its vintage gate, which accepts a trial-subset variant and compares only the inputs it shares with its reference. Submit with the provenance guard; `paper_1_transfer/hpc/submit_rt_slow.sh` submits both papers' chains. |
| `LES_AP_FIT_MAX_HZ` | a number in (2, 45] | 4 (`07`) | `_fit<hz>hz` | the narrower aperiodic fit range of the passband sensitivity pass; read by no stage. 30 Hz is the low-pass filter's -3 dB point, not the edge of its passband (the filter passes at least 90% of the power only below about 18 Hz). `10_descriptives.slurm` unsets it, because step 12 sources step 07 and would otherwise write the reported `_gamma_attenuation.csv` from the narrower fit. |
| `LES_P2_SIGN_ALIGNED` | `1` | 2b (`05`) | `_signaligned` | sign-flip Stroop interference before the within-measure z-scoring, so that a positive session effect means improvement on all three cognitive indices in the joint pre/post model. It fits as `p2_cognition_prepost_joint_signaligned` and never touches the reported joint fit: `sbatch --export=ALL,LES_P2_SIGN_ALIGNED=1 paper_2_plasticity/hpc/05_fit_prepost.slurm joint` |

Re-run `06_summaries.slurm` after any variant run, so the summary CSVs come to carry the
variants alongside the reported fits. It pools a fit only if the fit's record
(`<model>_fitmeta.rds`) shows the current protocol-deviation exclusions and upstream inputs
that are unchanged since the fit, and, for a tagged variant, inputs and a sample consistent
with its reference model. A fit that fails is left out of every table and named in
`logs/06_summaries.Rout`, `_pooled_fit_metadata.csv` gives the verdict for every record, and
a table left with no qualifying row is removed. The same stage writes
`_prior_sensitivity.csv` from each raw-band Part A fit and its `_weakprior` refit.

## Then render

Bring the CSVs back to the dev box with `bash _shared/hpc/pull_results.sh paper_2_plasticity`,
which reports by default and copies under `LES_PULL_APPLY=1` (section 2 of
[`../../HPC_RUNBOOK.md`](../../HPC_RUNBOOK.md)). It reaches the top level of `results/`
only, so the order diagnostic's tables under `results/diagnostics/` are copied by hand,
checked against the store's SHA-256 and logged in `results/_pulls/pull_log.csv`, as the
runbook describes. Then render
`paper_2_neuroplasticity.qmd` (see `paper_1_transfer/README.md` for the
`R_PROFILE_USER` + TinyTeX recipe). Placeholders populate automatically.
