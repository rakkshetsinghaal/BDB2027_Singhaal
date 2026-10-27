# 01_Core_Functions.R — core metric functions for "Beyond the Current Level" (BDB 2027)
# Every function here is referenced by the Project Blueprint (Section 7.4).
# Inputs:  none (function definitions only; data are passed in by the calling script)
# Outputs: none (sourced by Code/00_Validate_Core.R, the stage scripts and _targets.R)
# Run:     source("Code/Helpers/01_Core_Functions.R"); body copied verbatim from Blueprint 7.4 (validated in R)
suppressPackageStartupMessages(library(data.table))

KEYS <- c("game_id", "play_id", "nfl_id")
GRP_MAP <- c(WR = "WR", TE = "TE", T = "OL", G = "OL", C = "OL",
             DE = "DL", DT = "DL", NT = "DL", OLB = "DL",
             CB = "DB", SS = "DB", FS = "DB", DB = "DB")
OWN_DRILLS <- c(DL = "SKILL_DRILLS_DL", OL = "SKILL_DRILLS_OL", WR = "SKILL_DRILLS_WR",
                TE = "SKILL_DRILLS_TE", DB = "SKILL_DRILLS_DB")
DRILL_ALIASES <- c("PASS_PRO-MIRROR_DRILL" = "PASS_PRO_MIRROR_DRILL", "SPEED_OUT_LEFT" = "SPEED_OUT_ROUTE_LEFT",
                   "OVER_THE_SHOULDER_ADJUST" = "OVER_SHOULDER_ADJUST", "LINE" = "LINE_DRILL")

# ---- ingest -------------------------------------------------------------------
read_competition <- function(dir) {
  f <- function(x) file.path(dir, x)
  players <- fread(f("players.csv"))
  players[, grp := unname(GRP_MAP[nfl_position])]
  players[, logpick := log(fifelse(is.na(draft_overall_pick), 300, draft_overall_pick))]
  games <- fread(f("games.csv"))
  # player_play has line breaks inside quoted play descriptions: fread handles them; pyarrow does not
  pplay <- fread(f("player_play.csv"), na.strings = c("NA", ""))
  pplay <- merge(pplay, games[, .(game_id, season, season_type, week)], by = "game_id")
  pplay <- merge(pplay, players[, .(nfl_id, grp, draft_year, display_name)], by = "nfl_id")
  pplay[, yr := season - draft_year + 1L]                     # 1 = rookie season
  list(players = players, games = games, pplay = pplay,
       combine = fread(f("combine_results.csv"), na.strings = "NA"),
       careers = fread(f("player_career_successes.csv")),
       ctrack = fread(f("combine_tracking.csv")))
}

# ---- kinematics helpers ---------------------------------------------------------
smooth3 <- function(v) { m <- frollmean(v, 3, align = "center"); fifelse(is.na(m), v, m) }
grad01 <- function(v, dt = 0.1) {                 # signed acceleration = d(speed)/dt (the 'a' column is unsigned)
  n <- length(v); if (n < 3) return(rep(0, n))
  c((v[2] - v[1]) / dt, (v[3:n] - v[1:(n - 2)]) / (2 * dt), (v[n] - v[n - 1]) / dt)
}

