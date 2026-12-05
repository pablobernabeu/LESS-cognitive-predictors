# =============================================================================
# paper_2_plasticity/scripts/06_summaries.R
# Phase 3c -- Pool diagnostics/summaries; derive ATTAINMENT and reliability  [HPC]
# =============================================================================
#
# After the models in steps 04-05 have been fitted on the HPC, this script collates
# their artefacts into the tables the manuscript reads, and derives the two
# quantities the dedicated methods review flagged as required:
#   (1) pooled convergence gate    -> results/_pooled_convergence.csv
#   (2) pooled posterior summaries -> results/_pooled_posterior_summaries.csv
#   (3) end-of-training ATTAINMENT -> results/_attainment.csv
#   (4) rate/intercept RELIABILITY -> results/_reliability.csv
#   (5) pre/post fitted sample sizes -> results/_prepost_ns.csv
#   (6) realised prior specification -> results/_prior_specification.csv
#   (7) per-fit sample and environment records -> results/_pooled_fit_metadata.csv
#   (8) opt-in predictor contrast     -> results/_predictor_contrasts.csv
#   (9) prior sensitivity, informative vs weak -> results/_prior_sensitivity.csv
# (3) and (4) are derived for the two raw-band Part A fits only (pooled and gender-only);
# the de-confounded specparam variants are not covered here. (7) is written only when
# fits carry a <model>_fitmeta.rds record (les_p2_write_fit_meta in _config.R), and (8)
# only under LES_P2_DERIVED_CONTRASTS=1.
#
# VINTAGE GATE. Every artefact in results/ is pooled only if its fit is known to rest on
# the current inputs (vintage_gate() below). The store keeps fits from superseded runs:
# variants fitted before the Stroop index was rescored, or before participant 14 was
# excluded, sit beside the refitted reference models under names that say nothing about
# their vintage. Pooling them unchecked put estimates from two different samples in one
# table (ISSUES.md G11-02). A fit that fails the gate is left out of every table written
# here, and a table left with no qualifying row is removed rather than left standing, so
# the manuscript prints its pending marker instead of a stale value.
#
# ATTAINMENT (Part A): the model gives the learning RATE (the z_session_time slope and
# its predictor interactions); ATTAINMENT is the complementary endpoint quantity -- the
# model-implied accuracy at the END of training (max z_session_time), obtained by
# posterior prediction (brms::posterior_epred, population level), reported as a posterior
# median + 95% CrI. Reporting both rate and attainment follows the review's recommendation,
# since attainment is often the more reliable individual-difference outcome.
#
# RELIABILITY: the review (Hedge, Powell & Sumner 2018, doi:10.3758/s13428-017-0935-1;
# Hedge 2021, doi:10.5334/joc.169) requires the by-participant learning rate/intercept to
# be shown reliable before being interpreted as individual differences. We report the
# empirical-Bayes reliability of each by-participant random effect,
#     reliability = Var(E[u_i | data]) / tau^2,
# the variance of the shrunken by-participant posterior means relative to tau^2, the
# model's between-participant variance for that effect. The note at slope_reliability()
# below records why this form is used and not tau^2 / (tau^2 + mean_i SE_i^2). Either
# way this is a single-occasion estimate; a formal test-retest value would need a second
# study wave.
#
# The two effects reported are the by-participant random intercept and the z_session_time
# slope. Because z_session_time is z-scored in 02, the intercept is a participant's level
# at the MEAN session, which is not the end-of-training attainment of (3) above (that is
# evaluated at the maximum session).
# =============================================================================

suppressPackageStartupMessages({
  source(here::here("_shared", "R", "00_paths.R"))
  source(here::here("_shared", "R", "02_diagnostics.R"))
  source(here::here("paper_2_plasticity", "scripts", "_config.R"))
  library(dplyr)
})

# sort(method = "radix") gives a locale-independent byte order, so the pooled tables come
# out in the same row order on any machine.
.list_sorted <- function(pattern) {
  sort(list.files(paper2_results(), pattern = pattern, full.names = TRUE), method = "radix")
}

