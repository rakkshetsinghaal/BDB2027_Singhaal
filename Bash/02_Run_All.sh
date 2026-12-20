#!/bin/bash
# 02_Run_All.sh — the whole analysis in run order: raw competition CSVs to figures, notebook and write-up PDF
# Runs:   Code/00_Validate_Core.R through Code/16_Writeup_Pdf.qmd, one step at a time (step names in STEPS below);
#         each step's console output is also saved to Log/<step>_<date>.log
# Needs:  Bash/01_Setup_Environment.sh done; the 9 competition CSVs in Raw_Data/NFL_Data/; internet for the steps
#         'external' (nflverse, CollegeFootballData: free CFBD_API_KEY in ~/.Renviron) and 'score' (2026 season so far)
# Resources: a local machine with 8+ cores and 16 GB RAM. Wall times measured on 16 cores (Dec 2026): data steps
#         validate-tdi ~4 min; models mind-growth ~8 min; sbc (100 refits) 150 min; twin, predict, score ~11 min;
#         rl (3 seeds in parallel) 68 min; figures < 1 min; notebook 13 min on 4 cores (2.9 GB peak); writeup
#         (Document/Writeup.pdf) < 1 min; ~4.3 h in all.
#         On 8 cores expect roughly twice the sbc time. Every step is deterministic (seed 2027) except the 'score'
#         step, which scores whatever 2026 games have been played on the day it runs
# Run:    bash Bash/02_Run_All.sh                   every step in order
#         bash Bash/02_Run_All.sh growth sbc        only the named steps (always in run order)
#         bash Bash/02_Run_All.sh --from sbc        the named step and every step after it
# Settings (environment variables): CORES (default: all cores but one), SBC_PANELS (default 100),
#         RSCRIPT_TORCH (the command that runs the RL ghost; default Rscript; set it if torch lives in a container)
set -euo pipefail
cd "$(dirname "$0")/.."                              # project root

CORES="${CORES:-$(( $(Rscript -e 'cat(parallel::detectCores())') - 1 ))}"
SBC_PANELS="${SBC_PANELS:-100}"
RSCRIPT_TORCH="${RSCRIPT_TORCH:-Rscript}"
STEPS=(validate ingest combine kinematics context external players ghost tdi mind role h1 p2 growth sbc twin
       predict score rl figures notebook writeup)

# ---- Steps ----
# Runs one named step (the Code/ script and mode it maps to)
step_cmd() {
  case "$1" in
    validate)   Rscript Code/00_Validate_Core.R ;;
    ingest)     Rscript Code/01_Ingest_Data.R ;;
    combine)    Rscript Code/02_Combine_Features.R ;;
    kinematics) Rscript Code/03_Game_Kinematics.R ;;
    context)    Rscript Code/04_Context_Tables.R ;;
    external)   Rscript Code/05_External_Data.R ;;
    players)    Rscript Code/06_Player_Tables.R ;;
    ghost)      Rscript Code/07_Ghost_Environment.R ;;
    tdi)        Rscript Code/08_TDI_History.R ;;
    mind)       Rscript Code/09_Mind_Layer.R build ;;
    role)       Rscript Code/09_Mind_Layer.R role ;;
    h1)         Rscript Code/10_Development_Models.R h1 ;;
    p2)         Rscript Code/10_Development_Models.R p2 ;;
    growth)     Rscript Code/10_Development_Models.R growth ;;
    sbc)        rm -rf Output/SBC/panels           # a fresh run; an interrupted run resumes with: 10_Development_Models.R sbc
                Rscript Code/10_Development_Models.R sbc "$SBC_PANELS" "$(( CORES > 1 ? CORES : 1 ))"
                Rscript Code/10_Development_Models.R sbc_summary ;;
    twin)       Rscript Code/11_Training_Twin.R ;;
    predict)    Rscript Code/12_Validation_2026.R predict ;;
    score)      Rscript Code/12_Validation_2026.R score ;;
    rl)         rm -f Clean_Data/Models/ghost_rl_3cone_seed*.rds
                if [ "$CORES" -ge 6 ]; then           # 2 torch threads per seed: 3 seeds side by side need 6 cores
                  for s in 1 2 3; do $RSCRIPT_TORCH Code/13_Ghost_RL.R train "$s" > "Log/rl_seed${s}_$(date +%F).log" 2>&1 & done
                  wait
                else
                  for s in 1 2 3; do $RSCRIPT_TORCH Code/13_Ghost_RL.R train "$s" > "Log/rl_seed${s}_$(date +%F).log" 2>&1; done
                fi
                ls Clean_Data/Models/ghost_rl_3cone_seed{1,2,3}.rds > /dev/null   # fail here if a seed did not finish
                $RSCRIPT_TORCH Code/13_Ghost_RL.R calibrate ;;
    figures)    Rscript Code/14_Figures.R ;;
    notebook)   quarto render Code/15_Kaggle_Notebook.qmd --execute-dir "$PWD"
                mkdir -p Output/Notebook && mv Code/15_Kaggle_Notebook.html Output/Notebook/Kaggle_Notebook.html
                Rscript -e 'source("Code/Helpers/03_Io_Functions.R")
                            qmd_to_ipynb("Code/15_Kaggle_Notebook.qmd", "Output/Notebook/Kaggle_Notebook.ipynb")' ;;
    writeup)    quarto render Code/16_Writeup_Pdf.qmd --execute-dir "$PWD"   # LaTeX (xelatex) build
                mv Code/16_Writeup_Pdf.pdf Document/Writeup.pdf ;;
    *) echo "unknown step: $1 (steps: ${STEPS[*]})"; exit 1 ;;
  esac
}

# ---- Which steps ----
selected=()
if [ "${1:-}" = "--from" ]; then
  on=0; for s in "${STEPS[@]}"; do [ "$s" = "${2:?--from needs a step name}" ] && on=1; [ $on = 1 ] && selected+=("$s"); done
elif [ $# -gt 0 ]; then
  for s in "${STEPS[@]}"; do for a in "$@"; do [ "$s" = "$a" ] && selected+=("$s"); done; done
else
  selected=("${STEPS[@]}")
fi
[ ${#selected[@]} -gt 0 ] || { echo "no matching step (steps: ${STEPS[*]})"; exit 1; }

# ---- Run ----
mkdir -p Log Clean_Data/Models
echo "Running ${#selected[@]} step(s) on $CORES cores: ${selected[*]}"
for s in "${selected[@]}"; do
  echo "==== $s  $(date '+%F %T')"
  t0=$(date +%s)
  step_cmd "$s" 2>&1 | tee "Log/${s}_$(date +%F).log"
  echo "==== $s done in $(( ($(date +%s) - t0) / 60 )) min"
done
