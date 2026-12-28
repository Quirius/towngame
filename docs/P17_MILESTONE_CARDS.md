# P17 - Milestone Cards (Stage A domain + Stage B entry, controller, UI)

**Status:** scope owner-approved 2026-12-28 17:30:30 CET. **Stage A**
(domain, persistence, tests, reference) verified by the orchestrator: import,
4763 card, 470 rules and 82 persistence checks with 0 failures; Python/Godot
reference digest `3aa51440b791217ff3df834a27f420cf642145a7c8652857e1b2cac82ab20ecd`.
**Stage B** (entry, controller, transaction, records, profile, UI, Charter
Year, replay candidate, verify script): focused 5,676 checks passed in total.
**Stage C** adds retained compatible plan edits, cold reopens and native layout checks;
full verification passed; owner accepted Charter Year and Debug MATCH on 2026-12-28. All coefficients provisional;
60 final calibration runs passed.

A fresh **P17 Normal** (March 1250, the P16 Normal opening and its fixed region)
in which every building, upgrade and technology comes from **milestone
cards**: three distinct eligible cards per population milestone, exactly one
claimed, the others forfeited. Construction projects, research, scholars, the
Scholar's Hall and action-point spending do not exist in P17.

## Rules

The single home of every card value is `game/domain/p17_cards.gd`
(`p17_cards_v1`); the Progression talents are `game/domain/p17_progression.gd`;
the month rules are `game/domain/p17_rules.gd`.

### Economy

- The month is exactly P16's (`P16Rules.simulate`: P15 economy, the run's
  region) over the town's inputs. Trade, storage, production, milling,
  housing, crises, governance, debt, scoring and geography are unchanged.
- The plan is P15's; its commission and research choices must stay at the
  baseline (`P17Rules.fixed_choices`), otherwise the forecast and the Seal
  refuse it. The town never holds a project, discovery or scholar.
- Automatic housing keeps its materials, idle builders and immigration
  policy. Cards only add homes (Cottage row) or improve housing costs.
- A claimed building is an ordinary building, **founded** at once
  (`buildings[kind] + 1` and `works.founded[kind] + 1`), working from the next
  Seal. Upgrades keep the one-per-building counter rule (upgrades never
  exceed their base buildings). Technologies are permanent deltas on the
  town's fixture inputs; the saved inputs must equal
  `P17Rules.inputs_for(claimed technologies)`.
- Cards are free. No card changes a stock, price, record or monthly random
  stream. No maintenance was added.
- `P17Rules.BALANCE` (P17-only input deltas) is **empty**: the P16 economy is
  unchanged until calibration (see Calibration).

### Milestones

- Offer k belongs to threshold `T_k`. `T_0` = the opening population (40),
  offered before the first month. `T_(k+1) = T_k + spacing(T_k, pace)`, where
  `spacing(t, pace) = max(6, base(t) - pace)` and `base(t)` = 10 below 100,
  otherwise `min(20, 10 + 2 x floor(t / 100))` (12 at 100-199, 14 at 200-299,
  16 at 300-399, 18 at 400-499, 20 from 500).
- Rank 0: 40, 50, 60, 70, 80, 90, 100, 112, 124, 136, ... 196, 208, 222.
  Swift counsel 3: 40, 47, 54, 61, ..., 96, 103, 112, 121.
- **Peak** = the highest closing population (`migration.total_after`) of a
  survived month; it equals the Chronicle's peak. After a survived Seal every
  threshold `<= peak` not yet allocated is queued in order. An overthrown
  month queues nothing. Loss and recovery never repeat a milestone.
- All queued offers are resolved in the open month, one at a time; the
  Seal is refused while one waits (no banked choices). At most 400 offers
  per run (`HISTORY_MAX`, bounds the save; beyond it no milestone is offered).

### Tiers

| Tier | Offered from milestone | Base odds per slot | Cap |
| --- | --- | --- | --- |
| Common | always | rest | - |
| Advanced | 60 residents | 20 % | 35 % |
| Exceptional | 120 residents | 6 % | 12 % |

