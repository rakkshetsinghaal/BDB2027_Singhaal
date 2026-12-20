#!/bin/bash
# 01_Setup_Environment.sh — one-time setup of a local machine: project folders, the R packages pinned in renv.lock,
# CmdStan (for brms) and libtorch (for the RL ghost), then smoke tests
# Runs:   no Code/ script; the R blocks below. Needs internet. Requirements: R 4.5, a C++ toolchain (Rtools on Windows,
#         Xcode command-line tools on macOS, build-essential on Linux), curl, and Quarto 1.6 for the notebook and
#         writeup steps; TinyTeX (LaTeX) for the writeup PDF, installed below when no LaTeX is found
# Resources: one-time, ~30-60 min (most of it compiling CmdStan; ~4 GB RAM)
# Run:    bash Bash/01_Setup_Environment.sh   (from the project root; on Windows from Git Bash)
set -euo pipefail
cd "$(dirname "$0")/.."                              # project root
mkdir -p Raw_Data/NFL_Data Raw_Data/External_Data Clean_Data/Models Log \
         Output/Figures Output/Models Output/Boot Output/SBC Output/Predictions

# R reads the project .Rprofile at startup, which activates renv (and installs renv itself on first use)
Rscript - <<'EOF'
renv::restore(prompt = FALSE)
cores <- max(1L, parallel::detectCores() - 1L)
if (is.null(cmdstanr::cmdstan_version(error_on_NA = FALSE))) cmdstanr::install_cmdstan(cores = cores)
if (!torch::torch_is_installed()) torch::install_torch()
EOF

# LaTeX for the write-up PDF (step 'writeup'): TinyTeX through Quarto when no xelatex is on the PATH
if ! command -v xelatex > /dev/null && command -v quarto > /dev/null; then quarto install tinytex --no-prompt; fi

# smoke tests in a new session (libtorch loads only in a session started after install_torch())
Rscript - <<'EOF'
set.seed(2027)
f <- tempfile(fileext = ".parquet")
arrow::write_parquet(data.frame(x = 1:3), f); stopifnot(nrow(arrow::read_parquet(f)) == 3)
cat("arrow ok\n")
fit <- brms::brm(y ~ x, data = data.frame(x = rnorm(50), y = rnorm(50)), backend = "cmdstanr",
                 chains = 2, iter = 500, refresh = 0, seed = 2027)
stopifnot(all(brms::rhat(fit) < 1.05))
cat("brms + cmdstanr ok (CmdStan", as.character(cmdstanr::cmdstan_version()), ")\n")
stopifnot(all(dim(torch::torch_randn(2, 2)) == c(2, 2)))
cat("torch ok\n")
if (!nzchar(Sys.getenv("CFBD_API_KEY")))
  cat("Note: CFBD_API_KEY is not set. Add a free key from collegefootballdata.com to ~/.Renviron before the 'external' step.\n")
EOF
echo "Setup done. Put the 9 competition CSVs in Raw_Data/NFL_Data/, then run: bash Bash/02_Run_All.sh"
