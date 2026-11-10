#!/bin/bash
# 04_SBC_Local.sh — simulation-based calibration of the growth model (Blueprint 6.7g): 100 synthetic-panel refits, run LOCALLY
# LAPTOP FALLBACK for Bash/06_SBC_Slurm.sh (the Quest login-node caps of 4 cores / 6 GB make this script Slurm work
#   there; measured Nov 9). The SBC runs as ONE R process (compile Stan once, forked workers share the binary), and
#   each panel checkpoints to Output/SBC/panels/ so an interrupted run resumes. Simulated panels sample ~5x slower
#   than the real fit (Nov 9), so expect ~4-8 h at 5 workers on a laptop.
# Runs:   Code/09_Development_Models.R sbc 100 5, then sbc_summary
# Run:    bash Bash/04_SBC_Local.sh (from the project root, after 09 growth); log in Log/sbc_<date>.log
set -euo pipefail
module load R/4.5.1 2>/dev/null || true
mkdir -p Log Output/SBC
Rscript Code/09_Development_Models.R sbc 100 5 > "Log/sbc_$(date +%F).log" 2>&1
Rscript Code/09_Development_Models.R sbc_summary
