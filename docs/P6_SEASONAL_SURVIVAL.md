# P6 seasonal calendar and winter survival

**Owner-approved packet, 2026-12-24; first M2 slice.** P6 adds a named calendar, seasons and deterministic monthly weather to the unchanged [P4 project rules](P4_PROJECTS_AP.md) and [P3 workforce model](P3_WORKFORCE_PRODUCTION.md). It reuses the [P5 loop](P5_PLAYABLE_LOOP.md) of slots, restarts and reports. P6 has no automatic collapse, scoring, Legacy, progression, crises or 3D presentation. The accepted calendar, pacing targets and outlook tiering belong to the [living design](TOWNGAME_DESIGN.md#accepted-revision--calendar-seasons-and-run-pacing-p6). Values are provisional.

## Calendar

Months are named January to December. Seasons are spring (Mar–May), summer (Jun–Aug), autumn (Sep–Nov) and winter (Dec–Feb). December opens the winter that continues into the next year, labelled "Winter 1250–51". The year rolls at January. Normal starts in March 1250 and has no end date.

The date never enters P4 arithmetic. The town keeps P4's 1-based month index for projects, commission months, hardship and generations. The slot keeps its own Seal token. Month index = year × 12 + (month − 1); town month *m* is month index origin + *m* − 1. Season index = ⌊(index + 1) / 3⌋, its kind is `[winter, spring, summer, autumn][season index mod 4]` and the month's place in its season is (index + 1) mod 3.

Stable ids: seasons `spring`, `summer`, `autumn`, `winter`; severities `mild`, `normal`, `severe`; outlooks `mild`, `typical`, `harsh`; slots `normal`, `winter`.

## Weather and effects

Every season has an outlook. Every month has a severity inside that outlook's band. A mild outlook gives mild or normal months, typical gives mild, normal or severe, and harsh gives normal or severe. A season listed in the slot's precommitted calendar uses its fixed outlook and three severities. Any other season is drawn from the slot seed with a fixed 32-bit hash (M = 0xFFFFFFFF):

```
mix(key, value, salt): h = (key ^ ((value * 0x9E3779B1) & M) ^ ((salt * 0x85EBCA77) & M)) & M
                       h = ((h ^ (h >> 16)) * 0x45D9F3B) & M, twice;  return h ^ (h >> 16)
outlook  = [mild, typical, typical, harsh][mix(seed, season index, 1) mod 4]
severity = band[mix(seed, month index, 2) mod band size]
```

Plans, reloads, retries, failed writes and the wall clock never change the weather. There is no RNG stream to advance. A month's weather is identical in its forecast, its Seal, its saved generation and every replay.

Season and severity scale food per worker, never the number of workers. Food job output = ⌊workers × 2 × food % / 100⌋, one rounding of the job's aggregate output. Heating need = ⌈people × 10 × heating % / 10 000⌉, one rounding of the aggregate need. At 100 % both equal the P4 rules exactly. Wood, stone and coin work, the food need, assignments, caps, housing, household-first protection, overrides, material priorities, shortages, migration, construction, AP and the ledger and allocation order are unchanged.

| Season | Food % mild / normal / severe | Heating % mild / normal / severe |
| --- | --- | --- |
| Spring | 120 / 100 / 80 | 50 / 100 / 150 |
| Summer | 150 / 125 / 100 | 0 / 0 / 0 |
| Autumn | 180 / 150 / 120 | 50 / 100 / 150 |
| Winter | 60 / 50 / 40 | 150 / 200 / 300 |

Food % equals season base (100, 125, 150, 50) × severity (6/5, 1, 4/5), always exact and positive. Eight food workers make 16 food in a normal spring and 8 in a normal winter. Forty people need 4 wood in a normal spring, none in summer, 8 in a normal winter and 12 in a severe winter.

## What the player sees

Before planning, Overview shows the date, season, the month's exact severity and its food and heating effects in the exact forecast. It also gives a broad outlook for the rest of the season and the next season, with ranges taken from the table. It does not reveal the next month's exact weather. In autumn and winter, a short reserve check gives the forecast stores after Seal and warns when they would not cover another month like the current one. The on-demand Last month report names its sealed date and weather and is separate from the upcoming forecast. The header shows the short date and season. Debug keeps the P4 replay (still pinned to `bba281d0`) and adds a separate in-memory seasonal replay, the calendar and the raw climate. Later Legacy, research or specialist unlocks may tier outlook detail; P6 implements no tiering.

## Settlements

Choose a settlement to start or resume it; each saves separately.

| Slot | Opening | Objective |
| --- | --- | --- |
| Normal | March 1250, the P4 town, spring 1250 fixed as normal, normal, mild; later seasons from seed 1250. | Endless. Sealing unchanged leaves Food 64, Wood 30, Stone 24 and Coin 43, as in P5. |
| Hard winter | October 1250. 48 people, only 16 adults, 12 homes, Food 15, Wood 6, Stone 10, Coin 40; jobs Food 6, Stone 8, Wood 2, no free workers. Autumn is fixed normal, normal, severe (Oct normal, Nov severe). Winter 1250–51 is harsh: Dec severe, Jan severe, Feb normal. | Seal December, January and February with food and heating fully met. The third supplied winter month completes the challenge at March 1251. |

Only sealed months of the challenge winter count. A winter month with any unmet food or heating need ends the attempt as failed. Shortages in October or November are ordinary hardship; people may leave, but the attempt continues. Ended attempts are read-only with the real last report, Restart and Scenarios. Restart affects only the open slot.

**Unchanged plan fails.** October leaves Food 18 and Wood 5, November leaves Food 17 and Wood 1. December needs 15 wood with 5 available, so it is short 10 and the attempt fails. Reacting only in December also fails, because the remaining food cannot last until spring.

**Verified path.** In October, open People and set Stone 0, Food 10, Wood 6. Then Seal five times.

| Month | Weather (food % / heating %) | Food made | Heating need | Food after | Wood after | Winter met |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| Oct 1250 | autumn normal (150 / 100) | 30 | 5 | 30 | 13 | 0/3 |
| Nov 1250 | autumn severe (120 / 150) | 24 | 8 | 39 | 17 | 0/3 |
| Dec 1250 | winter severe (40 / 300) | 8 | 15 | 32 | 14 | 1/3 |
| Jan 1251 | winter severe (40 / 300) | 8 | 15 | 25 | 11 | 2/3 |
| Feb 1251 | winter normal (50 / 200) | 10 | 10 | 20 | 13 | 3/3, complete |

Food need is 15 every month. All 16 adults are assigned, so no homes are built and nobody arrives. Putting the stone workers only on wood (Food 6, Wood 10) runs out of food in January. Other adaptive paths exist.

**Earlier settlements.** The P5 Normal, Heating shortage and Construction saves stay in `user://towngame/p5/` and are never migrated, read or written by P6. The selector's compact, quiet **Archive** button (node `Choose_legacy`) opens the unchanged [P5 scene](../game/ui/p5_main.tscn), now titled **Archived settlements**. Its **Back to current settlements** button and Android Back on that selector change scene back to P6; inside an archived slot, Scenarios and its unsaved-plan confirmation come first. Navigation never opens, writes, migrates or deletes a save. The P1 to P5 scenes remain directly runnable.

**Last month.** Overview has no inline report card. After any successful seal (also after a cold reopen, and on a finished challenge) the **Last month** button in the scenario card opens a modal popup built from the committed outcome only: sealed date and weather, per-resource stores before → after with gain/loss change, household food and heating supply (Met or Short), people and homes, labor totals and changed assignments, and project progress, blocks and cancellations. The body scrolls with touch momentum; the heading and **Close** are fixed, Back, Escape or Close dismisses it, and while it is open Seal, navigation, Restart and Scenarios are inert. Opening it never seals, rerolls or changes the plan, page or forecast. Physical acceptance: Hard winter, pass and replay confirmed by the owner; archive navigation and the report popup were accepted by the owner after the v0.6.2 retest.

## Saves

- [P6MonthController](../game/app/p6_month_controller.gd) is the P4 controller API over a [P6 slot transaction](../game/app/p6_transaction.gd). The [run kind](../game/app/p6_run_kind.gd) gives the P4 forecast and resolver the open month's modifiers, which come only from the committed calendar and town month. One function computes them for both the forecast and the Seal.
- The shared P4 [rules](../game/domain/p4_rules.gd), forecast, resolver and [envelope decoder](../game/persistence/p4_generation_envelope.gd) take optional `modifiers` (`food_output_pct`, `heating_need_pct`). Empty is the historical code path. Every P4 caller and file is unchanged, and P4 strict validation is not weakened.
- Slots are `user://towngame/p6/normal` and `user://towngame/p6/winter`. The P1 to P4 directories and the P5 root are refused before storage access.
- A [version 6](../game/persistence/p6_generation_codec.gd) generation (`p6_seasonal`) atomically holds the town, the precommitted calendar (origin, seed, fixed seasons), the revealed climate of the open month, the last outcome with the climate it was resolved with, and the objective before and after that Seal. Decoding requires the calendar to equal the slot fixture and recomputes both climates. It recomputes the month through the full P4 decoder with those exact modifiers and checks the previous objective against the count of winter months already sealed. A relabelled, rerolled or inconsistent file fails.
- P4, P5 and other files in a P6 slot fail closed and stay byte-identical. P6 files are unsupported in P4 and P5 directories. Failed writes, retry, discard, uncertain promotion, reconciliation, restart and stale tokens follow P5.

## Pacing targets

The design records soft targets for M2 full-run balancing: novice 2–3 years (24–36 turns), experienced 4–6 years (48–72), maxed-Legacy expert 8–10 years (96–120), exceptionally 12+ years. They are not deadlines, and P6 enforces none.

## Verification

From the checkout root in PowerShell with Godot 4.8 console and Python available, run the [P6 verification script](../scripts/verify_p6.ps1).

```powershell
.\scripts\verify_p6.ps1
.\scripts\verify_p6.ps1 -Only test_p6_rules,test_p6_persistence,test_p6_ui_flow
```

The script follows `verify_p5.ps1`. Each run gets a new `game/build/verify-<GUID>` for user data, temp files and logs, and the directory is confirmed before import. Missing summaries, nonzero exits and script errors are rejected, and the reported total comes only from suite summary lines. The full run expects at least 21 suites. Next come the P5 and then the P6 separate create and reopen processes, which compare reports and the earlier-save digest across processes. Then the configured scene starts headless, and the CLI diagnostic must print the P4 `MATCH (bba281d0)` and a P6 seasonal `SELF-MATCH` or `MATCH`. The P2, P3 and P4 Python references are compared last.

- [P6 rules](../game/tests/test_p6_rules.gd) cover the calendar and Dec 1250 to Jan 1251 rollover, season boundaries, exact food and heating at every season and severity, equal assignments, conservation, household-first and override shortages, normal priority, identity with P4 at 100 %, modifier validation, outlook bands, the challenge paths and a 120-month in-memory replay run twice.
- [P6 persistence](../game/tests/test_p6_persistence.gd) covers independent slots, unchanged P4 and P5 bytes, forecast equal to Seal with no reroll on edit or reload, and the winter win, fail and pre-winter rule. It also covers failed write, retry and discard, uncertain promotion and crash, restart and stale tokens, tampered and foreign files, refused directories, and a 120-month persisted replay. That replay must be byte-identical across runs and equal to the in-memory diagnostic.
- [P6 UI](../game/tests/test_p6_ui_flow.gd) mounts the configured scene and uses viewport touch, drag and emulated mouse input. It plays Normal into summer and the challenge through failure, restart, the touch reassignment and success with a cold scene reopen, opening the Last month popup to check its figures against the saved outcome, its touch momentum, fixed Close, Back/Escape and the inert Seal and navigation behind it, and a real SceneTree round trip P6 → Archive → Archived settlements → Back → P6. It covers faults, the Debug replays and layouts at 1280×590, 1600×900 and 2772×1280 (scale 2.166) with 48/20/60/24 safe insets. The [cold processes](../game/tests/p6_cold_reopen.gd) use the production paths in disposable data.

Prior suites are retained. Their only edits are the default-entry assertions in the P2, P3, P4 and P5 UI suites, which now expect `res://ui/p6_main.tscn`. The P5 UI suite and P5 cold check now load `res://ui/p5_main.tscn` directly.

### Status

The orchestrator independently verified the final implementation in staging and repeated all automated checks successfully in the actual checkout on 2026-12-24. Headless import, 21 automated suites (32,622 checks), and four separate cold-open processes (131 checks) passed: 32,753 checks, zero failures. P6 rules 1,717, persistence 2,376 and UI 6,952; prior P1-P5 suites still pass. The independent native RX590 GPU probe passed 390 checks (130 each at 1280x590, 1600x900 and simulated POCO 2772x1280), producing 39 captures; it verified both winter outcomes, exact prepared monthly stock balances, normal-slot isolation, and safe controls. The 120-month repeated seasonal replay MATCH is pinned to 8c603b11100f3eb1a58dd7d5946ff61fc09dd06b2f84f426abbf055d9c917e57 (March 1260, 30 months of each season and 10 year boundaries). P4 reference replay MATCH bba281d0 is unchanged; P2/P3 Python pins also passed. Cold P6 processes produced byte-identical reports, normal c7f8513bf33e05b3e8df8adf98399d2a9c885ebc7a094a70d5928f66fd6edb5a and winter 5a389db5a71349c4d4090ac8438dabbad69ccb85bf1d5f49f302bac2e658b6a5. The exported Windows executable launched twice and matched both replays. Existing P1-P5 local save hashes were unchanged.

Android: package com.towngame.game, ARM64 landscape (orientation 0), no requested permissions, verified v2/v3 with established signer SHA-256 45d5f96061f00b8c3904ff656a132da293ab26060cfb63c4629e8108ebaa887b. Both APKs 28,027,039 bytes. v0.6.0/code14 SHA-256 7D46F5D7EF579E8B8728E77A180C90733206A57E1467B2BF2453AE9BB2E9A4C8; v0.6.1/code15 SHA-256 DE73F11C4DE6A1A100B47F85F8FF81DCB5EAE39B8C6F4CFB584002267A433D42. Original v0.6.0/v0.6.1 physical procedure included named dates, seasonal forecast, Hard winter, cold reopen, signed update and Debug P6 MATCH (8c603b11). On 2026-12-24 the owner completed Hard winter and confirmed the seasonal replay was shown after running it; P4 MATCH was visible in the screenshot. The owner requested archive navigation and a more readable monthly report. Individual device checks beyond those reports were not independently observed.

### v0.6.2 UI patch (2026-12-24)

- The archive is navigation-only, with an explicit return to P6. The monthly report is an optional scrollable modal, with resource and status icons, before/after totals, signed changes, household needs, people, homes, labor, and projects. No extra panel, modal on every Seal, rules, persistence, or replay changes.
- Staging and the actual checkout each verified 21 headless suites (33,239 checks) plus four distinct cold processes (167 checks), total 33,406 checks, zero failures. P5 UI 5,903, P6 UI 7,521; actual SceneTree archive roundtrip, cancellation and pending plan handling, touch and keyboard guards, cold reopen and saved report text are covered. Cold P6 displayed report SHA-256 normal ab01309a78fc79f5c4bff383520da0cc0e73ad270ceb2b48e6c355454ecbee21 and winter a9fab56587fd7bf69208328af013171bb2893b98b9511184ede463fae858689d match across processes. Native GPU checks 642 (214 each at 1280x590, 1600x900, simulated POCO 2772x1280), including report top/bottom, failed and successful winter, and reopen. Windows launched twice and P4/P6 replay MATCH bba281d0/8c603b11. Existing local save hashes unchanged.
- Signed Android v0.6.2-p6/code16 (28,043,423 bytes): SHA-256 5C5F8140311286CBF4B5E772AA5B6679020FC65162564A2CAC30A0A4B5B24FE3. Same package, ARM64 landscape with no requested permissions, signature v2/v3 and established signer confirmed. Install over v0.6.1 without uninstall. Use the completed winter save to open, scroll and dismiss Last month; visit Archive, enter an older settlement, return to its chooser and Back to current settlements (or Android Back). No new winter run needed. On 2026-12-24 at 21:32:09 UTC the owner reported "Works well" following the targeted v0.6.2 phone retest procedure. This closes P6 overall physical acceptance; individual phone taps and cold reopen were not independently observed. P7 requires separate owner scope approval.