# Write `res` to `f`, or, when there is nothing to write, remove a copy left by an earlier
# run so that it cannot be read as current. `label` prefixes the log messages.
.write_or_clear <- function(res, f, label) {
  if (!is.null(res) && nrow(res)) {
    if (exists("les_assert_readonly_data")) les_assert_readonly_data(f)
    utils::write.csv(res, f, row.names = FALSE)
    message("[", label, "] wrote ", nrow(res), " row(s) to ", basename(f))
  } else if (file.exists(f)) {
    file.remove(f)
    message("[", label, "] no qualifying rows; removed the stale ", basename(f))
  } else {
    message("[", label, "] no qualifying rows; nothing written")
  }
  invisible(res)
}

# The per-fit records written by les_p2_write_fit_meta(), one row per <tag>_fitmeta.rds,
# with the tag taken from the file name. Returns NULL when there are none.
.read_fit_meta <- function() {
  files <- .list_sorted("_fitmeta\\.rds$")
  if (!length(files)) return(NULL)
  meta <- dplyr::bind_rows(lapply(files, function(f) {
    d <- readRDS(f); d$model_tag <- sub("_fitmeta\\.rds$", "", basename(f)); d
  }))
  # Records written before these fields existed carry neither, and bind_rows() leaves
  # the columns out entirely when no record has them.
  for (col in c("input_md5", "excluded_participants"))
    if (!col %in% names(meta)) meta[[col]] <- NA_character_
  meta
}

# The variant tags a sensitivity refit appends to its reference model's id. Stripping them
# gives the reference. _iafres and _commonsample fits are, by design, fitted to a subset
# of the reference's participants. _rtslow fits (the judgements below 4000 ms, Paper 1's
# LES_P1_ACC_RT_SLOW=1) are fitted to a subset of its trials, from their own trajectory
# file. The others are fitted to exactly the reference's rows (_sdt, 04's signal-detection
# Part A variant, adds terms but drops no trial).
.LES_VARIANT_TAGS <- c("_weakprior", "_iafres", "_signaligned", "_commonsample", "_sdt",
                       "_rtslow")
# The reference model id of a tagged id (character scalar in, character scalar out).
.les_reference_of <- function(tag) {
  gsub(paste0("(", paste(.LES_VARIANT_TAGS, collapse = "|"), ")"), "", tag)
}
# TRUE for a tag whose variant is fitted to a subset of its reference's participants.
.les_subset_variant <- function(tag) grepl("_(iafres|commonsample)", tag)
# TRUE for a tag whose variant is fitted to a subset of its reference's trials, read from
# its own trajectory file (learning_trajectory_rtslow.rds). Its input digest therefore
# differs from the reference's in that one file by design, and only the inputs the two
# share are compared (.les_shared_digest).
.les_trial_subset_variant <- function(tag) grepl("_rtslow", tag)
# An input digest without its trajectory entry ("name=md5;..." in, the same string less
# any learning_trajectory*.rds element out).
.les_shared_digest <- function(d) gsub("learning_trajectory[^=;]*=[^;]*;?", "", d)

# A fit record's fitted_utc string ("YYYY-mm-dd HH:MM:SS UTC") as POSIXct, NA when it does
# not parse.
.les_parse_utc <- function(x) {
  as.POSIXct(sub(" UTC$", "", as.character(x)), tz = "UTC", format = "%Y-%m-%d %H:%M:%S")
}

