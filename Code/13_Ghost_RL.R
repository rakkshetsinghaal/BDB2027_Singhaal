# 13_Ghost_RL.R — capacity-conditioned PPO ghost in R torch (one policy for every capacity vector) on the extracted 3-cone
# course: 0.05 s step, touch gates that force a real stop, finish-line crossing interpolated inside the step; then the
# agreement test against the deterministic ghost of Code/Helpers/02_Ghost_Baseline.R
# Inputs:  Clean_Data/courses.parquet (07); THREE_CONE_WP from Code/Helpers/02_Ghost_Baseline.R (time mode)
# Outputs: train <seed>: Clean_Data/Models/ghost_rl_3cone_seed<seed>.rds (weights as plain matrices + learning log) ·
#          calibrate: Output/Models/ghost_rl_calibration_<date>.csv (RL vs deterministic time on 20 capacity vectors) ·
#          time: a timing run on the reference course (console only; weights in Clean_Data/Models/ghost_rl_3cone_seed1_time.rds)
# Run:     Rscript Code/13_Ghost_RL.R train <seed> | calibrate | time   (step 'rl' of Bash/02_Run_All.sh trains seeds 1-3,
#          then calibrates; 2 torch threads per seed, 1,200 PPO updates, ~40 min per seed). libtorch needs glibc >= 2.29
#          on Linux; torch::install_torch() fetches it in Bash/01_Setup_Environment.sh

# ---- Reference settings (a validated Python PPO prototype, ported line for line) ----
RL_LO <- c(8.5, 6.0, 4.0, 4.5); RL_HI <- c(12.5, 10.0, 9.0, 8.0)   # capacity sampling range: S0, A0 (yd/s, yd/s^2), Dmax, Lmax
RL_DT <- 0.1; RL_TMAX <- 150L                                        # reference step (s) and steps per episode (15 s)
CAL_DT <- 0.05; CAL_TMAX <- 300L                                     # calibrated step and the same 15 s horizon
TOUCH_RAD <- 0.25; TOUCH_SPEED <- 1.0                                # a touch counts only within 0.25 yd at under 1 yd/s
PPO <- list(n_env = 512L, n_steps = 64L, gamma = 0.99, lambda = 0.95, epochs = 4L, minibatch = 4096L, clip = 0.2,
            lr = 3e-4, vf_coef = 0.5, ent_coef = 5e-4, max_grad_norm = 0.5)
REF_SECONDS <- 331; REF_UPDATES <- 788L                              # reference: 788 updates in 331 s on 2 CPU threads

# ---- Course ----
# Returns the course tensors: waypoints after the start, the hit radius of each (touches 0.30 yd, finish 0.60 yd, else
# 0.40) and which are touch gates (none in the uncalibrated reference course)
rl_course <- function(wp = THREE_CONE_WP[-1, ], touch = integer(0)) {
  rad <- rep(0.40, nrow(wp)); rad[1:2] <- 0.30; rad[nrow(wp)] <- 0.60
  rad[touch] <- TOUCH_RAD
  tf <- rep(FALSE, nrow(wp)); tf[touch] <- TRUE
  list(WP = torch_tensor(wp), RAD = torch_tensor(rad), TOUCH = torch_tensor(tf), NW = nrow(wp))
}

# Returns the calibrated-course tensors from the stage-07 extracted 3-cone (start row dropped, its touch rows as gates)
rl_course_extracted <- function(courses) {
  cw <- courses[drill_name == "THREE_CONE_DRILL"]
  rl_course(as.matrix(cw[-1, .(x, y)]), touch = which(cw$touch[-1]))
}

# ---- Environment: n parallel point-mass runners, state tensors held in an R environment ----
# Returns a new environment of n runners at the start, each with a capacity drawn uniformly in [RL_LO, RL_HI]
rl_env <- function(n, course, dt = RL_DT, tmax = RL_TMAX) {
  e <- new.env()
  e$n <- n; e$course <- course; e$dt <- dt; e$tmax <- tmax
  e$LO <- torch_tensor(RL_LO); e$HI <- torch_tensor(RL_HI)
  e$pos <- torch_zeros(n, 2); e$vel <- torch_zeros(n, 2); e$t <- torch_zeros(n)
  e$k <- torch_zeros(n, dtype = torch_long())   # waypoints already hit (a count from 0, as in the reference)
  e$cap <- rl_sample_cap(e, n); e$prevd <- rl_dist(e)
  e
}

