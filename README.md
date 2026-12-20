# Beyond The Current Level

NFL Big Data Bowl 2027, Open Track. 10 Hz Combine tracking gives each player a physical ceiling: a sprint and agility
"engine" (top speed S0, maximum acceleration A0, braking Dmax, lateral grip Lmax) and position-drill explosiveness.
Game tracking gives in-game burst and an effort measure, "motor". This repository links the two to NFL outcomes:
growth toward the ceiling, pass-rush production, next-season role, a 2026 holdout, and a training-block simulator
built on a physics-constrained "ghost" runner.

- Write-up: `Document/Writeup.md` (Kaggle text) and `Document/Writeup.pdf` (the same text typeset, from
  `Code/16_Writeup_Pdf.qmd`)
- Companion notebook: `Code/15_Kaggle_Notebook.qmd` (R, rendered: `Output/Notebook/Kaggle_Notebook.html`); the Kaggle
  notebook is its Python counterpart `Output/Notebook/Kaggle_Notebook.ipynb` (Kaggle no longer runs R), which recomputes
  the sprint engine from raw Combine tracking and reads every other result from `Output/`
- Results: `Output/` (figures with a data twin each, model summaries, bootstrap draws, calibration, 2026 predictions)

## Reproduce The Analysis

Everything runs on one local machine, from the raw competition CSVs, with two commands.

**Requirements**

- R 4.5 and a C++ toolchain (Rtools on Windows, Xcode command-line tools on macOS, `build-essential` on Linux).
  On Windows run the Bash scripts from Git Bash.
- Quarto 1.6 (for the notebook and write-up steps) and a LaTeX engine for the write-up PDF (TinyTeX: `quarto install tinytex`; the setup script installs it when no LaTeX is found), `curl`, internet
  access (packages, external data, the 2026 season)
- 8 or more cores and 16 GB RAM recommended; about 5 GB of disk
- A free CollegeFootballData API key in `~/.Renviron`: `CFBD_API_KEY=...` (collegefootballdata.com/key)

**Data.** Download the competition files from the Kaggle competition page and put the 9 CSVs (`players.csv`,
`combine_results.csv`, `combine_tracking.csv`, `player_career_successes.csv`, `player_play.csv`, `games.csv`,
`game_tracking_2023.csv`, `game_tracking_2024.csv`, `game_tracking_2025.csv`) in `Raw_Data/NFL_Data/`. The
competition data are CC BY-NC 4.0 and are not in this repository.

**Run**

```bash
bash Bash/01_Setup_Environment.sh   # once: R packages pinned in renv.lock, CmdStan, libtorch, smoke tests (~30-60 min)
bash Bash/02_Run_All.sh             # the whole analysis, in run order (~4.3 h on 16 cores)
```

`02_Run_All.sh` takes step names to run part of the pipeline (`bash Bash/02_Run_All.sh growth sbc`) or to resume
(`bash Bash/02_Run_All.sh --from sbc`). Console output of each step goes to `Log/<step>_<date>.log`. Set `CORES` to
limit the cores used and `SBC_PANELS` to shorten the calibration run.

| Step | Script | What It Does | Time (16 Cores) |
|---|---|---|---|
| validate | `Code/00_Validate_Core.R` | core functions on the raw CSVs, printed beside reference values | 1 min |
| ingest | `Code/01_Ingest_Data.R` | read and check the CSVs, Parquet copies | < 1 min |
| combine | `Code/02_Combine_Features.R` | engine (S0, A0, Dmax, Lmax), drill explosiveness, technique gap | < 1 min |
| kinematics | `Code/03_Game_Kinematics.R` | per player-play burst and top speed from game tracking | 1 min |
| context | `Code/04_Context_Tables.R` | play context, expected burst, motor residual, own penalties | < 1 min |
| external | `Code/05_External_Data.R` | nflverse, CollegeFootballData and EDP downloads through 2025; ID crosswalk | < 1 min (cached); a few minutes on first download |
| players | `Code/06_Player_Tables.R` | week, season, half and career tables; split-half reliability | < 1 min |
| ghost | `Code/07_Ghost_Environment.R` | median human 3-cone course and the deterministic minimum-time ghost | < 1 min |
| tdi | `Code/08_TDI_History.R` | Team Development Index from the 2013-2022 draft classes | < 1 min |
| mind, role | `Code/09_Mind_Layer.R` | motor, discipline, resilience; Bayesian motor -> next-season role model | 2 min |
| h1, p2, growth | `Code/10_Development_Models.R` | growth and production tests; Bayesian growth model | 6 min |
| sbc | `Code/10_Development_Models.R` | simulation-based calibration of the growth model (100 refits) | 150 min |
| twin | `Code/11_Training_Twin.R` | training-block simulator and development cards | 9 min |
| predict, score | `Code/12_Validation_2026.R` | 2026 predictions from 2023-2025 data; scored on the 2026 season | 2 min |
| rl | `Code/13_Ghost_RL.R` | reinforcement-learning ghost (PPO in R torch, 3 seeds) and its agreement test | 68 min |
| figures | `Code/14_Figures.R` | write-up figures and the results table | < 1 min |
| notebook | `Code/15_Kaggle_Notebook.qmd` | companion notebook (HTML) | 13 min (4 cores) |
| writeup | `Code/16_Writeup_Pdf.qmd` | `Document/Writeup.md` typeset as `Document/Writeup.pdf` (Quarto + LaTeX, NBER working-paper layout) | < 1 min |

**Reproducibility.** Every step uses seed 2027 and gives the same numbers on every run, with two exceptions. The
`score` step scores whatever part of the 2026 regular season has been played on the day it runs (the write-up
reports weeks 1-14, scored on Dec 17, 2026). libtorch CPU kernels can differ slightly between platforms, so
reinforcement-learning ghost times may vary in the second decimal. External data are downloaded once and saved with
the download date in the file name. Later steps read the newest file, so a re-run reuses the first download.

## Folders

| Folder | Holds |
|---|---|
| `Raw_Data/NFL_Data/` | competition CSVs (not tracked) |
| `Raw_Data/External_Data/` | external downloads, saved as downloaded with the date in the name (not tracked) |
| `Clean_Data/` | processed Parquet tables and fitted models (not tracked; rebuilt by the run) |
| `Code/` | stage scripts, numbered in run order; `Code/Helpers/` holds the shared functions they source |
| `Bash/` | setup and run scripts |
| `Output/` | figures, model summaries, bootstrap draws, calibration and predictions: derived results only |
| `Document/` | write-up (markdown and PDF) and competition guidelines |
| `Log/` | console logs of each step (not tracked) |

## Software

R 4.5.1 with the packages pinned in `renv.lock` (data.table 1.18, arrow 23, xgboost, brms 2.23 with cmdstanr 0.9 and
CmdStan 2.40, torch 0.17, nflreadr, cfbfastR, ggplot2, patchwork), Quarto 1.6 with TinyTeX (xelatex).

## Data And Licences

Competition data: NFL Big Data Bowl 2027 (CC BY-NC 4.0). nflverse data (CC-BY 4.0; FTN charting CC-BY-SA 4.0) via
nflreadr. College data from CollegeFootballData via cfbfastR. Expected draft position from Grinding the Mocks.
