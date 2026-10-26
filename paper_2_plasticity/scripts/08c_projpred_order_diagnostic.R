# =============================================================================
# 08c_projpred_order_diagnostic.R
# -----------------------------------------------------------------------------
# Does the forward search RANK the participant-level predictors, or does it break near-ties
# by their position in the formula? (ISSUES.md G13-01.)
#
# Why the question arises. In the shipped pooled raw-band and aperiodic paths the
# individual-difference predictors enter in exactly the order the Part A formula lists
# them (04_fit_brms_predictors.R: digit span, Stroop, ASRT, then the resting-state terms),
# each interaction with session immediately after its own main effect, and the fold-wise
# searches agree (cv_prop_diag 0.8-1). projpred 2.10.0 picks each step's term with
# which.min() over the candidates' KL losses (search_forward()), so an exact tie goes to
# the first candidate, and the candidates are listed in split_formula()'s order: the
# interaction blocks first, then the group-level blocks, then the single terms in formula
# order. A tie therefore produces exactly the observed pattern: the first-listed main
# effect, then its interaction (whose block now adds one term and is listed before every
# remaining main effect), then the next main effect. Ties are expected here. Once the
# by-participant intercept and slope are in the submodel, the latent projection fits the
# reference's linear predictor in sample, where the participant terms can absorb any
# participant-constant predictor and its interaction with session, so adding one changes
# the projection, and its KL loss, by almost nothing. In the gender-agreement path the
# full-data order departs from the formula's, but its cv_prop_diag is 0 at sizes 5 to 16,
# which is what folds following the formula order would give.
#
# Two tests, neither of which cross-validates or samples:
#   ties   the search's own state after the design scaffold (the by-participant intercept
#          and slope, session, and, in the pooled models, grammatical property and its
#          interaction with session): each participant-level main effect is added in turn
#          and projected exactly as search_forward() does it, and its KL loss (ce) is
#          recorded. Losses equal to within numerical noise mean the step is a tie.
#   order  the full-data forward search (varsel, refit_prj = FALSE, every candidate term)
#          run three times on the same candidate blocks, in split_formula()'s order,
#          reversed, and in a seeded permutation. If the participant-level predictors
#          enter in the order they are supplied each time, step 8's ranking is an
#          artefact of candidate order.
# The reference models and the cached selections are only read.
#
# Outputs, under paper2_results("diagnostics"), a subfolder of the manuscript-facing
# results/:
#   projpred_ties_<model>.csv    model, step, candidate, ce, ce_minus_min, rel_diff
#   projpred_order_<model>.csv   model, order, step, term, supplied_rank (the position of
#                                the term's own main effect among the participant-level
#                                main effects as supplied; NA for other terms)
# and a verdict per model in the log. Supplement S5 reads both tables through
# odiag_sentence() in ../manuscript_setup.R, which addresses the columns by name, so a
# change to them has to be made there as well. ce_minus_min and rel_diff carry the
# differences at full precision, because write.csv() keeps 15 significant digits and the
# ce column as written no longer resolves differences of about 1e-16. The run of 4 and 5
# October 2026 (HTC 8976038) found every candidate tied, and the pooled and aperiodic
# searches admitted the participant-level predictors in the supplied order in all three
# runs, which is why neither document reports a ranking of them. The rerun on the screened
# Stroop index (HTC 9124819, 17-18 October 2026) found every tie exact (relative difference
# 0) and all three searches, the gender-agreement one included, following the supplied order.
# The rerun on every judgement (HTC 9149498, 23-24 October 2026) found the ties exact for
# the pooled and aperiodic models and within 1.8e-16 for gender agreement. The pooled search
# followed the supplied order, and the other two departed from it differently in each run.
#
# USAGE (HPC; loads each reference fit, a latent reference model over all draws, and runs
# three full-data forward searches per model):
#   Rscript 08c_projpred_order_diagnostic.R                  # pooled, gender, aperiodic
#   Rscript 08c_projpred_order_diagnostic.R pooled ties      # one model, one test
# Arguments name models (pooled, gender, aperiodic) and tests (ties, order); omitting
# either selects all of it. Submit with hpc/08c_order_diagnostic.slurm.
#
# The driver runs only under `if (sys.nframe() == 0L)`, so sourcing this file defines the
# functions and starts nothing.
# =============================================================================

