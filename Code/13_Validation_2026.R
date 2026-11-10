# 13_Validation_2026.R — freeze 2026 predictions (role and DL pressure), then score them against the live season (P3, gate G3)
# Inputs:  freeze: Clean_Data/player_season, player_half, combine_capacity, players_master, player_tdi (06, 02, 01, 11)
#          score: the frozen committed CSV; nflverse 2026 snap counts, PFR defense, schedules (pulled HERE, after the
#          freeze: the Preregistration section 2 embargo ends at the freeze commit)
# Outputs: freeze: Output/Predictions/pred_2026_<date>.csv (+ SHA-256 printed for the commit message),
#          Clean_Data/Models/fit_share.rds, fit_press.rds · score: Raw_Data/External_Data/*_2026 pulls,
#          Output/Predictions/validation_2026_<date>.csv. Output/ files hold derived predictions only, no competition rows
# Run:     Rscript Code/13_Validation_2026.R freeze   (then COMMIT the frozen file; minutes)
#          Rscript Code/13_Validation_2026.R score    (weekly; needs internet)

FREEZE_CLASSES <- c(2024L, 2025L)   # Preregistration P3: the 2025 class in year 2 and the 2024 class in year 3

# ---- Freeze ----
# Returns the snap-share transition panel (season -> season + 1) on nflverse shares, with rookie half-A motor
# (z within group, 0 when missing so OL stay in), ceiling, log pick and the current team's TDI
build_share_panel <- function(season, half, cap, pm, ptdi) {
  s <- season[!is.na(snap_share) & snap_share > 0, .(nfl_id, grp, season, yr, share = snap_share, games = nfl_games)]
  nxt <- s[, .(nfl_id, season = season - 1L, share_next = share)]
  p <- merge(s, nxt, by = c("nfl_id", "season"), all.x = TRUE)
  rk <- half[split == "AB" & yr == 1L & half == "A" & n_motor >= 10L, .(nfl_id, motor_ra = motor)]
  p <- merge(p, rk, by = "nfl_id", all.x = TRUE)
  p <- merge(p, cap[!is.na(drill_expl), .(nfl_id, drill_expl)], by = "nfl_id")
  p <- merge(p, pm[, .(nfl_id, display_name, draft_year, logpick)], by = "nfl_id")
  p <- merge(p, ptdi[, .(nfl_id, season, tdi_z)], by = c("nfl_id", "season"), all.x = TRUE)
  zs <- function(v) (v - mean(v, na.rm = TRUE)) / sd(v, na.rm = TRUE)
  p[, `:=`(motor_z = { v <- zs(motor_ra); fifelse(is.na(v), 0, v) }, ceiling_z = zs(drill_expl), logpick_z = zs(logpick)), by = grp]
  p[, tdi_z := fcoalesce(tdi_z, 0)]
  p
}

# Returns the DL pressures-per-game transition panel from the PFR counts in the season table
build_press_panel <- function(season, cap, pm) {
  s <- season[grp == "DL" & !is.na(pfr_pressures) & nfl_games >= 4L,
              .(nfl_id, season, press_pg = pfr_pressures / nfl_games)]
  p <- merge(s, s[, .(nfl_id, season = season - 1L, press_pg_next = press_pg)], by = c("nfl_id", "season"), all.x = TRUE)
  p <- merge(p, cap[!is.na(drill_expl), .(nfl_id, drill_expl)], by = "nfl_id")
  p <- merge(p, pm[, .(nfl_id, draft_year, logpick)], by = "nfl_id")
  zs <- function(v) (v - mean(v)) / sd(v)
  p[, `:=`(ceiling_z = zs(drill_expl), logpick_z = zs(logpick))]
  p
}

# Returns a prediction table with the posterior-predictive median and 80% interval for one brms fit and new data
predict_80 <- function(fit, newdata, name) {
  pp <- brms::posterior_predict(fit, newdata = newdata, allow_new_levels = TRUE)
  q <- t(apply(pp, 2, quantile, c(0.10, 0.50, 0.90)))
  out <- data.table(newdata[, .(nfl_id)], q[, 2], pmax(q[, 1], 0), q[, 3])
  setnames(out, c("nfl_id", name, paste0(name, "_lo80"), paste0(name, "_hi80")))
  out
}

