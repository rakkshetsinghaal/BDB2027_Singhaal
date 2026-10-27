# 05_External_Data.R — public external data (nflverse, Grinding the Mocks EDP, CollegeFootballData) through 2025, and the ID crosswalk
# Inputs:  internet (nflreadr; EDP xlsx; CFBD API with CFBD_API_KEY in ~/.Renviron); Clean_Data/players_master.parquet (01)
# Outputs: Raw_Data/External_Data/<source>_<date>.parquet and edp_<date>.xlsx (as downloaded, never modified);
#          Clean_Data/id_crosswalk_<date>.parquet (nfl_id -> gsis_id, pfr_id, cfbd_id) and college_match_review_<date>.parquet
#          (non-exact college matches); hand decisions on that review go in Clean_Data/college_match_decisions.csv
#          (columns nfl_id, cfbd_id; cfbd_id empty = no candidate is the player) and are applied on the next run
# Run:     Rscript Code/05_External_Data.R [refresh]   (needs internet: Quest login node or laptop. Sources already pulled
#          are reused unless 'refresh' is given; the crosswalk is rebuilt from the newest pulls on every run)
suppressPackageStartupMessages(library(nflreadr))

# ---- Pull plan ----
# 2026 embargo (Document/Preregistration.md): no 2026-season data before the Nov 22 freeze; stage 13 pulls 2026 afterwards.
# load_players() and the career columns of load_draft_picks() (to, games, w_av, car_av) are snapshots as of the download
# date, so they already reflect 2026 games: use them for ids and draft slots only, never as outcomes. From 2025 the depth
# charts are daily snapshots (column dt, no season) that run into the 2026 offseason: read only dt <= SEASON_END_2025.
LAST_SEASON <- 2025L
SEASON_END_2025 <- as.Date("2026-02-08")   # Super Bowl LX
NFLVERSE_PULLS <- list(   # f(season) is called once per season so one missing season does not lose the rest
  players        = list(f = function(y) load_players(), seasons = NA),
  rosters_weekly = list(f = load_rosters_weekly, seasons = 2023:LAST_SEASON),
  snap_counts    = list(f = load_snap_counts, seasons = 2013:LAST_SEASON),     # offense_pct / defense_pct per game (PFR ids; from 2013)
  pfr_def_week   = list(f = function(y) load_pfr_advstats(y, stat_type = "def", summary_level = "week"),
                        seasons = 2018:LAST_SEASON),                           # pressures, hurries, sacks (PFR from 2018)
  schedules      = list(f = load_schedules, seasons = 2012:LAST_SEASON),       # head coaches, rest, roof, surface, weather
  injuries       = list(f = load_injuries, seasons = 2023:LAST_SEASON),
  depth_charts   = list(f = load_depth_charts, seasons = 2023:LAST_SEASON),
  draft_picks    = list(f = load_draft_picks, seasons = 2012:LAST_SEASON),     # draft history for the Team Development Index
  participation  = list(f = load_participation, seasons = 2023:LAST_SEASON),   # pass rushers, coverage (FTN-sourced)
  ftn_charting   = list(f = load_ftn_charting, seasons = 2023:LAST_SEASON))    # CC-BY-SA 4.0: derived FTN tables stay share-alike
# CFBD: recruiting classes that reach the 2023-2025 drafts (incl. fifth and COVID years), final college seasons, drafts
CFBD_PULLS <- list(
  cfbd_recruiting   = list(f = function(y) cfbfastR::cfbd_recruiting_player(year = y), seasons = 2016:2022),
  cfbd_season_stats = list(f = function(y) cfbfastR::cfbd_stats_season_player(year = y), seasons = 2019:2024),
  cfbd_draft        = list(f = function(y) cfbfastR::cfbd_draft_picks(year = y), seasons = 2023:2025))
EDP_URL <- "https://grindingthemocks.substack.com/api/v1/file/f462a372-f620-416d-ae4a-215cdab9a505.xlsx"

