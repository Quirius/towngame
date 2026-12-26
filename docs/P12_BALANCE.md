# P12 - Pre-M3 balance packet (0.12.0)

Owner-approved balance decisions 1-8 (2026-12-26) after the owner's Android
playtest of P11 (July 1257: 384 people, 13,297 Food, +302 Food a month,
projected 424 LP for a first run). The [accepted design revision](TOWNGAME_DESIGN.md#accepted-revision--balance-pass-p12)
records the decisions; this document owns the P12 rules, coefficients,
architecture, verification and calibration procedure.

**Status: implemented, calibrated, independently verified and delivered for Windows and Android. Owner accepted P12 as the provisional balance baseline on 2026-12-26 and will return with further balance feedback. Physical challenge completion and on-device replay were not explicitly reported.**
Only the Measured section reports results. Every coefficient is provisional.

## Scope at a glance

| Decision | P12 rule (P12 runs only) | Where |
| --- | --- | --- |
| 1 Systemic pressure, finite storage | Food, Stone and Wood have capacity; the whole month is used first, only what is above capacity at closing is lost and shown. No spoilage, no maintenance, no Coin cap, no direct Unrest or timed end. | `domain/p12_rules.gd` |
| 2 Logging camp, rising costs | Five kinds; tier cost growth per built or open building of the kind, locked at commission; no count limit. | `domain/p12_rules.gd`, `domain/p12_town.gd` |
| 3 Housing target | Homes for the people plus this month's immigration openings (0/3/6), at most 2 a month, from healthy free adults after cover. | `P12Rules.allocate_housing` |
| 4 Cover for the sick | Per-month cover requests per job, project and the same-month commission, applied from the healthy idle pool in a fixed order, never above the sick or the places. | `P12Rules.allocate_cover` |
| 5 Taxes | Coin from work: per 100 working adults plus a smaller rate per 100 healthy adults not working; the sick pay nothing. High and Very high keep a persistent pressure burden; Very high also erodes Legitimacy. | `domain/p12_policy.gd` |
| 6 Crises | Same protocol as P8, new curve: rare in year 1, regular by years 3-4, frequent and overlapping from year 5; harsher and longer with time. | `domain/p12_crises.gd` |
| 7 Score and LP | Milestones (sustained residents, staffed production places, once each) plus diminishing survival rewards (years 1-12). LP stays floor(score / 100). | `domain/p12_score.gd` |
| 8 Versioning | New P12 Normal and Sick harvest slots, own saves, records and profile; P1-P11 rules, saves, scenes, routes and pins unchanged; P11 Legacy Normal in the Archive. | `app/`, `persistence/`, `ui/` |

## Rules

### Storage (decision 1)

- `capacity[r] = storage_base[r] + sum(stores built x storage_bonus[r])` for Food,
  Stone and Wood, from the buildings at the month's opening (a store finished this
  month adds room from the next month).
- Ledger per resource: `closing = opening + background + production + tax_income -
  household top-up - project upfront - project work - housing - overflow_lost`.
  The month's production pays the month's needs, homes and projects first; only
  `max(0, available at closing - capacity)` is lost. Coin is never capped.
- Nothing spoils and no building costs anything per month. An opening above
  capacity is invalid (no silent over-cap).
- Forecast, Overview chips, Economy and the Last month report show capacity,
  stock after the Seal and the exact loss; a full store is a warning.

### Projects and costs (decision 2)

Tier `k` = completed plus open projects of the same kind at commission.
`upfront[r] = ceil(base[r] x (100 + growth x k) / 100)` and
`work units = ceil(base units x (100 + growth x k) / 100)`; the per-unit cost is the
kind's fixed unit cost. The tier and work units are saved on the project and never
change. One action point per commission, priority, ahead-of-households override,
pause, cancellation without refund and the P4 allocation order are unchanged.
Eligibility needs the tier's whole upfront cost in the opening stock.

### Housing (decision 3)

