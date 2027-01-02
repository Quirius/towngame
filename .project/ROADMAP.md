---
schema_version: 1
project_id: "towngame"
plans:
  - id: "towngame-plan-001"
    title: "Design System 19E central workspace and deep management views"
    state: completed
    window: "Backlog"
    priority: "medium"
    due_date: null
    completed_at: null
    details: "System 19E and final System 19 consolidation are mostly settled at principle level. Overview keeps the town/map, and deep management uses a task-adaptive workspace. Exact layout remains prototype work."
    acceptance_criteria:
      - "The authoritative design document records an explicit System 19E resolution for the central workspace and deep management views."
      - "The design index and system status reflect that resolution."
    blocked_by: []
    evidence:
      - path: "docs/TOWNGAME_DESIGN.md"
        ref: "f63e24b9fafe0bd52788beaf3790bc90bae4d3c5"
        note: "Earlier continuation identified 19E as open, superseded by final System 19 at c05fd8a853baa56dd9c6902ef0a5df67cba51159."
  - id: "towngame-plan-002"
    title: "Resolve remaining System 19A navigation and planning workflow questions"
    state: completed
    window: "Backlog"
    priority: "medium"
    due_date: null
    completed_at: null
    details: "The final System 19 consolidation mostly settles seven top-level domains and the planning/navigation workflow; exact prototype refinements remain open."
    acceptance_criteria:
      - "The authoritative design document explicitly accepts or revises the navigation and workflow proposal."
      - "The System 19 status and design index distinguish the resulting accepted rules from remaining open questions."
    blocked_by:
      - "towngame-plan-001"
    evidence:
      - path: "docs/TOWNGAME_DESIGN.md"
        ref: "f63e24b9fafe0bd52788beaf3790bc90bae4d3c5"
        note: "Earlier 19A proposal was consolidated by final System 19 at c05fd8a853baa56dd9c6902ef0a5df67cba51159."
  - id: "towngame-plan-003"
    title: "Resolve the final collapse trigger"
    state: completed
    window: "Backlog"
    priority: "medium"
    due_date: null
    completed_at: null
    details: "System 07 monthly political overthrow accepted, with 50% cap, accessible estimated risk and a recovery opportunity. Exact curve tuning remains open."
    acceptance_criteria:
      - "The authoritative design document records an accepted final collapse trigger and its player warning behavior."
      - "The design index records the outcome of the reopened System 07 rule."
    blocked_by: []
    evidence:
      - path: "docs/TOWNGAME_DESIGN.md"
        ref: "f63e24b9fafe0bd52788beaf3790bc90bae4d3c5"
        note: "Final collapse trigger is explicitly reopened after System 18."
      - path: "docs/TOWNGAME_DESIGN.md"
        ref: "ff1acfcab909ca12fddd8fd72ecffa98c34e8613"
        note: "Accepted monthly collapse rule and updated locator."
      - path: "docs/DESIGN_INDEX.md"
        ref: "ff1acfcab909ca12fddd8fd72ecffa98c34e8613"
        note: "Updated system status and revision locator."
  - id: "towngame-plan-004"
    title: "Revisit Church–Lord control and legitimacy in System 18"
    state: completed
    window: "Backlog"
    priority: "medium"
    due_date: null
    completed_at: null
    details: "System 18 Church autonomy, finances, construction and political leverage settled at principle level; pilgrimage exclusive to Religious Centers."
    acceptance_criteria:
      - "The authoritative design document resolves the Church–Lord control and legitimacy model."
      - "The design index updates System 18 status to match the accepted design."
    blocked_by: []
    evidence:
      - path: "docs/TOWNGAME_DESIGN.md"
        ref: "f63e24b9fafe0bd52788beaf3790bc90bae4d3c5"
        note: "System 18 marks this model for a later revisit."
      - path: "docs/TOWNGAME_DESIGN.md"
        ref: "ff1acfcab909ca12fddd8fd72ecffa98c34e8613"
        note: "Accepted System 18A–18E consolidation."
      - path: "docs/DESIGN_INDEX.md"
        ref: "ff1acfcab909ca12fddd8fd72ecffa98c34e8613"
        note: "Updated system status and revision locator."
  - id: "towngame-plan-005"
    title: "Resolve System 22A warfare and territorial expansion scope"
    state: completed
    window: "Backlog"
    priority: "medium"
    due_date: null
    completed_at: null
    details: "System 22 mostly settled through 22K; strategic warfare with tributary relations, no second-town management, and definitive main-town defeat."
    acceptance_criteria:
      - "The owner chooses a warfare-control scope and whether optional limited territorial holdings belong in the design."
      - "The authoritative design and index record the accepted direction and remaining detailed questions."
    blocked_by: []
    evidence:
      - path: "docs/TOWNGAME_DESIGN.md"
        ref: "c05fd8a853baa56dd9c6902ef0a5df67cba51159"
        note: "System 22A continuation point leaves both scope decisions open."
      - path: "docs/TOWNGAME_DESIGN.md"
        ref: "ff1acfcab909ca12fddd8fd72ecffa98c34e8613"
        note: "Accepted System 22A–22K consolidation."
      - path: "docs/DESIGN_INDEX.md"
        ref: "ff1acfcab909ca12fddd8fd72ecffa98c34e8613"
        note: "Updated system status and revision locator."
  - id: "towngame-plan-006"
    title: "Review the proposed development milestone roadmap"
    state: "completed"
    window: "Backlog"
    priority: "medium"
    due_date: null
    completed_at: "2026-12-21T17:52:50Z"
    details: "Owner approved the six-milestone sequence, conventional UI first, separate M1/M2, economic development first, and one feature packet at a time. Technology selection remains M0."
    acceptance_criteria:
      - "Owner reviews and approves or revises the milestone sequence and first playable scope."
      - "Owner agrees the incremental feature-packet workflow; technology selection moves to M0."
    blocked_by: []
    evidence:
      - path: "docs/DEVELOPMENT_ROADMAP.md"
        ref: "ff1acfcab909ca12fddd8fd72ecffa98c34e8613"
        note: "Draft milestone and feature-detailing roadmap."
      - path: "docs/DEVELOPMENT_ROADMAP.md"
        ref: "5b59eeae4611d3d018a952e3478d2e87150d7633"
        note: "Four roadmap boundaries explicitly approved."
  - id: "towngame-plan-007"
    title: "Choose M0 technology and initial shared technical plan"
    state: "completed"
    window: "Backlog"
    priority: "medium"
    due_date: null
    completed_at: "2026-12-22T15:42:50Z"
    details: "Godot 4.8 typed GDScript approved after M0 Windows/Android fixture validation. Shared simulation and presentation boundaries specified."
    acceptance_criteria:
      - "Owner approves target platform and technology direction."
      - "Initial technical plan defines simulation/presentation boundaries and first feature-packet dependencies."
    blocked_by: []
    evidence:
      - path: "docs/P1_MONTHLY_TRANSACTION.md"
        ref: "0f5f59c3a910073d5d16df41a03d6704e0d2a633"
        note: "Approved technology direction, M0 validation and shared plan."
  - id: "towngame-plan-008"
    title: "Build and verify P1 monthly transaction and saved state"
    state: "completed"
    window: "Backlog"
    priority: "medium"
    due_date: null
    completed_at: "2026-12-23T00:50:42Z"
    details: "P1 implemented, published and accepted. All 899 checks pass; Windows startup/replay and signed v0.1.2 APK verified. Owner confirmed physical Android controls, committed save/reopen and matching replay. No P2 implementation before review."
    acceptance_criteria:
      - "P1 test and recovery scenarios pass; exported Windows runs/reopens; signed ARM64 Android APKs verified."
      - "Owner confirms physical Android save/reopen and signed update; no P2 until packet review."
    blocked_by: []
    evidence:
      - path: "docs/P1_MONTHLY_TRANSACTION.md"
        ref: "0f5f59c3a910073d5d16df41a03d6704e0d2a633"
        note: "Owner approved scope and implementation on 2026-12-22."
      - path: "game/README.md"
        ref: "84628dc1f25eac5c5c5cc4adbb4341c99fb277d4"
        note: "Test/desktop/export evidence verified; Android device acceptance pending."
      - path: "game/README.md"
        ref: "da4613e9fa26e3e36adcaa7c6a33162378499079"
        note: "Touch regression and signed v0.1.2 update verified locally."
      - path: "game/README.md"
        ref: "42073a8b69cb7656dc8fc97bc3e245d0c1cfbdc0"
        note: "Owner confirmed physical Android acceptance on 2026-12-23."
  - id: "towngame-plan-009"
    title: "Build and verify P2 resources and households"
    state: "completed"
    window: "Backlog"
    priority: "medium"
    due_date: null
    completed_at: "2026-12-23T17:16:41Z"
    details: "P2 fixture published and accepted. All 1,897 checks passed; native Windows replay/startup and unchanged P1/P2 saves verified, same-signer signed APK delivered. Owner confirmed physical v0.2.3 scroll momentum, replay MATCH and sealed month/claim retained after update. Scroll-speed tuning deferred to UI polish."
    acceptance_criteria:
      - "Resource stock ledger, shortages, explicit reserve override, housing debits and shared transaction/save tests pass."
      - "Owner confirms Android touch momentum, Seal/reopen and signed update preserves P2 state; replay MATCH already confirmed."
      - "No P3 implementation before owner packet review; future Android presentation targets landscape."
    blocked_by: []
    evidence:
      - path: "docs/P2_RESOURCES_HOUSEHOLDS.md"
        ref: "d5c28079c9abca76cf1a2979e63ef3fbb146f75d"
        note: "Approved P2 scope and acceptance."
      - path: "game/README.md"
        ref: "d5c28079c9abca76cf1a2979e63ef3fbb146f75d"
        note: "Core, UI, Windows and signed Android export verification."
      - path: "game/README.md"
        ref: "8d8a035cf5db3b56475c3dd37992d644f0f36287"
        note: "Inertial scroll correction verified locally; v0.2.2 delivered."
      - path: "game/README.md"
        ref: "1c06270e5843ab0a08f0abea61443ecee1c36d4f"
        note: "Measured finger correction verified locally; v0.2.3 delivered; owner replay MATCH confirmed."
      - path: "game/README.md"
        ref: "fc6a6a222a4f2f4063b4742fb4aa1c297ee63e85"
        note: "Owner accepted physical Android build and saved-state update on 2026-12-23."
  - id: "towngame-plan-010"
    title: "Build and verify P3 workforce and production"
    state: "completed"
    window: "Backlog"
    priority: "medium"
    due_date: null
    completed_at: "2026-12-24T12:40:50Z"
    details: "Approved P3 implemented with intuitive landscape game UI and Debug menu. All 4,403 automated checks pass; replay MATCH d5c118ee and signed v0.3.0/v0.3.1 Android builds plus Windows startup/reopen verified. Owner accepted physical P3 and improved UI on 2026-12-24; no new code changes."
    acceptance_criteria:
      - "Workforce, production, housing and migration accounting, exact forecast, persistence/replay and regressions pass."
      - "Owner confirms physical landscape controls, scroll, forecast, Seal and reopen, signed update retains P3 state, Debug MATCH, and intuitive provisional UI."
      - "No P4 until physical acceptance and owner packet review."
    blocked_by: []
    evidence:
      - path: "docs/P3_WORKFORCE_PRODUCTION.md"
        ref: "4d15c91c0d51ea79f59ea5296efaab57b52a9036"
        note: "Approved P3 scope, labor and migration decisions, provisional game UI."
      - path: "game/README.md"
        ref: "4d15c91c0d51ea79f59ea5296efaab57b52a9036"
        note: "Verified core, UI/gesture tests, desktop and signed Android exports."
      - path: "docs/P3_WORKFORCE_PRODUCTION.md"
        ref: "36202027eacc7a3fd1ae8402359de48aec6fb317"
        note: "Owner reported everything seemed in order and UI much better after phone test instructions."
  - id: "towngame-plan-011"
    title: "Build and verify P4 projects and action points"
    state: "completed"
    window: "Backlog"
    priority: "medium"
    due_date: null
    completed_at: "2026-12-24T15:14:20Z"
    details: "Approved P4 implemented with a landscape Projects tab, one AP per month, opening-stock commissioning, progressive materials and workers, persistent priorities, pause/cancel and shared workforce. 15,244 checks, 100-month replay MATCH bba281d0, native Windows launch/reopen and signed ARM64 v0.4.0/v0.4.1 verified. APKs delivered; owner accepted physical P4 overall on 2026-12-24 after receiving test procedure."
    acceptance_criteria:
      - "Construction, AP, household and housing priority, shared workforce, forecast and save/recovery rules pass deterministic tests."
      - "Owner confirms Projects interaction and forecasts, project persistence and completion, cold reopen, signed update and Debug MATCH."
      - "No P5 implementation until acceptance and scope approval."
    blocked_by: []
    evidence:
      - path: "docs/P4_PROJECTS_AP.md"
        ref: "94cb95748d0620050d0ec1d454c258969e97c046"
        note: "Owner-approved P4 design, examples and acceptance gate."
      - path: "game/README.md"
        ref: "94cb95748d0620050d0ec1d454c258969e97c046"
        note: "15,244 checks, native render, replay and signed landscape APKs verified; owner physical acceptance pending."
      - path: "docs/P4_PROJECTS_AP.md"
        ref: "8eb585f30fb5adde7bc1ef5103704851307ccf93"
        note: "Owner confirmed everything was as it should be after the P4 phone test procedure."
  - id: "towngame-plan-012"
    title: "Build and verify P5 playable loop and feedback"
    state: "completed"
    window: "Backlog"
    priority: "medium"
    due_date: null
    completed_at: "2026-12-24T18:15:36Z"
    details: "Approved P5 implemented: endless Normal, fixed Heating shortage and Construction challenges, isolated saves, confirmed restart, terminal challenge outcomes, actionable warnings and non-blocking monthly result report. 21,653 automated checks and 300 independent native GPU checks passed; P4 reference replay MATCH bba281d0, Windows startup and same-signer signed ARM64 v0.5.0/v0.5.1 verified. Owner confirmed physical Android acceptance, completion of both challenges and Debug MATCH after update."
    acceptance_criteria:
      - "Both challenges can complete through player UI, exact forecasts match committed outcomes, restart and cold reopen preserve independent slots, prior saves unchanged."
      - "Owner confirms physical landscape challenge paths, reports, save/reopen, signed update and Debug MATCH."
      - "No M2 implementation before M1 acceptance and separate scope approval."
    blocked_by: []
    evidence:
      - path: "docs/P5_PLAYABLE_LOOP.md"
        ref: "c0ec91bae2ee1afff465e0ecc53e32863f010702"
        note: "Approved scope, deterministic paths, validation and APK evidence; initial phone gate."
      - path: "docs/P5_PLAYABLE_LOOP.md"
        ref: "de2cd55941cd07e1579666fca2713d86773626f3"
        note: "Owner accepted both challenges and replay MATCH after signed update; M1 complete."
  - id: "towngame-plan-013"
    title: "Build and verify P6 seasonal survival"
    state: "completed"
    window: "Backlog"
    priority: "medium"
    due_date: null
    completed_at: "2026-12-24T21:32:09Z"
    details: "Approved P6 calendar, March 1250 Normal, monthly mild/normal/severe weather, broad climate outlook, food production and heating modifiers, independent Hard winter challenge. 32,753 automated checks in staging and actual checkout, 390 native GPU checks, P4 and P6 replay MATCH bba281d0/8c603b11, Windows startup, same-signer ARM64 landscape APKs v0.6.0/v0.6.1 verified and delivered. Owner completed Hard winter and saw seasonal replay; v0.6.2 archive/report UI patch passed 33,406 checks in both staging and checkout, 642 GPU checks and signed Android export. Owner accepted targeted phone retest."
    acceptance_criteria:
      - "Calendar transitions, exact deterministic climate and forecast, food and heating accounting, atomic save/reopen, prior regressions, and Hard winter success/failure paths pass."
      - "Owner confirms physical landscape controls, named dates, seasonal forecast and challenge, saved-state update and Debug P6 MATCH."
      - "No P7 implementation before P6 acceptance and separate scope approval."
    blocked_by: []
    evidence:
      - path: "docs/P6_SEASONAL_SURVIVAL.md"
        ref: "d9f8fa90e081ae86688f7c5e0057c19393a3920c"
        note: "Approved design, verification and signed exports; original physical gate."
      - path: "docs/P6_SEASONAL_SURVIVAL.md"
        ref: "9bdf789344bd0124f15773fca28ceff4e16e1fdb"
        note: "Verified v0.6.2 UI patch and signed exports."
      - path: "docs/P6_SEASONAL_SURVIVAL.md"
        ref: "4c9ec80ebf9348d58bea7a7d2d59769a3ad7de04"
        note: "Owner confirmed the targeted v0.6.2 physical retest; P6 complete."
  - id: "towngame-plan-014"
    title: "Build and verify P7 political stability"
    state: "completed"
    window: "Backlog"
    priority: "medium"
    due_date: null
    completed_at: "2026-12-24T22:48:08Z"
    details: "Owner-approved proportional hardship, gradual recovery and independent Legitimacy. Zero overthrow risk below 80 Unrest, steep risk capped 50 percent, single persistent deterministic political roll. Political crisis ends after three fully supplied safe months or overthrow. 36,361 automated checks in staging and checkout, 10,201 independent risk pairs, 693 native GPU checks; signed ARM64 v0.7.0/v0.7.1 and Windows verified. Owner confirmed all worked and Debug MATCH."
    acceptance_criteria:
      - "Exact risk anchors, safe band, forecast, single roll, deterministic retry and reload, actual defeat and recovery, prior replays and saves verified."
      - "Owner accepts physical Android test and P7 MATCH."
      - "No P8 implementation before separate scope approval."
    blocked_by: []
    evidence:
      - path: "docs/P7_POLITICAL_STABILITY.md"
        ref: "ab377278b0d638cbe4b718b691a510fdbec12823"
        note: "Approved scope, full checkout verification, signed export and owner acceptance."
  - id: "towngame-plan-015"
    title: "Build and verify P8 crises and world pressure"
    state: "completed"
    window: "Backlog"
    priority: "medium"
    due_date: null
    completed_at: "2026-12-25T00:08:03Z"
    details: "Approved and implemented: drought, storms, epidemic; escalating world pressure; effects known before planning, approximate duration, existing economic responses and separate compound crisis scenario. 40,597 checks in staging and actual checkout, 807 native render checks, independent reference and replay MATCH dab0a490, Windows and signed ARM64 v0.8.0/v0.8.1 verified and delivered. Owner confirmed physical acceptance and Debug MATCH; P8 complete."
    acceptance_criteria:
      - "Deterministic crisis generation, forecast and actual effects, atomic save/reload and prior regressions verified."
      - "Owner confirms phone controls, challenge, saved month and crisis continuity after signed update, P8 Debug MATCH."
      - "No further M2 work without separate scope approval."
    blocked_by: []
    evidence:
      - path: "docs/P8_CRISES_ESCALATION.md"
        ref: "51eb46d0b7b3050a008e8ba3987e10fc91794700"
        note: "Approved scope, full checkout verification, signed APKs, physical gate pending."
      - path: "docs/P8_CRISES_ESCALATION.md"
        ref: "45ec99aee86e5b90ff8dac739f12311d75b8cb16"
        note: "Owner accepted physical P8 and confirmed replay MATCH."
  - id: "towngame-plan-016"
    title: "Build and verify P9 governing policies"
    state: "completed"
    window: "Backlog"
    priority: "medium"
    due_date: null
    completed_at: "2026-12-25T11:33:10Z"
    details: "Approved and implemented taxation, rationing and immigration, with independent three-month cooldowns, adaptive expectations and transition shock. 44,707 automated checks in staging and actual checkout, 711 native layout checks, independent reference and replay MATCH 94650074, Windows and one signed ARM64 v0.9.0 APK verified. Owner completed Governance challenge and confirmed replay MATCH."
    acceptance_criteria:
      - "Exact policy effects, forecasts, cooldowns, hardship and shock, deterministic replay, save and archive regressions verified."
      - "Owner completes Governance challenge and confirms P9 Debug MATCH."
      - "No additional M2 implementation without separate scope approval."
    blocked_by: []
    evidence:
      - path: "docs/P9_GOVERNING_POLICIES.md"
        ref: "27eb6f367ea734e1e44e8e6b2d831f858e47e7df"
        note: "Approved scope, full checkout verification, signed APK and owner phone acceptance."
  - id: "towngame-plan-017"
    title: "Build and verify P10 Chronicle and scoring"
    state: "completed"
    window: "Backlog"
    priority: "medium"
    due_date: null
    completed_at: "2026-12-25T13:48:33Z"
    details: "Approved and implemented monthly score from sustained population and development, household coverage and World Pressure; only survived months score, persistent Chronicle and ended Normal records, fixed Score challenge. 46,347 automated checks in staging and actual checkout, 756 native layout checks, independent reference and replay MATCH f4d1c061, Windows and single signed ARM64 v0.10.0 APK verified. Owner confirmed challenge worked and Debug MATCH."
    acceptance_criteria:
      - "Exact score, forecast, terminal outcomes, deterministic replay, records, persistence and prior regressions verified."
      - "Owner completes Score challenge and confirms P10 Debug MATCH."
      - "No Legacy implementation without separate P11 scope approval."
    blocked_by: []
    evidence:
      - path: "docs/P10_CHRONICLE_SCORING.md"
        ref: "ff10d30cb7be7ccd1919665af97568c9b8f5965f"
        note: "Approved scope, full checkout verification, signed APK and owner phone acceptance."
  - id: "towngame-plan-018"
    title: "Build and verify P11 Legacy progression"
    state: "completed"
    window: "Backlog"
    priority: "medium"
    due_date: null
    completed_at: "2026-12-25T17:51:25Z"
    details: "Approved and implemented permanent Legacy Points, four five-rank talents, isolated practice Legacy challenge and one grouped Challenges menu. 49,064 automated checks in staging and actual checkout, 774 native checks, independent reference, replay MATCH b5e85ffa, Windows and signed ARM64 v0.11.0 APK verified. Owner reported challenge completion and Debug MATCH on Windows. Physical Android testing of P11 not reported; M2 complete."
    acceptance_criteria:
      - "Exact score conversion, idempotent rewards, purchases, talent inheritance, isolated practice, existing scenarios and prior regressions verified."
      - "Owner completes Legacy challenge and confirms P11 Debug MATCH."
      - "No M3 implementation before separate scope approval."
    blocked_by: []
    evidence:
      - path: "docs/P11_LEGACY_PROGRESSION.md"
        ref: "7329112bfe770462f85cb9c21798db70ab9ebde6"
        note: "Approved scope, full checkout verification, signed Android APK and owner Windows acceptance."
  - id: "towngame-plan-019"
    title: "Polish the P11 user interface"
    state: "completed"
    window: "Backlog"
    priority: "medium"
    due_date: null
    completed_at: "2026-12-26T02:36:29Z"
    details: "Presentation-only compact medieval ledger UI, more icons and forecast arrows, less text, compact layout, expandable details; 49,266 automated checks, 1,086 native layout checks, seven replay pins, signed exports. Owner accepted the Android UI after a seven-year run."
    acceptance_criteria:
      - "Verified layout, touch targets, unchanged simulation and saves."
      - "Owner accepts redesigned interface."
    blocked_by: []
    evidence:
      - path: "docs/UI_POLISH.md"
        ref: "7c9b65d6631eabe7e3d1b2b36007d821e4136b7b"
        note: "Verified UI polish and owner Android acceptance."
  - id: "towngame-plan-020"
    title: "Implement and calibrate P12 full-run balance"
    state: "completed"
    window: "Backlog"
    priority: "medium"
    due_date: null
    completed_at: "2026-12-26T20:11:47Z"
    details: "Owner-approved finite storage, rising costs, logging camps, housing throughput, temporary replacement labor, chronic taxes and hardship, escalating crises and diminishing score. 24 complete resolver runs; 50,203 automated checks, 432 native checks, eight replay pins and signed builds verified. Owner accepted provisional baseline and will report further feedback; physical challenge and replay not explicitly reported."
    acceptance_criteria:
      - "Agree corrective mechanics and reward pacing with owner."
      - "Test unskilled, stockpiling and skilled growth strategies before M3."
    blocked_by: []
    evidence:
      - path: "docs/P12_BALANCE.md"
        ref: "f6a860d5539611678c5096f7e9b4fb3819058d17"
        note: "Approved scope, full checkout regression, calibration and provisional acceptance."
  - id: "towngame-plan-021"
    title: "Implement P13 Regional Market"
    state: "completed"
    window: "Backlog"
    priority: "medium"
    due_date: null
    completed_at: "2026-12-27T15:59:35Z"
    details: "Owner approved standing orders, monthly targets and limits, dynamic locked quotes, shared expandable market capacity, priority and optional price limits, early imports and late exports. 50,825 automated checks, 1,038 native checks, 36 calibrated runs, nine replay pins, signed Windows/Android packages. Owner confirmed challenge complete and replay MATCH."
    acceptance_criteria:
      - "Owner approves detailed market scope."
      - "No-trade parity, exact market accounting, save and replay verification pass."
      - "Owner completes Trade challenge and confirms Debug MATCH."
    blocked_by: []
    evidence:
      - path: "docs/P13_REGIONAL_MARKET.md"
        ref: "b03385d6d1a89f78c88aca310e15445816a81e23"
        note: "Approved scope, full verification, calibrated trade and owner acceptance."
  - id: "towngame-plan-022"
    title: "Implement P14 Production and Market upgrades"
    state: "completed"
    window: "Backlog"
    priority: "medium"
    due_date: null
    completed_at: "2026-12-27T18:15:26Z"
    details: "Owner approved Sawmill, Planks, Wood reserve after local needs, existing Market upgrades, shared trade and separate storage; 51,607 automated and 2,088 native checks, 36 calibrated runs, ten replay pins. Signed APK and Windows delivered; owner completed Production and confirmed Debug MATCH."
    acceptance_criteria:
      - "Owner approves detailed production scope."
      - "Production/accounting, no-feature parity, save and replay verification pass."
      - "Owner completes Production challenge and confirms Debug MATCH."
    blocked_by: []
    evidence:
      - path: "docs/P14_PRODUCTION_MARKET_UPGRADES.md"
        ref: "8e6c3480d169591358e0b21a625e6d62efa54bf1"
        note: "Approved scope, full test and calibration evidence, verified builds and owner acceptance."
  - id: "towngame-plan-023"
    title: "Implement P15 Research and Knowledge"
    state: "completed"
    window: "Backlog"
    priority: "medium"
    due_date: null
    completed_at: "2026-12-27T22:47:17Z"
    details: "Owner approved contextual discoveries, persistent scholars, shared AP, upfront/monthly costs, retained research progress and signed Coin arrears with depth/duration pressure. 52,436 automated and 3,231 native checks, 36 calibration runs, eleven replay pins; signed Android and Windows builds. Owner confirmed Research challenge and Debug MATCH."
    acceptance_criteria:
      - "Owner approves the bounded research and treasury scope."
      - "Research, debt accounting, no-feature parity, save and replay verification pass."
      - "Owner completes Research challenge and confirms Debug MATCH."
    blocked_by: []
    evidence:
      - path: "docs/P15_RESEARCH_KNOWLEDGE.md"
        ref: "42c74796a7b466872da8426a359481f07140ce30"
        note: "Approved scope, full test and calibration evidence, verified builds and owner acceptance."
  - id: "towngame-plan-024"
    title: "Implement P16 Starting Geography"
    state: "completed"
    window: "Backlog"
    priority: "medium"
    due_date: null
    completed_at: "2026-12-28T13:37:30Z"
    details: "Owner approved one fixed archetype and trait, mixed benefits and drawbacks, production, market capacity and availability, crisis severity only, and no score bonus. 59,488 automated and 4,605 native checks, 108 calibration runs, twelve replay pins; signed Android and Windows builds. Owner confirmed Timber Road and Debug MATCH."
    acceptance_criteria:
      - "Owner approves the bounded starting geography scope."
      - "Regional coefficients, neutral P15 parity, save and replay verification pass."
      - "Owner completes Timber Road and confirms Debug MATCH."
    blocked_by: []
    evidence:
      - path: "docs/P16_STARTING_GEOGRAPHY.md"
        ref: "5b45b497bad62fd18f574c59bb8c6e657179c46f"
        note: "Approved scope, full test and calibration evidence, verified builds and owner acceptance."
  - id: "towngame-plan-025"
    title: "Implement P17 Milestone Cards"
    state: "completed"
    window: "Backlog"
    priority: "medium"
    due_date: null
    completed_at: "2026-12-28T20:10:28Z"
    details: "Owner approved free immediate building, technology and upgrade cards, tiered rarity, population milestones, rerolls, affinity and Progression Legacy; AP hidden and housing automatic. 71,666 verified checks, 60 calibration runs, 13 replay pins; signed Android and Windows builds. Owner confirmed Charter Year and Debug MATCH."
    acceptance_criteria:
      - "Owner approves the unified milestone card scope."
      - "Card, save/replay, UI and balance verification pass."
      - "Owner completes Charter Year and confirms Debug MATCH."
    blocked_by: []
    evidence:
      - path: "docs/P17_MILESTONE_CARDS.md"
        ref: "d8fced1ce78683270a5fbd9ec894f3cb5b6ad497"
        note: "Approved scope, full checkout verification, builds and owner acceptance."
  - id: "towngame-plan-026"
    title: "Implement P18 Primary specialization"
    state: "completed"
    window: "Backlog"
    priority: "medium"
    due_date: null
    completed_at: "2026-12-31T03:23:40Z"
    details: "Four economic identities, chosen-card affinities, tier thresholds 4/7/10, guaranteed and weighted rewards, hybrids and 18 new cards. 81,096 checks, 108 calibration runs, 14 replay pins. Owner confirmed Guild Charter, Debug MATCH and P18.3 Android reopen just over one second after migration."
    acceptance_criteria:
      - "Owner approves the bounded specialization scope."
      - "Card, save/replay, UI, balance and practice recovery verification pass."
      - "Owner completes Guild Charter, confirms Debug MATCH and accepts Android reopening improvement."
    blocked_by: []
    evidence:
      - path: "docs/P18_SPECIALIZATION.md"
        ref: "e829dbf5d946f618753953a970705e6662f5c3a6"
        note: "Owner-approved P18, verified builds, physical playtest and recovery timing acceptance."
  - id: "towngame-plan-027"
    title: "Implement P19 Ambitions"
    state: "completed"
    window: "Backlog"
    priority: "medium"
    due_date: null
    completed_at: "2026-12-31T13:18:01Z"
    details: "Optional locked Ambition after region reveal; four families, three sequential tiers, regional trade-off hints, repeatable +1/+2/+3 LP in eligible Normal defeat and no practice rewards. 87,039 checks, 120 calibration runs, 15 replay pins, signed Android and Windows. Owner completed Ambition Trial and confirmed Debug MATCH."
    acceptance_criteria:
      - "Owner approves the bounded Ambitions scope."
      - "Progress, rewards, save/replay, UI and balance verification pass."
      - "Owner completes Ambition Trial and confirms Debug MATCH."
    blocked_by: []
    evidence:
      - path: "docs/P19_AMBITIONS.md"
        ref: "82299e04a3bbba567b05063c1f49ee012c9cb596"
        note: "Approved scope, full test and calibration evidence, verified builds and owner acceptance."
  - id: "towngame-plan-028"
    title: "Implement P20 difficulty and progressive onboarding"
    state: "completed"
    window: "Backlog"
    priority: "medium"
    due_date: null
    completed_at: "2026-12-31T22:20:34Z"
    details: "Achievement-gated Ambitions and Hard, initially hidden setup choices, irrevocable difficulty before geography, unchanged Normal, Hard pressure and political consequences plus score x1.5. 90,578 staged and installed checks each, 168 calibration runs, 16 replay pins, signed Android and Windows. Owner completed Proving Ground and confirmed Debug MATCH."
    acceptance_criteria:
      - "Owner approves the bounded difficulty/onboarding scope."
      - "Gate, save/replay, UI and balance verification pass."
      - "Owner completes Proving Ground and confirms Debug MATCH."
    blocked_by: []
    evidence:
      - path: "docs/P20_DIFFICULTY.md"
        ref: "d676037e9f934a62a5e7b2063cc7dc5d7ebaf6b5"
        note: "Approved scope, calibration, final verification, signed builds and owner acceptance."
  - id: "towngame-plan-029"
    title: "Implement P21 Church and Institutional Credibility"
    state: "completed"
    window: "Backlog"
    priority: "medium"
    due_date: null
    completed_at: "2027-01-02T06:35:35Z"
    details: "M3 closed and first M4 institution accepted: optional Church card with independent founding, dynamic political credibility and support, separate treasury, tithes, subsidy, limited charity and rare irreversible Open Control. 93,807 staged checks, 72 calibration runs, all 17 packaged replay pins and signed Android v0.21.1/Windows; installed focused checks. Owner completed Holy Patronage and confirmed both restored Debug matches."
    acceptance_criteria:
      - "Owner approves M3 closure and Church scope."
      - "Church rules, card, persistence, replay, UI and balance verification pass."
      - "Owner completes Holy Patronage and confirms Debug MATCH."
    blocked_by: []
    evidence:
      - path: "docs/P21_CHURCH.md"
        ref: "555dc54e0702034df963a56e58885aff3c0c307e"
        note: "Approved and corrected scope, verification, signed builds and owner acceptance."
  - id: "towngame-plan-030"
    title: "Review next M4 institution packet"
    state: "planned"
    window: "Backlog"
    priority: "medium"
    due_date: null
    completed_at: null
    details: "Review optional credit or lightweight regional strategy and other remaining M4 candidates; select one bounded packet with owner."
    acceptance_criteria:
      - "Owner selects and approves the next bounded scope."
    blocked_by: []
    evidence:
      - path: "docs/DEVELOPMENT_ROADMAP.md"
        ref: "555dc54e0702034df963a56e58885aff3c0c307e"
        note: "M3 closed; first M4 Church packet accepted."
