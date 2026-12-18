# Beyond the Current Level: Combine Tracking, Growth and Role in the NFL

*NFL Big Data Bowl 2027 · Open Track*

## 1. Motivation

The Combine measures a prospect in February; teams pay for the player two seasons later. Stopwatch times compress a drill into one number and discard the movement behind the time. This submission uses 10 Hz Combine tracking to measure three things scouting reports describe but rarely quantify: a player's physical ceiling, how much of that ceiling the player expresses on the field (effort), and the development environment. Each measure is linked to regular-season outcomes from NFL game tracking: pass-rush production, growth between seasons, next-season role, and a 2026 holdout season. The analysis centres on defensive linemen (DL) and extends to all five position groups where the measure generalizes.

## 2. Data and measures *(Figure 1)*

**Combine engine.** Each 40-yard dash speed trace is fitted to the sprint model v(t) = S0·(1 − e^(−t/τ)), giving top speed S0 and maximum acceleration A0 = S0/τ. Braking (Dmax) and lateral grip (Lmax) come from the 3-cone and short-shuttle traces. Tracked top speed correlates −0.98 with the official 40 time; A0 correlates −0.51 with the 10-yard split (N = 418).

**Drill explosiveness (the ceiling).** The best peak signed acceleration in each position drill, z-scored within drill and averaged over at least three drills (N = 500). The tracking acceleration column is unsigned, so acceleration is recomputed from smoothed speed; otherwise deceleration counts as explosiveness.

**In-game burst.** Peak acceleration in the first 1.5 s after the snap, on position-relevant snaps (pass rushes for DL, pass protection for OL, routes for WR and TE, coverage for DB). A gradient-boosting model of alignment, down, distance and play type gives a context-adjusted burst over expected.

**Motor (effort).** On plays without a target or tackle for the player, peak speed in the 2 s after the throw or handoff divided by the player's own Combine top speed, centred within alignment × play type × coverage cells. Motor measures effort against the player's own engine.

**Ghost and technique gap.** The ghost is a point mass with one player's engine that runs the median human 3-cone path as fast as physics allows: speed capped by grip on curves (v²κ ≤ Lmax), propulsion fading with speed, bounded braking, a full stop at each touch line. Official time minus ghost time is the technique gap: time lost to footwork rather than engine.

**Team Development Index (TDI).** From 1,928 draftees of the 2013–2022 classes, each team's average year-1 to year-3 snap-share growth beyond draft-slot expectation, shrunk by cell size.

Both game measures are stable traits: split-half reliabilities (alternate games, Spearman–Brown) are 0.82–0.98 for burst and 0.80–0.88 for motor across groups.

![Figure 1. Data sources, the three measurement layers, the tested links to NFL outcomes, and the applications.](../Output/Figures/f1_framework.png)

## 3. Methods

Associations are rank partial correlations (variables ranked, then residualized on ranked controls), with one-sided permutation p-values in the hypothesized direction and 95% bootstrap intervals (10,000 draws each).

- **H1, growth toward the ceiling.** DL rookies with at least 100 tracked plays in years 1 and 2; the rookie season is split into alternate games (halves A and B). Growth is year-2 burst minus half-B burst (z-scores), correlated with the ceiling controlling for half-A burst and log draft pick. Half A serves only as a control, so regression to the mean cannot create the association.
- **H2, ceiling → production.** Pass rushers with at least 30 career rush snaps: explosiveness vs empirical-Bayes pressure rate, controlling for log pick, weight, 40 time, 10-yard split and edge share; validated by leave-one-draft-class-out R².
- **H3, motor → role.** Bayesian lognormal model (brms) of next-season snaps per game on current snaps per game, rookie motor, ceiling, log pick and team TDI, with group-level motor slopes.
- **H4, technique gap → growth.** The H1 design, pooled over five groups, with the technique gap as predictor.
- **H5, environment.** Hierarchical Bayesian growth model of burst over expected by season half (992 player-halves, 283 players) with ceiling × time and TDI × time terms, measurement error and group-level ceiling slopes. A calibration check refits the model to 100 simulated panels with a known ceiling slope and records interval coverage.