# --- Vintage gate ------------------------------------------------------------------
# Decides, for every fit that has a convergence, summary or fit-record artefact, whether
# its artefacts may be pooled. A fit passes only if all of the following hold.
#   (a) It has a fit-time record. Without one nothing shows which sample it was fitted to.
#   (b) The record lists the protocol-deviation exclusions now in force. The exclusion is
#       applied in code, so a fit written before it looks current on every other check.
#   (c) Its upstream inputs are unchanged since the fit. Where the record carries an input
#       digest, the digest must equal that of the files on disk now. An older record has
#       none, and then no input file may have been modified after the recorded fit time.
#   (d) For a variant (a tagged id, see .LES_VARIANT_TAGS): its reference has a record and
#       passes (a) to (c) itself; the two digests agree where both exist, and otherwise the
#       variant was not fitted before its reference; and the samples are consistent. That
#       means identical n_obs and n_participants for a same-rows variant (_weakprior,
#       _signaligned, _sdt), strictly fewer of both for a subset variant (_iafres,
#       _commonsample), and strictly fewer trials from no more participants for a
#       trial-subset variant (_rtslow), whose digests are compared without the trajectory
#       file, the one input it does not share with its reference.
# Fit time is compared only when a digest is missing. Two concurrent jobs finish in either
# order, so requiring a variant to be written after its reference would reject a variant
# that was run beside its reference on the same inputs.
#   tags  character vector of model tags to judge
#   meta  the data.frame from .read_fit_meta(), or NULL
# Returns a data.frame with model_tag, reference_model, vintage_ok and vintage_note.
vintage_gate <- function(tags, meta) {
  tags <- sort(unique(tags), method = "radix")
  excl_now <- les_p2_excluded_ids()
  own <- function(tag) {
    rec <- if (is.null(meta)) NULL else meta[meta$model_tag == tag, , drop = FALSE]
    if (is.null(rec) || nrow(rec) != 1)
      return("no fit-time record, so the sample it was fitted to cannot be checked")
    if (!identical(as.character(rec$excluded_participants), excl_now))
      return(sprintf("fitted with exclusions {%s}, but {%s} are now excluded",
                     ifelse(is.na(rec$excluded_participants), "not recorded",
                            rec$excluded_participants), excl_now))
    paths <- les_p2_fit_inputs(tag)
    if (!length(paths)) return("")
    if (!is.na(rec$input_md5)) {
      now <- les_p2_input_digest(paths)
      if (!identical(as.character(rec$input_md5), now))
        return(sprintf("upstream inputs changed since the fit (recorded %s; now %s)",
                       rec$input_md5, now))
    } else {
      fitted <- .les_parse_utc(rec$fitted_utc)
      mt <- file.mtime(paths)
      newer <- paths[!is.na(mt) & (is.na(fitted) | mt > fitted)]
      if (length(newer))
        return(sprintf("%s modified after the recorded fit time (%s) and no input digest recorded",
                       paste(basename(newer), collapse = ", "), rec$fitted_utc))
    }
    ""
  }
  notes <- stats::setNames(vapply(tags, own, character(1)), tags)
  refs  <- stats::setNames(vapply(tags, .les_reference_of, character(1)), tags)
  for (tag in tags[refs != tags]) {
    if (nzchar(notes[[tag]])) next
    ref <- refs[[tag]]
    ref_note <- if (ref %in% names(notes)) notes[[ref]] else own(ref)
    if (nzchar(ref_note)) {
      notes[[tag]] <- paste0("reference ", ref, " fails the gate: ", ref_note)
      next
    }
    rv <- meta[meta$model_tag == tag, , drop = FALSE]
    rr <- meta[meta$model_tag == ref, , drop = FALSE]
    if (!is.na(rv$input_md5) && !is.na(rr$input_md5)) {
      dv <- rv$input_md5; dr <- rr$input_md5
      if (.les_trial_subset_variant(tag)) { dv <- .les_shared_digest(dv); dr <- .les_shared_digest(dr) }
      if (!identical(dv, dr)) {
        notes[[tag]] <- paste0("fitted to different upstream inputs from ", ref)
        next
      }
    } else if (isTRUE(.les_parse_utc(rv$fitted_utc) < .les_parse_utc(rr$fitted_utc))) {
      notes[[tag]] <- sprintf("fitted (%s) before its reference %s (%s)",
                              rv$fitted_utc, ref, rr$fitted_utc)
      next
    }
    same_n <- rv$n_obs == rr$n_obs && rv$n_participants == rr$n_participants
    fewer  <- rv$n_obs < rr$n_obs && rv$n_participants < rr$n_participants
    if (.les_trial_subset_variant(tag)) {
      if (!(rv$n_obs < rr$n_obs && rv$n_participants <= rr$n_participants))
        notes[[tag]] <- sprintf("expected fewer trials than %s from no more participants but has %d obs / %d participants against %d / %d",
                                ref, rv$n_obs, rv$n_participants, rr$n_obs, rr$n_participants)
    } else if (.les_subset_variant(tag) && !fewer) {
      notes[[tag]] <- sprintf("expected a subset of %s's sample but has %d obs / %d participants against %d / %d",
                              ref, rv$n_obs, rv$n_participants, rr$n_obs, rr$n_participants)
    } else if (!.les_subset_variant(tag) && !same_n) {
      notes[[tag]] <- sprintf("expected the same sample as %s but has %d obs / %d participants against %d / %d",
                              ref, rv$n_obs, rv$n_participants, rr$n_obs, rr$n_participants)
    }
  }
  data.frame(model_tag = tags, reference_model = unname(refs),
             vintage_ok = !nzchar(notes), vintage_note = unname(notes),
             stringsAsFactors = FALSE)
}

