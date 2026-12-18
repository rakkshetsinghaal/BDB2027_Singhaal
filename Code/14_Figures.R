# 14_Figures.R — write-up figures (PNG) and the results summary table
# Inputs:  Clean_Data tables from stages 02-12 and the Output/Models, Output/Boot, Output/SBC, Output/Predictions CSVs
# Outputs: Output/Figures/f*.png with a *_data.csv twin each (derived player metrics only, no competition rows);
#          Output/Models/results_summary_<date>.csv
# Run:     Rscript Code/14_Figures.R   (from the project root; minutes; or step 'figures' of Bash/02_Run_All.sh)
# Style: fixed colour per position group (validated categorical palette: CVD-safe on adjacent pairs, group names always
# on the axis or a label, so identity never rests on colour alone), one sequential blue ramp for magnitude, ink text,
# hairline grid, no dual axes.
suppressPackageStartupMessages({ library(ggplot2); library(patchwork) })

GRP_COL <- c(DL = "#257de0", OL = "#f47230", DB = "#00b894", WR = "#f2a600", TE = "#ee7fac", pooled = "#666666")
SEQ_LO <- "#cce3fd"; SEQ_HI <- "#0e3d7e"                 # sequential blue ramp, steps 100 and 700
INK <- "#191919"; INK2 <- "#666666"; SURFACE <- "#ffffff"; GRID <- "#ebebeb"
PROGRAM_LAB <- c(speed_first = "speed block", power_first = "power block", agility_first = "agility block",
                 mind_first = "effort (motor) block")

# Returns the shared minimal theme: recessive grid and axes, ink text
theme_bdb <- function(base = 11) {
  theme_minimal(base_size = base) +
    theme(plot.background = element_rect(fill = SURFACE, colour = NA), panel.grid.minor = element_blank(),
          panel.grid.major = element_line(linewidth = 0.25, colour = GRID),
          text = element_text(colour = INK), axis.text = element_text(colour = INK2),
          plot.title = element_text(face = "bold", size = base + 2), plot.subtitle = element_text(colour = INK2),
          plot.title.position = "plot",   # titles span the whole figure, not just a narrow panel
          legend.position = "top", legend.justification = "left")
}

# Returns the figure name after saving the PNG and its data twin
save_fig <- function(p, name, data_twin, w = 8, h = 5) {
  dir.create("Output/Figures", showWarnings = FALSE, recursive = TRUE)
  ggsave(sprintf("Output/Figures/%s.png", name), p, width = w, height = h, dpi = 200, bg = SURFACE,
         device = grDevices::png, type = "cairo")
  fwrite(data_twin, sprintf("Output/Figures/%s_data.csv", name))
  invisible(name)
}

# Returns the residuals of ranked v on ranked controls (the partial-scatter axes used in the tests themselves)
partial_rank <- function(v, Z) qr.resid(qr(cbind(1, apply(Z, 2, rank))), rank(v))

# Returns the newest dated CSV matching a glob
latest_csv <- function(glob) fread(tail(sort(Sys.glob(glob)), 1))

# Returns a p-value formatted for a subtitle
fmt_p <- function(p) if (p < 0.001) "p < 0.001" else sprintf("p = %.3f", p)

