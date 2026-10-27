# 03_Game_Kinematics.R — per player-play burst, top speed and peak2 from in-game tracking
# Inputs:  Raw_Data/NFL_Data/game_tracking_<season>.csv
# Outputs: Clean_Data/game_kinematics_<season>.parquet
# Run:     Rscript Code/03_Game_Kinematics.R [season ...]   (no season = all three; or through Bash/03_Run_Pipeline.sh)

# ---- Frame-order check (trap 13) ----
# Returns two flags: each player-play's frames form one contiguous block, and are time-ordered (game_kinematics() relies on both)
check_frame_order <- function(path) {
  d <- fread(path, select = c("game_id", "play_id", "nfl_id", "time"), colClasses = list(character = "time"))
  runs <- d[, max(rleid(game_id, play_id, nfl_id))]
  same <- d$game_id[-1] == d$game_id[-nrow(d)] & d$play_id[-1] == d$play_id[-nrow(d)] & d$nfl_id[-1] == d$nfl_id[-nrow(d)]
  t <- d$time                                        # ISO 8601 strings of equal length sort correctly as text
  c(runs == uniqueN(d, by = KEYS), all(t[-1][same] > t[-nrow(d)][same]))
}

# ---- Kinematics per season ----
# Returns one row per player-play of the season: smax, burst, peak2 (Blueprint 6.3), after the trap-13 check
season_kinematics <- function(season, raw_dir = RAW_DIR) {
  path <- file.path(raw_dir, sprintf("game_tracking_%d.csv", season))
  ord <- as.list(check_frame_order(path))
  names(ord) <- sprintf(c("%d: frames contiguous within player-play", "%d: frames time-ordered within player-play"), season)
  report_checks(ord, "03_Game_Kinematics")
  kin <- game_kinematics(path)
  kin[, season := as.integer(season)]
  kin
}

# ---- Run ----
if (sys.nframe() == 0L) {
  source("Code/Helpers/01_Core_Functions.R"); source("Code/Helpers/03_Io_Functions.R")
  args <- commandArgs(trailingOnly = TRUE)
  for (season in if (length(args)) as.integer(args) else SEASONS) {
    kin <- season_kinematics(season)
    write_clean(kin, sprintf("game_kinematics_%d", season))
    cat(sprintf("03_Game_Kinematics %d: %d player-plays, burst on %d, peak2 on %d\n",
                season, nrow(kin), sum(!is.na(kin$burst)), sum(!is.na(kin$peak2))))
  }
}
