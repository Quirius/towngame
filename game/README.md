# TownGame playable settlement

## P20 Difficulty and Progressive Onboarding (0.20.0-p20 code 37, accepted)

[Rules, architecture, evidence and the Stage C2 handoff](../docs/P20_DIFFICULTY.md). The Ambitions open, and then an irrevocable Normal or Hard choice before the region, as free permanent Legacy achievements. Saves, records and profile live under `user://towngame/p20`. The [P20 player scene](ui/p20_main.tscn) is `run/main_scene`, and P19 stays playable through the Archive.

Debug adds the compact **P20 difficulty replay**: the Proving Ground route on Hard, run twice in memory. `--towngame-replay-diagnostic` prints it as the 16th line, after the 15 unchanged earlier lines.

**Status:**
- Stages A and B verified. Full calibration passed all 168 runs (84/84 exact P19 Normal pairs); no coefficient changes.
- Both full and compact replay candidates reproduced across two processes and reviewed pins set in the verifiers. Compact Debug MATCH 791ad8ce.
- 90,578 checks passed on staging and installed checkout each (77,125 suite, 1,555 cold, 11,898 native); all 16 replay pins and independent references matched. Signed landscape ARM64 APK and Windows package verified; owner confirmed Proving Ground completion and Debug MATCH 791ad8ce on 2026-12-31.

```
.\scripts\verify_p20.ps1
.\scripts\verify_p20_full.ps1 -Native
```

## P19 Ambitions (archived, 0.19.0-p19)

[Approved rules, exact calibrated targets, architecture and handoff](../docs/P19_AMBITIONS.md). One optional Ambition per run, chosen after the region reveal; saves, records and profile under `user://towngame/p19`. The [P19 player scene](ui/p19_main.tscn) is `run/main_scene`; P18 stays playable through the Archive. **Status:** Stage A and Stage B verified by Dot; Stage C calibration (84 initial and 36 revised runs), independent reference and replay pin, and four native P19 layouts verified. Full staged and installed regression passed (87,039 checks and 15 replay pins). Signed Android and Windows builds verified; owner completed Ambition Trial and confirmed Debug MATCH on 2026-12-31.

```
.\scripts\verify_p19.ps1 -StageC
.\scripts\verify_p19.ps1 -CalibrateP19 -P19CalibrationRepeat -Only test_p19_ambitions
```

## P18 Settlement Specialization (archived, 0.18.3-p18)

[Owner-approved rules and provisional catalogue](../docs/P18_SPECIALIZATION.md). Four economic primary identities based on chosen cards alone, permanent recognition at 4, tiers 7/10, guaranteed next eligible exclusive option and six hybrids; no passive tier or score bonus. One unified 48-card pool, P17 housing and economics unchanged. Practice Guild Charter prepared through genuine resolver history; four milestone choices and approximately nine Seals on the verified route. P17 remains archived intact.

**Status:** P18.3 verified, 81,096 final checks (65 suites, separate cold reopen and native layouts), all 14 replay pins and signed APK/Windows packages matched. Owner P18.1 Guild Charter and Debug MATCH passed. P18.2 fresh entry uses a strictly validated packaged checkpoint with authentic fallback (PC median 2.225 to 0.795 s); diagnostic Android resume took 10-11 s for 52-53 prior generations, restart 575 ms. P18.3 retains older verified Guild Charter checkpoints byte-for-byte in an archive and reduces active recovery to the latest groups and last two Seals (48 archived, four active in reproduced 52-file case, 7.726 to 0.567 s on PC). First open after updating can still be slow once; Normal unchanged. Owner confirmed P18.3 Android reopen just over one second after initial migration and approved publication on 2026-12-31. Guild Charter restart is visible in Overview and the offer modal. Guided route: Granary 124, Field boundaries 136, Farm 148, Shelterbelts 160; no rerolls. Use Prepare suggested practice plan before each manual Seal. PC benchmark month 60: refresh 735 to 55 ms, Seal 1165 to 749 ms.

```
.\scripts\verify_p18.ps1 -Native
```

## P17 Milestone Cards (archived, 0.17.0-p17)

[Owner-approved rules, catalogue, Charter Year route and verification](../docs/P17_MILESTONE_CARDS.md). The [P17 player scene](ui/p17_main.tscn) uses a single three-card pop-up at the founding and each new peak population milestone; one free building, individual upgrade, permanent technology, reroll or fortune card, then choose before Seal. Automatic housing, geography, economic and governance decisions remain. Projects and research queues are removed; AP hidden. Three rarity tiers, region and choice affinity weighting, seven Legacy talents. P16 Normal and earlier scenes/records stay in the Archive; all earlier challenges in one menu. P17 saves under `user://towngame/p17/<normal|charter>`, records and profile; practice has no LP. Debug adds P17 replay.

**Status:** owner-approved, implemented and verified on the installed checkout: 57 suites (64,249 checks), 1,091 cold create/reopen checks and 6,326 native layout checks, zero failures. 60 calibration runs passed. All 13 replay pins matched, including P17 MATCH 825aaa8b. Windows and signed ARM64 Android v0.17.0-p17 (code 30) packaged and verified; owner confirmed Charter Year and Debug MATCH on 2026-12-28. P17 accepted.

```powershell
.\scripts\verify_p17.ps1 -Native
.\scripts\verify_p17.ps1 -Only test_p17_cards,test_p17_rules,test_p17_persistence,test_p17_controller,test_p17_ui_flow
```

## P16 Starting Geography (archived, 0.16.0)

[Owner-approved rules, coefficients, Timber Road route and verification](../docs/P16_STARTING_GEOGRAPHY.md). The archived [player scene](ui/p16_main.tscn) is the P15 ledger with P16 settlements: **Normal** (March 1250, exactly P15 Normal in a starting region drawn once for the run: Fertile plains, Wooded uplands or River crossroads, each with one of two traits) revealed on Overview before the first month (Begin, no reroll). The region scales job output (with an exact carry), Market capacity and per-good import and export availability, and crisis harm; it never adds score. **Challenges** lists Timber Road first, then the P15 Research challenge (P15 scene) and every earlier challenge. **Archive** opens P15 Normal first under its own rules, saves and profile. Saves: `user://towngame/p16/<normal|geography>`, `records`, `profile`; nothing earlier is read, migrated or changed. Debug adds the P16 geography replay (MATCH 429063c2).

**Status:** accepted 2026-12-28; 64,093 automated/native checks, 108 calibration runs; verified Windows and signed Android exports. Timber Road and Debug MATCH 429063c2 confirmed.

```powershell
.\scripts\verify_p16.ps1 -Native
.\scripts\verify_p16.ps1 -Only test_p16_geography_coefficients,test_p16_rules,test_p16_persistence,test_p16_ui_flow
.\scripts\calibrate_p16.ps1
```

## P15 Research and Knowledge (archived, 0.15.0)

[Owner-approved rules, coefficients, challenge route and verification](../docs/P15_RESEARCH_KNOWLEDGE.md). The archived [P15 player scene](ui/p15_main.tscn) extends the P14 economy with a Scholar's Hall, persistent scholars and three contextual discoveries that unlock construction (Irrigation works, Granary upgrades, Infirmaries). Commissioning shares the monthly action point with construction, uses opening Coin, and work charges Coin as it is done. Ongoing research costs can take the treasury below zero; new commissions and imports cannot use credit. Tax and exports repay arrears; depth and duration of debt add political pressure. Research is shown in Projects, scholar assignments in People, the signed treasury in Economy and the top bar. P14 Normal is archived with its original save and rules, and all prior challenge scenes remain in one Challenges menu. P15 saves are isolated under `user://towngame/p15/<normal|research>`, records and profile.

**Status:** implemented; 52,436 automated checks, 36 calibration runs, independent reference and all eleven replay pins passed. Debug MATCH a388c579. 3,231 native layout checks passed. Windows and signed Android exports verified; owner confirmed the Research challenge and Debug MATCH a388c579 on 2026-12-27. P15 accepted.

```powershell
.\scripts\verify_p15.ps1 -Native
.\scripts\verify_p15.ps1 -Only test_p15_rules,test_p15_persistence,test_p15_ui_flow
.\scripts\calibrate_p15.ps1
```

