# 10_Mind_Layer.R — mind layer: shrunk motor, discipline, population resilience, college proxies; H3 role model (gate G2)
# Inputs:  Clean_Data/plays.parquet (04), player_half / player_season / player_career.parquet (06),
#          combine_capacity.parquet (02), players_master.parquet (01), player_tdi.parquet (11),
#          Raw_Data/External_Data/cfbd_recruiting_<date>, cfbd_season_stats_<date>.parquet + id_crosswalk (05)
# Outputs: build: Clean_Data/mind.parquet (one row per player), Output/Models/resilience_population_<date>.csv ·
#          role: Clean_Data/role_panel.parquet, Clean_Data/Models/fit_role.rds (embeds data),
#          Output/Models/fit_role_summary_<date>.csv and h3_g2_<date>.csv, Output/Boot/h3_motor_draws_<date>.csv.
#          Output/ files hold no player rows
# Run:     Rscript Code/10_Mind_Layer.R build | role   (role: 4 cores, minutes)

MOTOR_SHRINK_K <- 20   # EB shrinkage toward the (cell-centred) mean of 0, as for rates (Blueprint 6.1)

# ---- Mind table (career level) ----
# Returns one row per player: shrunk career motor, discipline rates per 1,000 snaps, snaps, and the college proxies
build_mind_table <- function(career, college) {
  m <- career[, .(nfl_id, grp, plays, n_motor, motor_raw = motor,
                  motor = motor * n_motor / (n_motor + MOTOR_SHRINK_K),
                  pen_pre_k, pen_tech_k, pen_emo_k)]
  merge(m, college, by = "nfl_id", all.x = TRUE)
}

# ---- Resilience (population level; individual slopes are not reliable, Blueprint 6.4) ----
# Returns the population mean burst-over-expected and motor residual on the 1-5 snaps after a negative event (own
# penalty, pressure allowed, or an incomplete target) vs all other snaps, by group, with N of each
resilience_population <- function(plays, window = 5L) {
  X <- plays[season_type == "REG" & has_track & !is.na(grp)][order(game_id, nfl_id, play_id)]   # RB/LB/FB are out of scope
  X[, neg := (pen_pre + pen_tech + pen_emo > 0) | (pressure_allowed %in% TRUE) |
              (target %in% TRUE & !(pass_result %in% "C"))]
  X[, snap_i := seq_len(.N), by = .(game_id, nfl_id)]
  last_neg <- function(neg, i) { w <- which(neg); if (!length(w)) return(rep(NA_integer_, length(i)))
    prev <- findInterval(i - 1L, w); fifelse(prev > 0L, i - w[pmax(prev, 1L)], NA_integer_) }
  X[, gap := last_neg(neg, snap_i), by = .(game_id, nfl_id)]
  X[, after := !is.na(gap) & gap %between% c(1L, window)]
  X[, .(n_after = sum(after & !is.na(burst_oe)), n_base = sum(!after & !is.na(burst_oe)),
        burst_oe_after = mean(burst_oe[after], na.rm = TRUE), burst_oe_base = mean(burst_oe[!after], na.rm = TRUE),
        motor_after = mean(mres[after], na.rm = TRUE), motor_base = mean(mres[!after], na.rm = TRUE)), by = grp]
}

# ---- College proxies (exploratory, Preregistration section 7) ----
# Returns one row per matched player: college seasons with recorded stats, recruiting rating and stars (NA when unmatched)
college_proxies <- function(xwalk, stats, rec) {
  ids <- xwalk[!is.na(cfbd_id), .(nfl_id, cfbd_id)]
  ns <- stats[, .(college_seasons = uniqueN(year)), by = .(cfbd_id = as.character(athlete_id))]
  rc <- unique(rec[!is.na(athlete_id), .(cfbd_id = as.character(athlete_id), recruit_rating = rating,
                                         recruit_stars = stars)], by = "cfbd_id")
  out <- merge(ids, ns, by = "cfbd_id", all.x = TRUE)
  merge(out, rc, by = "cfbd_id", all.x = TRUE)[, !"cfbd_id"]
}

