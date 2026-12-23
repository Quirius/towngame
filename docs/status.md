# Current state

Load when assessing current work or a matching problem. Reviewed 2026-12-23 against
the repository; per-system design status lives only in the
[system table](DESIGN_INDEX.md#system-table) and is not repeated here.

- Branch `main`, remote `origin`; no tags. The repository holds the authoritative design and the P1/P2 Godot source and eight suites under [game/](../game/README.md). The existing CI automation is the Project HQ freshness check (`scripts/check_project_hq_freshness.py`,
  run by `.github/workflows/project-hq-freshness.yml`, tested in `.github/tests/`).

- Design progress: Systems 01–22 are mostly settled at design-principle level. Exact
  feature details and balancing remain open; Godot 4.8 with typed GDScript is approved. System 23
  is explicitly deferred until near completion. Next step:
  [Development roadmap](DEVELOPMENT_ROADMAP.md), milestone sequence approved; M0 and P1 acceptance passed; owner confirmed physical Android v0.1.2 controls, committed save/reopen and matching replay. [P2 resources and households](P2_RESOURCES_HOUSEHOLDS.md) approved and implemented; local tests and exports passed; owner reported controls working but requested inertial scroll. Owner confirmed P2 replay MATCH but v0.2.2 still stopped scrolling immediately; v0.2.3 measures timed finger displacement and passes both native viewport reproductions. Awaiting physical scroll feel and committed save/update confirmation. No P3 until acceptance and packet review.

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
