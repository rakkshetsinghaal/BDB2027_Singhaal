# _targets.R — the data pipeline as a dependency graph: stages 01–07 and the 10/11 data tables (mind, TDI).
# The model and simulation stages run standalone in this order, each writing dated outputs the next one reads:
#   09 h1 | p2 | growth -> Bash/06_SBC_Slurm.sh -> 09 sbc_summary -> 10 role -> 12 -> 13 freeze (commit!) -> 13 score -> 14
#   08 (RL ghost) runs through Bash/07_Ghost_RL_Slurm.sh and only feeds the narrative unless its acceptance test passes.
# Inputs:  Raw_Data/NFL_Data/*.csv (tracked as files, so a changed CSV re-runs everything downstream of it); the newest
#          dated external files from Code/05_External_Data.R, which runs on its own because it needs internet
# Outputs: Clean_Data/*.parquet (feature store) and the targets store in Clean_Data/Targets_Store
# Run:     targets::tar_make() from the project root (or Bash/03_Run_Pipeline.sh); graph: targets::tar_visnetwork()
# Runs locally on crew local workers. Jobs the local caps cannot carry go to Slurm scripts in Bash/ (Blueprint 8.1).
library(targets)
tar_source("Code/Helpers")             # validated functions (Blueprint 7.4) and I/O helpers, in their numbered order
tar_source(list.files("Code", pattern = "^(0[1-9]|1[0-4])_.*\\.R$", full.names = TRUE))   # stage functions only:
                                       # each stage's run code sits under if (sys.nframe() == 0L), so sourcing does not run it

tar_option_set(packages = c("data.table", "arrow", "xgboost"), format = "qs", seed = 2027,
               controller = crew::crew_controller_local(workers = 4))   # raise to the cores of the session in use

COMP_FILES <- c("players.csv", "games.csv", "player_play.csv", "combine_results.csv",
                "player_career_successes.csv", "combine_tracking.csv")

list(
  # ---- 01 Ingest ----
  tar_target(comp_files, file.path(RAW_DIR, COMP_FILES), format = "file"),
  tar_target(comp, ingest_competition(dirname(comp_files[1]))),
  tar_target(players_master, build_players_master(comp)),
  tar_target(players_master_file, write_clean(players_master, "players_master"), format = "file"),
  tar_target(games_file, write_clean(comp$games, "games"), format = "file"),
  tar_target(player_play_file, write_clean(comp$pplay, "player_play"), format = "file"),

  # ---- 02 Combine features ----
  tar_target(ct, prep_combine_tracking(comp$ctrack)),
  tar_target(capacity, build_combine_capacity(ct, players_master)),
  tar_target(capacity_file, write_clean(capacity, "combine_capacity"), format = "file"),
  tar_target(ghost_baseline_check, ghost_check(capacity, ct)),            # 3-cone at median capacity: expect ~6.84 s

  # ---- 03 Game kinematics (one branch per season file) ----
  tar_target(season, SEASONS),
  tar_target(track_file, file.path(RAW_DIR, sprintf("game_tracking_%d.csv", season)), pattern = map(season), format = "file"),
  tar_target(kin, season_kinematics(season, dirname(track_file)), pattern = map(season, track_file)),
  tar_target(kin_file, write_clean(kin, sprintf("game_kinematics_%d", season)), pattern = map(kin, season), format = "file"),

  # ---- 04 Context tables ----
  tar_target(plays, build_play_table(comp$pplay, data.table::as.data.table(kin), capacity)),
  tar_target(plays_file, write_clean(plays, "plays"), format = "file"),

  # ---- 05 External data (newest dated pulls; checked every run, so a new pull re-runs only what depends on it) ----
  tar_target(xwalk_file, latest_path("id_crosswalk", CLEAN_DIR), format = "file", cue = tar_cue("always")),
  tar_target(snap_counts_file, latest_path("snap_counts"), format = "file", cue = tar_cue("always")),
  tar_target(pfr_def_file, latest_path("pfr_def_week"), format = "file", cue = tar_cue("always")),

  # ---- 06 Player tables ----
  tar_target(player_tables, build_player_tables(plays, read_parquet_dt(xwalk_file), read_parquet_dt(snap_counts_file),
                                                read_parquet_dt(pfr_def_file))),
  tar_target(player_tables_check, report_checks(check_player_tables(player_tables, plays), "06_Player_Tables")),
  tar_target(player_tables_files, { player_tables_check; write_player_tables(player_tables) }, format = "file"),   # after the checks

  # ---- 07 Ghost environment (3-cone and shuttle courses; the shuttle stays uncalibrated, Blueprint 6.2d) ----
  tar_target(ghost_env, build_ghost_environment(ct, players_master, capacity)),
  tar_target(ghost_env_check, report_checks(check_ghost_environment(ghost_env, capacity, ct), "07_Ghost_Environment")),
  tar_target(ghost_env_files, { ghost_env_check
    c(write_clean(ghost_env$courses, "courses"), write_clean(ghost_env$ghost, "ghost_baseline")) }, format = "file"),

  # ---- 11 Team Development Index (before 10: the role panel joins the TDI) ----
  tar_target(draft_picks_file, latest_path("draft_picks"), format = "file", cue = tar_cue("always")),
  tar_target(tdi_tables, build_tdi_tables(read_parquet_dt(draft_picks_file), read_parquet_dt(snap_counts_file),
                                          read_parquet_dt(pfr_def_file), players_master, read_parquet_dt(xwalk_file))),
  tar_target(tdi_check, report_checks(check_tdi(tdi_tables$tdi, tdi_tables$w, tdi_tables$ptdi, tdi_tables$press), "11_TDI_History")),
  tar_target(tdi_files, { tdi_check
    c(write_clean(tdi_tables$tdi, "tdi"), write_clean(tdi_tables$ptdi, "player_tdi")) }, format = "file"),

  # ---- 10 Mind layer data (the H3 role model itself runs standalone: Code/10_Mind_Layer.R role) ----
  tar_target(cfbd_stats_file, latest_path("cfbd_season_stats"), format = "file", cue = tar_cue("always")),
  tar_target(cfbd_rec_file, latest_path("cfbd_recruiting"), format = "file", cue = tar_cue("always")),
  tar_target(mind, build_mind_table(player_tables$player_career,
                                    college_proxies(read_parquet_dt(xwalk_file), read_parquet_dt(cfbd_stats_file),
                                                    read_parquet_dt(cfbd_rec_file)))),
  tar_target(role_panel, build_role_panel(player_tables$player_season, player_tables$player_half, capacity,
                                          players_master, tdi_tables$ptdi)),
  tar_target(mind_files, c(write_clean(mind, "mind"), write_clean(role_panel, "role_panel")), format = "file")
)
