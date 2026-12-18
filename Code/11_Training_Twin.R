# 11_Training_Twin.R — "digital twin" training simulator: what would each training program buy each pass rusher?
# Monte Carlo capacity gains -> deterministic ghost time gain, A0-driven explosiveness gain -> pressures per 100 rushes
# through the H2 chain draws (10 p2); a mind-first program -> role growth through the H3 motor draws (09 role)
# Inputs:  Clean_Data/courses.parquet, ghost_baseline.parquet (07), combine_capacity.parquet, combine_tracking.parquet (02),
#          players_master.parquet (01), player_career.parquet (06); Output/Boot/h2_chain_draws_<date>.csv (10 p2),
#          Output/Boot/h3_motor_draws_<date>.csv (09 role)
# Outputs: Clean_Data/twin.parquet (player x program quantiles), Clean_Data/twin_cards.parquet (card data per DL player),
#          Output/Models/twin_summary_<date>.csv (program-level aggregates only)
# Run:     Rscript Code/11_Training_Twin.R   (from the project root; minutes; or step 'twin' of Bash/02_Run_All.sh)

N_DRAWS <- 1000L   # Monte Carlo draws per player x program

# Relative capacity gains for one 8-12 week training block, as uniform ranges. They are assumptions informed by training
# reviews (resisted sprints and plyometrics for A0: Petrakos et al. 2016, Alcaraz et al. 2018, Slimani et al. 2016;
# eccentric and deceleration work for Dmax: Harper & Kiely 2018; change-of-direction work for Lmax: Nygaard Falch et al.
# 2019; maximum-velocity work for S0), not estimates from this data; mind_first acts on motor (in SD) through the H3 role
# model instead of the ghost (moderate effects of mental-skills programs: Brown & Fletcher 2017)
PROGRAMS <- list(
  speed_first   = list(S0 = c(0.01, 0.03), A0 = c(0.02, 0.05), Dmax = c(0.00, 0.02), Lmax = c(0.00, 0.02)),
  power_first   = list(S0 = c(0.00, 0.01), A0 = c(0.03, 0.06), Dmax = c(0.01, 0.03), Lmax = c(0.00, 0.02)),
  agility_first = list(S0 = c(0.00, 0.01), A0 = c(0.00, 0.02), Dmax = c(0.03, 0.08), Lmax = c(0.02, 0.06)),
  mind_first    = list(motor_sd = c(0.2, 0.5)))

# Returns one row per player with position drills: how many explosiveness z-units one relative unit of peak-acceleration
# gain is worth (own best amax over the drill's sd, averaged over his own-group drills) — the physical link from a
# capacity gain to drill_expl, with no extra estimation
expl_gain_scale <- function(ct, players) {
  pk <- ct[startsWith(drill_type, "SKILL"), .(amax = max(acc)), by = .(nfl_id, drill_type, drill_name)]
  pk <- merge(pk, players[, .(nfl_id, grp)], by = "nfl_id")[drill_type == OWN_DRILLS[grp]]
  pk[, sd_drill := sd(amax), by = drill_name]
  pk[, .(dz_per_relgain = mean(amax / sd_drill)), by = nfl_id]
}

# Returns the ghost-time saving draws (s) for one player and program: capacity gains drawn uniformly, run through the
# deterministic minimum-time profile on the course
ghost_savings <- function(cc, cap_row, prog, draws = N_DRAWS) {
  base <- min_time_profile(cc, cap_row$S0, cap_row$A0, cap_row$Dmax, cap_row$Lmax)$time
  g <- vapply(c("S0", "A0", "Dmax", "Lmax"), function(nm) runif(draws, prog[[nm]][1], prog[[nm]][2]), numeric(draws))
  dt <- vapply(seq_len(draws), function(i) base - min_time_profile(cc, cap_row$S0 * (1 + g[i, "S0"]), cap_row$A0 * (1 + g[i, "A0"]),
                                                                   cap_row$Dmax * (1 + g[i, "Dmax"]), cap_row$Lmax * (1 + g[i, "Lmax"]))$time,
               numeric(1))
  list(dt = dt, a0 = g[, "A0"], base = base)
}