`openings` = this month's immigration limit (Closed 0, Controlled 3, Welcoming 6).
`desired = min(2, max(0, ceil((people + openings) / 4) - homes))`. Homes take 3
healthy free adults each (after cover) and 2 Stone + 4 Wood, at P4's housing step
(after household needs, before normal projects), so the household-needs override
still applies. Closed only repairs overcrowding. Immigration is P3's: newcomers
arrive only after a fully supplied month into actual spare homes.

### Cover for the sick (decision 4)

Absent adults are split over every role exactly as in P8 (`P4Rules.absent_shares`,
largest remainder over jobs, projects, the new commission and the free adults).
Choices `cover_<job>`, `<project>_cover`, `commission_cover` (0 by default every
month, never inherited) request cover. In the fixed order food, stone, wood,
projects by id, commission: `applied = min(requested, sick in the role, healthy free
adults left)`. Effective staff = planned - sick + applied, never above the planned
workers, so never above the places. Unused requests return to the free adults,
who then build homes. Standing assignments never change. Example: 30 food places,
3 sick, 3 healthy free adults covering: 30 working.

### Taxes (decision 5)

At closing `tax = floor((working x work_rate + not working x idle_rate) / 100)`:
working = job staff actually working (healthy + cover) + project work units actually
done + adults building homes; not working = the other healthy adults (stalled or
paused project workers, unused cover, idle). The sick pay nothing; each adult counts
once.

| Stance | Work rate | Idle rate | Top-up | Lasting burden | Legitimacy |
| --- | --- | --- | --- | --- | --- |
| Very low | 8 | 2 | 80 % | 0 | 0 |
| Low | 14 | 3 | 90 % | 0 | 0 |
| Normal | 20 | 5 | 100 % | 0 | 0 |
| High | 30 | 7 | 110 % | +10 | 0 |
| Very high | 40 | 9 | 120 % | +20 | -2 a month |

The P9 cooldown, expectations and transition shock are unchanged. Lasting need (P12
only, from real shortages): in a month with unmet food or heating, `need = min(40, 5 x
earlier consecutive hardship months)` is added to the hardship (0 in a fully supplied
month, which also resets the streak; no time or tax dependence). Lingering hardship
(calibration 2): `memory = max(0, Unrest before - burden - grievance)`, `linger =
floor(memory x 60 / 100)`, and the lasting need is `max(need, linger)` in every month,
so one prosperous month does not wipe remembered hardship and a shortage soon after a
recovery starts from it; it adds nothing to Unrest explained only by the tax stance
and is saved in `need_pressure`. Pressure target = `min(100, P7 hardship target +
max(need, linger) + P9 grievance + burden)`; Unrest still moves at most +10 / -6. The burden never fades, so High keeps Unrest around 10 and Very high
around 20 even after expectations adapt, and Very high loses 1 Legitimacy net even
in fully supplied months. The overthrow risk stays exactly 0 below Unrest 80, so no
stance alone forces an overthrow; with shortages the burden adds to the hardship
target (example: half the food short gives 50, plus High 10 = 60). Very high stays
useful as a short emergency treasury measure. The opening (Normal) earns 4 Coin in
March 1250 (19 working, 5 not).

### Crises (decision 6)

P8 protocol unchanged (three kinds, one of each, fixed severity, hidden duration
shown as a range, nine bounded draws per Seal on the slot's own event stream
`(1250, 12)`, no Unrest of their own).

Rules id `p12_crises_v2` (Stage C, calibration 2); formulas as in the
`domain/p12_crises.gd` header (p = months since March 1250):

- `chance bp = min(6000, (40 + 5p + floor(p^2 / 3)) x season weight % x (100 +
  vulnerability %) / 10000)`. Per kind and month, before season and vulnerability:
  about 6.5 % in year 4, 15 % in year 6, 28 % in year 8.
- Severity: extreme if `roll < clamp((p - 12) x 75, 0, 7000)`, severe if `roll <
  min(8500, 1500 + 60p)`, else moderate.
