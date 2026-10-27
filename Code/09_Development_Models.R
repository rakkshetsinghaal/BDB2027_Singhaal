# 09_Development_Models.R — H1/H3 development models: G1 rule simulation, pre-registered split-half H1 test, brms growth model
# Inputs:  Clean_Data/plays.parquet (04), combine_capacity.parquet (02), players_master.parquet (01),
#          player_half.parquet and player_season.parquet (06)
# Outputs: design: Output/SBC/g1_criterion_sim.csv · h1: Output/Models/h1_p1_<date>.csv (P1 + secondary gap test) ·
#          growth: Clean_Data/growth_panel.parquet, Clean_Data/Models/fit_growth.rds (embeds data),
#          Output/Models/fit_growth_summary_<date>.csv (population-level parameters only). Output/ files hold no player rows
# Run:     Rscript Code/09_Development_Models.R design | h1 | growth   (growth: 4 cores; also times one SBC refit)
suppressPackageStartupMessages(library(parallel))

# ---- Design constants (Blueprint 4.1, 6.7a) ----
HALF_RELIABILITY <- 0.97 / (2 - 0.97)               # DL in-game burst: full-season split-half SB 0.97 -> one half ~0.94
SEASON_RELIABILITY <- 0.97
SIM_BETAS <- c(0, 0.1, 0.2, 0.3, 0.4, 0.5)           # true growth per SD of Combine ceiling (0 = null)
SIM_GROWTH_SD <- c(0.3, 0.6)                         # true growth SD not explained by the ceiling (assumed: not estimated from outcomes)
SIM_REPS <- 2000L                                    # Monte Carlo SE of a 5% rate ~0.5 points
SIM_B <- 1000L; SIM_P <- 2000L                       # bootstrap and permutation draws per simulated test (Blueprint 6.1 minimums)

