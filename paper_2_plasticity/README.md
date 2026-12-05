# Paper 2 — Cognitive and Resting-State EEG Predictors of Multilingual Learning, and Change in Cognitive Measures Across Training

Bayesian (brms) analysis of baseline cognitive/statistical-learning ability and
resting-state EEG as predictors of the artificial-language training trajectory
(Part A), plus pre/post change in cognition across the training period (Part B; a
resting-state pre/post cannot be estimated, see Known risks). Reuses the shared
infrastructure in
[`../_shared/R/`](../_shared/R/README.md) (paths, brms settings and priors, diagnostics)
and Paper 1's rendering recipe (see `paper_1_transfer/README.md`, in this archive or in
the companion compendium at <https://github.com/pablobernabeu/LESS-morphosyntactic-transfer>).

Target venue: *Bilingualism: Language and Cognition*, whose requirements are recorded in
[`journal_requirements.json`](journal_requirements.json). The manuscript is measured
against them: 150-word abstract, 9,000-word body excluding abstract, references, tables
and figures, and at most five tables and five figures, with anything further going to
online supplementary material.

## Pipeline (`scripts/`, run in order)

| Step | Script | Runs | What |
|---|---|---|---|
| config | `scripts/_config.R` | — | sessions (cognitive S1/5, and neural S2/6, of which only S2 was recorded), EF task definitions and index names, resting-state measure names and bands, the IAF search window, model-ID naming and the per-fit metadata record |
| 1 | `scripts/01_extract_cognitive_indices.R` | local/HPC | Stroop interference, digit span, ASRT learning indices |
| 2 | `scripts/02_extract_learning_trajectory.R` | **HPC** | tidy trial-/session-level grammaticality-judgement accuracy data (feeds the Part A joint model) |
| 3 | `scripts/03_extract_resting_state_eeg.R` | **HPC** | Welch PSD → band power (delta/theta/alpha/beta/gamma) + individual alpha frequency (IAF), baseline (S2) only, and its electrode and Welch settings in `_rseeg_settings.csv` |
| 4 | `scripts/04_fit_brms_predictors.R` | **HPC** | Part A: joint Bernoulli multilevel model of the grammaticality-judgement accuracy trajectory, raw-band reference models (pooled + gender-only sensitivity). The aperiodic variant runs after step 7 (see the row below it) |
| 5 | `scripts/05_fit_brms_prepost.R` | **HPC** | Part B: pre/post change in cognition (S1 vs S5) and resting-state EEG (S2 vs S6, auto-skips — see Known risks) |
| 6 | `scripts/06_summaries.R` | **HPC** | pooled convergence/posterior-summary CSVs, end-of-training attainment, by-participant rate/intercept reliability, the pre/post fitted sample sizes (`_prepost_ns.csv`), the realised prior specification (`_prior_specification.csv`) and, where the fits carry one, the pooled per-fit sample and environment records (`_pooled_fit_metadata.csv`) |
| 6b | `scripts/06b_recover_provenance.R` | **HPC** | opt-in recovery of `_provenance.csv` from the fitted objects, for fits that predate the provenance mechanism. Superseded for the reported fits, which were refitted after the mechanism existed (see the `recorded_utc` column of `results/_provenance.csv`), so it stops unless `LES_FORCE_RECOVER=1` |
| 7 | `scripts/07_extract_aperiodic.R` | **HPC** | specparam/aperiodic decomposition (Donoghue et al. 2020) of the resting-state PSD: exponent/offset + 1/f-adjusted band power, and its specparam settings in `_rseeg_settings.csv` |
| 7→4 | `scripts/04_fit_brms_predictors.R aperiodic aperiodic_gender`, then step 8 over the pooled fit | **HPC** | the de-confounded (aperiodic) Part A models, which need `07_aperiodic_features.csv`; submitted as `hpc/09_aperiodic_model.slurm` |
| 8 | `scripts/08_projpred_selection.R` | **HPC** | projection-predictive variable selection over the Part A reference model(s), with participant-grouped, search-validated K-fold CV. Supplement S5 reads the search settings from its path files, and neither document reports a ranking of the individual-difference predictors or a suggested size (see 8c) |
| 8b | `scripts/08b_recover_projpred_path.R` | **HPC** | rebuilds the solution-path CSV and summary from an already-computed `*_projpred_varsel.rds`, so a crash after the multi-day CV does not force a re-run. The path CSVs now in `results/` were rewritten by this script on 3 October 2026 (HTC 8976037, pulled in `51bdb75`) from the cached varsel objects of HTC 8826760, 8826761 and 8910229. That run added the search-setting columns `nterms_max`, `nclusters_search` and `ndraws_pred`, the last two of which supplement S5 reads, and left every earlier value unchanged |
| 8c | `scripts/08c_projpred_order_diagnostic.R` | **HPC** (`hpc/08c_order_diagnostic.slurm`) | tests whether step 8's forward search orders the individual-difference predictors by predictive value or by the order they are supplied in. It records each candidate's projection criterion at the first step where a participant-level predictor can enter (`results/diagnostics/projpred_ties_<model>.csv`) and reruns the full-data search with the candidates in formula, reversed and permuted order (`results/diagnostics/projpred_order_<model>.csv`). Every candidate tied, and the pooled and aperiodic searches followed the supplied order exactly (HTC 8976038). On the refit with the screened Stroop index (HTC 9124819, 18 October 2026) every tie was exact and all three searches, the gender-agreement one included, followed the supplied order, so neither document reports a ranking. Supplement S5 reads both tables. The script's header defines their columns, which `results/CODEBOOK.md` does not list, because `_shared/R/write_codebook.R` reads only the top level of `results/` |
| 9b | `scripts/09b_compare_aperiodic_commonsample.R` | **HPC** | PSIS-LOO comparison between the raw-band and de-confounded (aperiodic) Part A reference models, within each of the pooled/gender-only strata. The raw-band model is refitted on the aperiodic model's smaller common sample, so the two are evaluated on identical observations |
| 9d | `scripts/09d_record_commonsample_convergence.R` | local/HPC | copies the convergence rows of the two common-sample refits, which 09b keeps beside the fits, into `_commonsample_convergence.csv`, which Appendix A prints |
| 9c | `scripts/09c_compare_aperiodic_grouped.R` | **HPC** | the same two models compared by participant-grouped K-fold CV on the common sample (`_aperiodic_kfold_compare.csv`). Leaving out whole participants is what makes the comparison sensitive to predictors that are constant within a participant, which leaving out single trials cannot be |
| 10 | `scripts/10_extract_descriptives.R` | **HPC** (`hpc/10_descriptives.slurm`) | observed descriptives the manuscript injects and the descriptive figures read: cognitive indices, predictor descriptives, values (`_predictor_values.csv`) and correlations, resting-state band power and PSD, the grammaticality-judgement accuracy trajectory, and the observed task structure (`_task_specs.csv`) |
| 11 | `scripts/11_extract_predictor_reliability.R` | **HPC** (`hpc/11_predictor_reliability.slurm`) | permutation split-half reliability (Spearman–Brown corrected) of the three baseline cognitive predictors |
| 12 | `scripts/12_extract_gamma_attenuation.R` | local/HPC (`hpc/10_descriptives.slurm`) | share of each participant's 30–45 Hz background power that survives the 30 Hz acquisition low-pass (`_gamma_attenuation.csv`), which the manuscript's gamma disclosure injects, and its low-pass, passband and fit-range settings in `_rseeg_settings.csv`. Reads `_resting_state_psd.csv` from step 10 |
| 13 | `scripts/13_extract_task_durations.R` | local/HPC | participant-level home-task and laboratory-phase durations, written to both papers' `results/` |
| 14 | `scripts/14_extract_retest_materials.R` | local/HPC | the task versions and stimulus lists of Sessions 1 and 5 and, for the ASRT, how many participants met their Session 1 pattern sequence again (`_retest_materials.csv`), which the Method and S1 print |

