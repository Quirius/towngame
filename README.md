# towngame

A town game.

## Status

P1 monthly transaction fixture accepted. P2 resource and household fixture is implemented in [game/](game/README.md) (Godot 4.8 typed GDScript). Windows and signed Android exports verified; owner accepted physical Android v0.2.3 controls, momentum, replay and saved-state update. P3 workforce and production is implemented with a provisional landscape game UI; local tests and exports passed, and owner accepted the physical Android build and improved UI. P4 projects and AP implemented with a dedicated landscape Projects interface; 15,244 automated checks, Windows and signed Android exports verified. Owner accepted physical Android P4 overall on 2026-12-24. See [P4 scope](docs/P4_PROJECTS_AP.md). P5 playable loop adds a fresh Normal sandbox, focused Heating and Construction challenges, separate saves, terminal objectives and a non-blocking monthly report. 21,653 automated checks and 300 native render checks passed; signed Android and Windows builds verified. Owner accepted P5 on physical Android, confirmed replay MATCH after updating and completed both challenges. M1 complete. See [P5 scope](docs/P5_PLAYABLE_LOOP.md). P6, the first M2 packet, adds named months from March 1250, seasons, known monthly weather with a broad outlook, and a hard-winter challenge. 32,753 automated checks (21 suites plus cold process checks) and 390 native GPU checks passed; all 32,753 automated checks also passed in the actual checkout. Windows and signed ARM64 v0.6.0/v0.6.1 Android builds verified; physical Android acceptance pending. See [P6 scope](docs/P6_SEASONAL_SURVIVAL.md).

The authoritative design context is
[docs/TOWNGAME_DESIGN.md](docs/TOWNGAME_DESIGN.md). Do not read it whole —
[docs/DESIGN_INDEX.md](docs/DESIGN_INDEX.md) maps topics to sections and records
per-system status.

## Documentation

- [AGENTS.md](AGENTS.md) - shared agent instructions and task routing (Claude Code
  loads it through `CLAUDE.md`).
- [docs/agent-project-rules.md](docs/agent-project-rules.md) — project rules,
  delegation, Git and releases.
- [docs/DESIGN_INDEX.md](docs/DESIGN_INDEX.md) — section locator, system status,
  supersede log and known numbering hazards.
- [docs/README.md](docs/README.md) — documentation map.
- [docs/TOWNGAME_DESIGN.md](docs/TOWNGAME_DESIGN.md) — the design itself.