# ---- H1 panel predictors (no outcomes) ----
# Returns one row per eligible rookie of the group with the split-half H1 predictors only: Combine ceiling, rookie half-A burst
# (raw and over expected), log pick. Eligibility mirrors 00_Validate_Core check 6; year-2 burst values are never computed here.
h1_panel_predictors <- function(plays, cap, pm, group = "DL") {
  X <- plays[season_type == "REG" & has_track]
  X[, half := frank(game_id, ties.method = "dense") %% 2L]   # half A = 0, half B = 1, as in the validated pilot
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

# ---- Simulated split-half growth ----
# Returns growth for both co-primary metrics for one simulated panel: true rookie level drawn given the real half-A burst,
# true growth = beta * ceiling + noise, then half B and year 2 re-measured with the measured reliabilities
simulate_growth <- function(G, beta, growth_sd) {
  n <- nrow(G); rel_h <- HALF_RELIABILITY
  # true growth and the play-level measurement errors are shared: both metrics come from the same players' same plays
  # (burst_oe = burst minus a smooth situation prediction); they differ only in each player's true level (context)
  g <- beta * G$cap_z + growth_sd * rnorm(n)
  eB <- rnorm(n, 0, sqrt(1 - rel_h))                                       # same error variance as half A
  e2 <- rnorm(n, 0, sqrt(rel_h * (1 - SEASON_RELIABILITY) / SEASON_RELIABILITY))
  draw <- function(y1A_z) {
    theta1 <- rel_h * y1A_z + sqrt(rel_h * (1 - rel_h)) * rnorm(n)        # true level given the observed half (var 1 scale)
    y1B <- theta1 + eB
    y2 <- theta1 + g + e2
    zs <- function(v) (v - mean(v)) / sd(v)
    zs(y2) - zs(y1B)                                                       # growth exactly as the H1 test defines it
  }
  list(raw = draw(G$y1A_z), oe = draw(G$y1A_oe_z))
}

# ---- G1 decision-rule simulation ----
# Returns, per scenario, the pass rate of each candidate G1 rule (false-positive rate when beta = 0, power otherwise)
g1_criterion_sim <- function(G, reps = SIM_REPS, cores = 4L) {
  grid <- CJ(beta = SIM_BETAS, growth_sd = SIM_GROWTH_SD)
  rbindlist(lapply(seq_len(nrow(grid)), function(k) {
    sims <- mclapply(seq_len(reps), function(s) {
      gr <- simulate_growth(G, grid$beta[k], grid$growth_sd[k])
      Z <- as.matrix(G[, .(y1A_z, logpick)]); Zo <- as.matrix(G[, .(y1A_oe_z, logpick)])
      rbind(fast_partial(G$cap_z, gr$raw, Z), fast_partial(G$cap_z, gr$oe, Zo))
    }, mc.cores = cores, mc.set.seed = TRUE)
    raw <- do.call(rbind, lapply(sims, `[`, 1, )); oe <- do.call(rbind, lapply(sims, `[`, 2, ))
    data.table(beta = grid$beta[k], growth_sd = grid$growth_sd[k], n_players = nrow(G), mean_r_raw = mean(raw[, "r"]),
               # single metric (raw), the candidate rules
               boot_ci_above0 = mean(raw[, "lo95"] > 0),
               gate_r25_and_ci = mean(raw[, "r"] >= 0.25 & raw[, "lo95"] > 0),
               perm_two_sided = mean(raw[, "p_two"] < 0.05 & raw[, "r"] > 0),
               perm_one_sided = mean(raw[, "p_one"] < 0.05),
               # co-primary raw + over-expected with Holm: G1 passes if the smaller p survives alpha / 2
               holm_perm_one = mean(pmin(raw[, "p_one"], oe[, "p_one"]) < 0.025),
               holm_perm_two = mean(pmin(raw[, "p_two"] * (raw[, "r"] > 0) + (raw[, "r"] <= 0),
                                         oe[, "p_two"] * (oe[, "r"] > 0) + (oe[, "r"] <= 0)) < 0.025),
               holm_boot = mean(raw[, "lo975"] > 0 | oe[, "lo975"] > 0))
  }))
}

# ---- P1: split-half H1 panel from the player tables (06) ----
# Returns the pre-registered P1 panel (Preregistration section 4): rookies of the group with >= 100 REG tracked plays in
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

# Returns a named list of TRUE/FALSE checks: the panel from the player tables equals the one built from plays (the design
# simulation's panel) and reproduces 00_Validate_Core check 6 with the validated partial_cor_test()
check_h1_panel <- function(G, G_plays) {
  same <- merge(G[, .(nfl_id, y1A)], G_plays[, .(nfl_id, y1A_p = y1A)], by = "nfl_id")
  t6 <- partial_cor_test(G, "cap_z", "growth", c("y1A_z", "logpick"))   # B 1000, P 2000, seed 1, as in 00_Validate_Core
  cat(sprintf("  00_Validate_Core check 6 on this panel: %s (Blueprint 4.2: +0.36)\n", fmt_test(t6)))
  list("panel N = 31 (pilot 31) and the same players as the plays-based panel" =
         nrow(G) == 31L && nrow(same) == nrow(G) && nrow(G_plays) == nrow(G),
       "half-A burst identical to the plays-based panel" = isTRUE(all.equal(same$y1A, same$y1A_p)),
       "no missing values in the test columns" = !anyNA(G[, .(cap_z, growth, growth_oe, y1A_z, y1A_oe_z, logpick)]),
       "check 6 reproduced: r within 0.03 of +0.36" = abs(t6$r - 0.36) <= 0.03)
}

# Returns the P1 result for both co-primary versions (one-sided permutation p from 10,000 shuffles, 95% bootstrap interval
# from 10,000 resamples) with the Holm decision, plus the pre-registered secondary ceiling-gap test (BH comes later, once
# the whole H1 family has run)
h1_tests <- function(G, B = 10000L, P = 10000L) {
  set.seed(2027)
  one <- function(x, y, Z) as.list(fast_partial(x, y, as.matrix(Z), B, P))
  res <- rbindlist(list(
    c(list(type = "primary P1", version = "raw"), one(G$cap_z, G$growth, G[, .(y1A_z, logpick)])),
    c(list(type = "primary P1", version = "burst_oe"), one(G$cap_z, G$growth_oe, G[, .(y1A_oe_z, logpick)])),
    c(list(type = "secondary H1 gap", version = "raw"), one(G$gap, G$growth, G[, .(logpick)])),
    c(list(type = "secondary H1 gap", version = "burst_oe"), one(G$gap_oe, G$growth_oe, G[, .(logpick)]))))
  res[, n := nrow(G)]
  # Holm over the two P1 versions: the smaller p is tested at 0.025; only if it passes is the other tested at 0.05
  p <- res[type == "primary P1", p_one]; o <- order(p); rej <- logical(2)
  rej[o[1]] <- p[o[1]] <= 0.025; rej[o[2]] <- rej[o[1]] && p[o[2]] <= 0.05
  res[type == "primary P1", holm_reject := rej]
  res[, g1_pass := rej[o[1]]]
  res[, lo975 := NULL]
  setcolorder(res, c("type", "version", "n"))
}

# Returns the ceiling-gap -> growth partial r under several analysis choices, to find which one the pilot's +0.42 used
gap_variants <- function(G) {
  pr <- function(x, y, Z, rank_it) {
    f <- if (rank_it) rank else identity
    q <- qr(cbind(rep(1, length(x)), if (ncol(Z)) apply(Z, 2, f) else NULL))
    cor(qr.resid(q, f(x)), qr.resid(q, f(y)))
  }
  CJ(method = c("spearman", "pearson"), control = c("logpick", "none"), gap_from = c("half A", "full rookie season"))[
    , r := mapply(function(m, ctl, gf) {
      gap <- G$cap_z - if (gf == "half A") G$y1A_z else G$y1_z
      Z <- if (ctl == "logpick") as.matrix(G[, .(logpick)]) else matrix(nrow = nrow(G), ncol = 0)
      pr(gap, G$growth, Z, m == "spearman")
    }, method, control, gap_from)][]
}

# ---- Hierarchical growth model (Blueprint 6.7b, Appendix E) ----
# Returns the growth panel: one row per player x season half (t = yr - 1 + 0.5 for weeks 10-18) with >= min_snaps relevant
# snaps; burst over expected z-scored within group with its standard error on the same scale; player-level ceiling, rookie
# half-A motor and log pick z-scored within group (each player counted once). The TDI joins with stage 11 (week 5)
build_growth_panel <- function(half, cap, pm, min_snaps = 20L) {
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
  merge(p[, .(nfl_id, grp, season, yr, t, burst_z, burst_se)], pz[, .(nfl_id, ceiling_z, motor_z, logpick_z)], by = "nfl_id")
}

# Returns the brms growth fit: Appendix E formula (without tdi_z until stage 11) and priors, Preregistration section 8 settings.
# Deviation (Oct 27, Preregistration section 9): with only 5 position groups the student_t(3, 0, 0.5) prior let the group SDs
# wander into a funnel (151 divergences, one chain stuck at sd_grp__t ~ 0.9); a half-normal(0, 0.25) prior on the group SDs
# (groups unlikely to differ by more than ~0.5 SD of burst per season) and adapt_delta 0.99 give 0 divergences
fit_growth_model <- function(panel, chains = 4L, cores = 4L) {
  suppressPackageStartupMessages(library(brms))
  form <- bf(burst_z | se(burst_se, sigma = TRUE) ~ 1 + t * (ceiling_z + motor_z + logpick_z) +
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

# ---- Simulation-based calibration (Appendix E) ----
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
  if (identical(mode, "design")) {
    RNGkind("L'Ecuyer-CMRG"); set.seed(2027)           # reproducible parallel streams for mclapply
    G <- h1_panel_predictors(read_clean("plays"), read_clean("combine_capacity"), read_clean("players_master"))
    cat(sprintf("09 design: DL H1 panel N = %d (pilot 31); half-A raw vs over-expected burst r = %.2f\n",
                nrow(G), cor(G$y1A, G$y1A_oe)))
    res <- g1_criterion_sim(G)
    dir.create("Output/SBC", showWarnings = FALSE, recursive = TRUE)
    fwrite(res, "Output/SBC/g1_criterion_sim.csv")
    print(res[, lapply(.SD, function(v) if (is.double(v)) round(v, 3) else v)])
  }
  if (identical(mode, "h1")) {
    pm <- read_clean("players_master"); cap <- read_clean("combine_capacity")
    G <- h1_growth_panel(read_clean("player_half"), read_clean("player_season"), cap, pm)
    cat("09 h1 checks:\n"); report_checks(check_h1_panel(G, h1_panel_predictors(read_clean("plays"), cap, pm)), "09 h1")
    res <- h1_tests(G)
    dir.create("Output/Models", showWarnings = FALSE, recursive = TRUE)
    fwrite(res, sprintf("Output/Models/h1_p1_%s.csv", Sys.Date()))   # estimates and p-values only: no player rows
    print(res[, lapply(.SD, function(v) if (is.double(v)) round(v, 4) else v)])
    cat(sprintf("G1 (P1, Holm over raw and burst_oe, one-sided): %s\n", if (res$g1_pass[1]) "PASS" else "NOT PASSED"))
    cat("ceiling gap -> growth under other analysis choices (00_Validate_Core comment expects +0.42):\n")
    print(gap_variants(G)[, r := round(r, 3)])
  }
  if (identical(mode, "growth")) {
    suppressPackageStartupMessages(library(brms))
    set.seed(2027)
    panel <- build_growth_panel(read_clean("player_half"), read_clean("combine_capacity"), read_clean("players_master"))
    write_clean(panel, "growth_panel")
    cat(sprintf("09 growth: panel %d player-halves, %d players; by group: %s\n", nrow(panel), uniqueN(panel$nfl_id),
                panel[, .N, by = grp][, paste(grp, N, collapse = " ")]))
    t_fit <- system.time(fit <- fit_growth_model(panel))[["elapsed"]]
    dir.create("Clean_Data/Models", showWarnings = FALSE, recursive = TRUE)
    saveRDS(fit, "Clean_Data/Models/fit_growth.rds")                  # embeds the data: stays in Clean_Data
    sm <- growth_summary(fit)
    fwrite(sm$pop, sprintf("Output/Models/fit_growth_summary_%s.csv", Sys.Date()))
    cat(sprintf("  fit (compile + sample): %.1f min; max R-hat %.3f, min bulk ESS %.0f, min tail ESS %.0f, divergences %d (%s)\n",
                t_fit / 60, sm$diag$max_rhat, sm$diag$min_ess_bulk, sm$diag$min_ess_tail, as.integer(sm$diag$divergences),
                if (sm$diag$max_rhat < 1.01 && sm$diag$min_ess_bulk > 400 && sm$diag$min_ess_tail > 400) "usable" else "NOT usable"))
    print(sm$pop[grepl("^b_", variable), .(variable, mean = round(mean, 3), q2.5 = round(`2.5%`, 3), q97.5 = round(`97.5%`, 3), rhat = round(rhat, 3))])
    cat(sprintf("  P(t:ceiling_z > 0) = %.3f (not reportable until SBC coverage is 90-98%%, Preregistration section 5)\n",
                mean(as_draws_df(fit)$`b_t:ceiling_z` > 0)))
    t_ref <- system.time(ci <- sbc_refit(fit, simulate_panel(panel), seed = 2028)$ci)[["elapsed"]]
    cat(sprintf("  one SBC refit: %.1f min (interval %.2f to %.2f, true 0.25); 100 panels: %.1f h one at a time, %.1f h two at a time, %.1f h four at a time\n",
                t_ref / 60, ci[["lo"]], ci[["hi"]], 100 * t_ref / 3600, 50 * t_ref / 3600, 25 * t_ref / 3600))
  }
}