- Duration: `low + roll x (high - low + 1) / 10000` from drought 3-6, storms 3-5,
  epidemic 2-4, with `low + min(2, floor(p / 48))` and `high + min(6, floor(p / 18))`.
- Effects, fixed at the crisis start from its severity and start pressure p (known for
  the whole crisis). Below p 36: drought keeps 65/45/30 % of food job output, storms
  60/40/25 % of wood job output, an epidemic keeps 15/25/30 % of adults sick.
  Drought and storms keep `EFFECT_PCT - HARSH_CUT x min(4, floor(max(0, p - 24) /
  12))` (cuts drought 3/5/5, storms 3/5/4); an epidemic adds `LATE_ADD x min(5,
  floor(max(0, p - 60) / 12))` sick (2/3/4). Year 7+: drought 53/25/10 %, storms
  48/20/9 %; year 10+: epidemic 25/40/50 % sick. The Sick harvest epidemic (October
  1253, p 43) stays exactly 30 %.
- Calibration revision 1 (after the first 12-run log: naive 14.9 years, adaptive and
  max_legacy at the 20-year horizon): chance `3p + p^2/5` -> `5p + p^2/3`, extreme
  from p 24 x 60 (cap 6000) -> p 12 x 75 (cap 7000), moderate/severe epidemics
  10/20 -> 15/25, plus the lasting need. Calibration 2 (Stage C): effects growing
  with the start pressure, longer durations as above, and the lingering hardship.

With finite storage a town cannot buffer years of crises, so early winter
preparation matters and years 5-7 need active adaptation; a small stable town with
closed immigration still meets the same growing crises and stays a valid choice.

### Score and Legacy (decision 7)

Rules id `p12_score_v2` (final scoring pass):

- Only a survived Seal scores; an overthrown month scores 0 and claims nothing.
- Fully supplied month: food and heating needs fully met and the opening homes
  (`residents_per_unit x housing_units`) hold the opening population. Any other
  survived month is a hardship month: it scores 0, still counts as survived (the
  score block keeps both `survived` and `supplied`), and never takes back points
  already earned. No reward for unmet household need or overcrowding.
- Survival: the fully supplied month that makes `supplied = 12y` pays 100, 90, 80,
  70, 60, 50, 40, 30, 25, 20, 15, 10 for years 1-12, then nothing (at most 590).
  Supplied months need not be consecutive.
- Milestones, once per run (claimed ids are saved, so cycling or losing and
  regaining never pays again). Sustained value = the lowest of the last three
  survived months, where a hardship month enters the window as 0, so each
  milestone needs three consecutive fully supplied months.
- Chronicle rows carry `supplied`; validation checks it against the row's needs and
  homes, rebuilds the supplied count before the rows from the saved counter (so folded
  history is covered), checks every row's survival points against it, refuses
  milestones in hardship rows and checks survived months against the score.
  - Residents (opening population): 50, 75, 100, 150, 200, 300, 400, 600, 800, 1000
    for 30, 40, 50, 60, 70, 80, 90, 100, 110, 120 points (750).
  - Staffed production places (job workers who actually worked; empty places and the
    sick never count): 24, 36, 50, 70, 100, 140, 200, 280, 400 for 20 ... 100 points
    (540).
- Maximum 1,880 points per run, so at most 18 LP. Award = floor(final score / 100),
  once per run id, only for an actual overthrow of P12 Normal; abandonment forfeits;
  the Sick harvest is practice with no record and no LP. No minimum floor.
- Provisional pacing (to be calibrated, not a guarantee or floor): beginner 2-3 years
  about 2-4 LP; a good first run of 4-6 years about 5-9 LP; a maxed-Legacy expert of
  8-10 years about 12-15 LP; exceptional 12+ years about 15-18 LP.

### Legacy profile (decision 7, "as appropriate")