# --- (1)+(2)+(7) Pool the per-model artefacts ---------------------------------
# Writes _pooled_convergence.csv and _pooled_posterior_summaries.csv from the fits that pass
# vintage_gate(), removing either file when no fit qualifies, and _pooled_fit_metadata.csv
# from every fit record with the gate's verdict appended. Returns, invisibly, a list with
# `accepted` (the model tags that passed) and `meta` (the fit records, or NULL).
pool_artefacts <- function() {
  conv_files <- .list_sorted("_convergence\\.rds$")
  summ_files <- .list_sorted("_summary\\.rds$")
  # The projpred summaries (<model>_projpred_summary.rds, written by 08) match the same
  # glob but are solution-path lists, not posterior summaries. Binding them expanded each
  # into one malformed row per path term, with NA estimates and eight stray columns.
  summ_files <- summ_files[!grepl("_projpred_summary\\.rds$", summ_files)]
  meta <- .read_fit_meta()

  conv_tags <- sub("_convergence\\.rds$", "", basename(conv_files))
  summ_tags <- sub("_summary\\.rds$", "", basename(summ_files))
  gate <- vintage_gate(c(conv_tags, summ_tags, meta$model_tag), meta)
  accepted <- gate$model_tag[gate$vintage_ok]
  for (i in which(!gate$vintage_ok & gate$model_tag %in% c(conv_tags, summ_tags))) {
    message("[pool] NOT pooled: ", gate$model_tag[i], " -- ", gate$vintage_note[i])
  }
  conv_files <- conv_files[conv_tags %in% accepted]
  summ_files <- summ_files[summ_tags %in% accepted]

  conv <- NULL
  if (length(conv_files)) {
    # Take the model name from the FILENAME, as the summary pooling below already does.
    # The name stored inside the .rds is the `label` passed at fit time, and the
    # weakly-informative sensitivity fits were labelled with their base model's name.
    # Binding those as-is produced a table with the same model listed twice, carrying
    # different diagnostics and no way to tell which row was the sensitivity fit.
    conv <- dplyr::bind_rows(lapply(conv_files, function(f) {
      d <- readRDS(f); d$model <- sub("_convergence\\.rds$", "", basename(f)); d
    }))
    message("[pool] convergence: ", sum(conv$passed, na.rm = TRUE), "/", nrow(conv),
            " models passed")
  }
  .write_or_clear(conv, paper2_results("_pooled_convergence.csv"), "pool")
  summ <- NULL
  if (length(summ_files)) {
    summ <- dplyr::bind_rows(lapply(summ_files, function(f) {
      d <- readRDS(f); d$model <- sub("_summary\\.rds$", "", basename(f)); d
    }))
    message("[pool] posterior summaries pooled for ", length(summ_files), " models")
  }
  .write_or_clear(summ, paper2_results("_pooled_posterior_summaries.csv"), "pool")
  # Per-fit records of the analysed sample and the fitting environment, written by the
  # fitting scripts through les_p2_write_fit_meta(). The model id inside each record is
  # the tagged id the fit was cached under, so the file name is carried alongside it as a
  # cross-check. Fits that predate the record leave no file and are absent here; the log
  # above names any of them that the gate kept out of the pooled tables. Every record is
  # written, with the gate's verdict beside it, so a refused fit stays visible.
  if (!is.null(meta)) {
    out <- merge(meta, gate, by = "model_tag", all.x = TRUE, sort = FALSE)
    out <- out[order(out$model_tag, method = "radix"), , drop = FALSE]
    utils::write.csv(out, paper2_results("_pooled_fit_metadata.csv"), row.names = FALSE)
    message("[pool] fit metadata pooled for ", nrow(meta), " fits (",
            sum(out$vintage_ok, na.rm = TRUE), " current)")
  } else {
    message("[pool] no fit metadata found -- the fits predate the per-fit record")
  }
  invisible(list(accepted = accepted, meta = meta))
}

