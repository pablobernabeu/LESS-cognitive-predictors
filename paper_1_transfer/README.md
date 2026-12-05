# Files from the companion compendium

This folder holds read-only copies of the files from the companion paper's compendium
(<https://github.com/pablobernabeu/LESS-morphosyntactic-transfer>, folder
`paper_1_transfer/`) that this paper's manuscript and pipeline read. They are copied
verbatim, so that the manuscript renders from this repository alone, and they should be
replaced by fresh copies, not edited, whenever the companion's versions change.

| File | Read by | What it provides |
|---|---|---|
| `scripts/_config.R` | `paper_2_plasticity/scripts/_config.R` | the participant excluded for a protocol deviation (`LES_P1_PROTOCOL_DEVIATION`) and the grammatical-property codes (`LES_P1_PROPERTIES`) |
| `scripts/02_extract_accuracy.R` | `paper_2_plasticity/scripts/02_extract_learning_trajectory.R` | the extraction of the grammaticality judgements, reused for the Part A trajectory (cluster step 02 only) |
| `results/_accuracy_input_gaps.csv` | `paper_2_plasticity/manuscript_setup.R` | the Session 4 judgement logs the extraction cannot read |
| `results/_accuracy_sdt_contrasts.csv` | `paper_2_plasticity/manuscript_setup.R` | the companion's by-item sensitivity analysis, which the Method cites |
| `results/_accuracy_rt_screen.csv`, `results/_accuracy_rt_screen_rtscreen.csv`, `results/_accuracy_rt_screen_rtslow.csv`, `results/_accuracy_rt_bands.csv` | `paper_2_plasticity/manuscript_setup.R` | the companion's reaction-time screen and its upper bound alone, which supplement Section S9 reports |
| `results/_session_intervals.csv` | `paper_2_plasticity/manuscript_setup.R` | the days between the sessions, which the Method reports |

The two scripts also need the companion's data on OSF to run, as every extraction script
does. The CSVs are the companion's results as committed there, and no script in this
repository writes them.