P12 uses its own profile and records (`user://towngame/p12/profile`, `records`). The
P11 profile, its balance, ranks, records and run stay exactly as saved and keep
working in Archive > Legacy Normal; nothing is imported, so no old-rule run can earn
P12 Legacy Points. **Owner decision point:** if the owner wants the P11 balance or
ranks carried into P12 once, that is a separate, explicit one-time import to approve
(not implemented).

## Opening and coefficients

P12 Normal opens in March 1250 (same calendar, Unrest 10, Legitimacy 60, Normal /
Full / Controlled): 40 people (24 adults) in 10 homes, Coin 40, Food 60, Stone 24,
Wood 30; jobs Food 10, Stone 2, Wood 4 (two more on food than P4, because the need is
higher). The default plan feeds and heats March.

| Coefficient | Value |
| --- | --- |
| Food need / heating need per 100 people | 45 / 10 (heating x season) |
| Output per worker | Food 2 (x season, x drought), Wood 2 (x storms), Stone 1 |
| Base job places | Food 30, Stone 30, Wood 40 |
| Base storage | Food 150, Stone 120, Wood 120 |
| Background Coin | 0 (taxes only) |
| Homes | 2 Stone + 4 Wood + 3 workers each, at most 2 a month, 4 residents |
| Immigration limit | 3 x (0 / 100 / 200 %) |

| Kind | Job / store | Up front (Coin, Stone, Wood) | Per unit | Units | Max workers | Bonus | Growth |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Farm | Food | 10, 2, 6 | 1 Wood | 8 | 4 | +6 food places | 20 % |
| Logging camp | Wood | 8, 3, 2 | 1 Food | 8 | 4 | +5 wood places | 20 % |
| Quarry | Stone | 12, 0, 4 | 1 Food + 1 Wood | 10 | 5 | +5 stone places | 20 % |
| Granary | Store | 8, 6, 8 | 1 Stone + 1 Wood | 8 | 4 | +150 food storage | 25 % |
| Stockyard | Store | 8, 4, 8 | 1 Wood | 8 | 4 | +100 stone and +100 wood storage | 25 % |

### Sick harvest challenge (isolated, practice)

October 1253 (pressure 43), 40 people in 10 full homes, Closed immigration, Normal
taxes, an extreme epidemic (30 %) known for October-December, no new crises. Goal:
seal October, November and December with food and heating fully met and close
December with at least 55 Food. Hand-derived routes (asserted by
`test_p12_rules`, `test_p12_persistence`, `test_p12_ui_flow` and the replay):
covering the 4 sick food workers each month closes October-December at 48, 66, 60 Food
(complete); unchanged 36, 42, 32 (failed); moving 4 free adults onto food instead of
covering 45, 60, 53 (failed). It tests cover, storage and winter preparation.

## Architecture

P12 is an isolated, versioned layer that reuses the shared code without changing it:

- **Domain.** `p12_rules.gd` (one `simulate()` for forecast and Seal; calls the P3
  housing/migration/apportion and P4 allocation-order, work, absent-share, job-output
  and talent-bonus helpers unchanged; the record keeps every P4 record key, so the P7
  politics, P9 grievance and P11 bonus read it as before), `p12_town.gd`
  (`P4MonthState` subclass with its own format `towngame.p12_town`), `p12_state.gd`
  (`P11State` subclass, format `towngame.p12_slot`), `p12_plan.gd`, `p12_forecast.gd`,
  `p12_crises.gd`, `p12_policy.gd`, `p12_score.gd` and `p12_month.gd` (the single
  resolver used by the run kind, codec, tests, replay and calibration).
- **App.** `p12_run_kind.gd` (P11 kind subclass), `p12_month_controller.gd` (P11
  controller subclass; P12 views: storage, cover, taxes, score; refuses the P1-P4
  directories and the P5-P11 roots), `p12_record_book.gd`, `p12_strategy.gd`
  (scripted players), `p12_replay_diagnostic.gd`. The P11 transaction and profile are
  reused unchanged.