# --- (9) Prior sensitivity: informative vs weakly informative --------------------
# The manuscript quotes weak-prior estimates, interval widening and the largest
# weak-prior pd from _prior_sensitivity.csv (sens_effect() and its companions in
# manuscript_setup.R). No pipeline step used to write that file, so it went stale
# whenever the informative fits were refitted and the weak-prior fits were not, and a
# comparison across two samples measures the samples, not the priors (ISSUES.md G11-01).
# It is now built here, in the style of collect_prior_sensitivity() in Paper 1's
# 05_posterior_summaries_and_contrasts.R, for the two raw-band Part A fits the manuscript
# compares, each paired with its _weakprior refit. A pair enters only if both fits passed
# the vintage gate, both have fit records, the records show the same n_obs,
# n_participants and input digest, and the weak record says prior_set "weak" while the
# other does not. When no pair qualifies a stale copy of the file is removed.
#   accepted  character vector of model tags that passed vintage_gate()
#   meta      data.frame of fit records from .read_fit_meta(), or NULL
# Returns the table invisibly (NULL when no pair qualifies).
collect_prior_sensitivity <- function(accepted, meta) {
  out <- list()
  for (key in c("predictive", "predictive_gender")) {
    inf_id  <- LES_P2_MODELS[[key]]
    weak_id <- les_p2_model_id(key, "_weakprior")
    skip <- function(why) message("[sensitivity] ", inf_id, " skipped: ", why)
    if (!file.exists(paper2_results(paste0(inf_id, "_summary.rds"))) ||
        !file.exists(paper2_results(paste0(weak_id, "_summary.rds")))) {
      skip("one of the two posterior summaries is missing"); next
    }
    if (!all(c(inf_id, weak_id) %in% accepted)) {
      skip("one of the pair failed the vintage gate (see the [pool] messages)"); next
    }
    ri <- if (is.null(meta)) NULL else meta[meta$model_tag == inf_id, , drop = FALSE]
    rw <- if (is.null(meta)) NULL else meta[meta$model_tag == weak_id, , drop = FALSE]
    if (is.null(ri) || is.null(rw) || nrow(ri) != 1 || nrow(rw) != 1) {
      skip("a fit record is missing, so the pair cannot be confirmed to share its data"); next
    }
    if (ri$n_obs != rw$n_obs || ri$n_participants != rw$n_participants) {
      skip(sprintf("informative n = %d obs / %d participants but weak n = %d / %d",
                   ri$n_obs, ri$n_participants, rw$n_obs, rw$n_participants)); next
    }
    if (!identical(ri$input_md5, rw$input_md5)) {
      skip("the two fits record different upstream inputs"); next
    }
    if (!identical(tolower(rw$prior_set), "weak") || identical(tolower(ri$prior_set), "weak")) {
      skip(sprintf("prior sets recorded as '%s' (reference) and '%s' (weak)",
                   ri$prior_set, rw$prior_set)); next
    }
    s <- les_prior_sensitivity(paper2_results(), inf_id, weak_id = weak_id)
    s$model <- inf_id
    out[[inf_id]] <- s
  }
  res <- if (length(out)) do.call(rbind, out) else NULL
  if (!is.null(res)) rownames(res) <- NULL
  .write_or_clear(res, paper2_results("_prior_sensitivity.csv"), "sensitivity")
}

