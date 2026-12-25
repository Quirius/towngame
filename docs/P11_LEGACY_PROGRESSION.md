# P11 - Legacy progression and unified Challenges

Owner approved 2026-12-25 at 16:20 CET. This is the minimum M2 full-run loop, not final balance or the full Legacy constellation. The [accepted design revision](TOWNGAME_DESIGN.md#accepted-revision---legacy-points-and-talents-p11) owns the rules.

## Rewards and talents

Only an actual P11 Normal overthrow earns a persistent reward: floor(final surviving score / 100) LP, once per run ID, zero included. The terminal month does not score. Abandonment requires explicit confirmation and earns nothing; simply leaving or closing the screen preserves the run. The real profile starts at 0. P10 records and all archived runs are excluded. The isolated Legacy challenge has its own profile, run slot and records; all other practice challenges earn no LP.

| Talent | Benefit per rank |
| --- | --- |
| Bountiful fields | +1% Food produced by workers |
| Woodcraft | +1% Wood produced by workers |
| Masonry | +1% Stone produced by workers |
| Preparedness | +5 Food at the start of each later settlement |

Each has five permanent ranks, costing 5, 10, 20, 40 and 80 LP successively. Between-run purchase only; no refunds, respecs or loadout. Snapshot ranks into a new run, and never modify a live run. Production bonuses use base job output after the season/crisis effects and exact integer carry per resource: numerator = base * rank * 100 + previous carry; whole bonus = floor(numerator / 10000), new carry = numerator mod 10000. No production means no whole bonus; retain carry. Background flows and household consumption are not scaled. Forecast does not commit carry, Seal does. Preparedness applies once at opening and not when reloading.

## Persistence and navigation

Versioned P11 slot and profile data live under `user://towngame/p11`; normal and challenge each use independent records/profile stores. Actual terminal Seal persists first, record append next, then award claim keyed by the stable run ID. Missing finalization is retried on reopen; no duplicates and no purchase/new run before finalization is complete. Profile awards and permanent ranks/purchases are checked against saved records. Earlier saves are not migrated or deleted.

Home provides Normal, Legacy, Challenges and Archive. The single Challenges menu directly opens Legacy, Score, Governance, Compound crisis, Political crisis, Hard winter, Heating shortage and Construction, using existing earlier scenario slots. Archive provides earlier Normal settlements separately. The P11 route entry is consumed once and Back returns directly to the originating flat menu. Debug remains integrated in the single landscape Android APK.

## Phone acceptance procedure

1. Open Challenges > Legacy challenge. Seal its prepared plan without changes; the preexisting simulated history and next actual political overthrow produce final surviving score 4,066 and a practice award of 40 LP after 58 survived months.
2. Close and reopen the same challenge; check the award and balance did not increase again. Open Legacy talents, buy Preparedness rank 1 for 5 LP, confirm and start the next settlement. Opening Food is 65 (normal opening plus 5), balance 35 LP, and the rank persists.
3. Return to Challenges, open an earlier scenario and Back directly. Home > Legacy must still show 0 LP in the real profile. Restart challenge resets only practice.
4. Open Debug > Run legacy replay; expect MATCH (b5e85ffa). Test scroll and landscape UI.

## Verification

Run `scripts/verify_p11.ps1` in the staging copy, then in the actual checkout. It tests prior suites and replay pins, P11 rules, persistence, UI, separate cold reopen, and the independent Python/Godot reference. Native layouts, signed Windows/ARM64 exports and physical Android acceptance are separate gates. Staging verification on 2026-12-25: 36 suites, 48396 checks, 668 separate cold-process checks = **49064 automated checks**, zero failures. All seven replay pins, P11 MATCH b5e85ffa; independent Python/Godot Legacy reference 3845cc0aa8feffbee1c0a4226137de75f962d9d515866c0858e4cd99c11407fb (72 lines). Native GPU 774 render/route checks passed across 1280x590,1600x900,2772x1280, every earlier challenge directly opens and returns, screenshots inspected. Windows export startup/reopen and seven replay pins passed. Signed single ARM64 APK v0.11.0 code23, package com.towngame.game, landscape, established signer, SHA-256 AFF65A9B8D082C08182D5C3373D2AEA77B47AC8D4B0E3183D4954C91DAF57BDF, 28388527 bytes; no requested permissions. Previous save hashes unchanged. Debug included. Owner accepted P11 on Windows on 2026-12-25 at 18:51 CET, reporting the challenge completed and Debug MATCH. The signed Android build was verified locally; P11 physical Android testing was not reported. M2 complete. Independent verification of the actual Cukipuki checkout repeated all 49,064 automated checks successfully, including all seven replay pins and independent references.

Deferred: achievements, Ambitions, difficulty selection, keystones, deep constellation, art and balancing.