- **Persistence.** `p12_generation_codec.gd` (envelope version 12, run kind
  `p12_balance`) saves the slot, and for a sealed month also the slot before the
  Seal and the plan; decoding recomputes the month with `P12Month.resolve` and
  requires the identical slot, the fixed streams advanced once per sealed month and,
  for a first month, the fixed opening. `p12_records_codec.gd` (version 12, rules
  `p12_score_v2`). Earlier files are unsupported there, P12 files unsupported in
  earlier stores; nothing is migrated.
- **UI.** `ui/p12_main.tscn` / `p12_main_ui.gd` extend the accepted P11 ledger scene
  (same look, tabs, Seal, scrolling, routes) with a Stores card, a Cover the sick card,
  five project kinds with tier costs, an Economy stores card, the P12 score text and
  menus. `ui/p12_feedback.gd` holds the text. Changes to the P11 scene are additive
  hooks only (`_new_legacy_desk`, `_is_slot_key`, `_self_scene`, and route entries
  that name a slot open it directly; entries without a key behave as before).
- **Saves.** `user://towngame/p12/<normal|harvest>`, `records`, `profile`. Every
  earlier directory is untouched.

## Verification

From the checkout root in PowerShell (Godot 4.8; each run imports first and uses a
new disposable user data directory, so no player save is touched):

```powershell
# Full gate: every P1-P12 suite, P5-P12 cold create/reopen pairs, entry diagnostics
# (P4-P11 pins, P12 pinned MATCH), Python references P2-P12.
.\scripts\verify_p12.ps1
# Focused P12 suites (+ the P12 cold pair and the P12 reference)
.\scripts\verify_p12.ps1 -Only test_p12_rules,test_p12_persistence,test_p12_ui_flow
# Native layout probe (window/GPU): 1280x590, 1600x900, POCO 2772x1280 with insets
.\scripts\verify_p12.ps1 -Only test_p12_ui_flow -Native
# Calibration as part of the gate
.\scripts\verify_p12.ps1 -Calibrate -CalibrationMonths 240
# Earlier gate, unchanged
.\scripts\verify_p11.ps1
```

`verify_p11.ps1` stays as it was; note it now also runs the new `test_p12_*` suites
(it runs every `test_*.gd`) and still expects the P11 pins.

What the new checks cover:

- `test_p12_rules` - storage cap and exact overflow, production used before
  overflow, no over-cap opening, uncapped Coin, stores counted from the next month,
  no spoilage and no maintenance, tier costs (exact values and monotonic), locked
  tier and units, eligibility, the logging camp (40 to 45 places), housing targets
  (6/3/0 openings, two homes a month, repair when Closed, workers limit), cover (30
  places, 3 sick, 3 covered = 30; never above the sick; unused returns; projects;
  same-month commission), taxes (exact per stance, sick pay nothing, cover counted
  once, stalled workers not working), persistent burden and Very high erosion over 24
  months, zero risk below 80, crisis curve, thresholds, durations and the exact nine
  draws, P8 untouched, milestones once (cycling pays nothing), bounded survival,
  plan validation, forecast = Seal with no draws, 36-month ledger/labor/storage/tax
  identities for three strategies, the three Sick harvest routes, P4/P11 isolation.
- `test_p12_persistence` - codec round trips (opening, 13 and 30 months, talents,
  challenge), eight tamper cases, checksum, unsupported versions and slots, forged
  openings, controller create/reopen with identical baseline, outcome and forecast,
  cover not persisted, a forced overthrow with record and exactly one award
  (floor(score / 100)) across reopens, the next run, the practice challenge (no
  record, no profile, restart), refusal of P11/P10/root directories, P11 files
  byte-identical.
