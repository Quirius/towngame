# P10 — Chronicle and scoring

Owner approved 2026-12-25 12:55 CET. M2 fifth packet, built in an isolated staging checkout from the accepted P9 baseline 2e484f1. It gives [Decision 010](TOWNGAME_DESIGN.md#decision-010--run-objectives-milestones-scoring-and-meta-rewards) its first provisional monthly score and gives System 19's [Monthly Outcomes and Chronicle](TOWNGAME_DESIGN.md#monthly-outcomes-and-chronicle) a first form. The score formula is provisional, not validated full-run balance. Legacy Points and spending, achievements, Ambitions, additional difficulties and 3D are deferred to P11 or later.

## Scope
- A persistent, exact monthly score for every sealed month, one Chronicle row per sealed month, a final score and run result, persistent records of ended Normal runs and a fixed short **Score challenge**.
- No fixed Normal end date. Only an actual overthrow ends a Normal run, and that defeat finalizes its record. Abandoning a run is a separate, explicitly confirmed action that earns no record and no reward. Closing the app, Android Back and Scenarios never abandon a run.
- P10 is a thin layer on P9. The nested P9 settlement resolves exactly as in P9 (same plan, modifiers, single political roll and single crisis generation), so every P1–P9 rule, stream and pin is unchanged. P10 adds the score and the Chronicle to the Seal's pending state.

## Score (rule set `p10_score_v1`, exact integers)
For each sealed month, from its saved P4 month record:
- **p**, residents at the month's opening (`record.opening.population`). Newcomers arrive only at the month's end and count from the next month.
- **d**, development: completed buildings at the opening × their permanent extra job places (Farm +6 food, Quarry +5 stone), one point per place. Unfinished projects, stock and projected or queued capacity give nothing. A building completed this month counts from the next month. There is no demolition, so d never falls, and no reward repeats.
- **base** = p + d, and 0 when p = 0.
- **Food bp** = ⌊supplied × 10000 / required⌋ from `needs.food`, the actual top-up against the true requirement (P9 taxation scaling included). It is 10000 when nothing is required. Withheld rations, physical shortage and override diversion all lower *supplied*.
- **Heating bp** is computed the same way from `needs.heating`.
- **Homes bp** = min(10000, ⌊places × 10000 / p⌋), where places = opening housing units × residents per unit. It is 0 when p = 0.
- **Coverage** = min(food, heating, homes).
- **Multiplier** = 10000 + 100 × min(100, max(0, opening world pressure)) bp, so at most ×2. World pressure is P8's months since March 1250.
- **Points** = ⌊base × coverage × multiplier / 10^8⌋. A month whose Seal ends in an overthrow scores 0. All earlier points are kept.

There is no Unrest, Legitimacy, crisis-severity or shortage multiplier. Real shortages lower the score only through coverage. The total is the exact running sum: nonnegative, monotonic and bounded (base ≤ 2·10^10, total ≤ 10^15). A month that would exceed a bound is refused, never wrapped. The score appears only after an actual Seal. Overview shows a **contingent estimate** from the exact forecast record ("If this Seal survives: +N"). It uses no roll and no future crisis, and the estimate equals the sealed points whenever the Seal survives.

## Chronicle
Each row (`P10Chronicle.row_schema()`) is computed once at the Seal and saved with it:
- generation and date (month index)
- residents before and after, newcomers and leavers, homes and development
- food (required, supplied, withheld) and heating (required, supplied)
- the stances sealed and the families changed
- the crises of the month, those that ended and those that begin next
- projects started, completed and cancelled
- Unrest before and after, Legitimacy, overthrow risk and survival
- stores before and after and the weather severity
- the four coverages, pressure, multiplier, points and the running total

Important events (overthrow, crisis began or ended, building finished, project started, policy change, shortage, newcomers, leavers) are derived from the row. A run keeps its latest 240 months as rows. Older months fold into an exact summary (months, points, peaks, best month, event counts), so the total never changes. Folding needs a run of more than 20 years. Only the current run's history is kept. Older runs survive as their final records.

## Persistence
- **Slots.** Atomic version 10 envelopes (`p10_chronicle`) in `user://towngame/p10/<normal|scoring>`. Each file nests the slot's complete canonical P9 version 9 content (`p9`) next to the run (number, opening generation), status, total, folded months and rows.
- **Decoding.** The unchanged P9 codec validates the nested settlement and recomputes its last month from the fixed opening. P10 then checks:
  - the run fits the generation, and rows plus folded months equal the nested sealed months;
  - the last row is exactly `P10Chronicle.row()` of the nested month;
  - every row recomputes its own score and follows the previous row (date, generation, residents, stores, running total, non-decreasing development) and the first row starts from the opening;
  - only the last row may be an overthrow, and total and status follow from the rows and agree with the nested objective.

  Tampered, reordered, relabelled or inconsistent files fail. Other versions or kinds are unsupported and are never migrated. The P1–P4 directories and the P5–P9 roots are refused before any storage access.
- **Run ids.** A new run takes the next run number in the next immutable slot generation (`normal_run_000003`), so ids are distinct across restarts and cold reopen. A new Normal slot continues after the highest recorded run number. The run number never feeds the simulation or its streams.
- **Records.** Ended Normal runs are kept in `user://towngame/p10/records` as version 10 envelopes (`p10_records`). Generation *n* holds *n* immutable records, ids are unique and run numbers increase. Each record is earned at most once per actual defeat:
  1. The terminal slot is saved first, by the Seal.
  2. The record is then appended idempotently. The same id with identical content is a no-op, and a different record with the same id is refused.
  3. After an uncertain or failed write the book is read back, so a retry never duplicates a record.
  4. Opening an ended Normal run reconciles its record. A new run is refused while its record is not saved.

  The Score challenge and abandoned runs never read or write the records.
- **For P11.** The stable input is the record (`P10RecordsCodec.record_schema()`): `id`, `serial`, `slot`, `reason` (`overthrown`), `rules`, `score`, `months`, `survived`, `start_index`, `end_index`, `started_generation`, `final_generation`, `peak_population`, `peak_development`, `final_population`, `best_points`, `best_index`, `crises`, `completed`, `policy_changes` and `shortage_months`. P11 should consume these records by id, convert `score` under its own rule set, and never re-derive them from slot files. P10 grants no Legacy.

## Settlements
- **Normal.** The P9 Normal opening: March 1250, the same town, policies and streams, run 1. It is endless and scored until an actual overthrow.
- **Score challenge** (fixed, practice only). The P9 Governance opening: June 1252, world pressure 27, 40 people in 12 homes (48 places), Food 1, two on food, Very high taxes, Strict rations and Closed immigration. Unrest is 85 and Legitimacy 30. Summer is precommitted, no new crisis begins, and the nine event draws are still made.
- **Objective.** Score at least **150 points** in **3 sealed months**. The attempt is judged at the third Seal: complete with at least 150 points, otherwise failed. An overthrow always takes precedence and keeps the points earned before it. It never enters the Normal records. No stance is hard-coded: any plan that reaches the target wins. The maximum without newcomers is 152.

## Fixture routes (independent reference and tests)
| Route | June | July | August | Result |
|---|---|---|---|---|
| **Unchanged** (defeat) | 6 of 15 food, food 40 %, ⌊40 × 0.40 × 1.27⌋ = **20** | overthrown (P9 roll 3097 < risk 3988): **0** | — | **overthrown, 20 points** |
| **Prepared** (win): Normal taxes, Full rations, Food 5 | fully supplied, ⌊40 × 1.27⌋ = **50** | **51** (×1.28) | **51** (×1.29) | **complete, 152** |
| **Underfed** (stalled): Normal taxes, Full rations, Food 4 | 11 of 12 food, 91.66 %, **46** | 10 of 12, 83.33 %, **42**; two hard months, 4 people leave | 36 people, 10 of 11, 90.90 %, **42** | **failed, 130** |

Unrest stays below 80 on the prepared and underfed routes (79, 73, 67), so their risk is 0.

## UI
- **Chronicle tab.** It sits in the rail after Governance and is available after a run ends. It shows the run summary, important events and a compact chronological timeline. The latest 48 months are shown first, with **Show earlier months** for the rest. Tapping a month expands its saved summary in the report style; nothing in it is raw debug. For Normal it also lists the records.
- **Overview.** A compact score card shows the exact score, the last month's breakdown and the contingent estimate. After an end, a result card shows the reason, final score, months sealed and survived, peak population, development, best month and key events, the record state (with **Save record again** when pending), **New run** and **Open Chronicle**.
- **Confirmations.** For an active Normal run, Restart becomes **Abandon run**, and its dialog says the run earns no record or reward and that closing never abandons. An ended run's **New run** is a terminal acknowledgement. The Last month popup adds a **Score** card.
- **Selector.** Normal and Score challenge, the concise records (best and latest three), and the quiet Archive. Archive chain: P10 → P9 (**Governance archive**, whose Back returns here) → P8 → P7 → P6 → P5. Back on the P10 selector asks to close.
- **Layout.** The eight-entry rail uses 48 px buttons (46 px when short), and timeline rows are 48 px. Layout is checked at 1280×590, 1600×900 and 2772×1280 (scale 2.166) and with safe insets. Debug stays separate and adds the P10 Chronicle replay.

## Verification
Run `pwsh -File scripts/verify_p10.ps1` from the checkout, or for example `-Only test_p10_rules,test_p10_persistence,test_p10_ui_flow`. The runner:
- uses disposable user data
- runs every P1–P9 suite plus `test_p10_rules`, `test_p10_persistence` and `test_p10_ui_flow`
- runs separate create/reopen processes for P5–P10 (`tests/p10_cold_reopen.gd`)
- runs the entry-point diagnostics: P4 `bba281d0`, P6 `8c603b11`, P7 `6dc7f959`, P8 `dab0a490` and P9 `94650074` must MATCH, and P10 is reported with its digest
- runs the P2/P3/P4 Python replays and the P7, P8, P9 and P10 Python/Godot references. The P10 pair is `tests/run_p10_reference.gd` against `tests/reference/p10_chronicle_reference.py`: a 3,600-case score table and the three routes month by month.

The P10 replay (`app/p10_replay_diagnostic.gd`) runs the three challenge routes, a steady Normal run of up to 120 months and the P9 Normal schedule until its overthrow, twice. `PINNED_SHA256` is the independently observed f4d1c061566211b94ab1f310926dda9078956346ae525e1e2669aa529135fb7e. Debug reports MATCH f4d1c061.

Intentional changes to earlier checks: the default-entry assertions of the P2–P9 UI suites now expect `p10_main.tscn`. `test_p9_ui_flow` and `p9_cold_reopen` load `p9_main.tscn` directly. Two P9 selector checks now expect the governance archive's Back to current settlements instead of a close request. Each is replaced one for one.

## Status and limitations
- Staging verification on 2026-12-25: 33 suites, 45744 checks, 603 separate cold-process checks = **46347 automated checks**, zero failures. All five prior replay pins and P10 MATCH f4d1c061; verified combined replay 187 months, including 120-month steady Normal and terminal scored Normal. Independent Python/Godot chronicle reference b28a28b4389b1662ca1a02ddc40aa9380110d1eb66390c8e62e05a6b59737913. 756 native render/route checks passed across 1280x590,1600x900,2772x1280; visual screenshots inspected. Windows export startup/reopen and six replay pins passed. Signed single ARM64 APK v0.10.0 code22, package com.towngame.game, landscape, established signer, SHA-256 AA81DAD4DD04B2D179B3C23D12D2E1D1DF256BF52B9C413319424AF78F439C4C, 28300242 bytes; no requested permissions. Previous save hashes unchanged. Debug included. Independent verification in the actual Cukipuki checkout repeated all 46,347 automated checks successfully, including all six diagnostics and independent references. On 2026-12-25 at 14:48 CET, the owner confirmed the Score challenge worked and Debug MATCH. Overall physical Android acceptance recorded; individual on-device checks were not independently observed.
- **Verified routes.** Prepared 152, underfed 130 (failed), unchanged 20 (overthrown), steady Normal survives 120 months with 7,540 points; scheduled Normal ends with a valid record of 4,066 points after 58 survived months and one terminal month. Balancing remains provisional.
- **Cost of history.** The store keeps every generation, and every generation carries the run's rows. Disk use and cold-start validation therefore grow with the months of a run, bounded per file by the 240-row cap. Compaction or pruning is not in scope.
- **Records.** The records hold final summaries only. Full monthly archives of earlier runs are not kept.
