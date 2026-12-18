# 08_TDI_History.R — Team Development Index (TDI) from 2013–2022 draft history, and each cohort player-season's team TDI
# Inputs:  Raw_Data/External_Data/draft_picks_<date>, snap_counts_<date>, pfr_def_week_<date>.parquet (05);
#          Clean_Data/id_crosswalk_<date>.parquet (05), players_master.parquet (01)
# Outputs: Clean_Data/tdi.parquet (team x position group: snap-share TDI, DL pressure variant, n), and
#          Clean_Data/player_tdi.parquet (cohort nfl_id x season: that season's team and its TDI)
# Run:     Rscript Code/08_TDI_History.R   (from the project root; minutes; or step 'tdi' of Bash/02_Run_All.sh)

# Snap counts exist from 2013 (not 2012), so the history is the 2013–2022 draft classes: every class has year 1 and
# year 3 inside the 2013–2025 snap-count window, and none overlaps the 2023–2025 competition cohort.
TDI_CLASSES <- 2013:2022
TDI_SHRINK_N <- 10          # shrink team cell means toward 0 with n / (n + 10)
PRESS_CLASSES <- 2018:2022  # PFR pressures exist from 2018, so the DL production variant starts with the 2018 class

# Maps historical draft positions onto the project's five position groups (OLB counts as DL, as in GRP_MAP)
POS_GROUP <- c(WR = "WR", TE = "TE", T = "OL", OT = "OL", G = "OL", C = "OL", OL = "OL",
               DE = "DL", DT = "DL", NT = "DL", DL = "DL", OLB = "DL",
               CB = "DB", S = "DB", SAF = "DB", SS = "DB", FS = "DB", DB = "DB")

# Returns one row per player-season with the REG snap share (larger of the offense and defense share over his games)
season_share <- function(snaps) {
  snaps[game_type == "REG", .(share = mean(pmax(fcoalesce(offense_pct, 0), fcoalesce(defense_pct, 0))), games = .N),
        by = .(pfr_player_id, season, team)][
          , .(share = weighted.mean(share, games), games = sum(games), team = team[which.max(games)]),
          by = .(pfr_player_id, season)]
}

# Returns one row per 2013–2022 draftee of our position groups: drafting team, pick, year-1 and year-3 snap share
# (a missing season counts as zero share: not playing is the outcome, not missing data)
draftee_shares <- function(picks, shares) {
  w <- picks[season %in% TDI_CLASSES & !is.na(pfr_player_id) & position %in% names(POS_GROUP),
             .(pfr_player_id, draft_season = season, pick, team = nflreadr::clean_team_abbrs(team),
               pos_group = unname(POS_GROUP[position]))]
  w <- unique(w, by = "pfr_player_id")
  y <- merge(w[, .(pfr_player_id, draft_season)], shares, by = "pfr_player_id")[, yr := season - draft_season + 1L]
  w <- merge(w, dcast(y[yr %in% c(1L, 3L)], pfr_player_id ~ yr, value.var = "share"), by = "pfr_player_id", all.x = TRUE)
  setnames(w, c("1", "3"), c("share_y1", "share_y3"), skip_absent = TRUE)
  w[, `:=`(share_y1 = fcoalesce(share_y1, 0), share_y3 = fcoalesce(share_y3, 0))]
  w
}

# Returns the team x position-group TDI: mean residual of year-3 share over the league-wide expectation given year-1
# share, group and draft pick, shrunk toward 0 with n / (n + TDI_SHRINK_N), and its z within group
snap_share_tdi <- function(w) {
  fit <- lm(share_y3 ~ share_y1 * pos_group + log(pick), data = w)
  w[, resid := share_y3 - predict(fit, w)]
  tdi <- w[, .(tdi_raw = mean(resid), n = .N), by = .(team, pos_group)]
  tdi[, tdi := tdi_raw * n / (n + TDI_SHRINK_N)]
  tdi[, tdi_z := (tdi - mean(tdi)) / sd(tdi), by = pos_group]
  tdi[order(pos_group, -tdi)]
}

# Returns the DL production variant: pressures per defensive snap (PFR counts pressures, not pass-rush snaps, for
# history, so defensive snaps stand in as the denominator), year 1 -> year 3, same residual-and-shrink construction
dl_pressure_tdi <- function(picks, snaps, pfr) {
  dl <- picks[season %in% PRESS_CLASSES & !is.na(pfr_player_id) & POS_GROUP[position] %in% "DL",
              .(pfr_player_id, draft_season = season, pick, team = nflreadr::clean_team_abbrs(team))]
  dl <- unique(dl, by = "pfr_player_id")
  ds <- snaps[game_type == "REG", .(def_snaps = sum(fcoalesce(as.numeric(defense_snaps), 0))), by = .(pfr_player_id, season)]
  pr <- pfr[game_type == "REG", .(pressures = sum(fcoalesce(as.numeric(def_pressures), 0))), by = .(pfr_player_id, season)]
  y <- merge(merge(dl[, .(pfr_player_id, draft_season)], ds, by = "pfr_player_id"), pr,
             by = c("pfr_player_id", "season"), all.x = TRUE)
  y[, `:=`(yr = season - draft_season + 1L, rate = fcoalesce(pressures, 0) / pmax(def_snaps, 1))]
  w <- dcast(y[yr %in% c(1L, 3L) & def_snaps >= 100], pfr_player_id ~ yr, value.var = "rate")
  setnames(w, c("1", "3"), c("rate_y1", "rate_y3"), skip_absent = TRUE)
  w <- merge(dl, w[!is.na(rate_y1) & !is.na(rate_y3)], by = "pfr_player_id")
  fit <- lm(rate_y3 ~ rate_y1 + log(pick), data = w)
  w[, resid := rate_y3 - predict(fit, w)]
  out <- w[, .(tdi_press_raw = mean(resid), n_press = .N), by = team]
  out[, tdi_press := tdi_press_raw * n_press / (n_press + TDI_SHRINK_N)][]
}