- `test_p12_ui_flow` - menus (Normal, Legacy at 0 LP, nine challenges with Sick
  harvest first, seven archived settlements with Legacy Normal first), routes to P11
  (key `normal` and `challenge`), P10 and back, P11 Legacy Normal opened directly and
  its Back returning to P12, key-less entries unchanged, exact Stores/tax chips and
  Details text, five catalogue kinds, planning a logging camp, Economy stores and
  taxes, the High burden on Governance, a Seal, the Chronicle rule, the Sick harvest
  played through Cover all sick to completion, and layout at four sizes.
- `p12_cold_reopen` - separate processes: P12 Normal sealed once, Sick harvest
  covered and sealed once, identical reports on reopen, every P4-P11 file
  byte-identical, a real scene-change round trip Archive -> P11 Legacy Normal ->
  Android Back -> P12 Archive.
- `run_p12_reference` + `reference/p12_balance_reference.py` - independent Python
  reimplementation of tier costs, taxes, housing target, overflow, crisis chances,
  durations and severities, cover allocation (with largest-remainder absent shares)
  and a scripted score series.
- Debug / CLI: `--towngame-replay-diagnostic` prints the seven earlier pins and the
  P12 balance replay (60 adaptive months plus the Sick harvest route, run twice,
  forecast = Seal every month, identities checked, codec round trips).
  `PINNED_SHA256` in `app/p12_replay_diagnostic.gd` is pinned to the independently repeated digest below.

Import, full regression, native probes and Windows/Android exports were verified. Physical Android challenge completion and replay were not explicitly reported. The export preset is
set to code 25, name `0.12.0-p12`, output `build/android/TownGame-P12-v0.12.0-debug.apk`;
package and signing settings are unchanged.

## Calibration

```powershell
.\scripts\calibrate_p12.ps1                       # 4 strategies x seeds 1250-1252 x 240 months
.\scripts\calibrate_p12.ps1 -Months 120 -Seeds 1250 -Strategies adaptive,taxfarm_closed
```

The runner (`tests/run_p12_calibration.gd`) plays P12 Normal from March 1250 through
the real resolver with four scripted players (`app/p12_strategy.gd`):
`naive` (never changes the plan), `taxfarm_closed` (the owner's playtest style: High
then Very high taxes, Welcoming two years then Closed, a Farm whenever possible, all
free adults on food, no stores or cover), `adaptive` (Normal taxes, reserve-driven
immigration, seasonal targets with a winter reserve, stores before overflow, more
places when jobs are full, cover every month) and `max_legacy` (adaptive with every
talent at rank 5). Seed 1250 is the real Normal; seeds 1251-1252 vary the calendar,
event and political seeds for calibration only. Each run prints sealed and survived
months, the end and its date, first shortage, famine and cold month, shortage months,
peak and final population, losses to full stores, crises per year, December food
reserve (tenths of a month of need), score, LP, survival and milestone points, taxes,
cover, homes, highest Unrest, buildings and claimed milestones; then a summary per
strategy and a JSON report. Identity problems count as failures.