# Returns m capacity vectors drawn uniformly in [RL_LO, RL_HI]
rl_sample_cap <- function(e, m) e$LO + (e$HI - e$LO) * torch_rand(m, 4)

# Returns the 1-based waypoint index each runner is heading for (off = 1: the one after), clamped to the last waypoint
rl_wp_idx <- function(e, off = 0L) (e$k + off)$clamp(max = e$course$NW - 1L) + 1L

# Returns each runner's distance to its current waypoint
rl_dist <- function(e) (e$course$WP[rl_wp_idx(e), ] - e$pos)$norm(dim = 2)

# Returns nothing; puts runners idx (R integer indices) back at the start with new (or given) capacities
rl_reset <- function(e, idx, cap = NULL) {
  e$pos[idx, ] <- 0; e$vel[idx, ] <- 0; e$k[idx] <- 0L; e$t[idx] <- 0
  e$cap[idx, ] <- if (is.null(cap)) rl_sample_cap(e, length(idx)) else cap
  e$prevd[idx] <- rl_dist(e)[idx]
  invisible(NULL)
}

# Returns the 12-number observation: vectors to the current and next waypoint, velocity, speed, progress, scaled capacity
rl_obs <- function(e) {
  W <- e$course$WP
  torch_cat(list((W[rl_wp_idx(e), ] - e$pos) / 3, (W[rl_wp_idx(e, 1L), ] - e$pos) / 3, e$vel / 8,
                 e$vel$norm(dim = 2, keepdim = TRUE) / 8, (e$k$to(dtype = torch_float()) / e$course$NW)$unsqueeze(2),
                 (e$cap - e$LO) / (e$HI - e$LO) * 2 - 1), dim = 2)
}

# Returns list(r, done, ok) after one step of e$dt seconds. The commanded acceleration is split into tangential and
# lateral parts: propulsion <= A0 (1 - v / S0), braking <= Dmax, lateral <= Lmax, speed <= S0; from a standstill the
# command is capped at A0. A touch gate counts as hit only below TOUCH_SPEED (a real stop and turn),
# and the finish-line crossing is interpolated inside the step so small capacity changes show up in the time
rl_step <- function(e, a) {
  S0 <- e$cap[, 1]; A0 <- e$cap[, 2]; Dm <- e$cap[, 3]; Lm <- e$cap[, 4]
  acmd <- a$clamp(-1, 1) * 10; sp <- e$vel$norm(dim = 2); mv <- (sp > 0.3)$unsqueeze(2)
  vh <- torch_where(mv, e$vel / sp$clamp(min = 1e-6)$unsqueeze(2), torch_zeros_like(e$vel))
  at <- (acmd * vh)$sum(dim = 2); an <- acmd - at$unsqueeze(2) * vh
  at <- torch_where(at > 0, torch_minimum(at, (A0 * (1 - sp / S0))$clamp(min = 0)), torch_maximum(at, -Dm))
  ann <- an$norm(dim = 2); an <- an * torch_where(ann > Lm, Lm / ann$clamp(min = 1e-6), torch_ones_like(ann))$unsqueeze(2)
  am <- acmd$norm(dim = 2); free <- acmd * torch_where(am > A0, A0 / am$clamp(min = 1e-6), torch_ones_like(am))$unsqueeze(2)
  ae <- torch_where(mv, at$unsqueeze(2) * vh + an, free)
  e$vel <- e$vel + ae * e$dt; sp2 <- e$vel$norm(dim = 2)
  e$vel <- e$vel * torch_where(sp2 > S0, S0 / sp2$clamp(min = 1e-6), torch_ones_like(sp2))$unsqueeze(2)
  e$pos <- e$pos + e$vel * e$dt; e$t <- e$t + e$dt
  # reward: -time, + progress toward the current waypoint, + 0.5 per waypoint hit, + 5 on finishing
  idx <- rl_wp_idx(e)
  d <- rl_dist(e); r <- -e$dt + (e$prevd - d)
  hit <- (d < e$course$RAD[idx]) & (e$vel$norm(dim = 2) < TOUCH_SPEED | !e$course$TOUCH[idx])
  r <- r + 0.5 * hit$to(dtype = torch_float()); e$k <- e$k + hit$to(dtype = torch_long())
  ok <- e$k >= e$course$NW; r <- r + 5 * ok$to(dtype = torch_float())
  # just finished: pull the crossing time back inside the step by the fraction of the gap covered before the radius
  frac <- ((e$prevd - e$course$RAD[idx]) / (e$prevd - d)$clamp(min = 1e-6))$clamp(0, 1)
  e$t <- e$t - torch_where(ok & hit, (1 - frac) * e$dt, torch_zeros_like(e$t))
  done <- ok | (e$t >= e$tmax * e$dt - 1e-6); e$prevd <- rl_dist(e)
  list(r = r, done = done, ok = ok)
}

