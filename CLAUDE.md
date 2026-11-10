# BDB 2027 — Beyond the Current Level

NFL Big Data Bowl 2027 entry (solo, Open Track). `Document/Project_Blueprint.md` is the single source of truth for goals, methods, schedule and status; `Document/Guidelines.md` holds the competition rules and data dictionary. Read the blueprint's status tracker (Section 10.2) at the start of a session.

## Folders

| Folder | Holds | Rule |
|---|---|---|
| `Raw_Data/NFL_Data/` | Competition CSVs | Never modified |
| `Raw_Data/External_Data/` | External downloads (nflverse, CFBD, EDP…) | Saved exactly as downloaded, with the download date in the file name; never modified |
| `Clean_Data/` | Any data, competition or external, that has passed through code | All processed tables (Parquet) go here |
| `Code/` | R and Python scripts that run | Numbered in run order |
| `Code/Helpers/` | Function files that scripts source and that never run on their own | Numbered in source order |
| `Bash/` | Shell and Slurm job scripts | Numbered in run order |
| `Log/` | Slurm and pipeline logs | Written by jobs; not edited by hand |
| `Output/` | Model summaries, figures, bootstrap and SBC results, frozen predictions | Tracked in git: only results that hold no competition rows |
| `Document/` | Blueprint, guidelines, figures | Tracked in git |

Git tracks code and shell scripts everywhere, plus everything in `Output/` and `Document/`. `Raw_Data/`, `Clean_Data/` and `Log/` are never committed.

The blueprint's code uses other paths (`R/`, `R/stages/`, `slurm/`, `data/raw`, `data/external`, `data/interim`, `output/`, `logs/`). Translate them to the folders above when porting.

Competition data is CC BY-NC 4.0: never commit it, print raw rows into tracked files, or upload it anywhere public. Clear notebook outputs before committing.

## File names

- Format: two-digit number, underscore, then Each Word Capitalized and joined by underscores: `01_Ingest_Data.R`, `02_Combine_Features.R`.
- Capitalization applies to **file names only**. Functions and variables inside the code stay snake_case (`read_competition()`, `drill_expl`).
- Numbers are unique within each folder and give the order the files must run (or be sourced). If a new file belongs between two existing ones, renumber the later files and update every reference to them.
- `Code/` and `Bash/` are numbered **independently**: Bash scripts follow the order they are run or submitted, not the number of the Code script they call.
- `Code/Helpers/` files are numbered in the order they must be sourced (a helper that others depend on comes first), e.g. `01_Core_Functions.R`, `02_Ghost_Baseline.R`.
- `Code/` stage numbers 01–14 match the blueprint's stage numbers (Section 7.2 and Figure 2); `00_Validate_Core.R` runs first.
- Exceptions: names a tool requires (`_targets.R`, `renv.lock`, `.gitignore`, `CLAUDE.md`).
- Stage scripts define their functions first and put their run code under `if (sys.nframe() == 0L) { ... }`, so `_targets.R` can source them without running them.

## Comments

Well commented, not over-commented. Explain *what and why*; do not narrate each line.

- **Header block** at the top of every file:
  - R/Python: purpose (one or two lines), inputs, outputs, how to run.
  - Bash: purpose, which `Code/` script(s) it runs, partition and resources, how to submit.
- **Section dividers** for each logical step (`# ---- Combine Capacity ----`).
- **One-line comment** above each function saying what it returns.
- **Inline comments** only for non-obvious choices: data traps (blueprint Section 5.3), thresholds, units, why a method was chosen.
- No commented-out code left behind.

Example header:

```r
# 03_Game_Kinematics.R — per player-play burst, top speed and peak2 from in-game tracking
# Inputs:  Raw_Data/NFL_Data/game_tracking_<season>.csv
# Outputs: Clean_Data/game_kinematics_<season>.parquet
# Run:     Rscript Code/03_Game_Kinematics.R <season>   (Quest: through Bash/03_Run_Pipeline.sh)
```

## Before every git push

Run both checks, report the results to the user, and push only after they are clean (or the user accepts what is left).

**1. Code check** (everything since the last push: `git diff origin/main...HEAD` plus staged and unstaged changes)
- `git status`: nothing from `Raw_Data/`, `Clean_Data/` or `Log/` is staged, and no file holds competition rows (CSV dumps, notebook outputs, printed data).
- `Output/` is tracked, so check every new file there: figures, summary tables, bootstrap blocks and predictions are fine; model objects that store their training data (e.g. `brms`/`lm` fits saved as `.rds`) or per-play tables are not. Ask the user before committing anything doubtful.
- Every new or renamed file follows the naming rules above, and its number fits the run order of its folder.
- Every file has its header block, and comments follow the rules above.
- Paths use the folder layout above, relative to the project root; no hard-coded keys.
- Changed code runs. If `Code/Helpers/` or anything `00_Validate_Core.R` touches changed, run `Rscript Code/00_Validate_Core.R` and confirm the Section 4 reference values still match.

**2. Timeline check** (`Document/Project_Blueprint.md`: gates in Section 3.6, milestone plan in 10.1, status tracker in 10.2)
- Compare today's date with the tracker. Name the next milestone and its due date, and the next gate with days remaining.
- Update the tracker: the Status of each milestone touched (Not started · In progress · Done · Late · Re-planned), a dated note on what was done and what is left, and the **Last updated** line (date, schedule status, next milestone, next gate, days to the Jan 4 submit target).
- Mark any milestone whose target date has passed as **Late** and tell the user how far behind it is. Propose a catch-up or re-scope (blueprint Section 11 contingencies, and the minimum viable submission by Dec 6), but change target dates or gates only after the user agrees, and record the original date in Notes.
- Write a commit message that matches the tracker update.

The blueprint is tracked in `Document/`, so commit the tracker update together with the code.

## Where to run: local first

- Run everything **locally** (laptop, or an interactive Quest session), using several local cores where it helps (`crew` local workers, `parallel::mclapply`).
- Use **Slurm** when a job would take **more than 4 hours** (or days) locally, **or** when the login node's per-user caps block it (measured Nov 9, 2026: **4 CPU cores and 6 GB**; parallel CmdStan compiles get OOM-killed). Before choosing Slurm, time a small slice and scale up; write that estimate and the reason in the Bash script's header. Current Slurm jobs: SBC (`Bash/06_SBC_Slurm.sh`) and the RL ghost seeds (`Bash/07_Ghost_RL_Slurm.sh`) — each one `short`-partition node job, never a large array (p32731 fair-share is drained by the owner's own arrays).
- Never propose a Slurm job for something that fits in under 4 hours locally within the caps (bootstraps, single model fits, the training twin and the pipeline all run locally); run at most one heavy local job at a time.
- Quest login nodes are shared: keep work there light and short; run longer local jobs on the laptop or a Quest Analytics Node session.

## Environment

- R is not on PATH on Quest: `module load R/4.5.1` (matches the laptop's R 4.5).
- Seeds: `set.seed(2027)`, plus the task id inside Slurm arrays.
- Slurm logs go to `Log/` (`#SBATCH --output=Log/%x_%A_%a.out`); always name the partition explicitly.
- API keys live in `~/.Renviron`, never in code.