Each folder below this one carries a readme of its own:
[`scripts/`](scripts/README.md) for the conventions and the ordering constraints,
[`results/`](results/README.md) for what the manuscript reads and what writes it,
[`figures/`](figures/README.md) for the diagnostic images, and
[`hpc/`](hpc/README.md) for the submission recipes.

`scripts/09_compare_aperiodic.R` and `hpc/10_compare_aperiodic.slurm` are superseded and
must not be submitted; [`scripts/README.md`](scripts/README.md) says why and how they are
guarded.

## Part A — predictive model (see script headers for full detail)

A single Bayesian multilevel Bernoulli model of trial-level grammaticality-judgement accuracy, with
the learning rate as a by-participant random slope for session/time and the baseline
predictors entered as interactions with time:

```
correct ~ z_session_time * grammatical_property
        + z_session_time * (cognitive + rs-EEG predictors)
        + (1 + z_session_time | participant_lab_ID)
```

Estimating the learning rate and the predictor effects in one model avoids the
two-stage alternative, in which a slope is extracted per participant and then
regressed on the predictors. That design biases the predictor effects through
regression dilution and understates uncertainty.

The model reports both the learning rate (the predictor × time interactions) and
attainment (modelled end-of-training accuracy). Priors are informative and tiered,
established from a citation-verified methods review (see `04_fit_brms_predictors.R`'s
header for the per-predictor magnitudes and DOIs).

