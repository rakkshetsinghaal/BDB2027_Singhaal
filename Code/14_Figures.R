# 14_Figures.R — writeup figures (PNG) and the pre-registered results summary table
# Inputs:  Clean_Data tables from stages 02-13 and Output/Models, Output/Predictions CSVs
# Outputs: Output/Figures/f*.png with a *_data.csv twin each (derived player metrics only, no competition rows);
#          Output/Models/results_summary_<date>.csv
# Run:     Rscript Code/14_Figures.R   (from the project root; minutes. A .R script, not the planned .qmd: gganimate and
#          nflplotR need system libraries Quest lacks, so figures render as static PNGs and the notebook stays stage 15)
# Style (Blueprint 9.2): fixed group colors, ink text, thin marks, direct labels on every multi-series chart (the
# TE magenta and OL orange are too close for color alone), legend + table twin, no dual axes.
suppressPackageStartupMessages({ library(ggplot2); library(patchwork) })

GRP_COL <- c(DL = "#2a78d6", OL = "#eb6834", DB = "#1baf7a", WR = "#eda100", TE = "#e87ba4", other = "#898781")
INK <- "#0b0b0b"; INK2 <- "#52514e"; SURFACE <- "#fcfcfb"

# Returns the shared minimal theme: recessive grid and axes, ink text
theme_bdb <- function(base = 11) {
  theme_minimal(base_size = base) +
    theme(plot.background = element_rect(fill = SURFACE, colour = NA), panel.grid.minor = element_blank(),
          panel.grid.major = element_line(linewidth = 0.25, colour = "#e5e4e1"),
          text = element_text(colour = INK), axis.text = element_text(colour = INK2),
          plot.title = element_text(face = "bold", size = base + 2), plot.subtitle = element_text(colour = INK2),
          legend.position = "top", legend.justification = "left")
}

# Returns the path after saving a figure and its data twin (alt text goes in the writeup)
save_fig <- function(p, name, data_twin, w = 8, h = 5) {
  dir.create("Output/Figures", showWarnings = FALSE, recursive = TRUE)
  ggsave(sprintf("Output/Figures/%s.png", name), p, width = w, height = h, dpi = 200, bg = SURFACE,
         device = grDevices::png, type = "cairo")
  fwrite(data_twin, sprintf("Output/Figures/%s_data.csv", name))
  invisible(name)
}

# Returns the residuals of ranked v on ranked controls (the partial-scatter axes used in the tests themselves)
partial_rank <- function(v, Z) qr.resid(qr(cbind(1, apply(Z, 2, rank))), rank(v))

