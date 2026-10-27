#!/bin/bash
# 01_Setup_Environment.sh — one-time project setup per machine: folders, data permissions, R packages (renv), CmdStan, torch
# Runs:   no Code/ script; the R blocks below. Three modes, run in this order on Quest:
#           packages  login node (needs internet): renv + CRAN binaries, cmdstanr, libtorch, CmdStan source download
#           cmdstan   CPU-heavy (~20 min on 2 cores): builds the downloaded CmdStan
#           check     either node: smoke tests (arrow round-trip, brms/cmdstanr tiny fit, torch tensor), renv snapshot
#           torch-container  login node (needs internet, ~15 min): Ubuntu 24.04 R 4.5.1 container (SingularityCE) with torch, data.table and
#                     arrow for the RL ghost (Code/08), because libtorch needs glibc >= 2.29 and Quest (RHEL 8) has 2.28
# Where:  Quest. On the laptop, run the same R steps in an R session from the project root (no module lines)
# Resources: run directly on the machine in use (no Slurm; each mode < 1 h); cmdstan mode uses 2 cores, < 6 GB
# R reads the project .Rprofile at startup, which activates renv and sets the binary CRAN repo.
# Run:    bash Bash/01_Setup_Environment.sh packages
#         bash Bash/01_Setup_Environment.sh cmdstan
#         bash Bash/01_Setup_Environment.sh check
#         bash Bash/01_Setup_Environment.sh torch-container
set -eo pipefail                                     # no -u: /etc/profile and module scripts read unset variables
MODE="${1:-packages}"

source /etc/profile                                  # makes `module` available in non-interactive shells
module purge
module load R/4.5.1 cmake/3.30.5-gcc-8.5.0           # cmake builds the libraries some packages bundle (e.g. libuv in fs)
cd "$(dirname "$0")/.."                              # project root

# ~/.R/Makevars sets LDFLAGS to an old RHEL7 library path that breaks source builds; skip it for this project
export R_MAKEVARS_USER=/dev/null

mkdir -p Clean_Data/Models Output/Figures Output/Models Output/Boot Output/SBC Output/Predictions Log
chmod 700 Raw_Data Clean_Data Output                 # competition data: readable only by the owner (Blueprint 5.7)

case "$MODE" in
packages)
# first run only: bootstrap renv without .Rprofile (which sources renv/activate.R, not yet written)
if [ ! -f renv/activate.R ]; then
Rscript --no-init-file - <<'EOF'
repo <- "https://packagemanager.posit.co/cran/__linux__/centos8/latest"
if (!requireNamespace("renv", quietly = TRUE)) install.packages("renv", repos = repo)
renv::init(bare = TRUE, restart = FALSE)
EOF
fi
Rscript - <<'EOF'
if (file.exists("renv.lock")) renv::restore(prompt = FALSE)

pkgs <- c("data.table", "arrow", "duckdb", "readxl", "dplyr", "tidyr", "stringr", "ggplot2", "patchwork",
          "nflreadr", "cfbfastR", "lme4", "mgcv", "boot", "xgboost", "brms", "posterior", "bayesplot",
          "targets", "tarchetypes", "crew", "qs2", "torch", "here", "glue", "fs", "quarto", "visNetwork")
# Left out until the figures (week 7): nflplotR needs magick (ImageMagick) and gganimate needs sf (GDAL, udunits) via
# transformr; their binaries link system libraries Quest lacks. Render those on the laptop or with Quest's modules then
# Posit's RHEL 8 binaries of these link system libraries Quest lacks (fs: libuv.so.1), so build them from source
SOURCE_PKGS <- c("fs", "igraph")                     # igraph (needed by targets): binary wants libglpk
need <- setdiff(SOURCE_PKGS, rownames(installed.packages()))
if (length(need)) renv::install(need, type = "source", prompt = FALSE)
# arrow 26 has no RHEL 8 binary (its source build compiles all of libarrow for hours); 23.0.1.2 does, and matches the laptop
if (!requireNamespace("arrow", quietly = TRUE)) renv::install("arrow@23.0.1.2", prompt = FALSE)
renv::install(setdiff(pkgs, rownames(installed.packages())), prompt = FALSE)
renv::install("cmdstanr", repos = c("https://stan-dev.r-universe.dev", getOption("repos")), prompt = FALSE)

# libtorch is a download, not a build: do it here where there is internet
if (!torch::torch_is_installed()) torch::install_torch()

