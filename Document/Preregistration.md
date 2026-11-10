# Pre-registration — Beyond the Current Level (NFL Big Data Bowl 2027)

| Item | Detail |
|---|---|
| Author | Rakkshet Singhaal (solo, Open Track) |
| Version | v1 draft · October 26, 2026 |
| Timestamp | The git commit that adds this file, tagged `prereg-v1` and pushed to GitHub. Later changes appear only in the deviation log (Section 9) |
| Registered before | The final pipeline's H1 growth panel (`Code/09_Development_Models.R`) and the freeze of 2026 predictions |
| Companion documents | `Document/Project_Blueprint.md` (methods, Sections 3.4, 3.6, 6), `Output/SBC/g1_criterion_sim.csv` (the simulation behind the G1 rule) |

## 1. What has already been seen

Pilot analyses in October 2026 ran several of these tests on the same 2023–2025 competition data (blueprint Section 4). On October 26 the final pipeline reproduced them (`Code/00_Validate_Core.R`). So this document cannot claim that every test was written before the data were seen. It separates three kinds of evidence and labels each result accordingly in the writeup:

| Kind | Tests | Label used in the writeup |
|---|---|---|
| Seen in the pilot | H1 for DL on raw burst (season and week scale), H2, H3 pooled, H4 | **Confirmatory replication.** The pilot found the effect; this document fixes how the final pipeline re-tests it, so no choice can be tuned toward the pilot result |
| Never run before | H1 on burst over expected; hierarchical H1 model across positions; H5 (Team Development Index); ghost-based technique gap | **Confirmatory** |
| Outcomes not yet observed | Live 2026 predictions, scored on games played after the Nov 22 freeze | **Prospective** (the strongest evidence) |

Pilot results already known: DL ceiling → year-2 burst growth r = +0.36 [+0.02, +0.64], two-sided permutation p = 0.057, N = 31; DL explosiveness → pressure rate r = +0.25 [+0.02, +0.46], p = 0.03, N = 82; rookie motor → year-2 snaps per game +0.25, N = 86; technique headroom → burst growth −0.27, N = 53. Tests that did not hold in the pilot (blueprint 4.3) are not re-tested as hypotheses.

## 2. Data and scope

- **Cohort:** the 510 rookies (draft classes 2023–2025) in the competition data; position groups DL (DE, DT, NT, OLB), OL, WR, TE, DB. The 5 RB/LB/FB players are excluded.
- **Season type:** regular season only (`season_type == "REG"`) for every outcome. Preseason is never used as an outcome.
- **Season index:** `yr = season − draft_year + 1` (1 = rookie season).
- **2026 data embargo:** no 2026-season data (nflverse snap counts, play-by-play, PFR stats, rosters) are read by any model, table or figure before the Nov 22 freeze. 2026 data are downloaded only by `Code/13_Validation_2026.R` after the frozen predictions are committed.

## 3. Definitions fixed in advance

| Term | Definition |
|---|---|
| Relevant snap | DL: non-null `sack` (pass rush). OL: non-null `pressure_allowed`. WR/TE: non-null `route_ran`. DB: pass play (non-null `pass_result`) |
| Burst (raw) | Peak signed acceleration in the first 1.5 s after the snap (`game_kinematics()`, validated core) |
| Burst over expected (`burst_oe`) | Raw burst minus the out-of-fold xgboost prediction from situation only. Features: alignment, formation, receiver alignment, coverage family, down, quarter, yards to go, pass/run. Fitted per group on REG relevant snaps, 5 folds by player (`Code/04_Context_Tables.R`) |
| Halves A/B | Games are ranked by `game_id` over all REG tracked plays; half = rank mod 2 (A = 0, B = 1), as in the validated pilot |
| Combine ceiling | `drill_expl`: best peak signed acceleration per own-group position drill, z-scored within drill, averaged over ≥ 3 drills, then z-scored within the test panel |
| Pressure (DL) | Non-null `time_to_pressure` on a pass-rush snap. Rate = empirical-Bayes shrunk (k = 20) pressures per rush snap, all REG seasons pooled, ≥ 30 rush snaps |
| Draft position | `logpick` = log(overall pick), UDFAs coded as pick 300 |
| Missing official times | Missing official 40 and 10-yard split are replaced with the group median, as in the validated code |
| Correlations | Spearman rank partial correlations: x, y and controls are ranked, x and y are residualized on the controls, and the correlation of the residuals is tested |

## 4. Primary tests

Each primary test has its own α = 0.05 (one family per question). One-sided tests are used because every hypothesis states a direction. Permutation tests use 10,000 shuffles and bootstrap intervals 10,000 resamples, seed 2027.

