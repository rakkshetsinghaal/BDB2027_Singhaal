#!/bin/bash
# 06_SBC_Slurm.sh — simulation-based calibration of the growth model (Blueprint 6.7g): 100 synthetic-panel refits on Slurm
# Why Slurm: the login node caps a user at 4 cores and 6 GB (measured Nov 9), which stretched the local run
#   (Bash/04_SBC_Local.sh) past its ~2 h estimate and killed concurrent compiles; the user authorized Slurm on Nov 9
#   when local caps block the work. One node job, not an array: the Stan model compiles once and forked workers share it.
# Runs:   Code/09_Development_Models.R sbc 100 14, then sbc_summary. Simulated panels sample ~5x slower than the real
#         one (measured Nov 9), so the job needs the full 4 h; each panel checkpoints to Output/SBC/panels/, and a
#         resubmit resumes from what is on disk
# Submit: sbatch Bash/06_SBC_Slurm.sh (from the project root, after 09 growth) · monitor: squeue -u $USER
#SBATCH --account=p32731
#SBATCH --partition=short
#SBATCH --time=04:00:00
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=16
#SBATCH --mem=32G
#SBATCH --job-name=bdb_sbc
#SBATCH --output=Log/%x_%j.out

module purge
module load R/4.5.1
cd /projects/p32731/BDB2027_Singhaal
Rscript Code/09_Development_Models.R sbc 100 14
Rscript Code/09_Development_Models.R sbc_summary