# The raw-band Part A predictors, which derive_attainment() sets to their mean (zero).
.les_predictor_cols <- c(LES_P2_COG_PREDICTORS, paste0("z_", LES_P2_RS_MEASURES))

# The raw-band Part A fits that (3), (4) and (8) derive from, restricted to those that
# passed the vintage gate, with a message for each one left out.
.raw_partA_fits <- function(accepted, label) {
  ids <- c(LES_P2_MODELS[["predictive"]], LES_P2_MODELS[["predictive_gender"]])
  for (mid in setdiff(ids, accepted)) {
    if (file.exists(paper2_results(paste0(mid, ".rds"))))
      message("[", label, "] ", mid, " skipped: it failed the vintage gate")
  }
  ids[ids %in% accepted & file.exists(paper2_results(paste0(ids, ".rds")))]
}

# --- (3) End-of-training attainment from each Part A fit -----------------------
# `accepted` is the character vector of model tags that passed vintage_gate(). Writes
# _attainment.csv, or removes a stale copy when no raw-band fit qualifies, and returns the
# table invisibly.
derive_attainment <- function(accepted) {
  rows <- list()
  for (mid in .raw_partA_fits(accepted, "attainment")) {
    ffit <- paper2_results(paste0(mid, ".rds"))
    fit <- readRDS(ffit)
    d   <- fit$data
    nd  <- data.frame(z_session_time = max(d$z_session_time, na.rm = TRUE))
    for (p in intersect(.les_predictor_cols, names(d))) nd[[p]] <- 0   # predictors at their mean
    if ("grammatical_property" %in% names(d))
      nd <- merge(nd, data.frame(grammatical_property = unique(d$grammatical_property)))
    ep  <- brms::posterior_epred(fit, newdata = nd, re_formula = NA, allow_new_levels = TRUE)
    att <- rowMeans(ep)                                                # average over properties
    rows[[mid]] <- data.frame(
      model = mid, quantity = "end_training_attainment_accuracy",
      median = stats::median(att),
      ci_low = stats::quantile(att, .025, names = FALSE),
      ci_high = stats::quantile(att, .975, names = FALSE)
    )
  }
  res <- if (length(rows)) do.call(rbind, rows) else NULL
  .write_or_clear(res, paper2_results("_attainment.csv"), "attainment")
}

