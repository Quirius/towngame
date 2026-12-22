# P1 - Monthly transaction and saved state

**DRAFT for owner review, 2026-12-22. No production implementation authorized.**

## M0 decision (approved 2026-12-22)

Godot 4.8 stable, typed GDScript, one project and shared deterministic simulation,
with conventional desktop (Windows) and phone (Android) management presentations.
Future Windows 3D remains a presentation adapter; Android uses text/controls, no
desktop-only 3D assets. Both builds must be delivered and exercised in each
playable packet. The isolated M0 validation prototype is disposable, not the
production game's rules, UI, or save format.

Evidence: 184 automated replay/persistence/interaction checks; the same 100-month
digest (e8d15763) on Windows and the physical Android phone; owner confirmed
month advancement, save/reopen and signed in-place update through month 5.
Windows build startup and a separate source-render probe on the intended GPU
passed. APK excluded desktop-only assets. This establishes feasibility, not
production durability under power loss, complete accessibility or performance.

## 1 | Purpose and boundary

P1 establishes the monthly transaction contract that P2 resources/households,
P3 workforce/production, P4 projects/AP, and P5 playable loop will reuse. It
implements a small deterministic **test fixture**, not real economic mechanics.
No morale counter, unsupported workforce default, production coefficients,
crises, political rolls, 3D chamber, or full seven-domain UI. Those belong to
their specific later packets. The actual player-facing game design remains
[TOWNGAME_DESIGN.md](TOWNGAME_DESIGN.md), Decisions 001/003 and 019E/019-FINAL.

## 2 | Shared technical plan

- Simulation (typed scripts, no scene/UI dependencies): versioned MonthState
  value, Plan, deterministic resolver and Forecast; inputs/outputs explicit.
  Baseline remains immutable during planning. A shared application/controller
  owns the live plan and single commit state machine.
- Views: conventional Overview and one narrow sample management page; both
  desktop/phone use the same commands and state. No duplicated simulation code.
  Header = committed state, forecast = projected state, pending = net changes.
- Persistence adapter: local app-private file storage, versioned schema,
  run identity, month/generation, complete simulation and RNG state, outcome
  summary, validation and corruption detection. Use explicit data serialization,
  stable IDs and integer encodings; preserve 64-bit values as decimal strings,
  not JSON floating-point numbers. No password or personal data in fixtures.
- Versioned simulation-owned seeded RNG with published deterministic test vectors,
  separate cosmetic randomness. Forecast cannot consume or reveal hidden
  gameplay randomness; deterministic known effects only. Stable iteration and
  explicit tie-breaks (priority, stable ID when required by later rules).
  Version/schema incompatibility must be reported rather than silently loaded.
- One active run, one writer, no cloud sync, rollback UI, or backup/migration
  workflow in P1. OS-specific power-loss durability is not claimed.

## 3 | Player-visible monthly lifecycle

1. **Open month N:** always begin at a validated saved baseline (create an initial
   generation for a new run); initialize a provisional plan from it.
2. **Plan:** edit, undo meaningful transactions, Reset Subpage, Reset All (guard
   accidental resets). Navigation keeps provisional choices, including eventual
   chamber entry; deep pages have no Seal. Pending Changes = net difference
   from month-start, not action history. Forecast recalculates without mutating
   baseline or RNG. Quit discards unsealed choices (warn when appropriate).
3. **Seal:** on Overview only; no mandatory confirmation or separate Review Month
   screen; optional confirmation can be added as a setting later. Disable
   reentry while committing. Freeze a validated snapshot of the plan and resolve
   exactly once per accepted commit. Normal shortages will be forecast
   consequences, not hard blockers; validation prevents malformed commands.
4. **Persist:** write a complete next-month generation to a new temporary file,
   flush/close, read back and validate, then promote into a previously unused
   generation filename. Never overwrite the previous committed file. Validate
   the promoted file before exposing month N+1, and retain at least one previous
   valid generation. Recovery ignores partial/invalid/temp files, chooses the
   newest valid compatible generation for the same run deterministically, and
   reports storage errors explicitly. An uncertain commit is reconciled against
   storage before allowing another Seal; never reroll a saved outcome.
5. **Observe:** show outcome summary and next month's committed state only after
   save validation. Next-month plan starts from resulting baseline; do not
   zero workforce values just because the test prototype did. Actual allocation
   carryover, production and content rules are defined in P3. Cold reopen starts
   from the latest validated generation. Undo cannot rewind committed turns.

## 4 | Acceptance gate

| Scenario | Required result |
| --- | --- |
| New run / next month | Single baseline; exactly one month advanced, next-state saved with random state. |
| Edit / navigate / reset | Original baseline unchanged; edits survive navigation, undo and resets restore correct values. |
| Multiple forecasts | Same known projection, RNG unchanged; net pending list removes reverted edits. |
| Double tap / repeated Seal | One logical committed month, no duplicate resolution or extra RNG consumption. |
| Close unsealed / cold-reopen | Discard provisional plan, restore baseline; no change to RNG. |
| Fault midway in save / full storage / corrupt latest | Reopen old valid or fully validated next generation, never a partial one; visible error and safe retry, no silent reset. |
| Identical seed, plan across platforms | Golden replay and RNG vectors match; restore and continue matches uninterrupted run. |
| Physical phone and PC | Both native builds start, edit, seal, advance, close/reopen; signed Android update preserves this packet's saves within supported schema. |
| Content isolation | APK excludes Windows-only assets; no invented production, morale or workforce rules. |

Test interruptions at each write stage and process restart. A failed storage
operation must not present the new month as committed. A generation recovered
after a restart is never mutable/replayed. Explicitly document that process-kill
recovery and power-loss guarantees are different; Godot FileAccess.flush is not
a guaranteed durable disk sync, and overwrite-rename on Windows is unsafe.
Review power-loss durability separately before production reliance.

## 5 | Build sequence (after approval)

A. Create production project and core contracts, deterministic fixtures and tests.
B. Implement save-generation validation/recovery and fault injection tests.
C. Implement minimum shared controller and two small conventional views.
D. Export Windows and Android, independently review test results and get owner
phone feedback. No P2 work until P1 gate is passed and owner reviews next packet.
Use Claude Pro subscription through the established OpenCode route when available,
then GPT subscription if exhausted; no paid API or overflow.

**Review decision:** Approve this packet's scope and transaction behavior, or
adjust it before implementation. This does not approve any numerical game mechanics.
