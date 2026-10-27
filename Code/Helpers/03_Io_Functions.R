# 03_Io_Functions.R — shared paths, Parquet read/write in Clean_Data/, and integrity-check reporting for the stage scripts
# Inputs:  none (function definitions only)
# Outputs: none (sourced by the stage scripts in Code/ and by _targets.R, after 01_Core_Functions.R)
# Run:     source("Code/Helpers/03_Io_Functions.R")
suppressPackageStartupMessages({ library(data.table); library(arrow) })

RAW_DIR <- "Raw_Data/NFL_Data"
CLEAN_DIR <- "Clean_Data"
SEASONS <- 2023:2025

# ---- Parquet feature store ----
# Returns the file path written (so a targets file target can track it)
write_clean <- function(x, name, dir = CLEAN_DIR) {
  path <- file.path(dir, paste0(name, ".parquet"))
  write_parquet(as.data.frame(x), path)
  invisible(path)
}

# Returns the named Clean_Data table as a data.table
read_clean <- function(name, dir = CLEAN_DIR) as.data.table(read_parquet(file.path(dir, paste0(name, ".parquet"))))

# ---- Integrity checks ----
# Returns the checks invisibly after printing each one; stops if any failed so bad data never reach later stages
report_checks <- function(checks, stage) {
  for (nm in names(checks)) cat(sprintf("  [%s] %s\n", if (isTRUE(checks[[nm]])) "ok" else "FAIL", nm))
  failed <- names(checks)[!vapply(checks, isTRUE, logical(1))]
  if (length(failed)) stop(stage, ": ", length(failed), " check(s) failed: ", paste(failed, collapse = "; "), call. = FALSE)
  invisible(checks)
}