# Sourcing 08 defines .les_load_reference(), .les_search_blocks(), les_participant_folds()
# and the LES_PROJPRED_* settings; its own driver is guarded and does not run.
source(here::here("paper_2_plasticity", "scripts", "08_projpred_selection.R"))

.diag_models <- c(pooled    = LES_P2_MODELS[["predictive"]],
                  gender    = LES_P2_MODELS[["predictive_gender"]],
                  aperiodic = LES_P2_MODELS[["predictive_aperiodic"]])

# Variables of a term label such as "z_session_time:z_digit_span".
.diag_vars <- function(tm) all.vars(stats::as.formula(paste("~", tm)))

# The numeric predictors that are constant within every participant: the individual-
# difference measures. z_session_time varies within participant and is never among them.
#   dat  the reference fit's data
# Returns a character vector of column names.
.diag_participant_vars <- function(dat) {
  pid <- as.character(dat$participant_lab_ID)
  Filter(function(v) {
    x <- dat[[v]]
    is.numeric(x) && v != "z_session_time" &&
      all(vapply(split(x, pid), function(g) length(unique(g[!is.na(g)])) <= 1L, logical(1)))
  }, setdiff(names(dat), "participant_lab_ID"))
}

# The candidate blocks of one model's search, exactly as 08 hands them to cv_varsel():
# projpred's defaults, minus the blocks of any fold-constant predictor.
#   fit, refmodel  the reference fit and its latent reference model
#   model_id       character scalar
# Returns a character vector of blocks, starting with "1".
.diag_blocks <- function(fit, refmodel, model_id) {
  folds  <- les_participant_folds(fit$data, .les_nfolds)$folds
  blocks <- .les_search_blocks(fit, refmodel, folds, model_id)
  if (is.null(blocks)) {
    blocks <- projpred:::split_formula(refmodel$formula, data = refmodel$fetch_data())
  }
  union("1", blocks)
}

# Test 1: the KL loss of each participant-level main effect added to the scaffold.
#   fit, refmodel  the reference fit and its latent reference model
#   blocks         the candidate blocks (.diag_blocks())
#   pvars          the participant-level variables (.diag_participant_vars())
#   model_id       character scalar
# Returns a data frame with one row per candidate.
.diag_ties <- function(fit, refmodel, blocks, pvars, model_id) {
  terms_all <- unique(trimws(unlist(strsplit(blocks, " + ", fixed = TRUE))))
  touches   <- vapply(terms_all, function(tm) any(.diag_vars(tm) %in% pvars), logical(1))
  scaffold  <- setdiff(terms_all[!touches], "1")
  cands     <- terms_all[touches & !grepl(":", terms_all, fixed = TRUE) &
                           !grepl("|", terms_all, fixed = TRUE)]
  message("[order-diag] ", model_id, " | ties: scaffold = ", paste(scaffold, collapse = " + "),
          " | ", length(cands), " participant-level candidates")
  # The search's reference distribution: nclusters clustered draws, seeded as varsel()
  # seeds it.
  set.seed(LES_SEED)
  p_ref <- projpred:::get_refdist(refmodel, nclusters = .les_ndraws)
  ce <- vapply(cands, function(cand) {
    t0 <- Sys.time()
    sub <- projpred:::proj_to_submodl(predictor_terms = c("1", scaffold, cand),
                                      p_ref = p_ref, refmodel = refmodel, verbose = 0L)
    message(sprintf("[order-diag] %s | ties: %s ce = %.10g (%.0f s)", model_id, cand,
                    sub$ce, as.numeric(difftime(Sys.time(), t0, units = "secs"))))
    sub$ce
  }, numeric(1))
  data.frame(model = model_id, step = length(scaffold) + 1L, candidate = cands, ce = ce,
             ce_minus_min = ce - min(ce), rel_diff = (ce - min(ce)) / abs(min(ce)),
             stringsAsFactors = FALSE, row.names = NULL)
}

