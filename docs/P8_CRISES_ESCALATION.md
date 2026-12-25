# P8 — Crises and gradual world pressure

Owner approved 2026-12-25 00:04 CET. M2 third packet. All values are provisional, not validated full-run balance.

## Scope
- World Pressure grows monthly from March 1250 (elapsed months, no cap or hard deadline). It only affects event probability, severity, duration and overlap. No direct unrest or general production penalty.
- Drought reduces food job yield after seasonal yield; severe storms reduce wood yield; epidemic reduces effective available labor, without changing planned assignments or directly killing people.
- Disclosed before planning: actual crisis effects and approximate remaining duration. Unknown future draws and exact end. Existing worker allocation, projects, resource priorities and stock reserves are the response. No extra AP or relief mechanic yet.
- Separate deterministic PCG32 event stream (seed 1250, stream 8), distinct from politics (42,54) and seasonal weather. Normal starts March 1250 with no crisis; after each Seal political resolution precedes single next-month event generation, nine bounded draws in stable kind order even when no crisis is allowed to start. Forecast cannot draw. Atomic version-8 slot envelope records crisis transition, both random streams, objective and existing town outcomes; no migration or edits to previous saves.
- Landscape conventional UI with a compact crisis card, exact current plan effects, sick adults and per-job crisis notes, structured on-demand last-month report, separate Debug; P7/P6/P5 earlier slots accessible from Archive.

## Provisional tuning
Pressure p = months from March 1250. Each available kind base chance floor(p²/4) basis points, weighted by season and (100 + vulnerability)/100, capped at 6,000 bp. At most one active of each kind; no same-transition re-spawn after an event ends. Vulnerability never grants immunity: drought food / storms wood stock below one or three normal months gives +50% or +25%; epidemic +25% recurring hardship and +25% overcrowding. Spring/summer/autumn/winter weights: drought 50/200/75/25, storms 75/50/150/125, epidemic 100/75/75/150.
Severity: extreme threshold min(7000,max(0,(p-36)*50)); severe threshold min(9000,p*60), else moderate. Severity is fixed through the duration. Food kept 80/65/50%; wood kept 75/55/40%; sick adults 10/20/30% (ceil). Absence apportioned by largest remainder over all roles (food, stone, wood, projects by stable ID, new commission, idle); project progress and automatic housing use working labor only. Food yield floors after seasonal multiplier, then after crisis multiplier. No direct changes to household demand or politics apart from resolved actual hardship.
Base duration drought 3–6, storms 2–4, epidemic 3–5 months; high end adds min(3,floor(p/36)). Remaining range [max(1,low-months passed),high-months passed] includes the true remaining span. New events begin only at planning opening and cannot change during forecasts. The pressure bands shown are low (0), rising (12), high (36), severe (72), extreme (108).
## Challenge
Compound crisis starts March 1256, pressure 72; 56 people (24 adults,18 children,14 older), 14 homes, Food 1/Wood 0/Stone 20/Coin 50, Food3/Wood4/Stone17, Unrest85/Legitimacy30. Severe drought ends after May; moderate storms and severe epidemic end after April. Fixture only: no new crises during recovery, but still consumes fixed event draws. Set Stone0, Food18, Wood6 in March then seal unchanged; expected resolved Unrest 79,73,67,61,55,49, no overthrow risk. After June, July, August (three safe fully supplied crisis-free months with none at next opening), challenge ends. Unchanged first Seal yields Unrest95 at 7.75% risk, second reaches Unrest100 at 40.25% and fixed roll3097 overthrows. Both routes tested by independent reference; actual local verification evidence recorded after test completion. Normal continues until actual political defeat.
## Verification
Run `pwsh -File scripts/verify_p8.ps1` from checkout or `-Only test_p8_rules,test_p8_ui_flow`. This runner creates disposable user-data folders, exercises prior P1–P7 suites plus P8 rules, persistence, UI and separate process reopen, Python/Godot reference comparisons and all replay diagnostics. Physical Android acceptance is a separate owner gate. No new policies, scoring, Legacy, institutions, second town or final balance.

## Local verification and delivery — 2026-12-25
- Staging: 27 suites, 40,220 checks plus 377 separate create/reopen process checks = 40,597, zero failures.
- P8 rules 572, persistence 1,859, UI 1,692; independent Python / Godot tables, event stream, compound routes match SHA-256 e2ab30fd24383551f5bdcb72dd3229ed0c64fd2903ff8542208d8dc8462be236.
- Combined 66-month P8 replay MATCH dab0a4902ae9fcb65ac77b7e940dc09ab1d1d4f2d0e896f9c8cd2885d1cf4530; earlier P4/P6/P7 pins unchanged. Normal replay 58 months, 7 new crises, 20 crisis months, 6 overlap months; overthrown January 1255. Compound fixture recovery and defeat verified.
- Native render checks 269 each at 1280x590,1600x900,2772x1280 = 807 checks, no failures. Compact crisis card, report and People screen inspected; wrapped notes prevent narrow-layout clipping.
- Windows export startup/reopen, prior local save bytes unchanged and all four replay diagnostics match.
- Both ARM64 landscape signed builds use package com.towngame.game, established signer SHA-256 45d5f96061f00b8c3904ff656a132da293ab26060cfb63c4629e8108ebaa887b, signature schemes v2/v3 and no requested permissions. Both 28,149,053 bytes. v0.8.0 code19 SHA-256 2982B363A460870A30229D767046C860F7B30484A83357DD6423CF7B906214DE; v0.8.1 code20 SHA-256 61BC3384351D79E597B0CA1D6BB474021C204C67BFDFEA1E639C046168D84717.
- Physical phone acceptance: owner reported everything worked well and obtained MATCH on 2026-12-25 at 01:08 CET. Overall acceptance confirmed; individual checks were not independently observed.
- Actual Cukipuki checkout independently reran all 40,597 automated checks successfully, including previous packet and pinned replay checks.

## Delivery note
The owner asked why two APKs are delivered. Both include Debug; the second was solely for physical in-place update/save retention. For future routine packets, prefer one signed APK with Debug and test upgrade compatibility separately when needed, rather than routinely asking the owner to install two.
