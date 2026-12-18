# 10_Development_Models.R — development models: H1 split-half growth test, H2 production test with mediation and
# leave-one-class-out R2, H4 technique gap, robustness checks, the hierarchical brms growth model (with TDI) and its
# simulation-based calibration (SBC)
# Inputs:  Clean_Data/plays.parquet (04), combine_capacity.parquet (02), players_master.parquet (01),
#          player_week, player_half, player_season, player_career.parquet (06), player_tdi.parquet (08)
# Outputs: h1: Output/Models/h1_p1_<date>.csv (H1 primary + ceiling-gap tests) ·
#          p2: Output/Models/p2_h4_<date>.csv (H2, mediation, LOCO, H4, robustness) and Output/Boot/h2_chain_draws_<date>.csv ·
#          growth: Clean_Data/growth_panel.parquet, Clean_Data/Models/fit_growth.rds (embeds data),
#          Output/Models/fit_growth_summary_<date>.csv (population-level parameters only) ·
#          sbc [panels] [workers]: Output/SBC/panels/, Output/SBC/sbc_intervals.csv · sbc_summary: Output/SBC/sbc_summary_<date>.csv.
#          Output/ files hold no player rows
# Run:     Rscript Code/10_Development_Models.R h1 | p2 | growth | sbc [panels] [workers] | sbc_summary
#          (or steps 'h1', 'p2', 'growth', 'sbc' of Bash/02_Run_All.sh; sbc is the long one: 100 refits, ~2 h on 16 cores)
suppressPackageStartupMessages(library(parallel))

SIM_B <- 1000L; SIM_P <- 2000L                       # default bootstrap and permutation draws of fast_partial()

# ---- H1 panel predictors (no outcomes) ----
# Returns one row per eligible rookie of the group with the split-half H1 predictors, built from plays (an independent
# rebuild used to check the panel from the player tables): Combine ceiling, rookie half-A burst (raw and over expected), log pick
h1_panel_predictors <- function(plays, cap, pm, group = "DL") {
  X <- plays[season_type == "REG" & has_track]
  X[, half := frank(game_id, ties.method = "dense") %% 2L]   # half A = 0, half B = 1, as in 00_Validate_Core
  tot <- X[, .(n = .N), by = .(nfl_id, yr)]
  has <- X[(rel) & !is.na(burst), .(b1A = any(yr == 1L & half == 0L), b1B = any(yr == 1L & half == 1L), b2 = any(yr == 2L)), by = nfl_id]
  y1A <- X[(rel) & yr == 1L & half == 0L, .(y1A = mean(burst, na.rm = TRUE), y1A_oe = mean(burst_oe, na.rm = TRUE)), by = .(nfl_id, grp)]
  G <- merge(y1A[grp == group], has[b1A & b1B & b2, .(nfl_id)], by = "nfl_id")
  G <- merge(G, tot[yr == 1L & n >= 100L, .(nfl_id)], by = "nfl_id")
  G <- merge(G, tot[yr == 2L & n >= 100L, .(nfl_id)], by = "nfl_id")
  G <- merge(G, cap[!is.na(drill_expl), .(nfl_id, drill_expl)], by = "nfl_id")
  G <- merge(G, pm[, .(nfl_id, logpick)], by = "nfl_id")
  zs <- function(v) (v - mean(v)) / sd(v)
  G[, `:=`(cap_z = zs(drill_expl), y1A_z = zs(y1A), y1A_oe_z = zs(y1A_oe))]
  G
}

# ---- Fast rank partial correlation ----
# Returns r, bootstrap quantiles and one-/two-sided permutation p for the rank partial correlation of x and y given Z,
# computed the same way as partial_cor_test() (ranks, residualized once, players resampled) but vectorized for simulation
fast_partial <- function(x, y, Z, B = SIM_B, P = SIM_P) {
  q <- qr(cbind(1, apply(Z, 2, rank))); rx <- qr.resid(q, rank(x)); ry <- qr.resid(q, rank(y)); n <- length(rx)
  r <- cor(rx, ry)
  i <- matrix(sample.int(n, n * B, replace = TRUE), n)
  a <- matrix(rx[i], n); b <- matrix(ry[i], n)
  a <- sweep(a, 2, colMeans(a)); b <- sweep(b, 2, colMeans(b))
  boot <- colSums(a * b) / sqrt(colSums(a^2) * colSums(b^2))
  perm <- drop(crossprod(rx, matrix(ry[apply(matrix(runif(n * P), n), 2, order)], n))) / sqrt(sum(rx^2) * sum(ry^2))
  c(r = r, lo95 = unname(quantile(boot, 0.025)), hi95 = unname(quantile(boot, 0.975)), lo975 = unname(quantile(boot, 0.0125)),
    p_one = mean(perm >= r), p_two = mean(abs(perm) >= abs(r)))
}

