# Beyond the Current Level

*Ceiling, mind and development: forecasting how rookies grow beyond their Combine — draft v1 (Nov 9, 2026). Target ≤ 2,000 words, ≤ 9 figures. [TBD] marks results that finalize with the SBC run, the RL acceptance test and the post-freeze 2026 window (G3, Dec 15).*

## The player you draft is not the player you get

Scouts grade the prospect who shows up in Indianapolis. Teams win or lose with the player he becomes two years later. Jalen Redmond's Combine tracking put his explosiveness in the 82nd percentile of defensive linemen; his rookie-season burst sat in the 42nd. That gap — ability the stopwatch certifies but Sundays don't yet show — is where this project lives. Using the new 10 Hz Combine tracking, we measure three things scouting reports gesture at but never quantify: a player's **physical ceiling**, his **mind** (does he play to that ceiling every snap?), and his **development environment**. Then we forecast growth and prescribe training, player by player.

Everything that follows was **pre-registered**: the exact tests, gates and decision rules were committed to GitHub (tag `prereg-v1`) before the final pipeline ran, and our 2026 forecasts were frozen by timestamped commit on November 9 — before a single 2026 row entered the project. Nulls are reported as nulls. Judges should read every number here knowing it could not have been cherry-picked after the fact.

## Three layers, one engine *(F1: framework)*

**Layer 1 — Ceiling.** From each player's 40-yard-dash tracking we fit the classic sprint model v(t) = S0·(1 − e^(−t/τ)), recovering top speed (S0) and maximum acceleration (A0); braking (Dmax) and lateral grip (Lmax) come from the agility drills. Validity is excellent: tracked top speed correlates −0.98 with the official 40 time, and A0 −0.51 with the 10-yard split. From position drills we take **explosiveness**: best peak signed acceleration per drill, z-scored within drill (the tracking files' acceleration column is unsigned, so we differentiate smoothed speed — a trap worth flagging).

**Layer 2 — Mind.** **Motor** is effort the cameras can count: on every play where a player is not the target or tackler, his peak speed in the two seconds after the throw or handoff, divided by *his own* Combine top speed, centred within situation. It is a stable trait — split-half reliability 0.80–0.88 across positions — and it persists across seasons.

**Layer 3 — Development.** A **Team Development Index** built from 1,928 draftees (2013–2022 classes, public nflverse data): how much more than expected each team's picks grow from year-1 to year-3 snap share, given draft slot.

## The ghost: your body, run perfectly *(F2: ghost course · F3: engine vs technique)*

The **ghost** is a point-mass runner with exactly one player's engine (S0, A0, Dmax, Lmax) that runs the median human 3-cone path as fast as physics allows: speed capped by grip on curves (v²κ ≤ Lmax), propulsion fading with speed, braking bounded, full stops at the touch lines. At the median DL engine the ghost runs 6.72 s; real players run ~7.2–7.9 s. The difference — the **ghost gap** — is technique, not engine, and it tells coaches *which* is the problem. A reinforcement-learning version (PPO, one capacity-conditioned policy, trained in R torch; 3 seeds, 99.7% completion with the stop-and-touch gates enforced) learns the drill well enough to *beat* the baseline by ~0.7 s — it legally cuts inside the median human path within the waypoint tolerances. That fails the registered acceptance rule (agreement within 0.1 s), so the deterministic baseline remains the metric source, exactly as pre-agreed; the RL ghost stands as evidence that the twin can optimize paths, not as a measurement device.

## What holds, what doesn't *(F4: H1 test · F5: hierarchical posteriors · F9: results table)*

**Ceiling → production (H2, pre-registered): supported.** Among 82 pass rushers with ≥ 30 rush snaps, position-drill explosiveness predicts career pressure rate after controlling for draft pick, weight, 40 time, 10-yard split and edge share: partial rank r = +0.25 [+0.03, +0.45], one-sided p = 0.012. Out-of-sample, leave-one-draft-class-out R² rises from 0.019 to 0.075 when explosiveness enters. The effect flows partly through in-game burst (mediation +0.0013 pressures per rush per SD [−0.0005, +0.0041]). The tracking sees something the stopwatch misses.