# fetch the CmdStan release now, so the cmdstan mode also works on a node without internet
dir.create("~/.cmdstan", showWarnings = FALSE)
rel <- jsonlite::fromJSON("https://api.github.com/repos/stan-dev/cmdstan/releases/latest")
tgz <- grep("^cmdstan-[0-9.]+\\.tar\\.gz$", rel$assets$name, value = TRUE)[1]
dest <- file.path(path.expand("~/.cmdstan"), tgz)
if (!file.exists(dest)) download.file(rel$assets$browser_download_url[rel$assets$name == tgz], dest, mode = "wb")
cat("CmdStan release downloaded:", dest, "\n")

targets::tar_config_set(store = "Clean_Data/Targets_Store")   # pipeline objects are processed data: keep them in Clean_Data
EOF
;;
cmdstan)
Rscript - <<'EOF'
tgz <- tail(sort(Sys.glob(path.expand("~/.cmdstan/cmdstan-*.tar.gz"))), 1)
stopifnot("run the packages mode first" = length(tgz) == 1)
cmdstanr::install_cmdstan(release_file = tgz, cores = 2, overwrite = TRUE)   # login nodes cap a user at 6 GB: 4 jobs get OOM-killed
EOF
;;
check)
Rscript - <<'EOF'
set.seed(2027)
f <- tempfile(fileext = ".parquet")
arrow::write_parquet(data.frame(x = 1:3), f); stopifnot(nrow(arrow::read_parquet(f)) == 3)
cat("arrow ok\n")
fit <- brms::brm(y ~ x, data = data.frame(x = rnorm(50), y = rnorm(50)), backend = "cmdstanr",
                 chains = 2, iter = 500, refresh = 0, seed = 2027)
stopifnot(all(brms::rhat(fit) < 1.05))
cat("brms + cmdstanr ok (CmdStan", as.character(cmdstanr::cmdstan_version()), ")\n")
# torch's libtorch/lantern need glibc >= 2.29; Quest (RHEL 8) has 2.28, so torch is reported, not required, here
ok <- tryCatch(all(dim(torch::torch_randn(2, 2)) == c(2, 2)), error = function(e) FALSE)
cat(if (ok) "torch ok\n" else "torch NOT usable on this machine (needs glibc >= 2.29): run the RL ghost elsewhere\n")
renv::snapshot(prompt = FALSE)
EOF
;;
torch-container)
# The container keeps its own package library (Ubuntu builds); the project's renv (RHEL builds) is skipped with --no-init-file
SIF="$HOME/containers/r-torch_4.5.1.sif"
TORCH_LIB="$HOME/R/torch-container/4.5"
# Quest's apptainer/1.1.9 module cannot start containers (setuid starter without the setuid bit, no squashfuse); SingularityCE can
module load singularityce/4.3.1-gcc-8.5.0
export SINGULARITY_CACHEDIR="/scratch/$USER/singularity_cache"   # image layers are large: keep them out of home
mkdir -p "$SINGULARITY_CACHEDIR" "$(dirname "$SIF")" "$TORCH_LIB"
[ -f "$SIF" ] || singularity pull "$SIF" docker://rocker/r-ver:4.5.1
singularity exec --env R_LIBS_USER="$TORCH_LIB" "$SIF" Rscript --no-init-file - <<'EOF'
options(repos = c(CRAN = "https://packagemanager.posit.co/cran/__linux__/noble/latest"))   # Ubuntu 24.04 binaries
lib <- Sys.getenv("R_LIBS_USER")
need <- setdiff(c("torch", "data.table", "arrow"), rownames(installed.packages(lib.loc = lib)))
if (length(need)) install.packages(need, lib = lib)
if (!torch::torch_is_installed()) torch::install_torch()
EOF
# libtorch only loads in a new R session after install_torch(), so the smoke test runs in a second one
singularity exec --env R_LIBS_USER="$TORCH_LIB" "$SIF" Rscript --no-init-file - <<'EOF'
torch::torch_set_num_threads(2)
stopifnot(all(dim(torch::torch_randn(2, 2)) == c(2, 2)))
cat("torch ok in container: torch", as.character(packageVersion("torch")), "| R", R.version.string, "\n")
EOF
;;
*) echo "unknown mode: $MODE (use packages, cmdstan, check or torch-container)"; exit 1 ;;
esac
