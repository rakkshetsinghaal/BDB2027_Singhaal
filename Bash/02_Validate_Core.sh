#!/bin/bash
# 02_Validate_Core.sh — reproduce the Blueprint Section 4 reference values (start of every session, and before every push)
# Runs:   Code/00_Validate_Core.R; console output is also saved to Log/validate_core_<date>.log
# Where:  local: run directly on the machine in use (laptop or Quest), no Slurm (Blueprint 8.1)
# Resources: 8 CPUs, 32 GB, ~5 min
# Run:    bash Bash/02_Validate_Core.sh   (from the project root)
set -eo pipefail                                     # no -u: /etc/profile and module scripts read unset variables

if [ -f /etc/profile ] && grep -q "release 8" /etc/redhat-release 2>/dev/null; then
  source /etc/profile                                # Quest: makes `module` available in non-interactive shells
  module purge
  module load R/4.5.1
fi
cd "$(dirname "$0")/.."                              # project root

mkdir -p Log
Rscript Code/00_Validate_Core.R "$@" 2>&1 | tee "Log/validate_core_$(date +%F).log"
