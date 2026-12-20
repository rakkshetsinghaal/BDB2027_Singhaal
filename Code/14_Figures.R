# 14_Figures.R — write-up figures (PNG) and the results summary table
# Inputs:  Clean_Data tables from stages 02-12 and the Output/Models, Output/Boot, Output/SBC, Output/Predictions CSVs
# Outputs: Output/Figures/f*.png with a *_data.csv twin each (derived player metrics only, no competition rows);
#          Output/Models/results_summary_<date>.csv
# Run:     Rscript Code/14_Figures.R   (from the project root; minutes; or step 'figures' of Bash/02_Run_All.sh)
# Style: journal figures. White background, axis lines and ticks, no grid, no in-image titles (the caption in the
# write-up carries the title), black and greys only so every figure survives greyscale printing; groups are named on an
# axis or told apart by marker shape, never by colour alone. Multi-panel figures carry "Panel A/B" labels.
suppressPackageStartupMessages({ library(ggplot2); library(patchwork) })

# Position-group colours: used by the dark Kaggle notebook (it sources this file), not by the print figures below
GRP_COL <- c(DL = "#257de0", OL = "#f47230", DB = "#00b894", WR = "#f2a600", TE = "#ee7fac", pooled = "#666666")
INK <- "#000000"; GREY_D <- "#4d4d4d"; GREY_M <- "#8c8c8c"; GREY_L <- "#d9d9d9"; SURFACE <- "#ffffff"
PROGRAM_LAB <- c(speed_first = "speed block", power_first = "power block", agility_first = "agility block",
                 mind_first = "effort (motor) block")

# Returns the shared journal theme: classic axes, no grid, legend below the panel, plain panel titles
theme_paper <- function(base = 11) {
  theme_classic(base_size = base) +
    theme(plot.background = element_rect(fill = SURFACE, colour = NA),
          axis.line = element_line(linewidth = 0.35, colour = INK), axis.ticks = element_line(linewidth = 0.35, colour = INK),
          axis.text = element_text(colour = INK), axis.title = element_text(colour = INK),
          plot.title = element_text(face = "plain", size = base, hjust = 0, margin = margin(0, 0, 6, 0)),
          plot.title.position = "plot", plot.margin = margin(6, 10, 6, 6),
          legend.position = "bottom", legend.title = element_text(size = base - 1),
          legend.text = element_text(size = base - 1), legend.key.height = unit(10, "pt"))
}

# Returns the figure name after saving the PNG (300 dpi, white) and its data twin
save_fig <- function(p, name, data_twin, w = 6.5, h = 4.3) {
  dir.create("Output/Figures", showWarnings = FALSE, recursive = TRUE)
  ggsave(sprintf("Output/Figures/%s.png", name), p, width = w, height = h, dpi = 300, bg = SURFACE,
         device = grDevices::png, type = "cairo")
  fwrite(data_twin, sprintf("Output/Figures/%s_data.csv", name))
  invisible(name)
}

# Returns the residuals of ranked v on ranked controls (the partial-scatter axes used in the tests themselves)
partial_rank <- function(v, Z) qr.resid(qr(cbind(1, apply(Z, 2, rank))), rank(v))

# Returns the newest dated CSV matching a glob
latest_csv <- function(glob) fread(tail(sort(Sys.glob(glob)), 1))

