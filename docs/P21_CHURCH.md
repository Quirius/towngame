# P21 Church and Institutional Credibility

First M4 packet. Owner approved scope 2026-12-31 23:35 CET; the owner then corrected Open Control (see [Open Control correction](#open-control-correction-supersedes-the-earlier-policy)). Implements a slice of [System 18](TOWNGAME_DESIGN.md#system-18--religion-social-institutions--cultural-life) and its [accepted 18A–18E consolidation](TOWNGAME_DESIGN.md#accepted-system-18a18e-consolidation), reconciled with the [P17 milestone cards](P17_MILESTONE_CARDS.md) and [P18 specialization](P18_SPECIALIZATION.md). It extends [P20](P20_DIFFICULTY.md), which stays playable in the Archive.

**Status (2027-01-02):** Owner accepted Holy Patronage and both restored Debug replay matches in v0.21.1. Full staged regression (93,807 checks), signed packages, all 17 packaged pins, and installed checkout focused UI and cold-reopen tests passed. P21.1 is the accepted playable baseline.

## Approved scope (as specified)

- Religion is implicit in every settlement. No Faith or Piety value, no pilgrimage, no Religious Center specialization, no covert control, festivals, schooling, banking, new goods, jobs, projects, research, action points or visuals.
- The Church is an **optional mid-game founding card** that can be offered from population 80. It is never guaranteed and there is no start selector. Claiming it at once grants one institution, independent by default.
- Only after the founding can three more cards be offered:
  - Almshouse (charity),
  - Chapter house (credibility),
  - the rare, Exceptional-tier **Open Control** card.
- Each card is claimed at most once. Open Control needs an existing independent Church. Its rarity comes only from tier gates and weights: no guaranteed tier-up, no special slot and no forced draw in scored runs, so many runs never meet it.
- Every reward is free and immediate through the existing milestone system.
  - The Church cards never dilute an economic primary, never form a religious primary and never trigger a specialization guarantee.
  - Existing guarantees and rarity rules are preserved.
  - No reward is invented for a missed offer, and nothing is gated by difficulty.
- An independent Church's support can be positive, neutral or negative. It follows household hardship, taxation and the Lord's conduct.
- Credibility is persistent and bounded, and separate from support (the institution is not a spendable currency).
- Support acts on the existing Legitimacy in proportion to credibility.
  - Open control gives more predictable alignment.
  - But the controlled Church shares the Lord's failures and loses credibility, so neither status dominates.
  - There is no passive Legitimacy farm and no free negation of shortages.
- The Church has a separate, nonnegative, persisted coin treasury.
  - Its income is an automatic modest household tithe from an explicit abstract private economy. It never credits the Lord or creates goods.
  - The Lord may set a voluntary monthly subsidy from actually affordable coin.
  - The Church spends its own funds on bounded political relief in hardship.
  - The Lord can never withdraw the Church's funds, even under open control.
  - The ledger is exact: tithes + subsidy − charity = ending treasury.
- The Church acts before the single committed overthrow roll, after the existing hardship, policy, debt and Hard projection.
  - Hard ×1.5 score, base and effective pressure, the safe band (risk 0 below Unrest 80), the 50 % cap, one roll a month and the forecast/Seal match are all kept.
- A run without a Church is P20's. P21 has its own:
  - Normal profile, records and save formats;
  - practice slot (Stage B);
  - entry pin (a future 17th; the 16 existing pins stay).

  P20 and older files are never read, written or migrated.

## Open Control correction (supersedes the earlier policy)

Owner correction, after the approval: *"make open control a new card along the way after the church is built and make it irreversible. And it should be a rare card that not every playthrough might meet with, or could be hard to get."*

This **supersedes** the earlier reversible control policy, its six-month cooldown and any restoration. Implemented exactly:

- Open Control is a card (`open_control`), not a policy. There is no policy button and no switch.
- **No cooldown exists anywhere**: no timer, counter, objective or field for one.
- It is irreversible.
  - No card, commit or month returns a controlled Church to independence.
  - Open Control is never offered or claimable twice.
  - The status is re-derived from the canonical card history on every load.
- It is rare (Exceptional tier, weight 2) and may never appear in a run.

## Rules (exact, provisional)

Homes: Church rules `game/domain/p21_church.gd` (`p21_church_v1`); cards `game/domain/p21_cards.gd` (`p21_cards_v1`).

### Cards

| Card | Tier | Gate | Weight | Requires | Immediate effect |
|---|---|---|---|---|---|
| Parish church (`church`) | Common | 80 residents | 8 | no Church yet | independent Church, credibility 50, treasury 0 |
| Almshouse (`almshouse`) | Advanced | 60 (tier gate) | 6 | a founded Church | charity 40 % instead of 25 %, Unrest relief cap 3 instead of 2 |
| Chapter house (`chapter_house`) | Advanced | 60 (tier gate) | 6 | a founded Church | credibility +5 now (up to the ceiling), ceiling +10 |
| Open control of the Church (`open_control`) | Exceptional | 120 (tier gate) | 2 | an independent Church | controlled (irreversible), credibility −20, then −2 Legitimacy at each of the next 2 Seals |

- **Type and affinity.** Each card is type `institution` and affinity **civic**.
  - Chosen rather than preparedness, because civic is never region- or pick-weighted. A civic claim therefore cannot raise or dilute an economic primary, a P18 pick bonus or a Primary Specialization.
  - A civic claim adds one civic point.
  - Like every claim, it consumes a specialization promise that was in the hand (P18 rule: the guarantee is consumed whether or not its card was chosen). It never creates one.
- **Draw.** Church cards are never basic: slot 1, the anti-starvation guarantee, is P18's. They join only the slot 2–3 weighted pool of their tier, while eligible. The P18 stream and seeds are kept (stream 18018; seed = run × 10⁶ + offer × 10 + hand).
- **Parity.** With no Church card eligible — below 80 residents, or with every Church card claimed or blocked — every pool, weight and random call is P18's, so every hand is P18's.
  - Where a Church card is eligible, the pool total changes. Its hands may then differ even when no Church card is drawn: these are legitimate new draws.
  - Slot 1 is always identical.
- **Ledger.** The card block keeps the P18 shape and the P18 ledger. Church claims are counted from the history itself (`claims_of`), never stored separately.
- **Ambitions.** The P19 Ambition rules read the history without the Church entries (`p18_history`). The derived progress is identical, because a civic claim never changes a specialization tier.

### Tithe (abstract private economy)

From the month's own record (`tax.working`, `tax.resting`, `tax.income` = the Lord's tax actually collected) and the political month's hardship:

```
means       = floor((working × 80 + resting × 20) / 100)
subsistence = floor(means × 40 / 100)                         basic needs first
residual    = max(0, means − subsistence − Lord's tax)          existing tax burden
factor_bp   = max(0, 10000 − 4 × hardship_bp)                   0 from 25 % unmet
tithe       = min(40, floor(floor(residual × 25 / 100) × factor_bp / 10000), 999 − opening)
hardship_bp = max(food_bp, heating_bp, housing_bp) of the political month
```

- The households pay the tithe from their residual means. It is recorded (means, subsistence, tax, residual, factor, tithe), never charged to the Lord, never taken from stock and never created as a good.
- Idle adults contribute a quarter of a working adult's means. A heavier tax leaves less to tithe.
- No private wealth is persisted: the abstract means exist only for the month's ledger. This is the documented provisional model (Stage C).

### Subsidy (voluntary, the Lord's)

- **Setting it.** A standing amount of 0–20 Coin a month is set by its own commit (`set_subsidy`). It is refused when:
  - there is no Church;
  - the amount is out of range or unchanged;
  - a nonzero amount exceeds the Lord's current coin;
  - the founding decisions are pending or the run has ended;
  - the request is stale.
- **Paying it.** At each Seal it is paid **in full** only if the Lord's closing treasury of the month covers it and the Church treasury has room. Otherwise nothing is paid (`unaffordable` or `full`). There is no partial payment, debt or lending.
- **Timing.** It is debited after the whole month, so the opening stock, housing and material priorities, the import order and the crisis transition never see it. It can never put the treasury below 0.
- **Effect.** It never enters support: independent support cannot be bought. It only funds the Church's charity.

### Charity and politics

The Church acts on the political month after P15's projection and P20's Hard extras, before the one roll. Hard's own consequences are untouched.

- **Relief**, only in a hardship month (food, heating or housing short). `rise` and `loss` are the month's own (after Hard):
  ```
  wanted Unrest relief     = min(cap, round half up(rise × pct / 100))     pct 25, cap 2 (Almshouse 40, cap 3)
  wanted Legitimacy relief = min(1,   round half up(loss × pct / 100))
  ```
  Each point costs 4 Coin of the Church's own funds (opening + tithe + subsidy). Unrest is relieved first. Relief never undoes more than the month's change, and never touches food, wood, needs, migration, production, housing, score coverage or resource accounting.
- **Support.**
  - Independent: +1 fully supplied with nothing diverted; −1 hardship; −1 more if the hardship recurs; tax very low/low +1, high −1, very high −2; −2 diversion; −1 debt. Clamped to −3..3.
  - Controlled: +2, or 0 in a month of the Lord's failure (hardship, diversion, debt, a high or very high tax). It never opposes the Lord.
- **Support effect** on Legitimacy = sign × floor(|support| × credibility / 100). A positive effect never lifts Legitimacy above 60; a negative one never takes it below 0.
- **Transition** after Open Control: −2 Legitimacy at each of the next 2 Seals.
- **Safety.** The Church never raises Unrest, so the safe band and the P7 50 % cap hold. When anything changed, the risk is P7's `risk_bp` of the result. Without a Church the month is returned unchanged.

### Credibility (0–100, persistent)

- **Each Seal** moves it by at most ±2:
  - +1 in a fully supplied month;
  - +1 when relief was given;
  - −1 when wanted relief could not be paid in full;
  - −1 for a controlled Church in a month of the Lord's failure.
- **Ceiling**: independent 80, controlled 60, +10 with the Chapter house. It never rises above it; above it (only after Open Control) it erodes by 1 in a month without a negative step.

### Ledger and bounds

- opening + tithe + subsidy − charity = closing, from 0 to 999.
- Block treasury = Σ tithes + Σ subsidies − Σ charity.
- The Lord's coin = the last Chronicle closing − the subsidy the last Seal paid.
- Bounds: subsidy ≤ 20 a month, at most 1000 subsidy commits a run, tithe ≤ 40 a month, relief ≤ 3 Unrest + 1 Legitimacy a month.

### Why neither status dominates (test_p21_church, synthetic, credibility 70)

Over 24 identical months, the Church's own Legitimacy effect:

| Months | Independent | Controlled |
|---|---|---|
| Good government (low tax, supplied) | +24 | +20 (transition −4, lower credibility) |
| Failing government (recurring hardship, high tax) | −24 (opposition) | +20 |

Control insures against opposition in crises. It pays with a transition cost, lower credibility and a lower ceiling, and it gives up the stronger backing of good years. Control is rare and once only, so it cannot be farmed.

## Architecture (all new files)

- **State** (`p21_state.gd`): `P21State` extends `P20State` with the `church` block; format `towngame.p21_slot`, run id `p21-normal`.
  - Generation rule: `generation − started = sealed + card commits + ambition + difficulty + subsidy commits` (the town counts the same; plans frozen before any commit are stale).
  - `validate()` is P20's in the same order, with the P21 card replay, plus `_church_errors`:
    - status and institutions = the Church cards of the history;
    - founded and controlled months = those cards' months;
    - transition = max(0, 2 − months since Open Control);
    - credibility = the last Church month's, with only the open month's Church cards applied after it;
    - no Church month ⇔ founded in the open month with treasury 0;
    - the last Church month is the last sealed month and holds the status of that time;
    - the Lord's coin = the last closing − the subsidy paid.
- **Resolver** (`p21_month.gd`):
  - The economy, plans and forecast are P20Month's, unchanged (both levels).
  - `_seal` is P20Month's Hard copy step for step. It calls `P20Month._simulate`, which at Normal is P19's byte for byte (P20 test). There are three marked `P21:` differences: the Church month before the roll, the subsidy debit after the month, and P21Cards offers.
  - The P20 decisions are delegated (they validate the P21 slot polymorphically).
  - Card commits are P18's with P21Cards and the Church effect.
  - `set_subsidy`; `rebuild_unsealed` (a Church needs milestone 80, which no unsealed slot reaches).
- **Persistence**:
  - `p21_generation_codec.gd` (v21, kind `p21_church`): six generation kinds, adding `church_event`, each replayed byte for byte.
  - `p21_records_codec.gd` (v21): exactly P20 records.
  - `p21_profile_codec.gd` (v21, `p21-legacy-<profile>`): exactly the P20 fold.
  - P20 files are unsupported here, and P21 files for P20.
- **App**:
  - `p21_run_kind.gd`, `p21_store_codec.gd` (memo), `p21_transaction.gd` (`commit_church`: the Seal's write/retry/discard/reconcile path; the last Seal report is kept across the commit and read back on a cold open), `p21_record_book.gd`, `p21_profile.gd`.
  - `p21_month_controller.gd`: slot `normal` at `user://towngame/p21`, with the P1–P20 roots refused.
- **Old files**: none changed. The seams are calls to existing statics (`P20Month._simulate`, `_report`, `select_*`, `P18Cards._blocker_of`, `weight_of`, `guaranteed_card`, `P18Month._town_after`). The copied P18 draw and P20 Seal are guarded by paired tests, so drift cannot pass silently.
- **Trust boundary** (unchanged): files are checksummed and replayed, not signed.

## Controller API for Stage B

- `has_church()`, `church_blocker()`, `subsidy_blocker(amount)`.
- `get_church_view()`: status, label, founded, controlled, credibility, ceiling, treasury, `treasury_max`, subsidy, `subsidy_max`, almshouse, chapter_house, transition, totals, last month, irreversible, claims, `lord_coin`, token, blocker, and `forecast` (the open month's Church month under the current plan).
- `set_church_subsidy(token, amount)`, `get_church_errors()`, `get_church_outcome()`.
- `get_offer_view()` faces add `church`, `rare` and `irreversible`, and the view adds `church_status`. `get_cards_view()` adds `church_claims` and `church_gate`.
- `get_political_forecast()`, `get_political_breakdown()`, `get_last_political_breakdown()` and `get_committed_comparison()` add `church` (the report; `{}` without a Church). The Seal outcome adds `church`.

## Stage A files

- `game/domain/`: p21_church.gd, p21_cards.gd, p21_state.gd, p21_month.gd
- `game/persistence/`: p21_generation_codec.gd, p21_records_codec.gd, p21_profile_codec.gd
- `game/app/`: p21_run_kind.gd, p21_store_codec.gd, p21_transaction.gd, p21_record_book.gd, p21_profile.gd, p21_month_controller.gd
- `game/tests/`: test_p21_church.gd, test_p21_cards.gd, test_p21_rules.gd, test_p21_persistence.gd, test_p21_controller.gd, run_p21_reference.gd, reference/p21_church_reference.py
- `docs/P21_CHURCH.md` (this file).
- Not changed: every P1–P20 file, test, pin, script and scene, plus `project.godot`, `DESIGN_INDEX.md`, `status.md`, `DEVELOPMENT_ROADMAP.md` and `game/README.md` (left for packaging, as P20 did).

## Focused tests (written, not run)

| Suite | Covers |
|---|---|
| `test_p21_church` | card effects and refusals, irreversibility, hand-computed tithes, subsidy all-or-nothing, support never bought, charity bounds, the Legitimacy ceiling, transition, credibility, 400 synthetic months (ledger, bounds, safe band, P7 risk, valid saves), forgery, the no-dominance comparison |
| `test_p21_cards` | catalogue, eligibility, P18 parity of the copied draw (disabled, below 80, all claimed; rerolls), legitimate new draws, rarity over 3000 hands, ledger, block lifecycle, tampering |
| `test_p21_rules` | opening vs P20; paired P20 parity (Normal runs 1 and 5, Hard run 2) with the same cards: everything but the card block equal every month; a genuine Church run (the serial found by a card-level search, then played through the real resolver); forecast = Seal; one roll; Lord's treasury; subsidy commits; Open Control conditional on reaching it; tampering |
| `test_p21_persistence` | a genuine chain with the Church card, a subsidy commit and Church Seals: byte-for-byte round trips, store, tampering, P20/P21 isolation, memo, records and profile |
| `test_p21_controller` | refused roots and keys; fresh profile; Church run through the controller; subsidy commit and cold reopen; forecast = Seal; failed write discarded and retried; `user://towngame/p20` unchanged |

Commands (from the checkout root, on disposable data):

```
godot --headless --path game --script res://tests/test_p21_church.gd
godot --headless --path game --script res://tests/test_p21_cards.gd
godot --headless --path game --script res://tests/test_p21_rules.gd
godot --headless --path game --script res://tests/test_p21_persistence.gd
godot --headless --path game --script res://tests/test_p21_controller.gd
godot --headless --path game --script res://tests/run_p21_reference.gd
python -I game/tests/reference/p21_church_reference.py --quiet
```

The reference passes when both programs print the same 2,451 ordered lines (1,350 tithe-grid lines, 300 Church months, 800 seeded hands, one rarity line) and the same final digest; Stage C pins it. `verify_p20*.ps1` glob `tests/test_*.gd`, so the full P20 regression also picks up the P21 suites.

Lines to report:

- `test_p21_church: comparison …`
- `test_p21_cards: parity hands=…`, `… at 80 residents …`, `… rarity …`, `… genuine blocks found …`
- `test_p21_rules: parity run …`, `… card-level search …` (or "no Open Control …"), `… church run …`
- `test_p21_persistence: chain …`
- `test_p21_controller: church run …`

## Known blockers and open points

1. **Nothing has run.** Stage A was written without an engine; GDScript parse or type errors are possible. Hand-computed expectations in `test_p21_church` (tithes, relief, the no-dominance totals +24/+20/−24/+20) follow the formulas above and need confirmation. The new scripts have no `.uid` files yet; the first editor or headless import generates them.
2. **Open Control through the real resolver is conditional.**
   - `test_p21_rules` searches runs 1–200 at the card level (offers up to 160 residents) for the seeded hands that meet it with its chooser, then plays that run through the real resolver.
   - If the town falls first, or no run is found, the Open Control resolver checks are skipped with a printed line; its pure rules are tested in full either way.
   - The run and offer it prints are the candidate for the Stage B practice seed.
3. **The Holy Patronage practice is Stage B.** Guided route with an independent Church, voluntary subsidy, hardship relief, then the rare card and a comparison of political effects; no cooldown objective.
   - Plan: a fixed run whose genuine seeded hands reach Open Control, found as above, with a compact warm-up checkpoint from real resolver and card draws.
   - No injected offers; an isolated fixture and the P18 practice store; no LP, record, achievement or reward leakage.
   - A suggested plan and card, an obvious restart, and no long run on the phone.

   The controller refuses the key in Stage A.
4. **Subsidy and Chronicle rows.** A row's `stocks_after.coin` and `treasury.closing` are the month's closing *before* the subsidy (the record). The next row opens after it, and the Church month holds the debit. The P12–P20 row checks need no continuity between rows; P21 checks the debit itself. Stage B must show it as a separate line.
5. **Relief under Hard** is computed from the hardened rise and loss (after the +15 %), so the Hard extras are kept and the Church softens the whole month. Owner review: Church relief could instead be computed from the base projection.
6. **Stage C calibration** (all numbers provisional):
   - card weights (Church 8, follow-ups 6, Open Control 2) and the 80 gate;
   - the means rates, subsistence, tithe 25 % and the hardship slope;
   - the charity cost and relief percentages;
   - support values, credibility start, ceilings and the control loss, the transition;
   - across many independent towns and regions: no-Church and Church runs viable, control not dominant or farmable, and the fresh LP range restored.
7. **Not in Stage A:** UI and scene, the entry diagnostic and its 17th pin, `verify_p21*.ps1`, packaging and version code, DESIGN_INDEX/status updates.

Points 2–4 are answered by Stage B below; the Stage A texts are kept as written.

## Stage B — the player scene and Holy Patronage (written 2027-01-01, not run)

Written without an engine or a shell. No check, layout, route, timing or checkpoint below has been produced; Dot runs them on disposable data.

### No Stage A file changed

Every Stage A core, persistence, app and test file is byte-unchanged; so are all P1–P20 scenes, scripts, tests, pins, references, `verify_p20*.ps1`, `project.godot` and `export_presets.cfg`. The practice is a **subclass** (`p21_patronage_controller.gd`, `p21_patronage_transaction.gd`), so the Stage A controller keeps refusing `holy_patronage` and its test stays valid.

### Player scene (`ui/p21_main.tscn`, `ui/p21_main_ui.gd` on the P20 scene script; texts `ui/p21_feedback.gd`)

- **Entry.** `run/main_scene` stays `res://ui/p20_main.tscn` in Stage B: switching it changes the exact entry assertion in 19 earlier UI suites and the P20 verifiers, which stay unchanged until Stage C (version 38, the 17th pin). The P21 scene is mounted directly by its tests and probe. The entry diagnostic is P20's (16 lines).
- **Menus.** Home: Normal (P21), Legacy (P21 profile), Challenges (18), Archive (16). Challenges: **Holy Patronage** first, then P20's list unchanged (the Proving Ground in the P20 scene, then P19 and earlier in their scenes). Archive: **P20 Normal** first (P20 scene, saves and profile; Back returns here), then P19 Normal and earlier.
- **Church card** (Overview, only once founded; hidden when the run has ended):
  - status (Independent / Openly controlled), credibility/ceiling, the Church's own coin, the standing subsidy, the transition;
  - the forecast line: estimated tithe, whether the subsidy is paid, support; a relief line: charity's Unrest/Legitimacy relief, support and transition effects;
  - the subsidy stepper (−1 / amount / +1) and **Set subsidy**, its own saved commit (shown once saved). There is no withdrawal, no control switch and no cooldown;
  - Details: the last month's ledger (opening + tithe + subsidy − charity = closing, credibility, support) and the tithe breakdown.
- **Lord's treasury.** With a forecast subsidy, the treasury chip reads `Coin X → Y after Z to the Church` and the line adds the closing after the subsidy (Stage A point 4). The report and each Chronicle month detail add the subsidy paid after the month. In a Chronicle month it is derived as `stocks_after.coin − next opening`; this is exact because no card or decision moves Coin between Seals.
- **Politics.** One `Church: …` chip beside the Unrest and Legitimacy chips, only when the Church moves something. Its effect is already included in those chips.
- **Card faces.**
  - Church faces name the tier and "institution", the effect and an explicit **Trade-off:** line.
  - Open Control is bordered in warning colour and tagged "rare · irreversible"; its button reads **Take control**. Its confirmation says it cannot be undone and that no card, month or reload restores independence.
  - Nothing promises a reroll or a card.
- **Report.** A Church card holds:
  - the Church ledger;
  - the Lord's closing after the subsidy, or why it was not paid;
  - charity, always worded as "political relief, not goods";
  - support × credibility, the transition and credibility.
- No religious job, currency, Faith, action point, building or visual was added.

### Holy Patronage (`holy_patronage`, `user://towngame/p21/holy_patronage`)

- **Run.** A fixed run (`P21PatronageFixture.SERIAL`) with both gates closed (Normal, no Ambition, no founding screen). Practice ranks, the P18 practice store (older attempts archived in `verified_history`, never deleted), and no record, LP, achievement or talent. The records and profile directories are never written, and the real P21 profile is never read.
- **Route.** A choice-only card policy (`POLICIES[POLICY]`): the first listed card in the shown hand, else slot 1. There are no rerolls, no injected offer and no change to the streams, weights, gates or rarity.
  - The card-level route (`card_route`) is a pure function of the run, because hands never depend on the economy. It doubles as the guidance.
  - The economy is checked only through the real resolver (`simulate_route`: each month the route's cards, the suggested subsidy once it is affordable after the founding, the adaptive Guild suggested plan, the Seal).
- **Warm start.**
  - `prepare` replays the real opening, cards and Seals up to the first Seal after which the Church milestone is allocated, so the player claims the Church.
  - The last Seal is saved through the ordinary codec and store (P18 Guild pattern).
  - `prepare_fast` uses the byte-pinned packaged checkpoint (`fixtures/p21_patronage_checkpoint.json`): it re-resolves that Seal and refuses anything else. Without the checkpoint it falls back to the deterministic replay.
  - A cold reopen loads the saved generation.
- **Objectives.** Found the Parish church → pay a subsidy at a Seal → charity eases a hardship month → claim Open Control → seal its two transition months. Completion stops the Seal until Restart.
- **Guidance.** Before each Seal: the suggested card (in the card dialog too), **Set suggested subsidy** (4 Coin, one charity point) and **Prepare suggested plan**. A different card or a reroll stays valid but is reported as leaving the verified route.
- **Restart.** Restart challenge is on Overview and in the card dialog, and asks first. A completed or overthrown attempt offers Try again.

### Route candidate: how Dot chooses it (nothing is chosen yet)

`SERIAL := 0` in `app/p21_patronage_fixture.gd` means "no route". The practice then refuses to prepare, and the Holy Patronage tests **fail** rather than skip.

1. Search: `godot --headless --path game --script res://tests/run_p21_patronage_search.gd -- --serials=1-300 --policies=0,1,2`. It prints `p21 patronage card-level …` and `p21 patronage route …` lines, then `p21 patronage candidate serial=… policy=…` (exit 0), or `NONE` with the best partial routes (exit 1; then widen `--serials`, or review the policies with the owner).
2. Set `SERIAL` and `POLICY` in `app/p21_patronage_fixture.gd`.
3. Generate the checkpoint: `godot --headless --path game --script res://tests/generate_p21_patronage_checkpoint.gd`. Paste the printed `CHECKPOINT_SHA256`, `CHECKPOINT_BYTES` and `CHECKPOINT_BEFORE_GENERATION` into the fixture.
4. Run the suites below.

The charity objective needs a natural hardship month after the founding. The search accepts only routes where one occurs under the suggested plan; it never forces hardship in a scored run.

### Files

- New app files: `app/p21_patronage_fixture.gd`, `app/p21_patronage_controller.gd`, `app/p21_patronage_transaction.gd`.
- New UI files: `ui/p21_main.tscn`, `ui/p21_main_ui.gd`, `ui/p21_feedback.gd`.
- New test and tool files:
  - `tests/test_p21_patronage.gd`, `tests/test_p21_ui_flow.gd`, `tests/p21_cold_reopen.gd`, `tests/p21_layout_probe.gd`;
  - `tests/run_p21_patronage_search.gd`, `tests/generate_p21_patronage_checkpoint.gd`.
- To be generated: `fixtures/p21_patronage_checkpoint.json` (step 3) and the `.uid` files (first import).

### Tests (written, not run)

- `test_p21_patronage`. None of its checks is conditional.
  - The route: chosen; the Church from 80 and Open Control at the Exceptional gate; the guided route completes through the real resolver.
  - The warm-up: deterministic at offsets 0 and 100; a valid slot the codec accepts.
  - The checkpoint: pinned; fast equal to slow at offsets 0, 100 and 10⁶; tampering, other runs and a short file refused; a missing file falls back.
  - Open Control through the real resolver, every generation encoded and decoded and play continued from the decoded slot:
    - controlled, credibility −20, transition 2 → 1 → 0;
    - never offered again; a second claim refused by the cards and by the Church rules;
    - never reverting over 3 more Seals;
    - forged independence and a history without its Open Control entry refused;
    - the Lord's Coin is the closing less the subsidy.
  - The controller:
    - the Stage A controller still refuses the key; other roots and keys are refused;
    - it prepares at once, with no founding screen; the same hand after a cold reopen;
    - the guided route completes; no Seal after completion; nothing real earned or written;
    - 4 restarts with the same hand, archived, active files bounded;
    - a failed preparation write is retried; cold reopens are timed; `user://towngame/p20` and `/p21` are unchanged.
- `test_p21_ui_flow` (extends the P20 suite and overrides only its run list).
  - The entry stays P20; the menus, the 18 challenges and 16 archived settlements.
  - The routes to P20 Normal, the Proving Ground, the Ambition Trial and the Guild Charter, with Back to P21.
  - Fresh P21 Normal: no Church card, chip, withdrawal or control node.
  - Holy Patronage through the pages:
    - Restart from the card dialog with the same hand, archived;
    - the Church faces (tier, institution, trade-off, rare · irreversible, Take control) and the Open Control confirmation, then cancel;
    - the Church card's numbers equal the controller's; the suggested subsidy is one generation;
    - the treasury after the subsidy; the report's Church rows with charity as relief, not goods;
    - the controlled Church at completion, with the Seal off; nothing real;
    - Restart from Overview; a cold menu reopen with the pending card, timed.
  - The layout at 1280×590, 1600×900, 2772×1280 ×2.166 with insets, and 960×600 ×1.5: the dialog inside the safe area; the Church and practice cards fit; every control is a touch target; a subsidy step saves nothing.
- `p21_cold_reopen` (two processes, the real `user://towngame/p21` on disposable data).
  - P21 Normal: create and one Seal, then a second Seal after the reopen.
  - Holy Patronage: prepared; the Church hand left pending across processes; claimed, the subsidy saved and one Seal after the reopen, read back by a fresh controller; timed.
  - A P21 → P20 Normal → Android Back round trip; every P4–P20 file byte-identical.
  - The `Saved `/`p21 ` lines must match between the two processes.
- `p21_layout_probe`: the native probe at the four sizes (menus, Normal, the Holy Patronage card dialog and Church face, the Overview cards and controls, one Seal and the report's Church row, every tab).

### Commands for Dot (from the checkout root, disposable data; after the route steps above)

```
godot --headless --path game --script res://tests/test_p21_patronage.gd
godot --headless --path game --script res://tests/test_p21_ui_flow.gd
godot --path game --script res://tests/p21_layout_probe.gd -- --size=1280x590 --scale=1
godot --path game --script res://tests/p21_layout_probe.gd -- --size=1600x900 --scale=1
godot --path game --script res://tests/p21_layout_probe.gd -- --size=2772x1280 --scale=2.166 --insets=48,20,60,24
godot --path game --script res://tests/p21_layout_probe.gd -- --size=960x600 --scale=1.5
# cold pair: same isolated user dir as the P20 cold pair (TOWNGAME_TEST_ROOT=…/verify-*), two processes
godot --headless --path game --script res://tests/p21_cold_reopen.gd -- create
godot --headless --path game --script res://tests/p21_cold_reopen.gd -- reopen
```

Then the five Stage A suites and `run_p21_reference.gd` again. The expected reference digest is unchanged: Stage B touches no rule.

`verify_p20*.ps1` glob `tests/test_*.gd`, so they also pick up the two new suites. Those suites fail until `SERIAL` and the checkpoint are set.

### Open points

1. **The route may not exist** in runs 1–300 under the three policies. The charity step needs a natural hardship month, and Open Control is rare by design. If the search prints `NONE`, the owner chooses: widen the range, add a policy, or relax the charity step for practice only. No scored rule changes in any case.
2. **Phone timing** is untested. Without the checkpoint, the first open and every restart replay the warm-up in real time.
3. **Stage C:**
   - the entry switch to P21, version 38 and its presets;
   - the 17th pin (compact P21 replay);
   - `verify_p21*.ps1` with the cold-pair comparison;
   - calibration of the tradeoff and rates;
   - DESIGN_INDEX, status and README.

## Stage B/C verified evidence (2027-01-01; staged, not user-accepted)

- Stage A: 801 focused checks, 2,451 independent Python/Godot reference cases, SHA-256 `4f25f6114bb6eaf683c65e4634e80c534a01ffe94e4ab8bb471f9d5f1013bbb9`.
- Holy Patronage: 900 seed-policy candidates, 41 full candidate simulations; serial 236, policy 2, genuine checkpoint at month 34 (148 residents). Choose the suggested Church, apply suggested subsidy 4, and prepare the suggested practice plan before each Seal. Open Control offered at threshold 172, claimed in month 42; charity in month 46; completion after 13 guided Seals, month 47. Compact replay additionally verifies three further irreversible months. Checkpoint 151118 bytes SHA-256 `71f91e195cbfa2fdd8252c89cf41a8cb78859d5b35baedbb7120bd830b147dea`.
- Cold reopen preserved pending offers, Church ledger, and historical records. Four native layout sizes passed (327 + 327 + 327 + 397 = 1,378 checks); compact Chronicle preserves full text and touch controls.
- Calibration: 72 real runs, two control/independent branches, zero invariant failures; 24 paired comparisons, 18 legitimate card/reroll differences, six exact P20 low-growth pairs, 1,634 paired months. 66 runs ended naturally; the six deliberate closed-immigration stagnant cases reached 240 months identically in P20 and P21, with no Church and no realized LP. This existing balance gap is not a Church change and should be addressed separately if desired. Both rare-control branches earned 16 LP total on each side. Hard and maxed normal Church strategies had the same aggregate LP as no-Church counterparts. Calibration digest `53dcbbf4d6650ba3835ffd92ec356a56045f243157c98a6ba449ac11a6842094`.
- Conditional independent card scan: 120/1000 Church offers at population 100 and 3/1000 rare Open Control offers at population 160 after founding. These are sample conditional hand rates, not probabilities for an entire run.
- Two independent processes agreed on compact `5430e22318cec216746c28b9d071e1cb489389f6ea14faeaf7a90e09ee04c457` and full `aceda98d6593c9fc25dce4e92fb494906747d0bb32104c02aad03b63bbdc869f` replays. Both pins are installed. Full replay exercises 319 months including scored Normal, Hard, Church-free parity and genuine immutable control.
- P21 entrypoint and version 0.21.0-p21 (code 38) staged; use `scripts/verify_p21_full.ps1 -Native` for full verification. Old Stage A/B preparation text is retained for provenance, superseded by this verified evidence.
### P21.1 Debug controls (2027-01-02)

The physical Holy Patronage challenge passed in v0.21.0. The current P21 Debug page omitted its compact Church replay and the older P17 cards replay. P21.1 restores both controls; P21 is first, P17 between P16 and P18. No simulation, checkpoint, other replay pin, charity rule or save format changed. In a completed practice run, the paired touch/mouse UI tests invoke both real diagnostics, require MATCH 5430e223 and 825aaa8b, and hash every saved file and controller state before/after. The full staged regression passed 93807 checks (78871 suite checks, 1644 cold-reopen checks, 13292 layout checks) with no failures. All four native sizes verify both buttons are reachable. All 17 packaged diagnostic pins matched and both checkpoint bytes remained exact. Android v0.21.1-p21 (code 39) is signed with the same certificate. Owner confirmed both visible replay matches on 2027-01-02 at 07:35 CET; no repeat of the already accepted Holy Patronage challenge was required. P21.1 accepted.
