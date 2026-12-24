# TownGame development fixtures: P1, P2 and P3

P1 is the accepted monthly transaction and save/recovery foundation. P2 is the accepted
resources and households fixture using provisional quantities, not a fully balanced
economy. P1 remains runnable for regression. [Approved P1 scope](../docs/P1_MONTHLY_TRANSACTION.md);
[approved P2 scope](../docs/P2_RESOURCES_HOUSEHOLDS.md).

## P3 core and provisional game UI

Workforce, staffed production, aggregate population, housing capacity and
bounded migration on the shared transaction framework: `RunTransaction` with
`P3RunKind`, `GenerationStore` with `P3GenerationCodec`; `P3MonthController`
(app/p3_month_controller.gd) is the entry point. Rules, timing and exact
thresholds are documented in domain/p3_rules.gd; every fixture input is a
provisional knob, not balance. P3 saves use envelope_version "3" / run_kind
"p3_workforce" in user://towngame/p3_active_run; the controller refuses the P1
and P2 directories before any access; P1/P2 files in a P3 directory (and P3
files in theirs) fail closed; no migration. The P3 landscape scene is now the default; P1 and P2 scenes remain runnable. `P3MonthController.get_overview()` is the compact UI data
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
printed the P2 digest in the P2 build (no save access); the current CLI runs P3.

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

## Export

The committed preset targets Windows x86_64 and Android ARM64. Set local Godot
editor Android SDK/JDK and debug signing configuration; do not commit signing key
or passwords. build/ and .godot/ are ignored. To export using the editor or CLI,
create build/windows and build/android then use the Windows Desktop and Android
presets. The current Android preset is v0.3.1-p3 (code 9).
