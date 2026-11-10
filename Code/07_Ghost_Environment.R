# 07_Ghost_Environment.R — median human course per agility drill, deterministic ghost per player, ghost gap and lever sensitivities
# Inputs:  Clean_Data/combine_tracking.parquet, players_master.parquet (01), combine_capacity.parquet (02)
# Outputs: Clean_Data/courses.parquet (waypoints + touch flags per drill), Clean_Data/ghost_baseline.parquet (player x drill)
# Run:     Rscript Code/07_Ghost_Environment.R   (from the project root; or through Bash/03_Run_Pipeline.sh)
#          DL drill courses (hoop, four-bag, run-and-club, pass rush) were de-scoped Nov 9: the calibrated ghost
#          runs on the 3-cone (Blueprint 6.2d); their free-form paths need per-drill course logic with no official time to check

# ---- Course specs (Blueprint 6.2d) ----
# points per leg (start -> touch 1 -> touch 2 -> finish); the shuttle's legs and the 3-cone's first two are straight lines
COURSE_LEGS <- list(THREE_CONE_DRILL = c(2L, 2L, 17L), SHORT_SHUTTLE = c(5L, 5L, 5L))
OFFICIAL_TIME <- c(THREE_CONE_DRILL = "three_cone", SHORT_SHUTTLE = "short_shuttle")
TOUCH_MAX_SPEED <- 1.5   # yd/s; a touch is a speed minimum below this (the runner reverses), at least 0.5 s apart
LEVER_STEP <- 0.05       # sensitivities: time saved by +5% in one capacity
# Drills whose ghost bounds human times. On the shuttle the ghost is slower than the official time for most players
# (Oct 27: median 4.79 vs 4.45 s; runners do stop at the touches, ~0.3 yd/s), so sprint-derived A0 and Dmax understate
# stop-start ability over 4-7 yd legs; its ghost_gap stays unused until a short-leg calibration resolves this
CALIBRATED_DRILLS <- "THREE_CONE_DRILL"

# ---- Course extraction ----
# Returns the frame indices of the two touches in one attempt (the two lowest speed minima below TOUCH_MAX_SPEED that are
# >= 5 frames apart), or NULL when the attempt does not show two clear reversals
find_touches <- function(ss) {
  n <- length(ss); if (n < 20L) return(NULL)
  i <- 4:(n - 5L)
  cand <- i[ss[i] <= ss[i - 1L] & ss[i] <= ss[i + 1L] & ss[i] < TOUCH_MAX_SPEED]
  keep <- integer()
  for (k in cand[order(ss[cand])]) if (all(abs(k - keep) >= 5L)) keep <- c(keep, k)
  if (length(keep) < 2L) NULL else sort(keep[1:2])
}

# Returns the leg resampled to n points at equal arc-length fractions
resample_leg <- function(xy, n) {
  d <- c(0, cumsum(sqrt(rowSums(diff(xy)^2))))
  if (max(d) <= 0) return(NULL)
  f <- seq(0, max(d), length.out = n)
  cbind(approx(d, xy[, 1], f, ties = "ordered")$y, approx(d, xy[, 2], f, ties = "ordered")$y)
}

# Returns one attempt as standardized waypoints (start at the origin, first touch on +x; the 3-cone mirrored so its
# lateral leg runs toward -y as in THREE_CONE_WP), or NULL if its touches cannot be found
standardize_attempt <- function(x, y, ss, legs, mirror_lateral) {
  tch <- find_touches(ss); if (is.null(tch)) return(NULL)
  xy <- cbind(x - x[1], y - y[1])
  th <- atan2(xy[tch[1], 2], xy[tch[1], 1])
  xy <- xy %*% matrix(c(cos(th), sin(th), -sin(th), cos(th)), 2)   # rotate by -th (row vectors)
  if (mirror_lateral && mean(xy[tch[2]:nrow(xy), 2]) > 0) xy[, 2] <- -xy[, 2]
  cuts <- c(1L, tch, nrow(xy))
  parts <- lapply(1:3, function(k) resample_leg(xy[cuts[k]:cuts[k + 1L], , drop = FALSE], legs[k]))
  if (any(vapply(parts, is.null, TRUE))) return(NULL)
  do.call(rbind, c(parts[1], lapply(parts[2:3], function(p) p[-1, , drop = FALSE])))   # legs share their end points
}

# Returns list(wp = median waypoint matrix, stops = touch rows, n_used, n_attempts) for one drill over all attempts
extract_course <- function(ct, drill) {
  legs <- COURSE_LEGS[[drill]]
  d <- ct[drill_name == drill]
  att <- split(d[, .(x, y, ss)], d$event_id)
  std <- lapply(att, function(a) standardize_attempt(a$x, a$y, a$ss, legs, drill == "THREE_CONE_DRILL"))
  ok <- Filter(Negate(is.null), std)
  arr <- simplify2array(ok)                       # points x 2 x attempts
  wp <- apply(arr, c(1, 2), median)
  list(wp = wp, stops = c(legs[1], legs[1] + legs[2] - 1L), n_used = length(ok), n_attempts = length(att))
}