## P14 Production and Market upgrades (archived, 0.14.0)

[Owner-approved P14 rules, coefficients, Production challenge route and verification](../docs/P14_PRODUCTION_MARKET_UPGRADES.md). The archived [P14 player scene](ui/p14_main.tscn) is the P13 ledger scene with P14 settlements: **Normal** (March 1250, exactly P13 Normal plus production: a Sawmill turns surplus Wood into Planks above a Wood reserve, Planks trade with one more standing order and pay for one Market upgrade per finished Market; an overthrow earns floor(score / 100) LP once in the P14 profile), **Legacy** (the P14 profile), **Challenges** (the P14 Production challenge first, then the P13 Trade challenge in the P13 scene and every earlier challenge) and **Archive** (P13 Normal under the P13 rules first, then P12 down to P5). Saves: `user://towngame/p14/<normal|production>`, `records`, `profile`; nothing earlier is read, migrated or changed. Planks are the fifth top-bar resource; People has a Sawmill card; Economy a Planks market row and a Sawmill and Planks card; Debug adds the P14 production replay (MATCH aaf1579e).

**Status:** implemented, tested and owner-accepted on 2026-12-27. 51,607 automated and 2,088 native checks, 36 calibration runs, all ten pinned replays, Windows and signed Android exports. Production challenge complete; Debug MATCH aaf1579e.

```powershell
.\scripts\verify_p14.ps1
.\scripts\verify_p14.ps1 -Only test_p14_rules,test_p14_persistence,test_p14_ui_flow
.\scripts\verify_p14.ps1 -Only test_p14_ui_flow -Native
.\scripts\calibrate_p14.ps1
```

**New files**
- `domain/`: p14_market.gd, p14_rules.gd, p14_town.gd, p14_state.gd, p14_plan.gd, p14_forecast.gd, p14_month.gd, p14_score.gd
- `app/`: p14_run_kind.gd, p14_month_controller.gd, p14_record_book.gd, p14_strategy.gd, p14_replay_diagnostic.gd
- `persistence/`: p14_generation_codec.gd, p14_records_codec.gd
- `ui/`: p14_main.tscn, p14_main_ui.gd, p14_feedback.gd
- `tests/`: test_p14_rules.gd, test_p14_persistence.gd, test_p14_ui_flow.gd, p14_cold_reopen.gd, p14_layout_probe.gd, run_p14_calibration.gd, run_p14_reference.gd, reference/p14_production_reference.py
- scripts/verify_p14.ps1, scripts/calibrate_p14.ps1

**Changed files**
- project.godot: entry scene; export_presets.cfg: Android code 27, `0.14.0-p14`, `build/android/TownGame-P14-v0.14.0-debug.apk` (package and signing unchanged).
- ui/p3_icons.gd (one added icon kind, `planks`) and ui/p3_theme.gd (one added resource colour); nothing existing changed.
- The default-entry assertions of the P2-P13 UI suites; p13_cold_reopen now mounts `res://ui/p13_main.tscn` directly.

## P13 Regional Market (archived as Market Normal, 0.13.0)

[Owner-approved P13 rules, coefficients, Trade challenge route and verification](../docs/P13_REGIONAL_MARKET.md). The [P13 player scene](ui/p13_main.tscn) is the P12 ledger scene with P13 settlements: **Normal** (March 1250, exactly P12 Normal plus the Regional Market: one standing order per Food, Wood and Stone, monthly quotes and availability, one shared trade capacity that Markets raise; an overthrow earns floor(score / 100) LP once in the P13 profile), **Legacy** (the P13 profile), **Challenges** (the P13 Trade challenge first, then the P12 Sick harvest in the P12 scene and every earlier challenge) and **Archive** (P12 Normal under the P12 rules first, then P11 down to P5). Each earlier settlement opens directly in its own scene and save; Back returns here. Saves: `user://towngame/p13/<normal|trade>`, `records`, `profile`; nothing earlier is read, migrated or changed. Economy has the Regional Market card; Debug adds the P13 market replay (MATCH a158cea2).

**Status:** implemented, verified and owner-accepted on 2026-12-27; Trade challenge complete and Debug MATCH a158cea2.

```powershell
.\scripts\verify_p13.ps1
.\scripts\verify_p13.ps1 -Only test_p13_rules,test_p13_persistence,test_p13_ui_flow
.\scripts\verify_p13.ps1 -Only test_p13_ui_flow -Native
.\scripts\calibrate_p13.ps1
```

**New files**
- `domain/`: p13_market.gd, p13_rules.gd, p13_town.gd, p13_state.gd, p13_plan.gd, p13_forecast.gd, p13_month.gd, p13_score.gd
- `app/`: p13_run_kind.gd, p13_month_controller.gd, p13_record_book.gd, p13_strategy.gd, p13_replay_diagnostic.gd
- `persistence/`: p13_generation_codec.gd, p13_records_codec.gd
- `ui/`: p13_main.tscn, p13_main_ui.gd, p13_feedback.gd
- `tests/`: test_p13_rules.gd, test_p13_persistence.gd, test_p13_ui_flow.gd, p13_cold_reopen.gd, p13_layout_probe.gd, run_p13_calibration.gd, run_p13_reference.gd, reference/p13_market_reference.py
- scripts/verify_p13.ps1, scripts/calibrate_p13.ps1

**Changed files**
- project.godot: entry scene; export_presets.cfg: Android code 26, `0.13.0-p13`, `build/android/TownGame-P13-v0.13.0-debug.apk` (package and signing unchanged).
- The default-entry assertions of the P2-P12 UI suites; p12_cold_reopen now mounts `res://ui/p12_main.tscn` directly.

## P12 balance (archived as Balanced Normal, 0.12.0)

[Owner-approved P12 rules, coefficients, verification and calibration](../docs/P12_BALANCE.md). The default [player scene](ui/p12_main.tscn) is the P11 ledger scene with P12 settlements: **Normal** (March 1250 under the P12 rules: finite Food/Stone/Wood storage with visible overflow, Granary, Stockyard and Logging camp, rising locked expansion costs, homes for the immigration openings, cover for the sick, taxes earned by work with a lasting High/Very high burden, a harder crisis curve, milestone and survival score; an overthrow earns floor(score / 100) LP once in the P12 profile), **Legacy** (the P12 profile), **Challenges** (the P12 Sick harvest first, then every earlier challenge) and **Archive** (P11 Legacy Normal under its old rules first, then P10 down to P5). Each earlier settlement opens directly in its own scene and save; Back returns here. Saves: `user://towngame/p12/<normal|harvest>`, `records`, `profile`; nothing earlier is read, migrated or changed. Debug adds the pinned P12 balance replay MATCH (a1a6be21).

**Status:** implemented and verified in staging and the actual checkout (50,203 automated checks, zero failures; 432 native layout checks). Windows packaged replay and signed landscape ARM64 APK verified. Owner accepted the provisional balance baseline; physical challenge completion and on-device replay were not explicitly reported.

```powershell
.\scripts\verify_p12.ps1
.\scripts\verify_p12.ps1 -Only test_p12_rules,test_p12_persistence,test_p12_ui_flow
.\scripts\verify_p12.ps1 -Only test_p12_ui_flow -Native
.\scripts\calibrate_p12.ps1
```

**New files**
- `domain/`: p12_rules.gd, p12_town.gd, p12_state.gd, p12_plan.gd, p12_forecast.gd, p12_month.gd, p12_crises.gd, p12_policy.gd, p12_score.gd
- `app/`: p12_run_kind.gd, p12_month_controller.gd, p12_record_book.gd, p12_strategy.gd, p12_replay_diagnostic.gd
- `persistence/`: p12_generation_codec.gd, p12_records_codec.gd
- `ui/`: p12_main.tscn, p12_main_ui.gd, p12_feedback.gd
- `tests/`: test_p12_rules.gd, test_p12_persistence.gd, test_p12_ui_flow.gd, p12_cold_reopen.gd, p12_layout_probe.gd, run_p12_calibration.gd, run_p12_reference.gd, reference/p12_balance_reference.py
- scripts/verify_p12.ps1, scripts/calibrate_p12.ps1

