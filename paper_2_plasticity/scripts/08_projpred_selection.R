# =============================================================================
# paper_2_plasticity/scripts/08_projpred_selection.R
# Phase 3d -- Projection-predictive variable selection for the Part A model  [HPC]
# =============================================================================
#
# PURPOSE
# -------
# The Part A joint model (04_fit_brms_predictors.R) is a *reference* model that
# deliberately keeps ALL candidate baseline predictors (digit span, Stroop, ASRT,
# and -- when 03 has run -- the resting-state EEG bands + IAF), each entered as a
# main effect and as a x learning-rate (z_session_time) interaction. That full
# model is the right object for INFERENCE (it propagates every predictor's
# uncertainty), but a reader also wants to know which SUBSET of predictors carries
# the predictive signal, and how the size-0 (intercept + time only) model compares.
#
# We answer that with PROJECTION-PREDICTIVE variable selection (projpred): project
# the rich reference posterior onto nested candidate submodels and rank predictors
# by the predictive performance retained after projection. This is the recommended
# way to do post-hoc predictor selection under a Bayesian reference model because
# it (a) inherits the reference model's regularisation instead of re-estimating each
# submodel from scratch, and (b) -- with a cross-validated forward search --
# corrects the selection-induced optimism that plagues naive "fit-then-select"
# pipelines (Piironen & Vehtari 2017, doi:10.1007/s11222-016-9649-y; Piironen,
# Paasiniemi & Vehtari 2020, doi:10.1214/20-EJS1711). Because the reference model is
# a multilevel BERNOULLI model with a correlated random slope, we use the LATENT
# projection (Catalina, Buerkner & Vehtari 2021, doi:10.48550/arXiv.2109.04702):
# submodels are projected on the continuous latent (linear-predictor) scale. This
# both sidesteps a fatal lme4/nAGQ incompatibility of the traditional multilevel
# projection for this model class (see the get_refmodel call below for the full
# explanation) and is the general route projpred offers where its traditional
# projection is unavailable or fails (Catalina, Buerkner & Vehtari 2021; McLatchie,
# Rognvaldsson, Weber & Vehtari 2025, doi:10.1214/24-STS949). Predictive performance
# is reported back on the original 0/1 response scale (resp_oscale = TRUE).
#
# GUARDING AGAINST DOUBLE-DIPPING / OPTIMISTIC CV
# -----------------------------------------------
#   * validate_search = TRUE: the ENTIRE forward search (not just the final size
#     choice) is repeated inside every cross-validation fold, so the reported elpd
#     path is an out-of-sample estimate that already pays for the search. Without
#     this, the performance curve is optimistic (the selection saw the held-out
#     data). This is the exact double-dipping the references above warn about.
#   * PARTICIPANT-LEVEL grouped K-fold CV: the response is trial-level and heavily
#     clustered within participant (one participant contributes hundreds of
#     correlated judgement trials). Ordinary row-wise CV would leak a participant's
#     own trials across the train/test split and badly inflate performance. We
#     therefore assign every row of a participant to the SAME fold (grouped CV;
#     Roberts et al. 2017, doi:10.1111/ecog.02881, treat exactly this
#     hierarchical/nested-observations case -- among temporal, spatial and
#     phylogenetic structure -- as requiring block/grouped CV, of which
#     participant-grouping is one directly-named instance; matching the general
#     K-fold-for-model-selection framework of Arlot & Celisse 2010,
#     doi:10.1214/09-SS054), matching the (1 + z_session_time | participant_lab_ID)
#     grouping of the reference model. The grouped fold vector is threaded through
#     run_cvfun(..., folds=) to build a `cvfits` object, which is then passed to
#     cv_varsel() as `cvfits=`; the note at that call in run_projpred_one() below
#     explains why cv_varsel() cannot take the folds directly.
#
# The predictive metric is elpd (log predictive density) and, for the Bernoulli
# response, classification accuracy. Both are reported as projpred's own difference to
# the REFERENCE model, i.e. to the full Part A fit, so a submodel row of roughly zero
# means that submodel has recovered the reference model's predictive performance
# (Piironen, Paasiniemi & Vehtari 2020). The size-0 (intercept-only) submodel is one of
# the rows and carries a large negative difference; it is not the baseline.
#
# DATA QUIRKS HANDLED (see 02/04 + project brief)
# -----------------------------------------------
#   * Declining N by session, and some participants/sessions missing a property:
#     we operate on EXACTLY the rows the reference model was fit to (fit$data, which
#     04 already NA-dropped on the response, time and the present predictors), so no
#     new rows or predictors are introduced here.
#   * Item codes reused across languages: irrelevant to Part A (the model has no
#     item term; the grouping factor is participant), but we never key on item.
#   * Class balance for "decoding": Part A is a *generative* accuracy model, not a
#     discriminative decoder, so no per-fold class re-balancing is required. The base
#     rate is recorded as base_rate in <model>_projpred_summary.rds, so that an accuracy
#     figure can be read against it. It is not in the path CSV. 08b, which has no data,
#     carries it over from the summary 08 wrote, or leaves it NA when there is none.
#   * A participant with too few rows to appear in every fold is fine under grouped
#     CV (it simply lands in one fold); we guard only against degenerate cases
#     (fewer participants than requested folds -> reduce K).
#
# OUTPUTS (to paper2_results())
#   <model>_cvfits.rds            the K genuine, participant-grouped brms refits
#                                 (run_cvfun() output; cached so a re-run against the
#                                 same reference fit never repeats the expensive
#                                 refits). The cache carries a stamp of the reference
#                                 fit, fold vector and seed it was built from; see
#                                 .les_cvfits_usable().
#   <model>_projpred_path.csv     solution path, one row per submodel size, with the
#                                 columns model, size (the forward-search step, equal
#                                 to the number of terms, with no separate rank
#                                 column), predictor (the term added at that size),
#                                 elpd, elpd_se, elpd_diff and elpd_diff_se (vs the
#                                 reference model), acc, acc_se, acc_diff,
#                                 cv_prop_diag, suggested_size, is_suggested, n_folds,
#                                 n_participants, and the search settings read back from
#                                 the cv_varsel object: nterms_max, nclusters_search and
#                                 ndraws_pred
#   <model>_projpred_summary.rds  suggested size + the ranked predictor list + meta,
#                                 including base_rate, the same search settings, and the
#                                 reference-ceiling diagnostics ref_beaten, max_z_vs_ref
#                                 and suggested_size_best (see .les_selection_summary())
#   <model>_projpred_varsel.rds   the full cv_varsel object (for later plots)
#   _projpred_path.csv            a convenience concatenation of whatever per-model
#                                 path CSVs are in the results store, so it can mix
#                                 runs. The manuscript does not read it.
#
# USAGE (HPC; heavy -- grouped, search-validated CV over a trial-level Bernoulli model)
#   Rscript 08_projpred_selection.R              # both raw-band Part A fits, if cached
#   Rscript 08_projpred_selection.R pooled       # pooled reference only
#   Rscript 08_projpred_selection.R gender       # gender-only reference only
#   Rscript 08_projpred_selection.R aperiodic         # de-confounded (specparam) pooled
#   Rscript 08_projpred_selection.R aperiodic_gender  # de-confounded gender-only
# The two aperiodic invocations are opt-in and are NOT run when no argument is given.
# The manuscript reads the pooled, gender and aperiodic paths only; no reader consumes an
# aperiodic_gender path, so no job script requests one.
#
# Env knobs:
#   LES_PROJPRED_NFOLDS      grouped CV folds over participants (default 10)
#   LES_PROJPRED_NDRAWS      clustered draws used during the projection search, i.e.
#                            cv_varsel's `nclusters` (default 20)
#   LES_PROJPRED_NDRAWS_PRED draws used to EVALUATE each submodel's performance, i.e.
#                            cv_varsel's `ndraws_pred` (default 400)
#   LES_PROJPRED_NTERMS      max solution-path size, applied to every model in the run.
#                            Unset, each model takes its as-run setting from
#                            .les_nterms_for() below: projpred's own default,
#                            min(19, number of candidate terms), for the pooled and
#                            aperiodic references, and the full candidate set for the
#                            gender-agreement reference.
#   LES_PROJPRED_CORES       concurrent chains for each run_cvfun refit, via mc.cores
#                            (default: SLURM_CPUS_PER_TASK, else 1). cv_varsel itself
#                            always runs sequentially; see the note on parallelism below.
# The two draw counts are projpred's own cv_varsel defaults, so a run with neither variable
# set is the documented default projpred configuration. Both are written to the path CSV
# and the summary, so the supplement need not transcribe them.
# =============================================================================