# ---- H1: split-half growth panel from the player tables (06) ----
# Returns the H1 panel: rookies of the group with >= 100 REG tracked plays in
# years 1 and 2, relevant-snap burst in rookie halves A and B and in year 2, and drill_expl; raw and over-expected versions,
# each z-scored within the panel, growth = z(year 2) - z(half B), ceiling gap = z(ceiling) - z(half A)
h1_growth_panel <- function(half, season, cap, pm, group = "DL") {
  s <- season[grp == group]
  G <- merge(s[yr == 1L & tracked >= 100L, .(nfl_id, y1 = burst)],
             s[yr == 2L & tracked >= 100L & n_burst >= 1L, .(nfl_id, y2 = burst, y2_oe = burst_oe)], by = "nfl_id")
  h <- dcast(half[grp == group & split == "AB" & yr == 1L & n_burst >= 1L], nfl_id ~ half, value.var = c("burst", "burst_oe"))
  setnames(h, c("burst_A", "burst_B", "burst_oe_A", "burst_oe_B"), c("y1A", "y1B", "y1A_oe", "y1B_oe"))
  G <- merge(G, h[!is.na(y1A) & !is.na(y1B)], by = "nfl_id")
  G <- merge(G, cap[!is.na(drill_expl), .(nfl_id, drill_expl)], by = "nfl_id")
  G <- merge(G, pm[, .(nfl_id, logpick)], by = "nfl_id")
  zs <- function(v) (v - mean(v)) / sd(v)
  G[, `:=`(cap_z = zs(drill_expl), y1_z = zs(y1), y1A_z = zs(y1A), y1A_oe_z = zs(y1A_oe),
           growth = zs(y2) - zs(y1B), growth_oe = zs(y2_oe) - zs(y1B_oe))]
  G[, `:=`(gap = cap_z - y1A_z, gap_oe = cap_z - y1A_oe_z)]
  G
}

# Returns a named list of TRUE/FALSE checks: the panel from the player tables equals the one built from plays and reproduces 00_Validate_Core check 6 with the validated partial_cor_test()
check_h1_panel <- function(G, G_plays) {
  same <- merge(G[, .(nfl_id, y1A)], G_plays[, .(nfl_id, y1A_p = y1A)], by = "nfl_id")
  t6 <- partial_cor_test(G, "cap_z", "growth", c("y1A_z", "logpick"))   # B 1000, P 2000, seed 1, as in 00_Validate_Core
  cat(sprintf("  00_Validate_Core check 6 on this panel: %s (expect +0.36)\n", fmt_test(t6)))
  list("panel N = 31 and the same players as the plays-based panel" =
         nrow(G) == 31L && nrow(same) == nrow(G) && nrow(G_plays) == nrow(G),
       "half-A burst identical to the plays-based panel" = isTRUE(all.equal(same$y1A, same$y1A_p)),
       "no missing values in the test columns" = !anyNA(G[, .(cap_z, growth, growth_oe, y1A_z, y1A_oe_z, logpick)]),
       "check 6 reproduced: r within 0.03 of +0.36" = abs(t6$r - 0.36) <= 0.03)
}

# Returns the H1 result for raw and over-expected burst (one-sided permutation p from 10,000 shuffles, 95% bootstrap
# interval from 10,000 resamples), plus the ceiling-gap version of the test
h1_tests <- function(G, B = 10000L, P = 10000L) {
  set.seed(2027)
  one <- function(x, y, Z) as.list(fast_partial(x, y, as.matrix(Z), B, P))
  res <- rbindlist(list(
    c(list(type = "H1 split-half", version = "raw"), one(G$cap_z, G$growth, G[, .(y1A_z, logpick)])),
    c(list(type = "H1 split-half", version = "burst_oe"), one(G$cap_z, G$growth_oe, G[, .(y1A_oe_z, logpick)])),
    c(list(type = "H1 ceiling gap", version = "raw"), one(G$gap, G$growth, G[, .(logpick)])),
    c(list(type = "H1 ceiling gap", version = "burst_oe"), one(G$gap_oe, G$growth_oe, G[, .(logpick)]))))
  res[, n := nrow(G)]
  res[, lo975 := NULL]
  setcolorder(res, c("type", "version", "n"))
}