# ---- Score ----
# Returns the observed 2026 REG snap share and games by window (a game is post-freeze when its date is after the freeze)
observed_2026 <- function(snaps26, sched26, xwalk, pm, freeze_date) {
  g <- sched26[, .(game_id, gameday = as.Date(gameday))]
  s <- merge(snaps26[game_type == "REG"], g, by = "game_id")
  s[, window := fifelse(gameday > freeze_date, "post_freeze", "pre_freeze")]
  ids <- merge(xwalk[!is.na(pfr_id), .(nfl_id, pfr_id)], pm[, .(nfl_id, grp)], by = "nfl_id")
  s <- merge(s, ids, by.x = "pfr_player_id", by.y = "pfr_id")
  s[, side_pct := fifelse(grp %in% c("DL", "DB"), defense_pct, offense_pct)]
  s[, .(share_obs = mean(fcoalesce(side_pct, 0)), games_obs = .N), by = .(nfl_id, window)]
}

# Returns the observed 2026 DL pressures per game by window
observed_press_2026 <- function(pfr26, sched26, xwalk, pm, freeze_date) {
  g <- sched26[, .(game_id, gameday = as.Date(gameday))]
  p <- merge(pfr26[game_type == "REG"], g, by = "game_id")
  p[, window := fifelse(gameday > freeze_date, "post_freeze", "pre_freeze")]
  ids <- merge(xwalk[!is.na(pfr_id), .(nfl_id, pfr_id)], pm[grp == "DL", .(nfl_id)], by = "nfl_id")
  p <- merge(p, ids, by.x = "pfr_player_id", by.y = "pfr_id")
  p[, .(press_pg_obs = sum(fcoalesce(as.numeric(def_pressures), 0)) / uniqueN(game_id), games = uniqueN(game_id)),
    by = .(nfl_id, window)]
}

# Returns one scored row: Spearman r of prediction vs outcome with a one-sided permutation p, and 80% coverage.
# Players frozen but absent from the 2026 data count as zero (not playing is the outcome, not missing data)
score_block <- function(pred, obs, pcol, ocol, locol, hicol, P = 10000L) {
  d <- merge(pred, obs, by = "nfl_id", all.x = TRUE)
  d[, (ocol) := fcoalesce(get(ocol), 0)]
  r <- cor(d[[pcol]], d[[ocol]], method = "spearman")
  perm <- replicate(P, cor(d[[pcol]], sample(d[[ocol]]), method = "spearman"))
  data.table(n = nrow(d), spearman = r, p_one = mean(perm >= r),
             coverage80 = d[, mean(get(ocol) >= get(locol) & get(ocol) <= get(hicol))])
}

