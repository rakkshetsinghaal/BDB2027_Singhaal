# 02_Combine_Features.R — per-player capacity envelope (S0, A0, tau, v40, Dmax, Lmax), drill explosiveness, technique gap
# Inputs:  Clean_Data/combine_tracking.parquet, Clean_Data/players_master.parquet (from 01)
# Outputs: Clean_Data/combine_capacity.parquet
# Run:     Rscript Code/02_Combine_Features.R   (from the project root; or through Bash/03_Run_Pipeline.sh)

# ---- Drill sets (Blueprint 6.2a) ----
BRAKE_DRILLS <- c("SHORT_SHUTTLE", "THREE_CONE_DRILL")   # the two timed agility tests: full stops and reversals
CURVE_DRILLS <- c("THREE_CONE_DRILL", "RUN_THE_HOOP_DRILL")   # drills built around running a curve at speed
MIN_TURN_SPEED <- 2                                   # yd/s; below this, frame-to-frame heading is mostly noise

# ---- Braking capacity ----
# Returns one row per player: Dmax = largest 0.3 s average deceleration (yd/s^2, positive) over braking drills
dmax_braking <- function(ct) {
  d <- ct[drill_name %in% BRAKE_DRILLS]
  d[, acc3 := frollmean(acc, 3, align = "center"), by = event_id]   # 3 frames = 0.3 s
  d[, .(Dmax = -min(acc3, na.rm = TRUE)), by = nfl_id]
}

# ---- Lateral grip ----
# Returns one row per player: Lmax = highest centripetal acceleration (speed x turning rate, yd/s^2) held for 0.3 s
lmax_grip <- function(ct) {
  d <- ct[drill_name %in% CURVE_DRILLS]
  # dir is degrees clockwise from +y (trap 2); wrap each change into (-180, 180] before differencing
  d[, dh := { h <- dir * pi / 180; c(NA, atan2(sin(diff(h)), cos(diff(h)))) }, by = event_id]
  d[, omega := frollmean(dh, 2, align = "left") / 0.1, by = event_id]   # rad/s from the two steps around each frame
  d[, lat := fifelse(ss >= MIN_TURN_SPEED, ss * abs(omega), NA_real_)]
  d[, lat3 := frollapply(lat, 3, min, align = "center"), by = event_id]   # 'sustained' = the weakest of 3 frames
  d[, .(Lmax = max(lat3, na.rm = TRUE)), by = nfl_id][is.finite(Lmax)]
}

# ---- Technique gap (agility residual) ----
# Returns one row per player: tech_gap = mean z-residual of official 3-cone and shuttle given S0, A0, weight (within group);
# positive = slower than his engine predicts
agility_residual <- function(cap, pm) {
  d <- merge(cap[, .(nfl_id, S0, A0)], pm[!is.na(grp), .(nfl_id, grp, combine_weight, three_cone, short_shuttle)], by = "nfl_id")
  resid_z <- function(y, S0, A0, w) {
    ok <- !is.na(y) & !is.na(S0) & !is.na(A0) & !is.na(w); out <- rep(NA_real_, length(y))
    if (sum(ok) >= 10) { r <- residuals(lm(y[ok] ~ S0[ok] + A0[ok] + w[ok])); out[ok] <- (r - mean(r)) / sd(r) }
    out
  }
  d[, `:=`(cone_z = resid_z(three_cone, S0, A0, combine_weight), shuttle_z = resid_z(short_shuttle, S0, A0, combine_weight)), by = grp]
  d[, tech_gap := rowMeans(cbind(cone_z, shuttle_z), na.rm = TRUE)]
  d[is.finite(tech_gap), .(nfl_id, tech_gap)]
}

# ---- Combine capacity table ----
# Returns one row per player with tracking: S0, A0, tau, v40, drill_expl (validated core) plus Dmax, Lmax, tech_gap
build_combine_capacity <- function(ct, pm) {
  cap <- capacity_envelope(ct, pm)
  cap[, tau := S0 / A0]                               # capacity_envelope() averages A0 per attempt, so this is the effective tau
  cap <- Reduce(function(a, b) merge(a, b, by = "nfl_id", all.x = TRUE), list(cap, dmax_braking(ct), lmax_grip(ct)))
  merge(cap, agility_residual(cap, pm), by = "nfl_id", all.x = TRUE)
}

# ---- Ghost cross-check ----
# Returns the deterministic 3-cone ghost time at the median capacity of 3-cone runners and the time saved by +10% per lever
ghost_check <- function(cap, ct) {
  cone <- cap[nfl_id %in% ct[drill_name == "THREE_CONE_DRILL", unique(nfl_id)]]
  med <- cone[, lapply(.SD, median, na.rm = TRUE), .SDcols = c("S0", "A0", "Dmax", "Lmax")]
  course <- densify_course(THREE_CONE_WP, THREE_CONE_STOPS)
  run <- function(m) min_time_profile(course, m$S0, m$A0, m$Dmax, m$Lmax)$time
  base <- run(med)
  levers <- vapply(names(med), function(k) { m <- copy(med); set(m, j = k, value = m[[k]] * 1.1); base - run(m) }, numeric(1))
  list(median = med, time = base, saved_by_10pct = levers)
}

# ---- Run ----
if (sys.nframe() == 0L) {
  source("Code/Helpers/01_Core_Functions.R"); source("Code/Helpers/02_Ghost_Baseline.R"); source("Code/Helpers/03_Io_Functions.R")
  ct <- prep_combine_tracking(read_clean("combine_tracking"))
  pm <- read_clean("players_master")
  cap <- build_combine_capacity(ct, pm)
  write_clean(cap, "combine_capacity")
  cat("02_Combine_Features: players with S0", sum(!is.na(cap$S0)), "| drill_expl", sum(!is.na(cap$drill_expl)),
      "| Dmax", sum(!is.na(cap$Dmax)), "| Lmax", sum(!is.na(cap$Lmax)), "| tech_gap", sum(!is.na(cap$tech_gap)), "\n")
  chk <- merge(cap, pm[, .(nfl_id, three_cone, short_shuttle)], by = "nfl_id")
  cat(sprintf("  face validity (expect negative): Dmax vs shuttle r=%.2f, Dmax vs 3-cone r=%.2f, Lmax vs 3-cone r=%.2f\n",
              cor(chk$Dmax, chk$short_shuttle, use = "complete"), cor(chk$Dmax, chk$three_cone, use = "complete"),
              cor(chk$Lmax, chk$three_cone, use = "complete")))
  g <- ghost_check(cap, ct)
  cat(sprintf("  median capacity: S0 %.2f yd/s, A0 %.2f, Dmax %.2f, Lmax %.2f yd/s^2\n", g$median$S0, g$median$A0, g$median$Dmax, g$median$Lmax))
  cat(sprintf("  ghost 3-cone at median capacity: %.2f s (Blueprint 4.2: 6.84 s); +10%% saves %s\n", g$time,
              paste(sprintf("%s %.2f s", names(g$saved_by_10pct), g$saved_by_10pct), collapse = ", ")),
      "(expect Lmax 0.11 > A0 0.10 > Dmax 0.09 > S0 0.02)\n")
}