suppressPackageStartupMessages({
  source(here::here("_shared", "R", "00_paths.R"))
  source(here::here("_shared", "R", "01_bayesian_settings.R"))
  source(here::here("_shared", "R", "06_helpers.R"))           # les_participant_folds()
  source(here::here("paper_2_plasticity", "scripts", "_config.R"))
  library(brms)
  library(dplyr)
})

# --- Require projpred ------------------------------------------------------------
# projpred needs loo and brms, both present, so it is the one further dependency. It is
# pinned in renv.lock but is not installed by the smaller cluster bootstrap script. A
# missing projpred therefore stops the run with the pinned-environment recovery route:
# nothing here installs a package from inside a batch job, which would take an unpinned
# version over the network and change the environment the run then records. digest (also
# pinned) stamps the cvfits cache.
for (.pkg in c("projpred", "digest")) {
  if (!requireNamespace(.pkg, quietly = TRUE)) {
    stop("[projpred] package '", .pkg, "' is not installed. Restore the pinned environment ",
         "with sbatch _shared/hpc/00_restore_environment.slurm (or submit_all.sh ",
         "with_restore) so that the selection runs under the recorded version.",
         call. = FALSE)
  }
}

# A positive integer from an environment variable, or the default when it is unset. A set
# but malformed value stops the run, because a silent fallback would let the log and the
# artefacts disagree about the configuration that produced them.
.les_env_count <- function(var, default) {
  v <- Sys.getenv(var, unset = "")
  if (!nzchar(v)) return(as.integer(default))
  n <- suppressWarnings(as.integer(v))
  if (is.na(n) || n < 1L || as.character(n) != trimws(v))
    stop("[projpred] ", var, "=", v, " is not a positive integer.", call. = FALSE)
  n
}

# Concurrent chains for each run_cvfun refit; use the SLURM allocation if set.
.les_projpred_cores <- .les_env_count("LES_PROJPRED_CORES",
                                      Sys.getenv("SLURM_CPUS_PER_TASK", unset = "1"))

# Grouped-CV fold count (over participants). Default 10 (the slurm sets it): grouped
# 10-fold corrects the forward-search selection optimism better than 5 while remaining
# tractable. Grouped leave-one-participant-out (K = n participants) is NOT used: the
# cvfits mechanism holds all K reference-model refits in memory at once, so K ~ 55 would
# need hundreds of GB (even K = 5 OOM'd before the FORK fix); LOO is therefore infeasible
# here, and grouped 10-fold is the rigorous, memory-feasible choice (Roberts et al. 2017).
.les_nfolds <- .les_env_count("LES_PROJPRED_NFOLDS", 10L)
# Clustered draws for the search and draws for the performance evaluation. Both defaults
# are projpred's own (cv_varsel's nclusters = 20 and ndraws_pred = 400): clustering keeps
# the many search projections affordable, and the larger evaluation set keeps the Monte
# Carlo error of each submodel's elpd small next to its cross-validation SE.
.les_ndraws      <- .les_env_count("LES_PROJPRED_NDRAWS", 20L)
.les_ndraws_pred <- .les_env_count("LES_PROJPRED_NDRAWS_PRED", 400L)
.les_nterms_env  <- if (nzchar(Sys.getenv("LES_PROJPRED_NTERMS"))) {
  .les_env_count("LES_PROJPRED_NTERMS", NA_integer_)
} else NULL

