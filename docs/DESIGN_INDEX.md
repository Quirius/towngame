# Design index

Locator for [TOWNGAME_DESIGN.md](TOWNGAME_DESIGN.md). **This index holds no design
facts and no status promises.** It maps section names to line numbers so a task can
open the few sections it needs instead of reading the design document.

Read it under the task routes in [AGENTS.md](../AGENTS.md) and the project rules in
[agent-project-rules.md](agent-project-rules.md).

## How to use this index

1. Find the topic in the topic map or system table below.
2. Read the line range shown, plus any section the **Superseded by** column names.
3. Before changing a rule, confirm it has not been superseded — the status snapshot
   at the top of the design document is authoritative over the table here.
4. After editing the design document, refresh the affected line numbers here.

Line numbers are a convenience, not an identifier. **Section names are the stable
identifiers.** Numbering in the design document is organic and has known collisions,
listed under [Known numbering hazards](#known-numbering-hazards).

## Current work

Resume at [the approved development roadmap](DEVELOPMENT_ROADMAP.md). Systems 01–22 are mostly settled at principle level; exact feature detailing and balancing remain open. System 23 is deferred. M2 began with the approved [P6 seasonal survival packet](P6_SEASONAL_SURVIVAL.md).

## Topic map

| Topic | Section | Line |
| --- | --- | --- |
| Time, turns, seasons, run structure | Decision 001 — Time and Run Structure | 77 |
| Calendar, March 1250 start, climate outlook, run pacing targets | Accepted revision — Calendar, seasons and run pacing (P6) | 3394 |
| Player role, Lord, ruling chamber | Decision 002 — Player Role and Presentation Frame | 99 |
| Action Points, monthly planning | Decision 003 — Monthly Planning and Action Points | 119 |
| Population, workforce, aging, specialists | Decision 004 — Population and Workforce | 271 |
| Resources, economy, food, stockpiles, trade | Decision 005 — Resources and Economy | 230 |
| Buildings, housing, infrastructure, maintenance | Decision 006 — Buildings and Infrastructure | 369 |
| Unrest, legitimacy, collapse, political state | Decision 007 — Unrest, Legitimacy, and Collapse Pressure | 437 |
| Difficulty tiers, world pressure, expectations | Decision 008 — Difficulty Escalation and Expectations | 634 |
| Events, crises, event memory, event pacing | Decision 009 — Events and Persistent Crises | 746 |
| Score, milestones, legacy points, records | Decision 010 — Run Objectives, Milestones, Scoring, and Meta Rewards | 1101 |
| Legacy talent tree, meta progression | Decision 011 — Meta Progression Structure | 1284 |
| Legacy Points award and first talents (implemented minimum) | Accepted revision — Legacy Points and talents (P11) | 3437 |
| Specialization and run identity | Decision 012 — Specialization & Run Identity | 1371 |
| Policies, laws, reforms, decrees | Decision 013 — Policies, Laws & Ongoing Management | 1453 |
| Research, knowledge, technology | Decision 014 — Research, Knowledge & Technology | 1516 |
| Trade, regional economy, contracts | Decision 015 — Trade, External Economy & Regional World | 1588 |
| Run setup, ambitions, difficulty selection | Decision 016 — Ambitions, Difficulty & Run Setup | 1663 |
| Geography, regions, starting conditions | Decision 017 — Starting Geography, Regions & Settlement Conditions | 1735 |
| Religion, church, cultural life | System 18 — Religion, Social Institutions & Cultural Life | 1807 |
| Map table, UI, information architecture | System 19 — Map Table, UI & Information Architecture | 1895 |
| Navigation domains, planning workflow | System 19A — Navigation Domains & Core Planning Workflow | 2069 |
| Tooltips, transparency, commitment safety | System 19B — Tooltips, Information Transparency & Commitment Safety | 2113 |
| UI customization, guidance, confirmations | System 19C — UI Customization, Guidance & Confirmations | 2313 |
| Right inspector, forecast, events, decisions | System 19D — Right Inspector, Forecasts, Events & Decision Presentation | 2606 |
| Central workspace, deep management views | System 19E — Central Workspace, Navigation & Deep Management Views | 2925 |
| Settlement visual presentation | System 20 — Town Visualization & Modular Presentation | 3187 |
| Lenders, loans, banking, default | System 21 — Banking, Credit & Monetary Control | 3268 |
| Armies, warfare, territorial expansion | System 22 — Warfare, Armies & Regional Politics | 3346 |

Sections that carry real content but are not a numbered Decision or System:

| Topic | Section | Line |
| --- | --- | --- |
| Concept and core design principles | 1. Game Concept | 54 |
| Projects, construction, worker allocation | 3. Projects, Construction, and Development | 143 |
| Ideas explicitly not yet accepted | 4. Important Design Ideas — Not Yet Accepted | 189 |
| Unresolved questions carried from early systems | 5. Open Questions | 211 |
| Parked and open future systems | Parked Future Systems (System 22 settled at principle level, System 23 deferred) | 3342 |
| Where to resume design discussion | Continuation Point | 3376 |

## Accepted revisions

| Topic | Section | Line |
| --- | --- | --- |
| Political overthrow | Final collapse trigger — accepted monthly political overthrow | 486 |
| Church–Lord relationship and pilgrimage | Accepted System 18A–18E consolidation | 1876 |
| Military and tributary rules | Accepted System 22A–22K consolidation | 3350 |
| Household and material allocation | Resource shortages and project priority | 181 |
| Calendar, seasons, outlook information and pacing (refines Decision 001) | Accepted revision — Calendar, seasons and run pacing (P6) | 3394 |
| Monthly score, Chronicle, run records (first form of Decision 010 and System 19's Chronicle) | Accepted revision — Chronicle and monthly score (P10) | 3428 |
| Legacy Points award, four permanent talents, practice profile, Challenges menu (first form of Decisions 010–011 and System 16 conversion) | Accepted revision — Legacy Points and talents (P11) | 3437 |
| Pre-M3 balance for P12 runs: finite storage, rising costs and Logging camp, housing target, cover for the sick, work-based taxes with lasting burden, crisis curve, milestone and survival score | Accepted revision — balance pass (P12) | 3447 |
| Regional Market for P13 runs (first slice of Decision 015): standing import/export orders, monthly quotes and availability, shared trade capacity, Market building | Accepted revision — Regional Market (P13) | 3460 |
| Production for P14 runs: Planks, the Sawmill (persistent jobs, surplus milling above a Wood reserve), the Plank order, the Market upgrade | Accepted revision — Production and Market upgrades (P14) | 3470 |
| Starting geography for P16 runs (first slice of Decision 017): three archetypes with two traits each, one fixed region per run revealed before the first month, production, trade-access and crisis-severity percentages, no score bonus | Accepted revision — Starting geography (P16) | 3481 |
| Milestone card progression for P17: three free immediate cards per peak threshold; no construction or research queues; AP deferred, tier and affinity weighting, rerolls and Progression Legacy | Accepted revision - Milestone cards (P17) | 3490 |

## System table

Status values reflect the authoritative design snapshot through System 22 at the
top of TOWNGAME_DESIGN.md. These are design statuses, not working software.

| System | Section line | Status | Notes |
| --- | --- | --- | --- |
| 01 | 77 | Mostly settled | Calendar and seasons revision at line 3394 |
| 02 | 99 | Mostly settled | — |
| 03 | 119 | Mostly settled | — |
| 04 | 271 | Mostly settled | Exact balance open |
| 05 | 230 | Mostly settled | Detailed economy balancing open |
| 06 | 369 | Mostly settled | — |
| 07 | 437 | Mostly settled | Monthly political-overthrow roll; first provisional curve accepted for P7 (see "Accepted revision — Unrest, Legitimacy and monthly overthrow (P7)"); final balance open |
| 08 | 634 | Mostly settled | Detailed thresholds open |
| 09 | 746 | Mostly settled | Event probabilities and content open |
| 10 | 1101 | Mostly settled | Formula balance open |
| 11 | 1284 | Mostly settled | — |
| 12 | 1371 | Mostly settled | Thresholds and content open |
| 13 | 1453 | Mostly settled | Formula balance open |
| 14 | 1516 | Mostly settled | Catalogue and costs open |
| 15 | 1588 | Mostly settled | Price model open; first provisional Regional Market slice accepted for P13 (line 3460) and Planks trade for P14 (line 3470); regional trade access for P16 (line 3481); contracts and uncertainty open |
| 16 | 1663 | Mostly settled | Multipliers and pacing open |
| 17 | 1735 | Mostly settled | First provisional slice for P16 (line 3481): three archetypes, six traits, production, trade and crisis-severity scaling; infrastructure, remnants, challenge bonuses and manual selection open |
| 18 | 1807 | Mostly settled | Independent tithes, control, religious construction and pilgrimage boundary |
| 19 | 1895 | **Mostly settled** | Systems 19A–19E and structural UI decisions accepted at principle level |
| 20 | 3187 | **Mostly settled** | Passive representative town visualization |
| 21 | 3268 | **Mostly settled** | Optional loans, banking and monetary control |
| 22 | 3346 | Mostly settled | Strategic warfare and tributaries; detailed mechanics open |
| 23 | 3365 | Deferred | Evaluate near completion; inclusion not decided |

## Supersede log

Only revisions the design document itself marks as superseding. Add a row whenever a
later section explicitly overrides an earlier rule.

| Older rule | Superseded by | Effect |
| --- | --- | --- |
| Decision 003 AP-funded projects, section 3/P4 construction, Decision 014/P15 commissioned research (new P17 runs only) | Accepted revision - Milestone cards (P17), line 3490 | Peak-population choices grant buildings, individual upgrades and technology free and immediately; housing stays automatic; AP deferred. P1-P16 remain playable under their own rules. |
| `100% Unrest = immediate Game Over on month resolution` (System 07 prototype rule) | Decision 007, "Final collapse trigger — accepted monthly political overthrow" | One roll after monthly effects resolve; maximum 50%; no roll during planning |
| Systems 10–11 diminishing LP-conversion direction | System 16; see "Legacy Point score conversion — revised by System 16" (line 1184) and "Legacy Point economy — revised by System 16" (line 1355) | Score → Legacy Points is now linear or near-linear; pacing comes from talent cost escalation |
| Early settlement-development proposals in Systems 1–3 | Decision 005 and Decision 006 | Organic housing, layered resources, and map-table forecasting replaced earlier development detail |
| Earlier Church control possibilities | Accepted System 18A–18E consolidation | Autonomy, independent tithes, Lord-funded buildings, service leverage and exclusive Religious Center pilgrimage are settled |
| Initial warfare/territory proposal (22A) | Accepted System 22A–22K consolidation | Strategic warfare; basic tributaries; no second town |
| Early tentative material-priority concept | Resource shortages and project priority | Default household priority with override; persistent per-project material priority |
| P10 monthly linear score (Accepted revision — Chronicle and monthly score (P10), line 3428), for P12 runs only | Accepted revision — balance pass (P12) (line 3447) | Milestones and bounded survival rewards; P10/P11 runs keep p10_score_v1 |
| P9 flat tax Coin 1/2/3/5/7 (line 3419), for P12 runs only | Accepted revision — balance pass (P12) | Coin from actual work; High/Very high lasting burden; Very high Legitimacy erosion |
| P3/P4 one-home vacancy housing target and fixed 40 wood places, for P12 runs only | Accepted revision — balance pass (P12) | Homes follow immigration openings (two a month); Logging camp; tiered costs |
| P8 crisis chance, severity, effect and duration coefficients (line 3415), for P12 runs only | Accepted revision — balance pass (P12) | Same protocol, P12 curve and own event stream |

## Known numbering hazards

These are documentation defects, not design decisions. This index works around them
by using section names. They are recorded here so a reader is not misled by the
numbers in the design document.

- **Duplicate `## 5`.** Line 211 is `5. Open Questions`; line 230 is
  `5. Decision 005 - Resources and Economy`.
- **Out-of-order Decision numbering.** `5. Decision 005` (230) precedes
  `6. Decision 004` (271).
- **System 11 appears three times.** `### System 11 - Meta Progression Structure`
  (line 1249, under `## Next Design System`) and `## System 11 - Meta Progression
  Structure` (line 1266) are topic lists; line 1284 is `Decision 011` with the real
  content. Line 1268 states the Decision is authoritative.
- **Several unnumbered `##` sections.** Decisions 006–017 and Systems 18–19 carry no
  number in their heading, while Decisions 001–005 do.
- **Heading levels migrate within one family.** The Decision/System family is nested
  at `##`, then System 19's subsections at `###`, then System 19's decisions at `####`.
  `## Decision 019B`-style content sits inside `## System 19` rather than beside it.
- **`19B` is ambiguous.** `### System 19B` (line 2113) and `#### Decision 019B`
  (line 2295) both exist. `19A` has no `#### Decision 019A` counterpart.
- **`# Later Design Systems` (line 1369)** is an unnumbered top-level tier between
  `##` sections and is not in the status snapshot.
- **System 23 is deferred and absent from the numbered top status snapshot**; Systems 01–22 have settled design principles.
- **`# Accepted Revisions After M1` (line 3392)** is an unnumbered top-level tier appended after `# Continuation Point` so earlier line numbers stay valid.
- **Resolved:** the `#### Decision 019D` heading (line 2897) used to wrap across two
  source lines; it is now a single line.

## Maintenance

- Refresh line numbers after any edit that shifts the design document.
- Add a supersede-log row whenever a section explicitly overrides an earlier rule;
  keep the superseded text in the design document rather than deleting it.
- Keep this file a locator. Design facts belong in the design document.

- P18 approved Primary Specialization design revision: see [P18 packet](P18_SPECIALIZATION.md) and the living design heading **Accepted design revision - Primary settlement specialization (P18)**. Supplements Decision 012; P17 and earlier rules remain archived. P18.1 restart, guided route and performance corrections physically accepted; P18.2 improved fresh entry; Android diagnostics isolated long accumulated-history recovery. P18.3 practice-only verified history archive retains all bytes, bounds active decoding, and leaves Normal unchanged. Final 81,096 checks passed; owner confirmed Android reopen just over one second and approved publication on 2026-12-31. P18 accepted.
- P19 approved Ambitions slice (accepted): see [P19 packet](P19_AMBITIONS.md) and the living design headings **Decision 016 — Ambitions, Difficulty & Run Setup** (line 1663) and its **Ambitions** subsection (line 1688). Implements one optional Ambition per run only; Ambition slots, difficulty and run setup beyond it stay outside P19. Targets calibrated against 120 runs; reward schedule unchanged. Full regression passed; owner completed Ambition Trial and confirmed Debug MATCH. P18 stays playable through the Archive.
- P20 approved Difficulty and Progressive Onboarding: see [P20 packet](P20_DIFFICULTY.md), extending Decision 016. Earn at least 5 base LP on an eligible scored Normal defeat to open Ambitions; complete a Tier I Ambition at eligible scored defeat to open Hard. Normal or Hard is irrevocable before region reveal; Hard uses faster World Pressure, rounded additional political losses, and x1.5 final score with unchanged Ambition bonus. Setup hides locked choices. Stage A/B and 168-run balance calibration verified; both P20 replay pins reproduced, 90,578 staging and installed checks each passed, signed Android and Windows packages verified; owner confirmed challenge and Debug MATCH on 2026-12-31. P19 and earlier remain archived. System 18 ordinary construction wording predates the accepted P17 milestone-card model; reconcile any future Church implementation with P17 during scope review.

- P21 Church and Institutional Credibility (accepted 2027-01-02): [P21 packet](P21_CHURCH.md), first M4 packet. Optional Church card, separate treasury, bounded political relief and credibility. Owner correction: Open Control is a rare, irreversible later card; no reversible policy or cooldown. P20 remains archived.
