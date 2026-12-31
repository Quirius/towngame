# Current state

Load when assessing current work or a matching problem. Reviewed 2026-12-31 against
the repository; per-system design status lives only in the
[system table](DESIGN_INDEX.md#system-table) and is not repeated here.

- Branch `main`, remote `origin`; no tags. The repository holds the authoritative design and the P1-P20 Godot source and 75 suites under [game/](../game/README.md). The existing CI automation is the Project HQ freshness check (`scripts/check_project_hq_freshness.py`,
  run by `.github/workflows/project-hq-freshness.yml`, tested in `.github/tests/`).

- Design progress: Systems 01–22 are mostly settled at design-principle level. Exact
  feature details and balancing remain open; Godot 4.8 with typed GDScript is approved. System 23
  is explicitly deferred until near completion. Next step:
  [Development roadmap](DEVELOPMENT_ROADMAP.md), milestone sequence approved; M0 and P1 acceptance passed; owner confirmed physical Android v0.1.2 controls, committed save/reopen and matching replay. [P2 resources and households](P2_RESOURCES_HOUSEHOLDS.md) approved, implemented and accepted; all local checks and exports passed. Owner confirmed v0.2.3 physical swipe momentum, replay MATCH and sealed month/claim retained after signed update; scroll speed tuning deferred to later UI polish. Owner approved and implemented [P3 workforce and production](P3_WORKFORCE_PRODUCTION.md) including landscape and a more intuitive provisional UI. Local tests, replay, desktop startup and signed Android exports verified. Owner reported everything seemed in order and the UI was much better after the physical phone test instructions on 2026-12-24. P3 accepted. Owner approved and implemented [P4 projects and AP](P4_PROJECTS_AP.md); core, interface, touch and save/replay checks and signed Windows/Android exports verified. Owner accepted P4 on 2026-12-24, reporting everything was as it should be after receiving the physical phone test procedure; Owner approved and implemented [P5 playable loop](P5_PLAYABLE_LOOP.md), endless Normal sandbox and two fixed challenge scenarios, independent saves/restart, terminal objective results and non-blocking monthly report. 21,653 checks in both staging and actual checkout, 300 independent native render checks, signed ARM64 v0.5.0/v0.5.1 and Windows startup/replay verified. On 2026-12-24 the owner confirmed everything worked, Debug MATCH after updating, and completion of both challenges. Overall physical Android acceptance is recorded; individual on-device checks were not independently observed. M1 complete. Owner approved [P6 seasonal calendar and winter survival](P6_SEASONAL_SURVIVAL.md), the first M2 packet, and the accepted calendar, outlook and pacing revision of Decision 001. 32,753 automated checks (21 suites plus cold process checks) and 390 native GPU checks passed; all 32,753 automated checks also passed in the actual checkout. Windows and signed ARM64 v0.6.0/v0.6.1 Android builds verified; physical Android acceptance pending. Subsequent owner acceptance of P6-P11 completed M2; P12 was accepted as the provisional balance baseline. [P13 Regional Market](P13_REGIONAL_MARKET.md) was approved, implemented, verified and accepted on 2026-12-27 after the owner confirmed the Trade challenge and Debug MATCH. M3 continues: [P14 Production and Market upgrades](P14_PRODUCTION_MARKET_UPGRADES.md) was approved on 2026-12-27 and is implemented in the actual checkout (default entry P14); verification and Windows/signed Android exports passed, builds delivered; owner completed Production and confirmed Debug MATCH on 2026-12-27. P14 accepted. P15 Research and Knowledge, P16 Starting Geography, P17 Milestone Cards and P18 Primary Specialization are implemented and accepted. The default entry is P18.3; its practice-only recovery archive preserves earlier checkpoints and the owner confirmed improved Android reopen timing. P19 Ambitions and P20 Difficulty and Progressive Onboarding subsequently implemented, verified and owner-accepted on 2026-12-31. Default entry is P20; P19 and earlier remain playable in Archive. P20 90,578 checks, 168 calibration runs, 16 replay pins and signed builds verified; owner confirmed Proving Ground and Debug MATCH. M3 playable baseline awaits review before the next packet.

- Documentation set: root `AGENTS.md` (shared agent instructions; `CLAUDE.md` imports
  it), `README.md`, `docs/README.md` (documentation map), `docs/agent-project-rules.md`
  (rules, response style, delegation, Git and releases), `docs/checks.md`,
  `docs/DESIGN_INDEX.md` (locator for the design document), `docs/INITIAL_SETUP.md`
  (historical record of the indexing pass), `docs/TOWNGAME_DESIGN.md` (the
  authoritative design), `docs/DEVELOPMENT_ROADMAP.md` (proposed development milestones), `.project/` (Project HQ reporting) and this file.

- Known documentation defects (duplicate numbering, heading-level drift, ambiguous
  `19B`) are recorded under [Known numbering hazards](DESIGN_INDEX.md#known-numbering-hazards)
  rather than fixed in the design document.

Keep test counts, machine-specific results and dated evidence out of always-loaded
instructions. Update this file when a system's status or a structural fact changes.