# ---- P2: ceiling -> production (H2), mediation, LOCO, H4 technique gap, robustness ----
# Returns the P2 sample: one row per DL with >= 30 career REG pass-rush snaps and drill_expl:
# EB pressure rate, career burst on rush snaps, edge share, controls (missing official times filled with the group median)
p2_sample <- function(career, plays, cap, pm) {
  P <- career[grp == "DL" & rush_snaps >= 30L & !is.na(press_rate), .(nfl_id, press_rate, burst, n_burst)]
  edge <- plays[season_type == "REG" & (rush_snap), .(edge = mean(lined_up_position %in% "EDGE")), by = nfl_id]
  P <- merge(P, edge, by = "nfl_id")
  P <- merge(P, cap[!is.na(drill_expl), .(nfl_id, drill_expl)], by = "nfl_id")
  P <- merge(P, pm[, .(nfl_id, draft_year, logpick, combine_weight, forty, ten_yd_split)], by = "nfl_id")
  P[, `:=`(forty = fcoalesce(forty, median(forty, na.rm = TRUE)),
           ten_yd_split = fcoalesce(ten_yd_split, median(ten_yd_split, na.rm = TRUE)))]
  P
}
P2_CONTROLS <- c("logpick", "combine_weight", "forty", "ten_yd_split", "edge")

# Returns the leave-one-class-out R^2 of the linear pressure model with and without drill_expl: fit on two draft classes,
# predict the third, pooled over the three splits
p2_loco <- function(P) {
  oos <- function(form) {
    pred <- unlist(lapply(unique(P$draft_year), function(y) predict(lm(form, data = P[draft_year != y]), P[draft_year == y])))
    obs <- unlist(lapply(unique(P$draft_year), function(y) P[draft_year == y, press_rate]))
    1 - sum((obs - pred)^2) / sum((obs - mean(P$press_rate))^2)
  }
  base <- reformulate(P2_CONTROLS, "press_rate")
  c(r2_controls = oos(base), r2_with_expl = oos(update(base, . ~ . + drill_expl)))
}

# Returns the mediation of drill_expl -> pressure rate through career in-game burst (z-scored linear models, players
# bootstrapped): a (expl -> burst), b (burst -> pressure | expl), indirect = a * b, direct, and the press-rate slope per
# SD of drill_expl in rate units (the H2 chain draw the training twin consumes)
p2_mediation <- function(P, B = 10000L) {
  zs <- function(v) (v - mean(v)) / sd(v)
  D <- P[!is.na(burst), c(list(press = press_rate, expl_z = zs(drill_expl), burst_z = zs(burst)),
                          lapply(.SD, zs)), .SDcols = P2_CONTROLS]
  ctl <- paste(P2_CONTROLS, collapse = " + ")
  one <- function(d) {
    a <- coef(lm(reformulate(c("expl_z", P2_CONTROLS), "burst_z"), d))[["expl_z"]]
    bb <- coef(lm(reformulate(c("burst_z", "expl_z", P2_CONTROLS), "press"), d))
    tot <- coef(lm(reformulate(c("expl_z", P2_CONTROLS), "press"), d))[["expl_z"]]
    c(a = a, b = bb[["burst_z"]], indirect = a * bb[["burst_z"]], direct = bb[["expl_z"]], total = tot)
  }
  est <- one(D)
  draws <- t(replicate(B, one(D[sample.int(nrow(D), replace = TRUE)])))
  list(est = est, draws = as.data.table(draws),
       ci = apply(draws, 2, quantile, c(0.025, 0.975)), n = nrow(D))
}