# ---- Pulls ----
# Returns the path of the newest raw file for one source, downloading it season by season first unless it is cached
pull_source <- function(name, spec, stamp, refresh = FALSE) {
  cached <- latest_path(name)
  if (!refresh && !is.na(cached)) { cat(sprintf("  %-17s cached  %s\n", name, basename(cached))); return(cached) }
  years <- spec$seasons
  parts <- lapply(years, function(y) tryCatch(as.data.table(if (is.na(y)) spec$f() else spec$f(y)), error = function(e) {
    cat(sprintf("  %-17s season %s not available: %s\n", name, y, conditionMessage(e))); NULL }))
  x <- rbindlist(parts, fill = TRUE)
  if (!nrow(x)) stop("05_External_Data: nothing downloaded for ", name, call. = FALSE)
  path <- write_clean(x, name, dir = EXT_DIR, stamp = stamp)
  cat(sprintf("  %-17s %8d rows  %s\n", name, nrow(x), basename(path)))
  path
}

# Returns the path of the newest EDP workbook, downloading it first unless it is cached (the file stays untouched)
pull_edp <- function(stamp, refresh = FALSE) {
  cached <- latest_path("edp", ext = "xlsx")
  if (!refresh && !is.na(cached)) { cat(sprintf("  %-17s cached  %s\n", "edp", basename(cached))); return(cached) }
  path <- file.path(EXT_DIR, sprintf("edp_%s.xlsx", stamp))
  # R's default user agent gets HTTP 403 from Substack, so the file is fetched with curl and a browser agent
  status <- system2("curl", c("-sfL", "-A", shQuote("Mozilla/5.0"), "-o", shQuote(path), shQuote(EDP_URL)))
  if (status != 0L) stop("05_External_Data: EDP download failed (curl exit ", status, ")", call. = FALSE)
  cat(sprintf("  %-17s downloaded  %s\n", "edp", basename(path)))
  path
}

# ---- NFL ID crosswalk (Blueprint 5.6) ----
# Returns one row per competition player with gsis_id and pfr_id: nflverse players first, weekly rosters' gsis_it_id for
# the rest (mostly undrafted players), then PFR ids of drafted players from the draft history
build_nfl_ids <- function(pm, players, rosters, draft_picks) {
  p <- players[!is.na(nfl_id), .(nfl_id = suppressWarnings(as.integer(nfl_id)), gsis_id, pfr_id)][!is.na(nfl_id)]
  # a player appears once per week on the rosters; keep a row that carries a pfr_id where one exists
  r <- unique(rosters[!is.na(gsis_it_id), .(nfl_id = suppressWarnings(as.integer(gsis_it_id)), gsis_id, pfr_id)][
    order(nfl_id, is.na(pfr_id))], by = "nfl_id")
  x <- merge(pm[, .(nfl_id, draft_year, draft_overall_pick)], unique(p, by = "nfl_id"), by = "nfl_id", all.x = TRUE)
  x[, id_source := fifelse(is.na(gsis_id), NA_character_, "players")]
  x[r, on = "nfl_id", `:=`(id_source = fcoalesce(id_source, "rosters"), gsis_id = fcoalesce(gsis_id, i.gsis_id),
                           pfr_id = fcoalesce(pfr_id, i.pfr_id))]
  dp <- draft_picks[, .(draft_year = as.integer(season), draft_overall_pick = as.integer(pick), dp_gsis = gsis_id,
                        dp_pfr = pfr_player_id)]
  x[dp, on = c("draft_year", "draft_overall_pick"), `:=`(dp_gsis = i.dp_gsis, pfr_id = fcoalesce(pfr_id, i.dp_pfr))]
  x[]
}

# ---- College ID match (CFBD athlete id) ----
# Returns a letters-only lower-case name key without suffixes, so "A.J. Smith Jr." and "AJ Smith" share a key
name_key <- function(x) {
  x <- tolower(stringi::stri_trans_general(x, "Latin-ASCII"))
  gsub("[^a-z]", "", gsub("\\b(jr|sr|ii|iii|iv)\\b\\.?", "", x))
}

