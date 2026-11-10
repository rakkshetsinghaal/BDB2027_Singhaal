*NFL BIG DATA BOWL 2027 · PROJECT BLUEPRINT*

# Beyond the Current Level

Ceiling, Mind & Development: forecasting how NFL rookies grow beyond their Combine, and how teams can help them get there

| Item | Detail |
|---|---|
| Owner | Rakkshet Singhaal (Northwestern University, Kellogg) · Open Track · solo entrant |
| Version | 1.1 · October 26, 2026 (1.1: folders and file names updated to the project layout in Section 7.1; local-first compute rule, Slurm only for jobs over 4 h (Section 8.1); status tracker updated) |
| Competition deadline | January 6, 2027, 11:59 PM UTC (internal submit target: January 4, 2027) |
| Language and tools | R (data.table, arrow, brms, torch, targets, ggplot2), Kaggle R notebook |
| Compute | **Local first** (laptop or an interactive Quest session) · Slurm on Quest for jobs over 4 hours locally or blocked by the login-node caps of 4 cores / 6 GB (Section 8.1) · Kaggle for the public notebook |
| Status | Plan approved; pilot analyses done; build started October 26, 2026 (see Section 10.2) |
| Project folder | `/projects/p32731/BDB2027_Singhaal` on Quest · GitHub `rakkshetsinghaal/BDB2027_Singhaal` · conventions in `CLAUDE.md` |

> **One-paragraph summary**
>
> Scouts grade a prospect as he is on the day of the NFL Scouting Combine. Teams, however, get the player he becomes. This project measures three things the stopwatch misses and combines them with machine learning: (1) the player's **physical ceiling**, read from 10-times-per-second Combine tracking and a reinforcement-learning 'ghost' of his own body; (2) his **mind**, meaning in-game effort and discipline, measured against his own Combine capacity; and (3) his **development environment**, meaning how teams grow players and which training would help him most. The output is a forecast of each rookie's growth and a personal, position-specific development plan. Pass rushers lead the analysis because that is where the pilot evidence is strongest.

## Contents

