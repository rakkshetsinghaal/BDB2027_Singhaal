# 06_Player_Tables.R — regular-season player aggregates per week, season, half and career, with split-half reliability
# Inputs:  Clean_Data/plays.parquet (04); Clean_Data/id_crosswalk_<date>.parquet and Raw_Data/External_Data/snap_counts_<date>,
#          pfr_def_week_<date>.parquet (05, newest dated files)
# Outputs: Clean_Data/player_week, player_season, player_half, player_career, reliability (.parquet)
# Run:     Rscript Code/06_Player_Tables.R   (from the project root; or through Bash/03_Run_Pipeline.sh)

# ---- Small summaries (NA, not NaN, when a player has no values) ----
# Returns the mean of the non-missing values, or NA
mean_na <- function(v) { v <- v[!is.na(v)]; if (length(v)) mean(v) else NA_real_ }
# Returns the standard error of the mean of the non-missing values, or NA with fewer than two
se_na <- function(v) { v <- v[!is.na(v)]; if (length(v) > 1L) sd(v) / sqrt(length(v)) else NA_real_ }
# Returns the 95th percentile of the non-missing values (Blueprint 6.3 top speed), or NA
q95_na <- function(v) { v <- v[!is.na(v)]; if (length(v)) unname(quantile(v, 0.95)) else NA_real_ }

# ---- Aggregates ----
# Returns one row per player and period in `by`: volume, burst on relevant snaps (raw, cell-adjusted, over expected) with
# standard errors, top speed, motor, own penalties and the pass-rush / pass-protection / route counts
agg_player <- function(X, by) {
  X[, .(plays = .N, games = uniqueN(game_id), tracked = sum(has_track),
        n_burst = sum(rel & !is.na(burst)),
        burst = mean_na(burst[rel]), burst_se = se_na(burst[rel]),
        burst_cell = mean_na(burst_cell), burst_oe = mean_na(burst_oe), burst_oe_se = se_na(burst_oe),
        top_speed = q95_na(smax),
        n_motor = sum(!is.na(mres)), motor = mean_na(mres),   # shrinkage and reliability weighting come in stage 10
        pen_pre = sum(pen_pre), pen_tech = sum(pen_tech), pen_emo = sum(pen_emo),
        rush_snaps = sum(rush_snap), pressures = sum(pressure),
        pp_snaps = sum(pp_snap), pressures_allowed = sum(pressure_allowed %in% TRUE),
        routes = sum(route)), by = by]
}

# Returns tab with snaps per game, own penalties per 1,000 snaps and EB-shrunk pressure rates (k = 20, >= 30 snaps, pooled
# within the table, Preregistration section 3); pre-snap penalties are undercounted in REG (trap 10)
add_rates <- function(tab) {
  tab[, spg := plays / games]
  tab[, c("pen_pre_k", "pen_tech_k", "pen_emo_k") := lapply(.SD, function(v) 1000 * v / plays), .SDcols = c("pen_pre", "pen_tech", "pen_emo")]
  tab[, `:=`(press_rate = NA_real_, pa_rate = NA_real_)]
  tab[grp %in% "DL", press_rate := eb_rate(pressures, rush_snaps)]
  tab[grp %in% "OL", pa_rate := eb_rate(pressures_allowed, pp_snaps)]
  tab
}

# ---- Public outcomes (05) ----
# Returns one row per player-season from nflverse REG snap counts (offense for OL/WR/TE, defense for DL/DB) and PFR weekly
# defense (pressures, sacks, targets), joined through the crosswalk's pfr_id
nfl_outcomes <- function(xwalk, grp_of, snaps, pfr) {
  ids <- merge(xwalk[!is.na(pfr_id), .(nfl_id, pfr_id)], grp_of, by = "nfl_id")
  s <- merge(snaps[game_type == "REG"], ids, by.x = "pfr_player_id", by.y = "pfr_id")
  s[, `:=`(side_snaps = fifelse(grp %in% c("DL", "DB"), defense_snaps, offense_snaps),
           side_pct = fifelse(grp %in% c("DL", "DB"), defense_pct, offense_pct))]
  s <- s[, .(nfl_games = .N, nfl_snaps = sum(side_snaps), snap_share = mean(side_pct)), by = .(nfl_id, season)]
  p <- merge(pfr[game_type == "REG"], ids[grp %in% c("DL", "DB")], by.x = "pfr_player_id", by.y = "pfr_id")
  p <- p[, .(pfr_pressures = sum(def_pressures, na.rm = TRUE), pfr_sacks = sum(def_sacks, na.rm = TRUE),
             pfr_targets = sum(def_targets, na.rm = TRUE)), by = .(nfl_id, season)]
  merge(s, p, by = c("nfl_id", "season"), all = TRUE)
}

# ---- Split-half reliability ----
# Returns split-half (A/B) reliability per group and metric over all REG seasons pooled: players with >= 40 values in
# both halves, as in 00_Validate_Core check 3; SB = Spearman-Brown full-data reliability
split_half_reliability <- function(half_career, min_n = 40L) {
  metrics <- list(burst = "n_burst", burst_oe = "n_burst", top_speed = "tracked", motor = "n_motor")
  rbindlist(lapply(names(metrics), function(m) {
    w <- dcast(half_career, nfl_id + grp ~ half, value.var = c(m, metrics[[m]]))
    setnames(w, c("nfl_id", "grp", "a", "b", "na", "nb"))
    w[na >= min_n & nb >= min_n & !is.na(a) & !is.na(b), .(metric = m, N = .N, r = cor(a, b)), by = grp]
  }))[, SB := spearman_brown(r)][order(grp, metric)]
}

