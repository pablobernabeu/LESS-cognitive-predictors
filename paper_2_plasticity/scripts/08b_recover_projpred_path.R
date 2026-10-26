# =============================================================================
# 08b_recover_projpred_path.R
# -----------------------------------------------------------------------------
# Recover the projpred solution-path CSV + summary rds from an ALREADY-COMPUTED
# `<model>_projpred_varsel.rds`, WITHOUT re-running the (multi-day) cv_varsel.
#
# Why this exists: the sequential projpred runs of July 2026 completed cv_varsel and
# saved the varsel object, then crashed one step later in .les_projpred_path() --
# projpred 2.10 stores the per-size performance path in summary(vs)$perf_sub, but the
# extractor was reading the (now-absent) $perf_stats / $selection slots, so `perf` was a
# 0-row frame and the data.frame() build failed. The extractor fix lives in
# 08_projpred_selection.R; this driver re-applies 08's helpers to the cached varsel
# objects so the days of CV compute are not repeated.
#
# Inputs  (in the Paper 2 results store):  <model>_projpred_varsel.rds
#                                          <model>_projpred_summary.rds (optional; see
#                                          .recover_fold_count below)
# Outputs (same dir):                      <model>_projpred_path.csv
#                                          <model>_projpred_summary.rds
#
# Run via paper_2_plasticity/hpc/08b_recover.slurm (needs enough RAM to load the
# varsel object -- the pooled and aperiodic ones are 8-9 GB on disk).
#
# STATUS: the three path CSVs in results/ come from this script. HTC 8976037 rewrote them
# on 3 October 2026 from the cached varsel objects of the selections 08 ran as HTC 8826760
# (pooled), 8826761 (gender) and 8910229 (aperiodic) between 17 and 28 September 2026,
# and commit 51bdb75 pulled them. The run added the search-setting columns nterms_max,
# nclusters_search and ndraws_pred, from which supplement S5 reads the draw settings, and
# every column the files already had came out with the same values. It rewrote the three
# summaries in the same pass, adding the reference-ceiling diagnostics and
# suggested_size_best, and those stay in the cluster results store because results/*.rds
# is gitignored. The July recovery this script was first written for is superseded. It
# stays the cheap route from a cached varsel object back to its path and summary without
# repeating the cross-validation. A rerun rewrites every path column from the same varsel
# object, so check that the existing columns come out unchanged before pulling the files.
#
# Like the numbered scripts, the driver runs only under `if (sys.nframe() == 0L)`, so
# sourcing this file defines .recover_projpred_paths() and starts nothing.
# =============================================================================

# Sourcing 08 defines the helpers (.les_projpred_path, .les_suggest_size,
# .les_selection_summary, .les_solution_terms, paper2_results, config, ...). Its .run()
# is guarded by `if (sys.nframe() == 0L)`, so sourcing does NOT trigger any cv_varsel work.
source(here::here("paper_2_plasticity", "scripts", "08_projpred_selection.R"))

# Models whose per-size path is recovered. n is the participant count each run's log
# printed ("[projpred] ... | N rows | M participants"; HTC 8826760, 8826761, 8910229) and is
# used only where no summary written by 08 is on disk to read it from.
.recover_models <- list(
  list(id = LES_P2_MODELS[["predictive"]],           n = 55L),  # pooled raw-band
  list(id = LES_P2_MODELS[["predictive_gender"]],    n = 55L),  # gender agreement
  list(id = LES_P2_MODELS[["predictive_aperiodic"]], n = 49L)   # aperiodic (specparam)
)