For the 2026 holdout, models trained on 2023–2025 only predict each second- and third-year player's 2026 snap share and DL pressures per game, with 80% intervals. A reinforcement-learning ghost (proximal policy optimization in R torch, one engine-conditioned policy, three seeds) learns the 3-cone under the same physics as a check on the deterministic ghost.

## 4. Results

**Ceiling predicts production (H2).** Among 82 pass rushers, explosiveness predicts career pressure rate beyond draft pick, size and stopwatch times: partial r = +0.25 [+0.03, +0.45], p = 0.012. Leave-one-class-out R² rises from 0.019 to 0.075 when explosiveness enters. Part of the effect runs through in-game burst (indirect effect +0.0013 pressures per rush per SD [−0.0005, +0.0041]). With PFR pressures as the outcome the estimate stays positive but weakens (r = +0.14, p = 0.11).

![Figure 2. The ghost at the median DL engine on the median human 3-cone path; colour is ghost speed.](../Output/Figures/f2_ghost_course.png)

**The ghost separates engine from technique.** At the median DL engine the ghost runs the 3-cone in 6.68 s against a median official DL time of 7.36 s (Figure 2), and beats the official time for 96% of players. For a typical player, +5% in A0 saves 0.06 s, Lmax 0.05 s, Dmax 0.04 s and S0 0.02 s: the drill rewards acceleration and grip, not top speed. Among pass rushers the technique gap is nearly independent of explosiveness (rank r = −0.06, N = 33; Figure 3), so "big engine, unrefined" and "big engine, refined" are different prospects with different coaching needs.

![Figure 3. Explosiveness and technique gap for pass rushers; colour is career pressure rate.](../Output/Figures/f3_engine_technique.png)

**Rookies grow toward the ceiling (H1).** The ceiling predicts year-2 burst growth: r = +0.36 [+0.03, +0.64], p = 0.028, N = 31 (Figure 4). Within the rookie season (weeks 1–8 to 11–18, N = 46) the estimate is r = +0.35 [+0.11, +0.58], p = 0.008: the same size at two time scales on partly independent data. The context-adjusted version is weaker (r = +0.24, p = 0.087); dropping the two lowest-snap players strengthens the estimate (r = +0.43). The hierarchical model across groups points the same way, mainly through DL (Figure 5): the DL slope is +0.23 [+0.08, +0.39]; pooled slope +0.05 [−0.14, +0.24], P(> 0) = 0.74. In the calibration check the 95% intervals covered the true slope in 99 of 100 refits, so the model is conservative, not overconfident.

![Figure 4. Combine ceiling vs year-2 burst growth, both as partial ranks after rookie half-A burst and draft pick.](../Output/Figures/f4_h1_growth.png)

![Figure 5. Posterior ceiling × time slopes by position group, with 95% intervals.](../Output/Figures/f5_growth_posteriors.png)

**Technique and environment (H4, H5).** A larger technique gap predicts slower growth: r = −0.26 [−0.51, +0.03], p = 0.031, N = 53. Team environment shows no moderation (TDI × time −0.01 [−0.09, +0.06]); with about four cohort players per team the test has little power.

**Motor predicts role (H3).** Across 177 season-to-season transitions (125 players), one SD of rookie motor raises next-season snaps per game by about 10% (log effect +0.10 [−0.03, +0.22], P(> 0) = 0.95), holding current role, ceiling, draft pick and team fixed (Figure 6). Motor is available from a rookie's first games.

![Figure 6. Motor reliability by position group (left) and posterior of the rookie motor effect on next-season role (right).](../Output/Figures/f6_motor.png)

**2026 holdout.** Trained on 2023–2025 only, the role model ranks 2026 snap share for 241 second- and third-year players at ρ = 0.62 (p < 0.001) through week 14, with 76% of outcomes inside the 80% intervals (Figure 7). DL pressures per game reach ρ = 0.42 (N = 51, p = 0.001; 80% coverage 80%).

![Figure 7. Predicted vs observed 2026 snap share; predictions use 2023–2025 data only.](../Output/Figures/f8_holdout_2026.png)

**The RL ghost.** The learned policy completes all 20 test runs (random capacity vectors) but finishes 0.71 s faster than the deterministic ghost on average (5.95 s against 6.66 s), because the policy cuts inside the median human path within the waypoint tolerances. The deterministic ghost therefore stays the measurement; the RL ghost shows the same physics supports individualized path optimization.