# Maximum solution-path size for one reference model. NULL hands the choice to projpred,
# whose default is min(19, number of candidate terms) and which says "Cutting off the
# search at size 19" in the log when that cap binds; it does NOT mean the full set. The
# reported paths were run like this: the pooled raw-band search was cut at 19 of its 23
# terms (HTC 8826760), which the manuscript reports as a capped search; the aperiodic
# search holds 19 terms once the fold-constant blocks are out, so the default reaches all
# of them (8910229); and the gender-agreement search ran to all 21 of its terms (8826761,
# whose log has no cut-off message), which the manuscript reports as the one full-length
# search. That run took its length from an LES_PROJPRED_NTERMS exported at submission and
# recorded nowhere; projpred caps any value at the number of candidates, so every value
# from 21 up gives the same search. Recording the setting here, keyed by model, lets a run
# with no LES_PROJPRED_NTERMS reproduce all three paths. Inf asks for every term, and
# run_projpred_one() turns it into that count.
#   model_id  character scalar, a value of LES_P2_MODELS
# Returns NULL or a positive number.
.les_nterms_for <- function(model_id) {
  if (!is.null(.les_nterms_env)) return(.les_nterms_env)
  if (identical(model_id, LES_P2_MODELS[["predictive_gender"]])) return(Inf)
  NULL
}

# --- Parallelism -------------------------------------------------------------------
# Only run_cvfun's K reference refits run in parallel, and only across the four chains of
# one refit at a time. brms 2.23.0's kfold() dispatches the folds through
# future.apply::future_lapply(future.seed = TRUE), and with no future::plan() set the
# folds run one after another. Each refit goes through update() and brm(), which take
# their chain cores from getOption("mc.cores"), so mc.cores is set around run_cvfun and
# reset afterwards. No foreach backend is involved: an earlier version registered a PSOCK
# cluster for these refits, but kfold never dispatched work to it, so its workers sat idle.
# cv_varsel ITSELF runs SEQUENTIALLY: on this trial-level Bernoulli workload every
# parallel cv_varsel backend failed. A PSOCK cv_varsel serialises the huge reference model
# + cvfits to each worker and exhausted 240 GB. A FORK cv_varsel either runs out of memory
# when a worker ships its per-fold projection back over the socket (the aperiodic model
# reached 469 GB under a 480 GB cap and 945 GB under a 960 GB cap) or DEADLOCKS with every
# worker idle at 0% CPU (the raw model hung for about 28 h, six forked workers sleeping on
# about 388 GB). Sequential keeps memory to one projection at a time (peak 128 GB for the
# pooled model, HTC 8826760), with no socket serialisation and no forking, so it is the
# only robust option; the `long` partition absorbs the extra wall-time.

# The participant-grouped fold builder, les_participant_folds(), lives in
# _shared/R/06_helpers.R and is shared with 09c_compare_aperiodic_grouped.R: every row of
# a participant_lab_ID gets the same fold, and participants (not rows) are dealt
# round-robin over a seeded shuffle into K near-equal groups (grouped K-fold; Roberts et
# al. 2017).

# -----------------------------------------------------------------------------
# Load a cached Part A reference fit by its brms `file=` cache (NO refit).
# -----------------------------------------------------------------------------
# 04 caches via les_brm(file = paper2_results(model_id)), i.e. brms writes
# paper2_results("<model_id>.rds"); brms::brm(file=...) reloads that object.
.les_load_reference <- function(model_id) {
  cache <- paper2_results(model_id)            # path WITHOUT extension (brms convention)
  rds   <- paste0(cache, ".rds")
  if (!file.exists(rds)) return(NULL)
  # Reload only -- passing file= to brm() returns the cached fit without sampling.
  fit <- brms::brm(file = cache)
  fit
}

# Identity of a fitted reference model: a hash of its posterior draws. Any refit, whether
# of changed data, formula, priors or sampler settings, changes the draws, while re-saving
# the same fit (09b attaches its loo with add_criterion(file =), which moves the file's
# mtime) does not. That is why caches built from a reference fit are keyed on this and not
# on file dates.
#   fit  a brmsfit
# Returns a character scalar.
.les_fit_id <- function(fit) digest::digest(as.matrix(fit), algo = "xxhash64")

