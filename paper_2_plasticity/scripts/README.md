# `paper_2_plasticity/scripts` — the Paper 2 pipeline

Numbered scripts, run in order. The stage-by-stage table, saying what each one produces
and whether it runs locally or on the cluster, is in
[`../README.md`](../README.md#pipeline-scripts-run-in-order) and is the authority. This
file covers the conventions, the tests and the two scripts that must not be run.

## Conventions

Each script sources the shared modules it needs from
[`../../_shared/R/`](../../_shared/R/README.md) (at least `00_paths.R`) and then
`_config.R`, which sources `00_paths.R` and `03_data_manifest.R` itself when they are
absent. `_config.R` defines the session mapping (cognitive pre/post is S1 against S5, and
resting-state EEG exists at S2 only), the executive-function task definitions, and the
model-ID naming that every downstream file depends on. `08b` and `08c` reach it through
`08`, the script they build on, as `11` and `14` do through `01` and `12` through `07`, and
`13` does not use it.

A letter suffix marks a script added beside an existing stage, which is why it does not
take a number of its own. `06b` recovers `../results/_provenance.csv` from the version
stamps inside the fitted objects, for fits that predate the provenance mechanism; the
reported Part A fits were refitted after it (see the `recorded_utc` column of the record), so
`06b` now stops unless
`LES_FORCE_RECOVER=1` is set. `08b` rebuilds the projpred
solution path from an already-computed `varsel` object, so that a crash after the
multi-day cross-validation does not force a re-run. `08c` tests whether `08`'s forward
search ranks the individual-difference predictors by what they add or merely breaks ties
among them. They tie, which is why neither document reports a ranking, and supplement S5
reads the two tables `08c` writes to `../results/diagnostics/`. `09b` and `09c` are the
two model comparisons, and `09c`, which leaves out whole participants, is the one the
Discussion rests on. `09d` copies the convergence rows of the common-sample refits, which
`09b` keeps beside the fits, into `../results/_commonsample_convergence.csv`, so that
Appendix A can report them.

## Two scripts that must not be submitted

`09_compare_aperiodic.R`, and the `hpc/10_compare_aperiodic.slurm` that submits it, are
kept for reference only. That earlier comparison put the two models on different samples
(56 participants against 50), which `loo_compare()` rejects. Both are guarded: each stops
at once unless `LES_ALLOW_SUPERSEDED=1` is set, and when allowed to run the script writes
`../results/_aperiodic_loo_compare_naive.csv`, a file of its own that the manuscript never
reads, so the artefact `09b` writes cannot be overwritten.

## Tests

`tests/` holds six checks, each run from the project root with `Rscript --vanilla`.
`test_extraction_guards.R` checks the guards added to stages 01-07 on 3 October 2026 on
synthetic exports and recordings, and that they leave the reported outputs unchanged.
`test_odiag.R` exercises every guard of `odiag_sentence()` in `../manuscript_setup.R`, the
supplement S5 paragraph on `08c`'s order diagnostic, on modified copies of the six files
in `../results/diagnostics/`. Its first case pins the paragraph on the real files, so a
rerun of `08c` that changes a verdict fails it. It skips when those files are absent.
`test_session_spacing.R` checks the Participants sentence on the interval from Session 1 to
Session 5 and the guard on the typed session spacing, both read from the companion's
`_session_intervals.csv`, on synthetic records. `test_rseeg_settings.R` checks the record of
the resting-state settings and the phrases that print it. `test_rtslow_variant.R` checks
the pieces that keep the slow-bound refits apart from the reported fits and let `06` pool
them. `test_prose_records.R` checks the helpers that print statements from their records
(the Session 5 materials, the gamma-band comparison, the common-sample convergence, the
Stroop batteries with too few trials and the rate and level terms under the weakly
informative priors), on the committed results and on modified copies.

## Where the data are

Inputs come from `../../data/`, which is **read-only**: no script here may write inside
it, and `les_assert_readonly_data()` stops any that tries. Paths resolve through
`../../_shared/R/00_paths.R`, so nothing hard-codes a location.

The resting-state recordings are not a separate tree. They sit inside the task-EEG tree as
`data/raw data/EEG/Session 2/Export/<ppt>_RS_eyes_{closed,open}.{txt,vhdr}`. They are
BrainVision ASCII exports, which `eegUtils` cannot read, so script 03 parses them in base
R and computes its own Welch PSD. How that was established is recorded in
[`../../_shared/hpc/reconnaissance/`](../../_shared/hpc/reconnaissance/README.md). Session
2 is the only resting-state recording that exists, which is why Part B's resting-state
block auto-skips.

Derived datasets go to `../data_derived/`, which is not in version control.
Manuscript-facing tables go to `../results/`; see [its readme](../results/README.md).

## Dependencies

R packages are pinned in `../../renv.lock`, which describes the cluster fitting
environment and must not be restored on the rendering box. `projpred` is installed on the
cluster and absent from the rendering box, so step 8 is cluster-only for that reason as
well as for its runtime. Steps 3 and 7 need no package beyond the lockfile (script 03
reads the BrainVision ASCII exports in base R because `eegUtils::import_raw()` cannot
read them) and are cluster jobs only because the raw recordings live there. Step 8's
selection uses the latent projection, because projpred's traditional projection fits
submodels with `lme4::glmer`, which crashes on this random-effects structure. The shared
helpers the scripts source from `../../_shared/R/06_helpers.R` are the standardiser
`les_zscore()` and the participant-grouped fold builder `les_participant_folds()`.

## Reproducing the results

Run the local stages in numerical order, submit the cluster stages as the jobs in
[`../hpc/`](../hpc/README.md), pull `../results/*.csv` back, and re-render. Two ordering
constraints are easy to trip over: step 12 reads `_resting_state_psd.csv`, which step 10
writes, and step 04's aperiodic variant reads `07_aperiodic_features.csv`, which step 07
writes. `../results/_provenance.csv` is written whenever step 04 runs; the copy present
was written at fit time by the run that sampled the reported fits, and where the file is
absent the
manuscript prints `*[version pending a pipeline run]*` in place of each version, as its
availability section explains.