# ---- Run ----
if (sys.nframe() == 0L) {
  source("Code/Helpers/01_Core_Functions.R"); source("Code/Helpers/03_Io_Functions.R")
  mode <- commandArgs(trailingOnly = TRUE)[1]
  pm <- read_clean("players_master")

  if (identical(mode, "freeze")) {
    suppressPackageStartupMessages(library(brms))
    set.seed(2027)
    season <- read_clean("player_season"); half <- read_clean("player_half")
    cap <- read_clean("combine_capacity"); ptdi <- read_clean("player_tdi")
    stopifnot(max(season$season) <= 2025L)                             # embargo: nothing from 2026 enters the freeze
    sp <- build_share_panel(season, half, cap, pm, ptdi)
    pri <- c(prior(normal(0, 0.5), class = "b"), prior(normal(0, 0.25), class = "sd"), prior(lkj(2), class = "cor"))
    fit_share <- brm(bf(share_next ~ log(share) + motor_z + ceiling_z + logpick_z + tdi_z + (1 + motor_z | grp)),
                     data = sp[!is.na(share_next)], family = lognormal(), prior = pri, chains = 4, cores = 4,
                     iter = 3000, warmup = 1000, seed = 2027, backend = "cmdstanr",
                     control = list(adapt_delta = 0.99), refresh = 0)
    pp <- build_press_panel(season, cap, pm)
    fit_press <- brm(bf(press_pg_next ~ press_pg + ceiling_z + logpick_z),
                     data = pp[!is.na(press_pg_next)], family = student(),
                     prior = prior(normal(0, 0.5), class = "b"), chains = 4, cores = 4, iter = 3000, warmup = 1000,
                     seed = 2027, backend = "cmdstanr", refresh = 0)
    dir.create("Clean_Data/Models", showWarnings = FALSE, recursive = TRUE)
    saveRDS(fit_share, "Clean_Data/Models/fit_share.rds"); saveRDS(fit_press, "Clean_Data/Models/fit_press.rds")

    new_s <- sp[season == 2025L & draft_year %in% FREEZE_CLASSES]
    pred <- merge(new_s[, .(nfl_id, display_name, grp, draft_year, yr_2026 = 2026L - draft_year + 1L, share_2025 = share)],
                  predict_80(fit_share, new_s, "pred_share"), by = "nfl_id")
    new_p <- pp[season == 2025L & draft_year %in% FREEZE_CLASSES]
    if (nrow(new_p)) pred <- merge(pred, predict_80(fit_press, new_p, "pred_press_pg"), by = "nfl_id", all.x = TRUE)
    pred[, pred_share := pmin(pred_share, 1)][, pred_share_hi80 := pmin(pred_share_hi80, 1)]
    dir.create("Output/Predictions", showWarnings = FALSE, recursive = TRUE)
    path <- sprintf("Output/Predictions/pred_2026_%s.csv", Sys.Date())
    fwrite(pred[order(grp, -pred_share)], path)
    cat(sprintf("13 freeze: %d players (%d with a DL pressure prediction) -> %s\n", nrow(pred),
                sum(!is.na(pred$pred_press_pg)), path))
    cat(sprintf("  share model: %d transitions; press model: %d transitions\n",
                nrow(sp[!is.na(share_next)]), nrow(pp[!is.na(press_pg_next)])))
    cat(sprintf("  SHA-256 (record in the freeze commit message): %s\n", digest::digest(file = path, algo = "sha256")))
    cat("  COMMIT this file before running score mode.\n")
  }

  if (identical(mode, "score")) {
    suppressPackageStartupMessages(library(nflreadr))
    pred_path <- tail(sort(Sys.glob("Output/Predictions/pred_2026_*.csv")), 1)
    stopifnot(length(pred_path) == 1L)
    committed <- system(sprintf("git log --oneline -1 -- %s", pred_path), intern = TRUE)
    if (!length(committed)) stop("13 score: ", pred_path, " is not committed; the freeze timestamp must exist first", call. = FALSE)
    freeze_date <- as.Date(gsub(".*pred_2026_(\\d{4}-\\d{2}-\\d{2})\\.csv", "\\1", pred_path))
    pred <- fread(pred_path)
    stamp <- format(Sys.Date())
    pull26 <- function(x, name) { write_clean(as.data.table(x), paste0(name, "_2026"), dir = EXT_DIR, stamp = stamp); as.data.table(x) }
    snaps26 <- pull26(load_snap_counts(2026), "snap_counts")
    pfr26 <- pull26(load_pfr_advstats(2026, stat_type = "def", summary_level = "week"), "pfr_def_week")
    sched26 <- pull26(load_schedules(2026), "schedules")
    xwalk <- read_latest("id_crosswalk", CLEAN_DIR)
    obs_s <- observed_2026(snaps26, sched26, xwalk, pm, freeze_date)
    obs_p <- observed_press_2026(pfr26, sched26, xwalk, pm, freeze_date)
    grid <- CJ(window = c("post_freeze", "pre_freeze"), class = c(FREEZE_CLASSES, NA))   # NA = both classes pooled
    grid <- grid[window %in% obs_s[games_obs > 0, unique(window)]]   # a window is scored only once its games are played
    if (!"post_freeze" %in% grid$window)
      cat("13 score: no post-freeze 2026 games played yet; the P3 headline window is scored on a later run\n")
    res <- rbindlist(lapply(seq_len(nrow(grid)), function(i) {
      w <- grid$window[i]; cls <- grid$class[i]
      pr <- if (is.na(cls)) pred else pred[draft_year == cls]
      out <- cbind(data.table(outcome = "snap share", window = w, class = cls),
                   score_block(pr, obs_s[window == w], "pred_share", "share_obs", "pred_share_lo80", "pred_share_hi80"))
      prd <- pr[!is.na(pred_press_pg)]
      if (nrow(prd) >= 10L)
        out <- rbind(out, cbind(data.table(outcome = "DL pressures per game", window = w, class = cls),
                                score_block(prd, obs_p[window == w], "pred_press_pg", "press_pg_obs",
                                            "pred_press_pg_lo80", "pred_press_pg_hi80")))
      out
    }))
    fwrite(res, sprintf("Output/Predictions/validation_2026_%s.csv", Sys.Date()))
    cat(sprintf("13 score: freeze %s; 2026 games scored up to %s\n", freeze_date, max(as.Date(sched26$gameday), na.rm = TRUE)))
    print(res[, lapply(.SD, function(v) if (is.double(v)) round(v, 3) else v)])
    cat("P3/G3 headline: the post-freeze window, both classes pooled (reported whatever the result).\n")
  }
}