# -----------------------------------------------------------------------------
# Candidate search blocks for one reference model (NULL = projpred's defaults).
# -----------------------------------------------------------------------------
# A predictor that is constant within a cross-validation fold makes that fold's
# projection a rank-deficient weighted least squares, and projpred's Armadillo solver
# then stops the whole run with "solve(): solution not found". That is what killed the
# aperiodic selection (HTC 8826762) after 34 h, at about the fifth of ten folds. The
# cause is not a coding error: specparam defines oscillation-adjusted band power as the
# summed height of the peaks fitted inside the band and returns zero when the band holds
# no peak, and the absence of a peak is evidence of no periodic activity at that
# frequency rather than a missing observation (Donoghue et al., 2020; the specparam FAQ is
# explicit that one should not read periodic activity into a band with no fitted peak).
# The zero is therefore the right measurement. It is simply not a usable
# individual-differences predictor here, because a theta peak was fitted in one
# participant and a beta peak in nine, so the variable is constant across whole folds.
#
# The guard is stated as the numerical condition rather than as a list of variable
# names, so it keeps working if the decomposition is re-run and a different band turns
# out to be empty, and it does nothing at all on a model whose predictors all vary.
# The REFERENCE model is left untouched: every coefficient the manuscript reports comes
# from it, and the raw-band and aperiodic reference models must keep the same terms for
# the cross-validation comparison between them to be like for like. Only the space the
# forward search may move through is restricted.
#
# The restriction is applied to projpred's own default search blocks, never to bare
# term labels. When search_terms is NULL, parse_args_varsel() builds the blocks with
# split_formula(), which bundles each interaction with its main effects and the
# by-participant slope with z_session_time. That bundling is what keeps the forward
# search hierarchical, and the blocks include the group-level terms. The 18 September
# version passed the surviving population-level labels instead, and HTC 8861266 showed
# the cost: the participant intercept and slope were absent from every submodel, an
# interaction entered at step 1 before either of its main effects, and suggest_size()
# returned the path length because no submodel came within one SE of the reference
# model. A custom search_terms is the whole candidate set (projpred 2.10.0, ?varsel,
# Details), so dropping only the blocks that touch a fold-constant variable leaves every
# other candidate, and the order constraints, exactly as in the pooled and gender
# searches. split_formula() is internal; renv.lock pins projpred at 2.10.0.
#   fit       the reference brmsfit, whose formula lists the population-level terms
#   refmodel  its projpred reference model
#   folds     integer fold id per row of fit$data, in row order (les_participant_folds()
#             returns exactly that, so the vector indexes the data with no lookup)
#   model_id  character scalar, used in messages
# Returns NULL when no predictor is fold-constant (projpred then builds its defaults),
# otherwise the character vector of kept blocks. Stops if a group-level block would go.
.les_search_blocks <- function(fit, refmodel, folds, model_id) {
  dat <- fit$data
  .cand <- tryCatch(attr(stats::terms(stats::formula(fit$formula)), "term.labels"),
                    error = function(e) character(0))
  .cand <- .cand[!grepl("\\|", .cand)]          # population-level terms only
  .vars_of <- function(tm) all.vars(stats::as.formula(paste("~", tm)))
  .deg_vars <- Filter(function(v) {
    x <- dat[[v]]
    # Constant within any fold. A factor or the grouping variable is never flagged.
    is.numeric(x) && any(vapply(split(x, folds),
                                function(g) length(unique(g[!is.na(g)])) < 2L, logical(1)))
  }, intersect(unique(unlist(lapply(.cand, .vars_of))), names(dat)))
  if (!length(.deg_vars)) return(NULL)
  .blocks  <- projpred:::split_formula(refmodel$formula, data = refmodel$fetch_data())
  .touches <- vapply(.blocks, function(b) any(.vars_of(b) %in% .deg_vars), logical(1))
  search_terms <- .blocks[!.touches]
  if (!all(grep("|", .blocks, fixed = TRUE, value = TRUE) %in% search_terms))
    stop("[projpred] ", model_id, " | a group-level search block was dropped; ",
         "refusing to run a selection whose submodels lack the participant terms.",
         call. = FALSE)
  message("[projpred] ", model_id, " | excluded from the search (constant within at ",
          "least one fold): ",
          paste(.cand[vapply(.cand, function(tm) any(.vars_of(tm) %in% .deg_vars),
                             logical(1))], collapse = ", "),
          " | ", length(search_terms), " of ", length(.blocks), " default search blocks kept")
  search_terms
}

# -----------------------------------------------------------------------------
# May a cached cvfits object be reused for this reference fit and fold vector?
# -----------------------------------------------------------------------------
# The cache used to be keyed on the model name alone, so a reference fit refitted on
# changed data (the Stroop rescore of 11 September, the exclusion of 16 September) left
# its old refits in place to be reused silently, and cv_varsel() reads the fold vector
# back out of the cvfits object, so a stale cache also reinstated its own folds while the
# log printed the fresh ones. A cache written by this version carries a stamp,
# attr(cvfits, "les_stamp") = list(fit_id, folds, seed), and is reused only when all three
# match. A cache written before the stamp existed (every cache built up to September
# 2026) is reused only when its fold vector matches and the file is newer than the
# reference fit's .rds, the best evidence such a cache can offer, and the log says so.
# Anything else is rebuilt, which costs the K refits again (about 15 h for the pooled
# model, 3 h for the gender model) but can never pair a selection with another model's
# refits.
#   cvfits     the object read from <model_id>_cvfits.rds
#   fit_id     .les_fit_id() of the current reference fit
#   fold_info  the list from les_participant_folds()
#   paths      list(cvfits = <cache path>, reference = <reference fit .rds path>)
#   model_id   character scalar, used in messages
# Returns TRUE or FALSE, with a message saying why.
.les_cvfits_usable <- function(cvfits, fit_id, fold_info, paths, model_id) {
  folds_ok <- isTRUE(all.equal(as.integer(attr(cvfits, "folds")), fold_info$folds))
  stamp <- attr(cvfits, "les_stamp")
  if (!is.null(stamp)) {
    ok <- identical(stamp$fit_id, fit_id) && folds_ok && identical(stamp$seed, LES_SEED)
    message("[projpred] ", model_id, " | cached cvfits ",
            if (ok) "match the reference fit, folds and seed; reusing them"
            else "were built from a different reference fit, folds or seed; rebuilding")
    return(ok)
  }
  newer <- isTRUE(file.mtime(paths$cvfits) > file.mtime(paths$reference))
  ok <- folds_ok && newer
  message("[projpred] ", model_id, " | cached cvfits carry no stamp (written before ",
          "October 2026); folds ", if (folds_ok) "match" else "DIFFER", ", cache ",
          format(file.mtime(paths$cvfits), "%Y-%m-%d %H:%M"), " vs reference fit ",
          format(file.mtime(paths$reference), "%Y-%m-%d %H:%M"), " -> ",
          if (ok) "reusing them (fit identity unverifiable)" else "rebuilding")
  ok
}