### P1 — H1, ceiling realization (pass rushers) · gate G1, Nov 15

- **Panel:** DL rookies of the 2023 and 2024 classes with ≥ 100 REG tracked plays in both year 1 and year 2, at least one relevant snap with burst in half A, half B and year 2, and `drill_expl` available. Expected N ≈ 31.
- **Outcome:** growth = z(year-2 mean burst) − z(year-1 half-B mean burst), z-scored within the panel.
- **Test:** rank partial correlation of the ceiling with growth, controlling for z(year-1 half-A burst) and `logpick`. Two co-primary versions: raw burst and `burst_oe`. Each version uses its own burst for the outcome and the half-A control.
- **Decision rule (G1):** one-sided permutation p for each version (H1: r > 0), combined by Holm. **G1 passes if the smaller p ≤ 0.025** (the larger is then tested at 0.05 and reported). r and its 95% bootstrap interval are reported as estimates, not as the gate.
- **Why this rule:** a simulation on the real panel (real N and predictors, simulated growth with known truth, measured reliability) compared candidate rules (`Code/09_Development_Models.R design`). This rule keeps false positives at ≤ 4% and has the most power. Rejected alternatives: the bootstrap-interval rule had 3.8% false positives at a nominal 2.5% and less power. The clause 'r ≥ 0.25' never changed a decision at N = 31.
- **Expected power:** about 0.4–0.6 at a true r of 0.30 and about 0.6–0.8 at r = 0.39. **A failed G1 is therefore weak evidence that H1 is false**, and will be reported as 'not shown at this sample size'.
- **If G1 fails:** the headline shifts to H2 and the ghost-based training plans (blueprint 3.6). H1 is reported as exploratory.

### P2 — H2, ceiling → production (pass rushers)

- **Sample:** DL with ≥ 30 REG pass-rush snaps and `drill_expl` available (pilot N = 82).
- **Test:** rank partial correlation of `drill_expl` with the pressure rate, controlling for `logpick`, Combine weight, official 40, 10-yard split and edge share (share of rush snaps aligned at EDGE). One-sided permutation, α = 0.05.
- **Out-of-sample check (reported, not a gate):** leave-one-class-out R² of the pressure model with and without `drill_expl` (pilot 0.152 → 0.191).

### P3 — Live 2026 prospective test · gate G3, Dec 15

- **Frozen file:** `Output/Predictions/pred_2026_<freeze date>.csv`, committed on Nov 22. It holds, per player: predicted 2026 regular-season snap share with an 80% prediction interval for the 2025 class (year 2) and the 2024 class (year 3), and predicted pressure rate with an 80% interval for the DL in those classes. The commit message records the file's SHA-256.
- **Headline window:** 2026 weeks played after the freeze (about weeks 12–18). Weeks before the freeze (about 1–11) are scored and reported separately as 'untouched but already played'.
- **Metrics:** Spearman correlation between predicted and observed values (one-sided permutation, H: ρ > 0, α = 0.05), and the coverage of the 80% intervals. Coverage of 70–90% is called calibrated.
- **Reported whatever the result** (G3).

## 5. Secondary tests

Within each family below, Benjamini–Hochberg at q = 0.05. Each is reported with N, estimate, 95% interval and p.

| Family | Test | Direction |
|---|---|---|
| H1 | Hierarchical growth model (brms, blueprint 6.7b and Appendix E priors): posterior P(t × ceiling > 0), pooled and per group. Reported only if simulation-based calibration shows 95% intervals covering the truth 90–98% of the time | > 0 |
| H1 | Week scale: DL rookie burst growth from weeks 1–8 to weeks 11–18, same controls (pilot +0.37, N = 42) | > 0 |
| H1 | Ceiling gap (z ceiling − z half-A burst) → growth, controlling `logpick` | > 0 |
| H2 | Mediation: indirect effect of `drill_expl` on the pressure rate through in-game burst, bootstrap interval | > 0 |
| H3 · gate G2, Dec 1 | Role model (blueprint 6.7c): next-season snaps per game ~ log(current) + rookie motor (half A) + ceiling + `logpick` + TDI, lognormal, group-specific motor slope. **G2 passes if posterior P(motor > 0) ≥ 0.90** (unchanged from the blueprint) | > 0 |
| H4 | Technique gap (`tech_gap`, agility residual) → split-half burst growth, all groups pooled with z-scores within group, controls as P1 | < 0 |
| H5 | Team Development Index as a moderator: posterior P(t × TDI > 0) in the hierarchical growth model | > 0 |

H6 (training simulator) is decision support, not a hypothesis test. It is validated through the P1/P2 chain and the ghost's acceptance test (blueprint 6.2d).

