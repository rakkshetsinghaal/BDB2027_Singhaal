# 04_Context_Tables.R — one row per player-play: context, snap definitions, kinematics, motor residual, own penalties, burst over expected
# Inputs:  Clean_Data/player_play.parquet (01), Clean_Data/game_kinematics_<season>.parquet (03), Clean_Data/combine_capacity.parquet (02)
# Outputs: Clean_Data/plays.parquet
# Run:     Rscript Code/04_Context_Tables.R   (from the project root; or through Bash/03_Run_Pipeline.sh)
suppressPackageStartupMessages(library(xgboost))

# ---- Snap definitions (trap 11) ----
# Returns pp with opportunity and outcome flags; rel = the snap type on which each group's burst is measured
add_snap_flags <- function(pp) {
  pp[, `:=`(pass_play = !is.na(pass_result),
            rush_snap = grp %in% "DL" & !is.na(sack),             # DL pass-rush snap
            pressure  = grp %in% "DL" & !is.na(sack) & !is.na(time_to_pressure),
            pp_snap   = grp %in% "OL" & !is.na(pressure_allowed), # OL pass-protection snap
            route     = grp %in% c("WR", "TE") & !is.na(route_ran))]
  pp[, rel := rush_snap | pp_snap | route | (grp %in% "DB" & pass_play)]   # same definition as 00_Validate_Core.R check 6
  pp
}

# ---- Burst context: cell baseline ----
# Returns pp with burst_cell = burst minus the mean of its alignment x pass/run x coverage-family cell (relevant snaps only)
add_burst_cell <- function(pp) {
  pp[, bcell := paste(grp, fcoalesce(lined_up_position, "NA"), fifelse(pass_play, "pass", "run"),
                      fcoalesce(team_coverage_man_zone, "NA"), sep = "|")]
  pp[(rel) & !is.na(burst), burst_cell := burst - mean(burst), by = .(season_type, bcell)]
  pp
}

# ---- Burst context: expected-burst model (Blueprint Appendix E) ----
# Returns pp with burst_oe = burst minus an out-of-fold gradient-boosted prediction from situation only, fitted per group;
# folds are by player, so no player is predicted by a model that saw him
add_burst_oe <- function(pp, folds = 5L, nthread = 4L) {
  ctx <- c("lined_up_position", "offense_formation", "receiver_alignment", "team_coverage_man_zone")
  for (g in c("DL", "OL", "WR", "TE", "DB")) {
    idx <- pp[, which(season_type == "REG" & grp %in% g & rel & !is.na(burst))]
    d <- pp[idx, c(ctx, "down", "quarter", "yards_to_go", "pass_play", "nfl_id", "burst"), with = FALSE]
    # model.matrix silently drops rows with NA; explicit "NA" levels keep rows aligned with idx
    for (v in c(ctx, "down", "quarter")) set(d, j = v, value = factor(fcoalesce(as.character(d[[v]]), "NA")))
    d <- d[, Filter(function(x) uniqueN(x) > 1L, .SD)]   # a constant column (e.g. one alignment) breaks model.matrix
    d[, yards_to_go := fcoalesce(as.numeric(yards_to_go), as.numeric(median(yards_to_go, na.rm = TRUE)))]
    X <- model.matrix(~ . - 1, data = d[, !c("nfl_id", "burst")])
    stopifnot(nrow(X) == length(idx))
    fold_id <- as.integer(factor(d$nfl_id)) %% folds + 1L
    oof <- numeric(nrow(d))
    for (k in seq_len(folds)) {
      tr <- fold_id != k
      m <- xgb.train(params = list(objective = "reg:squarederror", eta = 0.05, max_depth = 4, subsample = 0.8,
                                   colsample_bytree = 0.8, nthread = nthread),
                     data = xgb.DMatrix(X[tr, , drop = FALSE], label = d$burst[tr]), nrounds = 400)
      oof[!tr] <- predict(m, xgb.DMatrix(X[!tr, , drop = FALSE]))
    }
    set(pp, i = idx, j = "burst_oe", value = d$burst - oof)
  }
  pp
}

# ---- Play table ----
# Returns one row per player-play (all season types): context, flags, kinematics, motor residual, own penalties, burst context
build_play_table <- function(pplay, kin, capacity) {
  pp <- merge(pplay, kin[, !"season"], by = KEYS, all.x = TRUE)
  pp[, has_track := !is.na(smax) | !is.na(burst) | !is.na(peak2)]
  pp <- merge(pp, capacity[, .(nfl_id, v40)], by = "nfl_id", all.x = TRUE)
  # motor cells are centred within season type so REG values match the validated pilot (preseason is read separately)
  pp <- rbindlist(lapply(split(pp, by = "season_type"), add_motor), use.names = TRUE)
  pen <- parse_own_penalties(pp$play_description, pp$display_name)
  pp[, c("pen_pre", "pen_tech", "pen_emo") := as.data.table(pen)]
  pp <- add_snap_flags(pp)
  pp <- add_burst_cell(pp)
  pp[, burst_oe := NA_real_]
  pp <- add_burst_oe(pp)
  setorderv(pp, KEYS)
  pp
}

# ---- Run ----
if (sys.nframe() == 0L) {
  source("Code/Helpers/01_Core_Functions.R"); source("Code/Helpers/03_Io_Functions.R")
  set.seed(2027)
  kin <- rbindlist(lapply(SEASONS, function(y) read_clean(sprintf("game_kinematics_%d", y))))
  plays <- build_play_table(read_clean("player_play"), kin, read_clean("combine_capacity"))
  write_clean(plays, "plays")
  reg <- plays[season_type == "REG" & has_track]
  cat("04_Context_Tables:", nrow(plays), "player-plays;", sum(plays$rel & !is.na(plays$burst)), "relevant snaps with burst\n")
  cat("  own penalties, REG tracked plays (00_Validate_Core check 4: pre 86 / tech 639 / emo 95):",
      sum(reg$pen_pre), "/", sum(reg$pen_tech), "/", sum(reg$pen_emo), "\n")
  cat("  burst_cell vs burst_oe, REG relevant snaps, by group (rank r):\n")
  print(plays[season_type == "REG" & !is.na(burst_oe), .(N = .N, r = round(cor(burst_cell, burst_oe, method = "spearman"), 3)), by = grp])
}