# ---- H3 role model (Blueprint 6.7c; gate G2) ----
# Returns the role panel: one transition row per player x consecutive-season pair (season outcomes from the competition
# data, so 2023->2024 and 2024->2025). Motor is the rookie half-A motor (Preregistration section 5), z within group; OL
# are excluded because add_motor() defines no motor for them. TDI is the current season's team TDI
build_role_panel <- function(season, half, cap, pm, ptdi) {
  s <- season[, .(nfl_id, grp, season, yr, spg, games)]
  p <- merge(s, s[, .(nfl_id, season = season - 1L, spg_next = spg, games_next = games)], by = c("nfl_id", "season"))
  rk <- half[split == "AB" & yr == 1L & half == "A" & n_motor >= 10L, .(nfl_id, motor_ra = motor)]
  p <- merge(p, rk, by = "nfl_id")
  p <- merge(p, cap[!is.na(drill_expl), .(nfl_id, drill_expl)], by = "nfl_id")
  p <- merge(p, pm[, .(nfl_id, logpick)], by = "nfl_id")
  p <- merge(p, ptdi[, .(nfl_id, season, tdi_z)], by = c("nfl_id", "season"), all.x = TRUE)
  zs <- function(v) (v - mean(v)) / sd(v)
  p[, `:=`(motor_z = zs(motor_ra), ceiling_z = zs(drill_expl), logpick_z = zs(logpick)), by = grp]
  p[, tdi_z := fcoalesce(tdi_z, 0)]
  p[games >= 2L & games_next >= 2L & spg > 0 & spg_next > 0]
}

# Returns the brms lognormal role fit (Appendix E formula; effect priors from Preregistration section 8; the group-SD
# prior is half-normal(0, 0.25) as in the growth model's Oct 27 deviation, chosen for the same few-groups funnel)
fit_role_model <- function(panel, chains = 4L, cores = 4L) {
  suppressPackageStartupMessages(library(brms))
  form <- bf(spg_next ~ log(spg) + motor_z + ceiling_z + logpick_z + tdi_z + (1 + motor_z | grp))
  pri <- c(prior(normal(0, 0.5), class = "b"), prior(normal(0, 0.25), class = "sd"), prior(lkj(2), class = "cor"))
  brm(form, data = panel, family = lognormal(), prior = pri, chains = chains, cores = cores, iter = 3000,
      warmup = 1000, seed = 2027, backend = "cmdstanr", control = list(adapt_delta = 0.99), refresh = 0)
}

# Returns a named list of TRUE/FALSE checks on the mind table and role panel
check_mind <- function(mind, res_pop, panel) {
  list(
    "one row per player in the mind table" = !anyDuplicated(mind$nfl_id),
    "shrunk motor never exceeds the raw motor in magnitude" =
      mind[!is.na(motor_raw), all(abs(motor) <= abs(motor_raw) + 1e-12)],
    "OL have no motor; >= 75% of DL/WR/TE/DB do (low-snap players have none)" =
      mind[grp == "OL", all(is.na(motor_raw) | n_motor == 0L)] && mind[grp != "OL", mean(n_motor > 0) > 0.75],
    "college proxies cover >= 300 of the players with REG snaps" = sum(!is.na(mind$college_seasons)) >= 300L,
    "resilience windows have >= 25 snaps in every group (DL/DB events are own penalties only)" =
      res_pop[, all(n_after >= 25L)],
    "role panel: one row per player x transition, both seasons observed" =
      !anyDuplicated(panel, by = c("nfl_id", "season")) && panel[, all(yr %in% 1:2)],
    "role panel: no missing predictors" = !anyNA(panel[, .(spg, spg_next, motor_z, ceiling_z, logpick_z, tdi_z)]))
}