# Returns the week-scale H1 panel: DL rookies with >= min_n relevant-snap bursts in weeks
# 1-8 and in weeks 11-18 of the same REG season; growth = z(late) - z(early), controls early burst and log pick
h1_week_panel <- function(week, cap, pm, group = "DL", min_n = 10L) {
  w <- week[grp == group & yr == 1L & n_burst >= min_n]
  W <- merge(w[week <= 8L, .(early = weighted.mean(burst, n_burst), n_early = sum(n_burst)), by = nfl_id],
             w[week >= 11L, .(late = weighted.mean(burst, n_burst), n_late = sum(n_burst)), by = nfl_id], by = "nfl_id")
  W <- merge(W, cap[!is.na(drill_expl), .(nfl_id, drill_expl)], by = "nfl_id")
  W <- merge(W, pm[, .(nfl_id, logpick)], by = "nfl_id")
  zs <- function(v) (v - mean(v)) / sd(v)
  W[, `:=`(cap_z = zs(drill_expl), early_z = zs(early), growth = zs(late) - zs(early))]
  W
}

# Returns the pooled H4 panel: the split-half growth panel of every group stacked (z-scores within group from each
# group's own panel), with the agility-residual technique gap and the per-period relevant-snap counts
h4_panel <- function(half, season, cap, pm) {
  G <- rbindlist(lapply(c("DL", "OL", "WR", "TE", "DB"), function(g) {
    p <- tryCatch(h1_growth_panel(half, season, cap, pm, group = g), error = function(e) NULL)
    if (!is.null(p) && nrow(p) >= 5L) p[, grp := g] else NULL
  }))
  merge(G, cap[, .(nfl_id, tech_gap)], by = "nfl_id")[!is.na(tech_gap)]
}

# Returns the P2, week-scale H1 and H4 results plus a robustness check with PFR pressures
p2_h4_tests <- function(P, H4, W1, half, season, cap, pm, B = 10000L, Pn = 10000L) {
  set.seed(2027)
  one <- function(x, y, Z, flip = FALSE) {  # flip: hypothesis direction < 0 is tested as -x; r and CI keep the true sign
    r <- as.list(fast_partial(if (flip) -x else x, y, as.matrix(Z), B, Pn))
    if (flip) r[c("r", "lo95", "hi95", "lo975")] <- list(-r$r, -r$hi95, -r$lo95, NA_real_)
    r
  }
  res <- list()
  res$p2 <- c(list(test = "H2 drill_expl -> pressure rate", n = nrow(P)),
              one(P$drill_expl, P$press_rate, P[, ..P2_CONTROLS]))
  pfr <- season[grp == "DL", .(pfr_press = sum(pfr_pressures, na.rm = TRUE), rush = sum(rush_snaps)), by = nfl_id]
  pfr[, pfr_rate := eb_rate(pfr_press, rush)]
  Pp <- merge(P, pfr[!is.na(pfr_rate), .(nfl_id, pfr_rate)], by = "nfl_id")
  res$p2_pfr <- c(list(test = "H2 robustness: PFR pressures", n = nrow(Pp)),
                  one(Pp$drill_expl, Pp$pfr_rate, Pp[, ..P2_CONTROLS]))
  res$h1_week <- c(list(test = "H1 week scale: DL rookie weeks 1-8 -> 11-18", n = nrow(W1)),
                   one(W1$cap_z, W1$growth, W1[, .(early_z, logpick)]))
  res$h4 <- c(list(test = "H4 tech_gap -> growth, pooled (one-sided, < 0)", n = nrow(H4)),
              one(H4$tech_gap, H4$growth, H4[, .(y1A_z, logpick)], flip = TRUE))
  res$h4_dl <- c(list(test = "H4 tech_gap -> growth, DL only (exploratory)", n = nrow(H4[grp == "DL"])),
                 one(H4[grp == "DL", tech_gap], H4[grp == "DL", growth], H4[grp == "DL", .(y1A_z, logpick)], flip = TRUE))
  rbindlist(res, use.names = TRUE)
}