# --- (4) Empirical-Bayes reliability of by-participant rate + intercept --------
# `accepted` as for derive_attainment(). Writes _reliability.csv, or removes a stale copy
# when no raw-band fit qualifies, and returns the table invisibly.
slope_reliability <- function(accepted) {
  rows <- list()
  for (mid in .raw_partA_fits(accepted, "reliability")) {
    ffit <- paper2_results(paste0(mid, ".rds"))
    fit <- readRDS(ffit)
    re  <- brms::ranef(fit)$participant_lab_ID            # [participant, stat, term]
    sdc <- brms::VarCorr(fit)$participant_lab_ID$sd       # group-level SDs (Estimate, ...)
    for (term in dimnames(re)[[3]]) {
      se  <- re[, "Est.Error", term]   # posterior SD of each shrunken deviation u_i
      ui  <- re[, "Estimate",  term]   # posterior mean of each by-participant deviation
      tau <- sdc[term, "Estimate"]     # between-participant (group-level) SD
      rows[[paste(mid, term)]] <- data.frame(
        model = mid, effect = term, group_sd = tau,
        mean_posterior_se = mean(se, na.rm = TRUE),
        # Reliability = the between-participant signal the model actually recovers:
        # the variance of the shrunken posterior-mean deviations relative to the model's
        # total between-participant variance, Var(E[u_i | data]) / tau^2. The alternative
        # form tau^2 / (tau^2 + mean(se^2)) substitutes the posterior SD of the *shrunken*
        # effect for the sampling SE and so overstates reliability, by a second-order
        # amount when reliability is high and materially when it is not. This ratio is
        # the normal-theory identity reliability = 1 - E[Var(u_i | data)] / tau^2, computed
        # here from the posterior means so it remains valid for the Bernoulli GLMM with a
        # correlated intercept-slope random-effects structure.
        # The point estimate of tau^2 is the square of the posterior mean of the SD
        # (VarCorr's Estimate), which by Jensen's inequality is below the posterior mean
        # of the variance. On the reported fits the posterior mean of the variance is 1.3%
        # to 3.2% larger, so using it would lower each reliability by .01 or less.
        reliability = stats::var(ui, na.rm = TRUE) / tau^2
      )
    }
  }
  res <- if (length(rows)) do.call(rbind, rows) else NULL
  .write_or_clear(res, paper2_results("_reliability.csv"), "reliability")
}

# --- (5) Fitted-sample sizes for the Part B pre/post models --------------------
# The Methods must report the n each pre/post model was actually fitted on (which
# differs by measure, because missingness is per index), and the manuscript's rule
# is that no count is transcribed. One row per model x session: participants and
# observations, taken from each fit's own data slot so the reported n can never
# diverge from what the sampler saw. Only fits that passed the vintage gate (`accepted`,
# as for derive_attainment()) are counted. Writes _prepost_ns.csv, or removes a stale copy
# when no fit qualifies, and returns the table invisibly.
prepost_ns <- function(accepted) {
  files <- sort(list.files(paper2_results(), pattern = "^p2_cognition_prepost.*\\.rds$",
                           full.names = TRUE), method = "radix")
  files <- files[!grepl("_(convergence|summary|fitmeta)\\.rds$", files)]
  files <- files[sub("\\.rds$", "", basename(files)) %in% accepted]
  if (!length(files)) {
    return(.write_or_clear(NULL, paper2_results("_prepost_ns.csv"), "prepost-ns"))
  }
  rows <- lapply(files, function(f) {
    fit <- readRDS(f)
    d <- fit$data
    if (is.null(d) || !all(c("session_prepost", "participant_lab_ID") %in% names(d))) return(NULL)
    ag <- aggregate(list(n_obs = d$participant_lab_ID),
                    by = list(session_prepost = d$session_prepost), FUN = length)
    np <- aggregate(list(n_participants = d$participant_lab_ID),
                    by = list(session_prepost = d$session_prepost),
                    FUN = function(x) length(unique(x)))
    m <- merge(ag, np, by = "session_prepost")
    m$model <- sub("\\.rds$", "", basename(f))
    m$session <- ifelse(m$session_prepost < 0, "pre", "post")
    m[, c("model", "session", "n_participants", "n_obs")]
  })
  res <- do.call(rbind, Filter(Negate(is.null), rows))
  .write_or_clear(res, paper2_results("_prepost_ns.csv"), "prepost-ns")
}