Fortune's favour adds +2 / +1 points per rank, Patronage +4 / +2 once. Caps
apply; a tier below its gate stays at 0 whatever the bonuses. A higher tier is
not guaranteed to beat a basic card (for example an Irrigation canal without
Irrigation works does nothing).

### Draw

- Every hand has its own PCG32 stream (`STREAM 17017`), seed
  `run x 10^6 + offer index x 10 + hand number` (hand 0 = the offer, h = the
  h-th reroll). Nothing else is drawn from it; no monthly, political,
  climate or crisis draw is consumed.
- Slot 1: a weighted **basic** card (Farm, Logging camp, Quarry, Granary,
  Stockyard, Market, Cottage row: repeatable, always eligible), unseen in
  this offer when one is left. This is the anti-starvation guarantee: every
  hand has a basic economic card, independent of the forecast, at every
  milestone.
- Slots 2-3: a tier roll 0..99 (< Exceptional odds: Exceptional; < both:
  Advanced; else Common), then a weighted eligible card of that tier not in
  the hand and unseen in this offer; if none, the next lower tier; only when
  no unseen card is left anywhere, a seen card (same tier order). The
  Common pool never empties (7 basic cards, at most 2 in the hand).
- The hand is shown in catalogue order. No duplicate within a hand; no
  ineligible card is ever drawn.
- Weight = card weight x (100 + region bonus + pick bonus) / 100. Region
  bonus +25 when the card's affinity is one of the region's (archetype:
  plains agriculture, uplands forestry and mining, crossroads trading &
  crafting; trait: rich soil agriculture, open fields trading & crafting,
  dense forest forestry, rocky ridge mining, river port trading & crafting,
  sheltered bend preparedness). Pick bonus +5 per earlier claimed card of the
  same affinity, at most +25. Civic cards are never weighted. Total at most
  +50 %: a bias, never an exclusive route. Affinities are visible tags; no
  identity lock and no score bonus.

### Eligibility and effects

| Card | Tier | Type | Affinity | Limit | Effect (P16 values) |
| --- | --- | --- | --- | --- | --- |
| Farm | Common | building, basic | agriculture | - | +6 Food places |
| Logging camp | Common | building, basic | forestry | - | +5 Wood places |
| Quarry | Common | building, basic | mining | - | +5 Stone places |
| Granary | Common | building, basic | agriculture | - | +150 Food storage |
| Stockyard | Common | building, basic | preparedness | - | +100 Stone/Wood, +30 Plank storage |
| Market | Common | building, basic | trading & crafting | - | +8 trade capacity |
| Cottage row | Common | homes, basic | preparedness | - | +2 homes at once |
| Sawmill | Common | building | trading & crafting | 3 | +4 mill places |
| Timber framing | Common | technology | forestry | 1 | homes need 1 Wood less (4 -> 3) |
| Rubble footings | Common | technology | mining | 1 | homes need 1 Stone less (2 -> 1) |
| Root cellars | Common | technology | preparedness | 1 | +50 base Food storage |
| Surveyors' report | Common | reroll | civic | 2 | +1 reroll |
| Market upgrade | Advanced | upgrade (a Market without one) | trading & crafting | per Market | +8 trade capacity |
| Irrigation works | Advanced | upgrade (a Farm without one) | agriculture | per Farm | 8 Food places shielded from drought |
| Granary upgrade | Advanced | upgrade (a Granary without one) | preparedness | per Granary | +75 Food storage |
| Infirmary | Advanced | building | preparedness | 3 | epidemic relief 2 |
| Crop rotation | Advanced | technology | agriculture | 1 | Farm places 6 -> 8 |
| Felling saws | Advanced | technology | forestry | 1 | Logging camp places +2 |
| Masons' guild | Advanced | technology | mining | 1 | builders per home 3 -> 2 |
| Toll charter | Advanced | technology | trading & crafting | 1 | base trade capacity 12 -> 16 |
| Builders' guild | Advanced | technology | preparedness | 1 | homes per month 2 -> 3 |
| Patronage | Advanced | fortune | civic | 1 | tier odds +4 / +2 |
| Irrigation canals | Exceptional | technology | agriculture | 1 | irrigated places 8 -> 12 |
| Coppice rights | Exceptional | technology | forestry | 1 | Logging camp places +3 |
| Deep quarries | Exceptional | technology | mining | 1 | Quarry places 5 -> 8 |
| Master millwright | Exceptional | technology | trading & crafting | 1 | Planks per mill worker 2 -> 3 |
| Merchant league | Exceptional | technology | trading & crafting | 1 | Market capacity 8 -> 11 |
| Granary vaults | Exceptional | technology | preparedness | 1 | Granary storage 150 -> 200 |
| Field hospital | Exceptional | technology | preparedness | 1 | Infirmary relief 2 -> 3 |
| Royal charter | Exceptional | reroll | civic | 1 | +2 rerolls |