## 5. From measures to a training plan *(Figure 8)*

The training simulator chains the pieces. For each pass rusher, a capacity gain is drawn from literature ranges for an 8–12-week block (resisted sprints and plyometrics for A0, eccentric deceleration work for Dmax, change-of-direction work for Lmax, maximum-velocity work for S0). The ghost converts the gain into 3-cone time; drill physics convert the A0 gain into explosiveness; the H2 mediation draws convert explosiveness into pressures. An effort block (+0.2 to +0.5 SD of motor) runs through the H3 posterior. Across 114 DL, the median power block saves 0.08 s on the 3-cone and adds +0.08 pressures per 100 rushes through the burst channel (+0.44 as a total-effect upper bound); the agility block saves the most drill time (0.10 s) but adds almost no pressures (+0.01), because production runs through burst; an effort block adds +3.4% next-season snaps. Each development card (Figure 8) shows percentiles, the capacities with the largest ghost payoff, and the recommended block with an 80% interval. Training effects come from published reviews, not this data: the simulator is decision support, not a causal estimate.

![Figure 8. Development card for one pass rusher: percentiles among DL, ghost payoff of each capacity, and the recommended block.](../Output/Figures/f7_development_card.png)

## 6. Weekly use

Every measure comes from tracking the league already collects. Week by week, a staff can follow (1) burst realization, the gap between a rookie's in-game burst and Combine ceiling (reliability 0.98 for DL); (2) motor by quarter and workload, as an early role signal; and (3) the card's levers for the next training block.

## 7. Limitations

The growth tests rest on 31 and 46 DL rookies, so intervals are wide and the context-adjusted H1 version is not significant. Draft position confounds everything downstream; the models control for draft pick and validate out of class and out of season, but observational data cannot establish a training effect, so the simulator's causal step comes from the training literature. Shuttle-course ghosts and the DL position-drill courses remain future work.

**Table 1. Summary of results (p: one-sided permutation; P: posterior probability).**

| Result | N | Estimate | Interval | p or P |
|---|---|---|---|---|
| H2 explosiveness → pressure rate | 82 | r = +0.25 | [+0.03, +0.45] | p = 0.012 |
| H2 out-of-class R², without → with explosiveness | 82 | 0.019 → 0.075 | | |
| H1 ceiling → year-2 burst growth | 31 | r = +0.36 | [+0.03, +0.64] | p = 0.028 |
| H1 within rookie season | 46 | r = +0.35 | [+0.11, +0.58] | p = 0.008 |
| H1 hierarchical, pooled ceiling × time | 992 halves | +0.05 | [−0.14, +0.24] | P = 0.74 |
| H4 technique gap → growth | 53 | r = −0.26 | [−0.51, +0.03] | p = 0.031 |
| H3 rookie motor → next-season role (log) | 177 | +0.10 | [−0.03, +0.22] | P = 0.95 |
| H5 TDI × time | 992 halves | −0.01 | [−0.09, +0.06] | P = 0.37 |
| 2026 holdout, snap share (weeks 1–14) | 241 | ρ = 0.62 | 80% coverage 76% | p < 0.001 |
| 2026 holdout, DL pressures per game | 51 | ρ = 0.42 | 80% coverage 80% | p = 0.001 |

## References

Alcaraz et al. (2018), *Sports Med*; Brown & Fletcher (2017), *Sports Med*; Bürkner (2017), *J Stat Softw*; Harper & Kiely (2018), *BMJ Open Sport Exerc Med*; Morin et al. (2021), *J Biomech*; Nygaard Falch et al. (2019), *Sports Med Open*; Petrakos et al. (2016), *Sports Med*; Samozino et al. (2016), *Scand J Med Sci Sports*; Schulman et al. (2017), arXiv:1707.06347; Slimani et al. (2016), *J Hum Kinet*.

*Data: NFL Big Data Bowl 2027; nflverse (CC-BY 4.0); CollegeFootballData. Code and replication: github.com/rakkshetsinghaal/BDB2027_Singhaal; companion Kaggle notebook attached.*
