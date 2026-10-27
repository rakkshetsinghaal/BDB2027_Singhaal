# 01_Ingest_Data.R — read the 9 competition CSVs, check them against Blueprint 5.1/5.3, save Parquet copies
# Inputs:  Raw_Data/NFL_Data/*.csv (game tracking is read by stage 03, not here)
# Outputs: Clean_Data/players_master.parquet, games.parquet, player_play.parquet, combine_tracking.parquet
# Run:     Rscript Code/01_Ingest_Data.R   (from the project root; or through Bash/03_Run_Pipeline.sh)

# ---- Expected sizes (Blueprint 5.1, 5.2) ----
EXPECTED_ROWS <- c(players = 510L, combine = 510L, careers = 510L, games = 1002L, pplay = 314197L, ctrack = 463189L)
EXPECTED_UDFA <- 127L

# ---- Integrity checks ----
# Returns a named list of TRUE/FALSE checks on the list built by read_competition()
check_competition <- function(comp) {
  rows <- c(players = nrow(comp$players), combine = nrow(comp$combine), careers = nrow(comp$careers),
            games = nrow(comp$games), pplay = nrow(comp$pplay), ctrack = nrow(comp$ctrack))
  checks <- setNames(as.list(rows == EXPECTED_ROWS[names(rows)]),
                     sprintf("rows %s = %d (got %d)", names(rows), EXPECTED_ROWS[names(rows)], rows))
  # pplay is inner-joined to games and players inside read_competition(), so a full row count also proves both joins matched
  c(checks, list(
    "unique nfl_id in players, combine, careers" = !anyDuplicated(comp$players$nfl_id) &&
      !anyDuplicated(comp$combine$nfl_id) && !anyDuplicated(comp$careers$nfl_id),
    "unique game_id in games" = !anyDuplicated(comp$games$game_id),
    "unique game_id x play_id x nfl_id in player_play" = !anyDuplicated(comp$pplay, by = KEYS),
    "combine tracking players all in players.csv" = all(na.omit(comp$ctrack$nfl_id) %in% comp$players$nfl_id),
    "season types within PRE/REG/POST (trap 4)" = all(comp$games$season_type %in% c("PRE", "REG", "POST")),
    "player_play rookie season index yr >= 1 (trap 5)" = all(comp$pplay$yr >= 1L),
    "UDFAs = 127, coded as pick 300 (trap 12)" = sum(is.na(comp$players$draft_overall_pick)) == EXPECTED_UDFA &&
      all(comp$players[is.na(draft_overall_pick), logpick] == log(300)),
    "combine BALL rows only in WR/TE drills (trap 8)" =
      all(comp$ctrack[entity_type == "BALL", unique(drill_type)] %in% c("SKILL_DRILLS_WR", "SKILL_DRILLS_TE"))
  ))
}

# Returns the competition list from read_competition() after every check has passed (stops otherwise)
ingest_competition <- function(dir) {
  comp <- read_competition(dir)
  cat("01_Ingest_Data checks:\n"); report_checks(check_competition(comp), "01_Ingest_Data")
  comp
}

# ---- Players master ----
# Returns one row per player: draft metadata, position group, log pick, official Combine numbers and career totals
build_players_master <- function(comp) {
  pm <- merge(comp$players, comp$combine[, !"draft_year"], by = "nfl_id", all.x = TRUE)
  merge(pm, comp$careers, by = "nfl_id", all.x = TRUE)
}

# ---- Run ----
if (sys.nframe() == 0L) {
  source("Code/Helpers/01_Core_Functions.R"); source("Code/Helpers/03_Io_Functions.R")
  comp <- ingest_competition(RAW_DIR)
  cat("  position groups:", paste(names(table(comp$players$grp, useNA = "ifany")), table(comp$players$grp, useNA = "ifany"),
                                  sep = " ", collapse = " | "), "(NA = RB/LB/FB, outside the study)\n")
  write_clean(build_players_master(comp), "players_master")
  write_clean(comp$games, "games")
  write_clean(comp$pplay, "player_play")
  write_clean(comp$ctrack, "combine_tracking")
  cat("01_Ingest_Data: wrote players_master, games, player_play, combine_tracking to", CLEAN_DIR, "\n")
}