# Returns the H1 robustness checks: burst_cell adjustment, Pearson and two-sided
# versions, and the influence check without the 2 players with the fewest relevant snaps
p1_robustness <- function(half, season, cap, pm, B = 10000L, Pn = 10000L) {
  set.seed(2027)
  G <- h1_growth_panel(half, season, cap, pm)
  n_min <- merge(season[grp == "DL" & yr == 1L, .(nfl_id, nb1 = n_burst)],
                 season[grp == "DL" & yr == 2L, .(nfl_id, nb2 = n_burst)], by = "nfl_id")
  n_min <- n_min[nfl_id %in% G$nfl_id][, few := pmin(nb1, nb2)]
  keep <- n_min[order(-few)][1:(.N - 2L), nfl_id]    # drop the 2 panel players with the fewest relevant snaps in either period
  s <- season[grp == "DL"]
  Gc <- merge(s[yr == 1L & tracked >= 100L, .(nfl_id)], s[yr == 2L & tracked >= 100L & n_burst >= 1L, .(nfl_id, y2c = burst_cell)], by = "nfl_id")
  hc <- dcast(half[grp == "DL" & split == "AB" & yr == 1L & n_burst >= 1L], nfl_id ~ half, value.var = "burst_cell")
  setnames(hc, c("A", "B"), c("c1A", "c1B"))
  Gc <- merge(Gc, hc[!is.na(c1A) & !is.na(c1B)], by = "nfl_id")
  Gc <- merge(Gc, cap[!is.na(drill_expl), .(nfl_id, drill_expl)], by = "nfl_id")
  Gc <- merge(Gc, pm[, .(nfl_id, logpick)], by = "nfl_id")
  zs <- function(v) (v - mean(v)) / sd(v)
  Gc[, `:=`(cap_z = zs(drill_expl), c1A_z = zs(c1A), growth_c = zs(y2c) - zs(c1B))]
  one <- function(x, y, Z) as.list(fast_partial(x, y, as.matrix(Z), B, Pn))
  pearson <- function(x, y, Z) {
    q <- qr(cbind(1, as.matrix(Z))); r <- cor(qr.resid(q, x), qr.resid(q, y))
    list(r = r, n = length(x))
  }
  rbindlist(list(
    c(list(test = "H1 with burst_cell adjustment", n = nrow(Gc)), one(Gc$cap_z, Gc$growth_c, Gc[, .(c1A_z, logpick)])),
    c(list(test = "H1 influence: without 2 lowest-snap players", n = nrow(G[nfl_id %in% keep])),
      one(G[nfl_id %in% keep, cap_z], G[nfl_id %in% keep, growth], G[nfl_id %in% keep, .(y1A_z, logpick)])),
    c(list(test = "H1 Pearson (point estimate)", n = nrow(G)),
      c(pearson(G$cap_z, G$growth, G[, .(y1A_z, logpick)])["r"], list(n = nrow(G))))), use.names = TRUE, fill = TRUE)
}

# ---- Hierarchical growth model ----
# Returns the growth panel: one row per player x season half (t = yr - 1 + 0.5 for weeks 10-18) with >= min_snaps relevant
# snaps; burst over expected z-scored within group with its standard error on the same scale; player-level ceiling, rookie
# half-A motor and log pick z-scored within group (each player counted once); season-level team TDI (z within group, 0 when
# the player has no team that season)
build_growth_panel <- function(half, cap, pm, ptdi = NULL, min_snaps = 20L) {
  p <- half[split == "season" & n_burst >= min_snaps & !is.na(burst_oe_se),
            .(nfl_id, grp, season, yr, t = yr - 1 + 0.5 * (half == "late"), burst_oe, burst_oe_se)]
  p[, `:=`(burst_z = (burst_oe - mean(burst_oe)) / sd(burst_oe), burst_se = burst_oe_se / sd(burst_oe)), by = grp]
  pl <- merge(cap[!is.na(drill_expl), .(nfl_id, drill_expl)], pm[, .(nfl_id, logpick)], by = "nfl_id")
  pl <- merge(pl, half[split == "AB" & yr == 1L & half == "A", .(nfl_id, motor)], by = "nfl_id", all.x = TRUE)
  p <- merge(p, pl, by = "nfl_id")[, if (.N >= 2L) .SD, by = nfl_id]
  zs <- function(v) (v - mean(v, na.rm = TRUE)) / sd(v, na.rm = TRUE)
  pz <- unique(p[, .(nfl_id, grp, drill_expl, logpick, motor)])
  # OL have no motor (add_motor) and a few others lack a rookie half A: motor_z = 0, the group mean, keeps them in the model
  pz[, `:=`(ceiling_z = zs(drill_expl), logpick_z = zs(logpick), motor_z = { v <- zs(motor); fifelse(is.na(v), 0, v) }), by = grp]
  p <- merge(p[, .(nfl_id, grp, season, yr, t, burst_z, burst_se)], pz[, .(nfl_id, ceiling_z, motor_z, logpick_z)], by = "nfl_id")
  # season-level team TDI (08): z within group across teams; a player-season without a team keeps the league mean (0)
  if (!is.null(ptdi)) p <- merge(p, ptdi[, .(nfl_id, season, tdi_z)], by = c("nfl_id", "season"), all.x = TRUE)
  else p[, tdi_z := NA_real_]
  p[, tdi_z := fcoalesce(tdi_z, 0)]
  p
}