# Returns one row per competition player with cfbd_id and how it was found. Drafted players match CFBD's draft table on
# year + overall pick (an exact key). The rest match by name key + college (competition college names are mapped to
# CFBD team names through the drafted pairs) in the last two college seasons, then in recruiting classes;
# a same-name hit at another school, or a near name (edit distance <= 2) at the same school, is left for hand review
match_college <- function(pm, draft, stats, rec) {
  x <- pm[, .(nfl_id, display_name, college_name, draft_year, draft_overall_pick, key = name_key(display_name))]
  d <- draft[, .(draft_year = as.integer(year), draft_overall_pick = as.integer(overall), cfbd_id = as.character(college_athlete_id),
                 cfbd_name = name, cfbd_team = college_team)]
  x <- merge(x, d, by = c("draft_year", "draft_overall_pick"), all.x = TRUE)
  x[, method := fifelse(is.na(cfbd_id), NA_character_, "draft_pick")]
  pairs <- x[method %in% "draft_pick", .N, by = .(college_name, cfbd_team)][order(-N)]
  team_map <- unique(pairs, by = "college_name")[, setNames(cfbd_team, college_name)]
  x[, team := name_key(fcoalesce(unname(team_map[college_name]), college_name))]

  pool <- unique(rbind(
    stats[, .(cfbd_id = as.character(athlete_id), cfbd_name = player, cfbd_team = team, year = as.integer(year), pool = "stats")],
    rec[!is.na(athlete_id), .(cfbd_id = as.character(athlete_id), cfbd_name = name, cfbd_team = committed_to,
                              year = as.integer(year), pool = "recruiting")]))
  pool[, `:=`(key = name_key(cfbd_name), team = name_key(cfbd_team))]
  todo <- x[is.na(cfbd_id), .(nfl_id, draft_year, key, team)]
  # college stats count only the two seasons before the draft; a recruiting class can be up to seven years earlier
  in_window <- function(pool, gap) (pool == "stats" & gap %in% 1:2) | (pool == "recruiting" & gap %between% c(3L, 7L))
  cand <- merge(todo, pool, by = "team", allow.cartesian = TRUE, suffixes = c("", ".c"))[
    in_window(pool, draft_year - year)]
  cand[, dist := mapply(function(a, b) adist(a, b)[1L], key, key.c)]
  same_name <- merge(todo, pool[, !"team"], by = "key", allow.cartesian = TRUE, suffixes = c("", ".c"))[
    in_window(pool, draft_year - year)]

  exact <- unique(cand[dist == 0L][order(nfl_id, pool != "stats")], by = "nfl_id")
  exact[, method := fifelse(pool == "stats", "name_college", "name_recruiting")]
  near <- rbind(cand[dist %between% c(1L, 2L), .(nfl_id, cfbd_id, cfbd_name, cfbd_team, pool, dist)],
                same_name[team != name_key(cfbd_team), .(nfl_id, cfbd_id, cfbd_name, cfbd_team, pool, dist = 0)])
  near <- unique(near[!nfl_id %in% exact$nfl_id][order(nfl_id, dist, pool != "stats")], by = c("nfl_id", "cfbd_id"))

  x[exact, on = "nfl_id", `:=`(cfbd_id = i.cfbd_id, cfbd_name = i.cfbd_name, cfbd_team = i.cfbd_team, method = i.method)]
  review <- merge(x[, .(nfl_id, display_name, college_name, draft_year)], near, by = "nfl_id")
  list(ids = x[, .(nfl_id, cfbd_id, cfbd_method = method, name_differs = !is.na(cfbd_name) & key != name_key(cfbd_name))],
       review = review)
}

# Returns the latest season in a raw table, read from season, year or the "YYYY_" prefix of a game id (NA if it has none)
max_season <- function(d) {
  col <- intersect(c("season", "year"), names(d))
  gid <- intersect(c("game_id", "nflverse_game_id"), names(d))
  s <- c(if (length(col)) as.integer(d[[col[1]]]), if (length(gid)) suppressWarnings(as.integer(substr(d[[gid[1]]], 1, 4))))
  if (length(s) && any(!is.na(s))) max(s, na.rm = TRUE) else NA_integer_
}

