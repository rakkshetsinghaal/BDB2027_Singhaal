# 08_Ghost_RL.R — capacity-conditioned PPO ghost in R torch: a line-for-line port of the validated Python reference (Appendix F)
# Inputs:  THREE_CONE_WP from Code/Helpers/02_Ghost_Baseline.R (the reference course); week 4 adds the 07 courses and calibration
# Outputs: time mode: console learning curve and timing; policy weights as plain matrices in
#          Clean_Data/Models/ghost_rl_3cone_seed<seed>_time.rds (provisional: not committed until calibrated)
# Run:     Quest (libtorch needs glibc >= 2.29, so inside the container from Bash/01_Setup_Environment.sh torch-container):
#            module load singularityce/4.3.1-gcc-8.5.0
#            singularity exec --bind /gpfs/projects --env R_LIBS_USER=$HOME/R/torch-container/4.5 \
#              ~/containers/r-torch_4.5.1.sif Rscript --no-init-file Code/08_Ghost_RL.R time
#          laptop: Rscript Code/08_Ghost_RL.R time   (from the project root; 2 torch threads, about 6-15 min)

# ---- Reference settings (Appendix F, ppo_reference.py) ----
RL_LO <- c(8.5, 6.0, 4.0, 4.5); RL_HI <- c(12.5, 10.0, 9.0, 8.0)   # capacity sampling range: S0, A0 (yd/s, yd/s^2), Dmax, Lmax
RL_DT <- 0.1; RL_TMAX <- 150L                                        # step (s) and steps per episode (15 s); week 4 moves to 0.05 s
PPO <- list(n_env = 512L, n_steps = 64L, gamma = 0.99, lambda = 0.95, epochs = 4L, minibatch = 4096L, clip = 0.2,
            lr = 3e-4, vf_coef = 0.5, ent_coef = 5e-4, max_grad_norm = 0.5)
REF_SECONDS <- 331; REF_UPDATES <- 788L                              # reference: 788 updates in 331 s on 2 CPU threads

# ---- Course ----
# Returns the course tensors: waypoints after the start and the hit radius of each (touches 0.30 yd, finish 0.60 yd, else 0.40)
rl_course <- function(wp = THREE_CONE_WP[-1, ]) {
  rad <- rep(0.40, nrow(wp)); rad[1:2] <- 0.30; rad[nrow(wp)] <- 0.60
  list(WP = torch_tensor(wp), RAD = torch_tensor(rad), NW = nrow(wp))
}

# ---- Environment: n parallel point-mass runners, state tensors held in an R environment ----
# Returns a new environment of n runners at the start, each with a capacity drawn uniformly in [RL_LO, RL_HI]
rl_env <- function(n, course) {
  e <- new.env()
  e$n <- n; e$course <- course; e$LO <- torch_tensor(RL_LO); e$HI <- torch_tensor(RL_HI)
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

# Returns list(r, done, ok) after one 0.1 s step. The commanded acceleration is split into tangential and lateral parts:
# propulsion <= A0 (1 - v / S0), braking <= Dmax, lateral <= Lmax, speed <= S0; from a standstill the command is capped at A0
rl_step <- function(e, a) {
  S0 <- e$cap[, 1]; A0 <- e$cap[, 2]; Dm <- e$cap[, 3]; Lm <- e$cap[, 4]
  acmd <- a$clamp(-1, 1) * 10; sp <- e$vel$norm(dim = 2); mv <- (sp > 0.3)$unsqueeze(2)
  vh <- torch_where(mv, e$vel / sp$clamp(min = 1e-6)$unsqueeze(2), torch_zeros_like(e$vel))
  at <- (acmd * vh)$sum(dim = 2); an <- acmd - at$unsqueeze(2) * vh
  at <- torch_where(at > 0, torch_minimum(at, (A0 * (1 - sp / S0))$clamp(min = 0)), torch_maximum(at, -Dm))
  ann <- an$norm(dim = 2); an <- an * torch_where(ann > Lm, Lm / ann$clamp(min = 1e-6), torch_ones_like(ann))$unsqueeze(2)
  am <- acmd$norm(dim = 2); free <- acmd * torch_where(am > A0, A0 / am$clamp(min = 1e-6), torch_ones_like(am))$unsqueeze(2)
  ae <- torch_where(mv, at$unsqueeze(2) * vh + an, free)
  e$vel <- e$vel + ae * RL_DT; sp2 <- e$vel$norm(dim = 2)
  e$vel <- e$vel * torch_where(sp2 > S0, S0 / sp2$clamp(min = 1e-6), torch_ones_like(sp2))$unsqueeze(2)
  e$pos <- e$pos + e$vel * RL_DT; e$t <- e$t + RL_DT
  # reward: -time, + progress toward the current waypoint, + 0.5 per waypoint hit, + 5 on finishing
  d <- rl_dist(e); r <- -RL_DT + (e$prevd - d); hit <- d < e$course$RAD[rl_wp_idx(e)]
  r <- r + 0.5 * hit$to(dtype = torch_float()); e$k <- e$k + hit$to(dtype = torch_long())
  ok <- e$k >= e$course$NW; r <- r + 5 * ok$to(dtype = torch_float())
  done <- ok | (e$t >= RL_TMAX * RL_DT - 1e-6); e$prevd <- rl_dist(e)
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
rl_train <- function(course, seed = 1L, max_updates = 800L, max_minutes = 45, log_every = 25L) {
  torch_manual_seed(seed); set.seed(seed)
  N <- PPO$n_env; Tn <- PPO$n_steps
  env <- rl_env(N, course); ac <- rl_actor_critic(); opt <- optim_adam(ac$parameters, lr = PPO$lr)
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
rl_ghost <- function(ac, course, cap) {
  e <- rl_env(1L, course); rl_reset(e, 1L, torch_tensor(matrix(cap, 1)))
  for (s in seq_len(RL_TMAX)) {
    st <- rl_step(e, with_no_grad(ac$pi(rl_obs(e))))
    if (as.logical(as_array(st$done))) return(if (as.logical(as_array(st$ok))) as.numeric(as_array(e$t)) else NA_real_)
  }
  NA_real_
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
    cat(sprintf("08 time: 3-cone (THREE_CONE_WP), seed 1, %d runners x %d steps per update; reference %d updates in %d s\n",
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
}
