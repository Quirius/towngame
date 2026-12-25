# P9 — Governing policies

Owner approved 2026-12-25 02:10 CET. M2 fourth packet, built in an isolated staging checkout from baseline 56e36bf. It gives [Decision 013](TOWNGAME_DESIGN.md#decision-013--policies-laws--ongoing-management) a first provisional form: routine policies, policy history and transition shock. All values are provisional and not validated full-run balance. Laws, reforms, decrees, other policy families, scoring and Legacy are not included.

## Scope
- A **Governance** tab with three free, discrete policy families: taxation (Very low, Low, Normal, High, Very high), rationing (Full, Cautious, Strict) and immigration (Closed, Controlled, Welcoming). Defaults are Normal, Full and Controlled.
- A stance planned for a month applies to that month's resolution and is committed only by its Seal. Plan edits and reverts are free, idempotent and lock nothing before the Seal. Illegal edits are rejected as a whole, so a mixed command with one locked family changes nothing. Several families may change in the same month. Planned stances are plan state: they are never saved, and reopening discards them like any unsealed plan.
- Each family has its own saved eligibility month. Sealing a change in month *m* makes the next change possible from *m* + 3, so a change in March can next change in June. Planning back to the stance in force is always allowed. The Governance tab shows the stance in force, the planned stance, and the exact next eligible date, or that a change is possible this month.
- The forecast is exact for the plan's policies, as for its weather and crises. Only the political roll and the next month's crisis generation are unforecast, and neither is drawn before the Seal. Nothing is rerolled.
- P9 is a thin layer on P8. The shared P4 simulation accepts one more exact modifier set (`P4Rules.POLICY_MODIFIER_KEYS`). Without it, every code path is the P8 one, and neutral values reproduce the P8 month exactly. The P8 crisis, calendar, event-stream and political-stream logic is reused unchanged.

## Rules (exact integer arithmetic)
**Taxation.** Coin background = fixture flow + `TAX_COIN[stance]` − `TAX_COIN[Normal]`, with `TAX_COIN` = 1/2/3/5/7. The fixtures' flow is 3, so the stances bring exactly 1, 2, 3, 5 or 7 Coin a month and Normal is unchanged. The offset is documented so that a fixture with another rate keeps Normal exact. Higher tax moves household means into the Coin abstraction, so households need more from the stockpile. The household top-up need is scaled by `TOPUP_PCT` = 80/90/100/110/120 % before the single ceiling:
- food need = ⌈people × need.food × topup / 10000⌉
- heating need = ⌈people × need.heating × season heating % × topup / 1000000⌉

At 100 % both are the P8 values exactly. Incomes and job output are never scaled. There is no other Coin and nothing is counted twice. Season and crisis effects are unchanged.

**Rationing.** The stockpile provides at most cap = ⌊food need × `RATION_PCT` / 100⌋ food, with `RATION_PCT` = 100/75/50. The need stays the true requirement, so unmet = need − supplied counts in hardship, migration and politics. Households keep their place in the allocation order, and withheld food stays in the store, so food is conserved. Wood and heating are never rationed. Rationing spends no AP, never acts as an implicit override and adds no direct Unrest. The shortfall is reported in three parts that always sum to unmet:
- withheld = need − cap
- override = food diverted by a deliberate project override, computed against the cap
- store shortfall = cap − supplied − override

**Immigration.** The monthly immigration limit is ⌊fixture limit × `IMMIGRATION_PCT` / 100⌋ with `IMMIGRATION_PCT` = 0/100/200, which gives 0/3/6 with the fixture. Newcomers still arrive only after a fully met month and only into spare homes. Emigration is unchanged, and immigration has no expectation or shock.

**Expectations and shock** (taxation and rationing, each separate). Each family has a severity index (taxation 0–4 with Normal 2; rationing 0–2 with Full 0) and saves an expectation *e* in 1/12-step units (Normal 24, Full 0 by default) and a shock *k*. At the Seal of a month, with the stance in force *b* and the planned stance *p*:
- shock *s* = min(24, *k* + 6 × (sev *p* − sev *b*)) when the stance gets worse; max(0, *k* − 6 × (sev *b* − sev *p*)) when it improves; otherwise *k*
- gap = max(0, 12 × sev *p* − *e*)
- grievance = ⌊gap / 3⌋ + *s*
- *e*′ = *e* moved one unit toward 12 × sev *p*, so one step adapts in 12 months
- *k*′ = max(0, *s* − 2)

The month's grievance is the taxation grievance plus the rationing grievance (bounded at 72). It only raises the P7 pressure target: target = min(100, hardship target + grievance). Unrest still moves toward the target by at most +10/−6, the overthrow risk is exactly 0 below Unrest 80, and each Seal makes exactly one political roll and nine event draws, including safe months. Legitimacy is never touched directly; its P7 rules see the actual (possibly withheld) shortages. A lighter stance than people expect gives no grievance and no bonus. Restoring what people expect removes the shock step by step, so no shock lingers. Previewing draws and changes nothing. The UI keeps the current burden, the expectation gap, the shock and the actual hardship apart.

## Persistence
Each slot has atomic version 9 envelopes (`p9_policies`) in `user://towngame/p9/<normal|governance>`. Each envelope holds the P8 content plus the policies in force, the eligibility, the policy memory and the policy record of the last sealed month. Decoding recomputes:
- the policy record, from its own state before the Seal; the planned change must have been allowed
- the month, through the full P4 decoder with the climate, crises and policy modifiers
- the political record, with the grievance, from a political stream advanced one roll per earlier Seal
- the crisis transition, exactly as in P8
- the open month's policies, eligibility, memory and objective

The first sealed month must start from the fixed opening. Tampered, rerolled or relabelled files fail; other versions are unsupported and are never migrated, read as P9 or replaced. The P1–P4 directories and the P5, P6, P7 and P8 roots are refused before any storage access. Player saves of earlier packets are not touched.

## Settlements
- **Normal**: the P8 Normal opening (March 1250, the same town, calendar, values and both streams) with the default policies. Without a policy change it is the P8 Normal settlement month for month (tested over 36 months). It is endless until an actual overthrow.
- **Governance** (fixed challenge): June 1252 (world pressure 27). The town has 40 people (20 adults, 12 children, 8 elders) in 12 homes (8 spare places). Two adults work food and four work stone. Stores are Food 1, Coin 15, Stone 0 and Wood 0. Unrest is 85 and Legitimacy 30. The previous lord imposed Very high taxes, Strict rations and Closed immigration the month before, so people still expect Normal and Full (expectations 24 and 0) and both shocks are fresh (12 each). Every family may change at once. Summer and autumn 1252 are precommitted normal months (food work 125 %, no heating until September). Scenario rule: no new crisis begins, but the nine event draws are still made.
- **Objective**: seal 3 months in a row that are safe (Unrest below 80), fully supplied (food, heating, homes) and without a crisis, and close the completing month with at least 24 Coin. The safe-month count is capped at 3 and stays there while the treasury is short. Withheld rations count as a shortage. An actual overthrow always takes precedence over completion. No stance is hard-coded: any plan that meets the conditions wins.

## Fixture routes (independent reference and tests)
- **Unchanged.** June needs 15 food under Very high taxes. Strict rations allow 7, and only 6 are in store (withheld 8, store shortfall 1), so food is 60 % unmet and the hardship target is 60. Grievance is 20 for taxes (gap 24 → 8, shock 12) plus 20 for food support, so the target is 100. Unrest goes 85 → 95 with Legitimacy 30, a risk of 7.75 %; the fixed roll 1783 survives. July has hardship target 77 (amplified 115 %) and grievance 17 + 17 (capped target 100). Unrest reaches 100 with Legitimacy 27, a risk of 39.88 %; roll 3097 overthrows. The attempt ends at the opening of August 1252.
- **Prepared (winning).** In June set Normal taxes and Full rations (both shocks removed, no grievance) and five on food (output 12, need 12). Seal three times: Unrest 79, 73, 67; Legitimacy 31, 32, 33; Coin 18, 21, 24. The challenge completes at the opening of September 1252.
- **Alternative (winning).** High taxes, Full rations and six on food (need 14, output 15). Grievance is 10, 7, 5, Unrest 79, 73, 67, Coin 20, 25, 30, and the challenge completes after three Seals.
- **Stalled.** Very low taxes, Full rations and four on food (need 10, output 10). There are three safe, fully supplied months (Unrest 79, 73, 67), but Coin is only 16, 17, 18, so the challenge stays active. The taxes stay locked until September, when they can change again.

## UI
- The Governance tab is in the rail between Economy and Scenarios. It holds a summary card with the intro, the pressure target split ("Pressure target T = hardship H + taxes G + food support F"), the planned-versus-in-force comparison (Unrest, Coin, withheld food) and **Revert policies**. Each family has a card with its status and next change, its stance buttons (the planned one selected; stances locked by the cooldown disabled), the exact effects of the planned stance in this month's forecast and, for taxes and food support, the grievance line: steps heavier than people are used to, shock and how it fades.
- Overview gets a compact policy card after the political card, and the political card's reasons show the grievance apart from the hardship. The Last month popup adds a **Policies** card after Politics. It lists the sealed stances (with the ones they replaced), Coin, the food cap and its three shortfalls, immigration, both grievances, the target split and the next possible changes, and its pressure reasons use the same split.
- Touch targets are the existing 58 px buttons; the seven-entry rail uses 52 px buttons, at least 46 px when short. Layout is checked at 1280×590, 1600×900 and 2772×1280 (scale 2.166) and with safe insets. Debug stays separate. It adds a P9 policy replay and the policies, eligibility, memory and modifiers to Save status, and keeps all four earlier diagnostic pins.
- Archive chain: P9 → P8 (**Crisis archive**) → P7 → P6 → P5. Back to current settlements and Android Back return one level each way; Back on the P9 selector asks to close.

## Verification
Run `pwsh -File scripts/verify_p9.ps1` from the checkout, or for example `-Only test_p9_rules,test_p9_persistence,test_p9_ui_flow`. The runner:
- runs in disposable user data
- runs every P1–P8 suite plus `test_p9_rules`, `test_p9_persistence` and `test_p9_ui_flow`
- runs separate create/reopen processes for P5–P9 (`tests/p9_cold_reopen.gd`)
- runs the entry-point diagnostics; P4 `bba281d0`, P6 `8c603b11`, P7 `6dc7f959` and P8 `dab0a490` must MATCH
- runs the P2/P3/P4 Python replays and the P7, P8 and P9 Python/Godot references (`tests/run_p9_reference.gd` against `tests/reference/p9_policies_reference.py`: need and ration tables, tax Coin, immigration limits, a 40-month expectation/shock schedule and the four Governance routes)

The P9 replay runs three Governance routes and up to 96 Normal months with a fixed policy schedule twice. The verified combined replay contains 67 resolved months and is pinned to 94650074cb3d1893968c6702188cbb03eb276ff6398c9772742837b985c728f0 (MATCH 94650074).

Intentional changes to earlier checks: the default-entry assertions in the P2–P8 UI suites now expect `p9_main.tscn`. `test_p8_ui_flow` and `p8_cold_reopen` load `p8_main.tscn` directly. Two P8 selector checks now expect the crisis archive's Back to current settlements instead of a close request. Each is replaced one for one, so the P8 check count is unchanged.

## Local verification
Staging verification on 2026-12-25: 30 suites, 44,218 checks and ten separate cold processes, 489 checks = **44,707 automated checks**, zero failures. All four prior pins and P9 MATCH 94650074. Independent Python/Godot policy reference match 5dbe80b7e4c2aba5d2dda7200c0d99a0fbe2872599dc0c1bd8a6adaf7d2d3283. The tamper test now changes the value, and the UI checks recognize whole-word roll rather than Controlled. All 711 independent native render/route checks passed across 1280x590, 1600x900 and 2772x1280; the selected Controlled button was widened and visually inspected. Windows export startup/reopen and five replay pins passed. Signed single ARM64 APK v0.9.0 code21, package com.towngame.game, landscape, established signer, SHA-256 C5B4F10DF14FB97323F17D0B9F80BB0AFAE258CFC92E4C18068B2C43415DFE43, 28216349 bytes. Prior save hashes unchanged. Debug included; no second APK needed. Independent verification in the actual Cukipuki checkout repeated all 44,707 automated checks successfully. On 2026-12-25 at 12:33 CET the owner confirmed completing the Governance challenge and replay MATCH on the physical phone. Overall acceptance is recorded; individual on-device checks were not independently observed. P9 complete.
