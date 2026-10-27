# 00_Validate_Core.R — runs the blueprint's core R functions on the competition data and prints reference checks.
# Inputs:  Raw_Data/NFL_Data/*.csv (or the data folder given as the first argument)
# Outputs: console only: each check printed next to its Blueprint Section 4 reference value
# Run:     Rscript Code/00_Validate_Core.R [data folder]   (from the project root; Quest: Bash/02_Validate_Core.sh)
#          body copied verbatim from Blueprint 7.4
args <- commandArgs(trailingOnly = TRUE)
source("Code/Helpers/01_Core_Functions.R")
DATA <- if (length(args)) args[1] else "Raw_Data/NFL_Data"
t0 <- Sys.time(); el <- function() sprintf("[%.0fs]", as.numeric(difftime(Sys.time(), t0, units = "secs")))

D <- read_competition(DATA)
cat("1) player_play rows:", nrow(fread(file.path(DATA, "player_play.csv"), select = 1L)), "(expect 314197)", el(), "\n")

ct <- prep_combine_tracking(D$ctrack)
cap <- capacity_envelope(ct, D$players)
chk <- merge(cap, D$combine[, .(nfl_id, forty, ten_yd_split, combine_weight)], by = "nfl_id")
cat(sprintf("2) v40 vs official 40: r=%.3f (expect about -0.98) | S0 vs 40: r=%.3f | A0 vs 10-yd split: r=%.2f (expect about -0.52) | N S0=%d, drill_expl=%d %s\n",
            cor(chk$v40, chk$forty, use = "complete"), cor(chk$S0, chk$forty, use = "complete"),
            cor(chk$A0, chk$ten_yd_split, use = "complete"), sum(!is.na(cap$S0)), sum(!is.na(cap$drill_expl)), el()))

kin <- rbindlist(lapply(2023:2025, function(y) game_kinematics(file.path(DATA, sprintf("game_tracking_%d.csv", y)))))
X <- merge(D$pplay[season_type == "REG"], kin, by = KEYS)
X <- merge(X, cap[, .(nfl_id, v40)], by = "nfl_id", all.x = TRUE)
X <- add_motor(X)
X[, half := frank(game_id, ties.method = "dense") %% 2L]
h <- X[!is.na(mres), .(m = mean(mres), n = .N), by = .(nfl_id, grp, half)]
hw <- dcast(h, nfl_id + grp ~ half, value.var = c("m", "n"))[n_0 >= 40 & n_1 >= 40]
cat("3) motor split-half by group (expect SB about 0.8-0.9):\n")
print(hw[, .(N = .N, r = round(cor(m_0, m_1), 2), SB = round(spearman_brown(cor(m_0, m_1)), 2)), by = grp])

pen <- parse_own_penalties(X$play_description, X$display_name)
cat("4) own penalties matched in REG (expect about pre 86 / tech 639 / emo 95):", paste(colnames(pen), colSums(pen), collapse = "  "), el(), "\n")

dl <- D$pplay[season_type == "REG" & grp == "DL" & !is.na(sack)]
pr <- dl[, .(n = .N, p = sum(!is.na(time_to_pressure)), edge = mean(lined_up_position == "EDGE", na.rm = TRUE)), by = nfl_id]
pr[, press := eb_rate(p, n)]
P <- merge(pr, cap[, .(nfl_id, drill_expl)], by = "nfl_id")
P <- merge(P, D$players[, .(nfl_id, logpick)], by = "nfl_id")
P <- merge(P, D$combine[, .(nfl_id, combine_weight, forty, ten_yd_split)], by = "nfl_id")
P[, `:=`(forty = fcoalesce(forty, median(forty, na.rm = TRUE)), ten_yd_split = fcoalesce(ten_yd_split, median(ten_yd_split, na.rm = TRUE)))]
cat("5) DL explosiveness -> pressure rate, partial on pick/weight/40/10yd/edge (expect about +0.24 to +0.33):",
    fmt_test(partial_cor_test(P, "drill_expl", "press", c("logpick", "combine_weight", "forty", "ten_yd_split", "edge"))), el(), "\n")

# 6) H1 growth panel: does combine ceiling predict year-2 burst growth, holding rookie expression fixed?
X[, rel := (grp == "DL" & !is.na(sack)) | (grp == "OL" & !is.na(pressure_allowed)) |
           (grp %in% c("WR", "TE") & !is.na(route_ran)) | (grp == "DB" & !is.na(pass_result))]
S  <- X[(rel), .(burst = mean(burst, na.rm = TRUE), n = .N), by = .(nfl_id, grp, yr)]
SH <- X[(rel), .(burst = mean(burst, na.rm = TRUE)), by = .(nfl_id, yr, half)]
tot <- X[, .(n_all = .N), by = .(nfl_id, yr)]
G <- merge(dcast(SH[yr == 1], nfl_id ~ half, value.var = "burst"), S[yr == 2, .(nfl_id, grp, burst2 = burst)], by = "nfl_id")
setnames(G, c("0", "1"), c("y1A", "y1B"))
G <- merge(G, tot[yr == 1, .(nfl_id, n1 = n_all)], by = "nfl_id"); G <- merge(G, tot[yr == 2, .(nfl_id, n2 = n_all)], by = "nfl_id")
G <- merge(G[n1 >= 100 & n2 >= 100], cap[, .(nfl_id, drill_expl)], by = "nfl_id")
G <- merge(G, D$players[, .(nfl_id, logpick)], by = "nfl_id")
zs <- function(v) (v - mean(v, na.rm = TRUE)) / sd(v, na.rm = TRUE)
G[, c("cap_z", "y1A_z", "y1B_z", "y2_z") := lapply(.SD, zs), by = grp, .SDcols = c("drill_expl", "y1A", "y1B", "burst2")]
G[, `:=`(gap = cap_z - y1A_z, growth = y2_z - y1B_z)]
cat("6) DL ceiling -> Y2 burst growth | rookie burst (half A), pick (expect about +0.36, N about 31):",
    fmt_test(partial_cor_test(G[grp == "DL"], "cap_z", "growth", c("y1A_z", "logpick"))), "\n")
cat("   DL ceiling gap -> growth | pick (expect about +0.35; the pilot's +0.42 is the Pearson version):", fmt_test(partial_cor_test(G[grp == "DL"], "gap", "growth", "logpick")), el(), "\n")
