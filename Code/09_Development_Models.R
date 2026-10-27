# 09_Development_Models.R — H1/H3 development models; design mode: simulation that fixes the G1 decision rule before H1 is run
# Inputs:  Clean_Data/plays.parquet (04), Clean_Data/combine_capacity.parquet (02), Clean_Data/players_master.parquet (01)
# Outputs: design mode: Output/SBC/g1_criterion_sim.csv (rates per rule and scenario; aggregates only, no player rows)
# Run:     Rscript Code/09_Development_Models.R design   (growth panel, brms models and sbc mode join in week 3)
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
  c(r = r, lo95 = unname(quantile(boot, 0.025)), lo975 = unname(quantile(boot, 0.0125)),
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
}