# Returns a named list of TRUE/FALSE checks on the raw pulls and the crosswalk
check_external <- function(raw, x, edp, pm) {
  seasons_max <- vapply(raw[setdiff(names(raw), "players")], max_season, 1L)
  dc_last <- max(as.Date(substr(raw$depth_charts$dt, 1, 10)), na.rm = TRUE)
  list(
    "every season-level pull dated, none after 2025 (2026 embargo)" = !anyNA(seasons_max) && all(seasons_max <= LAST_SEASON),
    "2025 depth-chart snapshots end before the 2026 season (Aug 2026)" = dc_last < as.Date("2026-08-01"),
    "crosswalk: one row per competition player" = nrow(x) == nrow(pm) && !anyDuplicated(x$nfl_id),
    "crosswalk: gsis_id for >= 505 of 510 players" = sum(!is.na(x$gsis_id)) >= 505L,
    "crosswalk: gsis_id unique" = !anyDuplicated(na.omit(x$gsis_id)),
    "crosswalk: draft history agrees on gsis_id" = x[!is.na(dp_gsis) & !is.na(gsis_id), all(dp_gsis == gsis_id)],
    "EDP: nfl_id covers >= 400 of 510 players (blueprint 413)" = uniqueN(intersect(edp$nfl_id, x$nfl_id)) >= 400L,
    "CFBD: every drafted player matched on year + overall pick" = sum(x$cfbd_method %in% "draft_pick") == pm[!is.na(draft_overall_pick), .N],
    "CFBD: cfbd_id unique" = !anyDuplicated(na.omit(x$cfbd_id)))
}

# ---- Run ----
if (sys.nframe() == 0L) {
  source("Code/Helpers/01_Core_Functions.R"); source("Code/Helpers/03_Io_Functions.R")
  refresh <- "refresh" %in% commandArgs(trailingOnly = TRUE)
  stamp <- format(Sys.Date())
  if (!nzchar(Sys.getenv("CFBD_API_KEY"))) stop("05_External_Data: CFBD_API_KEY is not set in ~/.Renviron", call. = FALSE)
  pm <- read_clean("players_master")

  cat("05_External_Data pulls (data via nflverse, CC-BY 4.0; CollegeFootballData; Grinding the Mocks):\n")
  paths <- c(Map(pull_source, names(NFLVERSE_PULLS), NFLVERSE_PULLS, stamp, refresh),
             Map(pull_source, names(CFBD_PULLS), CFBD_PULLS, stamp, refresh))
  edp <- as.data.table(readxl::read_excel(pull_edp(stamp, refresh)))
  raw <- lapply(paths, function(p) as.data.table(arrow::read_parquet(p)))

  x <- build_nfl_ids(pm, raw$players, raw$rosters_weekly, raw$draft_picks)
  col <- match_college(pm, raw$cfbd_draft, raw$cfbd_season_stats, raw$cfbd_recruiting)
  x <- merge(x, col$ids, by = "nfl_id")
  # hand-review decisions: one row per reviewed player, cfbd_id left empty when no candidate is the player
  dec_path <- file.path(CLEAN_DIR, "college_match_decisions.csv")
  if (file.exists(dec_path)) {
    dec <- fread(dec_path, colClasses = c(nfl_id = "integer", cfbd_id = "character"))[, cfbd_id := fcoalesce(cfbd_id, "")]
    x[dec[nzchar(cfbd_id)], on = "nfl_id", `:=`(cfbd_id = i.cfbd_id, cfbd_method = "hand_review")]
    x[dec[!nzchar(cfbd_id)], on = "nfl_id", `:=`(cfbd_id = NA_character_, cfbd_method = "hand_rejected")]
    col$review <- col$review[!nfl_id %in% dec$nfl_id]
  }
  cat("05_External_Data checks:\n"); report_checks(check_external(raw, x, edp, pm), "05_External_Data")
  tab <- function(v) paste(names(table(v, useNA = "ifany")), table(v, useNA = "ifany"), collapse = " | ")
  cat("  gsis_id by source:", tab(x$id_source), "· pfr_id:", sum(!is.na(x$pfr_id)), "of", nrow(x), "\n")
  cat("  cfbd_id by method:", tab(x$cfbd_method), "· pick matches whose names differ:", sum(x$name_differs), "\n")
  cat("  hand review:", uniqueN(col$review$nfl_id), "players with", nrow(col$review), "candidates;",
      x[is.na(cfbd_id) & is.na(cfbd_method), .N], "players with no candidate\n")
  write_clean(x[, .(nfl_id, gsis_id, pfr_id, cfbd_id, id_source, cfbd_method)], "id_crosswalk", stamp = stamp)
  write_clean(col$review, "college_match_review", stamp = stamp)
}