# ---- combine: capacity envelope -------------------------------------------------
prep_combine_tracking <- function(ctrack) {
  ct <- ctrack[entity_type == "PLAYER"][order(event_id, time)]
  ct[, drill_name := fifelse(drill_name %in% names(DRILL_ALIASES), unname(DRILL_ALIASES[drill_name]), drill_name)]
  ct[, ss := smooth3(s), by = event_id]
  ct[, acc := grad01(ss), by = event_id]
  ct
}
fit_as_profile <- function(s, dt = 0.1) {         # 40-yd dash: v(t) = S0 * (1 - exp(-(t - t0)/tau)); A0 = S0/tau
  im <- which.max(s); v <- s[seq_len(im)]; t <- (seq_along(v) - 1) * dt
  if (length(v) < 8) return(list(S0 = NA_real_, tau = NA_real_))
  g <- CJ(tau = seq(0.6, 2.2, by = 0.02), t0 = seq(-0.6, 0.3, by = 0.05))
  X <- 1 - exp(-pmax(outer(-g$t0, t, "+"), 0) / g$tau)        # rows = grid points, cols = frames
  S0 <- as.vector(X %*% v) / rowSums(X^2)
  err <- rowSums((matrix(v, nrow(X), length(v), byrow = TRUE) - S0 * X)^2)
  k <- which.min(err); list(S0 = S0[k], tau = g$tau[k])
}
capacity_envelope <- function(ct, players) {
  forty <- ct[drill_type == "FORTY_YARD_DASH"]
  fits <- forty[, fit_as_profile(ss), by = .(nfl_id, event_id)][, A0 := S0 / tau]
  cap <- fits[, .(S0 = mean(S0, na.rm = TRUE), A0 = mean(A0, na.rm = TRUE)), by = nfl_id]
  cap <- merge(cap, forty[, .(v40 = max(ss)), by = nfl_id], by = "nfl_id")
  # position-drill explosiveness: best peak signed accel per drill, z-scored within drill, averaged (>= 3 drills)
  pk <- ct[startsWith(drill_type, "SKILL"), .(amax = max(acc)), by = .(nfl_id, drill_type, drill_name, event_id)]
  pk <- pk[, .(amax = max(amax)), by = .(nfl_id, drill_type, drill_name)]
  pk <- merge(pk, players[, .(nfl_id, grp)], by = "nfl_id")[drill_type == OWN_DRILLS[grp]]
  pk[, z := (amax - mean(amax)) / sd(amax), by = drill_name]
  expl <- pk[, .(drill_expl = mean(z), n_drills = .N), by = nfl_id][n_drills >= 3]
  merge(cap, expl[, .(nfl_id, drill_expl)], by = "nfl_id", all = TRUE)
}

# ---- game: per player-play kinematics -------------------------------------------
# rows are contiguous and time-ordered within each player-play in the raw files
game_kinematics <- function(path) {
  d <- fread(path, select = c("game_id", "play_id", "nfl_id", "s", "event"))
  d[, fi := rowid(game_id, play_id, nfl_id) - 1L]
  nxt <- shift(d$fi, -1L, fill = 0L) > 0L; prv <- d$fi > 0L
  sp <- shift(d$s, 1L); sn <- shift(d$s, -1L)
  d[, acc := fifelse(prv & nxt, (sn - sp) / 0.2, fifelse(nxt, (sn - s) / 0.1, fifelse(prv, (s - sp) / 0.1, 0)))]
  snap <- d[event == "ball_snap", .(sf = min(fi)), by = KEYS]
  trig <- d[event %in% c("pass_forward", "handoff"), .(tf = min(fi)), by = KEYS]
  d[snap, sf := i.sf, on = KEYS]; d[trig, tf := i.tf, on = KEYS]
  burst <- d[!is.na(sf) & fi >= sf & fi <= sf + 15L, .(burst = max(acc)), by = KEYS]   # first 1.5 s after the snap
  peak2 <- d[!is.na(tf) & fi > tf & fi <= tf + 20L, .(peak2 = max(s)), by = KEYS]     # 2 s after throw/handoff
  smax  <- d[!is.na(sf) & fi >= sf, .(smax = max(s)), by = KEYS]
  Reduce(function(a, b) merge(a, b, by = KEYS, all = TRUE), list(smax, burst, peak2))
}

# ---- mind: motor index ------------------------------------------------------------
add_motor <- function(X) {   # X = player_play rows joined to kinematics and combine v40
  X[, ratio := fifelse(!(target %in% TRUE) & fcoalesce(as.numeric(tackle), 0) == 0 & fcoalesce(as.numeric(assist), 0) == 0 &
                         grp %in% c("DL", "DB", "WR", "TE"), peak2 / v40, NA_real_)]
  X[, cell := paste(fcoalesce(lined_up_position, "NA"), fifelse(is.na(pass_result), "run", "pass"),
                    gsub("_LEFT|_RIGHT|_MIDDLE", "", fcoalesce(coverage_assignment, "NA")), sep = "|")]
  X[, mres := ratio - mean(ratio, na.rm = TRUE), by = cell]   # effort vs players in the same role/situation
  X
}

