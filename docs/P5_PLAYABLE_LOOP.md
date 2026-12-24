# P5 playable loop and feedback

**Owner-approved M1 scope, 2026-12-24.** P5 adds a selectable endless sandbox and two fixed challenges to the [P4 project rules](P4_PROJECTS_AP.md) and [P3 workforce model](P3_WORKFORCE_PRODUCTION.md). The [roadmap](DEVELOPMENT_ROADMAP.md) places survival and progression in M2. P5 introduces no scoring, defeat screen, seasons, crises, politics, new resource rules or 3D presentation. Values remain provisional. Since [P6](P6_SEASONAL_SURVIVAL.md), the default entry is the seasonal selector. This P5 scene and its saves open unchanged from **Earlier settlements**.

## What to play

Start at the settlement selector. Each choice resumes its own last save or creates its fixed opening on first use. People and Projects share the existing workforce. Economy shows the resource flows. Only Overview can Seal. Leaving with unsealed edits asks before discarding them. Restart names the selected settlement and requires confirmation. There is no global reset.

| Settlement | Opening | Objective and verified player path |
| --- | --- | --- |
| Normal | Month 1, 40 residents, 24 adults, 10 homes, Food 60, Wood 30, Stone 24, Coin 40. Food/Wood/Stone jobs 8/4/2. No projects. | Endless. Seal unchanged for Food 64, Wood 30, Stone 24, Coin 43. Alternatively plan a four-worker Farm on Projects and Seal for 4/8 progress. |
| Heating shortage | Month 2, no wood stock or wood jobs. Farm #1 has four workers and 0/8 work. | Finish **that Farm** and meet food and heating needs for three consecutive sealed months. Unchanged, all four units of heating wood are missing and Farm work stalls. Seal once to experience the shortage, set Wood to 8 on People, then Seal three times. The Farm finishes on the second supplied month. |
| Construction | Month 3, no wood stock. Jobs 8/2/5. Farm #1 has four workers and Quarry #2 has five, both at zero progress. All 24 adults are assigned. | Finish **both original projects** with needs met throughout. The four wood produced initially go to heating. Both projects stall. Seal unchanged once, then set Stone to 0 and Wood to 7 on People. Seal twice for 4/8 and 5/10, then 8/8 and 10/10. Both finish and release nine workers. |

The two challenge starts represent earlier commissions in months 1 and 2 as applicable. They are fresh fixtures with no invented sealed reports. Other values come from the P4 start. Other strategies are possible. There is no deadline or scripted intervention. Players can reassign, pause or prioritize work using the existing rules.

Heating counts consecutive supplied months up to three. A shortage resets the count. Pausing the Farm for three supplied months does not win. The player must still complete it while maintaining the streak. Construction uses the existing resolved hardship flag. A hard month makes the objective impossible. Cancelling an original target in either challenge also makes success impossible. Planned cancellations remain reversible until Seal. The Overview explains the consequence before Seal and offers a restart afterward. Ended attempts are read-only, with an achievement on success, the actual last report and access to Scenarios and Restart. There is no scored loss.

## UI and saves

The [player scene](../game/ui/p5_main.tscn) extends the P4 landscape interface with an earthy selector, scenario goal, committed progress, quantified warnings and a non-blocking last sealed month card. That card reads the saved outcome, including stock deltas, household supply, people, homes, labor, reallocations and construction. A separate heading identifies the upcoming forecast. Debug retains the in-memory P4 rules diagnostic. P1 through P4 scenes remain directly runnable.

- [P5MonthController](../game/app/p5_month_controller.gd) uses the P4 plan and forecast, the P4 resolver, the shared transaction and GenerationStore. No changes to economic rules, AP, labor, priority, costs, migration, household protection or Normal balance.
- Each slot has a directory under `user://towngame/p5/` named `normal`, `heating` or `construction`. Prior player directories are excluded. There is no migration or separate objective file. Keep app data, package identity and signing identity for update testing.
- The [version 5 codec](../game/persistence/p5_generation_codec.gd) checks canonical keys, decimal integers, checksum, scenario, identity, fixture, target IDs and the objective transition. It uses P4 decoding and outcome recomputation for resolved months. The original targets are `project_000001` (Farm) and, for Construction, `project_000002` (Quarry). Only their resolved project events count. Building totals cannot award success.
- A single immutable generation holds the town, last outcome and objective before and after the Seal. A confirmed restart writes a fresh opening with no outcome at the next slot generation. Town month and slot token are independent. Old tokens cannot operate on a restarted attempt. No clock or mutable pointer chooses the latest save.
- Failed saves keep the committed town, report and objective unchanged. Retry writes the same candidate. Uncertain promotion requires reconciliation. As in P4, recovery uses the latest compatible validated generation and fails closed on unsupported or conflicting saves. One writer is assumed. Process recovery does not guarantee power-loss durability.

## Repeatable verification

From this checkout root in PowerShell with Godot 4.8 console and Python available, run the [verification script](../scripts/verify_p5.ps1).

```powershell
.\scripts\verify_p5.ps1
.\scripts\verify_p5.ps1 -Only test_p5_persistence,test_p5_ui_flow
```

