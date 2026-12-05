# =============================================================================
# 09d_record_commonsample_convergence.R
# -----------------------------------------------------------------------------
# PURPOSE
# Copies the convergence rows of the two common-sample refits into a results table, so
# that Appendix A can report them beside the models of Table A1. 09b checks each refit
# with les_check_convergence(), as 06 checks the reported models, but keeps the row beside
# the fit, because the pooled table lists only the models whose estimates are reported.
#
# INPUTS (read-only; the derived store, no participant data)
#   paper2_results("<raw_id>_commonsample_diagnostics.rds") for the two raw-band Part A
#   models, written by 09b_compare_aperiodic_commonsample.R.
#
# OUTPUT
#   paper_2_plasticity/results/_commonsample_convergence.csv
#       one row per refit, with the columns of _pooled_convergence.csv: model, max_rhat,
#       min_ess_bulk, min_ess_tail, n_divergent, n_treedepth, passed.
#
# USAGE (from the project root; seconds)
#   Rscript paper_2_plasticity/scripts/09d_record_commonsample_convergence.R
# or on the cluster
#   sbatch --clusters=htc --account=educ-intract --partition=short --time=00:10:00 \
#     --mem=2G --wrap "source _shared/hpc/arc_env.sh && \
#     Rscript paper_2_plasticity/scripts/09d_record_commonsample_convergence.R"
# =============================================================================

suppressPackageStartupMessages({
  library(here)
  source(here::here("_shared", "R", "00_paths.R"))
  source(here::here("paper_2_plasticity", "scripts", "_config.R"))
})

record_commonsample_convergence <- function() {
  ids <- paste0(unname(LES_P2_MODELS[c("predictive", "predictive_gender")]), "_commonsample")
  cols <- c("model", "max_rhat", "min_ess_bulk", "min_ess_tail", "n_divergent", "n_treedepth",
            "passed")
  rows <- lapply(ids, function(id) {
    f <- paper2_results(paste0(id, "_diagnostics.rds"))
    if (!file.exists(f)) stop("[09d] missing ", f, "; run 09b first.", call. = FALSE)
    d <- as.data.frame(readRDS(f))
    d$model <- id
    miss <- setdiff(cols, names(d))
    if (length(miss)) stop("[09d] ", basename(f), " lacks ", paste(miss, collapse = ", "),
                           call. = FALSE)
    d[, cols, drop = FALSE]
  })
  tbl <- do.call(rbind, rows)
  out <- paper2_results("_commonsample_convergence.csv")
  les_assert_readonly_data(out)
  utils::write.csv(tbl, out, row.names = FALSE)
  message("[09d] wrote ", out)
  print(tbl, row.names = FALSE)
  invisible(tbl)
}

if (sys.nframe() == 0L) record_commonsample_convergence()
