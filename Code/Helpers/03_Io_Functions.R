# 03_Io_Functions.R — shared paths, Parquet read/write in Clean_Data/, dated external files, integrity-check reporting, and the
# .qmd -> .ipynb conversion of the Kaggle notebook
# Inputs:  none (function definitions only)
# Outputs: none (sourced by the stage scripts in Code/, after 01_Core_Functions.R)
# Run:     source("Code/Helpers/03_Io_Functions.R")
suppressPackageStartupMessages({ library(data.table); library(arrow) })

RAW_DIR <- "Raw_Data/NFL_Data"
EXT_DIR <- "Raw_Data/External_Data"
CLEAN_DIR <- "Clean_Data"
SEASONS <- 2023:2025

# ---- Parquet feature store ----
# Returns the file path written; a stamp (download date) is appended to the name
write_clean <- function(x, name, dir = CLEAN_DIR, stamp = NULL) {
  path <- file.path(dir, paste0(paste(c(name, stamp), collapse = "_"), ".parquet"))
  write_parquet(as.data.frame(x), path)
  invisible(path)
}

# Returns the named Clean_Data table as a data.table
read_clean <- function(name, dir = CLEAN_DIR) as.data.table(read_parquet(file.path(dir, paste0(name, ".parquet"))))

# Returns a Parquet file as a data.table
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

# ---- Kaggle notebook ----
# Returns the path written: an output-free R Jupyter notebook (.ipynb) made from a knitr .qmd, one code cell per {r} chunk
# and one markdown cell per text block (front matter becomes the title cell; HTML comments are dropped), for Kaggle import
qmd_to_ipynb <- function(qmd, ipynb) {
  l <- readLines(qmd)
  fm <- which(l == "---")[1:2]
  title <- sub('^title: "(.*)"$', "\\1", grep("^title:", l[fm[1]:fm[2]], value = TRUE))
  l <- c(paste("#", title), "", l[-(fm[1]:fm[2])])
  com <- cumsum(grepl("^<!--", l)) - cumsum(c(FALSE, head(grepl("^-->", l), -1)))
  l <- l[com == 0]
  cells <- list(); buf <- character(); type <- "markdown"
  flush <- function() {
    while (length(buf) && !nzchar(trimws(buf[1]))) buf <<- buf[-1]
    while (length(buf) && !nzchar(trimws(buf[length(buf)]))) buf <<- head(buf, -1)
    if (length(buf)) {
      cell <- list(cell_type = type, metadata = setNames(list(), character()),
                   source = as.list(paste0(buf, c(rep("\n", length(buf) - 1L), ""))))
      if (type == "code") cell <- c(cell, list(execution_count = NULL, outputs = list()))
      cells[[length(cells) + 1L]] <<- cell
    }
    buf <<- character()
  }
  for (x in l) {
    if (grepl("^```\\{r", x)) { flush(); type <- "code"; next }
    if (type == "code" && grepl("^```\\s*$", x)) { flush(); type <- "markdown"; next }
    buf <- c(buf, x)
  }
  flush()
  nb <- list(cells = cells, nbformat = 4L, nbformat_minor = 5L,
             metadata = list(kernelspec = list(display_name = "R", language = "R", name = "ir"),
                             language_info = list(name = "R")))
  writeLines(jsonlite::toJSON(nb, auto_unbox = TRUE, null = "null", pretty = TRUE), ipynb)
  invisible(ipynb)
}