# ---- mind: own-penalty parser (discipline) ------------------------------------------
PEN_CAT <- list(
  pre  = c("False Start", "Defensive Offside", "Offensive Offside", "Encroachment", "Neutral Zone Infraction",
           "Illegal Formation", "Illegal Shift", "Illegal Motion", "Delay of Game"),
  tech = c("Offensive Holding", "Defensive Holding", "Defensive Pass Interference", "Offensive Pass Interference",
           "Illegal Contact", "Illegal Use of Hands", "Illegal Block Above the Waist", "Illegal Block in the Back",
           "Chop Block", "Low Block", "Tripping", "Horse Collar Tackle", "Face Mask"),
  emo  = c("Unnecessary Roughness", "Unsportsmanlike Conduct", "Taunting", "Personal Foul", "Roughing the Passer",
           "Disqualification"))
last_name_key <- function(x) {
  tok <- strsplit(gsub("[^A-Za-z' -]", " ", x), "\\s+")
  vapply(tok, function(t) { t <- t[!tolower(t) %in% c("jr", "sr", "ii", "iii", "iv", "v", "")]
                            if (length(t)) gsub("[^a-z]", "", tolower(t[length(t)])) else "" }, "")
}
parse_own_penalties <- function(desc, display_name) {
  pat <- "(?i)penalty on [A-Z]{2,3}-([^,]+?), ([^,.(]+)"
  out <- matrix(0L, length(desc), 3, dimnames = list(NULL, names(PEN_CAT)))
  idx <- which(grepl("enalty on", desc, ignore.case = TRUE))
  ln <- last_name_key(display_name[idx]); fi <- toupper(substr(display_name[idx], 1, 1))
  for (j in seq_along(idx)) {
    hits <- regmatches(desc[idx[j]], gregexpr(pat, desc[idx[j]], perl = TRUE))[[1]]
    for (h in hits) {
      m <- regmatches(h, regexec(pat, h, perl = TRUE))[[1]]
      nm <- strsplit(m[2], ".", fixed = TRUE)[[1]]
      if (length(nm) < 2) next
      if (toupper(substr(nm[1], 1, 1)) == fi[j] && gsub("[^a-z]", "", tolower(paste(nm[-1], collapse = ""))) == ln[j]) {
        tp <- trimws(m[3])
        for (k in names(PEN_CAT)) if (tp %in% PEN_CAT[[k]]) out[idx[j], k] <- out[idx[j], k] + 1L
      }
    }
  }
  out
}

# ---- statistics helpers --------------------------------------------------------------
eb_rate <- function(events, n, k = 20, min_n = 30) {          # beta-binomial style shrinkage toward the pooled rate
  m <- sum(events, na.rm = TRUE) / sum(n, na.rm = TRUE); r <- (events + m * k) / (n + k); r[n < min_n] <- NA; r
}
spearman_brown <- function(r) 2 * r / (1 + r)
partial_cor_test <- function(d, x, y, ctrl = character(), B = 1000, P = 2000, seed = 1) {
  set.seed(seed); d <- na.omit(as.data.frame(d)[, c(x, y, ctrl), drop = FALSE]); R <- lapply(d, rank)
  Z <- cbind(1, if (length(ctrl)) do.call(cbind, R[ctrl]) else NULL); q <- qr(Z)
  rx <- qr.resid(q, R[[x]]); ry <- qr.resid(q, R[[y]]); r <- cor(rx, ry)
  boot <- replicate(B, { i <- sample.int(length(rx), replace = TRUE); cor(rx[i], ry[i]) })
  perm <- mean(replicate(P, abs(cor(rx, sample(ry))) >= abs(r)))
  list(n = nrow(d), r = r, ci = unname(quantile(boot, c(0.025, 0.975))), p_perm = perm)
}
fmt_test <- function(t) sprintf("N=%d r=%+.2f CI[%+.2f,%+.2f] p=%.3f", t$n, t$r, t$ci[1], t$ci[2], t$p_perm)
