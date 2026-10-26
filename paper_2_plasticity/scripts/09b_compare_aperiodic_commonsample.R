# =============================================================================
# 09b_compare_aperiodic_commonsample.R
# -----------------------------------------------------------------------------
# Valid raw-band vs. aperiodic PSIS-LOO comparison on a COMMON sample.
#
# Why this supersedes the naive comparison (09_compare_aperiodic.R): the raw-band
# Part A model is fit to more participants than the aperiodic model (56 against 50 when
# this was written; 55 against 49 since the exclusion of participant 14) -- the specparam
# decomposition yields usable aperiodic features for fewer participants -- and
# loo::loo_compare() requires IDENTICAL observations. Comparing the two fits directly
# errored ("models have inconsistent observation counts"), and even a sum-only elpd
# difference across different samples would be meaningless.
#
# Fix: refit the raw-band model on the aperiodic model's (smaller) common sample --
# the SAME rows in the SAME order -- so both models are evaluated on identical
# observations and elpd_diff and its SE are valid and pointwise-aligned. The
# aperiodic model replaced the raw resting-state bands with specparam-derived
# quantities, so its stored data lacks the raw bands; we rebuild a common frame =
# the aperiodic fit's rows (defining the sample and row order) + the raw neural
# predictors joined in by participant, then refit the raw model on it with the
# pipeline's standard sampler and priors (les_brm, so formula/family/priors are the
# original raw model's, only the data are restricted).
#
# Outputs (under paper2_results()):
#   _aperiodic_loo_compare.csv              one row per stratum (pooled, gender):
#     raw_model ('<raw_id>_commonsample', the refit actually compared, as in 09c's
#     artefact), aperiodic_model, n_obs, n_participants,
#     elpd_diff_aperiodic_minus_raw, se_diff, preferred_model.
#   <raw_id>_commonsample.rds               the cached common-sample raw refit (brms
#                                           file= cache), with its loo attached.
#   <raw_id>_commonsample_fitmeta.rds       its per-fit record (les_p2_write_fit_meta),
#                                           whose fit-time fields are carried over when
#                                           the refit is reloaded from cache.
#   <raw_id>_commonsample_diagnostics.rds   its convergence row (les_check_convergence),
#                                           named so that 06_summaries.R's
#                                           "_convergence.rds" glob does not pool it: the
#                                           refit carries no reported coefficient.
#   <aper_id>.rds                           the stage-04/09 aperiodic REFERENCE fit,
#                                           re-saved in place with its loo attached the
#                                           first time this runs after a refit (see
#                                           .les_loo below). Its content is otherwise
#                                           unchanged, but its mtime moves.
#
# Submit AFTER the four Part A reference fits exist (all cached):
#   sbatch --clusters=htc --account=educ-intract \
#       paper_2_plasticity/hpc/09b_compare_commonsample.slurm
# (Standard QoS only -- never --qos=priority.)
#
# The driver runs only under `if (sys.nframe() == 0L)`, so sourcing this file defines
# compare_common() and starts nothing.
# =============================================================================

suppressPackageStartupMessages({
  source(here::here("_shared", "R", "00_paths.R"))
  source(here::here("_shared", "R", "01_bayesian_settings.R"))
  source(here::here("_shared", "R", "02_diagnostics.R"))       # les_check_convergence()
  source(here::here("paper_2_plasticity", "scripts", "_config.R"))
  library(brms)
  library(dplyr)
})

# PSIS-LOO of a fit, computed once and cached inside the fit's own .rds.
# add_criterion(file = cache) re-saves the WHOLE brmsfit to <cache>.rds whenever loo is not
# already attached. For the common-sample refit that is this script's own cache. For the
# aperiodic fit it is the stage-04/09 reference fit <aper_id>.rds, so the first run after
# that model is refitted rewrites it in place and moves its mtime (on 16 September 2026
# the aperiodic fits' files were re-dated 19:48 and 20:10 against fits written at 16:27
# and 16:36). The draws are untouched, which is why 08's and 09c's caches identify a fit
# by a hash of its draws and not by file dates. Computing loo without file = would avoid
# the rewrite, at the price of recomputing it on every run.
#   fit    a brmsfit
#   cache  its cache path without extension, as given to les_brm(file =)
# Returns the loo object.
.les_loo <- function(fit, cache) brms::add_criterion(fit, "loo", file = cache)$criteria$loo