The script defaults to the supplied Windows console executable. Use `-Godot` for another local 4.8 console path. Each invocation creates a new `game/build/verify-<GUID>` for process-local data, temp files and logs, verifies the Godot user directory before importing or playing, and restores the calling environment. It rejects missing suite summaries, nonzero exits and script errors. The full command also starts the configured scene headlessly, runs its CLI diagnostic and compares the reference replays. The focused command includes the two-process check.

### Staging evidence

Godot `4.8.stable.official.6b1d9928d` headless import passed. The 18 suites cover 21,577 checks. Two additional cold processes cover 76 checks. All passed.

| Suites | Checks | Failures |
| --- | ---: | ---: |
| P1 RNG/state, plan/resolver, persistence, UI | 131 + 224 + 296 + 248 | 0 |
| P2 rules, persistence, UI, touch momentum | 324 + 267 + 347 + 62 | 0 |
| P3 rules, persistence, UI flow, touch | 471 + 316 + 1,301 + 418 | 0 |
| P4 rules, persistence, UI flow, touch | 496 + 337 + 8,269 + 1,737 | 0 |
| [P5 persistence and replay](../game/tests/test_p5_persistence.gd) | 478 | 0 |
| [P5 player UI](../game/tests/test_p5_ui_flow.gd) | 5,855 | 0 |
| [Separate create and reopen processes](../game/tests/p5_cold_reopen.gd) | 56 + 20 | 0 |

The UI suite loads the configured main scene and sends viewport touch, drag, paired emulated mouse and keyboard events. It checks Overview-only Seal, debug separation, shortage messages, actual stalled openings, both successful paths, hardship and cancellation, immutable terminal states, failure/retry/reconcile, isolated restart, cold reports and scroll momentum. Layout checks use 1280×590, 1600×900 and simulated 2772×1280 at 2.166 scale, with 48/20/60/24 logical safe insets on the medium and POCO layouts. The separate processes use the production relative save paths inside disposable data. They verify a genuine prior P4 run remains byte-identical and both completed challenges stay locked.

Each P5 replay compared all saved generations byte for byte between two independent runs with the same choices. Below are SHA-256 values for the last replay generation and, separately, the player report text that matched across processes. The cold process uses a different play sequence.

| Slot | Final replay generation | Reopened report |
| --- | --- | --- |
| Normal | `3a3b9eb7f86b0d8fee5983bc82ec1fc88db6993e7777635c824541aec7ee26ac` | `19b1a421e23a704b26fa02abcb395c4c0a3d79da81a64087f1a4e6f9e4b77a60` |
| Heating | `c7997f9eaf64fd2748c98443d0fdc1c111d385fd25e80fc4dfcc1dc7e5574547` | `9cf85a7665d045c9ff67aa7681717c6440ea370c86366d8248cf2a5bc6e987c6` |
| Construction | `f00d59318951063a66046b1ba74187bfd0b37d0181116b2962b40faa228afe86` | `c74582ade920bd29759ccb62d75b016a67abcac6065925e60b5dd7dd35f179e5` |

P2 and P3 Python reference digests matched their pins. P4 Python and Godot agreed on 100-month coverage, canonical state and `bba281d0d3e7cf67124e545bde8199a821d4a9d13e23c4fbaefda035455b559d`. The configured entry diagnostic returned `MATCH (bba281d0)`. The P4 replay has 75 stalled project months, 49 unmet-needs months and 23 completions. Its blocked-commission count is zero. The separate P4 rules and UI suites cover that case.

### Limits

The orchestrator independently compared the staging source against the archived baseline 98b062f, copied only the reviewed source changes to the checkout and reran all 21,653 automated checks, zero failures. Native RX 590 GPU rendering passed 300 independent checks, with 33 captures across 1280x590, 1600x900 and simulated POCO 2772x1280 with safe insets. Both challenge paths completed in the native render probe. The exported Windows executable launched twice and returned Debug replay MATCH (bba281d0); prior P1-P4 save hashes were unchanged. Signed ARM64 landscape Android APKs v0.5.0/code12 and v0.5.1/code13 are both 27,980,368 bytes, package com.towngame.game, no requested permissions, verified v2/v3 with established signer SHA-256 45d5f96061f00b8c3904ff656a132da293ab26060cfb63c4629e8108ebaa887b. Artifact SHA-256: v0.5.0 E38DA141038B562D673E8719D03A35AE6BCB3DD2D1DB4B52B7F946A9558AD204; v0.5.1 F52C9A8146E94BCC2CBE97328D262EF60F6EBD6A37BC30E2F5421F899B20C2CE. Physical Android, IME hardware and actual signed in-place phone update remain owner-side. On 2026-12-24 the owner confirmed everything worked, Debug MATCH after updating, and completion of both challenges. Overall physical Android acceptance is recorded; individual on-device checks were not independently observed. M1 complete; M2 requires separate scope approval. To test an update, leave Normal at 4/8 Farm progress, finish both challenges, install the same-package signed update without clearing app data, then reopen each slot and compare its report and controls. Restart only one challenge and verify the other two remain intact.