# ---- Policy ----
# Returns a new actor-critic: policy mean and value networks (12 -> 128 -> 128, tanh) and a learned log standard deviation
rl_actor_critic <- function(od = 12L) {
  ac <- nn_module(
    initialize = function() {
      self$pi <- nn_sequential(nn_linear(od, 128), nn_tanh(), nn_linear(128, 128), nn_tanh(), nn_linear(128, 2))
      self$v <- nn_sequential(nn_linear(od, 128), nn_tanh(), nn_linear(128, 128), nn_tanh(), nn_linear(128, 1))
      self$ls <- nn_parameter(torch_full(2, -0.5))
    },
    d = function(o) { mu <- self$pi(o); distr_normal(mu, self$ls$exp()$expand_as(mu)) })
  ac()
}

# ---- PPO training ----
# Returns list(ac, log, seconds, updates): trains until max_updates or max_minutes, logging every log_every updates the
# completion rate and mean completion time of the episodes that ended since the previous log line
rl_train <- function(course, seed = 1L, max_updates = 800L, max_minutes = 45, log_every = 25L,
                     dt = RL_DT, tmax = RL_TMAX) {
  torch_manual_seed(seed); set.seed(seed)
  N <- PPO$n_env; Tn <- PPO$n_steps
  env <- rl_env(N, course, dt, tmax); ac <- rl_actor_critic(); opt <- optim_adam(ac$parameters, lr = PPO$lr)
  t0 <- Sys.time(); log <- list(); n_ep <- 0; n_ok <- 0; t_ok <- 0
  for (u in seq_len(max_updates)) {
    O <- A <- LP <- R <- D <- V <- vector("list", Tn)
    for (s in seq_len(Tn)) {
      o <- rl_obs(env)
      with_no_grad({ dd <- ac$d(o); a <- dd$sample(); lp <- dd$log_prob(a)$sum(dim = 2); v <- ac$v(o)$squeeze(2) })
      st <- rl_step(env, a)
      O[[s]] <- o; A[[s]] <- a; LP[[s]] <- lp; R[[s]] <- st$r; D[[s]] <- st$done$to(dtype = torch_float()); V[[s]] <- v
      dn <- which(as_array(st$done))
      if (length(dn)) {
        okv <- as_array(st$ok)[dn]
        n_ep <- n_ep + length(dn); n_ok <- n_ok + sum(okv); t_ok <- t_ok + sum(as_array(env$t)[dn][okv])
        rl_reset(env, dn)
      }
    }
    with_no_grad(V[[Tn + 1L]] <- ac$v(rl_obs(env))$squeeze(2))
    # generalized advantage estimation, backwards in time; an ended episode does not bootstrap from the next state
    adv <- vector("list", Tn); g <- torch_zeros(N)
    for (s in Tn:1) {
      delta <- R[[s]] + PPO$gamma * V[[s + 1L]] * (1 - D[[s]]) - V[[s]]
      g <- delta + PPO$gamma * PPO$lambda * (1 - D[[s]]) * g; adv[[s]] <- g
    }
    ADV <- torch_cat(adv); RET <- ADV + torch_cat(V[1:Tn])   # time-major, the same order as torch_cat(O)
    ADV <- (ADV - ADV$mean()) / (ADV$std() + 1e-8)
    O <- torch_cat(O); A <- torch_cat(A); LP <- torch_cat(LP)
    n_all <- N * Tn
    for (ep in seq_len(PPO$epochs)) {
      perm <- sample.int(n_all)
      for (i in seq(1L, n_all, by = PPO$minibatch)) {
        b <- perm[i:min(i + PPO$minibatch - 1L, n_all)]
        dd <- ac$d(O[b, ]); ratio <- (dd$log_prob(A[b, ])$sum(dim = 2) - LP[b])$exp()
        pl <- -torch_minimum(ratio * ADV[b], ratio$clamp(1 - PPO$clip, 1 + PPO$clip) * ADV[b])$mean()
        vl <- ((ac$v(O[b, ])$squeeze(2) - RET[b])^2)$mean()
        loss <- pl + PPO$vf_coef * vl - PPO$ent_coef * dd$entropy()$sum(dim = 2)$mean()
        opt$zero_grad(); loss$backward(); nn_utils_clip_grad_norm_(ac$parameters, PPO$max_grad_norm); opt$step()
      }
    }
    el <- as.numeric(difftime(Sys.time(), t0, units = "secs"))
    if (u %% log_every == 0L || el > 60 * max_minutes) {
      log[[length(log) + 1L]] <- data.frame(update = u, seconds = el, s_per_update = el / u,
                                            completion = if (n_ep) n_ok / n_ep else NA, mean_time = if (n_ok) t_ok / n_ok else NA)
      with(log[[length(log)]], cat(sprintf("  update %4d  %6.0f s  %.2f s/update  completion %.3f  mean completion %.2f s\n",
                                           update, seconds, s_per_update, completion, mean_time)))
      n_ep <- 0; n_ok <- 0; t_ok <- 0
    }
    if (el > 60 * max_minutes) break
  }
  list(ac = ac, log = do.call(rbind, log), seconds = el, updates = u)
}