# -----------------------------------------------------------------------------
# projpred's suggested size, with its failure modes made visible.
# -----------------------------------------------------------------------------
# suggest_size() with its defaults (baseline = "ref") returns the smallest size whose
# cross-validated elpd difference to the REFERENCE model has an upper one-SE bound reaching
# zero (Piironen, Paasiniemi & Vehtari 2020). Two outcomes used to pass unnoticed. An error
# became NA with no message, and the manuscript then printed "NA". And when no size meets
# the criterion, projpred 2.10.0 returns the path length itself, warning only when the
# search was cut short, so the void aperiodic run of 20 September recorded 17 as if it were
# a suggestion. Both now give NA, which the path CSV carries and the manuscript can show as
# pending, and both are reported in the log.
#   vs        a vsel object from cv_varsel()
#   model_id  character scalar, used in messages
# Returns an integer, or NA_integer_.
.les_suggest_size <- function(vs, model_id) {
  sug <- tryCatch(projpred::suggest_size(vs, stat = "elpd"),
                  error = function(e) {
                    message("[projpred] ", model_id, " | suggest_size() failed: ",
                            conditionMessage(e))
                    NA_integer_
                  })
  if (is.na(sug)) {
    warning("[projpred] ", model_id, ": no suggested size; the path may be truncated ",
            "(nterms_max) or the criterion unmet.", call. = FALSE)
    return(NA_integer_)
  }
  # The same statistic suggest_size() thresholds: the elpd difference to the reference
  # plus one SE (its default alpha = 2 * pnorm(-1) is a one-SE bound).
  smy <- as.data.frame(summary(vs, stats = "elpd", type = c("mean", "se", "diff", "diff.se"),
                               resp_oscale = TRUE)$perf_sub)
  dcol <- intersect(c("elpd.diff", "diff"), names(smy))[1]
  scol <- intersect(c("elpd.diff.se", "diff.se"), names(smy))[1]
  if (is.na(dcol) || is.na(scol)) {
    message("[projpred] ", model_id, " | could not locate the elpd difference columns to ",
            "verify suggested size ", sug, "; keeping it unverified.")
    return(as.integer(sug))
  }
  row <- smy[smy$size == sug, , drop = FALSE]
  met <- nrow(row) == 1L && isTRUE(row[[dcol]] + row[[scol]] >= 0)
  if (!met) {
    warning("[projpred] ", model_id, ": no submodel came within one SE of the reference ",
            "model; projpred returned size ", sug, " (the path length), recorded as NA.",
            call. = FALSE)
    return(NA_integer_)
  }
  as.integer(sug)
}

# -----------------------------------------------------------------------------
# The summary record of one selection (08 writes it; 08b rebuilds it from a cached vs).
# -----------------------------------------------------------------------------
# Besides the suggested size and the ranking it records the search settings read back
# from the vsel object, and three diagnostics of the premise behind suggest_size(), that
# the reference model sets the predictive ceiling. Several shipped paths break it: the
# gender-agreement submodels at sizes 4 to 9 and the aperiodic ones at sizes 6 to 8 and
# 14 beat the reference by more than one SE (up to 4.9 and 4.7 SE), while the pooled path
# never reaches it. ref_beaten flags that, max_z_vs_ref is the largest elpd_diff /
# elpd_diff_se on the path, and suggested_size_best is suggest_size() against the best
# submodel instead of the reference (baseline = "best"), the sensitivity value for when the
# reference is not the best predictor (McLatchie, Rognvaldsson, Weber & Vehtari 2025). A
# warning is logged when ref_beaten is TRUE. None of this changes the path CSV's numbers.
#   vs         the vsel object
#   path_df    the data frame from .les_projpred_path()
#   model_id   character scalar
#   sug        the suggested size from .les_suggest_size()
#   fold_info  list with $k and $n_participants
#   base_rate  share of correct responses in the reference data, or NA
#   extra      named list of further fields (08b records where its fold count came from)
# Returns the summary list.
.les_selection_summary <- function(vs, path_df, model_id, sug, fold_info, base_rate,
                                   extra = list()) {
  ranking <- .les_solution_terms(vs)
  z <- path_df$elpd_diff / path_df$elpd_diff_se
  ref_beaten <- any(path_df$elpd_diff - path_df$elpd_diff_se > 0, na.rm = TRUE)
  if (ref_beaten) {
    warning(sprintf(paste0("[projpred] %s: submodels beat the reference model by more ",
                           "than one SE (largest elpd_diff/SE = %.1f), so suggest_size()'s ",
                           "premise that the reference sets the ceiling does not hold; read ",
                           "the suggested size as a range (see suggested_size_best)."),
                    model_id, max(z, na.rm = TRUE)), call. = FALSE)
  }
  sug_best <- tryCatch(as.integer(projpred::suggest_size(vs, stat = "elpd", baseline = "best",
                                                         warnings = FALSE)),
                       error = function(e) {
                         message("[projpred] ", model_id, " | suggest_size(baseline = ",
                                 "\"best\") failed: ", conditionMessage(e))
                         NA_integer_
                       })
  c(list(
    model                = model_id,
    suggested_size       = sug,
    suggested_size_best  = sug_best,
    ref_beaten           = ref_beaten,
    max_z_vs_ref         = if (all(is.na(z))) NA_real_ else max(z, na.rm = TRUE),
    solution_path        = ranking,
    n_candidate_terms    = length(ranking),
    n_participants       = fold_info$n_participants,
    n_folds              = fold_info$k,
    nterms_max           = path_df$nterms_max[1],
    nclusters_search     = path_df$nclusters_search[1],
    ndraws_pred          = path_df$ndraws_pred[1],
    base_rate            = base_rate,
    validate_search      = isTRUE(vs$validate_search),
    cv_method            = "participant-grouped kfold",
    projpred_version     = as.character(vs$projpred_version)
  ), extra)
}