milestones: []
---

# TownGame roadmap

The front matter tracks the design work and owner review. [The living design](../docs/TOWNGAME_DESIGN.md) owns accepted rules; [the approved development roadmap](../docs/DEVELOPMENT_ROADMAP.md) owns the accepted milestone sequence. Systems 01–22 are mostly settled at principle level; System 23 is deferred. P1 transaction and P2 resources and households fixtures are accepted, including physical Android validation. P3 workforce and production and its provisional landscape UI are accepted by the owner. P4 projects and AP approved, implemented and locally verified; signed Android builds delivered. Physical P4 accepted by the owner. P5 playable sandbox and focused challenges implemented and verified locally; physical Android P5 accepted by the owner. M1 complete. P6 is approved, implemented, verified and physically accepted, including the archive and report UI patch. P7 political stability is approved, implemented, verified and physically accepted. P8, P9 and P10 approved, implemented, verified and physically accepted. P11 Legacy progression and grouped Challenges menu are approved, implemented, verified and accepted on Windows; physical Android testing of P11 was not reported. M2 complete. UI polish accepted on Android; P12 balance is verified and accepted as a provisional baseline. M3 P13 Regional Market, P14 Production and Market upgrades, P15 Research and Knowledge, P16 Starting Geography, P17 Milestone Cards, P18 Primary specialization, P19 Ambitions and P20 Difficulty and Progressive Onboarding are accepted. M3 closed; first M4 P21 Church and Institutional Credibility accepted. Next bounded scope awaits owner review. Scroll-speed tuning deferred to UI polish. No milestone schedule or deadline is implied.