# ---- Evaluation ----
# Returns the deterministic ghost time (policy mean, no exploration noise) for one capacity vector, or NA if it does not finish
rl_ghost <- function(ac, course, cap, dt = RL_DT, tmax = RL_TMAX) {
  e <- rl_env(1L, course, dt, tmax); rl_reset(e, 1L, torch_tensor(matrix(cap, 1)))
  for (s in seq_len(tmax)) {
    st <- rl_step(e, with_no_grad(ac$pi(rl_obs(e))))
    if (as.logical(as_array(st$done))) return(if (as.logical(as_array(st$ok))) as.numeric(as_array(e$t)) else NA_real_)
  }
  NA_real_
}

# Returns an actor-critic with the given saved weights loaded (plain arrays from rl_weights())
rl_from_weights <- function(w) {
  ac <- rl_actor_critic()
  ac$load_state_dict(lapply(w, torch_tensor))
  ac
}

# Returns the policy parameters as plain numeric arrays, so later stages can run the network as a base-R forward pass
rl_weights <- function(ac) lapply(ac$state_dict(), function(p) as_array(p$detach()$cpu()))

# ---- Run ----
if (sys.nframe() == 0L) {
  suppressPackageStartupMessages(library(torch))
  source("Code/Helpers/02_Ghost_Baseline.R")
  mode <- commandArgs(trailingOnly = TRUE)[1]
  torch_set_num_threads(2L)   # as in the reference timing
  if (identical(mode, "time")) {
    course <- rl_course()
    # index self-test: at the start every runner heads for the first waypoint (R torch indexes from 1)
    stopifnot(abs(as_array(rl_dist(rl_env(2L, course))) - sqrt(sum(THREE_CONE_WP[2, ]^2))) < 1e-4)
    cat(sprintf("13 time: 3-cone (THREE_CONE_WP), seed 1, %d runners x %d steps per update; reference %d updates in %d s\n",
                PPO$n_env, PPO$n_steps, REF_UPDATES, REF_SECONDS))
    fit <- rl_train(course, seed = 1L)
    per_run <- fit$seconds / fit$updates * REF_UPDATES
    cat(sprintf("  %d updates in %.1f min (%.2f s/update; reference %.2f) -> %.1f min per %d-update run\n",
                fit$updates, fit$seconds / 60, fit$seconds / fit$updates, REF_SECONDS / REF_UPDATES, per_run / 60, REF_UPDATES))
    cat(sprintf("  18 runs (6 drills x 3 seeds): %.1f h one at a time, %.1f h three at a time (6 threads)\n",
                18 * per_run / 3600, 6 * per_run / 3600))
    cat(sprintf("  ghost at capacity (10.5, 8.0, 6.5, 6.2): %.2f s (reference ~6.2 s, before calibration)\n",
                rl_ghost(fit$ac, course, c(10.5, 8.0, 6.5, 6.2))))
    dir.create("Clean_Data/Models", showWarnings = FALSE, recursive = TRUE)
    saveRDS(list(weights = rl_weights(fit$ac), log = fit$log, seed = 1L, course = "THREE_CONE_WP"),
            "Clean_Data/Models/ghost_rl_3cone_seed1_time.rds")
  }
  if (identical(mode, "train")) {
    # calibrated training on the extracted 3-cone course: touch gates, 0.05 s step; 1,200 updates (no wall-time cap,
    # so the result does not depend on the machine's speed)
    suppressPackageStartupMessages({ library(data.table); library(arrow) })
    source("Code/Helpers/03_Io_Functions.R")
    seed <- as.integer(commandArgs(trailingOnly = TRUE)[2])
    course <- rl_course_extracted(read_clean("courses"))
    cat(sprintf("13 train: extracted 3-cone, %d waypoints (%d touch gates), dt %.2f s, seed %d\n",
                course$NW, as.integer(sum(as_array(course$TOUCH))), CAL_DT, seed))
    fit <- rl_train(course, seed = seed, max_updates = 1200L, max_minutes = Inf, dt = CAL_DT, tmax = CAL_TMAX)
    saveRDS(list(weights = rl_weights(fit$ac), log = fit$log, seed = seed, course = "courses.parquet THREE_CONE_DRILL",
                 dt = CAL_DT), sprintf("Clean_Data/Models/ghost_rl_3cone_seed%d.rds", seed))
    cat(sprintf("  seed %d: %d updates in %.1f min; final completion %.3f, mean completion %.2f s\n", seed,
                fit$updates, fit$seconds / 60, tail(fit$log$completion, 1), tail(fit$log$mean_time, 1)))
  }
  if (identical(mode, "calibrate")) {
    # agreement test: best-of-seeds RL time vs the deterministic baseline on the same course for 20 random capacity
    # vectors (agree = within 0.1 s for all 20 and monotone in every capacity). Without agreement the deterministic
    # ghost stays the metric source and the RL ghost is reported as a path optimizer
    suppressPackageStartupMessages({ library(data.table); library(arrow) })
    source("Code/Helpers/03_Io_Functions.R")
    courses <- read_clean("courses")
    course <- rl_course_extracted(courses)
    cw <- courses[drill_name == "THREE_CONE_DRILL"]
    cc <- densify_course(as.matrix(cw[, .(x, y)]), which(cw$touch))
    seeds <- list.files("Clean_Data/Models", pattern = "^ghost_rl_3cone_seed\\d+\\.rds$", full.names = TRUE)
    acs <- lapply(seeds, function(f) rl_from_weights(readRDS(f)$weights))
    cat(sprintf("13 calibrate: %d trained seeds\n", length(acs)))
    set.seed(2027)
    caps <- matrix(RL_LO, 20, 4, byrow = TRUE) + matrix(runif(80), 20) * matrix(RL_HI - RL_LO, 20, 4, byrow = TRUE)
    best_rl <- function(cap) {
      t <- vapply(acs, function(ac) rl_ghost(ac, course, cap, dt = CAL_DT, tmax = CAL_TMAX), 1)
      if (all(is.na(t))) NA_real_ else min(t, na.rm = TRUE)
    }
    res <- data.table(t(apply(caps, 1, function(cp) c(S0 = cp[1], A0 = cp[2], Dmax = cp[3], Lmax = cp[4],
                                                      rl = best_rl(cp),
                                                      base = min_time_profile(cc, cp[1], cp[2], cp[3], cp[4])$time))))
    res[, diff := rl - base]
    mono <- rbindlist(lapply(1:5, function(k) {
      cp <- caps[k, ]
      data.table(cap = c("S0", "A0", "Dmax", "Lmax"),
                 d = vapply(1:4, function(j) { up <- cp; up[j] <- up[j] * 1.05; best_rl(up) - best_rl(cp) }, 1))
    }))
    agree <- res[!is.na(rl), mean(abs(diff) <= 0.1)]
    ok <- !anyNA(res$rl) && agree == 1 && mono[, all(d <= 0.05, na.rm = TRUE)]   # RL noise tolerance on monotonicity
    dir.create("Output/Models", showWarnings = FALSE, recursive = TRUE)
    fwrite(res[, lapply(.SD, round, 3)], sprintf("Output/Models/ghost_rl_calibration_%s.csv", Sys.Date()))
    print(res[, .(completed = sum(!is.na(rl)), mean_rl = round(mean(rl, na.rm = TRUE), 2),
                  mean_base = round(mean(base), 2), mean_diff = round(mean(diff, na.rm = TRUE), 2),
                  max_abs_diff = round(max(abs(diff), na.rm = TRUE), 2), within_0.1s = round(agree, 2))])
    cat(sprintf("Agreement with the deterministic ghost (within 0.1 s for all 20, monotone): %s\n",
                if (isTRUE(ok)) "yes" else "no -> the deterministic ghost stays the metric source"))
  }
}