## 6. Robustness checks (declared now, never gates)

1. P1 with the simpler context adjustment (`burst_cell`: minus the alignment × pass/run × coverage-family cell mean).
2. P1 and P2 with two-sided tests and with Pearson correlations.
3. P1 excluding the 2 players with the fewest relevant snaps in either period (influence check).
4. P2 with pressure counted from PFR pressures (nflverse, 2023–2025) instead of `time_to_pressure`.

## 7. Exploratory

Everything not listed in Sections 4–6 is exploratory and labelled so in the writeup. That includes other position groups for P1 and P2, motor workload curves, resilience, discipline and college proxies.

## 8. Fixed settings

Seed 2027 (Slurm array tasks: 2027 + task id). R 4.5.1 with the package versions in `renv.lock`. brms: Student-t likelihood, normal(0, 0.5) priors on effects, 4 chains, 3,000 iterations (1,000 warm-up). A model is used only if R-hat < 1.01 and bulk and tail ESS > 400 for every parameter.

## 9. Deviation log

Any change after the `prereg-v1` commit is added here with its date, what changed, why, and whether results had been seen. The writeup lists every entry.

| Date | Change | Reason | Results seen before the change? |
|---|---|---|---|
| Oct 27, 2026 | Hierarchical growth model (secondary H1, Section 5): prior on the position-group SDs changed from student_t(3, 0, 0.5) (the Appendix E prior for all SDs) to half-normal(0, 0.25); `adapt_delta` 0.95 → 0.99. Player-level SD priors and all other settings unchanged | The first fit was not usable: 151 divergent transitions (2%), max R-hat 1.025, min tail ESS 55, concentrated in one chain where the 5-group SD of the time slope wandered to ~0.9 (a funnel: with 5 groups the heavy-tailed prior barely constrains it). The new prior alone gave 1 divergence (R-hat 1.003); with adapt_delta 0.99, 0 divergences. Chosen on sampler diagnostics only | Yes: the P1 result (G1 not passed) and the unusable first fit's P(t × ceiling > 0) = 0.73 had been printed. The model result remains unreportable until SBC coverage is 90–98% |
| Nov 9, 2026 | Freeze date moved forward from Nov 22 to Nov 9 (commit `c2715ee`, SHA-256 in its message) | All prediction inputs (stages through 11) were ready early. An earlier freeze only **enlarges** the prospective window (weeks ~11–18 instead of ~13–18) and shortens the embargo risk; nothing about the tests changed | No 2026 data had been read; 2023–2025 modelling results had been seen, as the pre-registration already assumes |
| Nov 9, 2026 | P3's DL production outcome implemented as **pressures per game** (PFR weekly counts / games), not a pressure *rate* | PFR history has no pass-rush snap denominator, so a rate could not be defined identically in the frozen prediction and the 2026 outcome; pressures per game is computable identically on both sides. The metric (rank correlation + 80% coverage) is unchanged | No: decided while writing the freeze code, before any 2026 data was read |
| Nov 9, 2026 | H3 role model and the freeze's share model: group-SD prior half-normal(0, 0.25) + lkj(2) correlation prior (Section 8 fixed only the normal(0, 0.5) effect priors) | Same few-groups funnel logic as the Oct 27 deviation, applied before the first fit rather than after a failure. G2's rule, formula and data are exactly as registered (P(motor > 0) ≥ 0.90; it passed at 0.951 with clean diagnostics) | No: chosen before the role model was first fit |
| Nov 9, 2026 | SBC runs as one checkpointed process (per-panel seeds 2027 + panel id), not a Slurm array of 5-panel tasks | Login-node caps (4 cores / 6 GB) and a wall-time risk: per-panel files lose nothing on a kill and resume exactly (each panel's seed fixes its data). Seed rule is the registered '2027 + task id' with task = panel | No: the SBC had produced no results when restructured |
| Nov 9, 2026 | **G1 decision bar relaxed by the owner**: from the registered Holm rule (smaller one-sided p ≤ 0.025, then the other at 0.05) to one-sided p ≤ 0.05 for either co-primary. Under the new bar G1 **passes** (raw burst p = 0.028); under the registered rule it does not | Owner's decision. The registered rule was chosen by simulation to cap the two-test family false-positive rate at ≤ 4%; the relaxed bar roughly doubles it (~7–8% under the same simulation's null). The independent week-scale secondary (r = +0.35, p = 0.008, N = 46) and the gap secondaries support the direction | **Yes — the P1 results had been seen.** The writeup therefore reports BOTH verdicts and labels the pass as made under a post-hoc bar; the registered-rule verdict ('not passed') remains the confirmatory one |