# Returns quantiles of a draw vector as a one-row data.table (50% and 80% intervals)
qtab <- function(v, prefix) {
  q <- quantile(v, c(0.10, 0.25, 0.50, 0.75, 0.90), na.rm = TRUE)
  setNames(as.list(q), paste0(prefix, c("_q10", "_q25", "_q50", "_q75", "_q90")))
}

# Returns the twin table: one row per DL player x program with the ghost-time, pressure (per 100 rushes, H2 chain:
# indirect through in-game burst; total effect as sensitivity) and role (% snaps per game, H3) gain quantiles
build_twin <- function(cc, cap, scale, h2, h3, players) {
  dl <- merge(cap[!is.na(drill_expl)], players[grp == "DL", .(nfl_id, display_name, draft_year, logpick)], by = "nfl_id")
  # Dmax and Lmax come from the agility drills many DL skipped: the twin is decision support, so missing capacities are
  # filled with the DL median and flagged (cap_imputed) — cards must show the flag, and no hypothesis test uses this
  caps4 <- c("S0", "A0", "Dmax", "Lmax")
  dl[, cap_imputed := !complete.cases(.SD), .SDcols = caps4]
  dl[, (caps4) := lapply(.SD, function(v) fcoalesce(v, median(v, na.rm = TRUE))), .SDcols = caps4]
  dl <- merge(dl, scale, by = "nfl_id")
  sd_expl <- sd(dl$drill_expl)   # drill_expl z-units per panel SD: the H2 slopes are per SD of drill_expl
  twin <- rbindlist(lapply(seq_len(nrow(dl)), function(i) {
    row <- dl[i]
    rbindlist(lapply(names(PROGRAMS), function(pg) {
      p <- PROGRAMS[[pg]]
      if (pg == "mind_first") {
        dmotor <- runif(N_DRAWS, p$motor_sd[1], p$motor_sd[2])
        drole <- 100 * (exp(sample(h3$b_motor_z, N_DRAWS, replace = TRUE) * dmotor) - 1)
        return(cbind(data.table(nfl_id = row$nfl_id, program = pg, cap_imputed = row$cap_imputed, ghost_base = NA_real_),
                     as.data.table(qtab(drole, "role"))))
      }
      gs <- ghost_savings(cc, row, p)
      dexpl_sd <- (gs$a0 * row$dz_per_relgain) / sd_expl                    # A0 gain -> drill_expl, in panel SDs
      j <- sample.int(nrow(h2), N_DRAWS, replace = TRUE)
      dpress <- 100 * h2$indirect[j] * dexpl_sd                             # the H2 chain: through in-game burst
      dpress_tot <- 100 * h2$total[j] * dexpl_sd                            # sensitivity: total effect
      cbind(data.table(nfl_id = row$nfl_id, program = pg, cap_imputed = row$cap_imputed, ghost_base = gs$base),
            as.data.table(c(qtab(gs$dt, "dt"), qtab(dpress, "press"), qtab(dpress_tot, "press_tot"))))
    }), fill = TRUE)
  }))
  list(twin = twin, dl = dl)
}

# Returns the card table: one row per DL player with ceiling and realization percentiles, motor percentile, top two
# physical levers from the ghost sensitivities and the best program's expected gains
build_cards <- function(twin, sens, cap, career, mind, players) {
  pct <- function(v) round(100 * frank(v, ties.method = "average") / sum(!is.na(v)))
  dl <- merge(players[grp == "DL", .(nfl_id, display_name, draft_year, draft_overall_pick)],
              cap[, .(nfl_id, drill_expl, tech_gap)], by = "nfl_id")
  dl <- merge(dl, career[, .(nfl_id, burst, press_rate, rush_snaps)], by = "nfl_id", all.x = TRUE)
  dl <- merge(dl, mind[, .(nfl_id, motor)], by = "nfl_id", all.x = TRUE)
  dl <- merge(dl, sens, by = "nfl_id")
  dl[, `:=`(ceiling_pct = pct(drill_expl), burst_pct = pct(burst), motor_pct = pct(motor),
            realization = pct(burst) - pct(drill_expl))]
  saves <- c("save_S0", "save_A0", "save_Dmax", "save_Lmax")
  lever_names <- c(save_S0 = "top speed", save_A0 = "first-step acceleration", save_Dmax = "braking", save_Lmax = "lateral grip")
  dl[, c("lever1", "lever2") := {
    o <- apply(.SD, 1, function(r) names(sort(r, decreasing = TRUE))[1:2])
    .(lever_names[o[1, ]], lever_names[o[2, ]]) }, .SDcols = saves]
  best <- twin[program != "mind_first"][order(nfl_id, -press_q50)][, .SD[1], by = nfl_id,
               .SDcols = c("program", "dt_q50", "press_q10", "press_q25", "press_q50", "press_q75", "press_q90")]
  merge(dl, best, by = "nfl_id")
}