# Returns the brms growth fit. With only 5 position groups a student_t(3, 0, 0.5) prior lets the group SDs wander into a
# funnel (151 divergences in a first fit); a half-normal(0, 0.25) prior on the group SDs (groups unlikely to differ by more
# than ~0.5 SD of burst per season) and adapt_delta 0.99 give 0 divergences
fit_growth_model <- function(panel, chains = 4L, cores = 4L) {
  suppressPackageStartupMessages(library(brms))
  form <- bf(burst_z | se(burst_se, sigma = TRUE) ~ 1 + t * (ceiling_z + motor_z + tdi_z + logpick_z) +
               (1 + t | nfl_id) + (1 + t + t:ceiling_z | grp))
  pri <- c(prior(normal(0, 0.5), class = "b"), prior(student_t(3, 0, 0.5), class = "sd"),
           prior(normal(0, 0.25), class = "sd", group = "grp"), prior(lkj(2), class = "cor"), prior(exponential(2), class = "sigma"))
  brm(form, data = panel, family = student(), prior = pri, chains = chains, cores = cores, iter = 3000, warmup = 1000,
      seed = 2027, backend = "cmdstanr", control = list(adapt_delta = 0.99), refresh = 0)
}

# Returns population-level summaries (fixed effects, group SDs, correlations, sigma, nu) with R-hat and ESS, and the
# all-parameter diagnostics; per-player effects are left out, so the table holds no player rows
growth_summary <- function(fit) {
  d <- posterior::summarise_draws(brms::as_draws_df(fit), "mean", "sd", ~ quantile(.x, c(0.025, 0.975)), "rhat", "ess_bulk", "ess_tail")
  d <- as.data.table(d)
  np <- brms::nuts_params(fit)
  diag <- list(max_rhat = max(d$rhat, na.rm = TRUE), min_ess_bulk = min(d$ess_bulk, na.rm = TRUE),
               min_ess_tail = min(d$ess_tail, na.rm = TRUE), divergences = sum(np$Value[np$Parameter == "divergent__"]))
  pop <- d[grepl("^(b_|sd_grp|sd_nfl_id|cor_|sigma$|nu$)", variable)]
  list(pop = pop, diag = diag)
}

# ---- Simulation-based calibration ----
# Returns one synthetic panel with a known ceiling effect on growth: player levels and slopes drawn, observed with the real SEs
simulate_panel <- function(panel, beta_t_ceiling = 0.25) {
  u <- unique(panel[, .(nfl_id)])[, `:=`(u0 = rnorm(.N, 0, 0.6), u1 = rnorm(.N, 0, 0.3))]
  p <- merge(panel, u, by = "nfl_id")
  p[, burst_z := u0 + (u1 + beta_t_ceiling * ceiling_z) * t + rnorm(.N, 0, burst_se)][, c("u0", "u1") := NULL][]
}

# Returns the refitted model and the 95% interval of t:ceiling_z for one synthetic panel. A fit read back from disk has no
# compiled model, so a new session refits once with recompile = TRUE and reuses that refit for the rest
sbc_refit <- function(fit, sim, seed, cores = 4L, recompile = FALSE) {
  f <- update(fit, newdata = sim, recompile = recompile, refresh = 0, seed = seed, cores = cores)   # update() does not keep cores
  ci <- brms::fixef(f)["t:ceiling_z", c("Q2.5", "Q97.5")]
  list(fit = f, ci = c(lo = ci[[1]], hi = ci[[2]]))
}