# -----------------------------------------------------------------------------
# Run projpred cv_varsel on one reference fit and write the tidy artefacts.
# -----------------------------------------------------------------------------
#   model_id  character scalar, a value of LES_P2_MODELS whose fit 04 has cached
# Returns the path data frame invisibly, or invisible NULL when the cached fit is missing.
# Writes, under paper2_results(): <model_id>_cvfits.rds (reused when its stamp matches,
# so the refits are not repeated), <model_id>_projpred_varsel.rds,
# <model_id>_projpred_path.csv and <model_id>_projpred_summary.rds. It sets
# options(mc.cores) to LES_PROJPRED_CORES for run_cvfun() and puts the previous value back
# afterwards. run_cvfun() and cv_varsel() are passed seed = LES_SEED, and
# les_participant_folds() calls set.seed(LES_SEED) without restoring the previous RNG
# state. The fold count, draw counts, path length and cores come from LES_PROJPRED_* (and
# SLURM_CPUS_PER_TASK), read when this file is sourced.
run_projpred_one <- function(model_id) {
  fit <- .les_load_reference(model_id)
  if (is.null(fit)) {
    message("[projpred] cached reference '", model_id, ".rds' not found -- skipping ",
            "(run 04 on the HPC first).")
    return(invisible(NULL))
  }
  dat <- fit$data
  message(sprintf("[projpred] %s | %d rows | %d participants",
                  model_id, nrow(dat), dplyr::n_distinct(dat$participant_lab_ID)))

  fold_info <- les_participant_folds(dat, .les_nfolds)
  message(sprintf("[projpred] grouped %d-fold CV over %d participants (fold sizes: %s)",
                  fold_info$k, fold_info$n_participants,
                  paste(fold_info$fold_sizes, collapse = "/")))

  # --- LATENT projection (Catalina, Buerkner & Vehtari 2021) ------------------
  # `latent = TRUE` is required here. The reference model carries a CORRELATED random
  # slope+intercept, (1 + z_session_time | participant_lab_ID).
  # Under projpred's TRADITIONAL projection, multilevel Bernoulli submodels are fit
  # with lme4::glmer, whose PIRLS-convergence-failure auto-retry escalates nAGQ; but
  # lme4 rejects nAGQ > 1 for ANY non-scalar (>1-term) random-effects structure, so
  # the forward search crashes with "nAGQ > 1 is only available for models with a
  # single, scalar random-effects term". This was hit on the cluster (the traditional
  # projection failed at 80% of the search) and reproduced in a standalone lme4 test
  # (nAGQ>1 fails for any model with >1 RE term, correlated OR uncorrelated -- so
  # simplifying the RE structure would NOT fix it without dropping the random slope,
  # which is the model's whole point). The latent projection instead fits submodels on
  # the continuous latent (linear-predictor) scale via lme4::lmer (no nAGQ, no PIRLS
  # loop), so the crash is structurally unreachable (verified against projpred
  # source: get_refmodel(latent=TRUE) sets the submodel family to gaussian-identity,
  # which routes fit_glmer_callback to its lmer branch, never reaching the glmer
  # call). The Bayesian Stan reference model itself is left completely unchanged.
  # Latent projection is the general route projpred offers where its traditional
  # projection is unavailable or fails (Catalina, Buerkner & Vehtari 2021; McLatchie,
  # Rognvaldsson, Weber & Vehtari 2025, doi:10.1214/24-STS949). For a brms bernoulli
  # response projpred supplies the response-scale back-transform helpers internally (no
  # latent_ll_oscale / latent_ppd_oscale needed); response-scale (0/1) performance is
  # then requested via resp_oscale = TRUE at the summary stage (.les_projpred_path
  # below).
  refmodel <- projpred::get_refmodel(fit, latent = TRUE)

  # Solution-path length, as run for this model (see .les_nterms_for()). Inf becomes the
  # number of candidate terms, counted as projpred counts them for nterms_all, so the value
  # passed and recorded is the integer the gender-agreement search actually ran to.
  nterms_max <- .les_nterms_for(model_id)
  if (!is.null(nterms_max) && is.infinite(nterms_max)) {
    nterms_max <- projpred:::count_terms_in_formula(refmodel$formula) - 1L
  }
  message("[projpred] ", model_id, " | nterms_max = ",
          if (is.null(nterms_max)) "projpred default, min(19, candidate terms)" else nterms_max)

  # Degenerate candidate predictors are kept out of the SEARCH (see .les_search_blocks()).
  search_terms <- .les_search_blocks(fit, refmodel, fold_info$folds, model_id)

  # --- Genuine, PARTICIPANT-GROUPED K-fold reference-model refits ---------------
  # cv_varsel() has NO `folds=` argument (verified against projpred's actual API,
  # CRAN 2.10.0, cross-checked byte-for-byte against GitHub master): passing one is
  # silently absorbed into `...` and has NO effect whatsoever. Left as it was, this
  # would make cv_varsel(cv_method="kfold") fall back to its internal get_kfold()
  # default, which -- because no `cvfits` is supplied -- generates a FRESH,
  # RANDOMLY-RESEEDED, ROW-LEVEL (ungrouped) fold assignment via cv_folds() every
  # run, silently discarding fold_info$folds and reintroducing exactly the
  # participant-level leakage this function exists to prevent (the response is
  # trial-level and heavily clustered within participant). The documented, correct
  # mechanism is run_cvfun(..., folds=): it attaches the user's exact fold vector as
  # the "folds" attribute of the returned `cvfits` object, which get_kfold() then
  # reads back verbatim (no reseeding) -- so `cvfits=`, not `folds=`, must go to
  # cv_varsel(). run_cvfun() triggers the K genuine brms::kfold() refits of the
  # reference model itself (brms supplies this via get_refmodel.brmsfit()'s default
  # cvfun), so this step is the expensive one, not cv_varsel() itself. Cached to
  # disk (parallel to the reference fit's own brms file= cache) so a re-run of this
  # script never repeats the K refits once they have succeeded for this reference fit.
  # The refits run one fold after another with their four chains concurrent, through
  # mc.cores (see the note on parallelism above); a refit takes about 1.5 h for the
  # pooled model and 15 min for the gender model (HTC 8826760 and 8826761).
  old_mc <- options(mc.cores = .les_projpred_cores)
  on.exit(options(old_mc), add = TRUE)
  fit_id      <- .les_fit_id(fit)
  cvfits_path <- paper2_results(paste0(model_id, "_cvfits.rds"))
  ref_rds     <- paste0(paper2_results(model_id), ".rds")
  cvfits <- if (file.exists(cvfits_path)) readRDS(cvfits_path) else NULL
  if (!is.null(cvfits) &&
      !.les_cvfits_usable(cvfits, fit_id, fold_info,
                          list(cvfits = cvfits_path, reference = ref_rds), model_id)) {
    cvfits <- NULL
  }
  if (is.null(cvfits)) {
    message(sprintf("[projpred] %s | running %d genuine participant-grouped brms refits ",
                    model_id, fold_info$k), "(run_cvfun), chains over mc.cores = ",
            .les_projpred_cores, "...")
    cvfits <- projpred::run_cvfun(refmodel, folds = fold_info$folds, seed = LES_SEED)
    attr(cvfits, "les_stamp") <- list(fit_id = fit_id, folds = fold_info$folds,
                                      seed = LES_SEED)
    les_assert_readonly_data(cvfits_path)
    saveRDS(cvfits, cvfits_path)
  }

  # cv_varsel runs sequentially (parallel = FALSE) -- one per-fold projection at a time --
  # which is the only configuration that neither OOMs nor deadlocks on this workload (see
  # the note on parallelism above). mc.cores goes back to 1 for it, as in the runs behind
  # the shipped paths.
  options(mc.cores = 1L)
  message("[projpred] ", model_id, " | cv_varsel running SEQUENTIALLY (parallel = FALSE).")

  # cv_varsel with the pre-built, participant-grouped cvfits + validate_search=TRUE.
  # method="forward" is the default and the one whose search we cross-validate.
  vs <- projpred::cv_varsel(
    refmodel,
    method          = "forward",
    cv_method       = "kfold",
    cvfits          = cvfits,              # genuine, participant-grouped K-fold refits
    validate_search = TRUE,                # cross-validate the WHOLE search (anti-optimism)
    ndraws_pred     = .les_ndraws_pred,    # draws for performance evaluation
    nclusters       = .les_ndraws,         # clustered draws for the projection search (speed)
    nterms_max      = nterms_max,
    search_terms    = search_terms,        # NULL unless a term is fold-degenerate (above)
    seed            = LES_SEED,
    parallel        = FALSE,               # sequential per-fold CV (no OOM, no deadlock)
    verbose         = TRUE
  )

  saveRDS(vs, paper2_results(paste0(model_id, "_projpred_varsel.rds")))

  # The varsel object is on disk before anything below can fail, so 08b can rebuild the
  # path and the summary from it without repeating the cross-validation.
  sug <- .les_suggest_size(vs, model_id)

  path_df <- .les_projpred_path(vs, model_id, sug, fold_info)
  utils::write.csv(path_df, paper2_results(paste0(model_id, "_projpred_path.csv")),
                   row.names = FALSE)

  summ <- .les_selection_summary(vs, path_df, model_id, sug, fold_info,
                                 base_rate = mean(dat[[.les_response_name(fit)]] == 1,
                                                  na.rm = TRUE))
  saveRDS(summ, paper2_results(paste0(model_id, "_projpred_summary.rds")))

  message(sprintf("[projpred] %s | suggested size = %s (against the best submodel: %s) | ranking: %s",
                  model_id, ifelse(is.na(sug), "NA", sug),
                  ifelse(is.na(summ$suggested_size_best), "NA", summ$suggested_size_best),
                  paste(summ$solution_path, collapse = " > ")))
  invisible(path_df)
}

