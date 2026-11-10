#!/bin/bash
# 05_Ghost_RL_Local.sh — calibrated RL ghost: train 3 seeds on the extracted 3-cone course, then the acceptance test, LOCALLY
# Why local, not Slurm: one 788-update run timed at 37.5 min (Oct 27); 3 seeds sequentially is ~2-3 h, under the 4 h
#   local limit (Blueprint 8.1). Seeds run one at a time to stay inside the login node's 6 GB user cap.
# Runs:   Code/08_Ghost_RL.R train <seed> for seeds 1-3, then calibrate, inside the torch container
#   (libtorch needs glibc >= 2.29; Quest RHEL 8 has 2.28 — container from Bash/01_Setup_Environment.sh torch-container)
# Run:    bash Bash/05_Ghost_RL_Local.sh (from the project root, after stage 07); logs in Log/ghost_rl_seed<k>_<date>.log
set -euo pipefail
module load singularityce/4.3.1-gcc-8.5.0 2>/dev/null || true
RUN="singularity exec --bind /gpfs/projects --env R_LIBS_USER=$HOME/R/torch-container/4.5 $HOME/containers/r-torch_4.5.1.sif"
mkdir -p Log Clean_Data/Models Output/Models
for seed in 1 2 3; do
  $RUN Rscript --no-init-file Code/08_Ghost_RL.R train "$seed" > "Log/ghost_rl_seed${seed}_$(date +%F).log" 2>&1
done
$RUN Rscript --no-init-file Code/08_Ghost_RL.R calibrate 2>&1 | tee "Log/ghost_rl_calibrate_$(date +%F).log"