# ---- Run ----
if (sys.nframe() == 0L) {
  source("Code/Helpers/01_Core_Functions.R"); source("Code/Helpers/03_Io_Functions.R")
  mode <- commandArgs(trailingOnly = TRUE)[1]
  if (identical(mode, "h1")) {
    pm <- read_clean("players_master"); cap <- read_clean("combine_capacity")
    G <- h1_growth_panel(read_clean("player_half"), read_clean("player_season"), cap, pm)
    cat("10 h1 checks:\n"); report_checks(check_h1_panel(G, h1_panel_predictors(read_clean("plays"), cap, pm)), "10 h1")
    res <- h1_tests(G)
    dir.create("Output/Models", showWarnings = FALSE, recursive = TRUE)
    fwrite(res, sprintf("Output/Models/h1_p1_%s.csv", Sys.Date()))   # estimates and p-values only: no player rows
    print(res[, lapply(.SD, function(v) if (is.double(v)) round(v, 4) else v)])
  }
  if (identical(mode, "p2")) {
    pm <- read_clean("players_master"); cap <- read_clean("combine_capacity")
    half <- read_clean("player_half"); season <- read_clean("player_season")
    P <- p2_sample(read_clean("player_career"), read_clean("plays"), cap, pm)
    H4 <- h4_panel(half, season, cap, pm)
    W1 <- h1_week_panel(read_clean("player_week"), cap, pm)
    res <- rbind(p2_h4_tests(P, H4, W1, half, season, cap, pm),
                 p1_robustness(half, season, cap, pm), fill = TRUE)
    loco <- p2_loco(P)
    med <- p2_mediation(P)
    dir.create("Output/Models", showWarnings = FALSE, recursive = TRUE)
    dir.create("Output/Boot", showWarnings = FALSE, recursive = TRUE)
    res <- rbind(res, data.table(test = c("H2 LOCO R2: controls only", "H2 LOCO R2: with drill_expl",
                                          "H2 mediation indirect (a*b, rate per SD)", "H2 mediation direct (rate per SD)"),
                                 n = c(nrow(P), nrow(P), med$n, med$n),
                                 r = c(loco[["r2_controls"]], loco[["r2_with_expl"]], med$est[["indirect"]], med$est[["direct"]]),
                                 lo95 = c(NA, NA, med$ci["2.5%", "indirect"], med$ci["2.5%", "direct"]),
                                 hi95 = c(NA, NA, med$ci["97.5%", "indirect"], med$ci["97.5%", "direct"])), fill = TRUE)
    fwrite(res, sprintf("Output/Models/p2_h4_%s.csv", Sys.Date()))                    # estimates only: no player rows
    fwrite(med$draws, sprintf("Output/Boot/h2_chain_draws_%s.csv", Sys.Date()))       # bootstrap slope draws for stage 12
    print(res[, lapply(.SD, function(v) if (is.double(v)) round(v, 4) else v)])
  }
  if (identical(mode, "growth")) {
    suppressPackageStartupMessages(library(brms))
    set.seed(2027)
    panel <- build_growth_panel(read_clean("player_half"), read_clean("combine_capacity"), read_clean("players_master"),
                                tryCatch(read_clean("player_tdi"), error = function(e) NULL))
    write_clean(panel, "growth_panel")
    cat(sprintf("10 growth: panel %d player-halves, %d players; by group: %s; player-halves with a team TDI: %d\n",
                nrow(panel), uniqueN(panel$nfl_id), panel[, .N, by = grp][, paste(grp, N, collapse = " ")],
                panel[tdi_z != 0, .N]))
    t_fit <- system.time(fit <- fit_growth_model(panel))[["elapsed"]]
    dir.create("Clean_Data/Models", showWarnings = FALSE, recursive = TRUE)
    saveRDS(fit, "Clean_Data/Models/fit_growth.rds")                  # embeds the data: stays in Clean_Data
    sm <- growth_summary(fit)
    fwrite(sm$pop, sprintf("Output/Models/fit_growth_summary_%s.csv", Sys.Date()))
    cat(sprintf("  fit (compile + sample): %.1f min; max R-hat %.3f, min bulk ESS %.0f, min tail ESS %.0f, divergences %d (%s)\n",
                t_fit / 60, sm$diag$max_rhat, sm$diag$min_ess_bulk, sm$diag$min_ess_tail, as.integer(sm$diag$divergences),
                if (sm$diag$max_rhat < 1.01 && sm$diag$min_ess_bulk > 400 && sm$diag$min_ess_tail > 400) "usable" else "NOT usable"))
    print(sm$pop[grepl("^b_", variable), .(variable, mean = round(mean, 3), q2.5 = round(`2.5%`, 3), q97.5 = round(`97.5%`, 3), rhat = round(rhat, 3))])
    dr <- as_draws_df(fit)
    cat(sprintf("  P(t:ceiling_z > 0) = %.3f · P(t:tdi_z > 0) = %.3f (H5)\n",
                mean(dr$`b_t:ceiling_z` > 0), mean(dr$`b_t:tdi_z` > 0)))
  }
  if (identical(mode, "sbc")) {
    # the whole SBC in one process: the Stan model is compiled once (each compiler copy needs ~1.3 GB), then <workers>
    # forked refits run concurrently, each with 4 sequential chains, sharing the compiled binary
    suppressPackageStartupMessages(library(brms))
    args <- commandArgs(trailingOnly = TRUE)
    panels <- if (length(args) >= 2) as.integer(args[2]) else 100L
    workers <- if (length(args) >= 3) as.integer(args[3]) else 5L
    panel <- read_clean("growth_panel")
    fit <- readRDS("Clean_Data/Models/fit_growth.rds")
    t0 <- Sys.time()
    pdir <- "Output/SBC/panels"; dir.create(pdir, showWarnings = FALSE, recursive = TRUE)
    # one file per panel, written as each refit ends: a wall-time kill loses only the panels in flight, and a
    # resubmit resumes from what is on disk. Each panel's seed fixes its simulated data, so a resume is exact
    done <- as.integer(gsub("\\D", "", basename(Sys.glob(file.path(pdir, "panel_*.csv")))))
    todo <- setdiff(seq_len(panels), done)
    run_one <- function(k, cores, recompile = FALSE) {
      set.seed(2027 + k)                                              # the panel's own seed (simulated data + refit)
      r <- try(sbc_refit(fit, simulate_panel(panel), seed = 2027 + k, cores = cores, recompile = recompile), silent = TRUE)
      if (!inherits(r, "try-error"))
        fwrite(data.table(panel = k, lo = r$ci[["lo"]], hi = r$ci[["hi"]]), sprintf("%s/panel_%03d.csv", pdir, k))
      r
    }
    if (length(todo)) {
      first <- run_one(todo[1], cores = 4L, recompile = TRUE)
      if (!inherits(first, "try-error")) fit <- first$fit
      cat(sprintf("10 sbc: panel %d of %d done (compile + refit %.1f min); %d workers for the remaining %d\n",
                  todo[1], panels, as.numeric(difftime(Sys.time(), t0, units = "mins")), workers, length(todo) - 1L))
      invisible(mclapply(todo[-1], run_one, cores = 1L, mc.cores = workers, mc.set.seed = FALSE))
    }
    res <- rbindlist(lapply(sort(Sys.glob(file.path(pdir, "panel_*.csv"))), fread))
    fwrite(res[order(panel)], "Output/SBC/sbc_intervals.csv")         # interval bounds only: no competition rows
    cat(sprintf("10 sbc: %d of %d panels on disk after %.1f h\n", nrow(res), panels,
                as.numeric(difftime(Sys.time(), t0, units = "hours"))))
  }
  if (identical(mode, "sbc_summary")) {
    res <- fread("Output/SBC/sbc_intervals.csv")[!is.na(lo)]
    truth <- 0.25
    s <- data.table(panels = nrow(res), truth = truth,
                    coverage = mean(res$lo <= truth & res$hi >= truth),
                    power = mean(res$lo > 0), mean_width = mean(res$hi - res$lo))
    fwrite(s, sprintf("Output/SBC/sbc_summary_%s.csv", Sys.Date()))
    print(s)
    cat(sprintf("SBC: the 95%% interval of the ceiling x time slope covers the true value in %.0f%% of %d panels (%s)\n",
                100 * s$coverage, s$panels,
                if (s$coverage > 0.98) "conservative" else if (s$coverage < 0.90) "overconfident" else "well calibrated"))
  }
}