# Returns one row per cohort player-season (2023–2025): his team that season (most REG games, via pfr_id) and its TDI
player_tdi_table <- function(pm, xwalk, shares, tdi) {
  ids <- merge(pm[, .(nfl_id, grp)], xwalk[!is.na(pfr_id), .(nfl_id, pfr_id)], by = "nfl_id")
  s <- merge(shares[season >= 2023L], ids, by.x = "pfr_player_id", by.y = "pfr_id")
  s[, team := nflreadr::clean_team_abbrs(team)]
  out <- merge(s[, .(nfl_id, grp, season, team)], tdi, by.x = c("team", "grp"), by.y = c("team", "pos_group"), all.x = TRUE)
  setcolorder(out, c("nfl_id", "grp", "season", "team"))[order(nfl_id, season)]
}

# Returns a named list of TRUE/FALSE checks on the TDI tables
check_tdi <- function(tdi, w, ptdi, press) {
  list(
    "32 teams in every position group" = tdi[, uniqueN(team), by = pos_group][, all(V1 == 32L)],
    "history holds >= 1,800 of our groups' draftees over 10 classes" = nrow(w) >= 1800L,   # ~193 WR/TE/OL/DL/DB picks per class
    "residual expectation is centred (|mean| < 0.001)" = abs(mean(w$resid)) < 0.001,
    "shrinkage never increases a cell's magnitude" = tdi[, all(abs(tdi) <= abs(tdi_raw) + 1e-12)],
    "cohort player-season teams found for >= 95% of snap-count seasons" = mean(!is.na(ptdi$tdi)) >= 0.95,
    "no cohort season after 2025 (2026 is the holdout)" = max(ptdi$season) <= 2025L,
    "DL pressure variant covers all 32 teams" = uniqueN(press$team) == 32L)
}

# Returns list(tdi, ptdi, w, press): the full stage as one call, so _targets.R can run it as a target
build_tdi_tables <- function(picks, snaps, pfr, pm, xwalk) {
  shares <- season_share(snaps)
  w <- draftee_shares(picks, shares)
  tdi <- snap_share_tdi(w)
  press <- dl_pressure_tdi(picks, snaps, pfr)
  tdi <- merge(tdi, press[, .(pos_group = "DL", team, tdi_press, n_press)], by = c("team", "pos_group"), all.x = TRUE)
  list(tdi = tdi, ptdi = player_tdi_table(pm, xwalk, shares, tdi), w = w, press = press)
}

# ---- Run ----
if (sys.nframe() == 0L) {
  source("Code/Helpers/01_Core_Functions.R"); source("Code/Helpers/03_Io_Functions.R")
  tt <- build_tdi_tables(read_latest("draft_picks"), read_latest("snap_counts"), read_latest("pfr_def_week"),
                         read_clean("players_master"), read_latest("id_crosswalk", CLEAN_DIR))
  tdi <- tt$tdi; ptdi <- tt$ptdi; w <- tt$w; press <- tt$press
  cat("08_TDI_History checks:\n"); report_checks(check_tdi(tdi, w, ptdi, press), "08_TDI_History")
  write_clean(tdi, "tdi"); write_clean(ptdi, "player_tdi")
  cat(sprintf("08_TDI_History: %d draftees (%d classes) -> %d team x group cells; cohort player-seasons with TDI: %d of %d\n",
              nrow(w), uniqueN(w$draft_season), nrow(tdi), sum(!is.na(ptdi$tdi)), nrow(ptdi)))
  cat("  snap-share TDI by group: top and bottom team (shrunk, in share points):\n")
  print(tdi[, .(top = sprintf("%s %+.3f", team[which.max(tdi)], max(tdi)),
                bottom = sprintf("%s %+.3f", team[which.min(tdi)], min(tdi)),
                sd_shrunk = round(sd(tdi), 4), median_n = median(n)), by = pos_group])
  cat("  DL: rank r between the snap-share TDI and the pressure variant:",
      round(tdi[pos_group == "DL" & !is.na(tdi_press), cor(tdi, tdi_press, method = "spearman")], 2), "\n")
}