# ---- Run ----
if (sys.nframe() == 0L) {
  source("Code/Helpers/01_Core_Functions.R"); source("Code/Helpers/03_Io_Functions.R")
  mode <- commandArgs(trailingOnly = TRUE)[1]
  if (identical(mode, "build")) {
    plays <- read_clean("plays")
    college <- college_proxies(read_latest("id_crosswalk", CLEAN_DIR), read_latest("cfbd_season_stats"), read_latest("cfbd_recruiting"))
    mind <- build_mind_table(read_clean("player_career"), college)
    res_pop <- resilience_population(plays)
    panel <- build_role_panel(read_clean("player_season"), read_clean("player_half"), read_clean("combine_capacity"),
                              read_clean("players_master"), read_clean("player_tdi"))
    cat("10_Mind_Layer checks:\n"); report_checks(check_mind(mind, res_pop, panel), "10_Mind_Layer")
    write_clean(mind, "mind"); write_clean(panel, "role_panel")
    dir.create("Output/Models", showWarnings = FALSE, recursive = TRUE)
    fwrite(res_pop[, lapply(.SD, function(v) if (is.double(v)) round(v, 4) else v)],
           sprintf("Output/Models/resilience_population_%s.csv", Sys.Date()))
    cat(sprintf("10_Mind_Layer: mind %d players (%d with college proxies); role panel %d transitions, %d players\n",
                nrow(mind), sum(!is.na(mind$college_seasons)), nrow(panel), uniqueN(panel$nfl_id)))
    cat("  population resilience (after 1-5 snaps vs baseline):\n"); print(res_pop)
    cat("  exploratory: rank r of shrunk motor with recruiting rating:",
        mind[!is.na(recruit_rating) & n_motor > 0, round(cor(motor, recruit_rating, method = "spearman"), 2)], "\n")
  }
  if (identical(mode, "role")) {
    suppressPackageStartupMessages(library(brms))
    set.seed(2027)
    panel <- read_clean("role_panel")
    t_fit <- system.time(fit <- fit_role_model(panel))[["elapsed"]]
    dir.create("Clean_Data/Models", showWarnings = FALSE, recursive = TRUE)
    saveRDS(fit, "Clean_Data/Models/fit_role.rds")                    # embeds the data: stays in Clean_Data
    d <- as.data.table(posterior::summarise_draws(as_draws_df(fit), "mean", "sd",
                                                  ~ quantile(.x, c(0.025, 0.975)), "rhat", "ess_bulk", "ess_tail"))
    pop <- d[grepl("^(b_|sd_|cor_|sigma$)", variable)]
    fwrite(pop, sprintf("Output/Models/fit_role_summary_%s.csv", Sys.Date()))
    dr <- as_draws_df(fit)
    p_g2 <- mean(dr$b_motor_z > 0)
    diag_ok <- max(d$rhat, na.rm = TRUE) < 1.01 && min(d$ess_bulk, na.rm = TRUE) > 400 && min(d$ess_tail, na.rm = TRUE) > 400
    cat(sprintf("10 role: %d transitions, fit %.1f min; max R-hat %.3f, min bulk/tail ESS %.0f/%.0f (%s)\n",
                nrow(panel), t_fit / 60, max(d$rhat, na.rm = TRUE), min(d$ess_bulk, na.rm = TRUE),
                min(d$ess_tail, na.rm = TRUE), if (diag_ok) "usable" else "NOT usable"))
    print(pop[grepl("^b_", variable), .(variable, mean = round(mean, 3), q2.5 = round(`2.5%`, 3), q97.5 = round(`97.5%`, 3))])
    g2 <- data.table(test = "H3/G2: P(motor_z > 0) >= 0.90", n = nrow(panel), p_motor_gt0 = p_g2,
                     g2_pass = diag_ok && p_g2 >= 0.90, date = as.character(Sys.Date()))
    fwrite(g2, sprintf("Output/Models/h3_g2_%s.csv", Sys.Date()))
    dir.create("Output/Boot", showWarnings = FALSE, recursive = TRUE)
    fwrite(data.table(b_motor_z = dr$b_motor_z), sprintf("Output/Boot/h3_motor_draws_%s.csv", Sys.Date()))
    cat(sprintf("G2 (P(motor_z > 0) >= 0.90): P = %.3f -> %s\n", p_g2, if (g2$g2_pass) "PASS" else "NOT PASSED"))
  }
}