# Returns a p-value formatted for a figure label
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
  # Box fill marks the column (sources and uses white, measurement layers light grey, tested links very light grey)
  COL_FILL <- c(data = SURFACE, ceiling = "#e6e6e6", mind = "#e6e6e6", dev = "#e6e6e6", test = "#f4f4f4", out = SURFACE)
  # Columns: data (x 1-20), layers (23.5-43.5), tested links (48.5-71.5), a bracket at x 75, uses (79.25-98.75)
  boxes <- rbindlist(list(
    data.table(id = "d1", x = 10.5, y = 79, w = 19, h = 17, col = "data",
               lab = "Combine Tracking\n10 Hz; 40-yd dash,\nagility drills,\nposition drills"),
    data.table(id = "d2", x = 10.5, y = 50, w = 19, h = 17, col = "data",
               lab = "NFL Game Tracking\n2023–25 regular season\n+ play context,\npenalty descriptions"),
    data.table(id = "d3", x = 10.5, y = 21, w = 19, h = 17, col = "data",
               lab = "Public History\nnflverse draft classes\n2013–22; snap counts,\nPFR pressures"),
    data.table(id = "L1", x = 33.5, y = 79, w = 20, h = 17, col = "ceiling",
               lab = "Layer 1: Ceiling\nengine: S₀, A₀, Dₘₐₓ, Lₘₐₓ\ndrill explosiveness\nghost + technique gap"),
    data.table(id = "L2", x = 33.5, y = 50, w = 20, h = 17, col = "mind",
               lab = "Layer 2: Mind\nmotor: effort relative\nto own top speed\ndiscipline, resilience"),
    data.table(id = "L3", x = 33.5, y = 21, w = 20, h = 17, col = "dev",
               lab = "Layer 3: Development\nTeam Development Index:\nyear-1 to year-3 growth\nbeyond draft slot"),
    data.table(id = "t1", x = 60, y = 86, w = 23, h = 13.5, col = "test",
               lab = sprintf("H1: Growth Toward Ceiling\nr = %+.2f (N = %d)\nr = %+.2f in-season (N = %d)",
                             r_h1$r, r_h1$n, r_wk$r, r_wk$n)),
    data.table(id = "t2", x = 60, y = 64.5, w = 23, h = 13.5, col = "test",
               lab = sprintf("H2: Ceiling → Pressure Rate\nr = %+.2f, %s (N = %d)\nbeyond pick, size, 40 time",
                             r_h2$r, fmt_p(r_h2$p_one), r_h2$n)),
    data.table(id = "t3", x = 60, y = 43, w = 23, h = 13.5, col = "test",
               lab = sprintf("H3: Motor → Next-Season Role\nP(effect > 0) = %.2f\n(N = %d transitions)", g2$p_motor_gt0, g2$n)),
    data.table(id = "t4", x = 60, y = 21.5, w = 23, h = 13.5, col = "test",
               lab = "H5: TDI Moderates Growth\nnot detected at this N"),
    data.table(id = "o1", x = 89, y = 72, w = 19.5, h = 19, col = "out",
               lab = sprintf("2026 Holdout\nrole forecasts from\n2023–25 data only\nrank r = %.2f", r_v$spearman)),
    data.table(id = "o2", x = 89, y = 46, w = 19.5, h = 19, col = "out",
               lab = "Development Card\ntraining-block simulator\nper player, with\nintervals"),
    data.table(id = "o3", x = 89, y = 20, w = 19.5, h = 19, col = "out",
               lab = "Weekly Monitoring\nburst realization and\nmotor from league\ntracking")))
  # Each box: its first line set bold at the top, the rest below it
  boxes[, `:=`(head = sub("\n.*$", "", lab), body = sub("^[^\n]*\n", "", lab))]
  boxes[, `:=`(n_body = lengths(strsplit(body, "\n")))]
  boxes[, ty := y + (n_body + 1) * 1.55 - fifelse(id %like% "^o", 0, 1.3)]   # block of head + body centred in the box
  # Which tested links each use draws on, printed at the foot of its box (the bracket shows only that all feed in)
  uses <- data.table(id = c("o1", "o2", "o3"), tag = c("draws on H1, H3", "draws on H2, H5", "draws on H2"))
  uses <- boxes[uses, on = "id"][, .(x, y = y - h / 2 + 2.2, tag)]
  arr <- function(f, t, b = boxes) {
    a <- b[id == f]; z <- b[id == t]
    data.table(x = a$x + a$w / 2 + 0.6, y = a$y, xend = z$x - z$w / 2 - 0.6, yend = z$y)
  }
  arrows <- rbindlist(lapply(list(c("d1", "L1"), c("d2", "L2"), c("d3", "L3"),
                                  c("L1", "t1"), c("L1", "t2"), c("L2", "t3"), c("L3", "t4")),
                             function(ft) arr(ft[1], ft[2])))
  # The tested links join one vertical bracket, which feeds each use: no crossing connectors
  bus_x <- 75
  tests <- boxes[id %like% "^t"]; outs <- boxes[id %like% "^o"]
  bus <- rbind(tests[, .(x = x + w / 2 + 0.6, y, xend = bus_x, yend = y)],
               data.table(x = bus_x, y = min(c(tests$y, outs$y)), xend = bus_x, yend = max(c(tests$y, outs$y))))
  feeds <- outs[, .(x = bus_x, y, xend = x - w / 2 - 0.6, yend = y)]
  heads <- data.table(x = c(10.5, 33.5, 60, 89), lab = c("Data Sources", "Player Measures", "Tested Links", "Uses"))
  p1 <- ggplot() +
    geom_segment(data = arrows, aes(x, y, xend = xend, yend = yend), colour = INK, linewidth = 0.35,
                 arrow = arrow(length = unit(4.5, "pt"), type = "closed")) +
    geom_segment(data = bus, aes(x, y, xend = xend, yend = yend), colour = INK, linewidth = 0.35, lineend = "square") +
    geom_segment(data = feeds, aes(x, y, xend = xend, yend = yend), colour = INK, linewidth = 0.35,
                 arrow = arrow(length = unit(4.5, "pt"), type = "closed")) +
    geom_rect(data = boxes, aes(xmin = x - w / 2, xmax = x + w / 2, ymin = y - h / 2, ymax = y + h / 2, fill = col),
              colour = INK, linewidth = 0.35) +
    geom_text(data = boxes, aes(x, ty, label = head), size = 3.3, fontface = "bold", colour = INK, vjust = 1) +
    geom_text(data = boxes, aes(x, ty - 3.4, label = body), size = 3.3, colour = INK, lineheight = 1.0, vjust = 1) +
    geom_text(data = uses, aes(x, y, label = tag), size = 3.0, colour = GREY_D, fontface = "italic") +
    geom_text(data = heads, aes(x, 98, label = lab), size = 3.9, fontface = "bold", colour = INK) +
    scale_fill_manual(values = COL_FILL, guide = "none") +
    coord_cartesian(xlim = c(0, 100), ylim = c(8, 100.5), expand = FALSE) + theme_void() +
    theme(plot.background = element_rect(fill = SURFACE, colour = NA))
  save_fig(p1, "f1_framework", boxes[, .(id, label = gsub("\n", " | ", lab))], w = 10, h = 5.8)

  # ---- F2: the ghost on the extracted 3-cone course ----
  cw <- courses[drill_name == "THREE_CONE_DRILL"]
  cc <- densify_course(as.matrix(cw[, .(x, y)]), which(cw$touch))
  dl_ids <- pm[grp == "DL", nfl_id]
  med <- cap[nfl_id %in% dl_ids, lapply(.SD, median, na.rm = TRUE), .SDcols = c("S0", "A0", "Dmax", "Lmax")]
  prof <- min_time_profile(cc, med$S0, med$A0, med$Dmax, med$Lmax)
  gd <- data.table(x = cc$xy[, 1], y = cc$xy[, 2], speed = prof$speed)
  p2 <- ggplot(gd, aes(x, y, colour = speed)) +
    geom_path(linewidth = 1.6, lineend = "round") +
    geom_point(data = cw[(touch)], aes(x, y), inherit.aes = FALSE, shape = 21, size = 3.2, stroke = 0.6,
               fill = SURFACE, colour = INK) +
    geom_text(data = cw[(touch)], aes(x, y, label = "Touch"), inherit.aes = FALSE, vjust = 2.1, size = 3.4, colour = INK) +
    annotate("text", x = gd$x[1], y = gd$y[1] - 0.25, label = "Start", vjust = 1, size = 3.6, colour = INK) +
    annotate("text", x = gd$x[nrow(gd)] + 0.1, y = gd$y[nrow(gd)] + 0.3, label = "Finish", vjust = 0, hjust = 0,
             size = 3.6, colour = INK) +
    scale_colour_gradient(low = GREY_L, high = INK, name = "Ghost Speed (yd/s)") +
    coord_equal() + theme_paper(11) +
    theme(legend.key.width = unit(26, "pt"), legend.title = element_text(vjust = 0.8)) +
    labs(x = "Yards", y = "Yards")
  save_fig(p2, "f2_ghost_course", gd[, .(x = round(x, 2), y = round(y, 2), speed = round(speed, 2))], w = 4.2, h = 5.6)

  # ---- F3: engine vs technique quadrant (DL) ----
  e <- merge(cap[!is.na(drill_expl) & !is.na(tech_gap), .(nfl_id, drill_expl, tech_gap)],
             career[grp == "DL" & rush_snaps >= 30, .(nfl_id, press_rate)], by = "nfl_id")
  p3 <- ggplot(e, aes(drill_expl, tech_gap, fill = press_rate)) +
    geom_hline(yintercept = 0, linewidth = 0.3, colour = GREY_M, linetype = "22") +
    geom_vline(xintercept = 0, linewidth = 0.3, colour = GREY_M, linetype = "22") +
    geom_point(shape = 21, size = 2.8, stroke = 0.4, colour = INK) +
    scale_fill_gradient(low = SURFACE, high = INK, name = "Career Pressure Rate (Shrunk)") +
    annotate("text", x = max(e$drill_expl), y = max(e$tech_gap), label = "Big Engine,\nUnrefined", hjust = 1, vjust = 1,
             size = 3.3, colour = INK) +
    annotate("text", x = max(e$drill_expl), y = min(e$tech_gap) - 0.3, label = "Big Engine, Refined", hjust = 1,
             vjust = 1, size = 3.3, colour = INK) +
    theme_paper() + theme(legend.key.width = unit(26, "pt"), legend.title = element_text(vjust = 0.8)) +
    labs(x = "Combine Explosiveness (z)", y = "Technique Gap (z)")
  save_fig(p3, "f3_engine_technique", e[, lapply(.SD, round, 3), .SDcols = -1], w = 6.2, h = 4.6)

  # ---- F4: H1 split-half growth test ----
  half <- read_clean("player_half"); season <- read_clean("player_season")
  src <- new.env(); sys.source("Code/10_Development_Models.R", envir = src)   # stage functions only (sys.nframe() guard)
  G <- src$h1_growth_panel(half, season, cap, pm)
  gp <- data.table(x = partial_rank(G$cap_z, G[, .(y1A_z, logpick)]), y = partial_rank(G$growth, G[, .(y1A_z, logpick)]))
  p4 <- ggplot(gp, aes(x, y)) +
    geom_smooth(method = "lm", formula = y ~ x, se = TRUE, colour = INK, fill = GREY_L, linewidth = 0.6) +
    geom_point(shape = 21, size = 2.6, fill = GREY_D, colour = INK, stroke = 0.4) +
    theme_paper() +
    labs(x = "Combine Ceiling (Partial Rank)", y = "Year-2 Burst Growth (Partial Rank)")
  save_fig(p4, "f4_h1_growth", gp[, lapply(.SD, round, 2)], w = 6, h = 4.2)

  # ---- F5: hierarchical growth model, ceiling × time slope by group ----
  suppressPackageStartupMessages(library(brms))
  fit_g <- readRDS("Clean_Data/Models/fit_growth.rds")
  co <- coef(fit_g)$grp[, , "t:ceiling_z"]
  fe <- brms::fixef(fit_g)["t:ceiling_z", ]
  cd <- rbind(data.table(grp = rownames(co), est = co[, "Estimate"], lo = co[, "Q2.5"], hi = co[, "Q97.5"]),
              data.table(grp = "pooled", est = fe[["Estimate"]], lo = fe[["Q2.5"]], hi = fe[["Q97.5"]]))
  cd[, grp := factor(grp, levels = rev(c("DL", "OL", "WR", "TE", "DB", "pooled")))]
  p5 <- ggplot(cd, aes(est, grp, shape = grp == "pooled")) +
    geom_vline(xintercept = 0, linewidth = 0.3, colour = GREY_M, linetype = "22") +
    geom_linerange(aes(xmin = lo, xmax = hi), linewidth = 0.5, colour = INK) +
    geom_point(size = 2.8, fill = SURFACE, colour = INK, stroke = 0.6) +
    geom_text(aes(label = sprintf("%+.2f", est)), vjust = -1.0, size = 3.4, colour = INK) +
    scale_shape_manual(values = c(`FALSE` = 16, `TRUE` = 23), guide = "none") +   # pooled estimate: open diamond
    scale_y_discrete(labels = function(g) sub("^pooled$", "Pooled", g)) +   # the twin keeps the "pooled" key
    theme_paper() +
    labs(x = "Burst Growth (SD Per Season) Per SD Of Combine Ceiling", y = "Position Group")
  save_fig(p5, "f5_growth_posteriors", cd[, .(grp, est = round(est, 3), lo = round(lo, 3), hi = round(hi, 3))],
           w = 6, h = 3.9)

  # ---- F6: motor is a stable trait and predicts role growth ----
  rel <- read_clean("reliability")[metric == "motor"]
  draws <- latest_csv("Output/Boot/h3_motor_draws_*.csv")
  pa <- ggplot(rel, aes(SB, reorder(grp, SB))) +
    geom_col(width = 0.6, fill = GREY_M, colour = INK, linewidth = 0.3) +
    geom_text(aes(label = sprintf("%.2f", SB)), hjust = -0.25, size = 3.4, colour = INK) +
    geom_vline(xintercept = 0.7, linetype = "22", colour = INK, linewidth = 0.35) +
    scale_x_continuous(limits = c(0, 1.05), breaks = seq(0, 1, 0.25), expand = c(0, 0)) + theme_paper() +
    labs(title = "Panel A. Split-Half Reliability Of Motor", x = "Reliability (Spearman–Brown)", y = "Position Group")
  pb <- ggplot(data.table(b = draws$b_motor_z), aes(b)) +
    geom_density(fill = GREY_L, colour = INK, linewidth = 0.5) +
    geom_vline(xintercept = 0, linewidth = 0.35, colour = INK, linetype = "22") + theme_paper() +
    scale_y_continuous(expand = expansion(c(0, 0.05))) +
    labs(title = "Panel B. Rookie Motor Effect On Next-Season Role",
         x = "Log Snaps-Per-Game Change Per SD Of Rookie Motor", y = "Posterior Density")
  save_fig(pa + pb + theme(plot.margin = margin(6, 18, 6, 6)), "f6_motor", rbind(rel[, .(panel = "reliability", grp, value = round(SB, 2))],
                                      data.table(panel = "posterior mean", grp = "pooled", value = round(mean(draws$b_motor_z), 3))),
           w = 9, h = 3.8)

  # ---- F7: a player development card ----
  cards <- read_clean("twin_cards")
  pick <- cards[rush_snaps >= 100 & cap_imputed == FALSE][order(-(ceiling_pct - burst_pct))][1]
  lev <- data.table(lever = c("Top Speed (S₀)", "First-Step Acceleration (A₀)", "Braking (Dₘₐₓ)", "Lateral Grip (Lₘₐₓ)"),
                    save = as.numeric(pick[, .(save_S0, save_A0, save_Dmax, save_Lmax)]))
  ordinal <- function(n) paste0(n, fifelse(n %% 100 %in% 11:13, "th",
                                           fcase(n %% 10 == 1, "st", n %% 10 == 2, "nd", n %% 10 == 3, "rd", default = "th")))
  pc1 <- ggplot(melt(pick[, .(`Combine Ceiling` = ceiling_pct, `In-Game Burst` = burst_pct, Motor = motor_pct)],
                     measure.vars = 1:3), aes(value, variable)) +
    geom_col(width = 0.55, fill = GREY_M, colour = INK, linewidth = 0.3) +
    geom_text(aes(label = ordinal(value)), hjust = -0.2, size = 3.5, colour = INK) +
    scale_x_continuous(limits = c(0, 112), breaks = seq(0, 100, 25), expand = c(0, 0)) + theme_paper() +
    labs(title = "Panel A. Percentile Among DL", x = "Percentile", y = NULL)
  pc2 <- ggplot(lev, aes(save, reorder(lever, save))) +
    geom_col(width = 0.55, fill = GREY_M, colour = INK, linewidth = 0.3) +
    geom_text(aes(label = sprintf("%.2f s", save)), hjust = -0.15, size = 3.5, colour = INK) +
    scale_x_continuous(limits = c(0, max(lev$save) * 1.25), expand = c(0, 0)) + theme_paper() +
    labs(title = "Panel B. 3-Cone Time Saved By +5% In Each Capacity (Ghost)", x = "Seconds", y = NULL)
  # The player and the recommended block are stated under the panels (the caption is the same for any player)
  card <- (pc1 / pc2) + plot_annotation(
    caption = paste(strwrap(sprintf("Player: %s (DL, %s). Recommended block: %s; median gain %.2f s on the 3-cone and %+.2f pressures per 100 rushes (80%% interval %+.2f to %+.2f) through the burst channel. Training effects are literature ranges, not estimates from this data.",
                      pick$display_name,
                      fifelse(is.na(pick$draft_overall_pick), "undrafted", paste("pick", pick$draft_overall_pick)),
                      PROGRAM_LAB[[pick$program]], pick$dt_q50, pick$press_q50, pick$press_q10, pick$press_q90),
                      width = 84), collapse = "\n"),   # wrapped to the 6.5 in panel width
    theme = theme(plot.caption = element_text(hjust = 0, size = 9, colour = INK, lineheight = 1.1),
                  plot.caption.position = "plot"))
  save_fig(card, "f7_development_card", pick[, .(display_name, ceiling_pct, burst_pct, motor_pct, realization,
                                                 lever1, lever2, program, dt_q50 = round(dt_q50, 2),
                                                 press_q50 = round(press_q50, 2))], w = 6.5, h = 5)

  # ---- F8: the 2026 holdout ----
  pred <- latest_csv("Output/Predictions/pred_2026_*.csv")
  src12 <- new.env(); sys.source("Code/12_Validation_2026.R", envir = src12)
  obs <- src12$observed_2026(read_latest("snap_counts_2026"), read_latest("id_crosswalk", CLEAN_DIR), pm)
  d8 <- merge(pred, obs, by = "nfl_id", all.x = TRUE)[, share_obs := fcoalesce(share_obs, 0)]
  d8[, class := factor(draft_year)]
  p8 <- ggplot(d8, aes(pred_share, share_obs, shape = class)) +
    geom_abline(linetype = "22", colour = GREY_M, linewidth = 0.35) +
    geom_point(size = 2.2, stroke = 0.45, colour = INK, fill = GREY_D, alpha = 0.85) +
    scale_shape_manual(values = c(`2024` = 21, `2025` = 1),   # filled vs open circles: legible in greyscale
                       labels = c(`2024` = "2024 Class (Year 3)", `2025` = "2025 Class (Year 2)"), name = NULL) +
    coord_cartesian(xlim = c(0, 1), ylim = c(0, 1)) + theme_paper() +
    labs(x = "Predicted 2026 Snap Share", y = "Observed 2026 Snap Share (0 = Did Not Play)")
  save_fig(p8, "f8_holdout_2026", d8[, .(class, pred_share = round(pred_share, 3), share_obs = round(share_obs, 3))],
           w = 6, h = 4.6)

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
