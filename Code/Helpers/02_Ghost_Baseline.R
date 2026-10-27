# 02_Ghost_Baseline.R — deterministic minimum-time "ghost" along a fixed course (the check the RL ghost must agree with)
# Inputs:  none (function definitions and the 3-cone course only)
# Outputs: none (sourced by Code/02_Combine_Features.R, the ghost stages and _targets.R)
# Run:     source("Code/Helpers/02_Ghost_Baseline.R"); body copied verbatim from Blueprint 7.4 (validated: 6.84 s at median capacity)
# Course = waypoints of the median human 3-cone path (yards, start-centred). Touch points force a full stop (v = 0).
THREE_CONE_WP <- matrix(c(0.00, 0.00,  2.93, 0.25,  1.10, 0.18,  2.69, -0.28,  3.49, -0.76,  4.08, -1.54,  4.42, -2.53,
                          4.58, -3.60,  4.64, -4.60,  4.92, -5.52,  5.34, -4.85,  5.41, -4.10,  5.32, -3.19,  4.94, -2.24,
                          4.27, -1.35,  3.36, -0.63,  2.21, -0.07,  0.91, 0.30,  -0.30, 0.35), ncol = 2, byrow = TRUE)
THREE_CONE_STOPS <- c(2, 3)   # rows of THREE_CONE_WP that are line touches (the runner reverses direction)

densify_course <- function(wp, stops, ds = 0.05) {
  # smooth each leg between stops with a spline, then resample every ds yards; returns points + curvature + stop flags
  cuts <- sort(unique(c(1, stops, nrow(wp)))); out <- NULL
  for (k in seq_len(length(cuts) - 1)) {
    seg <- wp[cuts[k]:cuts[k + 1], , drop = FALSE]
    d <- c(0, cumsum(sqrt(rowSums(diff(seg)^2)))); L <- max(d); n <- max(3, ceiling(L / ds))
    s <- seq(0, L, length.out = n)
    xs <- if (nrow(seg) >= 3) spline(d, seg[, 1], xout = s, method = "natural")$y else approx(d, seg[, 1], s)$y
    ys <- if (nrow(seg) >= 3) spline(d, seg[, 2], xout = s, method = "natural")$y else approx(d, seg[, 2], s)$y
    pts <- cbind(xs, ys); if (!is.null(out)) pts <- pts[-1, , drop = FALSE]
    out <- rbind(out, cbind(pts, stop = c(rep(0, nrow(pts) - 1), as.numeric(k < length(cuts) - 1))))
  }
  dx <- diff(out[, 1]); dy <- diff(out[, 2]); seglen <- sqrt(dx^2 + dy^2); h <- atan2(dy, dx)
  dh <- c(0, atan2(sin(diff(h)), cos(diff(h))), 0)                     # heading change at each interior point
  kappa <- abs(dh) / pmax(c(seglen[1], (seglen[-1] + seglen[-length(seglen)]) / 2, seglen[length(seglen)]), 1e-6)
  kappa[out[, "stop"] == 1] <- 0                                         # reversal points are handled by the stop constraint
  list(xy = out[, 1:2], ds = seglen, kappa = kappa, stop = out[, "stop"] == 1)
}

min_time_profile <- function(course, S0, A0, Dmax, Lmax) {
  # forward-backward pass: speed limited by top speed, grip on curves (v^2 * kappa <= Lmax), A-S propulsion, braking
  n <- length(course$kappa); vlim <- pmin(S0, sqrt(Lmax / pmax(course$kappa, 1e-9))); vlim[course$stop] <- 0; vlim[1] <- 0
  v <- vlim
  for (i in 2:n) { a <- A0 * max(0, 1 - v[i - 1] / S0); v[i] <- min(vlim[i], sqrt(v[i - 1]^2 + 2 * a * course$ds[i - 1])) }
  for (i in (n - 1):1) v[i] <- min(v[i], sqrt(v[i + 1]^2 + 2 * Dmax * course$ds[i]))
  v[n] <- max(v[n], v[n - 1])                                            # the finish line is run through, not stopped at
  vbar <- pmax((v[-1] + v[-n]) / 2, 0.05)
  list(time = sum(course$ds / vbar), speed = v)
}