# --- response variable name (Bernoulli: usually "correct") --------------------
.les_response_name <- function(fit) {
  rn <- tryCatch(all.vars(brms::brmsterms(fit$formula)$respform)[1],
                 error = function(e) NA_character_)
  if (is.na(rn) || !rn %in% names(fit$data)) rn <- names(fit$data)[1]
  rn
}

# --- ordered predictor ranking from the cv_varsel object ----------------------
# The full-data ranking, from ranking() (projpred >= 2.6; renv.lock pins 2.10.0). A
# failure is reported and gives an empty ranking, so the summary is still written beside
# the varsel object it describes.
.les_solution_terms <- function(vs) {
  st <- tryCatch(projpred::ranking(vs)$fulldata, error = function(e) {
    warning("[projpred] ranking() failed: ", conditionMessage(e), call. = FALSE)
    character(0)
  })
  as.character(st)
}

# -----------------------------------------------------------------------------
# Tidy the performance-vs-size path into a data frame.
# -----------------------------------------------------------------------------
# projpred::summary(vs) yields per-size predictive stats (elpd etc.) for the submodels,
# each already expressed as a difference to the REFERENCE model (the full Part A fit).
# We copy those differences through unchanged, so elpd_diff below is "delta-elpd vs the
# reference model", and the size-0 submodel is simply the first row of that path, not a
# baseline of zero.
# resp_oscale = TRUE: under the LATENT projection the search runs on the latent
# (linear-predictor) scale, but predictive performance must be reported on the
# ORIGINAL 0/1 response scale (projpred back-transforms it via the binomial helpers
# it supplies internally for a bernoulli reference). resp_oscale defaults to TRUE,
# but we state it explicitly. Accuracy ("acc") should be available for the binomial
# family, but if a given projpred version restricts it under the latent projection
# we fall back to elpd alone (elpd is the primary selection statistic regardless).
#   vs              the vsel object from projpred::cv_varsel()
#   model_id        character scalar, copied into the model column
#   suggested_size  integer, or NA when suggest_size() failed
#   fold_info       list with $k and $n_participants (from les_participant_folds(), or the
#                   list 08b builds)
# Returns a data.frame with one row per submodel size, with the columns listed under
# OUTPUTS in the header. Writes nothing. Stops when summary() yields no per-size rows, or
# no size or term column: numbering the rows by position, as an earlier version did,
# would attach terms and sizes to the wrong rows without any sign of it.
.les_projpred_path <- function(vs, model_id, suggested_size, fold_info) {
  smy <- tryCatch(
    summary(vs, stats = c("elpd", "acc"),
            type = c("mean", "se", "diff", "diff.se"), resp_oscale = TRUE),
    error = function(e) {
      # Whatever the error, it is printed, so a failure with another cause than an
      # unavailable accuracy statistic is not mistaken for one.
      message("[projpred] summary() with accuracy failed for ", model_id, " (",
              conditionMessage(e), ") -- reporting elpd only.")
      summary(vs, stats = "elpd",
              type = c("mean", "se", "diff", "diff.se"), resp_oscale = TRUE)
    })
  # projpred 2.10 stores the per-size performance path in $perf_sub (the reference
  # row is separate, in $perf_ref); older versions used $perf_stats or $selection, which
  # 08b may meet in a varsel object cached under one of them. The slot names are tried
  # in turn so the extractor reads objects from across projpred versions.
  perf <- smy$perf_sub
  if (is.null(perf)) perf <- smy$perf_stats
  if (is.null(perf)) perf <- smy$selection
  perf <- as.data.frame(perf)
  if (!nrow(perf))
    stop("projpred summary() returned no per-size rows for ", model_id,
         " (available slots: ", paste(names(smy), collapse = ", "), ")")

  # Column names differ across projpred versions.
  size_col <- intersect(c("size", "nterms"), names(perf))[1]
  term_col <- intersect(c("ranking_fulldata", "solution_terms", "predictor", "term"),
                        names(perf))[1]
  if (is.na(size_col) || is.na(term_col))
    stop("projpred summary() for ", model_id, " has no size or term column (columns: ",
         paste(names(perf), collapse = ", "), ")", call. = FALSE)

  out <- data.frame(
    model         = model_id,
    size          = perf[[size_col]],
    predictor     = as.character(perf[[term_col]]),
    stringsAsFactors = FALSE
  )
  # With two stats requested projpred prefixes every column (elpd.se, acc.se, ...);
  # the elpd-only fallback drops the prefix (se, diff, diff.se). Try prefixed first.
  cp <- function(...) {
    for (nm in c(...)) if (nm %in% names(perf)) return(perf[[nm]])
    NA_real_
  }
  out$elpd            <- cp("elpd")
  out$elpd_se         <- cp("elpd.se", "se")
  out$elpd_diff       <- cp("elpd.diff", "diff")      # vs reference (projpred convention)
  out$elpd_diff_se    <- cp("elpd.diff.se", "diff.se")
  out$acc             <- cp("acc")
  out$acc_se          <- cp("acc.se")
  out$acc_diff        <- cp("acc.diff")
  # Fold-wise ranking-stability diagnostic: the proportion of CV folds in which the
  # predictor added at this size occupied this rank. projpred's summary() already
  # computes it in $perf_sub; retaining it lets the manuscript report how stable the
  # "entered at step k" ordering is across folds, rather than presenting a single
  # full-data path as if it were definitive.
  out$cv_prop_diag    <- cp("cv_proportions_diag", "cv_proportions.diag", "cv_proportions")
  out$suggested_size  <- suggested_size
  out$is_suggested    <- !is.na(suggested_size) & out$size == suggested_size
  out$n_folds         <- fold_info$k
  out$n_participants  <- fold_info$n_participants
  # The search settings, read back from the object that produced the path rather than
  # from the environment, so 08b records them too and a file cannot describe settings it
  # was not produced under: the path length, the clustered draws of the search and the
  # draws of the performance evaluation. NA for an object that does not carry them.
  .or_na <- function(x) if (is.null(x) || !length(x)) NA_real_ else as.numeric(x[1])
  out$nterms_max       <- .or_na(vs$nterms_max)
  out$nclusters_search <- .or_na(vs$nprjdraws_search)
  out$ndraws_pred      <- .or_na(vs$nprjdraws_eval)
  out
}