**Gender-agreement companion model:** Part A is also fitted to gender agreement alone,
the property sampled at every judgement session, so that the predictor pattern can be read
on an outcome free of the cumulative design. Its trajectory declines across sessions and is
not monotone.

**De-confounded (aperiodic) robustness check:** a second Part A reference model
(`predictive_aperiodic`/`_gender`) replaces raw rs-EEG band power with the
specparam/aperiodic decomposition (Donoghue et al. 2020). It is a robustness check on the
same analysis, and it is emphatically not a second, independent discovery pass. The
pre-specification note in `04_fit_brms_predictors.R`'s header sets out three drafting
commitments that keep it an honest one. Report both models' estimates and projpred
rankings side by side. Settle which characterisation the Discussion emphasises by a
quantified model comparison, never by author preference. Never frame the aperiodic ranking
as a standalone finding. On 7 October 2026 the rankings were withdrawn for both models
alike, once they proved to follow the order the predictors were supplied in (see the
selection paragraph below), so the first commitment now covers the estimates alone and the
third no longer applies.

Both comparisons are reported. The pre-specified one is
`09b_compare_aperiodic_commonsample.R`'s PSIS-LOO on the common sample, and it is
retained. It leaves out one trial at a time, though, while the six predictors separating
the two models are constant within a participant, so it is close to blind to what is being
compared. `09c_compare_aperiodic_grouped.R` leaves out whole participants, and it is that
participant-grouped comparison the Discussion rests on. Apply the same commitments to any
future model variant added alongside an existing reference model.

**Projection-predictive selection:** `08_projpred_selection.R` runs projpred's forward
search over each Part A reference model, using participant-grouped K-fold CV with the whole
search re-run per fold (`validate_search=TRUE`), the standard guard against
selection-induced optimism. Its ordering of the individual-difference predictors is not
reported. `08c_projpred_order_diagnostic.R` showed that once the by-participant intercept
and slope are in a submodel, every participant-level candidate reaches the same projection
criterion, because those two terms absorb any predictor that is constant within
participant. The order in which the search admits the candidates is then set by the order
they are supplied in, or by rounding error, and the suggested size inherits it. The full
Part A posterior and the participant-grouped K-fold comparison carry the conclusions, and
supplement S5 reports the diagnostic (the author's decision of 7 October 2026, G13-01 in
[`../ISSUES.md`](../ISSUES.md)). Two projpred specifics,
each documented in the script header, matter here. (1) The K-fold reference refits
must go through `cvfits=`, built via `run_cvfun()`. A `folds=` argument to `cv_varsel()`
does not exist in projpred's API and is silently ignored, which reintroduces participant
leakage. (2) The selection uses the latent projection
(`get_refmodel(fit, latent = TRUE)`; Catalina, Bürkner & Vehtari 2021). The
reference model is a multilevel Bernoulli model with a correlated random slope,
and projpred's *traditional* projection fits such submodels with `lme4::glmer`,
which crashes on this random-effects structure (an `nAGQ`/PIRLS incompatibility).
The latent projection fits submodels on the linear-predictor scale via
`lme4::lmer`, avoiding the crash entirely, and is the general route projpred offers
where its traditional projection is unavailable or fails (Catalina, Bürkner & Vehtari
2021; McLatchie, Rögnvaldsson, Weber & Vehtari 2025). The Bayesian (Stan) reference
model is unchanged. Only projpred's projection method differs.