**Changed files**
- project.godot: entry scene and description; export_presets.cfg: Android code 25, `0.12.0-p12`, `build/android/TownGame-P12-v0.12.0-debug.apk` (package and signing unchanged).
- ui/p11_main_ui.gd: additive hooks only (controller factory, slot keys, return scene) and route entries that name a slot open it directly; key-less entries behave as before.
- The default-entry assertions of the P2-P11 UI suites; test_p11_ui_flow and p11_cold_reopen now mount `res://ui/p11_main.tscn` directly.

## P11 Legacy progression (archived as Legacy Normal)

[Owner-approved P11 rules and phone procedure](../docs/P11_LEGACY_PROGRESSION.md). A defeated Normal run earns floor(score/100) permanent LP exactly once; spend it between runs on four ranked talents. A separate Legacy challenge tests defeat, reward, purchase and another town. One flat Challenges menu reaches every previous scenario and Back returns directly; Archive retains prior Normal settlements. The real Legacy starts fresh and practice does not change it. Debug remains included. Staging and actual checkout verification: 49,064 automated checks, 774 native render/route checks, P11 replay MATCH b5e85ffa, Windows and signed ARM64 v0.11.0 verified; owner accepted P11 on Windows on 2026-12-25, confirming the challenge completed and Debug MATCH. Physical Android testing of P11 was not reported. M2 complete.

## P11 UI polish (pre-M3)

[UI polish scope and verification](../docs/UI_POLISH.md). Compact medieval ledger, exact stock changes with arrows, grouped menu, expandable score and forecast details, improved People and Governance layout. Final staging and actual Cukipuki checkout verification: 49,266 automated checks (48,598 across 36 suites plus 668 separate cold-process checks), zero failures; all seven pinned replays including P11 MATCH b5e85ffa; independent Python/Godot reference. 1,086 native GPU route/layout checks (362 at each of 1280x590, 1600x900 and simulated POCO 2772x1280 with safe insets); screenshots visually inspected, including compact People columns on POCO. Windows startup/reopen and seven replay pins verified; signed single landscape ARM64 APK v0.11.1-p11-ui, code 24, 28413413 bytes, SHA-256 6EEB1EEF39FBD0DC44570BAAA2C5B354E845FADD9C79AAF8C43A18161732115F. Existing save hashes unchanged, Debug included. Owner accepted the redesigned Android UI on 2026-12-26 after a full-run playtest, describing it as much better and quite playable. Separate simulation balance issues were identified; see UI_POLISH.md.

## P10 Chronicle and scoring (archive)

The [owner-approved P10 packet](../docs/P10_CHRONICLE_SCORING.md) makes the default [player scene](ui/p10_main.tscn) a selector with **Normal** (a scored, endless run from March 1250) and the **Score challenge** (the P9 Governance opening in June 1252), plus the concise Normal run records.
- **Score.** Every sealed month you survive scores (residents + permanent job places of completed buildings) × the lowest of food, heating and homes coverage × (100 % + world pressure %, at most 2×). An overthrown month scores 0; earlier points stay. Overview shows the exact score, last month's breakdown and an estimate that counts only if the Seal survives.
- **Chronicle tab.** It sits after Governance and stays open after a run ends. It shows the run summary, important events and every sealed month in order in ordinary runs (latest 48 first, **Show earlier months** for the rest; extraordinary runs over 240 months retain exact summarized earlier totals). Tap a month for its saved summary.
- **Runs.** A Normal run ends only by an overthrow, which saves one record. Restart on an active run is **Abandon run**, which needs confirmation and earns no record. Closing, Back and Scenarios never end a run. An ended run shows its result, record state and **New run**; a new run is refused until the record is saved.
- **Score challenge.** Score 150 points in three months. Verified winning route (Godot and independent Python reference): Governance → Normal taxes and Full rations, People → Food 5, Seal three times (50, 51, 51 = 152, complete). Unchanged it is overthrown after 20 points; Food 4 fails with 130. It is practice only and never a Normal record.
- **Saves.** Version 10 generations in `user://towngame/p10/<normal|scoring>` nest the P9 content; records live in `user://towngame/p10/records`. **Archive** opens the P9 selector (**Governance archive**), whose Back returns here. Nothing is migrated or deleted.
- **Debug.** Debug keeps the P4, P6, P7, P8 and P9 pins and adds the P10 Chronicle replay (MATCH f4d1c061). `--towngame-replay-diagnostic` prints all six.

```powershell
.\scripts\verify_p10.ps1
.\scripts\verify_p10.ps1 -Only test_p10_rules,test_p10_persistence,test_p10_ui_flow
```

**New files**
- `domain/`: p10_chronicle.gd, p10_state.gd
- `app/`: p10_run_kind.gd, p10_transaction.gd, p10_month_controller.gd, p10_record_book.gd, p10_replay_diagnostic.gd
- `persistence/`: p10_generation_codec.gd, p10_records_codec.gd
- `ui/`: p10_main.tscn, p10_main_ui.gd, p10_feedback.gd
- `tests/`: test_p10_rules.gd, test_p10_persistence.gd, test_p10_ui_flow.gd, p10_cold_reopen.gd, p10_record_fault_io.gd, run_p10_reference.gd, reference/p10_chronicle_reference.py
- scripts/verify_p10.ps1

**Changed files**
- project.godot: entry scene and description.
- ui/p9_main_ui.gd: archive heading and Back to P10.
- The default-entry assertions of the P2–P9 UI suites.
- test_p9_ui_flow and p9_cold_reopen, which now load `res://ui/p9_main.tscn` directly, and two P9 selector checks (Back now returns to the current settlements).