# -----------------------------------------------------------------------------
# Concatenate whatever per-model path CSVs are in the results store into
# _projpred_path.csv. The manuscript does not read the result (it reads the per-model
# files), and rows from different runs can sit side by side in it.
# -----------------------------------------------------------------------------
pool_paths <- function() {
  # sort(method = "radix") gives a locale-independent byte order, so the pooled table
  # comes out in the same row order on any machine.
  files <- sort(list.files(paper2_results(), pattern = "_projpred_path\\.csv$",
                           full.names = TRUE), method = "radix")
  files <- files[basename(files) != "_projpred_path.csv"]     # skip the pooled target
  if (!length(files)) return(invisible(NULL))
  pooled <- dplyr::bind_rows(lapply(files, utils::read.csv, stringsAsFactors = FALSE))
  utils::write.csv(pooled, paper2_results("_projpred_path.csv"), row.names = FALSE)
  message("[projpred] pooled ", length(files), " path CSV(s) -> _projpred_path.csv")
  invisible(pooled)
}

# =============================================================================
# Entry point
# =============================================================================
.run <- function() {
  which <- commandArgs(trailingOnly = TRUE)
  do_pooled <- length(which) == 0 || "pooled" %in% which
  do_gender <- length(which) == 0 || "gender" %in% which
  if (do_pooled) run_projpred_one(LES_P2_MODELS[["predictive"]])
  if (do_gender) run_projpred_one(LES_P2_MODELS[["predictive_gender"]])
  # De-confounded (specparam) reference model(s): opt-in, select over the aperiodic
  # exponent/offset + 1/f-adjusted band power in place of raw band power.
  if ("aperiodic" %in% which) run_projpred_one(LES_P2_MODELS[["predictive_aperiodic"]])
  if ("aperiodic_gender" %in% which) {
    run_projpred_one(LES_P2_MODELS[["predictive_aperiodic_gender"]])
  }
  pool_paths()
  message("[projpred] done.")
}

if (sys.nframe() == 0L) .run()