# Returns a named list of TRUE/FALSE checks on the twin tables
check_twin <- function(twin, cards) {
  phys <- twin[program != "mind_first"]
  list(
    ">= 100 DL players simulated" = uniqueN(twin$nfl_id) >= 100L,
    "every physical program makes the ghost faster (median saving > 0)" = phys[, all(dt_q50 > 0)],
    "pressure gains are finite and small (median < 2 per 100 rushes)" = phys[, all(is.finite(press_q50)) && max(press_q50) < 2],
    "agility_first saves the most 3-cone time for most players" =
      phys[, .SD[which.max(dt_q50), program], by = nfl_id][, mean(V1 == "agility_first") > 0.5],
    "mind_first role gains are finite for every player" = twin[program == "mind_first", all(is.finite(role_q50))],
    "cards: one per player with levers and a best program" = !anyDuplicated(cards$nfl_id) && !anyNA(cards$lever1))
}

# ---- Run ----
if (sys.nframe() == 0L) {
  source("Code/Helpers/01_Core_Functions.R"); source("Code/Helpers/02_Ghost_Baseline.R"); source("Code/Helpers/03_Io_Functions.R")
  set.seed(2027)
  latest_boot <- function(name) { f <- sort(list.files("Output/Boot", pattern = paste0("^", name, "_\\d{4}.*\\.csv$"), full.names = TRUE)); fread(tail(f, 1)) }
  h2 <- latest_boot("h2_chain_draws"); h3 <- latest_boot("h3_motor_draws")
  courses <- read_clean("courses"); cap <- read_clean("combine_capacity"); pm <- read_clean("players_master")
  cw <- courses[drill_name == "THREE_CONE_DRILL"]
  cc <- densify_course(as.matrix(cw[, .(x, y)]), which(cw$touch))
  ct <- prep_combine_tracking(read_clean("combine_tracking"))
  scale <- expl_gain_scale(ct, pm)
  bt <- build_twin(cc, cap, scale, h2, h3, pm)
  twin <- bt$twin
  # lever sensitivities on the same (imputed where needed) capacities, through stage 07's ghost_times()
  source("Code/07_Ghost_Environment.R")   # function definitions only: its run code sits under sys.nframe()
  sens <- ghost_times(list(wp = as.matrix(cw[, .(x, y)]), stops = which(cw$touch)), bt$dl)
  sens <- merge(sens, bt$dl[, .(nfl_id, cap_imputed)], by = "nfl_id")
  cards <- build_cards(twin, sens, cap, read_clean("player_career"), read_clean("mind"), pm)
  cat("11_Training_Twin checks:\n"); report_checks(check_twin(twin, cards), "11_Training_Twin")
  write_clean(twin, "twin"); write_clean(cards, "twin_cards")
  summ <- twin[, c(list(players = uniqueN(nfl_id)), lapply(.SD, function(v) round(median(v, na.rm = TRUE), 3))),
               by = program, .SDcols = c("dt_q50", "press_q50", "press_tot_q50", "role_q50")]
  dir.create("Output/Models", showWarnings = FALSE, recursive = TRUE)
  fwrite(summ, sprintf("Output/Models/twin_summary_%s.csv", Sys.Date()))
  cat("11_Training_Twin: per-program medians over players (3-cone s saved; pressures per 100 rushes via the burst chain\n",
      " and as the total effect; mind_first: % snaps-per-game growth):\n")
  print(summ)
}
