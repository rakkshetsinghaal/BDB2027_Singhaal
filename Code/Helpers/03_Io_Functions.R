# 03_Io_Functions.R — shared paths, Parquet read/write in Clean_Data/, dated external files, and integrity-check reporting for the stage scripts
# Inputs:  none (function definitions only)
# Outputs: none (sourced by the stage scripts in Code/ and by _targets.R, after 01_Core_Functions.R)
# Run:     source("Code/Helpers/03_Io_Functions.R")
suppressPackageStartupMessages({ library(data.table); library(arrow) })

RAW_DIR <- "Raw_Data/NFL_Data"
EXT_DIR <- "Raw_Data/External_Data"
CLEAN_DIR <- "Clean_Data"
SEASONS <- 2023:2025

# ---- Parquet feature store ----
# Returns the file path written (so a targets file target can track it); a stamp (download date) is appended to the name
write_clean <- function(x, name, dir = CLEAN_DIR, stamp = NULL) {
  path <- file.path(dir, paste0(paste(c(name, stamp), collapse = "_"), ".parquet"))
  write_parquet(as.data.frame(x), path)
  invisible(path)
}

# Returns the named Clean_Data table as a data.table
read_clean <- function(name, dir = CLEAN_DIR) as.data.table(read_parquet(file.path(dir, paste0(name, ".parquet"))))

# Returns a Parquet file as a data.table (for targets file targets, which hold paths)
read_parquet_dt <- function(path) as.data.table(read_parquet(path))

# ---- Dated external files ----
# Returns the path of the newest <name>_<YYYY-MM-DD>.<ext> in dir, or NA if there is none
latest_path <- function(name, dir = EXT_DIR, ext = "parquet") {
  f <- list.files(dir, pattern = sprintf("^%s_\\d{4}-\\d{2}-\\d{2}\\.%s$", name, ext), full.names = TRUE)
  if (length(f)) max(f) else NA_character_   # ISO dates sort as text
}

# Returns the newest dated version of a table as a data.table (stops if none has been pulled yet)
read_latest <- function(name, dir = EXT_DIR) {
  path <- latest_path(name, dir)
  if (is.na(path)) stop("no dated file for '", name, "' in ", dir, " (run Code/05_External_Data.R)", call. = FALSE)
  read_parquet_dt(path)
}

# ---- Integrity checks ----
# Returns the checks invisibly after printing each one; stops if any failed so bad data never reach later stages
report_checks <- function(checks, stage) {
  for (nm in names(checks)) cat(sprintf("  [%s] %s\n", if (isTRUE(checks[[nm]])) "ok" else "FAIL", nm))
  failed <- names(checks)[!vapply(checks, isTRUE, logical(1))]
  if (length(failed)) stop(stage, ": ", length(failed), " check(s) failed: ", paste(failed, collapse = "; "), call. = FALSE)
  invisible(checks)
}
