# =============================================================================
# test_rtslow_variant.R -- Paper 2's slow-bound sensitivity variant (27 October 2026)
# -----------------------------------------------------------------------------
# Under Paper 1's LES_P1_ACC_RT_SLOW=1, Paper 2's 02 writes learning_trajectory_rtslow.rds and
# 04 fits the raw Part A models to it under an "_rtslow" tag. This checks the pieces that
# keep that variant apart from the reported fits and let 06's vintage gate pool it:
#   * the trajectory path and the fit inputs follow the tag, and the reported path is
#     unchanged with the switch unset;
#   * a tagged id resolves to its reference model;
#   * the gate accepts a variant with fewer trials from the same participants whose shared
#     inputs match its reference's, and refuses one with as many trials as the reference.
# The fit records are synthetic: each carries the digest of its inputs as they are on disk
# now, so the check runs whether or not the store holds the files.
#   Rscript --vanilla paper_2_plasticity/scripts/tests/test_rtslow_variant.R
# =============================================================================
suppressPackageStartupMessages({
  source(here::here("_shared", "R", "00_paths.R"))
  source(here::here("paper_2_plasticity", "scripts", "06_summaries.R"))   # sources _config.R
})

.pass <- 0L; .fail <- 0L
ck <- function(label, got, want) {
  ok <- identical(got, want)
  if (ok) .pass <<- .pass + 1L else .fail <<- .fail + 1L
  cat(sprintf("[%s] %s\n", if (ok) "PASS" else "FAIL", label))
  if (!ok) { cat("  got:  "); str(got); cat("  want: "); str(want) }
}

Sys.unsetenv(c("LES_P1_ACC_RT_SLOW", "LES_P1_ACC_RT_SCREEN"))
ck("the reported trajectory keeps its name", basename(les_p2_trajectory_rds()),
   "learning_trajectory.rds")
Sys.setenv(LES_P1_ACC_RT_SLOW = "1")
ck("the switch tags the trajectory", basename(les_p2_trajectory_rds()),
   "learning_trajectory_rtslow.rds")
Sys.unsetenv("LES_P1_ACC_RT_SLOW")

ref <- LES_P2_MODELS[["predictive_gender"]]
var <- paste0(ref, "_rtslow")
ck("a tagged fit reads the tagged trajectory", basename(les_p2_fit_inputs(var))[1],
   "learning_trajectory_rtslow.rds")
ck("the reference reads the reported trajectory", basename(les_p2_fit_inputs(ref))[1],
   "learning_trajectory.rds")
ck("the tagged id resolves to its reference", .les_reference_of(var), ref)
ck("the shared digest drops only the trajectory entry",
   .les_shared_digest("learning_trajectory_rtslow.rds=abc;resting_state_eeg.rds=def"),
   "resting_state_eeg.rds=def")

rec <- function(tag, n_obs, n_part) {
  data.frame(model_tag = tag, n_obs = n_obs, n_participants = n_part,
             excluded_participants = les_p2_excluded_ids(),
             input_md5 = les_p2_input_digest(les_p2_fit_inputs(tag)),
             fitted_utc = "2026-10-27 12:00:00 UTC", stringsAsFactors = FALSE)
}
gate_ok <- function(meta) {
  g <- vintage_gate(c(ref, var), meta)
  stats::setNames(g$vintage_ok, g$model_tag)[[var]]
}
ck("the gate accepts fewer trials from the same participants",
   gate_ok(rbind(rec(ref, 10000L, 60L), rec(var, 9000L, 60L))), TRUE)
ck("the gate accepts fewer trials from fewer participants",
   gate_ok(rbind(rec(ref, 10000L, 60L), rec(var, 9000L, 59L))), TRUE)
ck("the gate refuses as many trials as the reference",
   gate_ok(rbind(rec(ref, 10000L, 60L), rec(var, 10000L, 60L))), FALSE)
ck("the gate refuses more participants than the reference",
   gate_ok(rbind(rec(ref, 10000L, 60L), rec(var, 9000L, 61L))), FALSE)

cat(sprintf("\n%d passed, %d failed\n", .pass, .fail))
if (.fail > 0) quit(status = 1)
