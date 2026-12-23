# TownGame P1 development fixture

P1 is the approved monthly transaction and save/recovery foundation. This is not
a playable economy: Sample A/B/C, the wide counter and roll total are synthetic
test data, not game mechanics. No P2 implementation is authorized yet.
[Approved P1 scope](../docs/P1_MONTHLY_TRANSACTION.md).

## Run and verify

Use Godot 4.8 stable (typed GDScript, GL Compatibility). Open project.godot or run
from this directory. The Android development package is com.towngame.game
(ARM64, portrait); the debug build adds a read-only replay self-check in Overview.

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
Normal saves are app-private user://towngame/active_run. One active run, one
writer, no manual save/no rewind; never overwrite existing final generations.
Process-crash recovery tested; power-loss durability is not guaranteed. Unsealed
plan changes disappear on quit; the latest validated generation is loaded.

## Verification (2026-12-22)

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
  replay diagnostic MATCH (178d7ed9) at 00:50 UTC. This closes the physical
  phone gate; separate review of P2 is required before implementation.
- Not claimed: power-loss durability, concurrency, migration/backups or complete
  physical accessibility/performance.

## Export

The committed preset targets Windows x86_64 and Android ARM64. Set local Godot
editor Android SDK/JDK and debug signing configuration; do not commit signing key
or passwords. build/ and .godot/ are ignored. To export using the editor or CLI,
create build/windows and build/android then use the Windows Desktop and Android
presets. The current Android preset is v0.1.2-p1 (code 3).