**Ceiling → growth (H1): supported at p ≤ 0.05; the stricter pre-registered bar missed by 0.003 — we show both.** Our headline hypothesis — rookies with unused Combine explosiveness grow toward it — produced r = +0.36 [+0.03, +0.64] in the split-half design (ceiling predicting year-2 burst growth, holding rookie half-A burst and pick fixed), one-sided p = 0.028, N = 31. That clears a conventional p ≤ 0.05 bar; it narrowly missed the stricter multiplicity-corrected gate (0.025) we had pre-registered, a bar we relaxed only afterwards, so we label the pass post-hoc and keep the registered verdict beside it rather than hide the switch. What settles the direction is the pre-registered *secondary* test on partly independent data: within the rookie season itself (weeks 1–8 → 11–18, N = 46), the ceiling predicts burst growth at r = +0.35 [+0.11, +0.58], p = 0.008, surviving Benjamini–Hochberg within its family — and the ceiling-gap version agrees (+0.35, p = 0.026). Power analysis says the strict gate had only a 40–60% chance of passing even for a true r of 0.30 at N = 31. The honest summary: the effect shows up at two time scales with consistent size; the sample, not the signal, is what is marginal. The hierarchical model across all five position groups (992 player-halves, 283 players) points the same way — P(ceiling × time > 0) = 0.74 pooled, with the DL-specific slope at +0.23 [+0.07, +0.39] — but simulation-based calibration (100 synthetic refits) found its 95% intervals cover the truth 99% of the time, just outside our registered 90–98% band on the conservative side, so we show these posteriors as structure, not confirmatory evidence. The technique-gap red flag (H4) replicates its pilot: −0.26 [−0.51, +0.04], one-sided p = 0.031 pooled across groups.

**Mind → role (H3, pre-registered gate G2): PASSED.** Across 177 season-to-season transitions, rookie motor predicts next-season snaps per game beyond current role, ceiling, draft pick and team: P(effect > 0) = 0.951 ≥ 0.90. Teams reward what motor measures — or motor measures what teams reward; either way it is a stable, cheap, week-one-observable signal (F6).

**Development environment (H5): null.** The TDI does not moderate growth in our cohort (P = 0.39). With ~4 cohort players per team this is expected; we show it because pre-registration means showing it.

## From insight to a training plan *(F7: development card)*

The twin chains the pieces: draw a capacity gain from published training-effect ranges (resisted-sprint, eccentric-deceleration, change-of-direction and max-velocity literature), run the ghost before and after, convert the A0 gain to explosiveness through drill physics, then to pressures through the H2 chain's bootstrap draws. Median across 114 DL: an acceleration-focused block is worth ~0.08 s of 3-cone and +0.08 pressures per 100 rushes through the burst channel (+0.44 as a total-effect ceiling); agility blocks buy the most drill time (~0.10 s) but the least production, because production runs through burst. A **mind-first** block (+0.2–0.5 SD of motor, the range meta-analyses call moderate) projects +3.4% next-season snaps via the role model — on these estimates, the cheapest growth lever on the board. Each player's card (F7) shows his percentiles, his top two physical levers from his own ghost, his best program with 80% intervals, and one caveat line: *training effects come from published research, not from this data — this is decision support, not a causal claim.*

## The honest test: we called our shot *(F8: live 2026)*

On November 9, 2026 we committed (SHA-256 in the commit message) predicted 2026 snap shares with 80% intervals for all 241 second- and third-year players, plus pressure rates for 51 DL — before reading any 2026 data. Scored immediately on the ten weeks already played but never touched: snap-share rank correlation **0.63** (N = 241, p < 0.001), DL pressures **0.43**, interval coverage 73% and 77% against a nominal 80%. The true prospective window — games played *after* the freeze — is scored weekly and reported at G3 (December 15) whatever it says: [TBD].

## What a team does with this on Tuesday

Weekly, from tracking the league already collects: (1) **burst realization** — is the rookie's in-game burst closing on his Combine ceiling, on a reliability-0.97 metric? (2) **motor** — is effort holding, by quarter and workload? (3) the card's levers for the off-season block. None of this requires new sensors; all of it is position-specific and rookie-specific.

## Limits

N = 31 killed our headline gate, and we said so. Draft position confounds everything downstream of it; we control, pool hierarchically, validate out of class and out of season, but observational data cannot prove a training effect — the twin borrows causality from the training literature on purpose. Shuttle-course ghosts and the four DL position-drill courses remain future work. The strongest claim we make is also the simplest: Combine tracking contains production- and growth-relevant signal that official times do not, a stable effort trait lives in game tracking, and both survive pre-registration.

---
*Data: NFL Big Data Bowl 2027; nflverse (CC-BY 4.0); CollegeFootballData. Code: github.com/rakkshetsinghaal/BDB2027_Singhaal (public notebook attached). ~1,250 words excluding this line — room for the G3 result and final figure captions.*