- An upgrade always improves the lowest-numbered eligible building (its
  ordinal is the history's `target`); a building card's `target` is the new
  building's ordinal. Reroll cards are ineligible when they would overfill
  the reserve.
- No Scholar's Hall card; no new resource, no map.

### Rerolls

- Start: 1 + Second survey rank (at most 4). Held at most 6. Gains only from
  Surveyors' report (twice) and Royal charter (once), so at most 8 per run.
- A reroll replaces the whole hand (seen cards avoided where the pool
  allows), costs one reroll and is its own saved generation. At most 7 hands
  per offer. No free reroll: the hand is saved before it is shown, cold
  reopen shows it again, and abandonment stays blocked until the first Seal
  (P16 controller rule, to be kept by Stage B), so a new run number cannot be
  used to redraw the opening hand.

### Legacy

- The P17 profile is fresh (`user://towngame/p17/profile`, ledger
  `towngame.generation` v17, kind `p17_profile`). It keeps the four P11
  talents and their rules and adds three Progression talents (ranks 0..3, 5 /
  10 / 20 LP):
  - **Swift counsel** (`pace`): milestone spacing -1 per rank (minimum 6).
  - **Second survey** (`rerolls`): +1 starting reroll per rank.
  - **Fortune's favour** (`fortune`): +2 pp Advanced, +1 pp Exceptional per
    rank (gated and capped).
- Ranks are snapshotted at the new run (P11 ranks in the slot's legacy
  block, Progression ranks in `cards.progression`). LP = floor(final score /
  100), the P12 score unchanged (no card, region or affinity bonus);
  abandoned runs earn nothing. The P16 profile is never read or changed.

## Persistence and validation

`user://towngame/p17/normal` (slot), `records`, `profile`. Version 17 files
(`run_kind p17_cards`, slot `towngame.p17_slot`, town `towngame.p17_town`).

A slot generation advances once per Seal and once per card commit (choice or
reroll): `generation - started = sealed months + card commits`, and the
town's generation counts the same (a plan frozen before a claim is stale).
Each file is one of:

| Generation | Holds | Decoding requires |
| --- | --- | --- |
| opening | state | state = `open_p17(started, serial, talents, progression)` exactly (region and opening hand) |
| Seal | state, before, choices | state = `P17Month.resolve(before, choices)` byte for byte; refused if before has a waiting card |
| card commit | state, before, card_event | state = `P17Month.apply_event(before, event)` byte for byte |

- Month snapshots and post-seal card commits are separate generations, so a
  Seal always re-resolves from its exact slot and a card commit never
  rewrites a sealed record, Chronicle row, politics, crisis or score.
- Every decoded slot (state and before) replays its card block from the run:
  every hand redrawn, every choice re-applied, the ledger (rerolls, claims,
  built counts, homes, technologies, odds, affinity counts), thresholds,
  queue, next threshold and peak recomputed, the peak equal to the
  Chronicle's, every offer in the month after the survived Seal that reached
  it, the town's buildings equal to the claimed counts, all founded, and its
  inputs equal to the claimed technologies'. A slot with no sealed month must
  be rebuilt exactly from the fixed opening plus its card history.
- An event names `{action, card, generation, index, hand}`: the slot
  generation and the pending offer's index and current hand (the token). A
  stale, repeated or foreign request is refused; the store refuses a second,
  different file for the same generation (CONFLICT), so no double claim.
- Atomicity and crash safety: the shared GenerationStore protocol (temp,
  verify, rename, never overwrite). A choice and the next queued offer's draw
  are one generation; a Seal and its first milestone draw are one
  generation.
- P16 files are unsupported for the P17 codec and P17 files for the P16
  codec; no earlier file is read, migrated or changed.

## Interface for Stage B

- `P17State.open_p17(token, serial, ranks4, progression3)`;
  `slot.pending_offer()`, `slot.card_commits()`, `slot.progression()`.
- `P17Month.open_plan / simulate / project / resolve / freeze` (P16
  equivalents; resolve refuses a waiting card).
- `P17Month.offer_view(slot)`: card faces `{id, label, tier, tier_label,
  type, affinity, affinity_label, region_favoured, basic, text}`, odds,
  rerolls, `can_reroll`, queued count, threshold, and `token`.
- `P17Month.choose(slot, token, card_id)` / `reroll(slot, token)` ->
  `Step {state, outcome {before, card_event, entry, offer, generation}}`.
  Persist exactly like a Seal: `store.write_generation(step.state,
  step.outcome)` with `P17GenerationCodec` (the outcome's `card_event` makes
  it a card commit). Show the new state only after the write commits.
- `app/p17_run_kind.gd`: `make_initial_state`, `make_run`, `open_plan`,
  `project`, `resolve`, `offer_view`, `choose_card`, `reroll_offer`,
  `make_codec`, root constants; set `talents` and `progression` from the P17
  profile before a new run.
- Profile: `persistence/p17_profile_codec.gd` (`award_entry`,
  `purchase_entry`, `purchase_blocker`, `fold`); the Book/ledger handling of
  `app/p11_profile.gd` must be mirrored with this codec in Stage B.
- Stage B UI should hide commission, research and scholar controls and the
  AP counter, show the card offer before Seal, and treat the AP as deferred.

## Tests and reference

- `tests/test_p17_cards.gd`: catalogue, thresholds, tiers/caps/gates,
  eligibility, ledger targets, draw invariants (3 distinct eligible cards,
  a basic card, determinism, catalogue order, seeds), rerolls avoiding seen
  cards, 400-offer anti-starvation in all six regions, bounded and
  non-exclusive weighting, block lifecycle (opening, queue, loss/recovery,
  rerolls, limits) and 14 tamper cases.
- `tests/test_p17_rules.gd`: technology inputs, the opening vs P16, month
  parity with P16 for runs 1-6, refused commands, Seal refused with a
  waiting card, tokens (stale, repeated, discarded hand), commit purity (no
  stock, record or monthly stream change), each card's town effect, a
  36-month run checking every offer against the closings, an overthrow
  (conditional on the forced roll).
- `tests/test_p17_persistence.gd`: opening/reroll/choice/Seal round trips,
  16 tamper cases, foreign files, GenerationStore write/recover/CONFLICT
  (under `user://p17_stage_a_tests` only), the P17 profile ledger.
- `tests/run_p17_reference.gd` + `tests/reference/p17_cards_reference.py`:
  thresholds, odds and a scripted 24-run x 3-snapshot x 30-offer card run;
  every Python line must appear in the Godot output.

```powershell
godot --headless --path game --script res://tests/test_p17_cards.gd
godot --headless --path game --script res://tests/test_p17_rules.gd
godot --headless --path game --script res://tests/test_p17_persistence.gd
godot --headless --path game --script res://tests/run_p17_reference.gd
python -I game/tests/reference/p17_cards_reference.py --quiet
```

## Stage B: entry, controller, UI (written, not run here)

Default entry `res://ui/p17_main.tscn` (`project.godot`); Android
`0.17.0-p17`, code 30, `build/android/TownGame-P17-v0.17.0-debug.apk`. The
P16 scene, saves and profile are untouched and reachable from the Archive
(P16 Normal first) and Challenges (Timber Road), with Back to P17.

### Files

| File | Role |
| --- | --- |
| `app/p17_transaction.gd` | P11 transaction + `commit_card(token, event)`: one generation per choice or reroll through the Seal's write/retry/discard/reconcile path; keeps the last Seal outcome across card commits and reads it back from the slot's own Seal file on a cold open |
| `app/p17_month_controller.gd` | P16 controller over P17 slots `normal` and `charter`; offers, commits, Seal gate, cards/town view, Charter Year goal |
| `app/p17_record_book.gd`, `persistence/p17_records_codec.gd` | P17 Normal records (v17, `p17_records`); final generation >= started + months (card commits) |
| `app/p17_profile.gd` | P11Profile protocol over `P17ProfileCodec` (seven talents; no reset) |
| `app/p17_run_kind.gd` | + `fixed_serial`, `apply_card` |
| `app/p17_replay_diagnostic.gd` | in-memory replay candidate (SELF-MATCH; `PINNED_SHA256` empty) |
| `ui/p17_main_ui.gd`, `ui/p17_main.tscn`, `ui/p17_feedback.gd` | the P17 pages |
| `tests/test_p17_controller.gd`, `tests/test_p17_ui_flow.gd` | Stage B suites |
| `scripts/verify_p17.ps1` | verify_p16 plus the P17 suites, the P17 candidate and the P17 reference |

### Controller interface (`P17MonthController`)

- `new(key = "normal" | "charter", root = "user://towngame/p17", io)`;
  `open()`, `inspect()`, `get_p17_key()`, `is_charter()`, `is_practice()`.
- `get_offer_view()` = `P17Month.offer_view` + `blocker`, `population`;
  `card_blocker()`; `has_pending_offer()`.
- `choose_card(token, card_id)`, `reroll_offer(token)` -> bool (true only
  when saved and shown); `get_card_errors()`, `get_card_outcome()`.
- `can_seal()` / `seal(token)` refuse while a card waits (and after the
  Charter Year ends); `get_last_outcome()` is always the last Seal's.
- `get_cards_view()`: history, technologies, buildings, homes, rerolls,
  affinity counts, region affinities, peak, population, next threshold,
  queued, odds at the next milestone, gates, caps, Progression.
- `get_progression()`, `get_charter_view()`.
- Order: the region reveal (Begin) before any card; a card commit before
  Begin is refused. `region_restart_blocked()` (P16) keeps a fresh Normal
  run from being abandoned before its first Seal, so neither a new run
  number nor a reopen redraws the opening hand.
- Normal: records `p17/records`, profile `p17/profile`; LP once per
  overthrown run (P12 finalization). Charter Year: `p17/charter`, no
  record, no award, no talents (its `charter_records` / `charter_profile`
  directories are never written).

### UI

Top bar: the Action point chip is hidden; a Cards chip (next milestone or
"Choose"). Card dialog (`CardOverlay`): title (milestone), hand n of 7, three
cards (tier ribbon and border colour, type icon, name, type and affinity,
region-favoured and affinity chips, one effect line, Choose), odds, rerolls,
Reroll all three, Inspect town, Last month; every claim and reroll asks for
confirmation. Overview: Milestone card (next milestone, population, peak,
rerolls, affinity chips, waiting card with Choose card, the claim result,
odds/gates/Progression under Details), Charter card in the challenge; the
Projects summary is hidden. The Projects tab is labelled Town (buildings,
homes, technologies, odds, affinities, Progression, claimed cards); its P15
parts stay built but hidden. People: no project workers or scholars.
Report: a Milestones row. Chronicle: the claimed cards. Legacy: the four P11
talents and the three Progression talents with ranks and prices. Debug:
the P17 replay card.

### Charter Year (practice)

March 1250, the P17 Normal opening at the fixed run number 17 (fixed region
and hands; no talents). Goal: claim 2 milestone cards (the founding charter
at 40 and the 50-resident card) and seal 4 months with food and heating
fully met, within 8 sealed months; any short month fails; an overthrow
ends it. Restart is free and redraws nothing (same run number). The goal is
evaluated from the saved slot (Chronicle rows and card history), so it
survives a reopen. The test route (`tests/test_p17_ui_flow.gd`,
`CHARTER_PREFER` = Cottage row, Farm, Granary; idle adults to food when the
forecast is short) prints its hands and picks; verified: choose Farm at founding, then Granary at 50 residents; leave default
allocations except move idle workers to Food if forecast is short. Seal four supplied
months; the automated UI run completed with peak 52, two choices and no shortages.

## Calibration (verified)

- Removing construction and research removes the P15/P16 Coin, material and
  labour sinks and the research debt pressure, while cards add free
  capacity. Expected direction: more stock, fewer debt months, faster
  population and staffed-work milestones, so possibly more LP than P16's 8.5.
- Knobs, all P17-only: `P17Rules.BALANCE` (input deltas), the spacing table,
  tier gates and odds, card weights and magnitudes, homes per Cottage row.
- Final resolver calibration: 60 runs, five synthetic strategies, six
  regions and two seeds with distinct card draws; all natural defeats, zero
  failures. Mean LP/years: naive 1.75/4.68; taxfarm 4.58/4.65; adaptive
  7.58/8.01 (6-9 LP, regional mean range 6.5-8.5); trade 7.17/7.82;
  maxed Legacy 8.25/8.26. The taxfarm strategy was not dominant; the
  adaptive regional spread was 2 LP. No numerical retune yet; further
  balancing remains subject to physical playtesting.

## Limits and open items

- Staging verification: 57 suites (64,249 checks) and 1,091 separate
  cold-reopen checks passed; all 13 replay digests agree, including P17
  825aaa8b95c426c222040b48c446f72f319ed75be8c2a3da525fe3625bdaad3a.
  The full staging run exposed an extra-small-screen problem; after the
  repair all four P17 layouts passed (1,721 checks), alongside 4,605
  earlier native layout checks. Independent card reference 3aa51440 matched.
- When Chronicle months are folded (after 240 months), the exact offer-month
  check covers only the visible rows; earlier offers are bounded, not exact.
- The draw depends only on the run number (as P16's region): run 1 has the
  same opening hand for every player.
- A Seal's `before` is validated structurally and by card replay, not by
  re-deriving it from its own predecessor (the P16 trust model).
- Housing units after the first Seal are not cross-checked with Cottage rows
  (automatic housing changes them); the codec chain covers them.
- Chronicle rows keep the slot generation of their Seal; P10's
  month-by-month row-generation rule does not apply to P17 rows.
- Final checkout verification: all 57 suites (64,249 checks), 1,091 cold
  create/reopen checks and 6,326 native layout checks passed with zero
  failures; all 13 packaged and checkout replay pins matched, including
  P17 MATCH 825aaa8b. Independently verified signed ARM64 landscape Android
  v0.17.0-p17 (code 30), SHA256
  ed3e2c10e569552e887dc8194c46805abf71e9dd0315115911716c82b4bd6050,
  and Windows startup/reopen. Owner confirmed Charter Year and Debug MATCH on 2026-12-28 at 21:10 CET. P17 accepted; physical platform was not specified.
- After a card commit the plan is reopened from the new slot. Compatible unsealed
  plan edits are reapplied through guarded plan commands; the UI describes any
  edits that cannot be carried forward. The old generation remains stale.
- On a cold open after post-Seal card commits the last report is read from
  the slot's Seal file; if it cannot be read, no report is shown until the
  next Seal (diagnostic noted), the slot itself is unaffected.