# Raw-band vs aperiodic PSIS-LOO comparison within one stratum, on the aperiodic model's
# sample.
#   stratum  "pooled" or "gender", copied into the output row
#   raw_id   the raw-band reference model id (a LES_P2_MODELS value)
#   aper_id  the matching aperiodic reference model id
# Returns a one-row data frame (the columns listed under Outputs), or NULL with a message
# when either reference fit is missing. Writes <raw_id>_commonsample.rds (refitting only
# when brms's on_change cache finds the data or model changed), its _fitmeta.rds and
# _diagnostics.rds, and attaches loo to both fits' caches (see .les_loo). Warns when the
# refit fails the convergence gate.
compare_common <- function(stratum, raw_id, aper_id) {
  raw_cache  <- paper2_results(raw_id)
  aper_cache <- paper2_results(aper_id)
  if (!file.exists(paste0(raw_cache, ".rds")) || !file.exists(paste0(aper_cache, ".rds"))) {
    message("[common-loo] ", stratum, ": one or both fits missing -- skipping.")
    return(NULL)
  }
  fit_raw  <- brms::brm(file = raw_cache)
  fit_aper <- brms::brm(file = aper_cache)

  # The raw neural predictors are the variables the raw model's formula uses that the
  # aperiodic fit's data lack, read from the fitted formula itself so that no second list
  # of band names can drift from the model. Their order is immaterial: the refit takes its
  # formula from fit_raw, and brms's on_change cache compares the Stan data and code, which
  # the formula fixes whatever the column order of `common`. They must exist in the raw fit
  # and be constant within participant, because they are joined on by participant.
  need <- setdiff(all.vars(fit_raw$formula$formula), names(fit_aper$data))
  stopifnot(length(need) > 0L, all(need %in% names(fit_raw$data)))
  raw_pred <- fit_raw$data |>
    dplyr::select(participant_lab_ID, dplyr::all_of(need)) |>
    dplyr::distinct()
  stopifnot(!anyDuplicated(raw_pred$participant_lab_ID))

  # common sample = the aperiodic fit's rows (define the row set AND order) with the
  # raw neural predictors joined on by participant. left_join preserves fit_aper$data's
  # row order, so the resulting loo is pointwise-aligned with the aperiodic fit's loo.
  common <- dplyr::left_join(fit_aper$data, raw_pred, by = "participant_lab_ID")
  stopifnot(nrow(common) == nrow(fit_aper$data),
            !anyNA(common[, need, drop = FALSE]))

  # refit the raw-band model on the common sample: identical formula/family/priors,
  # only the data restricted to the aperiodic model's participants.
  raw_common_id    <- paste0(raw_id, "_commonsample")
  raw_common_cache <- paper2_results(raw_common_id)
  message("[common-loo] ", stratum, ": refitting raw model on common sample (",
          nrow(common), " rows, ", length(unique(common$participant_lab_ID)), " participants)...")
  cache_before <- les_p2_cache_mtime(raw_common_cache)
  fit_raw_c <- les_brm(formula = fit_raw$formula, data = common,
                       family = fit_raw$family, prior = fit_raw$prior,
                       file = raw_common_cache)
  # Per-fit record of the analysed sample and the fitting environment (see _config.R).
  # When brms reloaded the cached refit, the record keeps the fit-time fields of the run
  # that sampled it, so a rerun of this script does not re-date the refit.
  les_p2_write_fit_meta(common, raw_common_id, paste0(raw_common_cache, "_fitmeta.rds"),
                        sampled = les_p2_cache_sampled(raw_common_cache, cache_before),
                        fit = fit_raw_c, cache = raw_common_cache)

  # The refit feeds the reported comparison here and, as the raw model 09c refits, the
  # participant-grouped one, so it must pass the same gate as the reported models. Its
  # row is kept beside the fit rather than in the pooled table, which lists the models
  # whose coefficients are reported.
  conv <- les_check_convergence(fit_raw_c, label = raw_common_id,
                                save_to = paste0(raw_common_cache, "_diagnostics.rds"))
  message(sprintf(paste0("[common-loo] %s: %s convergence -- max R-hat %.4f, min bulk ESS %.0f, ",
                         "min tail ESS %.0f, %d divergent -> %s"),
                  stratum, raw_common_id, conv$max_rhat, conv$min_ess_bulk,
                  conv$min_ess_tail, as.integer(conv$n_divergent),
                  if (isTRUE(conv$passed)) "passes the gate" else "FAILS the gate"))
  if (!isTRUE(conv$passed))
    warning("[common-loo] ", raw_common_id, " fails the convergence gate (R-hat < 1.01, ",
            "bulk and tail ESS > 400, no divergences); the comparison rests on it.",
            call. = FALSE)

  loo_raw  <- .les_loo(fit_raw_c, raw_common_cache)
  loo_aper <- .les_loo(fit_aper,  aper_cache)

  cmp <- loo::loo_compare(list(raw = loo_raw, aperiodic = loo_aper))
  rn <- rownames(cmp)
  raw_row <- cmp[rn == "raw", , drop = FALSE]
  ap_row  <- cmp[rn == "aperiodic", , drop = FALSE]
  # With two models loo_compare zeroes the better row; the non-reference row's own
  # elpd_diff/se_diff (up to sign) IS the contrast, so this difference is exact.
  elpd_diff <- ap_row[, "elpd_diff"] - raw_row[, "elpd_diff"]
  se_diff   <- max(raw_row[, "se_diff"], ap_row[, "se_diff"])
  preferred <- if (abs(elpd_diff) > 2 * se_diff) {
    if (elpd_diff > 0) "aperiodic" else "raw"
  } else {
    "neither clearly preferred (|elpd_diff| <= 2*SE)"
  }

  message(sprintf("[common-loo] %s: elpd_diff(aperiodic-raw) = %.2f (SE %.2f) -> %s",
                  stratum, elpd_diff, se_diff, preferred))
  data.frame(
    stratum = stratum, raw_model = raw_common_id, aperiodic_model = aper_id,
    n_obs = nrow(common), n_participants = length(unique(common$participant_lab_ID)),
    elpd_diff_aperiodic_minus_raw = elpd_diff, se_diff = se_diff,
    preferred_model = preferred, stringsAsFactors = FALSE
  )
}

# Entry point: compare both strata and write _aperiodic_loo_compare.csv. Takes no
# arguments and returns NULL invisibly. Rewrites the CSV from the strata compared in this
# run (a stratum whose fits are missing is left out), and writes nothing when neither
# stratum could be compared.
.run <- function() {
  res <- dplyr::bind_rows(
    compare_common("pooled", LES_P2_MODELS[["predictive"]],
                   LES_P2_MODELS[["predictive_aperiodic"]]),
    compare_common("gender", LES_P2_MODELS[["predictive_gender"]],
                   LES_P2_MODELS[["predictive_aperiodic_gender"]])
  )

  if (!is.null(res) && nrow(res)) {
    out <- paper2_results("_aperiodic_loo_compare.csv")
    les_assert_readonly_data(out)
    utils::write.csv(res, out, row.names = FALSE)
    print(res)
    message("[common-loo] wrote _aperiodic_loo_compare.csv (", nrow(res), " row(s))")
  } else {
    message("[common-loo] nothing to write -- no strata compared.")
  }
  invisible(NULL)
}

if (sys.nframe() == 0L) .run()