# Test 2: the full-data forward search over the same blocks in three orders.
#   fit, refmodel  the reference fit and its latent reference model
#   blocks         the candidate blocks (.diag_blocks())
#   pvars          the participant-level variables
#   model_id       character scalar
# Returns a data frame with one row per order and step.
.diag_order <- function(fit, refmodel, blocks, pvars, model_id) {
  rest <- setdiff(blocks, "1")
  set.seed(LES_SEED)
  orders <- list(formula = blocks, reversed = c("1", rev(rest)),
                 permuted = c("1", sample(rest)))
  nterms_all <- projpred:::count_terms_chosen(
    unique(trimws(unlist(strsplit(blocks, "+", fixed = TRUE))))) - 1L
  is_pmain <- function(b) b %in% pvars          # a single participant-level term
  rows <- lapply(names(orders), function(o) {
    t0 <- Sys.time()
    vs <- projpred::varsel(refmodel, method = "forward", nclusters = .les_ndraws,
                           refit_prj = FALSE, nterms_max = nterms_all,
                           search_terms = orders[[o]], seed = LES_SEED, verbose = TRUE)
    rk <- as.character(projpred::ranking(vs)$fulldata)
    supplied <- Filter(is_pmain, orders[[o]])
    main_of  <- function(tm) {
      v <- intersect(.diag_vars(tm), pvars)
      if (length(v) == 1L) match(v, supplied) else NA_integer_
    }
    entered <- Filter(is_pmain, rk)
    follows <- identical(entered, supplied[supplied %in% entered])
    message(sprintf(paste0("[order-diag] %s | order = %s (%.0f min): participant-level ",
                           "main effects entered %s; supplied %s -> %s"),
                    model_id, o, as.numeric(difftime(Sys.time(), t0, units = "mins")),
                    paste(entered, collapse = " > "), paste(supplied, collapse = " > "),
                    if (follows) "FOLLOWS the supplied order" else "departs from it"))
    data.frame(model = model_id, order = o, step = seq_along(rk), term = rk,
               supplied_rank = vapply(rk, main_of, integer(1)),
               stringsAsFactors = FALSE, row.names = NULL)
  })
  do.call(rbind, rows)
}

# Run the requested tests on one reference model and write their CSVs.
#   model_id  character scalar, a value of .diag_models
#   tests     character vector, a subset of c("ties", "order")
# Returns NULL invisibly, or with a message when the reference fit is not cached.
run_order_diagnostic <- function(model_id, tests) {
  fit <- .les_load_reference(model_id)
  if (is.null(fit)) {
    message("[order-diag] ", model_id, " | reference fit not cached -- skipping.")
    return(invisible(NULL))
  }
  refmodel <- projpred::get_refmodel(fit, latent = TRUE)
  blocks   <- .diag_blocks(fit, refmodel, model_id)
  pvars    <- intersect(.diag_participant_vars(fit$data),
                        unique(unlist(lapply(blocks, .diag_vars))))
  message("[order-diag] ", model_id, " | participant-level predictors searched: ",
          paste(pvars, collapse = ", "))
  out_dir <- paper2_results("diagnostics")
  if ("ties" %in% tests) {
    ties <- .diag_ties(fit, refmodel, blocks, pvars, model_id)
    utils::write.csv(ties, file.path(out_dir, paste0("projpred_ties_", model_id, ".csv")),
                     row.names = FALSE)
    message(sprintf(paste0("[order-diag] %s | ties: largest relative ce difference among ",
                           "the %d candidates = %.3g"),
                    model_id, nrow(ties), max(ties$rel_diff)))
  }
  if ("order" %in% tests) {
    ord <- .diag_order(fit, refmodel, blocks, pvars, model_id)
    utils::write.csv(ord, file.path(out_dir, paste0("projpred_order_", model_id, ".csv")),
                     row.names = FALSE)
  }
  invisible(NULL)
}

.run_order_diagnostic <- function() {
  args   <- commandArgs(trailingOnly = TRUE)
  models <- intersect(args, names(.diag_models))
  tests  <- intersect(args, c("ties", "order"))
  if (!length(models)) models <- names(.diag_models)
  if (!length(tests))  tests  <- c("ties", "order")
  for (m in models) run_order_diagnostic(.diag_models[[m]], tests)
  message("[order-diag] done.")
}

if (sys.nframe() == 0L) .run_order_diagnostic()