# ---- Deterministic ghost per player ----
# Returns one row per player with all four capacities: ghost time on the course and the time saved by +5% in each capacity
ghost_times <- function(course, cap) {
  cc <- densify_course(course$wp, course$stops)
  run <- function(S0, A0, Dmax, Lmax) min_time_profile(cc, S0, A0, Dmax, Lmax)$time
  g <- cap[!is.na(S0) & !is.na(A0) & !is.na(Dmax) & !is.na(Lmax), .(nfl_id, S0, A0, Dmax, Lmax)]
  g[, ghost_time := mapply(run, S0, A0, Dmax, Lmax)]
  up <- 1 + LEVER_STEP
  g[, `:=`(save_S0 = ghost_time - mapply(run, S0 * up, A0, Dmax, Lmax), save_A0 = ghost_time - mapply(run, S0, A0 * up, Dmax, Lmax),
           save_Dmax = ghost_time - mapply(run, S0, A0, Dmax * up, Lmax), save_Lmax = ghost_time - mapply(run, S0, A0, Dmax, Lmax * up))]
  g[, !c("S0", "A0", "Dmax", "Lmax")]
}

# Returns list(courses = long waypoint table, ghost = player x drill table with official time and ghost gap, meta)
build_ghost_environment <- function(ct, pm, cap) {
  out <- lapply(names(COURSE_LEGS), function(drill) {
    course <- extract_course(ct, drill)
    g <- ghost_times(course, cap)
    g <- merge(g, pm[, .(nfl_id, official = get(OFFICIAL_TIME[[drill]]))], by = "nfl_id", all.x = TRUE)
    # ghost gap: official time minus the time physics allows this engine on the median human course (s; > 0 = slower)
    g[, `:=`(drill_name = drill, ghost_gap = official - ghost_time, calibrated = drill %in% CALIBRATED_DRILLS)]
    wp <- data.table(drill_name = drill, point = seq_len(nrow(course$wp)), x = course$wp[, 1], y = course$wp[, 2],
                     touch = seq_len(nrow(course$wp)) %in% course$stops)
    list(course = wp, ghost = g, meta = data.table(drill_name = drill, n_used = course$n_used, n_attempts = course$n_attempts))
  })
  list(courses = rbindlist(lapply(out, `[[`, "course")),
       ghost = setcolorder(rbindlist(lapply(out, `[[`, "ghost")), c("nfl_id", "drill_name")),
       meta = rbindlist(lapply(out, `[[`, "meta")))
}

# Returns a named list of TRUE/FALSE checks: enough usable attempts, agreement with the validated 3-cone course, ghost faster
# than humans on calibrated drills, and monotone sensitivities (more capacity is never slower)
check_ghost_environment <- function(env, cap, ct) {
  cone_wp <- as.matrix(env$courses[drill_name == "THREE_CONE_DRILL", .(x, y)])
  cone_stops <- env$courses[drill_name == "THREE_CONE_DRILL", which(touch)]
  med <- cap[nfl_id %in% ct[drill_name == "THREE_CONE_DRILL", unique(nfl_id)], lapply(.SD, median, na.rm = TRUE),
             .SDcols = c("S0", "A0", "Dmax", "Lmax")]
  at_med <- function(wp, stops) min_time_profile(densify_course(wp, stops), med$S0, med$A0, med$Dmax, med$Lmax)$time
  t_new <- at_med(cone_wp, cone_stops); t_ref <- at_med(THREE_CONE_WP, THREE_CONE_STOPS)
  cat(sprintf("  3-cone ghost at median capacity: extracted course %.2f s vs validated THREE_CONE_WP %.2f s\n", t_new, t_ref))
  saves <- c("save_S0", "save_A0", "save_Dmax", "save_Lmax")
  list(
    ">= 90% of attempts give a course (two touches found)" = all(env$meta$n_used >= 0.9 * env$meta$n_attempts),
    "extracted 3-cone course within 0.1 s of THREE_CONE_WP at median capacity" = abs(t_new - t_ref) <= 0.1,
    "calibrated drills: ghost faster than the official time for >= 95% of players" =
      env$ghost[(calibrated) & !is.na(official), mean(ghost_time < official) >= 0.95, by = drill_name][, all(V1)],
    "monotone: +5% in any capacity never slows the ghost" = all(as.matrix(env$ghost[, ..saves]) >= -1e-9),
    "one row per player x drill" = !anyDuplicated(env$ghost, by = c("nfl_id", "drill_name")))
}

# ---- Run ----
if (sys.nframe() == 0L) {
  source("Code/Helpers/01_Core_Functions.R"); source("Code/Helpers/02_Ghost_Baseline.R"); source("Code/Helpers/03_Io_Functions.R")
  ct <- prep_combine_tracking(read_clean("combine_tracking"))
  pm <- read_clean("players_master"); cap <- read_clean("combine_capacity")
  env <- build_ghost_environment(ct, pm, cap)
  cat("07_Ghost_Environment checks:\n"); report_checks(check_ghost_environment(env, cap, ct), "07_Ghost_Environment")
  write_clean(env$courses, "courses"); write_clean(env$ghost, "ghost_baseline")
  print(env$meta)
  cat("  share of players whose ghost beats the official time:",
      env$ghost[!is.na(official), paste(drill_name[1], round(mean(ghost_time < official), 2)), by = drill_name]$V1, "\n")
  cat("  by drill: median ghost time, official time, ghost gap; median time saved by +5% per lever (s):\n")
  print(env$ghost[, c(list(N = .N), lapply(.SD, function(v) round(median(v, na.rm = TRUE), 3))), by = drill_name,
                  .SDcols = c("ghost_time", "official", "ghost_gap", "save_S0", "save_A0", "save_Dmax", "save_Lmax")])
  cat("  ghost gap vs tech_gap (02 agility residual), rank r:",
      paste(env$ghost[cap, on = "nfl_id", nomatch = 0L][, .(r = round(cor(ghost_gap, tech_gap, use = "complete", method = "spearman"), 2)),
                      by = drill_name][, paste(drill_name, r)], collapse = " | "), "\n")
}