# ---- Player tables ----
# Returns the list of REG player tables: week, season (with public outcomes), half (split A/B and season early/late),
# career (all seasons pooled) and split-half reliability
build_player_tables <- function(plays, xwalk, snaps, pfr) {
  # halves A/B: games ranked by game_id over all REG tracked plays (every position), rank mod 2 (Preregistration section 3)
  gh <- unique(plays[season_type == "REG" & has_track, .(game_id)])
  gh[, ab := fifelse(frank(game_id, ties.method = "dense") %% 2L == 0L, "A", "B")]
  X <- plays[season_type == "REG" & !is.na(grp)]   # trap 4: outcomes are regular season only; RB/LB/FB are out of scope
  X[gh, on = "game_id", ab := i.ab]
  XA <- X[!is.na(ab)][, half := ab]
  XS <- copy(X)[, half := fifelse(week <= 9L, "early", "late")]   # season halves of the 18 weeks: t = yr - 1 + 0.5 * (late)

  id <- c("nfl_id", "grp")
  week <- add_rates(agg_player(X, c(id, "season", "yr", "week")))
  season <- add_rates(agg_player(X, c(id, "season", "yr")))
  season <- merge(season, nfl_outcomes(xwalk, unique(X[, .(nfl_id, grp)]), snaps, pfr), by = c("nfl_id", "season"), all.x = TRUE)
  half <- rbind(add_rates(agg_player(XA, c(id, "season", "yr", "half")))[, split := "AB"],
                add_rates(agg_player(XS, c(id, "season", "yr", "half")))[, split := "season"])
  setcolorder(half, c(id, "season", "yr", "split", "half"))
  career <- add_rates(agg_player(X, id))
  rel <- split_half_reliability(agg_player(XA, c(id, "half")))
  list(player_week = week, player_season = season, player_half = half, player_career = career, reliability = rel)
}

# Returns the paths written, one Parquet file per table (a targets file target tracks them)
write_player_tables <- function(tabs) vapply(names(tabs), function(n) write_clean(tabs[[n]], n), "")

# Returns a named list of TRUE/FALSE checks on the player tables
check_player_tables <- function(tabs, plays) {
  reg <- plays[season_type == "REG" & !is.na(grp)]
  motor_sb <- tabs$reliability[metric == "motor", setNames(SB, grp)]
  ref <- c(DL = 0.88, WR = 0.82, DB = 0.80, TE = 0.84)   # Blueprint 4.1, validated in R
  list(
    "unique keys in week, season, half, career" =
      !anyDuplicated(tabs$player_week, by = c("nfl_id", "season", "week")) &&
      !anyDuplicated(tabs$player_season, by = c("nfl_id", "season")) &&
      !anyDuplicated(tabs$player_half, by = c("nfl_id", "season", "split", "half")) &&
      !anyDuplicated(tabs$player_career, by = "nfl_id"),
    "every REG player-play counted once (week, season, career)" =
      sum(tabs$player_week$plays) == nrow(reg) && sum(tabs$player_season$plays) == nrow(reg) &&
      sum(tabs$player_career$plays) == nrow(reg),
    "DL rush snaps with burst = 28,961 (Blueprint 4.2)" = reg[rush_snap & !is.na(burst), .N] == 28961L,
    "motor split-half SB within 0.03 of Blueprint 4.1 (DL .88, WR .82, DB .80, TE .84)" =
      all(abs(motor_sb[names(ref)] - ref) <= 0.03, na.rm = FALSE),
    "DL burst split-half SB >= 0.90 (pilot 0.97)" = tabs$reliability[metric == "burst" & grp == "DL", SB] >= 0.90,
    "snap share in [0, 1]" = all(tabs$player_season$snap_share %between% c(0, 1), na.rm = TRUE),
    "no season after 2025" = max(tabs$player_season$season) <= 2025L)
}

# ---- Run ----
if (sys.nframe() == 0L) {
  source("Code/Helpers/01_Core_Functions.R"); source("Code/Helpers/03_Io_Functions.R")
  plays <- read_clean("plays")
  tabs <- build_player_tables(plays, read_latest("id_crosswalk", CLEAN_DIR), read_latest("snap_counts"), read_latest("pfr_def_week"))
  cat("06_Player_Tables checks:\n"); report_checks(check_player_tables(tabs, plays), "06_Player_Tables")
  write_player_tables(tabs)
  cat("06_Player_Tables:", paste(names(tabs), vapply(tabs, nrow, 1L), sep = " ", collapse = " | "), "rows\n")
  cat("  split-half reliability (SB) by group, REG seasons pooled:\n")
  print(dcast(tabs$reliability[, .(grp, metric, SB = round(SB, 2))], grp ~ metric, value.var = "SB"))
  s <- tabs$player_season
  cat("  player-seasons with nflverse snap counts:", sum(!is.na(s$nfl_games)), "of", nrow(s),
      "· rank r(competition snaps per game, nflverse snaps per game):",
      round(s[!is.na(nfl_games), cor(spg, nfl_snaps / nfl_games, method = "spearman")], 2), "\n")
}