## Part B — pre/post change

Cognition (S1 vs S5): three measures fit individually, plus a joint model across
measures (shared partial pooling, used for the specificity contrasts). The
resting-state EEG block (S2 vs S6) auto-skips, because resting-state EEG was recorded
at Session 2 only and no Session-6 recording exists on ARC or OSF. `fit_rseeg_prepost()`
is retained for structural parity with the cognition pipeline and produces zero fitted
models against the current dataset. The rs-EEG measures instead enter Part A as
baseline predictors. If a future data-collection wave adds a genuine Session-6 resting
recording, refactor this into a joint band × session_prepost model (mirroring
`fit_cognition_prepost_joint`) before reporting any band-specific result standalone.

Part B intentionally uses weakly-informative priors throughout, unlike Part A's
tiered informative priors. The pre/post literature for training-induced change in
these specific measures over a comparable training regime is too sparse for a
literature-derived informative prior (Schad, Betancourt & Vasishth 2021; Depaoli &
van de Schoot 2017). This is disclosed in the manuscript's Priors section.

## Manuscript

`paper_2_neuroplasticity.qmd` (apaquarto) renders at any time and reads only the
machine-written summary CSVs, from which it computes every statistic in the Results. The
electrode set and the spectral-estimation, specparam and low-pass settings in the Method and
the supplement print from the record that the resting-state extraction steps write
(`results/_rseeg_settings.csv`). The trimming limits and frequency bands are typed, because
the scripts that apply them write no record of them, and they match the constants in those
scripts. It renders with
`quarto render paper_2_plasticity/paper_2_neuroplasticity.qmd --to apaquarto-pdf` (or
`--to apaquarto-docx`), by the same recipe as Paper 1. The results loading and the reporting helpers live
in `manuscript_setup.R`, which the manuscript's setup chunk sources, so that
`supplement.qmd`, the online supplementary material the journal receives as a separate
file (Sections S1 to S10 and Figures S1 to S5), renders from the same artefacts with the
same accessors: `quarto render paper_2_plasticity/supplement.qmd`. Helpers shared with
Paper 1 (the figure theme, the number formatters and the demographic and provenance
accessors) sit in [`../_shared/R/06_manuscript_helpers.R`](../_shared/R/06_manuscript_helpers.R).

**Environment.** Fitting and rendering are separate environments and should not be
conflated. The fits run on Oxford's ARC and HTC clusters under environment modules, with
no container involved. [`../_shared/hpc/arc_env.sh`](../_shared/hpc/arc_env.sh) loads
`R/4.5.1-gfbf-2025a` and points `R_LIBS_USER` at the project library
`$LES_BASE/Rlib/R-4.5`. CmdStan is built at `-O1` because of a GCC 14.2.0 compiler crash;
see the header of `arc_env.sh`. The per-stage recipes are in
[`hpc/README.md`](hpc/README.md) and the layout in [`../HPC_RUNBOOK.md`](../HPC_RUNBOOK.md).
Rendering happens on the Windows dev box under a different R and a different Quarto, both
recorded in Paper 1's README (`paper_1_transfer/README.md`, also in the companion
compendium named above). Versions are not restated here. `results/_provenance.csv`, written by
[`../_shared/R/04_provenance.R`](../_shared/R/04_provenance.R) whenever
`scripts/04_fit_brms_predictors.R` runs, holds the R and platform versions, the versions of
every package in `LES_PROVENANCE_PKGS` (`_shared/R/04_provenance.R`), the CmdStan version
and the seeds. The R side of the same environment is pinned in the repository's
`renv.lock`. Until a run of that script, or of the recovery script
`06b_recover_provenance.R`, has written the file, the manuscript prints
`*[version pending a pipeline run]*` in place of each version, as its Data and code
availability section explains. The file now in `results/` was written at fit time by step
04, in the 21 October 2026 refit of the reported Part A models on every judgement (HTC
9145176-9145180).

## Known risks / notes

1. Session mapping: cognitive pre/post is S1 vs S5. The neural pair is configured as S2
   vs S6, but the dataset has resting-state EEG at Session 2 only, so the resting-state
   pre/post of Part B cannot be estimated and the configured pair acts as an S2 session
   filter. See Part B above.
2. Cognitive predictors are kept out of Paper 1 so the two papers stay distinct.