**Status:** staging and actual checkout verification complete, 46,347 automated and 756 native layout checks passed; signed Android v0.10.0 and Windows verified; owner confirmed the Score challenge and Debug MATCH on 2026-12-25. See the [P10 status and limitations](../docs/P10_CHRONICLE_SCORING.md#status-and-limitations).

## P9 governing policies (retained)

The [owner-approved P9 packet](../docs/P9_GOVERNING_POLICIES.md) made the [P9 player scene](ui/p9_main.tscn), now opened from P10's Archive, a selector with two settlements. **Normal** is the P8 Normal opening with the default policies Normal, Full and Controlled. **Governance** starts in June 1252 under the old lord's Very high taxes, Strict rations and Closed immigration, with Unrest 85 and Legitimacy 30.
- **Governance tab.** It sits in the rail between Economy and Scenarios. Each family's stances are free touch buttons. A change applies to the month you seal it in, then holds the family for three months (the exact next date is shown). The tab shows each stance's exact effects: Coin from taxes, the household top-up need, the food cap with withheld food apart from store and override shortfalls, and the immigration limit. It also shows what people are used to, the shock of a change and the grievance, plus a planned-versus-in-force comparison and **Revert policies**.
- **Other views.** Overview has a compact policy card, and its political card keeps the grievance apart from the hardship. **Last month** adds a Policies card.
- **Governance challenge.** Seal three safe, fully supplied, crisis-free months in a row and close with at least 24 Coin. Verified path: Governance → Normal taxes and Full rations, People → Food 5, then Seal three times (Unrest 79, 73, 67; Coin 18, 21, 24); it completes in September 1252. Unchanged, the second Seal is overthrown.
- **Saves.** Saves are version 9 generations in `user://towngame/p9/<slot>`. The quiet **Archive** button opens the P8 selector (**Crisis archive**), whose Back returns here; P7, P6 and P5 stay behind it. Nothing is migrated or deleted.
- **Debug.** Debug keeps the P4, P6, P7 and P8 pins and adds the P9 policy replay. It reports MATCH (94650074) against the verified digest, and `--towngame-replay-diagnostic` prints all five.

```powershell
.\scripts\verify_p9.ps1
.\scripts\verify_p9.ps1 -Only test_p9_rules,test_p9_persistence,test_p9_ui_flow
```

**New files**
- `domain/`: p9_policy.gd, p9_state.gd, p9_plan.gd
- `app/`: p9_run_kind.gd, p9_transaction.gd, p9_month_controller.gd, p9_replay_diagnostic.gd
- `persistence/`: p9_generation_codec.gd
- `ui/`: p9_main.tscn, p9_main_ui.gd, p9_feedback.gd
- `tests/`: test_p9_rules.gd, test_p9_persistence.gd, test_p9_ui_flow.gd, p9_cold_reopen.gd, run_p9_reference.gd, reference/p9_policies_reference.py
- scripts/verify_p9.ps1

**Changed files**
- project.godot: entry scene and description.
- domain/p4_rules.gd: an opt-in policy modifier set. Without it every path is P8's, and neutral values are exact.
- ui/p8_main_ui.gd: archive heading and Back to P9.
- ui/p3_icons.gd: one new `policy` icon.
- The default-entry assertions of the P2–P8 UI suites.
- test_p8_ui_flow and p8_cold_reopen, which now load `res://ui/p8_main.tscn` directly.

**Verified in staging and actual checkout:** 44,707 automated checks, 711 native render checks, all five replay pins, Windows and one signed ARM64 v0.9.0 APK. Owner confirmed completing the Governance challenge and replay MATCH on 2026-12-25; see the [P9 local verification](../docs/P9_GOVERNING_POLICIES.md#local-verification).

## P7 political stability (retained)

The [owner-approved P7 packet](../docs/P7_POLITICAL_STABILITY.md) makes the default [player scene](ui/p7_main.tscn) a selector with **Normal** (March 1250, endless, Unrest 10, Legitimacy 60) and **Political crisis** (March 1250, Unrest 92, Legitimacy 25). Unrest and Legitimacy are separate 0–100 values. Unrest moves toward a pressure target from the month's actual food, heating and housing shortfalls (at most +10 or −6 a month); Legitimacy grows in fully supplied months and falls with recurring hardship and actual household diversion. At every Seal the game resolves the month and then makes one overthrow check: the risk is exactly 0 below Unrest 80 and at most 50 %. Everything else follows P6.

- Overview has one compact political card: current values and state, and for the current plan the exact values after the Seal, the reasons and the exact overthrow risk. The Seal hint repeats a nonzero risk. **Last month** opens the P6 report popup, headed by the political outcome (values before → after, reasons, risk and result). The roll itself is never shown.
- Political crisis: seal three consecutive months with resulting Unrest below 80 and food, heating and homes fully met. Unchanged, the first Seal is short of food and heat and is overthrown with the fixed stream. Prepared path: on People set Stone 0, Food 10, Wood 6, then Seal five times (Unrest 86, 80, 74, 68, 62); it completes in August 1250.
- Saves are version 7 generations in `user://towngame/p7/<slot>`. The quiet **Archive** button opens the P6 seasonal selector (**Seasonal archive**) with its own saves and its own Archive to P5; its **Back to current settlements** and Android Back return here. Nothing is migrated or deleted.
- Debug keeps the P4 replay pin `bba281d0` and the P6 seasonal pin `8c603b11` and adds a repeatable in-memory P7 political replay (MATCH `6dc7f959`). `--towngame-replay-diagnostic` prints all three.

```powershell
.\scripts\verify_p7.ps1
.\scripts\verify_p7.ps1 -Only test_p7_rules,test_p7_persistence,test_p7_ui_flow
```

New files: domain/p7_politics.gd, p7_state.gd; app/p7_run_kind.gd, p7_transaction.gd, p7_month_controller.gd, p7_replay_diagnostic.gd; persistence/p7_generation_codec.gd; ui/p7_main.tscn, p7_main_ui.gd, p7_feedback.gd; tests/test_p7_rules.gd, test_p7_persistence.gd, test_p7_ui_flow.gd, p7_cold_reopen.gd, run_p7_reference.gd, reference/p7_politics_reference.py; scripts/verify_p7.ps1. Changed: project.godot (entry scene), ui/p6_main_ui.gd (archive heading and Back to P7), the default-entry assertions of the P2–P6 UI suites, and the P6 UI suite and P6 cold check, which now load `res://ui/p6_main.tscn` directly. P4 rules and P6 climate, replay and codec are unchanged. 36,361 automated checks in both staging and actual checkout, 10,201 independent risk combinations, 693 native render/route checks and independent Python/Godot reference passed; Windows and signed ARM64 v0.7.0/v0.7.1 verified; owner confirmed physical acceptance and MATCH on 2026-12-24: see the [P7 status](../docs/P7_POLITICAL_STABILITY.md#status).

## P6 seasons and winter survival (retained)

The [approved P6 packet](../docs/P6_SEASONAL_SURVIVAL.md) made the [P6 player scene](ui/p6_main.tscn), now opened from P7's Archive, a seasonal selector with **Normal** (March 1250, endless) and **Hard winter** (October 1250). Overview shows the date, season, this month's exact weather and its food and heating effects, a broad next-season outlook and, in autumn and winter, a short reserve check. Seasons change food per worker and heating demand. Everything else follows P4.

- Hard winter: Seal December, January and February with food and heating fully met. Unchanged, December is short 10 heating wood and the attempt fails. Verified path: in October set Stone 0, Food 10 and Wood 6 on People, then Seal five times; the challenge completes in March 1251.
- Saves are version 6 generations in `user://towngame/p6/<slot>`. The quiet **Archive** button opens the unchanged P5 scene (**Archived settlements**) and its `user://towngame/p5/` saves; nothing is migrated or deleted. **Back to current settlements** (or Android Back on that selector) returns to this selector, and since P7 the same pair on this selector returns to P7. **Last month** on Overview opens a scrolling popup with the previous sealed month (weather, stores before and after, household supply, people and homes, labor changes, projects); it reads the saved outcome and never changes the plan.
- Debug keeps the P4 replay pin `bba281d0` and adds a separate in-memory seasonal replay. `--towngame-replay-diagnostic` prints both.

```powershell
.\scripts\verify_p6.ps1
.\scripts\verify_p6.ps1 -Only test_p6_rules,test_p6_persistence,test_p6_ui_flow
```

New files: domain/p6_climate.gd, p6_state.gd; app/p6_run_kind.gd, p6_transaction.gd, p6_month_controller.gd, p6_replay_diagnostic.gd; persistence/p6_generation_codec.gd; ui/p6_main.tscn, p6_main_ui.gd, p6_feedback.gd; tests/test_p6_rules.gd, test_p6_persistence.gd, test_p6_ui_flow.gd, p6_cold_reopen.gd. Shared P4 rules, forecast, resolver and envelope decoder gained optional climate modifiers; empty is the historical code path. 32,753 automated checks (21 suites plus cold process checks) and 390 native GPU checks passed; all 32,753 automated checks also passed in the actual checkout. Windows and signed ARM64 v0.6.0/v0.6.1 Android builds verified. Owner completed Hard winter and confirmed the seasonal replay was shown. The v0.6.2 navigation/report patch passed 33,406 automated checks in staging and the actual checkout and 642 native render checks, Windows and same-signer signed Android export. Owner accepted the v0.6.2 phone retest on 2026-12-24 ("Works well"); P6 complete, P7 requires separate scope approval. See the [P6 status](../docs/P6_SEASONAL_SURVIVAL.md#status).

## P5 player entry and verification (retained)

The [approved P5 packet](../docs/P5_PLAYABLE_LOOP.md) covers the endless Normal settlement, Heating shortage and Construction. The [P5 player scene](ui/p5_main.tscn) was the default until P6 and opens from the P6 selector's Archive button. It shows a compact landscape selector. Pick a settlement to start or resume it. Use People to assign workers, Projects for construction and Economy for costs. Overview shows the objective, the last sealed report, the upcoming forecast and the only Seal button. Scenarios returns to the selector. A confirmed Restart affects only the open settlement.

- Normal keeps the P4 opening and rules. Each P5 settlement has its own version 5 generations in `user://towngame/p5/<scenario>`. The existing P1 through P4 saves and scenes remain separate. No migration.
- Heating starts with a stalled Farm and a shortage of four units of heating wood. Assign eight Wood workers and Seal three supplied months to recover and complete the original Farm.
- Construction starts with both projects stalled and no free workers. Set Stone to zero and Wood to seven. Seal twice to finish both original projects without hardship. Cancelling an original target or suffering Construction hardship makes the attempt unwinnable. Ended attempts show the outcome and offer Restart or Scenarios.

Run the [headless checks](../scripts/verify_p5.ps1) from the checkout root in PowerShell. Each run verifies an isolated data directory before opening a save. The second command selects only P5 and its separate-process reopening check.

```powershell
.\scripts\verify_p5.ps1
.\scripts\verify_p5.ps1 -Only test_p5_persistence,test_p5_ui_flow
```

Staging evidence on 2026-12-24 includes Godot 4.8 headless import and startup, 15,244 P1–P4 checks, 478 P5 persistence and replay checks, 5,855 P5 viewport UI checks and 76 checks across two processes. All passed. The CLI and Debug retain the shared 100-month P4 diagnostic, which matched the Python reference. See the [P5 verification evidence](../docs/P5_PLAYABLE_LOOP.md#staging-evidence) for exact paths, results and hashes. The tests cover simulated POCO geometry, safe insets and engine touch events. Independent checkout verification repeated all 21,653 automated checks successfully. Native RX590 GPU rendering passed 300 checks across three screen sizes; Windows native startup and replay, signed ARM64 landscape v0.5.0/code12 and v0.5.1/code13 verified with previous package and signer. See the P5 scope for artifact hashes and phone procedure; physical Android and actual signed update remain owner-side. On 2026-12-24 the owner confirmed everything worked, Debug MATCH after updating, and completion of both challenges. Overall physical Android acceptance is recorded; individual on-device checks were not independently observed. M1 complete; M2 requires separate scope approval.

## Retained P1 through P4 fixtures

P1 is the accepted monthly transaction and save/recovery foundation. P2 is the accepted
resources and households fixture using provisional quantities, not a fully balanced
economy. P1 remains runnable for regression. [Approved P1 scope](../docs/P1_MONTHLY_TRANSACTION.md);
[approved P2 scope](../docs/P2_RESOURCES_HOUSEHOLDS.md).

## P4 game UI (retained scene)

Owner-approved P4 UI packet (2026-12-24). `ui/p4_main.tscn` (`ui/p4_main_ui.gd`) was
the default scene for P4. It reuses the accepted P3 layout and components unchanged: theme,
icons, tap button, allocation slider, segment bar and momentum scroll container. The
P3 scene `ui/p3_main.tscn` and its suites are kept and still mount it directly. In the
P1-P3 tests only the two default-scene assertions changed (`test_p2_ui_flow.gd` and
`test_p3_ui_flow.gd` expected P4 at that release and checked that P3 was retained). Three icon kinds
(`build`, `pause`, `ap`) were added to `ui/p3_icons.gd`; P3 does not use them. The core,
its rules and the save format are unchanged. Saves stay in `user://towngame/p4_active_run`.

- **Layout.** The fixed top bar shows Month, People, a compact action point chip
  (Free / Reserved: this month's plan) and the four saved stock counts. A fixed rail
  holds Overview / People / Projects / Economy / quiet Debug; it uses shorter (still at
  least 44 logical px) buttons below 500 and 400 px of height. Seal is on Overview only.
- **Overview.** Projected end-of-month values (exact forecast), the action point,
  projects under way, project costs and events (start, finish, cancel; paused projects
  are folded into one row), next month (migration, freed workers, new job places),
  warnings and the last sealed month.
- **People.** The shared adult pool (on jobs / on projects / free) and job sliders. Each
  slider's limit is its own value plus the free adults. Edits beyond a limit are rejected
  with the real constraint. Nothing is clamped or moved from another job or project.
- **Projects.** Action point and finished buildings. The planned new project +
  Seal; Cancel plan returns the action point and workers) is shown apart from the
  committed projects. A Farm/Quarry catalogue shows the upfront bundle, cost per work
  unit, work units, max workers, reward and why a kind is unavailable. Each project
  card shows progress now and after Seal, the same workers control, High/Normal/Low,
  the per-month "Ahead of households" override (asks first), Pause and Plan cancel
  (asks first). A planned cancel can be withdrawn with Keep project or Undo until Seal.
  It also shows expected payment and materials still needed, and the completion reward next month. Existing projects precede the catalogue when present.
- **Economy.** Production, inflow, households, homes and projects per resource; upfront
  and work costs apart; needs; overrides and the hardship they cause.
- **Debug.** The P4 replay diagnostic (in memory, never opens a save), save status, the
  raw month trace and scroll diagnostics. `--towngame-replay-diagnostic` runs the P4
  replay on the default scene.

```sh
godot --headless --path . --import --quit
godot --headless --path . --script res://tests/test_p4_ui_flow.gd
godot --headless --path . --script res://tests/test_p4_ui_touch.gd
godot --path . -- --towngame-replay-diagnostic
# Renderer probe (needs a window/GPU; PNGs + JSON report in user://p4_probe/):
godot --path . --script res://tests/p4_render_probe.gd -- --size=1280x590 --scale=1 --scenario=planned
godot --path . --script res://tests/p4_render_probe.gd -- --size=2772x1280 --scale=2.166 --scenario=long
godot --path . --script res://tests/p4_render_probe.gd -- --size=1600x900 --scale=1 --scenario=hardship
godot --path . --script res://tests/p4_render_probe.gd -- --size=1280x590 --insets=48,20,60,24 --scenario=blocked
```

Probe scenarios: start, planned, blocked, hardship, sealed, complete, long (12 projects).
UI tests use user://p4_ui_tests; the probe uses user://p4_probe_run. Pass means exit
code 0, a final `N checks, 0 failures` line and no `SCRIPT ERROR` / `Parse Error`
lines. Re-run all P1-P4 suites as regressions. The tests use real viewport
ScreenTouch/ScreenDrag with paired emulated mouse events plus desktop mouse, wheel and
keys. They are not physical Android, emulator or IME verification.

+
imported, parsed, run or rendered yet.

## P4 core: action point and construction projects

Owner-approved P4 design (2026-12-24). The core was developed first without a scene; the P4
UI above now builds on it unchanged. P4 runs on the shared
`RunTransaction` with `P4RunKind` and on `GenerationStore` with `P4GenerationCodec`.
`P4MonthController` (app/p4_month_controller.gd) is the entry point. The rules, timing
and allocation order are documented in the domain/p4_rules.gd header. P4 saves use
envelope_version "4" / run_kind "p4_projects" in user://towngame/p4_active_run. The
controller refuses the P1, P2 and P3 directories before any storage access. Older files
in a P4 directory, and P4 files in theirs, fail closed. Nothing is migrated.

New files: domain/p4_wire.gd (P2Wire plus ordered lists), p4_rules.gd,
p4_month_state.gd, p4_plan.gd, p4_forecast.gd, p4_resolver.gd, p4_resolution.gd;
app/p4_run_kind.gd, p4_month_controller.gd, p4_replay_diagnostic.gd;
persistence/p4_generation_envelope.gd, p4_generation_codec.gd; tests/test_p4_rules.gd,
+
file was changed.

Rules in short:

- **Action point.** There is 1 action point (AP) per month, with no carryover; AP is
  not saved and always refreshes. Commissioning one new project is the only AP use. The
  plan holds at most one pending commission (`commission_*` choices), so the AP is
  reserved while it is pending. Cancelling the proposal returns the AP. The AP is spent
  only when the Seal funds the project.
- **Free actions.** Staffing, pausing (0 workers), priority, override and cancelling
  committed projects cost no AP. Organic housing is automatic.
- **Commission eligibility.** The opening stock must hold the whole upfront bundle.
  Projected production does not count. Ineligible requests are rejected without
  changing the plan.
- **Blocked commissions.** At Seal the upfront bundle must still be allocatable at the
  commission's step. If it is not, the commission is "blocked": no project, no charge,
  no AP spent and no project number used. The rest of the plan is still sealed, and the
  forecast reports the shortfall with quantities.
- **Work.** Work happens in whole units: `min(workers, remaining)` units are wanted,
  limited by `floor(available / unit cost)` per resource. Only funded units are paid
  for, and nothing is paid after completion. Work can start in the commissioning month,
  after the upfront payment, and this month's production can pay for it.
- **Allocation order.** Projects with this month's override come first, by priority.
  Then household needs, high-priority projects, housing, normal projects and low
  projects. Within one rank the oldest commission month goes first, then the project
  number, and a new commission is always newest. Each project pays its upfront bundle
  and then its work in the same step.
- **Ledger.** `closing = opening + background_applied + production - household_topup -
  project_upfront_paid - project_work_paid - housing_paid`.
- **Shared workforce.** Jobs, projects and the pending commission must together stay
  within the adult population, and the plan is rejected otherwise. Housing uses only
  unassigned workers. Assigned stalled workers stay reserved; pausing sets workers to zero. Workers of completed
  projects and of a blocked commission are idle next month. When the population
  shrinks, idle adults absorb the loss first. The remaining cut is shared by largest
  remainder over food, stone and wood jobs, then the continuing projects in id order.
- **Completion.** A completed project adds 1 to its kind's building count. Its capacity
  bonus applies from the next month, and the new places start unstaffed.
- **Cancellation.** The project is removed and its progress is discarded. Spent
  materials and the AP stay spent.
- **Project ids.** Ids are `project_NNNNNN`, monotonic and never reused. The saved
  state enforces at most one new project per sealed month and at most 32 open projects.

Provisional fixture constants (`fixture_inputs.project_kinds`; not balance):

| kind | job | upfront | per work unit | work units | max workers | capacity bonus |
|---|---|---|---|---|---|---|
| farm | food | coin 10, stone 2, wood 6 | wood 1 | 8 | 4 | +6 food places |
| quarry | stone | coin 12, wood 4 | food 1, wood 1 | 10 | 5 | +5 stone places |

The start is the same as P3: 40 people (24 adults), 10 homes, the same stocks, jobs and
P3 household/migration knobs. There are no projects, no buildings and 1 AP. There are
no fixture claims.

Controller API (`P4MonthController`; all commands are all-or-nothing and return false
with reasons in `get_errors()`):

- Lifecycle as P3: `open`, `get_phase`, `get_baseline` (committed state), `get_last_outcome`,
  `get_last_summary`, `get_seal_token`, `can_seal`, `seal(token)`, `retry_save`,
  `discard_failed_save`, `reconcile`, `get_errors`, `get_diagnostics`.
- Generic plan: `apply_edits`, `undo`, `reset_subpage("commission"|"projects"|"protection"|"workforce")`,
  `reset_all`, `get_choice_ids`, `get_plan_values`, `pending_changes`, `has_override`, `can_undo`.
- Workforce: `set_assignment(job, n)`, `set_assignments({job: n})`, `get_workforce_plan()`
  returns `{adults, capacity, jobs, projects, commission_workers, assigned_total, unassigned}`.
- Commission (uses the AP): `get_commission_options()` returns, per kind, the costs, work
  units, max workers, bonus, `total_cost`, `eligible`, `reasons` and `pending`. Also
  `commission_project(kind, workers=0, priority="normal")`, `cancel_commission()`,
  `set_commission_workers/priority/override`, `get_pending_commission()` and
  `get_action_points()` (`{per_month, reserved, available, spent_at_seal}`).
- Committed projects (free): `set_project_workers(id, n)`, `pause_project(id)`,
  `set_project_priority(id, p)`, `set_project_override(id, b)`, `cancel_project(id)` (frees
  its workers in the plan at once), `restore_project(id)` (withdraws the cancellation;
  the project stays paused), `restore_default_protection()`.
- Views: `get_projects()` lists each committed project with `committed` {workers,
  priority} next to `planned` {workers, priority, reserve, cancel, paused}, plus progress,
  remaining units, unit cost and `forecast` (this month's status, work and materials).
  `get_buildings()` returns the building counts and capacity. `get_forecast()` is the
  exact forecast: the same simulation as Seal, with nothing debited. `get_overview()`
  returns the forecast summary (projects, commission, action points, buildings, capacity
  now/next, stocks with upfront/work flows, warnings, events) plus `pending_commission`,
  `unassigned`, `forecast_errors` and `seal`.

Project views (`P4Rules.project_view`) carry `status`, which is one of none, blocked,
cancelled, paused, stalled, progressed or completed. They also carry `workers` and
`workers_unused`, progress before and after, `work_wanted` and `work_done`, `upfront`
and `work_materials` {available, needed, paid} per resource, `paid_this_month`,
`spent_to_date` (sunk cost for cancelled projects), `remaining_materials`, `limited_by`,
`blocked_by` and `capacity_bonus`.

Run (Godot 4.8; import first so the new class names register):

```sh
godot --headless --path . --import --quit
godot --headless --path . --script res://tests/test_p4_rules.gd
godot --headless --path . --script res://tests/test_p4_persistence.gd
godot --headless --path . --script res://tests/run_p4_replay.gd
python -I tests/reference/p4_replay_reference.py --quiet
```

P4 tests use user://p4_tests. Pass means exit code 0 and no `SCRIPT ERROR` / `Parse Error`
lines in the output: a runtime error aborts only the current test function. Replay
comparison: the last two lines of `run_p4_replay.gd` before its status line (final
state JSON and SHA-256) and its `coverage:` line must equal the Python output. Only then
should the digest be pinned in `P4ReplayDiagnostic.PINNED_SHA256`. Until it is pinned,
the diagnostic reports PENDING and never claims a match. The existing P1-P3 suites
should be re-run unchanged as regressions.

+
is no shell in the authoring environment.

## P3 core and provisional game UI

Workforce, staffed production, aggregate population, housing capacity and
bounded migration on the shared transaction framework: `RunTransaction` with
`P3RunKind`, `GenerationStore` with `P3GenerationCodec`; `P3MonthController`
(app/p3_month_controller.gd) is the entry point. Rules, timing and exact
thresholds are documented in domain/p3_rules.gd; every fixture input is a
provisional knob, not balance. P3 saves use envelope_version "3" / run_kind
"p3_workforce" in user://towngame/p3_active_run; the controller refuses the P1
and P2 directories before any access; P1/P2 files in a P3 directory (and P3
files in theirs) fail closed; no migration. The P3 landscape scene was the default until the P4 UI; it remains loadable, as do the P1 and P2 scenes. `P3MonthController.get_overview()` is the compact UI data
model (month, population groups, workforce/capacity/assigned/idle/housing
workers, stocks with expected changes, unmet needs, housing occupancy and
pressure, projected migration, next-month workforce, plain warnings, seal
status); the full month record is the debug trace.

```sh
godot --headless --path . --import --quit
godot --headless --path . --script res://tests/test_p3_rules.gd
godot --headless --path . --script res://tests/test_p3_persistence.gd
python -I tests/reference/p3_replay_reference.py
godot --headless --path . --script res://tests/test_p3_ui_flow.gd
godot --headless --path . --script res://tests/test_p3_ui_touch.gd
```

P3 core tests use user://p3_tests and UI tests use user://p3_ui_tests. The 100-month golden digest is pinned after independent Godot/Python agreement. See P3 verification below.

## P2 Stage B (UI)

The retained P2 scene is `ui/p2_main.tscn` (`ui/p2_main_ui.gd`): fixed Overview and
Manage resources navigation, Seal on Overview only, forecast (exact, nothing
debited) shown apart from the last sealed outcome, two sample claims with an
explicit per-month reserve override and Restore default protection. All numbers
are a provisional test fixture. P1 UI (`ui/main.tscn`, `tests/test_ui_flow.gd`)
is unchanged and still runs the P1 run. Replay status (debug builds) reads
`P2 replay self-check: MATCH (ef4ea62c)`; `godot --path . -- --towngame-replay-diagnostic`
printed the P2 digest in the P2 build (no save access); the current CLI runs P4.

```sh
godot --headless --path . --script res://tests/test_p2_ui_flow.gd
```

`test_p2_ui_flow.gd` pushes real ScreenTouch/ScreenDrag events into a SubViewport,
paired with the emulated mouse events Android derives from touch (viewport
`push_input` does not run the engine's touch-to-mouse emulation), plus real
desktop mouse and wheel events, on `user://p2_ui_tests` only. It is not hardware
Android verification.

## P2 Stage A (core)

Resources/households simulation on the shared P1 transaction framework:
`RunTransaction` (app/run_transaction.gd) is the one commit state machine,
dispatched by run kind (`P1RunKind`, `P2RunKind`); `GenerationStore` takes a
codec (P1 default, `P2GenerationCodec`). `MonthController` is the unchanged P1
API; `P2MonthController` is the P2 entry point. Rules and allocation order are
documented in domain/p2_rules.gd; fixture inputs are provisional, not balance.
P2 saves use envelope_version "2" / run_kind "p2_resources" in
user://towngame/p2_active_run; a P2 controller refuses the P1 directory before
any access, P1 files in a P2 directory (and the reverse) fail closed, no
migration. The P1 UI still runs the P1 run only.

```sh
godot --headless --path . --script res://tests/test_p2_rules.gd
godot --headless --path . --script res://tests/test_p2_persistence.gd
python -I tests/reference/p2_replay_reference.py
```

P2 tests use user://p2_tests. The 100-month golden digest is pinned after
independent Godot and Python agreement:

`ef4ea62c4020e96169c9d3dd4bb633672ff05202b1b00e1a1e7e4dc0eacabe5b`.

## Run and verify

Use Godot 4.8 stable (typed GDScript, GL Compatibility). Open project.godot or run
from this directory. The Android development package is com.towngame.game
(ARM64, landscape for P3); the Debug menu includes the read-only replay self-check.

```sh
godot --headless --path . --import --quit
godot --headless --path . --script res://tests/test_rng_state.gd
godot --headless --path . --script res://tests/test_plan_resolver.gd
godot --headless --path . --script res://tests/test_persistence.gd
godot --headless --path . --script res://tests/test_ui_flow.gd
godot --path . -- --towngame-replay-diagnostic
```

The test suites use dedicated user://p1_persistence_tests and user://p1_ui_tests
directories for disposable state. Ensure those paths hold no unrelated files.
P1 saves are app-private user://towngame/active_run; P2 uses user://towngame/p2_active_run. One active run, one
writer, no manual save/no rewind; never overwrite existing final generations.
Process-crash recovery tested; power-loss durability is not guaranteed. Unsealed
plan changes disappear on quit; the latest validated generation is loaded.

## P1 verification (2026-12-22 and 2026-12-23)

- Windows Godot 4.8 import and 899 checks after the touch fix: 131 RNG/state, 224 plan/resolver,
  296 persistence, 248 UI. Independent Python PCG32 replay matches the 100-month
  canonical state SHA256, 178d7ed98d0e710af51cd1767dc055dcdfd8f7694b5d4e5934d4771103a82b70.
- The actual source Overview and management scene rendered on RX 590 at 960×720
  and 420×820. Exported Windows x86_64 debug executable starts on GPU, replay
  diagnostic exits 0 with matching hash, and cold reopen preserves the initial
  generation unchanged. Headless UI tests cover real button handlers, including
  stale/repeated Seal, save recovery and plan/forecast separation.
- Signed Android ARM64 v0.1.0-p1 (code 1) and v0.1.1-p1 (code 2, same code,
  version-only update test) exported with identical signer, APK signature v2/v3
  verified, same package, no requested permissions and no desktop-only resources.
  Signed APK artifacts are retained locally under build/ and not committed.
  v0.1.0 SHA256: E2B0DA900602F3BC60243BA76AE41F3F72B13DF59F6603B03E47856F6CFA120B.
  v0.1.1 SHA256: B16703E90AFDF91C6AE3C3F54D0AEA922EDCCDD6C16223D311CE3FD87A78C5B0.
- Owner reported v0.1.0 could Seal but not scroll; v0.1.1 was not installed.
  Independent native ScreenTouch/ScreenDrag reproduction moved 0 pixels.
  v0.1.2 routes passive input to the touch-scroll container, fixes navigation
  above scrolling, and adds real viewport-input tests at portrait and high DPI.
  Independent repro now moves 171 pixels; 899 tests pass, actual rendered
  desktop/portrait layouts and Windows exported replay/startup verified.
  v0.1.2 code 3 APK is signed with the same cert/package, ARM64, no extra
  permissions; SHA256 63FEE4791D8F2ACE8A9DD5881CD09AE4CD4A3B8CE3CFD67FD68C89520F4A1D9B.
- **Physical Android acceptance passed (2026-12-23):** owner tested the signed
  v0.1.2 update over v0.1.0 and reported the controls working after the touch
  fix (2026-12-22 22:34 UTC). After sealing and closing, the owner confirmed
  everything was saved (2026-12-23 00:27 UTC), then confirmed the Overview
  replay diagnostic MATCH (178d7ed9) at 00:50 UTC. This closed the physical
  phone gate before P2 approval and implementation.
- Not claimed: power-loss durability, concurrency, migration/backups or complete
  physical accessibility/performance.

## P2 verification (2026-12-23)

- Seven headless suites: 899 P1 regressions, 324 P2 rule checks, 267 P2
  persistence checks, 343 P2 UI checks. Total 1,833 checks, all green in staging
  and the final repository checkout.
  Independent example: 8 Wood, heating 6, claim 5, default 6/2 vs override 3/5;
  both closing stocks zero, different quantified shortages. Independent Python
  replay, Godot 100-month replay and exported Windows diagnostic match.
- UI tests initially exposed 44 failures from choice-button argument binding and
  a stale retry event after successful save. Corrected binding and recovery
  phase guards, and step-label wrapping. All 343 pass with actual viewport
  ScreenTouch/ScreenDrag plus paired emulated mouse events and desktop input.
  No physical Android event pipeline claim.
- Actual RX 590 native rendered Overview and Manage at 960x720, 420x820, and
  1080x2100 (2.5 scale). Exported Windows starts and reopens its initial P2
  generation; existing P1 generation SHA256 unchanged. Debug replay does not
  open a save.
- Signed Android ARM64 same package and signer as P1, v2/v3 signature verified,
  no requested permissions, no test or desktop-only resources. Same code, two
  version codes for in-packet signed update acceptance:
  - v0.2.0-p2 (code 4): SHA256 5784DC06B5C1E8A5CCFC8F3C9896734938591F6FA9ED3ABB9BEFF25ECCC3CB59.
  - v0.2.1-p2 (code 5): SHA256 FF6558146ADB95CB584B064481BA8EBAEC67C4C3497F9C5DFA926D45A2A3E0B2.
- Original physical phone gate: install v0.2.0 over P1 without uninstalling; new
  P2 run (old P1 data isolated), scroll, manage claims, override, replay MATCH,
  Seal and cold reopen, then install v0.2.1 and verify persistence. Actual
  Android device/emulator not available for unattended testing; tests above are
  engine-level input regressions. Future Android landscape requested, separate
  next-packet verification. No P3 before acceptance and review.

## P2 inertial scrolling correction (2026-12-23)

Owner reported v0.2.0/v0.2.1 controls working, but a finger swipe stopped
immediately on release. The shared touch scroll container now uses bounded
release velocity and frame-based deceleration, fractional pixel accumulation,
and clamps at both scroll limits. Paused release, cancelled touch, a new tap,
real mouse/wheel, navigation, external scroll reset and hiding stop momentum.
No changes to save/schema or gameplay rules.

```sh
godot --headless --path . --script res://tests/test_touch_momentum.gd
```

- Independent native viewport reproduction: same 128px drag at -950px/s;
  before release stopped at 128px, now 263px at 200ms and 380px at 800ms.
  36 focused checks at 420x820 and 1080x2100 pass; all 1,869 checks pass
  in staging and final checkout (including 1,833 prior checks).
- Exported Windows v0.2.2 native startup and replay match; existing P1 and P2
  generation hashes unchanged.
- v0.2.2-p2 (code 6) signed ARM64 same signer and package, v2/v3 verified:
  SHA256 78D3FF3524039672BF3ABE32A766DD22226FC4FD136D97D96276E2D6EEB3AE2D.
  Install directly over the previous P2 version without uninstalling.
  Owner confirmed replay MATCH (ef4ea62c), but reported physical scrolling still stops immediately.

## P2 measured finger momentum correction (2026-12-23)

The owner reported that v0.2.2 still stopped on release on the physical phone;
P2 replay MATCH (ef4ea62c) was confirmed. A native viewport reproduction with
zero reported velocity and timed finger movements also stopped at 128px in
v0.2.2. v0.2.3 measures recent finger displacement and elapsed monotonic time,
uses native velocity only if the sample span is insufficient, and rejects paused,
slow or cancelled releases. A debug-only Overview status line reports native and
measured velocity, move age and start/stop reason. It refreshes on navigation,
not during coasting. Save format and simulation are unchanged.

- Independent timed zero-velocity reproduction: 128px on release, 335px at
  200ms and 513px at 800ms; explicit-velocity reproduction also coasts.
- 62 focused momentum checks and 345 P2 UI checks, all 1,897 checks pass in
  staging and final checkout. Native Windows startup and 100-month replay match; existing P1/P2
  generation hashes unchanged. Rendered debug text at portrait phone sizes.
- v0.2.3-p2 (code 7) signed ARM64 same signer and package, v2/v3 verified:
  SHA256 26D66023E1C5C52B644C40B68F571D2654800843C654917CE1E02592B3DC7290.
  Installed over v0.2.2. On 2026-12-23 the owner confirmed physical swipe
  momentum works, replay MATCH (ef4ea62c), and the sealed month and saved claim
  survived the signed update. Earlier controls were accepted as working.
  P2 physical acceptance passed; scroll-speed tuning deferred to UI polish.
  No P3 implementation before owner packet review; Android landscape next.

## P3 verification and provisional game UI (2026-12-24)

Owner approved unassigned housing labor, persistent assignments and proportional job reductions, linear output, simple migration feedback, and an intuitive landscape interface. See [P3 scope](../docs/P3_WORKFORCE_PRODUCTION.md).

- Default P3 scene: committed HUD, Overview-only Seal, projected resource/settlement changes, warnings, People capacity bars and precise controls, Economy flows, separate Debug for replay, storage, raw ledgers and fixture requests. No final artwork or 3D. Android landscape and responsive 1280x590 logical layout; safe-area margins.
- 4,403 automated checks pass on final staged source: 1,898 legacy (P2 main-scene assertion recognizes P3 and checks P2 retained), 471 P3 rules, 316 P3 persistence, 1,300 P3 UI flow and 418 P3 UI touch. Real viewport ScreenTouch/ScreenDrag and paired emulated events; no hardware claim. Old P1/P2 replay and saves retained.
- Replay SHA256 d5c118ee2278f8bc69d9bfc8744f67d5aab24e3bfd7cf3b04bbdbbe564a60a22 independently matches Python after 100 months (50 immigration, 38 emigration, 30 job reduction, 50 unmet needs). Independent first-month accounting, hard workforce limits, Seal and cold reopen passed. Exported Windows replay MATCH (d5c118ee), native RX590 startup/reopen, unchanged P1/P2 generation hashes.
- RX590 rendered all tabs at 1280x590, 1600x900 and simulated POCO 2772x1280 scale2.166. Final hardship render with simulated safe-area margins: zero fixed offscreen controls; scrollable content with fixed Seal. Accepted inertia reused.
- Signed APKs com.towngame.game, ARM64, v2/v3 verified, same signer as previous, manifest landscape, no extra permissions:
  - v0.3.0-p3 code 8: SHA256 F57EEB23C074BBD1D3E56752CA88559B0C580607734E0F6EAF2C2EB4227B14B0.
  - v0.3.1-p3 code 9: SHA256 220153BB58CD2336EAF9EFC3DC02CD459F5B49B1C30B1DF35814E99E2B1C6EFD.
- **Physical POCO test procedure:** install 0.3.0 over existing app without uninstalling; P3 is separate. Check landscape, slider and exact number/button edits, forecast, scroll/tap, Seal, cold reopen, then signed 0.3.1 update and retained month/job allocation; Debug MATCH (d5c118ee). Owner assesses interface intuitiveness. No Android emulator, actual phone or IME hardware test claimed. Owner accepted P3 on 2026-12-24 after receiving this test procedure, reporting that everything seemed in order and the UI was much better. This records the owner's overall acceptance; individual on-device checks were not independently observed. No P4 before separate scope review.

## P4 verification and release (2026-12-24)

- Owner approved [P4 projects and AP](../docs/P4_PROJECTS_AP.md). P4 was the default landscape interface for this release. Prior P1-P3 scenes, saves and replay suites remain intact.
- All 15,244 checks on the final staged source and actual repository checkout: 4,405 legacy (two default-scene assertions now check P4 and retained P3), 496 P4 rules, 337 P4 persistence, 8,269 P4 UI flow and 1,737 P4 UI touch. Engine-level ScreenTouch/ScreenDrag with paired emulated mouse events, keyboard/mouse, long project lists, compact sizes and safe insets. Gesture tests use actual control geometry; narrowed flexible slider minima remove overflow. Active projects are placed above the catalogue; selected labels have checkmark space, and payments are explicitly forecast until Seal.
- Independently implemented Python/Godot reference 100-month replay and actual exported Windows CLI matched SHA256 bba281d0d3e7cf67124e545bde8199a821d4a9d13e23c4fbaefda035455b559d. Native RX590 Windows startup and cold reopen both exited 0, initial P4 generation unchanged and P1-P3 save file hashes unchanged.
- 21 independent native render snapshots at 1280x590, 1600x900 and simulated POCO 2772x1280 scale2.166, followed by 20 final actual engine renders of 12-project list, blocked commission, household override hardship and completion; all four final layout reports show zero fixed offscreen controls. Larger simulated safe-area insets tested. Physical Android testing remains owner-side.
- Signed Android APKs com.towngame.game, ARM64 only, landscape, no requested permissions, signature v2/v3 verified and same signer as P3:
  - v0.4.0-p4 code 10: SHA256 0BAAB6073E4C7ED411EED6D6B13F4EEC17EFD2C860AAADA3EA2C5BE067DA3C64.
  - v0.4.1-p4 code 11: SHA256 DC3CADA0B81BC211EF7A38772EC694BDE8DC2CCBE7BF046133FBD1B5B6EC3ECB.
- **Physical POCO test procedure and acceptance:** install 0.4.0 over existing app without uninstalling; separate P4 run. Plan a Farm, 4 workers/high priority; verify AP and 4/8 forecast, Seal and persistent 4/8 and workers, second Seal completes Farm and next-month Food capacity 36. Cold close/reopen, then in-place signed 0.4.1 update and retained month/building; Debug MATCH (bba281d0). Try priority, pause, cancellation/undo and scrolling. On 2026-12-24 the owner reported everything was as it should be after receiving this procedure. Overall physical acceptance is recorded; individual on-device checks were not independently observed. P5 was approved separately afterward.

## Export

The committed preset targets Windows x86_64 and Android ARM64. Set local Godot
editor Android SDK/JDK and debug signing configuration; do not commit signing key
or passwords. build/ and .godot/ are ignored. To export using the editor or CLI,
create build/windows and build/android then use the Windows Desktop and Android
presets. The Android preset is v0.21.1-p21 (code 39), output build/android/TownGame-P21-v0.21.1-debug.apk.

## P8 crises and gradual world pressure

P8 builds on P7. The default selector offers Normal and Compound crisis, with independent saves; Archive retains P7/P6/P5. Run `scripts/verify_p8.ps1` using PowerShell from the repository. See [the approved packet](../docs/P8_CRISES_ESCALATION.md) for formulas, test routes and scope. Physical Android acceptance remains a separate gate.

Local verification: 40,597 automated checks, 807 native render checks, P8 replay MATCH dab0a490, Windows and signed ARM64 v0.8.0/v0.8.1 verified. Owner confirmed physical P8 acceptance and Debug MATCH on 2026-12-25.
## P21 accepted Church packet

P21 adds optional Church cards and the Holy Patronage practice scenario. The Church begins independent and Open Control is a rare, irreversible card. See [P21 Church](../docs/P21_CHURCH.md) for scope and verified evidence. Run `pwsh -NoProfile -File scripts/verify_p21_full.ps1 -Native` from the repository root. Owner completed Holy Patronage and confirmed both restored Debug matches (P21 5430e223 and P17 825aaa8b) on 2027-01-02. P21.1 is the accepted baseline: 93,807 staged checks, 17 packaged replay pins, 72 calibration runs and installed focused UI/cold-reopen checks, signed Android and Windows.