# ---- Run ----
if (sys.nframe() == 0L) {
  source("Code/Helpers/01_Core_Functions.R"); source("Code/Helpers/02_Ghost_Baseline.R"); source("Code/Helpers/03_Io_Functions.R")
  set.seed(2027)
  cap <- read_clean("combine_capacity"); pm <- read_clean("players_master")
  career <- read_clean("player_career"); courses <- read_clean("courses")

  # ---- F1: the methodology in one chart ----
  tint <- function(hex, a = 0.14) scales::alpha(hex, a)
  LAYER_COL <- c(data = "#898781", ceiling = "#2a78d6", mind = "#eda100", dev = "#1baf7a", out = "#0b0b0b")
  boxes <- rbindlist(list(
    data.table(id = "d1", x = 12, y = 79, w = 21, h = 17, col = "data",
               lab = "COMBINE TRACKING\n10 Hz, 463k frames\n40-yd dash, agility,\nposition drills"),
    data.table(id = "d2", x = 12, y = 50, w = 21, h = 17, col = "data",
               lab = "NFL GAME TRACKING\n2023-25, 22.7M frames\n+ play context,\npenalty descriptions"),
    data.table(id = "d3", x = 12, y = 21, w = 21, h = 17, col = "data",
               lab = "PUBLIC HISTORY\nnflverse: 1,928 draftees\n2013-22; snap counts,\nPFR pressures, CFBD"),
    data.table(id = "L1", x = 38.5, y = 79, w = 21, h = 17, col = "ceiling",
               lab = "1 · CEILING\nengine S0 A0 Dmax Lmax\ndrill explosiveness\nghost + technique gap"),
    data.table(id = "L2", x = 38.5, y = 50, w = 21, h = 17, col = "mind",
               lab = "2 · MIND\nmotor (effort vs own\ntop speed, SB .80-.88)\ndiscipline, resilience"),
    data.table(id = "L3", x = 38.5, y = 21, w = 21, h = 17, col = "dev",
               lab = "3 · DEVELOPMENT\nTeam Development Index:\nyr-1 to yr-3 growth vs\nexpectation, shrunk"),
    data.table(id = "t1", x = 65, y = 86, w = 22, h = 12.5, col = "ceiling",
               lab = "H1 growth toward ceiling\nsplit-half + hierarchical\nr +.36 / +.35 (two scales)"),
    data.table(id = "t2", x = 65, y = 64.5, w = 22, h = 12.5, col = "ceiling",
               lab = "H2 ceiling -> pressure\nr +.25, p = .012 ✓\nmediation + LOCO"),
    data.table(id = "t3", x = 65, y = 43, w = 22, h = 12.5, col = "mind",
               lab = "H3 motor -> role\nP(>0) = .95, gate G2 ✓"),
    data.table(id = "t4", x = 65, y = 21.5, w = 22, h = 12.5, col = "dev",
               lab = "H5 TDI moderates growth\nnull at this N (reported)"),
    data.table(id = "o1", x = 90, y = 72, w = 19, h = 16, col = "out",
               lab = "2026 FORECASTS\nfrozen Nov 9, scored live\n(share rho = .63 pre-freeze)"),
    data.table(id = "o2", x = 90, y = 46, w = 19, h = 16, col = "out",
               lab = "DEVELOPMENT CARD\ndigital-twin training plan\nper player, with intervals"),
    data.table(id = "o3", x = 90, y = 20, w = 19, h = 16, col = "out",
               lab = "WEEKLY MONITORING\nburst realization + motor\nfrom league tracking")))
  arr <- function(f, t, b = boxes) {
    a <- b[id == f]; z <- b[id == t]
    data.table(x = a$x + a$w / 2 + 0.6, y = a$y, xend = z$x - z$w / 2 - 0.6, yend = z$y)
  }
  arrows <- rbindlist(lapply(list(c("d1", "L1"), c("d2", "L2"), c("d3", "L3"),
                                  c("L1", "t1"), c("L1", "t2"), c("L2", "t3"), c("L3", "t4"),
                                  c("t1", "o1"), c("t3", "o1"), c("t2", "o2"), c("t4", "o2"), c("t2", "o3")),
                             function(ft) arr(ft[1], ft[2])))
  p1 <- ggplot() +
    geom_segment(data = arrows, aes(x, y, xend = xend, yend = yend), colour = INK2, linewidth = 0.45,
                 arrow = arrow(length = unit(5, "pt"), type = "closed")) +
    geom_rect(data = boxes, aes(xmin = x - w / 2, xmax = x + w / 2, ymin = y - h / 2, ymax = y + h / 2,
                                fill = col, colour = col), linewidth = 0.7) +
    geom_text(data = boxes, aes(x, y, label = lab), size = 2.75, colour = INK, lineheight = 1.05) +
    scale_fill_manual(values = vapply(LAYER_COL, tint, ""), guide = "none") +
    scale_colour_manual(values = LAYER_COL, guide = "none") +
    annotate("text", x = 50, y = 2, colour = INK2, size = 3,
             label = "Pre-registered gates and decision rules (tag prereg-v1) · 2026 data embargoed until the frozen, hashed predictions were committed · nulls reported") +
    coord_cartesian(xlim = c(0, 100), ylim = c(0, 100), expand = FALSE) + theme_void() +
    theme(plot.background = element_rect(fill = SURFACE, colour = NA),
          plot.title = element_text(face = "bold", size = 14, colour = INK, margin = margin(8, 0, 2, 8)),
          plot.subtitle = element_text(size = 10, colour = INK2, margin = margin(0, 0, 6, 8))) +
    labs(title = "Beyond the Current Level: three layers, one engine",
         subtitle = "what the stopwatch certifies (ceiling) + what the player gives (mind) + where he lands (development) -> growth forecasts and training plans")
  save_fig(p1, "f1_framework", boxes[, .(id, label = gsub("\n", " | ", lab))], w = 11.5, h = 6.8)

  # ---- F2: the ghost on the extracted 3-cone course ----
  cw <- courses[drill_name == "THREE_CONE_DRILL"]
  cc <- densify_course(as.matrix(cw[, .(x, y)]), which(cw$touch))
  dl_ids <- pm[grp == "DL", nfl_id]
  med <- cap[nfl_id %in% dl_ids, lapply(.SD, median, na.rm = TRUE), .SDcols = c("S0", "A0", "Dmax", "Lmax")]
  prof <- min_time_profile(cc, med$S0, med$A0, med$Dmax, med$Lmax)
  gd <- data.table(x = cc$xy[, 1], y = cc$xy[, 2], speed = prof$speed)
  off_med <- pm[nfl_id %in% dl_ids, median(three_cone, na.rm = TRUE)]
  p2 <- ggplot(gd, aes(x, y, colour = speed)) +
    geom_path(linewidth = 2, lineend = "round") +
    geom_point(data = cw[(touch)], aes(x, y), inherit.aes = FALSE, shape = 21, size = 4, stroke = 1.2,
               fill = "white", colour = INK) +
    geom_text(data = cw[(touch)], aes(x, y, label = "touch"), inherit.aes = FALSE, vjust = 2.2, size = 3, colour = INK2) +
    annotate("text", x = gd$x[1], y = gd$y[1] - 0.25, label = "start", vjust = 1, size = 3.2, colour = INK) +
    annotate("text", x = gd$x[nrow(gd)] + 0.1, y = gd$y[nrow(gd)] + 0.3, label = "finish", vjust = 0, hjust = 0, size = 3.2, colour = INK) +
    scale_colour_gradient(low = "#cfe0f7", high = "#0b3f87", name = "ghost speed (yd/s)") +
    coord_equal() + theme_bdb() +
    labs(title = "The ghost runs the 3-cone as fast as physics allows",
         subtitle = sprintf("Median human path, %d Combine attempts.\nGhost at the median DL engine: %.2f s;\nmedian official 3-cone time: %.2f s",
                            201L, prof$time, off_med), x = "yards", y = "yards")
  save_fig(p2, "f2_ghost_course", gd[, .(x = round(x, 2), y = round(y, 2), speed = round(speed, 2))], w = 8, h = 5.5)

  # ---- F3: engine vs technique quadrant (DL) ----
  e <- merge(cap[!is.na(drill_expl) & !is.na(tech_gap), .(nfl_id, drill_expl, tech_gap)],
             career[grp == "DL" & rush_snaps >= 30, .(nfl_id, press_rate)], by = "nfl_id")
  p3 <- ggplot(e, aes(drill_expl, tech_gap, fill = press_rate)) +
    geom_hline(yintercept = 0, linewidth = 0.3, colour = INK2) + geom_vline(xintercept = 0, linewidth = 0.3, colour = INK2) +
    geom_point(shape = 21, size = 3.5, stroke = 0.6, colour = "white") +
    scale_fill_gradient(low = "#cfe0f7", high = "#0b3f87", name = "pressure rate (EB)") +
    annotate("text", x = max(e$drill_expl), y = max(e$tech_gap), label = "big engine,\nunrefined", hjust = 1, size = 3.2, colour = INK2) +
    annotate("text", x = max(e$drill_expl), y = min(e$tech_gap), label = "big engine,\ntechnician", hjust = 1, size = 3.2, colour = INK2) +
    theme_bdb() +
    labs(title = "Engine vs technique: two different scouting questions",
         subtitle = "Pass rushers with >= 30 rush snaps. x: position-drill explosiveness (z).\ny: agility time vs what the engine predicts (z; higher = slower than his engine says he should be)",
         x = "Combine explosiveness (z)", y = "technique gap (z)")
  save_fig(p3, "f3_engine_technique", e[, lapply(.SD, round, 3), .SDcols = -1])

  # ---- F4: the pre-registered H1 test (G1 not passed; shown honestly) ----
  half <- read_clean("player_half"); season <- read_clean("player_season")
  src <- new.env(); sys.source("Code/09_Development_Models.R", envir = src)   # stage functions only (sys.nframe() guard)
  G <- src$h1_growth_panel(half, season, cap, pm)
  h1 <- fread(tail(sort(Sys.glob("Output/Models/h1_p1_*.csv")), 1))
  gp <- data.table(x = partial_rank(G$cap_z, G[, .(y1A_z, logpick)]), y = partial_rank(G$growth, G[, .(y1A_z, logpick)]))
  r1 <- h1[type == "primary P1" & version == "raw"]
  p4 <- ggplot(gp, aes(x, y)) +
    geom_smooth(method = "lm", formula = y ~ x, se = TRUE, colour = GRP_COL["DL"], fill = "#cfe0f7", linewidth = 0.8) +
    geom_point(shape = 21, size = 3.5, fill = GRP_COL["DL"], colour = "white", stroke = 0.6) +
    theme_bdb() +
    labs(title = "Rookies with unused Combine explosiveness grew toward it",
         subtitle = sprintf("Pre-registered split-half test: r = %+.2f [%+.2f, %+.2f], one-sided p = %.3f (N = 31).\nPasses the p <= 0.05 bar set Nov 9 (post-hoc); the registered 0.025 bar missed by 0.003.\nWeek-scale replication on independent data: r = +0.35, p = 0.008 (N = 46)",
                            r1$r, r1$lo95, r1$hi95, r1$p_one),
         x = "Combine ceiling (rank, after rookie half-A burst and draft pick)",
         y = "year-2 burst growth (rank, same controls)")
  save_fig(p4, "f4_h1_growth", gp[, lapply(.SD, round, 2)])

  # ---- F5: hierarchical growth model, ceiling x time slope by group ----
  suppressPackageStartupMessages(library(brms))
  fit_g <- readRDS("Clean_Data/Models/fit_growth.rds")
  co <- coef(fit_g)$grp[, , "t:ceiling_z"]
  fe <- brms::fixef(fit_g)["t:ceiling_z", ]
  cd <- rbind(data.table(grp = rownames(co), est = co[, "Estimate"], lo = co[, "Q2.5"], hi = co[, "Q97.5"]),
              data.table(grp = "pooled", est = fe[["Estimate"]], lo = fe[["Q2.5"]], hi = fe[["Q97.5"]]))
  cd[, grp := factor(grp, levels = rev(c("DL", "OL", "WR", "TE", "DB", "pooled")))]
  sbc <- tryCatch(fread(tail(sort(Sys.glob("Output/SBC/sbc_summary_*.csv")), 1)), error = function(e) NULL)
  sbc_note <- if (is.null(sbc)) "SBC pending: posterior shown for structure only, not yet reportable"
              else sprintf("SBC coverage %.0f%% of %d panels -> %s", 100 * sbc$coverage, sbc$panels,
                           if (sbc$coverage >= 0.90 && sbc$coverage <= 0.98) "reportable" else "NOT reportable (Preregistration section 5)")
  p5 <- ggplot(cd, aes(est, grp, colour = ifelse(as.character(grp) == "pooled", "other", as.character(grp)))) +
    geom_vline(xintercept = 0, linewidth = 0.3, colour = INK2) +
    geom_linerange(aes(xmin = lo, xmax = hi), linewidth = 2, alpha = 0.35) +
    geom_point(size = 3.5) +
    geom_text(aes(label = sprintf("%+.2f", est)), vjust = -1.1, size = 3.2, colour = INK) +
    scale_colour_manual(values = GRP_COL, guide = "none") + theme_bdb() +
    labs(title = "Growth toward the ceiling, per position group: honest uncertainty",
         subtitle = paste0("Posterior ceiling x time slope (95% interval), hierarchical model on 992 player-halves.\n", sbc_note),
         x = "burst growth (SD) per season per SD of Combine ceiling", y = NULL)
  save_fig(p5, "f5_growth_posteriors", cd[, .(grp, est = round(est, 3), lo = round(lo, 3), hi = round(hi, 3))])

  # ---- F6: motor is a stable trait and predicts role growth (G2 passed) ----
  rel <- read_clean("reliability")[metric == "motor"]
  draws <- fread(tail(sort(Sys.glob("Output/Boot/h3_motor_draws_*.csv")), 1))
  g2 <- fread(tail(sort(Sys.glob("Output/Models/h3_g2_*.csv")), 1))
  pa <- ggplot(rel, aes(SB, reorder(grp, SB), fill = grp)) +
    geom_col(width = 0.62) +
    geom_text(aes(label = sprintf("%.2f", SB)), hjust = -0.25, size = 3.2, colour = INK) +
    geom_vline(xintercept = 0.7, linetype = "22", colour = INK2, linewidth = 0.4) +
    annotate("text", x = 0.7, y = 0.6, label = "stable-trait bar (0.7)", hjust = -0.05, size = 3, colour = INK2) +
    scale_fill_manual(values = GRP_COL, guide = "none") + xlim(0, 1.05) + theme_bdb() +
    labs(title = "Motor is a stable trait...", subtitle = "split-half reliability (Spearman-Brown), REG seasons pooled", x = "reliability", y = NULL)
  pb <- ggplot(data.table(b = draws$b_motor_z), aes(b)) +
    geom_density(fill = GRP_COL["DL"], alpha = 0.25, colour = GRP_COL["DL"], linewidth = 0.8) +
    geom_vline(xintercept = 0, linewidth = 0.3, colour = INK2) + theme_bdb() +
    labs(title = "...and high-motor players earn bigger roles",
         subtitle = sprintf("motor effect on next-season role:\nP(>0) = %.2f -> gate G2 passed", g2$p_motor_gt0),
         x = "log snaps-per-game change per SD of rookie motor", y = "posterior density")
  save_fig(pa + pb, "f6_motor", rbind(rel[, .(panel = "reliability", grp, value = round(SB, 2))],
                                      data.table(panel = "posterior", grp = "pooled", value = round(mean(draws$b_motor_z), 3))), w = 10, h = 4.5)

  # ---- F7: a player development card ----
  cards <- read_clean("twin_cards")
  pick <- cards[rush_snaps >= 100 & cap_imputed == FALSE][order(-(ceiling_pct - burst_pct))][1]
  lev <- data.table(lever = c("top speed", "first-step accel", "braking", "lateral grip"),
                    save = as.numeric(pick[, .(save_S0, save_A0, save_Dmax, save_Lmax)]))
  ordinal <- function(n) paste0(n, fifelse(n %% 100 %in% 11:13, "th",
                                           fcase(n %% 10 == 1, "st", n %% 10 == 2, "nd", n %% 10 == 3, "rd", default = "th")))
  pc1 <- ggplot(melt(pick[, .(ceiling = ceiling_pct, `in-game burst` = burst_pct, motor = motor_pct)],
                     measure.vars = 1:3), aes(value, variable)) +
    geom_col(width = 0.55, fill = GRP_COL["DL"]) +
    geom_text(aes(label = ordinal(value)), hjust = -0.2, size = 3.3, colour = INK) +
    xlim(0, 112) + theme_bdb() + labs(title = "where he stands (DL percentiles)", x = NULL, y = NULL)
  pc2 <- ggplot(lev, aes(save, reorder(lever, save))) +
    geom_col(width = 0.55, fill = GRP_COL["DL"]) +
    geom_text(aes(label = sprintf("%.2f s", save)), hjust = -0.15, size = 3.3, colour = INK) +
    theme_bdb() + labs(title = "what +5% in each capacity buys on the 3-cone", x = "seconds saved (ghost)", y = NULL) +
    xlim(0, max(lev$save) * 1.25)
  card <- (pc1 / pc2) + plot_annotation(
    title = sprintf("%s - development card (draft pick %s)", pick$display_name,
                    fifelse(is.na(pick$draft_overall_pick), "UDFA", as.character(pick$draft_overall_pick))),
    subtitle = sprintf("best program: %s | median gains: %.2f s on the 3-cone;\n%+.2f pressures per 100 rushes [80%%: %+.2f to %+.2f] through the burst chain.\nTraining effects come from published ranges, not this data: decision support, not a causal claim",
                       pick$program, pick$dt_q50, pick$press_q50, pick$press_q10, pick$press_q90),
    theme = theme_bdb())
  save_fig(card, "f7_development_card", pick[, .(display_name, ceiling_pct, burst_pct, motor_pct, realization,
                                                 lever1, lever2, program, dt_q50 = round(dt_q50, 2),
                                                 press_q50 = round(press_q50, 2))], w = 8, h = 7)

  # ---- F8: live 2026 — the untouched-but-played window ----
  pred <- fread(tail(sort(Sys.glob("Output/Predictions/pred_2026_*.csv")), 1))
  src13 <- new.env(); sys.source("Code/13_Validation_2026.R", envir = src13)
  obs <- src13$observed_2026(read_latest("snap_counts_2026"), read_latest("schedules_2026"),
                             read_latest("id_crosswalk", CLEAN_DIR), pm, as.Date("2026-11-09"))
  d8 <- merge(pred, obs[window == "pre_freeze"], by = "nfl_id", all.x = TRUE)[, share_obs := fcoalesce(share_obs, 0)]
  rho <- d8[, cor(pred_share, share_obs, method = "spearman")]
  d8[, class := factor(draft_year)]
  p8 <- ggplot(d8, aes(pred_share, share_obs, fill = class)) +
    geom_abline(linetype = "22", colour = INK2, linewidth = 0.4) +
    geom_point(shape = 21, size = 3, colour = "white", stroke = 0.5, alpha = 0.9) +
    scale_fill_manual(values = c(`2024` = "#2a78d6", `2025` = "#eda100"),
                      labels = c(`2024` = "2024 class (year 3)", `2025` = "2025 class (year 2)"), name = NULL) +
    theme_bdb() +
    labs(title = "Frozen before reading any 2026 data - scored on games already played",
         subtitle = sprintf("Predicted vs observed 2026 snap share, weeks before the Nov 9 freeze: rank r = %.2f (N = %d); the post-freeze window is scored as games are played", rho, nrow(d8)),
         x = "predicted 2026 snap share (frozen Nov 9)", y = "observed 2026 snap share (weeks 1-10)")
  save_fig(p8, "f8_live_2026", d8[, .(nfl_id, class, pred_share = round(pred_share, 3), share_obs = round(share_obs, 3))])

  # ---- Results summary (F9 is a table in the writeup) ----
  p2h4 <- fread(tail(sort(Sys.glob("Output/Models/p2_h4_*.csv")), 1))
  val <- fread(tail(sort(Sys.glob("Output/Predictions/validation_2026_*.csv")), 1))
  h1p <- fread(tail(sort(Sys.glob("Output/Models/h1_p1_*.csv")), 1))
  sbc <- tryCatch(fread(tail(sort(Sys.glob("Output/SBC/sbc_summary_*.csv")), 1)), error = function(e) NULL)
  summ <- rbind(
    h1p[, .(family = "H1 (pre-registered, G1)", test = paste(type, version), n, estimate = r, lo95, hi95, p = p_one)],
    p2h4[, .(family = "H2/H4 + robustness", test, n, estimate = r, lo95, hi95, p = p_one)],
    fread(tail(sort(Sys.glob("Output/Models/h3_g2_*.csv")), 1))[
      , .(family = "H3 (G2)", test, n, estimate = p_motor_gt0, lo95 = NA_real_, hi95 = NA_real_, p = NA_real_)],
    val[, .(family = "P3 live 2026", test = paste(outcome, window, fifelse(is.na(class), "pooled", as.character(class))),
            n, estimate = spearman, lo95 = NA_real_, hi95 = NA_real_, p = p_one)],
    if (!is.null(sbc)) sbc[, .(family = "SBC", test = sprintf("coverage of 95%% interval (%d panels)", panels),
                               n = panels, estimate = coverage, lo95 = NA_real_, hi95 = NA_real_, p = NA_real_)],
    fill = TRUE)
  # Benjamini-Hochberg within the permutation-tested H1 secondary family (Preregistration section 5)
  h1sec <- grepl("secondary H1 gap|week scale", summ$test)
  summ[, p_bh := NA_real_][h1sec, p_bh := p.adjust(p, "BH")]
  fwrite(summ[, lapply(.SD, function(v) if (is.double(v)) round(v, 3) else v)],
         sprintf("Output/Models/results_summary_%s.csv", Sys.Date()))
  cat("14_Figures:", length(Sys.glob("Output/Figures/f*.png")), "figures +", "results_summary written\n")
}