# --- (6) Realised prior specification, one row per model x prior ----------------
# Written from brms::prior_summary() on the stored fits, so the Methods' prior
# prose can be checked (or injected) against what the sampler actually used, and a
# prior change in the fit scripts can never silently falsify the manuscript. Writes
# _prior_specification.csv and returns it invisibly. With no _pooled_convergence.csv, or
# no listed fit that loads, a stale copy is removed and NULL is returned.
prior_specification <- function() {
  # Enumerate models from the pooled-convergence artefact rather than globbing
  # p2_*.rds: the results directory also holds cached cross-validation objects
  # (each carrying ten refitted models), and loading those exhausts the job's
  # memory (a run that globbed them was killed out of memory at 32 GB). Fits are
  # loaded one at a time and freed before the next. The pooled table holds only fits
  # that passed the vintage gate, so this inherits it.
  conv <- paper2_results("_pooled_convergence.csv")
  if (!file.exists(conv)) {
    return(.write_or_clear(NULL, paper2_results("_prior_specification.csv"), "prior-spec"))
  }
  models <- unique(utils::read.csv(conv, stringsAsFactors = FALSE)$model)
  rows <- lapply(models, function(m) {
    f <- paper2_results(paste0(m, ".rds"))
    if (!file.exists(f)) return(NULL)
    fit <- try(readRDS(f), silent = TRUE)
    if (inherits(fit, "try-error") || !inherits(fit, "brmsfit")) return(NULL)
    pr <- as.data.frame(brms::prior_summary(fit))
    pr$model <- m
    rm(fit); invisible(gc(verbose = FALSE))
    pr
  })
  res <- do.call(rbind, Filter(Negate(is.null), rows))
  .write_or_clear(res, paper2_results("_prior_specification.csv"), "prior-spec")
}

# --- (8) Opt-in: direct contrast between the two cognitive predictors ---------
# The Discussion sets working memory against statistical learning as the two indices
# measured well enough to compare. A posterior contrast between their main effects is the
# quantity that comparison rests on, and it is derived here from the existing draws. It
# runs only under LES_P2_DERIVED_CONTRASTS=1, writes _predictor_contrasts.csv and changes
# nothing else; the manuscript prints the sentence that reads it only once the file exists.
# `accepted` as for derive_attainment(). Returns invisible NULL when the switch is unset,
# and otherwise the list of one-row data frames written (empty, with no file written and a
# stale copy removed, when no raw-band fit qualifies).
derive_predictor_contrasts <- function(accepted) {
  if (!identical(Sys.getenv("LES_P2_DERIVED_CONTRASTS"), "1")) return(invisible(NULL))
  rows <- list()
  for (mid in .raw_partA_fits(accepted, "contrasts")) {
    ffit <- paper2_results(paste0(mid, ".rds"))
    fit <- readRDS(ffit)
    dr  <- as.data.frame(fit, variable = c("b_z_digit_span", "b_z_asrt"))
    rm(fit); invisible(gc(verbose = FALSE))
    d <- dr$b_z_digit_span - dr$b_z_asrt
    rows[[mid]] <- data.frame(
      model = mid, parameter = "z_digit_span_minus_z_asrt",
      median = stats::median(d),
      ci_low = stats::quantile(d, .025, names = FALSE),
      ci_high = stats::quantile(d, .975, names = FALSE),
      # Probability of direction is two-sided: the mass on the side of the median.
      pd = max(mean(d > 0), mean(d < 0)),
      stringsAsFactors = FALSE)
  }
  .write_or_clear(if (length(rows)) do.call(rbind, rows) else NULL,
                  paper2_results("_predictor_contrasts.csv"), "contrasts")
  invisible(rows)
}

# =============================================================================
# The steps run in this order because every later step uses the set of fits that
# pool_artefacts() lets through the vintage gate, and prior_specification() reads the
# _pooled_convergence.csv that pool_artefacts() writes first.
.run <- function() {
  pooled <- pool_artefacts()
  collect_prior_sensitivity(pooled$accepted, pooled$meta)
  derive_attainment(pooled$accepted)
  slope_reliability(pooled$accepted)
  prepost_ns(pooled$accepted)
  prior_specification()
  derive_predictor_contrasts(pooled$accepted)
  message("[p2-summaries] done.")
}

if (sys.nframe() == 0L) .run()