# The fold count, participant count and base rate of one recovered selection.
# The fold count is not stored in the varsel object. 08 records it, from the fold builder,
# as n_folds in <model>_projpred_summary.rds, so that field is read back when a summary
# written by 08 is present, together with n_participants and base_rate, which 08 computes
# from the reference data and this script cannot. Otherwise the fold count falls back to
# ten, the default in both submission scripts (hpc/08_projpred.slurm and
# hpc/09_aperiodic_model.slurm), which is then transcribed, not read back, and should be
# checked against the run's log line "[projpred] grouped <k>-fold CV over <n>
# participants" before the n_folds column is trusted. The three current selections all
# print "grouped 10-fold CV" (55, 55 and 49 participants). A summary this script wrote is
# never mistaken for 08's record: it carries n_folds_source, "08 summary" when the values
# were carried over and "transcribed" otherwise, and only an 08 record or a carried-over
# one counts as read back.
#   m  one element of .recover_models: list(id = <model id>, n = <participant count>)
# Returns list(k = <int>, n_participants = <int>, base_rate = <num or NA>,
#              source = "08 summary" | "transcribed").
.recover_fold_count <- function(m) {
  spath <- paper2_results(paste0(m$id, "_projpred_summary.rds"))
  if (file.exists(spath)) {
    prev <- tryCatch(readRDS(spath), error = function(e) NULL)
    k    <- suppressWarnings(as.integer(prev$n_folds))
    from_08 <- is.list(prev) && length(k) == 1L && !is.na(k) &&
      (isTRUE(is.finite(prev$base_rate)) || identical(prev$n_folds_source, "08 summary")) &&
      !identical(prev$n_folds_source, "transcribed")
    if (from_08) {
      n_p <- suppressWarnings(as.integer(prev$n_participants))
      if (length(n_p) != 1L || is.na(n_p)) n_p <- m$n
      br <- if (isTRUE(is.finite(prev$base_rate))) prev$base_rate else NA_real_
      message("[recover] ", m$id, ": n_folds = ", k, " read from the summary 08 wrote")
      return(list(k = k, n_participants = n_p, base_rate = br, source = "08 summary"))
    }
  }
  message("[recover] ", m$id, ": n_folds = 10 transcribed from the submission default; ",
          "check the run's log line before trusting the n_folds column")
  list(k = 10L, n_participants = m$n, base_rate = NA_real_, source = "transcribed")
}

# Rebuild the path CSV and the summary of every model in .recover_models whose varsel
# object is in the store, one model at a time so that only one 8-9 GB object is held.
# Takes no arguments and returns NULL invisibly. Writes, per model, under
# paper2_results(): <model>_projpred_path.csv and <model>_projpred_summary.rds, the
# latter with n_folds_source added, and then re-pools _projpred_path.csv. A model with no
# varsel object is skipped with a message.
.recover_projpred_paths <- function() {
  for (m in .recover_models) {
    vpath <- paper2_results(paste0(m$id, "_projpred_varsel.rds"))
    if (!file.exists(vpath)) {
      message("[recover] SKIP -- no varsel object for ", m$id, " (", vpath, ")")
      next
    }
    fold_info <- .recover_fold_count(m)
    message("[recover] loading ", vpath, " ...")
    vs <- readRDS(vpath)

    sug <- .les_suggest_size(vs, m$id)

    path_df <- .les_projpred_path(vs, m$id, sug, fold_info)
    utils::write.csv(path_df, paper2_results(paste0(m$id, "_projpred_path.csv")),
                     row.names = FALSE)

    summ <- .les_selection_summary(vs, path_df, m$id, sug, fold_info,
                                   base_rate = fold_info$base_rate,
                                   extra = list(n_folds_source = fold_info$source))
    saveRDS(summ, paper2_results(paste0(m$id, "_projpred_summary.rds")))

    message(sprintf(paste0("[recover] %s | suggested size = %s (against the best ",
                           "submodel: %s) | path rows = %d | ranking: %s"),
                    m$id, ifelse(is.na(sug), "NA", sug),
                    ifelse(is.na(summ$suggested_size_best), "NA", summ$suggested_size_best),
                    nrow(path_df), paste(summ$solution_path, collapse = " > ")))
    message("---- head of ", m$id, " path ----")
    print(utils::head(path_df, 4))
    message("---- column names ----")
    print(names(path_df))

    rm(vs); gc()
  }
  # Re-pool so the convenience concatenation matches the per-model files just written.
  pool_paths()
  message("[recover] done.")
  invisible(NULL)
}

if (sys.nframe() == 0L) .recover_projpred_paths()
