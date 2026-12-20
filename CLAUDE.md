# BDB 2027 — Beyond the Current Level

NFL Big Data Bowl 2027 entry (solo, Open Track). `Document/Guidelines.md` holds the competition rules and data dictionary. Since Dec 17, 2026 the project is in submission mode: the blueprint (`Document/Project_Blueprint.md`) and pre-registration (`Document/Preregistration.md`) are historical only and no longer govern the work. `README.md` is the judges' entry point; `Document/Writeup.md` is the write-up; the whole analysis runs with `bash Bash/02_Run_All.sh`. Final submission deadline: Jan 6, 2027, 11:59 PM UTC.

## Folders

| Folder | Holds | Rule |
|---|---|---|
| `Raw_Data/NFL_Data/` | Competition CSVs | Never modified |
| `Raw_Data/External_Data/` | External downloads (nflverse, CFBD, EDP…) | Saved exactly as downloaded, with the download date in the file name; never modified |
| `Clean_Data/` | Any data, competition or external, that has passed through code | All processed tables (Parquet) go here |
| `Code/` | R scripts and the notebook that run | Numbered in run order |
| `Code/Helpers/` | Function files that scripts source and that never run on their own | Numbered in source order |
| `Bash/` | Local setup and run scripts | Numbered in run order |
| `Log/` | Pipeline and job logs | Written by jobs; not edited by hand |
| `Output/` | Model summaries, figures, bootstrap and SBC results, frozen predictions | Tracked in git: only results that hold no competition rows |
| `Document/` | Write-up, guidelines, historical blueprint | Tracked in git |

Git tracks code and shell scripts everywhere, plus everything in `Output/` and `Document/`. `Raw_Data/`, `Clean_Data/` and `Log/` are never committed.

Competition data is CC BY-NC 4.0: never commit it, print raw rows into tracked files, or upload it anywhere public. Clear notebook outputs before committing.

## File names

- Format: two-digit number, underscore, then Each Word Capitalized and joined by underscores: `01_Ingest_Data.R`, `02_Combine_Features.R`.
- Capitalization applies to **file names only**. Functions and variables inside the code stay snake_case (`read_competition()`, `drill_expl`).
- Numbers are unique within each folder and give the order the files must run (or be sourced). If a new file belongs between two existing ones, renumber the later files and update every reference to them.
- `Code/` and `Bash/` are numbered **independently**: Bash scripts follow the order they are run or submitted, not the number of the Code script they call.
- `Code/Helpers/` files are numbered in the order they must be sourced (a helper that others depend on comes first), e.g. `01_Core_Functions.R`, `02_Ghost_Baseline.R`.
- `Code/` stages 00–16 are numbered in strict run order (renumbered Dec 17, 2026; 16_Writeup_Pdf.qmd added Dec 20, 2026; `Bash/02_Run_All.sh` lists the steps).
- Exceptions: names a tool requires (`README.md`, `renv.lock`, `.gitignore`, `CLAUDE.md`).
- Stage scripts define their functions first and put their run code under `if (sys.nframe() == 0L) { ... }`, so later stages, the figures script and the notebook can source them without running them.

## Comments

Well commented, not over-commented. Explain *what and why*; do not narrate each line.

- **Header block** at the top of every file:
  - R/Python: purpose (one or two lines), inputs, outputs, how to run.
  - Bash: purpose, which `Code/` script(s) it runs, resources and measured run time, how to run.
- **Section dividers** for each logical step (`# ---- Combine Capacity ----`).
- **One-line comment** above each function saying what it returns.
- **Inline comments** only for non-obvious choices: data traps, thresholds, units, why a method was chosen.
- No commented-out code left behind.

Example header:

```r
# 03_Game_Kinematics.R — per player-play burst, top speed and peak2 from in-game tracking
# Inputs:  Raw_Data/NFL_Data/game_tracking_<season>.csv
# Outputs: Clean_Data/game_kinematics_<season>.parquet
# Run:     Rscript Code/03_Game_Kinematics.R <season>   (or step 'kinematics' of Bash/02_Run_All.sh)
```

## Before every git push

Run both checks, report the results to the user, and push only after they are clean (or the user accepts what is left).

**1. Code check** (everything since the last push: `git diff origin/main...HEAD` plus staged and unstaged changes)
- `git status`: nothing from `Raw_Data/`, `Clean_Data/` or `Log/` is staged, and no file holds competition rows (CSV dumps, notebook outputs, printed data).
- `Output/` is tracked, so check every new file there: figures, summary tables, bootstrap blocks and predictions are fine; model objects that store their training data (e.g. `brms`/`lm` fits saved as `.rds`) or per-play tables are not. Ask the user before committing anything doubtful.
- Every new or renamed file follows the naming rules above, and its number fits the run order of its folder.
- Every file has its header block, and comments follow the rules above.
- Paths use the folder layout above, relative to the project root; no hard-coded keys.
- Changed code runs. If `Code/Helpers/` or anything `00_Validate_Core.R` touches changed, run `Rscript Code/00_Validate_Core.R` and confirm its printed reference values still match.

**2. Submission check**
- Name the days left to the Jan 6, 2027 deadline (11:59 PM UTC).
- If results changed, update `Document/Writeup.md` and rebuild `Document/Writeup.pdf` (step `writeup`), `README.md` run times, and the figures in `Output/` from the same run.
- Write a commit message that says what changed and which results moved.

## Where to run

- Committed scripts are **local-only**: no Slurm, `module` or container lines in `Bash/` or `Code/`. Judges replicate on one machine with `Bash/01_Setup_Environment.sh` and `Bash/02_Run_All.sh`.
- On Quest, run the same scripts through an uncommitted wrapper (module loads, `RSCRIPT_TORCH` pointing at the torch container, because Quest's glibc 2.28 is too old for libtorch). The login node caps a user at 4 cores / 6 GB, so a full run goes to one `normal`-partition node job (16 cores, 64 GB), never an array.
- Run at most one heavy job at a time.

## Environment

- R is not on PATH on Quest: `module load R/4.5.1` (matches the laptop's R 4.5).
- Seeds: `set.seed(2027)`.
- API keys live in `~/.Renviron`, never in code.
