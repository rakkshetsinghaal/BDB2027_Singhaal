#!/bin/bash
# 07_Ghost_RL_Slurm.sh — calibrated RL ghost on Slurm: train 3 seeds in parallel on the extracted 3-cone course, then the
# acceptance test against the deterministic baseline (Blueprint 6.2d)
# Why Slurm: the login node caps a user at 4 cores and 6 GB (measured Nov 9), so the local sequential run
#   (Bash/05_Ghost_RL_Local.sh) would contend with everything else; the user authorized Slurm on Nov 9 when local
#   caps block the work. Runs in the torch container (libtorch needs glibc >= 2.29; Quest RHEL 8 has 2.28).
# Runs:   Code/08_Ghost_RL.R train <seed> for seeds 1-3 in parallel (2 torch threads each), then calibrate (~1-2 h)
# Submit: sbatch Bash/07_Ghost_RL_Slurm.sh (from the project root, after stage 07) · monitor: squeue -u $USER
#SBATCH --account=p32731
#SBATCH --partition=short
#SBATCH --time=04:00:00
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=8
#SBATCH --mem=16G
#SBATCH --job-name=bdb_ghost_rl
#SBATCH --output=Log/%x_%j.out

module purge
module load singularityce/4.3.1-gcc-8.5.0
cd /gpfs/projects/p32731/BDB2027_Singhaal   # the container binds /gpfs/projects; the /projects alias does not exist inside it
RUN="singularity exec --bind /gpfs/projects --env R_LIBS_USER=$HOME/R/torch-container/4.5 $HOME/containers/r-torch_4.5.1.sif"
for seed in 1 2 3; do
  $RUN Rscript --no-init-file Code/08_Ghost_RL.R train "$seed" > "Log/ghost_rl_seed${seed}_$(date +%F).log" 2>&1 &
done
wait
$RUN Rscript --no-init-file Code/08_Ghost_RL.R calibrate