# ---- Run ----
if (sys.nframe() == 0L) {
  source("Code/Helpers/01_Core_Functions.R"); source("Code/Helpers/02_Ghost_Baseline.R"); source("Code/Helpers/03_Io_Functions.R")
  set.seed(2027)
  cap <- read_clean("combine_capacity"); pm <- read_clean("players_master")
  career <- read_clean("player_career"); courses <- read_clean("courses")
  h1 <- latest_csv("Output/Models/h1_p1_*.csv"); p2h4 <- latest_csv("Output/Models/p2_h4_*.csv")
  g2 <- latest_csv("Output/Models/h3_g2_*.csv"); val <- latest_csv("Output/Predictions/validation_2026_*.csv")
  sbc <- latest_csv("Output/SBC/sbc_summary_*.csv")
  r_h1 <- h1[type == "H1 split-half" & version == "raw"]
  r_wk <- p2h4[grepl("^H1 week scale", test)]
  r_h2 <- p2h4[grepl("^H2 drill_expl", test)]
  r_v <- val[outcome == "snap share" & is.na(class)]

  # ---- F1: the framework in one chart ----
  tint <- function(hex, a = 0.12) scales::alpha(hex, a)
  LAYER_COL <- c(data = "#898781", ceiling = "#257de0", mind = "#f2a600", dev = "#00b894", out = "#191919")
  boxes <- rbindlist(list(
    data.table(id = "d1", x = 12, y = 79, w = 21, h = 17, col = "data",
               lab = "COMBINE TRACKING\n10 Hz; 40-yd dash,\nagility drills,\nposition drills"),
    data.table(id = "d2", x = 12, y = 50, w = 21, h = 17, col = "data",
               lab = "NFL GAME TRACKING\n2023-25 regular season\n+ play context,\npenalty descriptions"),
    data.table(id = "d3", x = 12, y = 21, w = 21, h = 17, col = "data",
               lab = "PUBLIC HISTORY\nnflverse draft classes\n2013-22; snap counts,\nPFR pressures"),
    data.table(id = "L1", x = 38.5, y = 79, w = 21, h = 17, col = "ceiling",
               lab = "1 · CEILING\nengine: S0, A0, Dmax, Lmax\ndrill explosiveness\nghost + technique gap"),
    data.table(id = "L2", x = 38.5, y = 50, w = 21, h = 17, col = "mind",
               lab = "2 · MIND\nmotor: effort relative\nto own top speed\ndiscipline, resilience"),
    data.table(id = "L3", x = 38.5, y = 21, w = 21, h = 17, col = "dev",
               lab = "3 · DEVELOPMENT\nTeam Development Index:\nyear-1 to year-3 growth\nbeyond draft slot"),
    data.table(id = "t1", x = 65, y = 86, w = 22, h = 12.5, col = "ceiling",
               lab = sprintf("H1 growth toward ceiling\nr = %+.2f (N = %d)\nr = %+.2f within season (N = %d)",
                             r_h1$r, r_h1$n, r_wk$r, r_wk$n)),
    data.table(id = "t2", x = 65, y = 64.5, w = 22, h = 12.5, col = "ceiling",
               lab = sprintf("H2 ceiling -> pressure rate\nr = %+.2f, %s (N = %d)\nbeyond pick, size, 40 time",
                             r_h2$r, fmt_p(r_h2$p_one), r_h2$n)),
    data.table(id = "t3", x = 65, y = 43, w = 22, h = 12.5, col = "mind",
               lab = sprintf("H3 motor -> next-season role\nP(effect > 0) = %.2f\n(N = %d transitions)", g2$p_motor_gt0, g2$n)),
    data.table(id = "t4", x = 65, y = 21.5, w = 22, h = 12.5, col = "dev",
               lab = "H5 TDI moderates growth\nnot detected at this N"),
    data.table(id = "o1", x = 90, y = 72, w = 19, h = 16, col = "out",
               lab = sprintf("2026 HOLDOUT\nrole forecasts from\n2023-25 data only\nrank r = %.2f", r_v$spearman)),
    data.table(id = "o2", x = 90, y = 46, w = 19, h = 16, col = "out",
               lab = "DEVELOPMENT CARD\ntraining-block simulator\nper player, with\nintervals"),
    data.table(id = "o3", x = 90, y = 20, w = 19, h = 16, col = "out",
               lab = "WEEKLY MONITORING\nburst realization and\nmotor from league\ntracking")))
  arr <- function(f, t, b = boxes) {
    a <- b[id == f]; z <- b[id == t]
    data.table(x = a$x + a$w / 2 + 0.6, y = a$y, xend = z$x - z$w / 2 - 0.6, yend = z$y)
  }
  arrows <- rbindlist(lapply(list(c("d1", "L1"), c("d2", "L2"), c("d3", "L3"),
                                  c("L1", "t1"), c("L1", "t2"), c("L2", "t3"), c("L3", "t4"),
                                  c("t1", "o1"), c("t3", "o1"), c("t2", "o2"), c("t4", "o2"), c("t2", "o3")),
                             function(ft) arr(ft[1], ft[2])))
  p1 <- ggplot() +
    geom_segment(data = arrows, aes(x, y, xend = xend, yend = yend), colour = INK2, linewidth = 0.4,
                 arrow = arrow(length = unit(5, "pt"), type = "closed")) +
    geom_rect(data = boxes, aes(xmin = x - w / 2, xmax = x + w / 2, ymin = y - h / 2, ymax = y + h / 2,
                                fill = col, colour = col), linewidth = 0.6) +
    geom_text(data = boxes, aes(x, y, label = lab), size = 2.75, colour = INK, lineheight = 1.05) +
    scale_fill_manual(values = vapply(LAYER_COL, tint, ""), guide = "none") +
    scale_colour_manual(values = LAYER_COL, guide = "none") +
    coord_cartesian(xlim = c(0, 100), ylim = c(5, 100), expand = FALSE) + theme_void() +
    theme(plot.background = element_rect(fill = SURFACE, colour = NA),
          plot.title = element_text(face = "bold", size = 14, colour = INK, margin = margin(8, 0, 2, 8)),
          plot.subtitle = element_text(size = 10, colour = INK2, margin = margin(0, 0, 6, 8))) +
    labs(title = "Three layers measured from tracking, linked to NFL outcomes",
         subtitle = "Data sources (left) -> player measures (centre left) -> tested links to game performance (centre right) -> uses (right)")
  save_fig(p1, "f1_framework", boxes[, .(id, label = gsub("\n", " | ", lab))], w = 11.5, h = 6.4)

  # ---- F2: the ghost on the extracted 3-cone course ----
  cw <- courses[drill_name == "THREE_CONE_DRILL"]
  cc <- densify_course(as.matrix(cw[, .(x, y)]), which(cw$touch))
  dl_ids <- pm[grp == "DL", nfl_id]
  med <- cap[nfl_id %in% dl_ids, lapply(.SD, median, na.rm = TRUE), .SDcols = c("S0", "A0", "Dmax", "Lmax")]
  prof <- min_time_profile(cc, med$S0, med$A0, med$Dmax, med$Lmax)
  gd <- data.table(x = cc$xy[, 1], y = cc$xy[, 2], speed = prof$speed)
  off_med <- pm[nfl_id %in% dl_ids, median(three_cone, na.rm = TRUE)]
  n_att <- read_clean("ghost_baseline")[drill_name == "THREE_CONE_DRILL", .N]
  p2 <- ggplot(gd, aes(x, y, colour = speed)) +
    geom_path(linewidth = 2, lineend = "round") +
    geom_point(data = cw[(touch)], aes(x, y), inherit.aes = FALSE, shape = 21, size = 4, stroke = 1,
               fill = SURFACE, colour = INK) +
    geom_text(data = cw[(touch)], aes(x, y, label = "touch"), inherit.aes = FALSE, vjust = 2.2, size = 3, colour = INK2) +
    annotate("text", x = gd$x[1], y = gd$y[1] - 0.25, label = "start", vjust = 1, size = 3.2, colour = INK) +
    annotate("text", x = gd$x[nrow(gd)] + 0.1, y = gd$y[nrow(gd)] + 0.3, label = "finish", vjust = 0, hjust = 0, size = 3.2, colour = INK) +
    scale_colour_gradient(low = SEQ_LO, high = SEQ_HI, name = "ghost speed (yd/s)") +
    coord_equal() + theme_bdb() +
    labs(title = "The ghost runs the 3-cone at the engine's limit",
         subtitle = sprintf("Median human path, Combine tracking (%d players).\nGhost at the median DL engine: %.2f s.\nMedian official DL 3-cone: %.2f s.\nThe difference is technique, not engine.",
                            n_att, prof$time, off_med), x = "yards", y = "yards")
  save_fig(p2, "f2_ghost_course", gd[, .(x = round(x, 2), y = round(y, 2), speed = round(speed, 2))], w = 5.6, h = 7.6)

  # ---- F3: engine vs technique quadrant (DL) ----
  e <- merge(cap[!is.na(drill_expl) & !is.na(tech_gap), .(nfl_id, drill_expl, tech_gap)],
             career[grp == "DL" & rush_snaps >= 30, .(nfl_id, press_rate)], by = "nfl_id")
  p3 <- ggplot(e, aes(drill_expl, tech_gap, fill = press_rate)) +
    geom_hline(yintercept = 0, linewidth = 0.3, colour = INK2) + geom_vline(xintercept = 0, linewidth = 0.3, colour = INK2) +
    geom_point(shape = 21, size = 3.5, stroke = 0.6, colour = SURFACE) +
    scale_fill_gradient(low = SEQ_LO, high = SEQ_HI, name = "career pressure rate (shrunk)") +
    annotate("text", x = max(e$drill_expl), y = max(e$tech_gap), label = "big engine,\nunrefined", hjust = 1, size = 3.2, colour = INK2) +
    annotate("text", x = max(e$drill_expl), y = min(e$tech_gap), label = "big engine,\nrefined", hjust = 1, size = 3.2, colour = INK2) +
    theme_bdb() +
    labs(title = "Engine and technique are separate scouting questions",
         subtitle = sprintf("Pass rushers with >= 30 rush snaps (N = %d). x: position-drill explosiveness (z).\ny: agility time minus the time the engine predicts (z; higher = slower than the engine allows)", nrow(e)),
         x = "Combine explosiveness (z)", y = "technique gap (z)")
  save_fig(p3, "f3_engine_technique", e[, lapply(.SD, round, 3), .SDcols = -1])

  # ---- F4: H1 split-half growth test ----
  half <- read_clean("player_half"); season <- read_clean("player_season")
  src <- new.env(); sys.source("Code/10_Development_Models.R", envir = src)   # stage functions only (sys.nframe() guard)
  G <- src$h1_growth_panel(half, season, cap, pm)
  gp <- data.table(x = partial_rank(G$cap_z, G[, .(y1A_z, logpick)]), y = partial_rank(G$growth, G[, .(y1A_z, logpick)]))
  p4 <- ggplot(gp, aes(x, y)) +
    geom_smooth(method = "lm", formula = y ~ x, se = TRUE, colour = GRP_COL["DL"], fill = SEQ_LO, linewidth = 0.8) +
    geom_point(shape = 21, size = 3.5, fill = GRP_COL["DL"], colour = SURFACE, stroke = 0.6) +
    theme_bdb() +
    labs(title = "Rookie pass rushers with unused Combine explosiveness grew toward it",
         subtitle = sprintf("Year-2 burst growth vs Combine ceiling, both after rookie burst and draft pick (ranks).\nSplit-half test: r = %+.2f [%+.2f, %+.2f], one-sided %s (N = %d).\nWithin the rookie season (weeks 1-8 -> 11-18): r = %+.2f, %s (N = %d).",
                            r_h1$r, r_h1$lo95, r_h1$hi95, fmt_p(r_h1$p_one), r_h1$n, r_wk$r, fmt_p(r_wk$p_one), r_wk$n),
         x = "Combine ceiling (partial rank)", y = "year-2 burst growth (partial rank)")
  save_fig(p4, "f4_h1_growth", gp[, lapply(.SD, round, 2)])

  # ---- F5: hierarchical growth model, ceiling x time slope by group ----
  suppressPackageStartupMessages(library(brms))
  fit_g <- readRDS("Clean_Data/Models/fit_growth.rds")
  co <- coef(fit_g)$grp[, , "t:ceiling_z"]
  fe <- brms::fixef(fit_g)["t:ceiling_z", ]
  pgt0 <- mean(as_draws_df(fit_g)$`b_t:ceiling_z` > 0)
  cd <- rbind(data.table(grp = rownames(co), est = co[, "Estimate"], lo = co[, "Q2.5"], hi = co[, "Q97.5"]),
              data.table(grp = "pooled", est = fe[["Estimate"]], lo = fe[["Q2.5"]], hi = fe[["Q97.5"]]))
  cd[, grp := factor(grp, levels = rev(c("DL", "OL", "WR", "TE", "DB", "pooled")))]
  p5 <- ggplot(cd, aes(est, grp, colour = as.character(grp))) +
    geom_vline(xintercept = 0, linewidth = 0.3, colour = INK2) +
    geom_linerange(aes(xmin = lo, xmax = hi), linewidth = 2, alpha = 0.35) +
    geom_point(size = 3.5) +
    geom_text(aes(label = sprintf("%+.2f", est)), vjust = -1.1, size = 3.2, colour = INK) +
    scale_colour_manual(values = GRP_COL, guide = "none") + theme_bdb() +
    labs(title = "Growth toward the ceiling by position group",
         subtitle = sprintf("Posterior ceiling x time slope with 95%% interval;\nhierarchical model, %d player-halves, %d players. Pooled P(slope > 0) = %.2f.\nCalibration: 95%% intervals covered the true slope in %.0f%% of %d simulated refits.",
                            nrow(fit_g$data), uniqueN(fit_g$data$nfl_id), pgt0, 100 * sbc$coverage, sbc$panels),
         x = "burst growth (SD per season) per SD of Combine ceiling", y = NULL)
  save_fig(p5, "f5_growth_posteriors", cd[, .(grp, est = round(est, 3), lo = round(lo, 3), hi = round(hi, 3))])

  # ---- F6: motor is a stable trait and predicts role growth ----
  rel <- read_clean("reliability")[metric == "motor"]
  draws <- latest_csv("Output/Boot/h3_motor_draws_*.csv")
  pa <- ggplot(rel, aes(SB, reorder(grp, SB), fill = grp)) +
    geom_col(width = 0.6) +
    geom_text(aes(label = sprintf("%.2f", SB)), hjust = -0.25, size = 3.2, colour = INK) +
    geom_vline(xintercept = 0.7, linetype = "22", colour = INK2, linewidth = 0.4) +
    annotate("text", x = 0.7, y = 0.55, label = "0.70", hjust = 1.15, size = 3, colour = INK2) +
    scale_fill_manual(values = GRP_COL, guide = "none") + xlim(0, 1.05) + theme_bdb() +
    labs(title = "Motor is a stable trait...", subtitle = "split-half reliability (Spearman-Brown)", x = "reliability", y = NULL)
  pb <- ggplot(data.table(b = draws$b_motor_z), aes(b)) +
    geom_density(fill = GRP_COL["DL"], alpha = 0.25, colour = GRP_COL["DL"], linewidth = 0.8) +
    geom_vline(xintercept = 0, linewidth = 0.3, colour = INK2) + theme_bdb() +
    labs(title = "...that predicts next-season role",
         subtitle = sprintf("rookie motor effect on next-season snaps per game\nP(effect > 0) = %.2f, %d transitions", g2$p_motor_gt0, g2$n),
         x = "log snaps-per-game change per SD of rookie motor", y = "posterior density")
  save_fig(pa + pb, "f6_motor", rbind(rel[, .(panel = "reliability", grp, value = round(SB, 2))],
                                      data.table(panel = "posterior mean", grp = "pooled", value = round(mean(draws$b_motor_z), 3))),
           w = 10, h = 4.5)

  # ---- F7: a player development card ----
  cards <- read_clean("twin_cards")
  pick <- cards[rush_snaps >= 100 & cap_imputed == FALSE][order(-(ceiling_pct - burst_pct))][1]
  lev <- data.table(lever = c("top speed (S0)", "first-step accel (A0)", "braking (Dmax)", "lateral grip (Lmax)"),
                    save = as.numeric(pick[, .(save_S0, save_A0, save_Dmax, save_Lmax)]))
  ordinal <- function(n) paste0(n, fifelse(n %% 100 %in% 11:13, "th",
                                           fcase(n %% 10 == 1, "st", n %% 10 == 2, "nd", n %% 10 == 3, "rd", default = "th")))
  pc1 <- ggplot(melt(pick[, .(`Combine ceiling` = ceiling_pct, `in-game burst` = burst_pct, motor = motor_pct)],
                     measure.vars = 1:3), aes(value, variable)) +
    geom_col(width = 0.55, fill = GRP_COL["DL"]) +
    geom_text(aes(label = ordinal(value)), hjust = -0.2, size = 3.3, colour = INK) +
    xlim(0, 112) + theme_bdb() + labs(title = "percentile among DL", x = NULL, y = NULL)
  pc2 <- ggplot(lev, aes(save, reorder(lever, save))) +
    geom_col(width = 0.55, fill = GRP_COL["DL"]) +
    geom_text(aes(label = sprintf("%.2f s", save)), hjust = -0.15, size = 3.3, colour = INK) +
    theme_bdb() + labs(title = "3-cone time saved by +5% in each capacity (ghost)", x = "seconds", y = NULL) +
    xlim(0, max(lev$save) * 1.25)
  card <- (pc1 / pc2) + plot_annotation(
    title = sprintf("Development card: %s (DL, %s)", pick$display_name,
                    fifelse(is.na(pick$draft_overall_pick), "undrafted", paste("pick", pick$draft_overall_pick))),
    subtitle = sprintf("Recommended block: %s. Median gain %.2f s on the 3-cone;\n%+.2f pressures per 100 rushes (80%% interval %+.2f to %+.2f) through the burst channel.\nTraining effects are literature ranges, not estimates from this data.",
                       PROGRAM_LAB[[pick$program]], pick$dt_q50, pick$press_q50, pick$press_q10, pick$press_q90),
    theme = theme_bdb())
  save_fig(card, "f7_development_card", pick[, .(display_name, ceiling_pct, burst_pct, motor_pct, realization,
                                                 lever1, lever2, program, dt_q50 = round(dt_q50, 2),
                                                 press_q50 = round(press_q50, 2))], w = 8, h = 7)

  # ---- F8: the 2026 holdout ----
  pred <- latest_csv("Output/Predictions/pred_2026_*.csv")
  src12 <- new.env(); sys.source("Code/12_Validation_2026.R", envir = src12)
  obs <- src12$observed_2026(read_latest("snap_counts_2026"), read_latest("id_crosswalk", CLEAN_DIR), pm)
  d8 <- merge(pred, obs, by = "nfl_id", all.x = TRUE)[, share_obs := fcoalesce(share_obs, 0)]
  d8[, class := factor(draft_year)]
  p8 <- ggplot(d8, aes(pred_share, share_obs, fill = class)) +
    geom_abline(linetype = "22", colour = INK2, linewidth = 0.4) +
    geom_point(shape = 21, size = 3, colour = SURFACE, stroke = 0.5, alpha = 0.9) +
    scale_fill_manual(values = c(`2024` = "#257de0", `2025` = "#f47230"),
                      labels = c(`2024` = "2024 class (year 3)", `2025` = "2025 class (year 2)"), name = NULL) +
    theme_bdb() +
    labs(title = "2026 holdout: role forecasts from 2023-25 data vs the 2026 season",
         subtitle = sprintf("Predicted vs observed 2026 snap share, weeks 1-%d.\nRank r = %.2f (N = %d); 80%% interval coverage %.0f%%.",
                            r_v$weeks_played, r_v$spearman, r_v$n, 100 * r_v$coverage80),
         x = "predicted 2026 snap share", y = "observed 2026 snap share (0 = did not play)")
  save_fig(p8, "f8_holdout_2026", d8[, .(class, pred_share = round(pred_share, 3), share_obs = round(share_obs, 3))])

  # ---- Results summary (Table 1 of the write-up) ----
  summ <- rbind(
    h1[, .(family = "H1 growth toward ceiling", test = paste(type, version), n, estimate = r, lo95, hi95, p = p_one)],
    p2h4[, .(family = fifelse(grepl("^H1", test), "H1 growth toward ceiling",
                              fifelse(grepl("^H4", test), "H4 technique gap", "H2 ceiling -> pressure")),
             test, n, estimate = r, lo95, hi95, p = p_one)],
    g2[, .(family = "H3 motor -> role", test, n, estimate = p_motor_gt0, lo95 = NA_real_, hi95 = NA_real_, p = NA_real_)],
    val[, .(family = "2026 holdout", test = paste(outcome, fifelse(is.na(class), "both classes", paste(class, "class"))),
            n, estimate = spearman, lo95 = NA_real_, hi95 = NA_real_, p = p_one, coverage80)],
    sbc[, .(family = "Growth model calibration", test = sprintf("coverage of 95%% interval (%d refits)", panels),
            n = panels, estimate = coverage, lo95 = NA_real_, hi95 = NA_real_, p = NA_real_)],
    fill = TRUE)
  fwrite(summ[, lapply(.SD, function(v) if (is.double(v)) round(v, 3) else v)],
         sprintf("Output/Models/results_summary_%s.csv", Sys.Date()))
  cat("14_Figures:", length(Sys.glob("Output/Figures/f*.png")), "figures + results_summary written\n")
}
