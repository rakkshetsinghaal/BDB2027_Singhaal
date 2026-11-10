#!/bin/bash
# 03_Run_Pipeline.sh — build or update the targets pipeline (only stages whose inputs changed are re-run)
# Runs:   _targets.R through targets::tar_make() (data stages Code/01–07 and 10–11; run Code/05_External_Data.R first, it
#         needs internet; the model stages run standalone in the order listed in _targets.R); log in Log/pipeline_<date>.log
# Where:  local: run directly on the machine in use (laptop or Quest), no Slurm (Blueprint 8.1)
# Resources: 8 CPUs, 32 GB, ~10 min from scratch (4 crew workers)
# Run:    bash Bash/03_Run_Pipeline.sh   (from the project root)
set -eo pipefail                                     # no -u: /etc/profile and module scripts read unset variables

if [ -f /etc/profile ] && grep -q "release 8" /etc/redhat-release 2>/dev/null; then
  source /etc/profile                                # Quest: makes `module` available in non-interactive shells
  module purge
  module load R/4.5.1
fi
cd "$(dirname "$0")/.."                              # project root

mkdir -p Log
Rscript -e 'targets::tar_make()' 2>&1 | tee "Log/pipeline_$(date +%F).log"