Targets to compare against (owner's soft pacing): `naive` should fail within about
2-3 years; `adaptive` about 4-6 years with roughly 5-9 LP; `max_legacy` about 8-10
years and more LP; `taxfarm_closed` should no longer reach hundreds of LP or a
13,000-Food stockpile (storage caps it) and should meet real shortages by years 5-7.
Tuning order if the logs miss the targets (one change at a time, rerun, keep the
logs): crisis curve (`BASE_BP`, `LINEAR_BP`, `QUADRATIC_DIVISOR`, severity, effects)
for survival length; storage base and store bonuses for reserve months; food need
and cost growth for growth speed; YEAR_POINTS and milestone points only last, and
never only by raising the LP divisor or forcing a defeat. Changing any coefficient
changes the P12 replay digest, so pin only after calibration is accepted.

### Measured: Stage C provisional calibration (before the final scoring pass)

Log `game/build/p12-calibration-a695f3a1ba624dd6a495a0935b7a6b06/calibration.log`,
12 runs (4 strategies x seeds 1250-1252), crisis rules `p12_crises_v2`, scored with
**`p12_score_v1`** (survival counted every survived month, hardship months included).
All 12 runs ended in an overthrow; identity problems 0.

| Strategy | Mean years | Mean LP | Mean first shortage (month) |
| --- | --- | --- | --- |
| naive | 5.11 | 4.00 | 13.0 |
| taxfarm_closed | 1.56 | 1.00 | 3.0 |
| adaptive | 10.44 | 10.33 | 47.0 |
| max_legacy | 8.47 | 9.67 | 51.7 |

The lifespan gap to the soft targets (naive 5.1 years vs 2-3, adaptive 10.4 vs 4-6,
max_legacy 8.5 within 8-10 but shorter than adaptive) is accepted provisionally for the physical playtest; no
further crisis tuning in this pass. The final score pass was calibrated separately below.

### Measured: final P12 scoring and held-out calibration

Log: game/build/p12-calibration-7dc8330e8e934e26896096e19c2c9c30/calibration.log;
24 real resolver runs (1250-1252 plus held-out seeds 1300-1302), all ended
in a genuine overthrow; no identity or runtime failures. P12 score v2:

| Strategy | Mean years | Years range | Mean LP | LP range | First shortage (mean month) |
| --- | --- | --- | --- | --- | --- |
| naive | 4.65 | 3.8-6.1 | 1.83 | 1-3 | 13.0 |
| taxfarm_closed | 1.47 | 1.2-1.9 | 0.00 | 0 | 3.0 |
| adaptive | 9.63 | 7.1-11.1 | 9.00 | 7-10 | 51.2 |
| max_legacy | 8.65 | 5.9-10.4 | 9.00 | 7-10 | 53.3 |

The LP target is much closer: adaptive runs average 9, compared with hundreds
under previous long-run scoring. Starting with max Legacy delays first shortage
slightly but does not yet consistently extend lifespan; naive and adaptive
lifespans remain longer than the soft target. These are scripted strategies,
not a human playtest, and results are not promises about every seed. Do not
force a timed loss or tune by seed; reassess after player feedback.

Focused verification: 888 suite checks, 46 separate cold create/reopen checks,
0 failures. Independent Python/Godot reference matched
65c519f69c04e4dc18a4be1e22523c589c68316307b326c873cc8d388f64cc25.

## Remaining work

- Future player feedback may prompt another balance adjustment. No artificial end date.
- Older profiles remain archived; no transfer is performed.
- M3 packet scope requires separate owner review.

### Full regression and layout verification

39 headless suites (49,490 checks) plus 713 separate cold-create/reopen checks:
50,203 automated checks, zero failures. All older replay pins unchanged; the
independently repeated P12 balance replay is pinned at
a1a6be21635d5b76363d2f3689c46406099987e2fd346801b1c6fef06e2a16d2 (63 months).
The focused Sick harvest route ends with 48, 66, 60 Food and completes.
Native layout: 432 checks across 1280x590, 1600x900 and 2772x1280, zero failures.
An older P11 scroll assertion initially failed, passed unchanged on isolated
recheck, and passed during the full rerun. No assertion was weakened.
Visual review confirmed the new People cover, economy storage, projects,
menus, overview, and chronicle layouts. Clarified the score payout label after
the visual review: it tracks supplied months, not the calendar year.

### Final checkout and delivery

Actual Cukipuki checkout independently passed 50,203 automated checks (39 suites plus 713 cold checks), zero failures, all eight replay pins and independent references. Windows packaged replay MATCH a1a6be21; signed landscape ARM64 APK 0.12.0-p12, code 25, 28,600,755 bytes, same signer as P11 (v2/v3). SHA-256 `4F49DF1D07BA6A622E0B7DFF455E7FF0D7ECF8350C0B2DCD90E34A26A42643D3`. Owner moved on to M3 at 21:11 CET on 2026-12-26, accepting the provisional baseline and reserving future balancing feedback. No claim of a physical challenge or Debug MATCH by the owner.