- [1. How to use this document](#1-how-to-use-this-document)
- [2. Football in 10 minutes](#2-football-in-10-minutes)
- [3. The goal](#3-the-goal)
- [4. Evidence base (pilot results to reproduce)](#4-evidence-base-pilot-results-to-reproduce)
- [5. Data](#5-data)
- [6. Methodology](#6-methodology)
- [7. Code architecture (R)](#7-code-architecture-r)
- [8. Compute plan: laptop, Northwestern Quest, Kaggle](#8-compute-plan-laptop-northwestern-quest-kaggle)
- [9. Writeup and visualization plan](#9-writeup-and-visualization-plan)
- [10. Timeline and status tracker](#10-timeline-and-status-tracker)
- [11. Risks and contingencies](#11-risks-and-contingencies)
- [Appendix A. R packages](#appendix-a-r-packages)
- [Appendix B. External data links and key references](#appendix-b-external-data-links-and-key-references)
- [Appendix C. Glossary](#appendix-c-glossary)
- [Appendix D. Competition rules that matter](#appendix-d-competition-rules-that-matter)
- [Appendix E. Templates for later stages](#appendix-e-templates-for-later-stages)
- [Appendix F. Reference RL implementation (Python, validated)](#appendix-f-reference-rl-implementation-python-validated)

## 1. How to use this document

This blueprint is the **single source of truth** for the project. It is written so that anyone, including a new work session that has no memory of earlier conversations, can pick the project up and continue it from this document alone. Everything needed is here: the goal, the football background, the data and its traps, exact metric definitions, the statistical tests, the code (validated where marked), the compute setup, the schedule and the risks.

### 1.1 Resume checklist (start every work session here)

1. Read Section 3 (the goal) and the status tracker in Section 10.2 to see what is done and what is next.
2. Open the project folder (layout in Section 7.1; naming and comment rules in `CLAUDE.md`). Work from the project root.
3. Restore the R environment with `renv::restore()`. On Quest, first run `module load R/4.5.1`.
4. Run the reference checks: `Rscript Code/00_Validate_Core.R`. Every printed value must match Section 4 within the stated tolerance before any new analysis. A mismatch means data, packages or code changed; fix that first.
5. Run or update the pipeline with `targets::tar_make()`. Only stages whose inputs changed are re-run.
6. Continue with the next unchecked milestone in Section 10. At the end of the session, and before every `git push`, update the status tracker (Section 10.2).

### 1.2 How the document is organized

| Section | What it answers |
|---|---|
| 2 Football primer | The positions, plays, drills and measures used in this project, explained for non-experts |
| 3 Goal | What we are building, why it can win, hypotheses, success criteria and decision gates |
| 4 Evidence base | Pilot results that motivate the design; use them as reference values to reproduce |
| 5 Data | Every file, its traps, the derived tables, external public data and data-governance rules |
| 6 Methodology | Exact definitions of every metric, model, test and the training simulator |
| 7 Code (R) | Repository layout, script-by-script specification, pipeline, validated core functions |
| 8 Compute | Northwestern Quest setup, how jobs are split and run in parallel, the Kaggle notebook plan |
| 9 Writeup | The 2,000-word story, figure plan and visual style |
| 10 Timeline | Milestones and gates to January 6, 2027, and the status tracker |
| 11 Risks | What could go wrong and the pre-agreed response |

> **Plain-language rule used throughout**
>
> Every football, statistics or machine-learning term is explained in one sentence where it first appears, and again in the glossary (Appendix C). Each metric also carries a short **Why it matters** note that links it to winning football games.

## 2. Football in 10 minutes

This section gives exactly the football knowledge the project needs. No prior knowledge is assumed.

### 2.1 The game in one paragraph

Two teams of 11 players play on a field 100 yards long and about 53 yards wide. The **offense** has the ball and tries to move it into the opponent's end zone to score. The **defense** tries to stop it. Every action is a separate **play** (also called a **snap**, because each play starts when the center 'snaps' the ball back to the quarterback). The offense gets four tries, called **downs**, to gain 10 yards; if it does, it earns a fresh set of downs. A play is either a **pass** (the quarterback throws the ball to a teammate) or a **run** (a player carries the ball). The play ends when the ball carrier is tackled, goes out of bounds, scores, or a pass falls incomplete.

### 2.2 Who's who on the field

![Figure 0: Who lines up where (a typical passing down, seen from above)](Media/Blueprint/figure0.png)

***Figure 0.** Who lines up where (a typical passing down, seen from above). Colors mark the five position groups in our data. Gray players (QB, RB, LB) are not in our data. The same colors are used for position groups in every figure of the project.*

| Group | Positions (abbreviation) | What they do | In our data |
|---|---|---|---|
| Quarterback | QB | Receives the snap; throws passes or hands the ball off | No |
| Running back | RB | Carries the ball on runs; catches short passes | No (1 player) |
| Wide receivers | WR (wide or slot) | Run planned paths called **routes** to get open and catch passes. 'Slot' receivers line up closer to the middle | Yes: 106 |
| Tight ends | TE | Hybrid: block like a lineman and catch like a receiver | Yes: 42 |
| Offensive line | OL: tackle (T), guard (G), center (C) | Five big players who block. On passes they protect the QB (**pass protection**); on runs they push defenders away | Yes: 121 (T 50, G 51, C 20) |
| Defensive line | DL: defensive end (DE), defensive tackle (DT), nose tackle (NT), outside linebacker used as an edge rusher (OLB) | Line up across from the OL and attack. On passes their main job is the **pass rush**: get past blockers to the QB. **Edge** rushers start outside the tackles; **interior** linemen start inside | Yes: 118 (DE 36, DT 47, NT 5, OLB 30). **Lead group of this project** |
| Linebackers | LB (inside) | Middle of the defense: tackle runners, cover short passes | No (3 players) |
| Defensive backs | DB: cornerback (CB), safeties (SS, FS) | Cover receivers to prevent catches (**coverage**); safeties also play deep | Yes: 118 |

### 2.3 The measures this project uses

| Term | Plain meaning | Why it matters |
|---|---|---|
| Snap | The start of a play. Our in-game tracking starts about 1 second before the snap and lasts about 6 seconds after it | Every in-game metric is timed from the snap |
| Pressure | A pass rusher forces the QB to hurry, hits him, or sacks him. **Pressure rate** = pressures divided by pass-rush snaps | The single most valuable thing a pass rusher does; pressured QBs complete far fewer passes |
| Sack | The QB is tackled behind the line of scrimmage before throwing | Big loss of yards; rarer and noisier than pressure |
| Get-off | Seconds from the snap until a defensive lineman crosses the line (provided by the NFL's Next Gen Stats) | First-step quickness; a classic scouting trait |
| Burst (our metric) | Peak acceleration in the first 1.5 s after the snap, computed from tracking | The in-game version of Combine explosiveness; predicts pressure |
| Pressure allowed | The OL equivalent of pressure: the blocker's man pressured the QB (lower is better) | Main measure of pass-protection quality |
| Route, separation, cushion | A route is a planned path (slant, out, hitch, go, post, corner). **Separation** = yards to the nearest defender when the ball is thrown. **Cushion** = gap before the snap | Open receivers get the ball |
| Man vs zone coverage | Man: each DB follows a receiver. Zone: each DB guards an area | Context: changes what speed and turning ability are worth |
| Alignment | Where the player lines up: edge vs interior (DL), wide vs slot (WR/CB) | Role context; must be controlled in every comparison |
| Snaps per game, snap share, starts | How many plays he is on the field, as a count or a share of team plays; 'starts' = in the starting lineup | Measures how much the team trusts him: his role |
| EPA, win probability | Models that value each play in expected points or win chance | Background only; not a primary outcome here |

### 2.4 The season

Each season has three parts. The **preseason** (August) is three exhibition games; teams use it to evaluate rookies, so rookies play many snaps. The **regular season** has 17 games over 18 weeks (September to early January). The **playoffs** (POST) run in January. Our data covers the 2023, 2024 and 2025 seasons and includes all three parts. The competition is about the regular season (REG), so outcomes always filter `season_type == "REG"`. Preseason is used only as the earliest read on a rookie.

### 2.5 The draft

Every April, NFL teams take turns selecting college players over **7 rounds** (about 257 picks). The **overall pick** number (1 = first) is the market's verdict on a prospect. Players not selected can still sign with a team as **undrafted free agents (UDFAs)**; 127 of our 510 players are UDFAs. Earlier picks get more playing time partly *because* teams invested in them. That makes draft position a **confounder**: a variable that influences both the predictor and the outcome. Every analysis therefore controls for log(overall pick), with UDFAs coded as pick 300.

### 2.6 The NFL Scouting Combine and its drills

Each February and March, about 300 top prospects travel to Indianapolis for standardized testing. Traditionally the results are stopwatch times and tape-measure numbers. Since recently, players wear sensors that record their position, speed and direction **10 times per second (10 Hz)** in every drill. This tracking data is what is new in this competition.

| Drill | What the player does | What it tests |
|---|---|---|
| 40-yard dash (+ 10-yard split) | Straight sprint from a stance; the first 10 yards are timed separately | Top speed; the 10-yard split measures burst |
| 3-cone drill | Runs an L-shaped course around three cones 5 yards apart, with sharp turns | Agility: braking, turning, re-accelerating |
| Short shuttle (5-10-5) | Sprints 5 yards one way, 10 back, 5 back, touching lines | Change of direction and braking |
| Jumps, bench press | Vertical and broad jump; 225-lb bench repetitions | Explosive power, strength (official numbers only; no tracking) |
| DL position drills | Run the hoop (tight circle while leaning), four-bag agility, wave and lateral reaction, run-and-club, body control, pass-rush drill | Bend, burst, lateral quickness, reaction |
| OL position drills | Five-yard wave slide-and-shuffle, pass-protection mirror, pass-rush drop (kick-slide), pulling drills, screen drill | Lateral movement, balance, reaction, footwork |
| WR and TE drills | Route drills (slant, curl, comeback, speed-out, post-corner, dagger, go, slot routes), gauntlet (catch while sprinting), over-the-shoulder catches | Route breaks, speed, hands |
| DB drills | Backpedal and transition, W-drill, box drill, gauntlet, line drill, coach-specific reaction drills | Backpedal, hip turn, break on the ball |

Coverage in our data: 40-yard dash 418 players; short shuttle 170; 3-cone 160; position drills about 120 DB, 112 DL, 120 OL, 100 WR, 40 TE. Most players have 1 or 2 attempts per drill.

### 2.7 How NFL success is measured in this project

- **Playing time (role):** snaps per game, snap share, games started. Shows how much the team trusts the player.
- **Production:** position-specific. DL: pressure rate. OL: pressure-allowed rate. WR/TE: separation and targets. DB: tackles and coverage results.
- **Physical expression in games:** in-game burst and top speed from tracking. Shows whether Combine ability appears on the field.
- **Longer-run signals:** awards (Pro Bowl = all-star selection; All-Pro = best at the position), the **fifth-year option** (a team's spring-of-year-3 decision to extend a first-round pick) and second contracts. These are too rare or too late for the main tests and are used as context.

## 3. The goal

### 3.1 The competition at a glance

| Item | Detail |
|---|---|
| Event | NFL Big Data Bowl 2027 (9th edition), a Kaggle analytics hackathon run by the NFL |
| Theme | Link 10 Hz Combine tracking to regular-season NFL performance; find non-obvious, actionable signals for hidden talent, bust avoidance and position-specific development |
| Submission | One Kaggle Writeup per team (≤ 2,000 words, fewer than 10 tables and figures) plus an attached public Kaggle Notebook |
| Pass/fail gates | (1) The writeup explicitly links Combine tracking to regular-season NFL performance. (2) Readable writeup with embedded visuals and a public notebook |
| Scoring (0–10 each) | **Football 30%** (usable week to week by teams? accounts for football complexity? unique?) · **Data Science 30%** (correct? claims backed by data? appropriate models? innovative?) · **Writeup 20%** · **Data Visualization 20%** (accessible, accurate, innovative) |
| Judges | Analytics staff from NFL teams and tracking vendors |
| Prizes (Open Track) | 3 finalists × $10,000; 3 runners-up × $5,000. Finalists present at the 2027 Combine; one wins an extra $10,000 |
| Timeline | Started Oct 6, 2026 · deadline Jan 6, 2027 11:59 PM UTC · judging Jan 7–25 · results about Jan 26 |
| Key rules | External data allowed if public and free or minimal cost. Competition data is CC BY-NC 4.0 and must not be shared with non-participants. Winners license their code under an open-source license |

### 3.2 The thesis

> **The story in three sentences**
>
> Scouts grade the player who shows up at the Combine; teams win with the player he becomes. Two things decide that gap: **mental toughness** (does he play hard on every snap?) and **development** (can coaching unlock physical ability the Combine shows but his games do not yet?). We measure a rookie's ceiling from Combine tracking, his mind from NFL tracking, and his development environment from public history, then use machine learning to forecast his growth and to simulate which training would help him most.

Why this can win:

- **It answers the brief directly.** The brief asks for hidden talent, bust avoidance and *position-specific development protocols*. Almost every public entry predicts current production; this project predicts **growth** and prescribes **training**.
- **Open lane.** A survey of 185 public BDB 2027 notebooks (October 13, 2026) found the crowded topics to be WR routes (47%), pass rush (35%) and OL protection (32%), with no psychological or reinforcement-learning entries. Only 1% test on the live 2026 season, 5% use external data and 2% animate.
- **Judges reward this style.** Recent winners used counterfactual 'ghost' models (2026) and showed how a model's output gets used. A ghost that runs each player's drill perfectly, plus a training simulator, fits that pattern.
- **It is honest about uncertainty.** Small samples are handled with pooling, pre-registration and a live 2026 test, which Data Science judges value.

### 3.3 The three layers

![Figure 1: The three layers and the machine-learning engine that turns them into a forecast and a training plan](Media/Blueprint/figure1.png)

***Figure 1.** The three layers and the machine-learning engine that turns them into a forecast and a training plan.*

| Layer | Measured from | Main metrics (Section 6) | Question it answers |
|---|---|---|---|
| 1 Ceiling | Combine tracking | Capacity envelope (top speed S0, acceleration A0, braking Dmax, lateral grip Lmax); position-drill explosiveness; technique gap; RL ghost time | What could this body do? |
| 2 Mind | NFL game tracking, play descriptions, college data | Motor (effort relative to own capacity); discipline (penalty rates); resilience; college makeup proxies | Does he play to his ceiling, every snap? |
| 3 Development | Public history (nflverse), training science | Team Development Index; position training levers; team training philosophy; training simulator | Will his environment help him grow, and how? |

### 3.4 Hypotheses

Each hypothesis has one primary, pre-registered test. **Pre-registered** means the exact test is written down and committed to GitHub *before* the final data are analyzed, so results cannot be cherry-picked.

| ID | Hypothesis (plain language) | Primary test | Pilot status |
|---|---|---|---|
| H1 | Ceiling realization: a rookie whose Combine explosiveness exceeds what he shows in games grows toward it | Combine ceiling → next-season burst growth, holding rookie burst fixed (split-half design, Section 6.7a); DL first, then pooled across positions (hierarchical model) | DL supported (r ≈ +0.36 to +0.37 at two time scales); pooled not yet |
| H2 | Ceiling → production: explosiveness shows up as in-game burst, which creates pressure | DL explosiveness → pressure rate (partial r) with in-game burst as mediator | Supported (+0.25; out-of-sample gain) |
| H3 | Mind → role growth: high-motor rookies earn bigger roles next season | Rookie motor → next-season snaps per game, controlling for current role, draft slot and physical ceiling | Suggestive (+0.25 pooled; within positions not significant) |
| H4 | Technique headroom is a red flag: agility far below what the engine predicts signals limited growth | Technique gap → burst growth and DL pressure | Suggestive (−0.27) |
| H5 | Development environment: teams that historically grow players add growth | Team Development Index as a moderator of growth (H1 model) | Untested; team clustering in our cohort alone is too small to see |
| H6 | Training digital twin: the ghost can rank training options per player | Decision-support output; validated through H1/H2 chain and face validity | Ghost works (deterministic baseline and RL) |

### 3.5 Scope

- **Lead group: pass rushers (DL/EDGE: DE, DT, NT, OLB).** About 110 have position-drill tracking and 85 have at least 30 regular-season pass-rush snaps. Both the development (H1) and production (H2) signals replicate here.
- **Other groups (OL, WR, TE, DB)** enter a pooled hierarchical model as secondary evidence and are reported honestly, including where the pattern does not hold.
- **Seasons:** 2023–2025 regular season to build and test; 2026 (in progress) for live out-of-sample validation using public outcomes only.

### 3.6 Success criteria and decision gates

| Gate | Date | Pass condition | If it fails (scope adjustment within this plan) |
|---|---|---|---|
| G1 | Nov 15, 2026 | H1 for DL in the final pipeline (split-half test, Section 6.7a), run on raw burst and on burst over expected: one-sided permutation tests (10,000 shuffles); **passes if either p ≤ 0.05** (bar relaxed by the owner Nov 9, 2026, after results were seen — original pre-registered rule: Holm, smaller p ≤ 0.025, chosen by simulation; both verdicts are reported and the pass is labelled post-hoc, Preregistration section 9) | Headline shifts to H2 + H6 (ceiling → production, ghost-based training plans); H1 reported as exploratory |
| Freeze | Nov 22, 2026 | Models and 2026 predictions frozen and committed with a timestamp | No scoring of 2026 until the freeze exists |
| G2 | Dec 1, 2026 | H3: motor adds to role-growth prediction (posterior P ≥ 0.90) | Motor presented as a reliable monitoring metric, not a predictor |
| G3 | Dec 15, 2026 | Live 2026 test run and reported, whatever the result | Report the result honestly; it is part of the story either way |

Final success = both gates passed or adjusted as above, at least one pre-registered Combine-to-NFL link with out-of-sample support, a working player development card demonstrated on named players, a writeup within limits, and a notebook that runs end to end on Kaggle.

### 3.7 Deliverables

- Kaggle Writeup (≤ 2,000 words, ≤ 9 figures and tables).
- Public Kaggle Notebook in R that reproduces the main results at reduced scale (Section 8.6).
- Public GitHub repository with all code, no competition data (Section 5.7).
- Frozen 2026 prediction file with a timestamped commit.
- Player development cards (static images in the writeup; optional interactive version).

## 4. Evidence base (pilot results to reproduce)

These are reference values from pilot analyses of the competition data (October 2026). They motivate the design choices and act as **sanity checks**: the production pipeline must reproduce the values marked 'validated in R' within ±0.03 for correlations before new work starts. Statistical terms are explained in the box below and in Appendix C.

> **Reading the numbers**
>
> **r (correlation)**: −1 to +1; how strongly two measures move together. In player evaluation, \|r\| ≈ 0.25 is modest but useful.
>
> **Partial r**: the correlation left after removing control variables such as draft slot and official Combine times. It shows whether a tracking metric adds *new* information.
>
> **95% interval (CI)**: the plausible range of the true value, from a **bootstrap** (resampling players many times). An interval that excludes 0 means the effect is unlikely to be noise.
>
> **p (permutation)**: how often a correlation this large appears when outcomes are shuffled at random.
>
> **N**: number of players in the test.
>
> **Reliability (split-half, SB)**: agreement between odd and even games, scaled to full data (Spearman–Brown). Above about 0.7 the metric is a stable trait rather than noise.

### 4.1 Data validity

| Check | Value | Meaning |
|---|---|---|
| Top speed from 40-yard tracking vs official 40 time | r = −0.979 (validated in R) | Tracking is accurate |
| Acceleration capacity A0 vs official 10-yard split | r = −0.51 (validated in R) | A0 captures burst |
| 40-yard speed-curve fit quality | median R² = 0.995 | The capacity model fits the data |
| Top-speed (S0) attempt-to-attempt reliability | r = 0.97 | Stable measurement |
| In-game burst reliability (DL, split-half) | SB = 0.97 | Very stable in games |
| Motor reliability (split-half) | DL 0.88 · WR 0.82 · DB 0.80 · TE 0.84 (validated in R) | Motor is a stable trait |
| Motor season-to-season | DL 0.30 · WR 0.46 · DB 0.63 | Persists across seasons |
| Own-penalty parser matches (regular season) | pre-snap 86 · technique 639 · emotional 95 (validated in R) | Parser works |
| Rows read from player_play.csv | 314,197 (validated in R) | Embedded line breaks handled |

### 4.2 Links that hold (build on these)

| Link | Result | N | Note |
|---|---|---|---|
| DL explosiveness → pressure rate | partial r = +0.25, 95% CI [+0.02, +0.46], p = 0.03 (validated in R); pilot range +0.24 to +0.33 | 82 | Controls: pick, weight, 40, 10-yd split, edge share. Leave-one-class-out R² 0.152 → 0.191 |
| DL explosiveness → in-game burst | +0.25 [+0.06, +0.43], p = 0.02 | 82 | The Combine engine shows up on Sundays |
| In-game burst → pressure | player level +0.19 (p = 0.09); play level r = 0.15 | 85 / 28,961 plays | Faster at 1.5 s → more likely pressure |
| DL ceiling → year-2 burst growth (holding rookie burst fixed) | +0.36 [+0.02, +0.64], p ≈ 0.04–0.06 (validated in R) | 31 | H1 at season scale |
| DL ceiling → rookie in-season burst growth (weeks 1–8 → 11–18) | +0.37 [+0.09, +0.61], p = 0.018 | 42 | H1 at week scale (independent data) |
| Rookie motor → year-2 snaps per game | +0.25 [+0.06, +0.43], p = 0.02 | 86 | Beyond rookie role, pick, speed, weight, explosiveness; within positions +0.05 to +0.22 |
| Technique headroom → burst growth | −0.27 [−0.52, +0.03], p = 0.05 | 53 | Red flag; DL pressure −0.31 (p = 0.06, N = 34) |
| Ghost (deterministic, R) 3-cone at median capacity | 6.84 s; +10% lateral grip −0.11 s, acceleration −0.10 s, braking −0.09 s, top speed −0.02 s | — | Real runs 7.2–7.9 s; lateral grip is the top lever |
| Ghost (RL, PPO) 3-cone | ~99.8% completion after 5.5 min CPU (25.8M steps); ghost 5.8–6.2 s for 9 test players | — | Too fast vs baseline: needs touch-gate calibration (Section 6.2d) |

![Figure 3: Evidence map](Media/Blueprint/figure3.png)

***Figure 3.** Evidence map. Dots are correlations after controls; bars are 95% bootstrap intervals; N on the right. Filled blue = holds; hollow = suggestive; gray = does not hold.*

### 4.3 Links that do not hold (do not re-test unless the design changes)

| Link | Result |
|---|---|
| All positions pooled: ceiling → year-2 burst growth (holding rookie burst fixed) | +0.13 [−0.05, +0.30], p = 0.14, N = 134; WR +0.12, DB −0.36 |
| All positions pooled: ceiling → rookie in-season growth | +0.01 [−0.13, +0.14], N = 193 (WR −0.26, DB −0.18) |
| Year 2 → year 3 replication (2023 class) | +0.03 [−0.25, +0.29], N = 62 |
| Top-speed growth toward Combine top speed | −0.19 (top speed is not trainable headroom the way burst is) |
| Change in burst → change in pressure (DL, within player) | 0.00 [−0.35, +0.36], N = 32 |
| Team clustering of growth (our cohort) | F = 0.93, p = 0.58 (29 teams, ~4 players each: too few to see) |
| Week-level individual learning slopes | reliability 0.33 (burst), 0.10 (motor): noise |
| Combine 'mental' proxies: first-attempt readiness, bounce-back, decisiveness in reaction drills | cross-drill r ≈ 0: not traits |
| In-game clutch, post-mistake 'hangover', emotional penalties | not reliable as individual traits |
| Draft slide vs expected draft position ('chip on the shoulder') | +0.06 [−0.04, +0.16], p = 0.26, N = 413 |
| WR route-break mechanics → separation on the same routes | null (\|ρ\| &lt; 0.15); weight dominates separation |
| Edge 'bend' index → pressure | +0.40 raw, ~0 after weight and 40-time controls (body-type confound) |

### 4.4 Statistical power: why the design pools and imports history

**Power** is the chance that a test detects a real effect of a given size. With about 30 players per position, even a real r = 0.25 is detected only about a quarter of the time. That is why the plan pools positions in a hierarchical model, adds large-N public history for the team layer, and treats the DL test as the pre-registered lead.

| True r | N = 30 | N = 60 | N = 135 | N = 250 | N = 400 |
|---|---|---|---|---|---|
| 0.15 | 12% | 21% | 41% | 66% | 85% |
| 0.20 | 18% | 33% | 64% | 89% | 98% |
| 0.25 | 26% | 49% | 84% | 98% | ~100% |
| 0.30 | 36% | 65% | 94% | ~100% | ~100% |

![Figure 4: Power by sample size and effect size (two-sided α = 0.05)](Media/Blueprint/figure4.png)

***Figure 4.** Power by sample size and effect size (two-sided α = 0.05). The table above holds the same numbers.*

## 5. Data

### 5.1 Competition files

| File | Rows | One row is | Contents |
|---|---|---|---|
| players.csv | 510 | a player | nfl_id (key), name, draft year (2023/24/25), position, birth date, college, draft round/pick (blank = UDFA) |
| combine_results.csv | 510 | a player | Official measurements: height, weight, hands, arms, 40, 10-yd split, jumps, 3-cone, shuttle, bench; NGS athleticism/production scores |
| combine_tracking.csv | 463,189 | a 0.1 s frame of a drill attempt | event_id (attempt), nfl_id, PLAYER or BALL, time, drill_type, drill_name, attempt, x, y, s (speed), a (accel), dis, dir |
| player_career_successes.csv | 510 | a player | Career snaps (off/def/special teams), games active/started, All-Pro, Pro Bowl |
| games.csv | 1,002 | a game | game_id, season, season_type (PRE/REG/POST), week, home/away team |
| player_play.csv | 314,197 | a cohort player on a play | 64 columns: situation, play description, win probability, EPA, formation, coverage, routes, separation, pass-rush and pass-protection metrics, tackles |
| game_tracking_2023/2024/2025.csv | 3.67M / 7.83M / 11.16M | a 0.1 s frame of a player on a play | game_id, play_id, nfl_id, time, x, y, s, a, dis, o (orientation), dir, event |

### 5.2 Coverage at a glance

| Group | Players | With position-drill tracking | With ≥ 30 regular-season opportunities |
|---|---|---|---|
| DL (DE, DT, NT, OLB) | 118 | ~112 | 85 (pass-rush snaps) |
| OL (T, G, C) | 121 | ~120 | 75 (pass-protection snaps) |
| WR | 106 | ~107 (WR drills) | 72 (routes with separation) |
| TE | 42 | ~42 | 24 |
| DB (CB, SS, FS, DB) | 118 | ~122 (DB drills) | 76 (coverage snaps) |

Draft classes: 2023 (160 players, 3 seasons of data), 2024 (177, 2 seasons), 2025 (173, 1 season). Regular-season player-play rows: 249,269; preseason 51,759; playoffs 13,169.

### 5.3 Traps in the data and the handling rule for each

| # | Trap | Rule |
|---|---|---|
| 1 | `a` (acceleration) is an unsigned magnitude in both tracking files: it never shows braking | Derive signed acceleration from smoothed speed: `grad01(smooth3(s))` |
| 2 | Direction `dir` and orientation `o` are degrees with 0 = +y and clockwise (90 = +x). x runs along the field (0–120), y across (0–53.3) | Use this convention for all heading maths |
| 3 | player_play.csv contains line breaks inside quoted play descriptions; some readers (e.g., Python pyarrow defaults) fail | Read with `data.table::fread()` (handles them) |
| 4 | games and player_play include preseason and playoffs | Outcomes use `season_type == "REG"`; preseason only as the earliest read |
| 5 | Exposure differs by class (3, 2 or 1 seasons) | Index seasons as `yr = season − draft_year + 1`; normalize per season |
| 6 | Drill-name aliases | PASS_PRO-MIRROR_DRILL = PASS_PRO_MIRROR_DRILL; SPEED_OUT_LEFT = SPEED_OUT_ROUTE_LEFT; OVER_THE_SHOULDER_ADJUST = OVER_SHOULDER_ADJUST; LINE = LINE_DRILL |
| 7 | In-game tracking covers only the 510 cohort rookies: no ball, no opponents, ~1.6 tracked players per play | Relational metrics (e.g., distance to the QB) are impossible; use NGS columns plus a player's own movement |
| 8 | Combine BALL rows exist only in WR/TE drills; attempt numbers are not consecutive | Order attempts by time |
| 9 | Combine day order: 40-yard dash first, position drills next, agility tests last | Agility times include some fatigue; note it in interpretation |
| 10 | Regular-season false starts are missing (penalty-only 'no play' snaps are not rows) | Pre-snap discipline cannot be measured in the regular season |
| 11 | Definitions hidden in the columns | DL pass-rush snap = non-null `sack`; DL pressure = non-null `time_to_pressure` (~9% of rush snaps); OL pass-protection snap = non-null `pressure_allowed` (8.4% true); WR route = non-null `route_ran`; separation exists on ~88% of routes |
| 12 | UDFAs have no draft pick | Code as pick 300 in log-pick controls |
| 13 | Rows within a player-play are contiguous and time-ordered in the raw files | `game_kinematics()` relies on this; re-check if files are re-sorted |

### 5.4 Derived tables (the feature store)

Intermediate results are saved as Parquet files (a fast columnar format) in `Clean_Data/` and never committed to GitHub. `Clean_Data/` holds every table that has passed through code, whether it started as competition data or external data.

| Table | One row is | Key columns | Built by |
|---|---|---|---|
| players_master | player | nfl_id, grp, draft_year, logpick, official Combine numbers | 01 |
| combine_capacity | player | S0, A0, tau, v40, drill_expl, Dmax, Lmax, tech_gap, ghost_time, ghost_gap | 02, 08 |
| game_kinematics | player-play | smax, burst, peak2 (speed after the throw or handoff) | 03 |
| plays | player-play | context (season type, alignment, pass/run, coverage), outcomes, motor residual, own penalties | 04 |
| player_week / player_season / player_half / player_career | player × period | burst, top speed, motor, discipline, pressure rates (EB), snaps per game; season adds nflverse snap share and PFR pressures; half holds both splits (A/B games and early/late season) | 06 |
| reliability | group × metric | split-half (A/B) reliability of burst, burst over expected, top speed, motor | 06 |
| courses, ghost_baseline | drill waypoint / player × drill | median human course with touch flags; deterministic ghost time, ghost gap, +5% lever savings | 07 |
| growth_panel | player × season transition | ceiling_z, expression halves A/B, growth, controls | 09 |
| external_\* | varies | Raw pulls (snap_counts, pfr_def_week, schedules, injuries, contracts, draft_picks, cfbd_\*, edp) sit untouched in `Raw_Data/External_Data/`; the id_crosswalk and any matched or cleaned versions go to `Clean_Data/` | 05 |
| tdi | team × position group | Team Development Index (raw and shrunk), n | 11 |

### 5.5 External public data

Allowed by the rules if publicly available and free or minimal cost. Everything below was checked as accessible in October 2026.

| Source | What we use it for | Access (R) | License / cost | Link to our players |
|---|---|---|---|---|
| nflverse players + weekly rosters | ID crosswalk | `nflreadr::load_players()`, `load_rosters_weekly()` | CC-BY 4.0, free | players.nfl_id matches 485/510; rosters gsis_it_id covers the rest |
| nflverse snap counts (2013–2026) | Role outcomes; Team Development Index; live 2026 test | `load_snap_counts()` | CC-BY 4.0 | pfr_player_id via crosswalk |
| PFR advanced defense (2018–2026) | Pressures, hurries, sacks (DL production; live 2026); DB targets allowed | `load_pfr_advstats(stat_type = "def")` | CC-BY 4.0 | pfr_id |
| Play-by-play 2026 | Live season context, penalties with player IDs | `load_pbp(2026)` | CC-BY 4.0 | gsis_id |
| Schedules | Head coaches (staff tenure), rest days, roof, surface, weather | `load_schedules()` | CC-BY 4.0 | game / team |
| Injuries, depth charts, rosters | Availability, starter status, missed time | `load_injuries()`, `load_depth_charts()` | CC-BY 4.0 | gsis_id |
| Contracts, draft picks | Fifth-year options, extensions; draft history 2012–2025 | `load_contracts()`, `load_draft_picks()` | CC-BY 4.0 | gsis_id / pfr_id |
| Participation, FTN charting | Number of pass rushers, coverage, blitz (context) | `load_participation()`, `load_ftn_charting()` | FTN: CC-BY-SA 4.0 (share-alike) | game / play |
| CollegeFootballData (CFBD) | College production by season, recruiting ratings, transfers, pre-draft rankings | `cfbfastR` (API key) | Free 1,000 calls/month; Academic tier free with .edu (3,000) | name + college + draft year |
| Grinding the Mocks EDP | Expected draft position before and after the Combine (market expectation) | curl download (XLSX) | Public file; license not stated: cite the source | contains nfl_id (413/510) |
| Meteostat | Optional weather detail | API / bulk files | CC-BY 4.0 | stadium + date |
| Sports-science literature | Training-effect ranges for the simulator | Papers (Appendix B) | Citation | — |

**Not used, and why:** PFF grades (paid; redistribution restricted). RAS and NFL Mock Draft Database (block automated access). Sports-Reference scraping (strict rate limits and terms). Past Big Data Bowl datasets (licensed for their own competition use only).

### 5.6 ID crosswalk

Competition `nfl_id` → nflverse `gsis_id` and `pfr_id`: first `load_players()$nfl_id`, then `load_rosters_weekly()$gsis_it_id` for the remaining players (mostly undrafted). College records join by normalized name, college and draft year, and every non-exact match is reviewed by hand. Store the crosswalk as `Clean_Data/id_crosswalk_<date>.parquet` (it is built by code, so it belongs in `Clean_Data/`, not `Raw_Data/External_Data/`).

### 5.7 Data governance

- Competition data is non-commercial (CC BY-NC 4.0) and **must not be shared with anyone who has not accepted the competition rules**. Keep it in private folders (on Quest: `chmod 700 Raw_Data Clean_Data Output`), never commit it to GitHub (`.gitignore` tracks code, shell scripts, `Output/` and `Document/`; `Raw_Data/`, `Clean_Data/` and `Log/` are never committed, and anything placed in `Output/` must hold no competition rows, so model objects that embed their data stay in `Clean_Data/`), clear notebook outputs before committing, and never upload competition rows to a public Kaggle dataset.
- Public outputs may contain only aggregates, model parameters, code and external data with attribution.
- Attribute nflverse ('data via nflverse, CC-BY 4.0'); FTN-derived tables stay share-alike; follow CFBD terms; record every download date in the file name.

## 6. Methodology

### 6.1 Standards that apply everywhere

- **Units:** yards, seconds, yd/s, yd/s². 10 frames = 1 second.
- **Smoothing:** 3-frame centered moving average of speed (`smooth3`); signed acceleration by central difference (`grad01`).
- **Groups:** position groups WR, TE, OL, DL, DB (map in `Code/Helpers/01_Core_Functions.R`). Standardize (z-score) within group.
- **Minimum data:** ≥ 30 opportunities for rates; ≥ 40 plays per half for split-half reliability; ≥ 100 snaps per season for growth panels.
- **Empirical-Bayes (EB) shrinkage** for rates: (events + m·k) / (n + k), with m the pooled rate and k = 20. Players with few plays are pulled toward the average so small samples do not produce extreme values.
- **Every test** reports N, estimate, 95% bootstrap interval (≥ 1,000 resamples) and permutation p (≥ 2,000 shuffles), and controls for log(pick) plus the relevant official Combine numbers.
- **Correlations use ranks** (Spearman), which resists outliers.

### 6.2 Layer 1: Ceiling (Combine tracking)

#### a) Capacity envelope

Each player's 40-yard sprint is fitted with the classic sprint model v(t) = S0 · (1 − e^(−(t − t0)/τ)), using a grid search over τ and t0 (function `fit_as_profile`). **S0** = theoretical top speed; **τ** = how quickly he approaches it; **A0 = S0/τ** = maximum acceleration from a standstill. **v40** = highest smoothed speed in the 40. **Dmax** (braking) = most negative 0.3-second signed acceleration in shuttle and agility drills. **Lmax** (lateral grip) = highest sustained centripetal acceleration (speed × turning rate) in curved drills.

*Why it matters:* this is the player's physical engine, the input to his ghost and to every 'how much is left' question.

#### b) Position-drill explosiveness (drill_expl)

For each position drill: the best attempt's peak signed acceleration, z-scored within that drill. A player's score is the mean over at least 3 of his own group's drills (`capacity_envelope`). *Why it matters:* the strongest Combine signal for pass rushers, both for production (H2) and for growth (H1).

#### c) Technique gap

Two versions. (1) **Agility residual:** official 3-cone and shuttle times minus what S0, A0 and weight predict within the position group (z-scored; positive = slower than his engine predicts). (2) **Ghost gap:** actual drill time minus the ghost's time at his own capacity. *Why it matters:* separates 'raw but unrefined' from 'technician'. The pilot shows a large gap is a growth red flag (H4).

#### d) The ghost: deterministic baseline and reinforcement-learning version

The **ghost** is a simulated runner with exactly the player's capacity (S0, A0, Dmax, Lmax) that runs a Combine course as fast as physics allows. Two implementations are needed:

- **Deterministic baseline** (`Code/Helpers/02_Ghost_Baseline.R`, validated): the course is the median human path, smoothed and resampled every 0.05 yd. A forward–backward pass sets the fastest speed at each point under four limits: top speed; grip on curves (speed² × curvature ≤ Lmax); acceleration that fades with speed, A0·(1 − v/S0); and braking ≤ Dmax. Touch lines force a stop. Result at median capacity: 6.84 s.
- **Reinforcement learning (RL) ghost.** RL = an agent learns by trial and error which actions earn the most reward. Here the agent is a 2-D point mass whose **policy** (a small neural network: state → action) chooses an acceleration every 0.05 s. **State** (12 numbers): vectors to the current and next waypoint, velocity, speed, progress and the normalized capacity. **Action:** a 2-D acceleration command, clipped by the same four physical limits. **Reward:** −time per step, plus progress toward the next waypoint, +0.5 per waypoint, +5 on finishing. **Algorithm: PPO** (Proximal Policy Optimization, a standard stable RL method) with 512 parallel runners × 64 steps per update, γ = 0.99, λ = 0.95, clip 0.2, learning rate 3e-4, 4 epochs, minibatch 4,096, entropy 5e-4, about 800 updates (≈ 26M steps, ≈ 5–6 min on 2 CPU cores). Capacities are sampled at random each episode, so **one policy serves every player**.

> **Calibration rules for the RL ghost (acceptance test before any use)**
>
> 1. Touch gates: the runner must come within 0.25 yd of each touch line *and* slow below 1 yd/s there (a real stop and turn).
>
> 2. Time step 0.05 s, with the finish-line crossing interpolated inside the step so small capacity changes show up.
>
> 3. Agreement: RL ghost time within 0.1 s of the deterministic baseline for 20 random capacity vectors on the same course.
>
> 4. Monotone: more capacity is never slower.
>
> Why both versions? The baseline is exact for a fixed path and gives the metrics. The RL ghost can choose its own path and handle drills with random cues, and as a trained network it powers the training simulator instantly.

Courses built: THREE_CONE_DRILL (calibrated: the ghost bounds human times) and SHORT_SHUTTLE (extracted but flagged uncalibrated: sprint-derived A0 and Dmax understate stop-start ability over its 4–7 yd legs, so its ghost gap is not used). Each course = waypoints from the median path of all attempts (standardized to a common start and orientation), touch gates and tolerances. Outputs per player and drill: ghost time, ghost gap, and lever sensitivities (time saved by +5% in each capacity). **De-scoped Nov 9, 2026:** the four DL drill courses (hoop, four-bag, run-and-club, pass-rush) are future work — their free-form paths need per-drill course logic and have no official time to validate against; the ghost metrics, twin and RL calibration all run on the 3-cone.

### 6.3 In-game expression

- **Burst:** peak signed acceleration in the first 1.5 s after the snap, on relevant snaps (DL pass rush; OL pass protection; WR/TE routes; DB pass plays).
- **Top speed:** 95th percentile of per-play maximum speed (robust to a single outlier play).
- **Context adjustment:** subtract the average of the same context cell (alignment × pass/run × coverage family), or use a gradient-boosted expected-burst model (Appendix E) and keep the out-of-fold residual. **Gradient boosting** = many small decision trees combined; *out-of-fold* = each player is predicted by a model that never saw him.
- **Ceiling gap** = z(Combine ceiling) − z(rookie in-game expression). This is the 'unrealized potential' in H1.

### 6.4 Layer 2: Mind

- **Motor (effort index), primary.** On each play, peak speed in the 2 seconds after the throw or handoff, divided by the player's own Combine top speed (v40). Exclude plays where he is the target, tackler or assisting tackler. Subtract the average of his context cell, then average per player with EB shrinkage (`add_motor`). *Why it matters:* scouts call this 'motor', meaning playing hard to the whistle. Dividing by his own Combine speed makes fast and slow players comparable. Reliability is 0.80–0.88.
- **Workload profile.** Motor falls about 3% of top speed from a player's first 10 snaps of a game to his 50th and later, in the 4th quarter, and on long drives. Use it as context; individual fatigue slopes are not reliable within a season (0.27), except Q4 decay for DBs (0.47).
- **Discipline.** Own penalties per 1,000 snaps, parsed from play descriptions (`parse_own_penalties`), in three categories: pre-snap, technique (holding, pass interference, illegal contact…) and emotional (unnecessary roughness, taunting…). Technique penalties are a reliable trait for DBs.
- **Resilience (secondary).** Performance on the next 1–5 snaps after a negative event (own penalty, pressure allowed, incompletion) vs the player's own baseline. Population effects exist (e.g., slower DL get-off after an own offside), individual differences are not reliable, so use it as coaching insight only.
- **College makeup proxies (CFBD).** Production growth across college seasons, breakout age, performance against ranked opponents vs others, game-to-game consistency, recruiting rating vs draft outcome ('college development'), transfers. Exploratory.

### 6.5 Layer 3: Development environment

- **Team Development Index (TDI).** From 2012–2022 draft classes (nflverse draft picks + snap counts): for each team × position group, the average amount by which draftees' year-3 snap share beats the league-wide expectation given year-1 share and draft slot. Shrink toward 0 with n/(n + 10). The DL variant uses PFR pressures per pass-rush snap (2018+); the staff variant groups by head-coach tenure (schedules). This brings in hundreds of players per position, something our 510-player cohort cannot provide.
- **Team training philosophy archetypes** (inputs to the simulator): speed-first, power-first, agility/technique-first, mind-first (effort standards, conditioning, mental-skills work). Each is a vector of expected capacity or behaviour changes over one off-season block (Section 6.8).

### 6.6 Outcomes

| Outcome | Definition | Used in |
|---|---|---|
| Pressure rate (DL) | EB-shrunk pressures / pass-rush snaps (≥ 30 snaps) | H2, growth of production |
| Pressure-allowed rate (OL) | EB-shrunk pressures allowed / pass-protection snaps | Secondary |
| In-game burst growth | z(next season) − z(rookie half B), within group | H1 |
| Snaps per game; snap share | Regular-season plays / games; nflverse offense_pct or defense_pct | H3, live 2026 |
| Roster survival | ≥ 100 snaps next season or on the active roster | Secondary |
| Fifth-year option, second contract | From nflverse contracts and the NFL.com tracker | Context |

### 6.7 Models and tests

- **a) Split-half growth panel (primary H1 test).** Split each player's rookie season into odd and even games (halves A and B). The ceiling gap uses half A; growth = next season minus half B. Measurement noise in half A therefore cannot create fake growth (**regression to the mean**: extreme values look less extreme when re-measured). Test: ceiling → growth, holding half-A burst and pick fixed.
- **b) Hierarchical Bayesian growth model** (`brms`, Appendix E). 'Hierarchical' = each player has his own level and growth rate, and position groups share information (**partial pooling**), which is the standard cure for small samples. 'Bayesian' = results are probability statements such as P(effect > 0) = 0.96. Model: burst_z (with its standard error) ~ t × (ceiling + motor + TDI + pick) + player intercept and slope + group-specific ceiling slope; Student-t likelihood; normal(0, 0.5) priors; 4 chains. Diagnostics: R-hat &lt; 1.01, effective sample size > 400.
- **c) Role-growth model (H3).** Next-season snaps per game ~ log(current) + motor + ceiling + pick + TDI + group-specific motor slope (lognormal).
- **d) Production model (H2).** Pressure rate ~ explosiveness (+ in-game burst as mediator); mediation = indirect effect with a bootstrap interval.
- **e) Leave-one-class-out (LOCO) validation.** Fit on two draft classes and predict the third; report out-of-sample R². This imitates using the model on next year's rookies.
- **f) Multiple testing.** Within each hypothesis family, control the false-discovery rate (Benjamini–Hochberg). Label anything outside the pre-registered list as exploratory.
- **g) Simulation-based calibration (SBC) and power.** Simulate panels with a known effect using our real N, reliabilities and noise; refit; check that 95% intervals cover the truth about 95% of the time and estimate power. This runs as a Quest job array.
- **h) Live 2026 validation.** Freeze models and predictions on Nov 22, 2026 (timestamped commit). Score weekly against 2026 snap shares (2025 class in year 2, 2024 class in year 3) and DL pressures (PFR weekly). Metrics: rank correlation and calibration of 80% prediction intervals.

### 6.8 Training framework and the digital twin

A **digital twin** is a simulated copy of a player used to test 'what if' scenarios. Here the twin is the ghost plus the fitted models.

| Group | Physical levers (ghost inputs) | Mind levers | Notes |
|---|---|---|---|
| DL (lead) | First-step acceleration A0; lateral grip Lmax (bend); braking Dmax (counter moves) | Motor; discipline (offside, holding) | Hand technique not measurable here |
| OL | Lateral slide and braking (Dmax, Lmax) | Discipline (holding) | Anchor strength not measurable |
| WR | Braking into breaks (Dmax); re-acceleration (A0); top speed (S0) | Motor on non-target routes | Weight dominates separation |
| DB | Transition (Dmax + A0); hip turn / lateral grip (Lmax); top speed | Technique penalties; Q4 fatigue | Coverage outcomes via PFR |
| TE | Hybrid of WR and OL levers | Motor | Small N; secondary |

**Effect-size priors (placeholders to verify before use).** For one 8–12-week block, plausible relative gains are: acceleration A0 +2–5% (resisted sprints, plyometrics); braking Dmax +3–8% (eccentric and deceleration training); lateral grip Lmax +2–6% (change-of-direction and curve training); top speed S0 +1–3% (maximum-velocity work). Mental-skills programs show moderate effects on performance tasks in meta-analysis. **Every range must be checked against the cited meta-analyses (Appendix B) before it appears in the writeup.**

**Algorithm:** for player p and program k, draw 1,000 capacity changes from program k's ranges, compute the ghost-time gain, then pass it through the posterior draws of the H2 chain (drill gain → explosiveness → in-game burst → pressures per 100 rushes). The result is a distribution of expected gains. Programs are ranked per player. A team's philosophy = weights over programs, so each player gets an expected gain under his own team's approach and under the best alternative.

**Player development card** (writeup figure): name, position, draft slot · ceiling percentile · realization (current vs ceiling) · motor percentile · projected trajectory (fan chart) · top two levers with 50% and 80% gain ranges · one-line caveat.

> **Honest framing (keep it in the writeup)**
>
> The simulator is **decision support**. Training effects come from published research, not from this data, because the data cannot show causal training effects. The model shows where a player's headroom is and what research says the realistic gains are.

## 7. Code architecture (R)

### 7.1 Repository layout

```text
BDB2027_Singhaal/                      /projects/p32731/BDB2027_Singhaal · GitHub: code, shell scripts, Output/, Document/
├── CLAUDE.md                          naming, comment and git-push rules for every session
├── _targets.R                         pipeline definition (Appendix E; name required by the targets package)
├── renv.lock                          exact package versions
├── Code/                              scripts that run, numbered in run order
│   ├── 00_Validate_Core.R             reference checks (Section 4); run at the start of every session
│   ├── 01_Ingest_Data.R … 13_Validation_2026.R   one script per pipeline stage (Section 7.2)
│   ├── 14_Figures.qmd                 figures and tables for the writeup
│   ├── 15_Kaggle_Notebook.qmd         source of the public Kaggle notebook
│   └── Helpers/                       function files that scripts source, numbered in source order
│       ├── 01_Core_Functions.R        validated core functions (Section 7.4)
│       └── 02_Ghost_Baseline.R        deterministic ghost (validated)
├── Bash/                              shell and Slurm scripts, numbered in their own run order (Section 8.5)
├── Raw_Data/  (git-ignored)
│   ├── NFL_Data/                      the 9 competition CSVs, never modified
│   └── External_Data/                 external downloads exactly as downloaded, dated, never modified
├── Clean_Data/ (git-ignored)          everything that has passed through code: Parquet feature store, crosswalk, full model fits, targets store
├── Output/ (tracked)                  Models/ Figures/ Boot/ SBC/ Predictions/ — results only, no competition rows
├── Log/ (git-ignored)                 Slurm and pipeline logs
└── Document/ (tracked)                this blueprint, the competition guidelines, figures
```

**Naming rules (full version in `CLAUDE.md`).** File names are a two-digit number, an underscore, then capitalized words joined by underscores (`03_Game_Kinematics.R`). The number is the run order (or source order in `Helpers/`) and is unique within its folder; `Code/` and `Bash/` are numbered independently. Only file names are capitalized: functions and variables stay snake_case. Tool-required names (`_targets.R`, `renv.lock`, `.gitignore`, `CLAUDE.md`) are the only exceptions. Code stage numbers 01–14 match the stage numbers used throughout this document and in Figure 2.

### 7.2 Script-by-script specification

| Script | Purpose | Inputs → outputs | Runtime / where |
|---|---|---|---|
| Bash/01_Setup_Environment.sh | Load R 4.5.1; install packages (renv), CmdStan, torch; create folders; lock data folders | — → renv.lock | Once per machine |
| Code/Helpers/01_Core_Functions.R, 02_Ghost_Baseline.R | Validated functions sourced by every stage (Section 7.4) | — | — |
| Code/00_Validate_Core.R | Reproduce the Section 4 reference values | Raw_Data/NFL_Data → console | ~1 min · start of every session |
| Code/01_Ingest_Data.R | Read the 9 CSVs, checks, save Parquet | Raw_Data/NFL_Data → Clean_Data | 1 min · laptop |
| Code/02_Combine_Features.R | Aliases, smoothing, signed accel, capacity envelope, explosiveness, technique gap | combine_tracking → Clean_Data/combine_capacity | 1 min · laptop |
| Code/03_Game_Kinematics.R | Per player-play burst, top speed, peak2 | game_tracking_\* → Clean_Data/game_kinematics | 1 min per season · local |
| Code/04_Context_Tables.R | Join context, season type, outcomes, motor residuals, own penalties; expected-burst context model | player_play + 03 → Clean_Data/plays | 1 min |
| Code/05_External_Data.R | nflverse, CFBD, EDP pulls; ID crosswalk | internet → Raw_Data/External_Data (untouched); crosswalk → Clean_Data | Login node; cached |
| Code/06_Player_Tables.R | Week / season / half aggregates, EB rates, reliability | plays → Clean_Data/player_\* | 1 min |
| Code/07_Ghost_Environment.R | Course extraction per drill; deterministic baseline; agility residual | combine_tracking → Clean_Data/courses | Minutes |
| Code/08_Ghost_RL.R | PPO training per drill × seed; evaluation; sensitivities | courses → Output/Models (policy), Clean_Data/ghost_time | ~6 min per drill × seed (~2 h for all 18, less in parallel) · local |
| Code/09_Development_Models.R | Split-half tests (P1), P2 + mediation + LOCO, H4, robustness, brms growth model (with TDI), SBC | player tables + capacity + player_tdi → full fits in Clean_Data/Models (brms objects embed their data); parameter summaries and bootstrap draws in Output/Models, Output/Boot, Output/SBC | Main fits minutes · local. SBC: one node job (`Bash/06_SBC_Slurm.sh`; local fallback `Bash/04_SBC_Local.sh`) |
| Code/10_Mind_Layer.R | Motor, discipline, resilience, college proxies, reliability, H3 | plays + external → Clean_Data/mind | Minutes |
| Code/11_TDI_History.R | Team Development Index | Raw_Data/External_Data history → Clean_Data/tdi | Minutes |
| Code/12_Training_Twin.R | Monte Carlo program simulation, player cards data | ghost + models → Clean_Data/twin | ~500 player × program cells, minutes · local |
| Code/13_Validation_2026.R | Frozen predictions; weekly scoring | Output/Predictions + nflverse 2026 → report | Weekly, minutes · local |
| Code/14_Figures.qmd | ggplot2, gganimate, tables | all outputs → Output/Figures | Minutes |
| Code/15_Kaggle_Notebook.qmd | Public reduced-scale notebook (Section 8.6) | all stages → Kaggle | &lt; 3 h on Kaggle CPU |

Stage scripts define their functions at the top and put their run code under `if (sys.nframe() == 0L) { ... }`, so `Rscript Code/NN_*.R` runs the stage while `_targets.R` can source the same file for its functions without running it.

![Figure 2: Pipeline dependency graph](Media/Blueprint/figure2.png)

***Figure 2.** Pipeline dependency graph. Each box is a script and each arrow is a data dependency. Box labels are short names: `01_ingest` is `Code/01_Ingest_Data.R`, and so on (Section 7.2).*

### 7.3 Pipeline orchestration

The `targets` package records the dependency graph and re-runs only what changed. It runs **locally**, with `crew` local workers so independent steps run in parallel on local cores. The rare Slurm jobs (over 4 hours locally, Section 8.1) are separate `Bash/` scripts outside `targets`; they write their results to `Clean_Data/` or `Output/`, and the pipeline reads those files as inputs. The full `_targets.R` is in Appendix E.

### 7.4 Validated core functions

The file below was run against the competition data with R 4.5 and data.table 1.18. It reproduces every 'validated in R' value in Section 4. Copy it verbatim into `Code/Helpers/01_Core_Functions.R` (only the file name in the first comment line changed in v1.1).

**Code/Helpers/01_Core_Functions.R**

```r
# 01_Core_Functions.R — core metric functions for "Beyond the Current Level" (BDB 2027)
# Every function here is referenced by the Project Blueprint (Section 7.4).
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
```

**Code/00_Validate_Core.R (prints each check next to its expected value; run from the project root)**

```r
# 00_Validate_Core.R — runs the blueprint's core R functions on the competition data and prints reference checks.
# Run from the project root: Rscript Code/00_Validate_Core.R [data folder]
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
cat("   DL ceiling gap -> growth | pick (expect about +0.42):", fmt_test(partial_cor_test(G[grp == "DL"], "gap", "growth", "logpick")), el(), "\n")
```

**Code/Helpers/02_Ghost_Baseline.R (validated: 6.84 s at median capacity)**

```r
# 02_Ghost_Baseline.R — deterministic minimum-time "ghost" along a fixed course (the check the RL ghost must agree with)
# Course = waypoints of the median human 3-cone path (yards, start-centred). Touch points force a full stop (v = 0).
THREE_CONE_WP <- matrix(c(0.00, 0.00,  2.93, 0.25,  1.10, 0.18,  2.69, -0.28,  3.49, -0.76,  4.08, -1.54,  4.42, -2.53,
                          4.58, -3.60,  4.64, -4.60,  4.92, -5.52,  5.34, -4.85,  5.41, -4.10,  5.32, -3.19,  4.94, -2.24,
                          4.27, -1.35,  3.36, -0.63,  2.21, -0.07,  0.91, 0.30,  -0.30, 0.35), ncol = 2, byrow = TRUE)
THREE_CONE_STOPS <- c(2, 3)   # rows of THREE_CONE_WP that are line touches (the runner reverses direction)

densify_course <- function(wp, stops, ds = 0.05) {
  # smooth each leg between stops with a spline, then resample every ds yards; returns points + curvature + stop flags
  cuts <- sort(unique(c(1, stops, nrow(wp)))); out <- NULL
  for (k in seq_len(length(cuts) - 1)) {
    seg <- wp[cuts[k]:cuts[k + 1], , drop = FALSE]
    d <- c(0, cumsum(sqrt(rowSums(diff(seg)^2)))); L <- max(d); n <- max(3, ceiling(L / ds))
    s <- seq(0, L, length.out = n)
    xs <- if (nrow(seg) >= 3) spline(d, seg[, 1], xout = s, method = "natural")$y else approx(d, seg[, 1], s)$y
    ys <- if (nrow(seg) >= 3) spline(d, seg[, 2], xout = s, method = "natural")$y else approx(d, seg[, 2], s)$y
    pts <- cbind(xs, ys); if (!is.null(out)) pts <- pts[-1, , drop = FALSE]
    out <- rbind(out, cbind(pts, stop = c(rep(0, nrow(pts) - 1), as.numeric(k < length(cuts) - 1))))
  }
  dx <- diff(out[, 1]); dy <- diff(out[, 2]); seglen <- sqrt(dx^2 + dy^2); h <- atan2(dy, dx)
  dh <- c(0, atan2(sin(diff(h)), cos(diff(h))), 0)                     # heading change at each interior point
  kappa <- abs(dh) / pmax(c(seglen[1], (seglen[-1] + seglen[-length(seglen)]) / 2, seglen[length(seglen)]), 1e-6)
  kappa[out[, "stop"] == 1] <- 0                                         # reversal points are handled by the stop constraint
  list(xy = out[, 1:2], ds = seglen, kappa = kappa, stop = out[, "stop"] == 1)
}

min_time_profile <- function(course, S0, A0, Dmax, Lmax) {
  # forward-backward pass: speed limited by top speed, grip on curves (v^2 * kappa <= Lmax), A-S propulsion, braking
  n <- length(course$kappa); vlim <- pmin(S0, sqrt(Lmax / pmax(course$kappa, 1e-9))); vlim[course$stop] <- 0; vlim[1] <- 0
  v <- vlim
  for (i in 2:n) { a <- A0 * max(0, 1 - v[i - 1] / S0); v[i] <- min(vlim[i], sqrt(v[i - 1]^2 + 2 * a * course$ds[i - 1])) }
  for (i in (n - 1):1) v[i] <- min(v[i], sqrt(v[i + 1]^2 + 2 * Dmax * course$ds[i]))
  v[n] <- max(v[n], v[n - 1])                                            # the finish line is run through, not stopped at
  vbar <- pmax((v[-1] + v[-n]) / 2, 0.05)
  list(time = sum(course$ds / vbar), speed = v)
}
```

### 7.5 Conventions

- Script file names: numbered, Capitalized_Words (Section 7.1 and `CLAUDE.md`). Functions and variables: snake_case; one function per metric; every function documented with a one-line comment.
- Every file starts with a short header (purpose, inputs, outputs, how to run); comment the *why*, not every line.
- All paths are relative to the project root; scripts are run from the root.
- Seeds: `set.seed(2027)` (plus the task id in Slurm arrays). Record package versions with `renv::snapshot()`.
- File names carry dates for external pulls (`Raw_Data/External_Data/snap_counts_2026-11-02.parquet`).
- Never hard-code passwords or API keys; use `~/.Renviron` (for example `CFBD_API_KEY=...`).
- Commit at the end of every session with a message that matches the status tracker. Before every push, run the code and timeline check in `CLAUDE.md` and update Section 10.2.

## 8. Compute plan: laptop, Northwestern Quest, Kaggle

### 8.1 Who does what: local first, Slurm only for long jobs

> **The rule**
>
> Run everything **locally** unless it would take **more than 4 hours** (or days) to finish locally, **or** the local machine's per-user caps block it. Only then submit it to Slurm on Quest. Slurm is the exception, not the default.
>
> 1. Before a long run, time a small slice (e.g., 1 of 100 SBC panels, 1 drill × seed) and scale up to estimate the full local wall time.
> 2. Under 4 hours and inside the caps: run it locally. Using several local cores is fine and encouraged (`crew` local workers in `targets`, `parallel::mclapply`, `torch_set_num_threads`).
> 3. Otherwise: write a Slurm script in `Bash/`, and put the local estimate and why Slurm is needed in its header.
> 4. Slurm jobs read from and write to the same folders as local runs (`Clean_Data/`, `Output/`), so their results join the pipeline as ordinary files.
>
> **Measured Nov 9, 2026:** Quest login nodes cap each user at **4 CPU cores and 6 GB** (parallel CmdStan compiles get OOM-killed; concurrent heavy jobs slow each other ~3×). By the owner's decision of that date, work the caps block (SBC, parallel RL seeds) goes to single `short`-partition node jobs — never large arrays, since p32731 fair-share is usually drained by the owner's other arrays.

| Machine | Role |
|---|---|
| Local: laptop (R 4.5) or an interactive Quest session (R 4.5.1) | Default for all work: development, every pipeline stage, main models, RL ghost training, bootstraps, training twin, figures, weekly 2026 scoring. The full core pipeline (Section 7.4) runs in about 15 seconds |
| Slurm on Quest (batch jobs) | Jobs over 4 hours locally, or blocked by the login-node caps (4 cores / 6 GB): simulation-based calibration, the 3 parallel RL ghost seeds, and any robustness sweep that exceeds the limit |
| Kaggle (R notebook) | The public, reproducible notebook attached to the submission (reduced-scale run) |

*Quest login nodes are shared by all users and meant for light work. For local runs longer than a few minutes or using many cores on Quest, use the laptop or a Quest Analytics Node session (Section 8.2), not the login node.*

### 8.2 Quest setup (one time)

1. **Allocation.** `p32731` (done).
2. **Log in.** `ssh <netid>@quest.northwestern.edu` (GlobalProtect VPN when off campus). For browser RStudio, use the **Quest Analytics Nodes**.
3. **Storage.** The project lives in `/projects/p32731/BDB2027_Singhaal` (done; the allocation folder is closed to non-members but shared with everyone in p32731, and it is not backed up). Run `chmod 700 Raw_Data Clean_Data Output` so only you can read the data. `/home/<netid>` (80 GB, backed up) holds the R package library; `/scratch/<netid>` is for temporary files (private, purged automatically).
4. **R.** `module load R/4.5.1` (matches the laptop's R 4.5); then run `bash Bash/01_Setup_Environment.sh` (Appendix E), which restores renv and installs CmdStan and torch.
5. **Data transfer.** Competition CSVs are already in `Raw_Data/NFL_Data/` (done). From a laptop: `rsync -av Raw_Data/NFL_Data/ <netid>@quest.northwestern.edu:/projects/p32731/BDB2027_Singhaal/Raw_Data/NFL_Data/` (or Globus).
6. **Internet.** Pull external data on a login or analytics node, since compute-node internet access is not guaranteed. Raw pulls are saved untouched in `Raw_Data/External_Data/`.

### 8.3 Partitions (queues)

| Partition | Time limit | Use for |
|---|---|---|
| short | ≤ 4 hours | Array tasks of a job that is long in total (e.g., SBC blocks): each task is short, the whole job is not |
| normal | 4–48 hours | A single long Bayesian fit or sweep, if one is ever needed |
| long | 2–7 days | Not expected to be needed |
| gengpu | per job request | Only if RL training would exceed 4 hours locally (`--gres=gpu:a100:1`) |
| genhimem | ≤ 48 hours | Not needed (data fit in 16 GB) |

A partition must always be named explicitly in the job script.

### 8.4 How the work is divided

| Stage | Local estimate | Where | How it is split |
|---|---|---|---|
| Ingest, combine features, game kinematics, context tables, player tables (01–06) | Minutes | Local | `targets` local workers (one per season file) |
| RL ghost + deterministic baseline (07–08) | R torch ≈ 6.8× the Python reference; 3 seeds on the 3-cone ≈ 1–2 h each | **Slurm** (`Bash/07_Ghost_RL_Slurm.sh`; laptop fallback `Bash/05_Ghost_RL_Local.sh`) | 3 seeds in parallel (2 torch threads each) in the glibc-2.39 container |
| Main Bayesian development and role models (09) | Minutes to ~1 h per fit | Local | 4 chains on 4 local cores |
| Bootstrap / permutation (10,000 replicates) | Seconds to minutes (rank correlations on N ≤ 400) | Local | Inside `partial_cor_test()` |
| Robustness variants of the Bayesian models (09) | ~20 fits; time one, then decide | Local if the sweep is < 4 h, else Slurm | Variant × group |
| Simulation-based calibration + power (09) | 100 refits ≈ 2 h at 5 workers, but over the login-node caps | **Slurm** (`Bash/06_SBC_Slurm.sh`; laptop fallback `Bash/04_SBC_Local.sh`) | One node job: compile Stan once, forked workers share the binary |
| Training twin Monte Carlo (12) | ~500 player × program cells, each 1,000 fast ghost runs: minutes | Local | Local cores |
| Live 2026 refresh (13) | Minutes per week | Local | — |

Expected result: almost all work runs locally; Slurm carries SBC and the parallel RL seeds (the login-node caps block them), each as one `short`-partition node job.

### 8.5 Job scripts

Bash scripts are numbered in the order they are run or submitted, independently of `Code/` (Section 7.1). The implemented roster:

| Script | What it does | Where |
|---|---|---|
| `Bash/01_Setup_Environment.sh` | renv restore, CmdStan, torch container mode, folders, permissions | Once per machine |
| `Bash/02_Validate_Core.sh` | `Code/00_Validate_Core.R` against Section 4 | Local, start of session |
| `Bash/03_Run_Pipeline.sh` | `targets::tar_make()` (data stages 01–07, 10–11) | Local |
| `Bash/04_SBC_Local.sh` | SBC, one process, 5 forked workers | Laptop (or any machine without the caps) |
| `Bash/05_Ghost_RL_Local.sh` | RL ghost seeds sequentially in the container | Laptop fallback |
| `Bash/06_SBC_Slurm.sh` | SBC as one node job (16 cores, 32 GB, `short`) | **Slurm** |
| `Bash/07_Ghost_RL_Slurm.sh` | 3 RL seeds in parallel + acceptance test (8 cores, `short`) | **Slurm** |

Every Slurm header records the local estimate and why Slurm is needed. Bootstraps and permutations are **not** a Slurm job: 10,000 replicates of a rank correlation take seconds, so they run locally inside `partial_cor_test(B = 10000, P = 10000)` in `Code/09_Development_Models.R`. The SBC runs as **one process that compiles Stan once** and shares the binary across forked workers — a 20-task array would compile 20 times and, on a login node, be OOM-killed by the 6 GB user cap.

### 8.6 Kaggle notebook plan

- One public **R** notebook attached to the writeup, built from `Code/15_Kaggle_Notebook.qmd`. Attach the competition data; install missing packages at the top (internet on).
- Reduced-scale settings: main results only, 1,000 bootstrap replicates, Bayesian fits summarized from the committed tables (a RUN_BAYES switch refits them), the RL ghost loaded from published weights (one optional retrain seed). Target runtime under 3 hours on CPU.
- Heavy results (SBC from Quest; model variants and 10,000-replicate bootstraps run locally) are summarized in an appendix of the writeup and reproducible from the same `targets` code.
- External data enters through a public Kaggle dataset of nflverse and CFBD extracts (external data only, with attribution). Trained RL weights may be published as a model artifact, since they contain no competition rows.

## 9. Writeup and visualization plan

### 9.1 The 2,000-word writeup

| Section | Words | Content | Figure |
|---|---|---|---|
| Hook | 150 | Scouts grade who shows up; teams get who he becomes. One named rookie who grew into his ceiling | — |
| Framework and data | 250 | Three layers; what Combine tracking adds | F1 framework |
| Ceiling: the ghost | 350 | Capacity envelope, RL ghost vs real run, engine vs technique | F2 ghost animation frames; F3 engine-technique quadrant |
| Development: who grows into his ceiling | 400 | H1 for pass rushers at two time scales; hierarchical model across positions; honest nulls | F4 growth toward ceiling; F5 posterior by position |
| Mind: motor | 250 | Reliability, role growth, workload curve | F6 motor |
| From insight to training plans | 300 | Digital twin; team philosophies; player cards | F7 player development card |
| Week-to-week use | 150 | Monitoring dashboard: burst realization and motor, weekly | F8 live 2026 validation |
| Limits and next steps | 100 | Sample size, observational data, training priors | F9 summary table |
| Total | 1,950 |   | 9 figures/tables (&lt; 10) |

### 9.2 Visual style rules

- Fixed position-group colors (validated colorblind-safe): DL `#2a78d6` blue, OL `#eb6834` orange, DB `#1baf7a` aqua, WR `#eda100` yellow, TE `#e87ba4` magenta, other `#898781` gray. Ordered values use one blue ramp (light to dark).
- Text stays in ink colors (`#0b0b0b`, `#52514e`), never in the data color. Thin lines (2 px), markers ≥ 8 px with a white ring, hairline solid gridlines.
- A legend whenever there are 2+ series, plus selective direct labels (never a number on every point).
- Every chart has a table twin (in the notebook) and alt text. No dual-axis charts.
- The ghost animation (gganimate): real path vs ghost path on the same drill, synchronized clocks, ghost drawn as a translucent trail. gganimate's system libraries are unavailable on Quest, so the fallback is the static course figure (`Output/Figures/f2_ghost_course.png`) or frames rendered on the laptop.

## 10. Timeline and status tracker

### 10.1 Milestone plan

Work is tracked by **milestone and gate**, not by calendar week. The gates and their dates are fixed in Section 3.6; every milestone, its target date, status and history live in the tracker below (Section 10.2). Milestones run in the order of the tracker rows; a milestone may be pulled forward whenever its inputs exist. The closing sequence is fixed: freeze models and 2026 predictions (Nov 22) → G2 (Dec 1) → live 2026 scoring → G3 (Dec 15) → writeup draft (≤ 2,000 words) → Kaggle notebook end to end → final polish → **submit by Jan 4** (deadline Jan 6, 11:59 PM UTC).

### 10.2 Status tracker (update at the end of every session and before every git push)

**Last updated:** November 10, 2026 · **Schedule:** ahead — every build milestone through the training twin is Done, the freeze landed 13 days early (Nov 9), and G2 passed 3 weeks early · **Gate results:** G1 passes at the owner's Nov 9 bar (p ≤ 0.05; the registered Holm 0.025 rule says not passed — both reported) · G2 **PASSED** (P = 0.951) · **Next milestone / gate:** G3 live 2026 report (Dec 15, 35 days): post-freeze weeks are scored as they are played (`Code/13_Validation_2026.R score`, weekly) · **Days to submit target (Jan 4):** 55

Status values: Not started · In progress · Done · Late (target date passed, not done) · Re-planned (new date agreed; the original stays in Notes). Target dates and gates change only by an explicit decision, recorded in Notes.

| Milestone | Target | Status | Notes |
|---|---|---|---|
| Pilot analyses and reference values | Oct 23 | Done | Section 4; R core validated |
| Folder layout + conventions | Oct 26 | Done | Oct 26: folders set (Code, Code/Helpers, Bash, Raw_Data/{NFL_Data, External_Data}, Clean_Data, Output, Log); `CLAUDE.md` rules; blueprint v1.1; `Output/` and `Document/` tracked in git; local-first compute rule (Slurm only for jobs over 4 h locally) |
| Quest + repository + renv | Nov 1 | Done | Oct 26: GitHub repo live; project on Quest; chmod 700 on Raw_Data, Clean_Data, Output; `.gitignore` now tracks CLAUDE.md, renv.lock, .Rprofile, _targets.yaml. Bash/01_Setup_Environment.sh validated (modes packages / cmdstan / check): renv.lock with 157 packages (R 4.5.1), CmdStan 2.40.0, brms smoke fit ok. Quest traps: Posit RHEL 8 binaries live under `__linux__/centos8`; fs and igraph built from source (cmake module); arrow pinned to 23.0.1.2 (26.0 has no RHEL 8 binary; matches the laptop); login nodes cap a user at 6 GB, so CmdStan builds with 2 cores. Deferred to figures (week 7): nflplotR (magick) and gganimate (sf), whose binaries need system libraries Quest lacks. **torch 0.17 installs but cannot load on Quest** (libtorch needs glibc 2.29; RHEL 8 has 2.28; torch 0.14.2 fails the same way): decided Oct 26: the RL ghost trains locally on the laptop in R torch (see RL ghost row). Runs are local on the login node (p32731 fair-share is used up by other array jobs) |
| Stages 01–06 in targets | Nov 8 | Done | Oct 27: stages 05–07 written, run standalone and in `_targets.R` (01–07: 31 targets; a re-run skips everything except the dated external-file checks). 06 builds player_week / season / half / career + reliability from REG plays: motor split-half SB reproduces Section 4.1 exactly (DL .88, WR .82, DB .80, TE .84), DL burst SB 0.98 (pilot 0.97), DL burst_oe SB 0.89; nflverse snap counts join 713/715 player-seasons (rank r with competition snaps per game 0.88). 07 (pulled forward from week 2): median courses for 3-cone and shuttle from 199/203 and 212/223 attempts; extracted 3-cone course gives 6.72 s at median capacity vs 6.78 s on THREE_CONE_WP; per-player ghost gap vs tech_gap rank r 0.53. `00_Validate_Core.R` re-run after the helper change: all Section 4 values unchanged. Oct 26: `Code/00_Validate_Core.R` reproduces every 'validated in R' value in Section 4 (28 s); the script's extra line 'ceiling gap → growth' gives +0.35 vs its comment's +0.42 (not a Section 4 reference; check in week 3 with the growth panel). Stages 01–04 written and run standalone and in `_targets.R` (22 targets, 2.5 min from scratch; re-run all skipped): 01 passes 14 integrity checks; 03 confirms trap 13 in all seasons; 02 adds tau, Dmax (shuttle + 3-cone), Lmax (3-cone + hoop), tech_gap; deterministic ghost at median capacity 6.78 s (reference 6.84) with lever order Lmax > A0 > Dmax > S0 as in 4.2; 04 matches the penalty counts (86/639/95) and the 28,961 DL rush snaps; xgboost burst-over-expected vs cell baseline rank r 0.91–0.99. Appendix E templates validated: setup script, `_targets.R` (stages 01–04), 04 context model (fixed: model.matrix dropped NA rows). Left: 05 external pulls + crosswalk, 06 player tables |
| External data + crosswalk | Nov 8 | Done | Oct 27: `Code/05_External_Data.R` pulls 13 nflverse/CFBD sources + EDP (7.5 min, network-bound; 2.3 GB peak), all capped at 2025 for the embargo (Appendix E template corrected: it pulled 2026 snap counts, PFR, rosters and pbp; contracts dropped until after the freeze). The 2025 depth charts are daily snapshots running to Mar 14 2026 (offseason): read only dt ≤ Feb 8 2026. Snap counts exist from 2013, not 2012, so the 2012 draft class has no year-1 share for the TDI. Crosswalk: gsis_id 509/510 (485 players + 24 rosters), pfr_id 483/510 (all 27 missing are UDFAs), cfbd_id 492/510 (383 drafted by year + pick, 109 UDFAs by name + college/recruiting). Oct 27 (later): all 6 hand-review candidates rejected by the user (`Clean_Data/college_match_decisions.csv`, applied as cfbd_method = hand_rejected); final cfbd_id 492/510 (18 without: 6 rejected, 12 with no candidate, mostly UDFA OL without college stats) |
| Pre-registration committed | Nov 6 | Done | Oct 26: added milestone (agreed). `Document/Preregistration.md` v1 committed, tagged `prereg-v1` and pushed (the timestamp), before stage 09 runs the growth panel. Includes a 2026 data embargo until the Nov 22 freeze: stage 05 pulls stop at 2025 |
| G1: H1 for DL | Nov 15 | Done (not passed) | Oct 27: **pre-registered P1 run on the final pipeline (`Code/09_Development_Models.R h1`; `Output/Models/h1_p1_2026-10-27.csv`): G1 NOT PASSED.** Panel from the 06 player tables: N = 31, identical to the plays-based panel, and 00_Validate check 6 reproduced (r = +0.36). Raw burst: r = +0.36, 95% CI [+0.03, +0.64], one-sided p = 0.028 (Holm threshold 0.025); burst_oe: r = +0.24 [−0.12, +0.54], p = 0.086. Per Section 3.6 the headline shifts to H2 + H6 and H1 is reported as exploratory ('not shown at this sample size'; power was about 0.4–0.6). Secondary (pre-registered, BH pending the rest of the H1 family): ceiling gap → growth | logpick, raw r = +0.35 [+0.04, +0.62], p = 0.026; burst_oe r = +0.37 [+0.06, +0.62], p = 0.022. The 00_Validate 'expect +0.42' was the Pearson version of the gap test (Pearson +0.43, Spearman +0.35); comment corrected. **Nov 9: bar relaxed by the owner to one-sided p ≤ 0.05 (either co-primary) after results were seen → G1 PASSES at the new bar (raw p = 0.028); the registered verdict stays reported beside it (Preregistration section 9). Nov 9 (later): the week-scale secondary replicates on independent data: r = +0.35 [+0.11, +0.58], p = 0.008, N = 46; all three H1 secondaries survive BH (q ≤ 0.026).** Oct 26: Oct 26: pass rule changed by agreement. Original rule: 'r ≥ 0.25 with 95% interval above 0, or hierarchical posterior P(effect > 0) ≥ 0.95'. Simulation on the real N = 31 panel with simulated outcomes (Output/SBC/g1_criterion_sim.csv): the r ≥ 0.25 clause never binds at N = 31; the bootstrap rule has false positives 3.8% at a nominal 2.5% and less power; Holm one-sided permutation over raw + over-expected burst keeps false positives ≤ 4% with power ≈ 0.6 at true r ≈ 0.30 (between 0.41 and 0.60 depending on how closely the two metrics agree). A failed G1 is therefore weak evidence against H1. Oct 27: the design simulation assumed SB 0.97 for both metrics; 06 measures DL burst_oe at 0.89 (raw 0.98), so the burst_oe arm has somewhat less power than simulated; the false-positive rate is unaffected (growth = re-measurement error only under the null). Rule unchanged |
| RL ghost calibrated (R) | Nov 22 | Done (acceptance FAIL → baseline is the metric source) | Oct 26: decided to train in R torch on the laptop (torch cannot load on Quest: glibc 2.28). Estimate: 18 runs (6 drills × 3 seeds) ≈ 2 h sequential at the Python reference speed (5.5 min per run on 2 cores), 30–45 min with 3–4 runs in parallel; R torch may be 2–3× slower (≈ 1–2 h in parallel), plus 2–4 touch-gate calibration rounds on the 3-cone course. First time one 3-cone × 1 seed run; if it is far over ~15 min, fall back to the Python reference (Appendix F) or Kaggle. Trained policy weights are exported as plain numeric matrices to Output/Models and committed; stages that use the ghost on Quest (07–08 evaluation, 12 training twin) run the small policy network as a base-R forward pass (matrix multiply + activation), so they need no torch. Oct 27: the deterministic ghost on the extracted shuttle course is slower than the official time for 94% of players (median 4.79 vs 4.45 s; runners do stop at the touches, ~0.3 yd/s), so sprint-derived A0 and the 0.3 s Dmax understate stop-start ability over 4–7 yd legs. The shuttle is flagged `calibrated = FALSE` in ghost_baseline and is not used until this calibration resolves it (options: capacities measured in the agility drills themselves, or a short-leg acceleration term). Oct 27 (later): decided with the user: R torch runs on Quest inside an Apptainer container (Ubuntu 24.04, glibc 2.39), new mode `bash Bash/01_Setup_Environment.sh torch-container`; `Code/08_Ghost_RL.R` written as a line-for-line port of Appendix F (`time` mode: one 3-cone × seed run, logs s/update and the learning curve against the reference 331 s / 788 updates). Container built (user go-ahead): Quest's apptainer/1.1.9 cannot start containers (setuid starter, no squashfuse), so the mode uses SingularityCE 4.3.1 (Ubuntu 24.04, glibc 2.39, torch 0.17.0). **Timing run (3-cone, seed 1, 2 threads, Quest login node): the R port reproduces the reference** (completion 99.9%, mean completion 6.31 s after 800 updates vs 6.35 s; ghost at (10.5, 8.0, 6.5, 6.2) = 6.20 s vs ~6.2 s; mean 6.43 s from update ~400, matching the reference per update) **but runs 6.8× slower: 2.86 s/update vs 0.42 → 37.5 min per 788-update run** (the decision rule's ~15 min is exceeded). Projection for 18 runs: 11.3 h one at a time, 3.8 h three at a time, ~1.9 h six at a time (12 threads). Nov 9–10: calibrated version built (extracted 3-cone course, dt 0.05 s, touch gates need < 0.25 yd AND < 1 yd/s, finish interpolated inside the step) and 3 seeds trained on Slurm (`Bash/07_Ghost_RL_Slurm.sh`, 1200 updates each, 37 min, 99.7% completion). **Acceptance test FAILED as registered:** the RL ghost runs ~0.7 s FASTER than the path-constrained baseline (5.96 vs 6.66 s over 20 random capacities) by legally cutting inside the median path within the 0.4 yd waypoint radii; per Blueprint 11 the deterministic baseline stays the metric source (all metrics already use it), and the RL ghost is reported as path-optimization capability. De-scoped Nov 9: the four DL drill courses (Section 6.2d) |
| Growth model (brms) + SBC | Nov 15 | Done (SBC coverage 99% → posteriors not confirmatory) | Oct 27: added row (week 3 work pulled forward). `09 growth`: panel 992 player-halves, 283 players (OL 218, DL 224, WR 228, DB 244, TE 78 halves; ≥ 20 relevant snaps per half; tdi_z left out until stage 11). First fit (Appendix E formula and priors, Preregistration section 8 settings): not usable, 151 divergences (2%), max R-hat 1.025, min tail ESS 55, all but 4 in one chain where the 5-group SD of the time slope wandered to ~0.9 (a few-groups funnel). **Fixed Oct 27 (Preregistration deviation log):** half-normal(0, 0.25) prior on the position-group SDs (player SDs unchanged) + adapt_delta 0.99 → 0 divergences, max R-hat 1.003, min bulk/tail ESS 1305/2045, 2.9 min; chosen on diagnostics only (the prior alone left 1 divergence). P(t × ceiling > 0) = 0.74 is not reportable until SBC passes. SBC sizing with the fixed model: one refit 3.8 min on 4 cores (plus one compile per session) → 100 panels 6.3 h one at a time, 3.1 h two at a time (8 cores), 1.6 h four at a time: under 4 h locally in theory. Nov 9–10: tdi_z joined (stage 11); refit clean (0 divergences, R-hat ≤ 1.008): P(t×ceiling > 0) = 0.74, DL slope +0.23 [+0.07, +0.39], P(t×TDI > 0) = 0.39 (H5 null). The local SBC was killed by the login-node caps (4 cores / 6 GB; parallel compiles OOM), so it ran as one checkpointed Slurm node job (`Bash/06_SBC_Slurm.sh`, 1 h 44 m): **coverage 99/100, power 1.00** — 1 point outside the registered 90–98% band on the conservative side, so the hierarchical posteriors are shown as structure, not confirmatory evidence (Preregistration section 5) |
| Freeze 2026 predictions | Nov 22 | Done (Nov 9, 13 days early) | Nov 9: `pred_2026_2026-11-09.csv` committed (`c2715ee`, SHA-256 in the message): 241 players’ 2026 snap share + 51 DL pressures/game with 80% PIs, from brms share and pressure models fit on 2023→25 transitions only. Scored the same day on the 10 untouched-but-played weeks: share rank r = 0.63 (N = 241), DL pressures r = 0.43, coverage 73%/77% vs nominal 80%. Post-freeze window scores weekly |
| Mind layer + TDI | Nov 29 | Done (Nov 9, 20 days early) | `10_Mind_Layer.R`: shrunk motor, discipline, population resilience (DL burst_oe is HIGHER after an own penalty), college proxies (448 matched); `11_TDI_History.R`: 1,928 draftees (2013–22) → 160 team×group TDI cells + DL pressure variant (rank r with snap-share TDI −0.19); cohort player-season TDI joined to the growth and role panels |
| G2: H3 motor | Dec 1 | Done — **PASSED** (Nov 9, 22 days early) | P(motor > 0) = 0.951 ≥ 0.90 on 177 transitions (lognormal role model with ceiling, pick, current role and TDI controls; 0 divergences). Group-SD prior choice logged in Preregistration section 9 |
| Training twin + cards | Dec 13 | Done (Nov 9, 34 days early) | `12_Training_Twin.R`: 114 DL × 4 programs × 1,000 draws; capacities missing for agility-drill skippers filled with the DL median and flagged `cap_imputed`. Medians: power_first +0.08 pressures/100 via the burst chain (+0.44 total effect), agility_first saves the most 3-cone time (0.10 s), mind_first +3.4% role via H3. Card data in `Clean_Data/twin_cards.parquet`; F7 renders one card. Training ranges still to verify against the Appendix B reviews before the final writeup |
| G3: live 2026 test | Dec 15 | In progress | Freeze + scoring machinery done and run (see Freeze row); the G3 report is the post-freeze window (games after Nov 9), scored weekly with `13 score` and reported Dec 15 whatever it says |
| Writeup v1 | Dec 20 | In progress | Nov 9–10: full draft in `Document/Writeup_Draft.md` (~1,300 words) with final numbers for everything but G3; 8 figures rendered in `Output/Figures/` (F1 framework through F8 live-2026) with data twins; remaining: G3 result, training-range verification, trim + captions |
| Kaggle notebook | Dec 27 | In progress | Nov 9: source written (`Code/15_Kaggle_Notebook.qmd`, reduced scale, RUN_BAYES switch, repo-cloning setup); still to do: build the public external-data Kaggle dataset, upload, end-to-end run under 3 h |
| Submitted | Jan 4 | Not started |   |

## 11. Risks and contingencies

| Risk | Likelihood | Response |
|---|---|---|
| Small samples per position (power 26–49%) | High | Hierarchical pooling; large-N TDI history; DL as the pre-registered lead; report intervals, not just p-values |
| G1 fails in the final pipeline | Medium | Re-scope the headline to H2 + H6 (still this project); H1 becomes exploratory |
| Draft-capital or role confounding | High | Controls for pick, alignment and current role; within-player designs; LOCO validation |
| Regression-to-the-mean artefacts | Medium | Split-half design; simulation-based calibration |
| RL ghost miscalibrated | Medium | Acceptance test against the deterministic baseline; use the baseline for metrics if RL fails |
| torch or brms install problems on Kaggle | Medium | Notebook defaults to the committed model summaries (RUN_BAYES off); fallback lme4/mgcv; RL trains locally and the saved weights load on Kaggle |
| Competition-data leak (rules) | Low | Private chmod 700 folders; data git-ignored; no competition rows in public datasets |
| External data access (API limits, layout changes) | Medium | Cache with dates; CFBD Academic tier; check column names on each pull |
| Writeup over 2,000 words or 9 figures | Medium | Word budget per section; cut to DL if needed |
| Solo time crunch | Medium | Minimum viable submission by Dec 6 (H1 + H2 + ghost + one card); polish afterwards |
| Live 2026 results weak | Medium | Report honestly; pre-registration makes even a null credible |

## Appendix A. R packages

| Package | Purpose | Status on the laptop (Oct 23, 2026) |
|---|---|---|
| data.table 1.18.2.1, arrow 23.0.1.2, duckdb 1.5.2 | Fast data handling, Parquet | Installed |
| dplyr 1.2.0, tidyr 1.3.2, stringr | Wrangling, text | Installed |
| ggplot2 4.0.3, patchwork 1.3.2 | Figures | Installed |
| lme4 2.0.1, mgcv 1.9.4, boot 1.3.32 | Frequentist fallbacks, resampling | Installed |
| xgboost 3.2.1.1, lightgbm 4.6.0 | Context models | Installed |
| reticulate 1.45.0 | Optional Python bridge | Installed |
| brms + cmdstanr (+ CmdStan), posterior, bayesplot | Hierarchical Bayesian models | To install |
| torch (+ libtorch) | RL ghost | To install |
| nflreadr, nflplotR, cfbfastR, readxl | External data, logos | To install |
| targets, tarchetypes, crew, qs | Pipeline on local workers | To install |
| gganimate, renv, here, glue, fs | Animation, environment, paths | To install |

R version: 4.5.0 (laptop). Python 3.12 with PyTorch 2.4 is available on the laptop for the reference RL implementation (Appendix F).

## Appendix B. External data links and key references

- nflverse data releases: github.com/nflverse/nflverse-data/releases · R package: nflreadr.nflverse.com
- CollegeFootballData: collegefootballdata.com (API key: collegefootballdata.com/key; tiers: collegefootballdata.com/api-tiers) · R package cfbfastR
- Grinding the Mocks EDP file: grindingthemocks.substack.com/api/v1/file/f462a372-f620-416d-ae4a-215cdab9a505.xlsx
- NFL.com fifth-year option tracker for the 2023 first round: nfl.com/news (search 'fifth-year option tracker 2023')
- Meteostat: dev.meteostat.net (CC-BY 4.0)
- Northwestern Quest documentation: rcdsdocs.it.northwestern.edu (partitions, storage, GPUs, Slurm)
- Competition page: kaggle.com/competitions/nfl-big-data-bowl-2027

**Sports science and statistics references (verify exact values before citing numbers):**

- Morin J-B et al. (2021). Individual acceleration–speed profile in-situ. *Journal of Biomechanics*. (The capacity model.)
- Samozino P et al. (2016). A simple method for measuring force, velocity and power capabilities in sprint running. *Scand J Med Sci Sports*.
- Chang Y-H, Kram R (2007). Limitations to maximum running speed on flat curves. *Journal of Experimental Biology*. (Lateral grip.)
- Harper DJ, Kiely J (2018). Damaging nature of decelerations: do we adequately prepare players? *BMJ Open Sport Exerc Med*. (Braking.)
- Nimphius S et al. (2016). Change of direction deficit. *J Strength Cond Res*. (Technique gap idea.)
- Petrakos G, Morin J-B, Egan B (2016) and Alcaraz PE et al. (2018). Resisted sled sprint training reviews. *Sports Medicine*.
- Nygaard Falch H et al. (2019). Training forms and change-of-direction ability: meta-analysis. *Sports Medicine – Open*.
- Slimani M et al. (2016). Plyometric training in team sports: review. *Journal of Human Kinetics*.
- Taylor J et al. (2015). Repeated-sprint training: meta-analysis. *Sports Medicine*.
- Brown DJ, Fletcher D (2017). Psychological and psychosocial interventions and sport performance: meta-analysis. *Sports Medicine*.
- Farnell A (2023). False start? NFL penalties with and without crowds. *Journal of Sports Economics*.
- Benjamini Y, Hochberg Y (1995). Controlling the false discovery rate. *JRSS-B*.
- Talts S et al. (2018). Validating Bayesian inference algorithms with simulation-based calibration. *arXiv:1804.06788*.
- Schulman J et al. (2017). Proximal Policy Optimization algorithms. *arXiv:1707.06347*.

## Appendix C. Glossary

### C.1 Football

| Term | Meaning |
|---|---|
| Alignment (edge / interior / slot / wide) | Where a player lines up before the snap: outside or inside on the DL; near the middle (slot) or near the sideline (wide) for WR/CB |
| Combine | Annual pre-draft testing event in Indianapolis (drills, measurements, interviews) |
| Coverage (man / zone) | How defensive backs guard receivers: follow a man, or guard an area |
| Down | One of four tries to gain 10 yards |
| Draft, overall pick, UDFA | Annual selection of college players; pick number; undrafted free agent |
| Fifth-year option | A team's right to extend a first-round pick for a fifth season, decided in spring of year 3 |
| Get-off | Time from the snap until a defensive lineman moves across the line |
| Line of scrimmage | The line where the ball sits at the snap, separating offense and defense |
| Motor | Scouting term for effort and intensity on every play |
| Pass rush / pass protection | Defensive linemen attacking the QB / offensive linemen blocking them |
| Positions | QB quarterback; RB running back; WR wide receiver; TE tight end; OL offensive line (T tackle, G guard, C center); DL defensive line (DE end, DT tackle, NT nose tackle, OLB outside linebacker as edge rusher); LB linebacker; DB defensive back (CB cornerback, SS strong safety, FS free safety) |
| Pressure, sack, hurry | Forcing the QB to rush or move; tackling him behind the line; making him throw early |
| Pro Bowl, All-Pro | All-star selection; best-at-position honor |
| Route, separation, cushion | A receiver's planned path; distance to the nearest defender at the throw; pre-snap gap to his defender |
| Season types | PRE preseason; REG regular season; POST playoffs |
| Snap, snap share, start | A play; share of team plays on the field; being in the starting lineup |

### C.2 Statistics

| Term | Meaning |
|---|---|
| Bootstrap interval | Uncertainty range from resampling players with replacement many times |
| Confounder | A variable that affects both the predictor and the outcome (e.g., draft slot) |
| Correlation (r), Spearman | Strength of a relationship from −1 to +1; Spearman uses ranks, so outliers matter less |
| Empirical-Bayes shrinkage | Pulling noisy small-sample rates toward the group average |
| False-discovery rate (BH) | Correction for running many tests so that few 'discoveries' are flukes |
| Hierarchical (multilevel) Bayesian model | A model where players and position groups share information (partial pooling) and results are probabilities |
| Leave-one-class-out (LOCO) | Train on two draft classes, test on the third |
| Mediation | How much of an effect flows through an intermediate step (Combine → in-game burst → pressure) |
| Partial correlation | Correlation after removing control variables |
| Permutation test | Shuffle outcomes to see how often a result this strong appears by chance |
| Power | Chance a test detects a real effect of a given size |
| Pre-registration | Writing the exact test down before looking at the final results |
| Regression to the mean | Extreme measurements tend to be less extreme when re-measured |
| Reliability, split-half, Spearman–Brown | Agreement of a metric across odd and even games, scaled to full data; above ~0.7 means a stable trait |
| Simulation-based calibration (SBC) | Simulate data with a known answer and check the model recovers it |
| z-score | Value minus the group mean, divided by the group standard deviation |

### C.3 Machine learning

| Term | Meaning |
|---|---|
| Digital twin | A simulated copy of a player used to test 'what if' training scenarios |
| Ghost | A simulated runner with a player's exact physical capacity that runs a drill as fast as physics allows |
| Gradient boosting (xgboost) | Many small decision trees combined into an accurate predictor |
| Out-of-fold prediction | A prediction for a player from a model that never saw that player |
| Policy, state, action, reward | The agent's decision rule; what it observes; what it does; the score it tries to maximize |
| PPO | Proximal Policy Optimization, a standard, stable reinforcement-learning algorithm |
| Reinforcement learning (RL) | Learning by trial and error which actions maximize a reward |

### C.4 Tools, data sources and acronyms

| Term | Meaning |
|---|---|
| Allocation, partition (Quest) | Your account on the Northwestern cluster; a partition is a queue with a time limit (short, normal, long, gengpu) |
| API key | A personal password-like code that lets a program download data from a service (keep it in ~/.Renviron) |
| CC-BY, CC-BY-SA, CC BY-NC | Open licenses: reuse with attribution; same, plus derived data must keep the license; reuse for non-commercial purposes only |
| CFBD | CollegeFootballData.com, a public college-football statistics service (R package cfbfastR) |
| EDP | Expected Draft Position: where mock drafts and big boards expected a player to be picked (Grinding the Mocks) |
| EPA | Expected Points Added: how much a play changed the expected score |
| Job array (Slurm) | One job script launched as many numbered tasks that run in parallel |
| Kaggle Notebook / Writeup | The runnable public code page and the written submission page on Kaggle |
| NGS | NFL Next Gen Stats, the league's player-tracking system (source of get-off, separation, pressure probability) |
| nflverse / nflreadr | Open-source project and R package that publish NFL data (play-by-play, snaps, rosters) |
| Parquet | A fast, compressed file format for tables |
| PFR | Pro Football Reference, source of the snap counts and advanced stats that nflverse redistributes |
| renv | R package that records exact package versions so the code runs the same everywhere |
| Slurm | The job scheduler on Quest: you submit a script, it runs on a compute node when resources are free |
| targets, crew | R packages that run the pipeline as a dependency graph, with independent steps in parallel on local cores |
| TDI | Team Development Index (this project): how much more than expected a team's draftees grow |
| UDFA | Undrafted free agent: a player who signed with a team without being drafted |

## Appendix D. Competition rules that matter

- **External data and tools:** allowed if publicly available and equally accessible to all participants at no or minimal cost (Kaggle 'Reasonableness Standard'). A proprietary dataset costing more than a prize is not acceptable.
- **Data security:** competition data may be used only for the competition, non-commercial research and education. You must prevent anyone who has not accepted the rules from accessing it, and must not publish or redistribute it.
- **Submission:** one submission per team (hackathon rule); ≤ 2,000 words; fewer than 10 tables or figures; must use the player tracking data; attach a public Kaggle notebook; most code belongs in an appendix or the notebook.
- **Code sharing:** no private sharing outside the team; public sharing only on Kaggle forums or notebooks.
- **Winner license:** winning code must be released under an open-source (OSI-approved) license; winners provide a description of methods and may present to the sponsor.
- **Track:** Open Track (the University Track requires every member to be an undergraduate).

## Appendix E. Templates for later stages

These templates encode the design. Each is validated when its stage is first implemented, and the status tracker records the validation; the implemented scripts in `Code/` and `Bash/` supersede the template text where they differ. Function arguments of `crew`, `cfbfastR` and `pfr_advstats` columns can change between versions; check the help pages of the installed versions.

**Bash/01_Setup_Environment.sh**

```bash
#!/bin/bash
# 01_Setup_Environment.sh — one-time project setup per machine: R packages (renv), CmdStan, torch, folders, data permissions
# Runs:   the R block below (no Code/ script); re-run on a new machine or after renv.lock changes
# Where:  Quest login or analytics node (needs internet); on the laptop run the R block in an R session from the project root
# Run:    bash Bash/01_Setup_Environment.sh (from the project root)
module purge
module load R/4.5.1
cd /projects/p32731/BDB2027_Singhaal
mkdir -p Clean_Data/Models Output/Figures Output/Models Output/Boot Output/SBC Output/Predictions Log
chmod 700 Raw_Data Clean_Data Output   # competition data: readable only by the owner (Section 5.7)

Rscript - <<'EOF'
if (!requireNamespace("renv", quietly = TRUE)) install.packages("renv")
if (file.exists("renv.lock")) renv::restore() else renv::init(bare = TRUE)

pkgs <- c("data.table", "arrow", "duckdb", "readxl", "dplyr", "tidyr", "stringr", "ggplot2", "patchwork", "gganimate",
          "nflreadr", "nflplotR", "cfbfastR", "lme4", "mgcv", "xgboost", "brms", "posterior", "bayesplot",
          "targets", "tarchetypes", "crew", "torch", "qs", "here", "glue", "fs")
install.packages(setdiff(pkgs, rownames(installed.packages())))
install.packages("cmdstanr", repos = c("https://stan-dev.r-universe.dev", getOption("repos")))
cmdstanr::install_cmdstan(cores = 4)        # compiles CmdStan once (~10 min); needed by brms backend = "cmdstanr"
torch::install_torch()                      # downloads libtorch once; on a Quest GPU node this picks the CUDA build
targets::tar_config_set(store = "Clean_Data/Targets_Store")   # pipeline objects are processed data: keep them in Clean_Data
renv::snapshot()
EOF
```

**\_targets.R**

```r
# _targets.R — the whole pipeline as a dependency graph. Run: targets::tar_make(); inspect: targets::tar_visnetwork()
# Runs locally on crew local workers (laptop or an interactive Quest session). Jobs over 4 h locally are separate
# Slurm scripts in Bash/ (Blueprint 8.1); their result files in Clean_Data/ or Output/ are read here as inputs.
library(targets); library(tarchetypes)
tar_source("Code/Helpers")             # validated functions (Blueprint 7.4), sourced in their numbered order
tar_source(list.files("Code", pattern = "^(0[1-9]|1[0-3])_.*\\.R$", full.names = TRUE))   # stage functions: build_play_table(), extract_course(), ...
                                       # (stage run code sits under if (sys.nframe() == 0L), so sourcing does not run it)

controller <- crew::crew_controller_local(workers = 4)   # raise to the cores available on the machine in use

tar_option_set(packages = c("data.table", "arrow"), format = "qs", controller = controller, seed = 2027)

list(
  tar_target(raw_dir, "Raw_Data/NFL_Data"),
  tar_target(comp, read_competition(raw_dir)),                                       # 01
  tar_target(ct, prep_combine_tracking(comp$ctrack)),                                # 02
  tar_target(capacity, capacity_envelope(ct, comp$players)),                         # 02
  tar_target(seasons, 2023:2025),
  tar_target(kin, game_kinematics(file.path(raw_dir, sprintf("game_tracking_%d.csv", seasons))),
             pattern = map(seasons)),                                                # 03 (one job per season file)
  tar_target(plays, build_play_table(comp, kin, capacity)),                          # 04 context, motor, penalties
  tar_target(external, read_external_cache("Raw_Data/External_Data", "Clean_Data")),  # 05 (pulled on a login node)
  tar_target(player_tables, build_player_tables(plays)),                             # 06
  tar_target(drills, c("THREE_CONE_DRILL", "SHORT_SHUTTLE", "RUN_THE_HOOP_DRILL", "FOUR_BAG_AGILITY_DRILL",
                       "RUN_AND_CLUB_DRILL", "PASS_RUSH_DRILL")),
  tar_target(course, extract_course(ct, drills), pattern = map(drills), iteration = "list"),    # 07
  tar_target(ghost, train_ghost(course, seeds = 1:3), pattern = map(course), iteration = "list"),  # 08
  tar_target(tdi, team_development_index(external)),                                 # 11
  tar_target(mind, build_mind_layer(plays, player_tables, external)),                # 10
  tar_target(dev_models, fit_development_models(player_tables, capacity, ghost, mind, tdi)),  # 09
  tar_target(twin, simulate_training(ghost, dev_models, capacity)),                  # 12
  tar_target(pred_2026, freeze_predictions(dev_models, mind, tdi)),                  # 13
  tar_quarto(report, "Code/14_Figures.qmd")                                          # 14
)
```

**Code/05_External_Data.R**

```r
# 05_External_Data.R — public external data + ID crosswalk (run on a Quest login/analytics node; compute nodes may lack internet)
# Outputs: raw pulls, untouched, in Raw_Data/External_Data/; the crosswalk (built by code) in Clean_Data/
# 2026 embargo (Document/Preregistration.md): every pull stops at 2025 until the Nov 22 freeze; 2026 data (snap counts,
# PFR, rosters, play-by-play) are pulled only by 13_Validation_2026.R. The implemented script is Code/05_External_Data.R.
library(nflreadr); library(data.table); library(arrow)
stamp <- format(Sys.Date())
save_ext <- function(x, name) write_parquet(as.data.table(x), sprintf("Raw_Data/External_Data/%s_%s.parquet", name, stamp))   # as downloaded
save_clean <- function(x, name) write_parquet(as.data.table(x), sprintf("Clean_Data/%s_%s.parquet", name, stamp))             # built by code

# 1) ID crosswalk: competition nfl_id <-> gsis_id / pfr_id (players.nfl_id covers ~485/510; weekly rosters gsis_it_id the rest)
players_raw <- load_players(); save_ext(players_raw, "nflverse_players")
rosters <- rbindlist(lapply(2023:2025, function(y) as.data.table(load_rosters_weekly(y))), fill = TRUE)
players <- as.data.table(players_raw)[, .(gsis_id, nfl_id = suppressWarnings(as.integer(nfl_id)), pfr_id, display_name, draft_year)]
alt <- unique(rosters[!is.na(gsis_it_id), .(nfl_id = as.integer(gsis_it_id), gsis_id, pfr_id)])
xwalk <- unique(rbind(players[!is.na(nfl_id), .(nfl_id, gsis_id, pfr_id)], alt), by = "nfl_id")
save_clean(xwalk, "id_crosswalk")

# 2) NFL outcomes and context (nflverse; CC-BY 4.0 — attribute "data via nflverse")
save_ext(load_snap_counts(2013:2025), "snap_counts")                       # per game: offense_pct / defense_pct (PFR ids; from 2013)
save_ext(load_pfr_advstats(2018:2025, stat_type = "def", summary_level = "week"), "pfr_def_week")   # pressures, hurries, sacks
save_ext(load_schedules(2012:2025), "schedules")                           # head coaches, rest, roof, surface, temp, wind
save_ext(load_injuries(2023:2025), "injuries")
save_ext(load_depth_charts(2023:2025), "depth_charts")   # 2025: daily snapshots to Mar 2026; read dt <= Feb 8 2026
save_ext(load_rosters_weekly(2023:2025), "rosters_weekly")
save_ext(load_draft_picks(2012:2025), "draft_picks")                       # history for the Team Development Index
save_ext(load_participation(2023:2025), "participation")                   # pass rushers, coverage (FTN-sourced from 2023)
save_ext(load_ftn_charting(2023:2025), "ftn_charting")                     # CC-BY-SA 4.0: derived FTN tables stay share-alike

# 3) Expected Draft Position snapshots (pre/post Combine), keyed by nfl_id — Grinding the Mocks (public file)
edp_url <- "https://grindingthemocks.substack.com/api/v1/file/f462a372-f620-416d-ae4a-215cdab9a505.xlsx"
system(sprintf("curl -sL -A 'Mozilla/5.0' -o Raw_Data/External_Data/edp_%s.xlsx '%s'", stamp, edp_url))   # R's default agent gets 403
edp <- as.data.table(readxl::read_excel(sprintf("Raw_Data/External_Data/edp_%s.xlsx", stamp)))   # original .xlsx stays untouched

# 4) College data via cfbfastR (CollegeFootballData API). Free key: collegefootballdata.com/key — the Academic tier
#    (free with a .edu email) allows 3,000 calls/month. Put CFBD_API_KEY=... in ~/.Renviron, never in code.
library(cfbfastR)
rec   <- rbindlist(lapply(2016:2022, function(y) as.data.table(cfbd_recruiting_player(year = y))), fill = TRUE)
stats <- rbindlist(lapply(2019:2024, function(y) as.data.table(cfbd_stats_season_player(year = y))), fill = TRUE)
draft <- rbindlist(lapply(2023:2025, function(y) as.data.table(cfbd_draft_picks(year = y))), fill = TRUE)
save_ext(rec, "cfbd_recruiting"); save_ext(stats, "cfbd_season_stats"); save_ext(draft, "cfbd_draft")
# match college records to nfl_id by normalized name + college + draft year; review every non-exact match by hand;
# save the matched tables with save_clean() (Clean_Data/)
```

**Code/09_Development_Models.R**

```r
# 09_Development_Models.R — H1 (ceiling realization), H3 (mind -> role growth), simulation-based calibration
library(brms); library(data.table)

# panel: one row per player x season-half; t = seasons since rookie week 1 (0, 0.5, 1, 1.5, 2)
#   burst_z   context-adjusted in-game burst, z-scored within position group
#   burst_se  standard error of that half-season mean (sd / sqrt(plays))
#   ceiling_z combine explosiveness (z within group); motor_z rookie motor (half A); tdi_z team development index
growth_formula <- bf(
  burst_z | se(burst_se, sigma = TRUE) ~ 1 + t * (ceiling_z + motor_z + tdi_z + logpick_z) +
    (1 + t | nfl_id) + (1 + t + t:ceiling_z | grp))
priors <- c(prior(normal(0, 0.5), class = "b"), prior(student_t(3, 0, 0.5), class = "sd"),
            prior(normal(0, 0.25), class = "sd", group = "grp"),   # Oct 27 deviation: 5 groups need a tighter SD prior
            prior(lkj(2), class = "cor"), prior(exponential(2), class = "sigma"))
fit_growth <- brm(growth_formula, data = panel, family = student(), prior = priors,
                  chains = 4, cores = 4, iter = 3000, warmup = 1000, seed = 2027,
                  backend = "cmdstanr", control = list(adapt_delta = 0.99))   # Oct 27 deviation: 0.95 gave divergences
summary(fit_growth)                        # require R-hat < 1.01 and bulk/tail ESS > 400 for every parameter
hypothesis(fit_growth, "t:ceiling_z > 0")  # pooled H1 (posterior probability)
coef(fit_growth)$grp[, , "t:ceiling_z"]    # position-specific H1; DL is the lead, pre-registered test

# H3: does rookie motor predict next-season role (snaps per game) beyond current role, ceiling and draft slot?
role_formula <- bf(spg_next ~ log(spg_now) + motor_z + ceiling_z + logpick_z + tdi_z + (1 + motor_z | grp))
fit_role <- brm(role_formula, data = role_panel, family = lognormal(),
                prior = prior(normal(0, 0.5), class = "b"), chains = 4, cores = 4, seed = 2027, backend = "cmdstanr")
hypothesis(fit_role, "motor_z > 0")

# Simulation-based calibration (> 4 h locally, so the one planned Slurm job: Bash/04_SBC_Array.sh, sbc mode in Section 8.5)
simulate_panel <- function(panel, beta_t_ceiling = 0.25) {
  p <- copy(panel)
  u <- p[, .(u0 = rnorm(1, 0, 0.6), u1 = rnorm(1, 0, 0.3)), by = nfl_id]
  p <- merge(p, u, by = "nfl_id")
  p[, burst_z := u0 + (u1 + beta_t_ceiling * ceiling_z) * t + rnorm(.N, 0, burst_se)]
  p
}
# for each simulated panel: refit with update(fit_growth, newdata = sim, recompile = FALSE); record whether the
# 95% interval for t:ceiling_z covers beta_t_ceiling (target ~95%) and how often it excludes 0 (= power)
```

**Code/04_Context_Tables.R (expected-burst context model)**

```r
# context model in 04_Context_Tables.R — "burst over expected": remove what the situation explains, keep what the player adds
library(xgboost); library(data.table)
rush <- plays[grp == "DL" & !is.na(sack) & !is.na(burst)]
X <- model.matrix(~ lined_up_position + factor(down) + yards_to_go + offense_formation + receiver_alignment +
                    team_coverage_man_zone + factor(quarter) - 1, data = rush)
fold_id <- as.integer(factor(rush$nfl_id)) %% 5 + 1            # players never appear in both train and test folds
oof <- numeric(nrow(rush))
for (k in 1:5) {
  tr <- fold_id != k
  m <- xgb.train(params = list(objective = "reg:squarederror", eta = 0.05, max_depth = 4, subsample = 0.8,
                               colsample_bytree = 0.8), data = xgb.DMatrix(X[tr, ], label = rush$burst[tr]), nrounds = 400)
  oof[!tr] <- predict(m, xgb.DMatrix(X[!tr, ]))
}
rush[, burst_oe := burst - oof]                                 # out-of-fold residual = player effect + noise
# always compare with the simple baseline (subtracting the mean of the alignment x play-type cell, add_motor() style)
```

**Code/11_TDI_History.R**

```r
# 11_TDI_History.R — Team Development Index (TDI): how much more than expected a team's draftees grow, by position group
library(data.table); library(arrow)
picks <- as.data.table(read_parquet(Sys.glob("Raw_Data/External_Data/draft_picks_*.parquet")[1]))     # 2012-2025 drafts
snaps <- as.data.table(read_parquet(Sys.glob("Raw_Data/External_Data/snap_counts_*.parquet")[1]))     # 2012-2026 games
snaps[, share := pmax(fcoalesce(offense_pct, 0), fcoalesce(defense_pct, 0))]                 # fraction of team snaps
season_share <- snaps[game_type == "REG", .(share = mean(share)), by = .(pfr_player_id, season)]
x <- merge(picks[season <= 2022, .(pfr_player_id, draft_season = season, pick, team = nflreadr::clean_team_abbrs(team), position)],
           season_share, by = "pfr_player_id")
x[, yr := season - draft_season + 1L]
w <- dcast(x[yr %in% c(1L, 3L)], pfr_player_id + draft_season + team + pick + position ~ yr, value.var = "share")
setnames(w, c("1", "3"), c("share_y1", "share_y3"))
w[, pos_group := fcase(position %in% c("DE", "DT", "NT", "DL", "EDGE", "OLB"), "DL", position %in% c("T", "G", "C", "OL"), "OL",
                       position %in% c("CB", "S", "SS", "FS", "DB"), "DB", position == "WR", "WR", position == "TE", "TE", default = NA)]
w <- w[!is.na(pos_group)]
w[is.na(share_y3), share_y3 := 0]                                     # out of the league by year 3 counts as zero share
fit <- lm(share_y3 ~ share_y1 * pos_group + log(pick), data = w)    # league-wide expectation
w[, resid := share_y3 - predict(fit, w)]
tdi <- w[, .(tdi_raw = mean(resid), n = .N), by = .(team, pos_group)]
tdi[, tdi := tdi_raw * n / (n + 10)]                                 # empirical-Bayes style shrinkage toward 0
# DL variant: replace snap share with PFR pressures per pass-rush snap (2018+) for a production-based index
# Era variant: compute by head-coach tenure using schedules (home_coach / away_coach) to separate staff from franchise
write_parquet(tdi, "Clean_Data/tdi.parquet")
```

**Code/12_Training_Twin.R**

```r
# 12_Training_Twin.R — "digital twin" training simulator: what would each training program buy this player?
source("Code/Helpers/02_Ghost_Baseline.R")   # min_time_profile(); the RL ghost policy can replace it once calibrated

# Relative capacity gains for one 8-12 week block, as uniform ranges. PLACEHOLDERS: verify every range against
# the cited meta-analyses (Blueprint 6.8) before using them in the writeup.
programs <- list(
  speed_first   = list(S0 = c(0.01, 0.03), A0 = c(0.02, 0.05), Dmax = c(0.00, 0.02), Lmax = c(0.00, 0.02)),
  power_first   = list(S0 = c(0.00, 0.01), A0 = c(0.03, 0.06), Dmax = c(0.01, 0.03), Lmax = c(0.00, 0.02)),
  agility_first = list(S0 = c(0.00, 0.01), A0 = c(0.00, 0.02), Dmax = c(0.03, 0.08), Lmax = c(0.02, 0.06)))

simulate_program <- function(cap, prog, course, draws = 1000) {
  base <- min_time_profile(course, cap$S0, cap$A0, cap$Dmax, cap$Lmax)$time
  replicate(draws, {
    g <- vapply(prog, function(r) runif(1, r[1], r[2]), numeric(1))
    base - min_time_profile(course, cap$S0 * (1 + g[["S0"]]), cap$A0 * (1 + g[["A0"]]),
                            cap$Dmax * (1 + g[["Dmax"]]), cap$Lmax * (1 + g[["Lmax"]]))$time
  })
}
# Chain to football value with posterior draws from 09_Development_Models.R (H2):
#   drill-time gain -> change in explosiveness z -> change in in-game burst -> pressures per 100 pass rushes.
# A "mind_first" program (effort standards, conditioning, mental-skills work) acts on motor_z instead and is
# valued through the H3 role model. Team philosophy = weights over programs (e.g., a speed-first staff),
# so each player gets an expected gain under his own team's approach and under the best alternative.
# Output per player: a development card (Blueprint 6.8) with the top two levers and 50/80% ranges of expected gain.
```

**Code/13_Validation_2026.R**

```r
# 13_Validation_2026.R — score frozen predictions against the live 2026 season (re-run weekly)
library(data.table); library(nflreadr)
pred <- fread("Output/Predictions/predictions_frozen_2026-11-22.csv")   # frozen + timestamped commit BEFORE any scoring (Section 6.7h)
xw <- as.data.table(arrow::read_parquet(Sys.glob("Clean_Data/id_crosswalk_*.parquet")[1]))

snaps <- as.data.table(load_snap_counts(2026))[game_type == "REG"]
role26 <- snaps[, .(share26 = mean(pmax(fcoalesce(offense_pct, 0), fcoalesce(defense_pct, 0))), games = .N), by = pfr_player_id]
adv <- as.data.table(load_pfr_advstats(2026, stat_type = "def", summary_level = "week"))
# column names in pfr_advstats change occasionally: confirm the pressure column (e.g., "def_pressures") with names(adv)

obs <- merge(merge(pred, xw[, .(nfl_id, pfr_player_id = pfr_id)], by = "nfl_id"), role26, by = "pfr_player_id")
obs[, role_growth_obs := share26 - share25]                  # share25 from the 2025 snap counts
print(cor.test(obs$pred_role_growth, obs$role_growth_obs, method = "spearman"))
# also: calibration of predicted 80% intervals (share of players inside), and the same for DL pressure-rate growth
```

**Code/08_Ghost_RL.R (skeleton to port from Appendix F)**

```r
# 08_Ghost_RL.R — capacity-conditioned PPO ghost in torch for R (SKELETON to port from the validated Python
# reference in Appendix F; same environment, rewards and hyperparameters). Validate against Code/Helpers/02_Ghost_Baseline.R.
library(torch); torch_set_num_threads(2); torch_manual_seed(2027)

WP  <- torch_tensor(course$waypoints)            # (n_wp x 2) course from 07_Ghost_Environment.R
RAD <- torch_tensor(course$radius)               # tolerance per waypoint (touch gates <= 0.25 yd)
LO  <- torch_tensor(c(8.5, 6.0, 4.0, 4.5)); HI <- torch_tensor(c(12.5, 10.0, 9.0, 8.0))   # S0, A0, Dmax, Lmax ranges
DT  <- 0.05                                      # finer than tracking (0.1 s) so timing resolves capacity changes

policy <- nn_module(
  initialize = function(obs_dim = 12) {
    self$pi <- nn_sequential(nn_linear(obs_dim, 128), nn_tanh(), nn_linear(128, 128), nn_tanh(), nn_linear(128, 2))
    self$v  <- nn_sequential(nn_linear(obs_dim, 128), nn_tanh(), nn_linear(128, 128), nn_tanh(), nn_linear(128, 1))
    self$log_std <- nn_parameter(torch_full(2, -0.5))
  },
  dist = function(o) distr_normal(self$pi(o), torch_exp(self$log_std))
)

env_step <- function(s, a) {
  # s: list(pos, vel, k, t, cap) as tensors over N parallel runners. Physics per step (Blueprint 6.2 d):
  #  1) commanded accel = clamp(a, -1, 1) * 10 yd/s^2, split into tangential and lateral parts
  #  2) tangential: propulsion <= A0 * (1 - v / S0); braking >= -Dmax.  lateral: |a_lat| <= Lmax
  #  3) v <- v + a_eff * DT (cap |v| <= S0); pos <- pos + v * DT; t <- t + DT
  #  4) reward = -DT + (previous distance - new distance to the current waypoint) + 0.5 per waypoint hit + 5 on finish
  #  5) a waypoint is hit when distance < RAD[k]; touch gates also require speed < 1 yd/s (forces a real stop/turn)
  #  6) episode ends at the finish line (crossing time interpolated within the step) or after 15 s
  stop("port from Appendix F (Python reference implementation)")
}

# PPO loop (identical to the reference): 512 envs x 64 steps per update, GAE(gamma = 0.99, lambda = 0.95),
# 4 epochs, minibatch 4096, clip 0.2, Adam lr 3e-4, value coef 0.5, entropy coef 5e-4, grad-norm clip 0.5,
# about 800 updates (about 26M steps). Capacity vectors are re-sampled uniformly in [LO, HI] for every episode.
# Evaluation: deterministic action = policy mean; ghost time for each player's own capacity; gap = actual - ghost.
# Acceptance: ghost time within 0.1 s of min_time_profile() on the same course for 20 random capacities, and
# monotone (more capacity never slower). Save weights with torch_save() and publish them as a model artifact.
```

## Appendix F. Reference RL implementation (Python, validated)

This PyTorch program trained the capacity-conditioned 3-cone ghost in 331 seconds on 2 CPU threads (788 updates, 25.8 million steps, about 99.8% completion). It is the exact reference for the R port (`Code/08_Ghost_RL.R`); it lives in this appendix only and is not a project script. The R version must reproduce its learning curve (mean completion time about 6.4 s after 3 minutes) and then pass the calibration rules in Section 6.2d.

**ppo_reference.py**

```python
# ppo_reference.py — validated reference implementation (PyTorch). Trained in 331 s on 2 CPU threads:
# 788 updates, 25.8M steps, ~99.8% completion, mean completion 6.35 s over random capacities.
import torch, torch.nn as nn, time
torch.set_num_threads(2); torch.manual_seed(0)
WP = torch.tensor([[2.93,0.25],[1.10,0.18],[2.69,-0.28],[3.49,-0.76],[4.08,-1.54],[4.42,-2.53],[4.58,-3.60],[4.64,-4.60],
                   [4.92,-5.52],[5.34,-4.85],[5.41,-4.10],[5.32,-3.19],[4.94,-2.24],[4.27,-1.35],[3.36,-0.63],[2.21,-0.07],
                   [0.91,0.30],[-0.30,0.35]])          # 3-cone course (yards, start-centred) from the median human path
NW = len(WP); RAD = torch.full((NW,), 0.40); RAD[0] = 0.30; RAD[1] = 0.30; RAD[-1] = 0.60
LO = torch.tensor([8.5, 6.0, 4.0, 4.5]); HI = torch.tensor([12.5, 10.0, 9.0, 8.0])   # S0, A0, Dmax, Lmax
DT, TMAX = 0.1, 150

class Env:
    def __init__(s, n):
        s.n = n; s.pos = torch.zeros(n, 2); s.vel = torch.zeros(n, 2); s.k = torch.zeros(n, dtype=torch.long)
        s.t = torch.zeros(n); s.cap = s.samp(n); s.prevd = s.dist()
    def samp(s, m): return LO + (HI - LO) * torch.rand(m, 4)
    def dist(s): return (WP[s.k.clamp(max=NW-1)] - s.pos).norm(dim=1)
    def reset(s, idx, cap=None):
        s.pos[idx] = 0; s.vel[idx] = 0; s.k[idx] = 0; s.t[idx] = 0
        s.cap[idx] = s.samp(len(idx)) if cap is None else cap; s.prevd[idx] = s.dist()[idx]
    def obs(s):
        k = s.k.clamp(max=NW-1); k2 = (s.k + 1).clamp(max=NW-1)
        return torch.cat([(WP[k]-s.pos)/3, (WP[k2]-s.pos)/3, s.vel/8, s.vel.norm(dim=1, keepdim=True)/8,
                          (s.k.float()/NW).unsqueeze(1), (s.cap-LO)/(HI-LO)*2-1], 1)
    def step(s, a):
        S0, A0, Dm, Lm = s.cap.T; acmd = a.clamp(-1, 1) * 10.0; sp = s.vel.norm(dim=1); mv = (sp > 0.3).unsqueeze(1)
        vh = torch.where(mv, s.vel / sp.clamp(min=1e-6).unsqueeze(1), torch.zeros_like(s.vel))
        at = (acmd * vh).sum(1); an = acmd - at.unsqueeze(1) * vh
        at = torch.where(at > 0, torch.minimum(at, A0 * (1 - sp / S0).clamp(min=0)), torch.maximum(at, -Dm))
        ann = an.norm(dim=1); an = an * torch.where(ann > Lm, Lm / ann.clamp(min=1e-6), torch.ones_like(ann)).unsqueeze(1)
        am = acmd.norm(dim=1); free = acmd * torch.where(am > A0, A0 / am.clamp(min=1e-6), torch.ones_like(am)).unsqueeze(1)
        ae = torch.where(mv, at.unsqueeze(1) * vh + an, free)
        s.vel = s.vel + ae * DT; sp2 = s.vel.norm(dim=1)
        s.vel = s.vel * torch.where(sp2 > S0, S0 / sp2.clamp(min=1e-6), torch.ones_like(sp2)).unsqueeze(1)
        s.pos = s.pos + s.vel * DT; s.t += DT
        d = s.dist(); r = -DT + (s.prevd - d); hit = d < RAD[s.k.clamp(max=NW-1)]
        r = r + 0.5 * hit.float(); s.k = s.k + hit.long()
        ok = s.k >= NW; r = r + 5.0 * ok.float(); done = ok | (s.t >= TMAX * DT - 1e-6); s.prevd = s.dist()
        return r, done, ok

class AC(nn.Module):
    def __init__(s, od=12):
        super().__init__()
        s.pi = nn.Sequential(nn.Linear(od, 128), nn.Tanh(), nn.Linear(128, 128), nn.Tanh(), nn.Linear(128, 2))
        s.v = nn.Sequential(nn.Linear(od, 128), nn.Tanh(), nn.Linear(128, 128), nn.Tanh(), nn.Linear(128, 1))
        s.ls = nn.Parameter(torch.full((2,), -0.5))
    def d(s, o): return torch.distributions.Normal(s.pi(o), s.ls.exp())

N, T, GAM, LAM = 512, 64, 0.99, 0.95
env = Env(N); ac = AC(); opt = torch.optim.Adam(ac.parameters(), lr=3e-4); T0 = time.time()
while time.time() - T0 < 330:
    O, A, LP, R, D, V = [], [], [], [], [], []
    for t in range(T):
        o = env.obs()
        with torch.no_grad(): dd = ac.d(o); a = dd.sample(); lp = dd.log_prob(a).sum(1); v = ac.v(o).squeeze(1)
        r, done, ok = env.step(a)
        O.append(o); A.append(a); LP.append(lp); R.append(r); D.append(done.float()); V.append(v)
        if done.any(): env.reset(done.nonzero().squeeze(1))
    with torch.no_grad(): V.append(ac.v(env.obs()).squeeze(1))
    adv = torch.zeros(T, N); g = torch.zeros(N)
    for t in reversed(range(T)):
        delta = R[t] + GAM * V[t+1] * (1 - D[t]) - V[t]; g = delta + GAM * LAM * (1 - D[t]) * g; adv[t] = g
    ret = adv + torch.stack(V[:-1]); O = torch.cat(O); A = torch.cat(A); LP = torch.cat(LP)
    ADV = adv.reshape(-1); RET = ret.reshape(-1); ADV = (ADV - ADV.mean()) / (ADV.std() + 1e-8)
    for ep in range(4):
        perm = torch.randperm(len(O))
        for i in range(0, len(O), 4096):
            b = perm[i:i+4096]; dd = ac.d(O[b]); ratio = (dd.log_prob(A[b]).sum(1) - LP[b]).exp()
            pl = -torch.min(ratio * ADV[b], ratio.clamp(0.8, 1.2) * ADV[b]).mean()
            vl = ((ac.v(O[b]).squeeze(1) - RET[b]) ** 2).mean()
            loss = pl + 0.5 * vl - 0.0005 * dd.entropy().sum(1).mean()
            opt.zero_grad(); loss.backward(); nn.utils.clip_grad_norm_(ac.parameters(), 0.5); opt.step()

def ghost(cap):   # deterministic evaluation for one capacity vector (S0, A0, Dmax, Lmax)
    e = Env(1); e.reset(torch.tensor([0]), cap.unsqueeze(0))
    for t in range(TMAX):
        with torch.no_grad(): a = ac.pi(e.obs())
        r, done, ok = e.step(a)
        if done[0]: return float(e.t[0]) if ok[0] else None
print(ghost(torch.tensor([10.5, 8.0, 6.5, 6.2])))   # ~6.2 s (needs calibration: see Blueprint 6.2 d)
```
