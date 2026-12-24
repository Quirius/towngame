# P7 political stability

**Owner-approved packet, 2026-12-24 ("Okay lets do p7", 22:50:44 CET); second M2 slice.** P7 adds Unrest, Legitimacy and the accepted monthly political overthrow ([Decision 007](TOWNGAME_DESIGN.md#final-collapse-trigger--accepted-monthly-political-overthrow)) to the unchanged [P6 seasons](P6_SEASONAL_SURVIVAL.md), [P4 projects](P4_PROJECTS_AP.md) and [P5 loop](P5_PLAYABLE_LOOP.md). Owner choices: proportional hardship; long-term trust with a cost for an actual deliberate override; exactly zero overthrow risk whenever the resulting Unrest is below 80, whatever the Legitimacy; gradual, partial recovery; a challenge of three consecutive safe, fully supplied months. The owner confirmed that a crisis carries an unavoidable chance of overthrow and approved the 92 Unrest / 25 Legitimacy opening. **Every value is provisional.**

P7 has no events, factions, policies, taxation, suppression, Morale, scoring, Legacy, crisis library or artwork. Unrest has no direct controls: only the existing decisions (jobs, projects, overrides) change it.

## Political values

Unrest (immediate anger) and Legitimacy (accumulated credibility) are separate integers from 0 to 100. Neither is the inverse of the other. The **political state** is a description of Unrest, not a third value: Stable (below 25), Strained (25–49), Unstable (50–79), Volatile (80–94), Near collapse (95–100).

### Pressure

Pressure is read from the resolved month record, after P4 and P6 have resolved the whole month. The forecast reads the identical record, so the forecast and the Seal give the same values.

| Fraction (basis points, floor, 0–10 000) | Numerator | Denominator (0 gives 0) |
| --- | --- | --- |
| Food | unmet food | required food |
| Heating | unmet heating wood | required heating wood |
| Housing | people beyond the supported places after this month's building (`migration.overcrowded_by`) | the month's population before migration (`migration.total_before`) |

```
base      = (100 × food bp + 70 × heating bp + 55 × housing bp) / 100      hundredths of a point, floor
amplify   = 100 + 15 × min(streak, 6) %   in a hardship month, else 100 %
            streak = consecutive earlier hardship months (the P4 hardship streak
            entering the month; only a fully met month resets it)
pressure  = base × amplify / 100                                            floor
target    = min(100, pressure / 100 rounded half up)
Unrest'   = Unrest + min(target − Unrest, 10)   when the target is higher
            Unrest − min(Unrest − target, 6)    when the target is lower
            clamped to 0..100
```

A single missing food out of 15 sets a target of 7, not a large jump. The P4 hardship streak adds the only escalation over time; nothing depends on the run's age. When the target is lower, Unrest still eases (by at most 6) even if some need remains unmet. Legitimacy never enters the target.

### Legitimacy

| Effect | Condition |
| --- | --- |
| +1 | The month is fully supplied (no unmet food or heating and nobody overcrowded) and no household resource was actually diverted |
| −⌈base / 25 points⌉, clamped to 1–4 | A hardship month whose streak is at least 1, i.e. recurring hardship from its second month |
| −3 at once | A deliberate override actually diverted household food or wood (`needs.*.diverted_by_override > 0` in the P4 record). An override that diverts nothing costs nothing. |

The result is clamped to 0..100.

### Overthrow risk

From the resulting Unrest *U* and Legitimacy *L* of the month, in basis points (1 bp = 0.01 %):

- *U* < 80: **exactly 0**, for every *L*, also 0.
- *U* ≥ 80: base risk interpolated linearly (rounded half up) through the knots below, then multiplied by (400 − 3*L*) / 400 and rounded half up. The cap is 5 000 bp (50 %). High Legitimacy reduces the risk to a quarter at most and never removes it.

| Unrest | 80 | 85 | 90 | 95 | 97 | 99 | 100 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Base risk (bp) | 59 | 130 | 350 | 1 000 | 1 700 | 3 000 | 5 000 |
| L 25 | 48 | 106 | 284 | 813 | 1 381 | 2 438 | 4 063 |
| L 50 | 37 | 81 | 219 | 625 | 1 063 | 1 875 | 3 125 |
| L 100 | 15 | 33 | 88 | 250 | 425 | 750 | 1 250 |

Design anchors: *U*80 *L*20 = 50 bp (0.50 %), *U*99 *L*0 = 3 000 bp (30 %), *U*100 *L*0 = 5 000 bp (50 %).

### The roll

Each actual Seal resolves the month (P4 with the P6 weather), then the political month, then makes exactly one bounded call `next_int_range(0, 9999)` on the slot's own political stream. This happens every month, also when the risk is 0. A roll below the risk is an overthrow. The forecast, plan edits, recalculation, reloads and the Last month popup never draw. Overthrow ends the settlement at once and always takes precedence; there is no surprise during planning and no loss at Unrest 100 without a roll.

The political stream is a PCG32 `DeterministicRng` stored in the P7 envelope, separate from the P4 town's own `rng` field (P4 draws nothing, so that field keeps its fixture value). **Fixed provisional seed:** both slots, and every confirmed restart, start the stream with the published PCG32 reference parameters `pcg32_srandom(42, 54)`. It was chosen because its outputs are published independently, not by searching for an outcome. Its first rolls are 1783, 3097, 5824, 9955, 6955 and 1566 (the published outputs 0xa15c02b7, 0x7b47f409, 0xba1d3330, 0x83d2f293, 0xbfa4784b, 0xcbed606e modulo 10 000; none is rejected). Future Legacy runs may vary the seed; P7 does not.

## Settlements

Choose a settlement to start or resume it; each saves separately.

| Slot | Opening | Objective |
| --- | --- | --- |
| Normal | March 1250, the P6 Normal town and calendar (spring normal, normal, mild; later seasons from seed 1250). Unrest 10, Legitimacy 60. | Endless until an actual overthrow. Sealing March unchanged gives Unrest 4, Legitimacy 61, risk 0. |
| Political crisis | March 1250, same calendar. 48 people (16 adults, 20 children, 12 elders), 12 homes (room for 48), Food 1, Wood 0, Stone 10, Coin 40; jobs Food 2, Wood 1, Stone 13, no free workers. Unrest 92, Legitimacy 25. | Seal three consecutive months with resulting Unrest below 80 and food, heating and homes fully met. The third such month completes the challenge. |

Any unsafe or short month resets the count to 0 without ending the attempt. Only an actual overthrow ends it early. Ended settlements are read-only with the real Last month report, Restart and Scenarios. Restart affects only the open slot. No fixture economics were adjusted: the opening values are exactly as approved.

**Deliberate bad plan (unchanged).** March makes 4 food for a need of 15 and 2 wood for a heating need of 5. Short 10 of 15 food (6 666 bp) and 3 of 5 wood (6 000 bp), nobody overcrowded: base 108.66, target 100. Unrest 92 → 100, Legitimacy stays 25 (first hardship month), risk 4 063 bp (40.63 %). The first roll, 1783, is below that, so the Lord is overthrown at the first Seal.

**Prepared route.** In March open People and set Stone 0, Food 10, Wood 6 (all 16 adults stay assigned, so no home is built and nobody arrives). Then Seal five times.

| Month | Food after | Wood after | Unrest | Legitimacy | Risk | Roll | Safe months |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| Mar 1250 (normal) | 6 | 7 | 86 | 26 | 140 bp (1.40 %) | 1783 | 0/3 |
| Apr 1250 (normal) | 11 | 14 | 80 | 27 | 47 bp (0.47 %) | 3097 | 0/3 |
| May 1250 (mild) | 20 | 23 | 74 | 28 | 0 | 5824 | 1/3 |
| Jun 1250 | — | — | 68 | 29 | 0 | 9955 | 2/3 |
| Jul 1250 | — | — | 62 | 30 | 0 | 6955 | 3/3, complete |

Food need is 15 every month; heating 5, 5 and 3 wood in spring and none in summer. The challenge completes at the opening of August 1250. Even the best route carries a real chance in the first two months (1.40 % then 0.47 %); with the fixed stream both are survived. Other routes exist: for example Food 8, Wood 8 is also fully supplied.

## What the player sees

- **Overview** has one compact political card between the scenario card and the season card. It shows the political state and the current Unrest and Legitimacy with the existing icons. For the current plan it gives Unrest and Legitimacy after the Seal, the actual reasons (shortages with quantities, the hardship streak, the Legitimacy effects) and the exact overthrow risk. A zero risk is muted ("No overthrow risk: Unrest stays below 80"); a nonzero risk uses the warning style and icon and is repeated in the Seal hint. There are no extra panels and no forced popup.
- **Last month** (on demand, from the committed outcome only) is the P6 popup, headed by a Politics card: Unrest and Legitimacy before → after, the political state, the pressure and Legitimacy reasons, the risk and whether the Lord kept power. The roll and the random state are never shown. The body scrolls with touch momentum; the heading and Close are fixed; Back, Escape or Close dismiss it; Seal and navigation are inert behind it.
- **End.** An overthrow reads "After March 1250 the townsfolk removed the Lord from power. This settlement has ended…". It is short and nonviolent, with no new popup.
- **Debug** keeps the P4 replay (`bba281d0`) and the P6 seasonal replay (`8c603b11`) and adds a separate in-memory P7 political replay. It shows the committed values and the number of political rolls drawn, plus the last sealed political record after a Seal. It never previews a roll.

**Archive.** The quiet **Archive** button (node `Choose_legacy`) changes scene to the P6 seasonal selector, now headed **Seasonal archive**, with Normal and Hard winter unchanged. Its **Back to current settlements** button (`BackToCurrent`) and Android Back on that selector return to P7. The P6 selector keeps its own Archive to P5, whose Back returns to P6. Inside an archived slot, Scenarios and its unsaved-plan confirmation come first. Navigation never opens, writes, migrates or deletes a save. The P1 to P6 scenes remain directly runnable.

## Saves

- [P7MonthController](../game/app/p7_month_controller.gd) is the P6 controller API over a [P7 transaction](../game/app/p7_transaction.gd). The [run kind](../game/app/p7_run_kind.gd) keeps the P6 forecast and attaches the political month only to the pending Seal result. The pending state holds the advanced stream, so failed writes, retry, discard, uncertain promotion and reconciliation reuse one outcome and one random state. After a discard, resealing starts from the same committed stream, so the month draws the same number; there is no reroll.
- Slots are `user://towngame/p7/normal` and `user://towngame/p7/crisis`. The P1 to P4 directories and the P5 and P6 roots are refused before storage access.
- A [version 7](../game/persistence/p7_generation_codec.gd) generation (`p7_political`) atomically holds the P6 content plus `political`, the last month's `politics` record (pressure, reasons, values before and after, risk, roll, result), `rng` after the Seal and `rng_before`. Keys are strict and canonical, and the file is checksummed. Decoding runs the full P4 decoder with the calendar's modifiers. The stream before the Seal must be the fixed stream advanced by exactly one roll per earlier sealed month of the attempt, and the stream after must be one roll later. The political record, values and objective are recomputed and must match exactly. A tampered and resealed value, roll, risk, stream or fixture fails.
- P4, P5 and P6 files in a P7 slot fail closed and stay byte-identical; P7 files are unsupported in P4, P5 and P6 directories. Nothing is migrated, and older saves are never read. The P4 domain, the P6 climate, codec and replay are unchanged; the P4 and P6 replay pins are retained.

## Verification

From the checkout root in PowerShell with Godot 4.8 console and Python available, run the [P7 verification script](../scripts/verify_p7.ps1).

```powershell
.\scripts\verify_p7.ps1
.\scripts\verify_p7.ps1 -Only test_p7_rules,test_p7_persistence,test_p7_ui_flow
```

The script follows `verify_p6.ps1` and its isolation. Each run gets a new `game/build/verify-<GUID>` for user data, temp files and logs, and the directory is confirmed before import. No real save is used. Missing summaries, nonzero exits and script errors are rejected; the total comes only from suite summary lines. The full run expects at least 24 suites. Next come the P5, P6 and P7 separate create and reopen processes, which compare displayed reports and the earlier-save digest across processes. Then the configured scene starts headless, and the CLI diagnostic must print the P4 `MATCH (bba281d0)`, the P6 `MATCH (8c603b11)` and P7 political `MATCH (6dc7f959)`. The P2, P3 and P4 Python references follow. Finally [run_p7_reference.gd](../game/tests/run_p7_reference.gd) must print every line of the independent [Python reference](../game/tests/reference/p7_politics_reference.py): the risk table digest, the stream's first rolls and both crisis routes.

- [P7 rules](../game/tests/test_p7_rules.gd) cover the knots, the anchors and rounded interpolation; exact 0 below 80 at every Legitimacy; monotonic, positive and capped risk at 80 or more; low and high Legitimacy; fraction edge cases (zero required, zero people, overfull); the +10/−6 step; small shortages; total shortage without instant collapse; amplification and its cap; partial recovery; Legitimacy gain, erosion, floor and cap. They check that only an override that actually diverts in P4 costs Legitimacy, the reference rolls, one bounded call per resolved month at zero risk, a roll just below and just above the risk (survival at Unrest 100), objective precedence and reset, the openings, both crisis routes on the real P4 months, that forecasts draw nothing, and the repeated replay.
- [P7 persistence](../game/tests/test_p7_persistence.gd) covers independent slots, unchanged P4, P5 and P6 bytes, forecasts from the same baseline with no roll on edits or reload, the crisis win and overthrow with reopen and restart, and Normal continuing at zero risk. It also covers failed write, retry and discard with the same roll, uncertain promotion and crash, restart failure and stale tokens, tampered and resealed political, roll, risk, stream and fixture fields, consistent forgeries, a future stream version, foreign envelopes both ways, refused directories, and a persisted Normal replay that is byte-identical across runs and equal to the in-memory diagnostic.
- [P7 UI](../game/tests/test_p7_ui_flow.gd) mounts the configured scene with viewport touch and emulated mouse input. It checks the card against the exact projection, a muted zero risk and warned nonzero risk, one Seal per double tap, and the overthrow end with its report, guards and cold reopen. It plays the touch reassignment and recovery to completion with a cold scene restart, the report popup against the saved political record, and faults with retry and reconciliation. It covers Debug with all three replays, real SceneTree round trips P7 → P6 → P7 (button and Android Back) and P7 → P6 → P5 → P6 → P7, and layouts at 1280×590, 1600×900 and 2772×1280 (scale 2.166) with 48/20/60/24 insets. The [cold processes](../game/tests/p7_cold_reopen.gd) use the production paths in disposable data.

Prior suites are retained. Their only edits are the default-entry assertions in the P2–P6 UI suites (now `res://ui/p7_main.tscn`). The P6 UI suite and P6 cold check now load `res://ui/p6_main.tscn` directly, and the P6 UI suite asserts the new archive heading and Back.

### Status

Verified in isolated staging from baseline c6a13ca73475ac2c12b0f44038c8b980482df0ae and repeated successfully in the actual checkout on 2026-12-24. Headless import, 24 suites (36,093 checks) and six distinct cold processes (268 checks) passed: 36,361 total, zero failures. P7 persistence 1,507, rules 112 and UI 1,230; all P1-P6 checks pass. The independent Python/Godot political reference matches SHA-256 d078e7035eace11645bf9b601ca18be4bad74d2044fc06c683cda34e28f0691a. An additional independent 10,201-value risk grid and PCG32 roll reference passed; native GPU probe passed 693 further layout and route checks (231 per 1280x590,1600x900,2772x1280), producing 63 captures. It verified the unprepared defeat at 40.63%, the prepared recovery (first projected risk 1.40%), fixed Close and report/reopen. The 64-month combined replay is pinned to 6dc7f9590a275723885aa70388599d5b0847863ca41f86f5342133200a7d52ed: prepared 5 months ends August 1250, Unrest 62/Legitimacy 30; unchanged 1 month ends April 1250 overthrown, and the Normal reference 58 months ends January 1255 overthrown. P4 and P6 MATCH bba281d0/8c603b11 remain unchanged. Actual Windows native executable launched twice and all three replays matched; prior local save file hashes unchanged. Cold displayed report hashes match across processes (Normal 9855ec3e6ad2dbc6f866cc0b8c304ec66162f011bd31071c844db537b950f69e; crisis 1d029347a0b849943c5a5aed26f68bbd1ffcea06d1017dcd8f030c9fca9054a0).
Signed Android APKs: package com.towngame.game, ARM64 landscape (orientation 0), no requested permissions, signature v2/v3 with established signer SHA-256 45d5f96061f00b8c3904ff656a132da293ab26060cfb63c4629e8108ebaa887b. Both 28,086,000 bytes. v0.7.0/code17 SHA-256 8E4457B35969CBACFF81BB71E7EA6B9864DA13675005957984BEC506D1F983E0; v0.7.1/code18 AECD6B2213C723A7242B7A94E97B1EFBC422A6E3A143891124D7FBD21C7944EA. Delivered through Library. Physical Android test procedure: install over v0.6.2 without uninstalling; open Political crisis, verify risk reacts to plan, defeat/restart, try recovery, save partway and update to v0.7.1, verify progress and Debug P7 MATCH (6dc7f959). At 2026-12-24 22:48:08 UTC, after receiving the test procedure, the owner reported "All worked. I got a match". Overall physical Android acceptance recorded; individual on-device taps were not independently observed. P7 complete. P8 and subsequent packets require separate owner scope approval.
