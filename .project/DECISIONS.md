---
schema_version: 1
project_id: "towngame"
decisions:
  - id: "towngame-decision-001"
    title: "Monthly, untimed runs"
    context: "The accepted time and run structure advances in discrete monthly turns, with planning before immediate resolution and no real-time waiting requirement."
    state: "resolved"
    resolution: "Use monthly turns with an untimed planning phase."
    decided_at: null
    evidence:
      - path: "docs/TOWNGAME_DESIGN.md"
        ref: "f63e24b9fafe0bd52788beaf3790bc90bae4d3c5"
        note: "Decision 001 is marked accepted."
  - id: "towngame-decision-002"
    title: "Lord's chamber and map table"
    context: "The accepted presentation places the Lord in a first-person ruling chamber, with the map table as the dense strategic interface."
    state: "resolved"
    resolution: "Use the chamber as the presentation frame while keeping the simulation separable for a conventional prototype."
    decided_at: null
    evidence:
      - path: "docs/TOWNGAME_DESIGN.md"
        ref: "f63e24b9fafe0bd52788beaf3790bc90bae4d3c5"
        note: "Decision 002 is marked accepted."
  - id: "towngame-decision-003"
    title: "Action Points and routine management"
    context: "Decision 003 distinguishes major interventions from routine management during monthly planning."
    state: "resolved"
    resolution: "Begin a month with 1 non-carryover Action Point; routine management normally costs none."
    decided_at: null
    evidence:
      - path: "docs/TOWNGAME_DESIGN.md"
        ref: "f63e24b9fafe0bd52788beaf3790bc90bae4d3c5"
        note: "Decision 003 is marked accepted; further AP progression remains open."
  - id: "towngame-decision-004"
    title: "Aggregate population and specialist workforce"
    context: "Decision 004 accepts aggregate visible age groups and a shared labor pool, while exact balance remains open."
    state: "resolved"
    resolution: "Show children, working-age adults, and elderly groups, with hidden cohorts for realistic aging and specialists in the overall labor pool."
    decided_at: null
    evidence:
      - path: "docs/TOWNGAME_DESIGN.md"
        ref: "f63e24b9fafe0bd52788beaf3790bc90bae4d3c5"
        note: "Decision 004 is accepted at the system level."
  - id: "towngame-decision-005"
    title: "Layered strategic resources"
    context: "Decision 005 accepts a small early resource set and map-table forecasting; detailed balance and later resources remain open."
    state: "resolved"
    resolution: "Start with Food, Wood, Stone, and Coin; show predicted outcomes before committing a month."
    decided_at: null
    evidence:
      - path: "docs/TOWNGAME_DESIGN.md"
        ref: "f63e24b9fafe0bd52788beaf3790bc90bae4d3c5"
        note: "Decision 005 is accepted at the system level."
  - id: "towngame-decision-006"
    title: "Linear or near-linear Legacy Point conversion"
    context: "System 16 explicitly revises older Systems 10–11 diminishing conversion direction."
    state: "resolved"
    resolution: "Use linear or near-linear Score-to-Legacy-Point conversion; challenge and talent costs provide the longer progression curve."
    decided_at: null
    evidence:
      - path: "docs/DESIGN_INDEX.md"
        ref: "f63e24b9fafe0bd52788beaf3790bc90bae4d3c5"
        note: "Supersede log identifies the System 16 revision."
      - path: "docs/TOWNGAME_DESIGN.md"
        ref: "f63e24b9fafe0bd52788beaf3790bc90bae4d3c5"
        note: "Authoritative snapshot states the revised conversion direction."
  - id: "towngame-decision-007"
    title: "Inspector, forecast, and event handling principles"
    context: "System 19D is mostly settled at the principle level, with exact dimensions and thresholds left to prototype tuning."
    state: "resolved"
    resolution: "Use a persistent Attention Strip, contextual inspector, hybrid forecast, and reversible planning-phase event responses."
    decided_at: null
    evidence:
      - path: "docs/TOWNGAME_DESIGN.md"
        ref: "f63e24b9fafe0bd52788beaf3790bc90bae4d3c5"
        note: "Decision 019D records these mostly settled principles."
  - id: "towngame-decision-008"
    title: "Information transparency and commitment safety"
    context: "System 19B settles information access and month-commitment principles while leaving precise tooltip and warning tuning open."
    state: "resolved"
    resolution: "Explain known and estimated information contextually, forecast consequences before commitment, and keep the Lord's Seal non-blocking."
    decided_at: null
    evidence:
      - path: "docs/TOWNGAME_DESIGN.md"
        ref: "f63e24b9fafe0bd52788beaf3790bc90bae4d3c5"
        note: "Decision 019B is mostly settled at the principle level."
  - id: "towngame-decision-009"
    title: "Customizable guidance without information loss"
    context: "System 19C settles guidance and UI customization principles while leaving the detailed option catalogue and presentation for prototype work."
    state: "resolved"
    resolution: "Offer presets and granular controls while preserving access to strategically available information."
    decided_at: null
    evidence:
      - path: "docs/TOWNGAME_DESIGN.md"
        ref: "f63e24b9fafe0bd52788beaf3790bc90bae4d3c5"
        note: "Decision 019C is mostly settled at the principle level."
  - id: "towngame-decision-010"
    title: "Monthly political overthrow"
    context: "The immediate Game Over rule at 100% Unrest was reopened after System 18; an imminent overthrow state is a direction to explore."
    state: "resolved"
    resolution: "One political overthrow roll after monthly effects resolve; maximum 50%; predicted risk accessible; survival permits recovery. Main-town military defeat is separate."
    decided_at: null
    evidence:
      - path: "docs/TOWNGAME_DESIGN.md"
        ref: "f63e24b9fafe0bd52788beaf3790bc90bae4d3c5"
        note: "System 07 marks the final trigger and recovery rules unresolved."
      - path: "docs/TOWNGAME_DESIGN.md"
        ref: "ff1acfcab909ca12fddd8fd72ecffa98c34e8613"
        note: "Accepted revision supersedes historical proposal."
  - id: "towngame-decision-011"
    title: "Church–Lord control and legitimacy"
    context: "System 18 presents independent, controlled, and co-opted Church possibilities, but defers the political balance."
    state: "resolved"
    resolution: "Independent tithes; Lord-funded normal religious projects; independent, open or covert control; withholding services may damage Church credibility; pilgrimage exclusive to Religious Centers."
    decided_at: null
    evidence:
      - path: "docs/TOWNGAME_DESIGN.md"
        ref: "f63e24b9fafe0bd52788beaf3790bc90bae4d3c5"
        note: "System 18 explicitly needs revisit later."
      - path: "docs/TOWNGAME_DESIGN.md"
        ref: "ff1acfcab909ca12fddd8fd72ecffa98c34e8613"
        note: "Accepted revision supersedes historical proposal."
  - id: "towngame-decision-012"
    title: "System 19A navigation domains"
    context: "Previously proposed top-level domains and monthly planning workflow were consolidated by final System 19."
    state: "resolved"
    resolution: "Use seven mostly settled top-level domains: Overview, People, Economy, Development, Governance, Region and Chronicle. The Lord's Seal is on Overview."
    decided_at: null
    evidence:
      - path: "docs/TOWNGAME_DESIGN.md"
        ref: "c05fd8a853baa56dd9c6902ef0a5df67cba51159"
        note: "Decision 019-FINAL supersedes the earlier proposed System 19A status."
  - id: "towngame-decision-013"
    title: "System 19 adaptive workspace and navigation consolidation"
    context: "Earlier plans left System 19E and System 19A navigation outstanding."
    state: "resolved"
    resolution: "Systems 19A–19E are mostly settled at principle level: Overview remains the town/map planning hub, while deep-management screens use an adaptive workspace."
    decided_at: null
    evidence:
      - path: "docs/TOWNGAME_DESIGN.md"
        ref: "c05fd8a853baa56dd9c6902ef0a5df67cba51159"
        note: "Decision 019-FINAL consolidates the UI principles."
  - id: "towngame-decision-014"
    title: "Passive representative town visualization"
    context: "System 20 chooses the visual representation of settlement development."
    state: "resolved"
    resolution: "Use a passive representative and seeded town view showing organic growth, grouped ordinary buildings, key landmarks and natural monthly visual updates."
    decided_at: null
    evidence:
      - path: "docs/TOWNGAME_DESIGN.md"
        ref: "c05fd8a853baa56dd9c6902ef0a5df67cba51159"
        note: "Decision 020 consolidates System 20."
  - id: "towngame-decision-015"
    title: "Optional loans and financial institutions"
    context: "System 21 considers credit and financial institutions as part of settlement strategy."
    state: "resolved"
    resolution: "Use optional strategic credit with transparent obligations, reputation, political consequences, variable bank control and possible failure; do not require currency issuance or private retail banking."
    decided_at: null
    evidence:
      - path: "docs/TOWNGAME_DESIGN.md"
        ref: "c05fd8a853baa56dd9c6902ef0a5df67cba51159"
        note: "Decision 021 consolidates System 21."
  - id: "towngame-decision-016"
    title: "System 22 warfare and territorial scope"
    context: "System 22A proposes but does not approve strategic warfare and optional limited territorial holdings."
    state: "resolved"
    decided_at: null
    evidence:
      - path: "docs/TOWNGAME_DESIGN.md"
        ref: "c05fd8a853baa56dd9c6902ef0a5df67cba51159"
        note: "The System 22A continuation leaves warfare and territory scope open."
      - path: "docs/TOWNGAME_DESIGN.md"
        ref: "ff1acfcab909ca12fddd8fd72ecffa98c34e8613"
        note: "Accepted revision supersedes historical proposal."
    resolution: "Strategic non-tactical warfare; basic tributaries, no additional town administration or permanent occupation requirement; main-town loss ends the run; peace offers always possible."
  - id: "towngame-decision-017"
    title: "Household and project resource priority"
    context: "Shared resource shortages compete with household consumption and projects."
    state: "resolved"
    resolution: "Default household needs take priority; deliberate override allowed. Separate persistent High / Normal / Low material priority per project, independent of labor allocation."
    decided_at: null
    evidence:
      - path: "docs/TOWNGAME_DESIGN.md"
        ref: "ff1acfcab909ca12fddd8fd72ecffa98c34e8613"
        note: "Owner choices dated 2026-12-21."
  - id: "towngame-decision-018"
    title: "Timed Mode deferred"
    context: "System 23 is an optional future concept."
    state: "resolved"
    resolution: "Re-evaluate near completion; inclusion in the base game, an optional mode, or omission remains undecided."
    decided_at: null
    evidence:
      - path: "docs/TOWNGAME_DESIGN.md"
        ref: "ff1acfcab909ca12fddd8fd72ecffa98c34e8613"
        note: "Owner explicitly deferred evaluation."
  - id: "towngame-decision-019"
    title: "Milestone sequence and incremental feature workflow"
    context: "Owner reviewed the six-milestone draft and selected four sequencing boundaries."
    state: "resolved"
    resolution: "Conventional UI first; separate monthly sandbox M1 and complete-run M2; economic development M3 before advanced systems M4; detail, implement and test one feature packet at a time after a small shared technical plan. No engine or code scope approved."
    decided_at: "2026-12-21T17:51:32Z"
    evidence:
      - path: "docs/DEVELOPMENT_ROADMAP.md"
        ref: "5b59eeae4611d3d018a952e3478d2e87150d7633"
        note: "Owner-approved roadmap boundaries."
  - id: "towngame-decision-020"
    title: "TownGame engine and P1 transaction scope"
    context: "M0 isolated technical validation demonstrated Windows and Android feasibility."
    state: "resolved"
    resolution: "Godot 4.8 stable, typed GDScript, one shared deterministic simulation with desktop and Android presentation adapters. Build approved P1 only."
    decided_at: "2026-12-22T15:42:50Z"
    evidence:
      - path: "docs/P1_MONTHLY_TRANSACTION.md"
        ref: "0f5f59c3a910073d5d16df41a03d6704e0d2a633"
        note: "M0 owner approval and P1 implementation approval recorded."
      - path: "game/README.md"
        ref: "84628dc1f25eac5c5c5cc4adbb4341c99fb277d4"
        note: "P1 implementation evidence, physical device gate remains open; no new game rules."

  - id: "towngame-decision-021"
    title: "P3 workforce, production and provisional game interface"
    context: "Owner reviewed P3 and asked to replace the text-heavy test harness with an intuitive landscape game interface."
    state: "resolved"
    resolution: "Automatic housing uses only unassigned labor; persistent jobs, idle first and proportional reductions when workforce shrinks; linear production up to capacity; simple housing and needs migration feedback. Conventional landscape interface with committed HUD, visible forecasts and warnings, separate Debug; fixture rates provisional; no P4 or detailed demographics."
    decided_at: "2026-12-24T00:12:44Z"
    evidence:
      - path: "docs/P3_WORKFORCE_PRODUCTION.md"
        ref: "4d15c91c0d51ea79f59ea5296efaab57b52a9036"
        note: "Owner-approved P3 design and revised UI scope."

  - id: "towngame-decision-022"
    title: "P4 project commissioning and construction"
    context: "Owner reviewed the Projects/AP packet after P3 acceptance and approved implementation on 2026-12-24."
    state: "resolved"
    resolution: "One AP per commissioned project, no carryover; require sufficient opening stock and full upfront allocation at Seal; work starts in commissioning month if funded. Persistent High/Normal/Low material priority, oldest first within priority, household protection/override and Normal housing retained. Workers persist, pausing preserves progress, committed cancellation has no refund; capacity applies next month. Farm and Quarry example projects, dedicated landscape Projects tab and AP indicator; provisional costs, no P5."
    decided_at: "2026-12-24T13:38:19Z"
    evidence:
      - path: "docs/P4_PROJECTS_AP.md"
        ref: "94cb95748d0620050d0ec1d454c258969e97c046"
        note: "Owner-approved P4 construction and AP decisions."

  - id: "towngame-decision-023"
    title: "P12 systemic balance before M3"
    context: "Owner observed excessive stockpiling, easy crises, too little sustained tax pressure, workforce replacement limits and oversized first-run Legacy rewards."
    state: "resolved"
    resolution: "Finite expandable storage, no spoilage or maintenance for now; logging camp and rising expansion costs; housing follows immigration policy; manual replacements, working and reduced idle contribution to taxes, lasting High/Very high burden; escalating crisis frequency/severity/duration; development milestones and diminishing supplied-month survival payouts. P12 baseline accepted provisionally; later balance updates based on feedback."
    decided_at: "2026-12-26T16:54:54Z"
    evidence:
      - path: "docs/P12_BALANCE.md"
        ref: "f6a860d5539611678c5096f7e9b4fb3819058d17"
        note: "Owner-approved balance packet and final verification."

  - id: "towngame-decision-024"
    title: "P13 Regional Market"
    context: "Owner chose regional trade as first M3 packet and approved the detailed scope."
    state: "resolved"
    resolution: "One standing order per Food, Wood and Stone; target/reserve with monthly limit, priority and optional price limit; imports before household settlement using opening Coin after costs, exports after local uses; shared finite capacity expandable by Markets, dynamic visible locked prices and availability, no circular funding. P12 retained as Archive; no contracts, geography or research. Owner confirmed Trade challenge and Debug MATCH."
    decided_at: "2026-12-27T01:18:27Z"
    evidence:
      - path: "docs/P13_REGIONAL_MARKET.md"
        ref: "b03385d6d1a89f78c88aca310e15445816a81e23"
        note: "Owner-approved scope, tested implementation and acceptance."

  - id: "towngame-decision-025"
    title: "P14 Production and Market upgrades"
    context: "Owner approved a single processing chain, Planks, and optional upgrades to existing Markets."
    state: "resolved"
    resolution: "Dedicated persistent Sawmill jobs and manual replacements; 1 Wood to 1 Plank, after household/housing/project uses and protected reserve. Planks share trade capacity as a fourth order, with separate storage expanded by Stockyards. Market upgrades consume Planks and expand capacity next month; one upgrade per existing Market. Ordinary Markets remain available. Owner accepted completed Production challenge and Debug MATCH."
    decided_at: "2026-12-27T16:14:50Z"
    evidence:
      - path: "docs/P14_PRODUCTION_MARKET_UPGRADES.md"
        ref: "8e6c3480d169591358e0b21a625e6d62efa54bf1"
        note: "Owner-approved scope, verified implementation and owner acceptance."

  - id: "towngame-decision-026"
    title: "P15 Research and Knowledge and treasury arrears"
    context: "Owner approved institutional research and requested that ongoing costs may take Coin negative rather than blocking all work on insolvency."
    state: "resolved"
    resolution: "Scholar Hall and persistent scholar jobs; one AP to commission, opening Coin for upfront cost, monthly work costs, one discovery focus with pause/switch retaining progress. Three contextual discoveries unlock Irrigation works, Granary upgrades and Infirmaries; completed upgrades apply next month. Unlimited arrears for ongoing obligations only; new commissions and imports require available funds, debt depth and duration add political pressure, taxes and exports repay debt. No banks or loans yet. Owner confirmed Research challenge and Debug MATCH."
    decided_at: "2026-12-27T19:30:11Z"
    evidence:
      - path: "docs/P15_RESEARCH_KNOWLEDGE.md"
        ref: "42c74796a7b466872da8426a359481f07140ce30"
        note: "Owner-approved scope, verified implementation, calibration and owner acceptance."

  - id: "towngame-decision-027"
    title: "P16 Starting Geography"
    context: "Owner approved one fixed starting region per new run, with meaningful, moderate economic trade-offs."
    state: "resolved"
    resolution: "Three archetypes and one compatible trait, revealed before the first month and persistent through reopening; no free reroll. Mixed advantages and drawbacks; regional production, Market capacity and per-good availability and active crisis severity only, no timing or price changes. Defer score bonuses until calibrated difficulty evidence. Owner confirmed Timber Road and Debug MATCH."
    decided_at: "2026-12-28T00:51:44Z"
    evidence:
      - path: "docs/P16_STARTING_GEOGRAPHY.md"
        ref: "5b45b497bad62fd18f574c59bb8c6e657179c46f"
        note: "Owner-approved scope, verified implementation, calibration and owner acceptance."

  - id: "towngame-decision-028"
    title: "P17 Milestone Cards overhaul"
    context: "Owner wanted less tedious building and research queues and roguelite choices that drive specialization."
    state: "resolved"
    resolution: "One unified three-card offer at founding and increasing peak-population milestones; free immediate building or individual upgrade, permanent technology, reroll rewards. Basic option guaranteed, automatic housing, tier odds and geography/choice affinity, finite rerolls, three Progression Legacy talents; AP hidden, older settlements retained. Formal specialization deferred. Owner confirmed Charter Year and Debug MATCH."
    decided_at: "2026-12-28T16:30:30Z"
    evidence:
      - path: "docs/P17_MILESTONE_CARDS.md"
        ref: "d8fced1ce78683270a5fbd9ec894f3cb5b6ad497"
        note: "Owner-approved scope, verified implementation, calibration and owner acceptance."

  - id: "towngame-decision-029"
    title: "P18 Primary settlement specialization"
    context: "Owner approved specialization based on choices in the milestone-card loop."
    state: "resolved"
    resolution: "Four economic identities; chosen cards only; permanent recognition after four matching cards, tiers at 4/7/10, guaranteed next offer and weighted thereafter, small hybrid card pool and 18 conditional rewards through choices. Guided Guild Charter practice and restart. Owner completed challenge and Debug MATCH; P18.3 retains older verified practice checkpoints in an archive and improved Android reopening to just over one second. Normal unchanged."
    decided_at: "2026-12-28T20:34:01Z"
    evidence:
      - path: "docs/P18_SPECIALIZATION.md"
        ref: "e829dbf5d946f618753953a970705e6662f5c3a6"
        note: "Approved scope, full verification, calibrated balance, owner acceptance."

  - id: "towngame-decision-030"
    title: "P19 Ambitions"
    context: "Owner approved Ambitions first to give each run a distinct direction."
    state: "resolved"
    resolution: "One optional irrevocable Ambition after region reveal, four goal families with three sequential tiers, sustained or cumulative completion secured for the run, same reward across regions with visible trade-offs. Repeatable +1/+2/+3 LP and next tier unlocked only in eligible Normal defeat; no practice or abandonment reward. Owner completed Ambition Trial and confirmed Debug MATCH."
    decided_at: "2026-12-31T03:37:57Z"
    evidence:
      - path: "docs/P19_AMBITIONS.md"
        ref: "82299e04a3bbba567b05063c1f49ee012c9cb596"
        note: "Approved scope, full checks, calibrated goals, verified signed builds and owner acceptance."

  - id: "towngame-decision-031"
    title: "P20 difficulty and progressive onboarding"
    context: "Owner approved Normal and Hard with gradual achievement-based discovery."
    state: "resolved"
    resolution: "Fresh runs hide locked choices. Eligible Normal defeat earning at least 5 base LP unlocks Ambitions; completed Tier I Ambition at eligible scored defeat unlocks Hard. Legacy shows requirements; no purchase, practice or abandonment rewards. Difficulty is chosen irrevocably before region. Normal unchanged; Hard builds World Pressure 25% faster, raises negative political impacts by rounded 15%, multiplies final score by 1.5, with fixed Ambition bonus unaffected. Owner confirmed Proving Ground and Debug MATCH."
    decided_at: "2026-12-31T15:03:10Z"
    evidence:
      - path: "docs/P20_DIFFICULTY.md"
        ref: "d676037e9f934a62a5e7b2063cc7dc5d7ebaf6b5"
        note: "Approved scope, full checks, calibrated difficulty, signed builds and owner acceptance."

  - id: "towngame-decision-032"
    title: "M3 closure and P21 Church and Institutional Credibility"
    context: "Owner closed M3 and selected optional Church as first M4 institution; corrected Open Control to a rare irreversible card."
    state: "resolved"
    resolution: "Optional mid-game independent Church, dynamic support and persistent credibility, modest household tithes, optional Lord subsidy, separate treasury and bounded political hardship relief. Almshouse and Chapter house follow-up cards; Open Control is a rare Exceptional card only after founding and irreversible, not a policy toggle. No pilgrimage, covert control or Religious Center specialization yet. Owner completed Holy Patronage and confirmed P21 and restored P17 Debug MATCH."
    decided_at: "2026-12-31T22:35:34Z"
    evidence:
      - path: "docs/P21_CHURCH.md"
        ref: "555dc54e0702034df963a56e58885aff3c0c307e"
        note: "Approved corrected scope, verified implementation, calibrated balance, signed builds and owner acceptance."


---

# TownGame decisions

The front matter summarizes selected project-level choices. [The living design](../docs/TOWNGAME_DESIGN.md) retains the full rules, proposals and superseding revisions; [the design index](../docs/DESIGN_INDEX.md) locates them. Resolution means documented at design-principle level, not implemented or playtested. Unverified decision timestamps remain null.
