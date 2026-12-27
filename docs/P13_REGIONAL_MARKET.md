# P13 - Regional Market (0.13.0)

**Status:** owner-approved 2026-12-27 02:18:27 CET. Implemented in an isolated
staging archive of main `42adc235`; **not yet run or verified** (the
orchestrator runs the tests, references, probes, calibration and export).
Every coefficient below is **provisional**: calibrated by reasoning against
the P12 economy scale, not tuned in play. No `.project/` reporting until the
owner has tested.

The first slice of [Decision 015](TOWNGAME_DESIGN.md#decision-015--trade-external-economy--regional-world):
an abstract Regional Market with standing import/export orders, visible
monthly quotes, finite availability and one shared trade capacity that
Markets raise. Design revision:
[Accepted revision — Regional Market (P13)](TOWNGAME_DESIGN.md#accepted-revision--regional-market-p13).

## Scope at a glance

- A fresh **P13 Normal** (March 1250, exactly the P12 Normal opening, every
  order off) with its own saves, records and Legacy profile, and a short
  **Trade** practice challenge (import Food to prevent hunger, sell surplus
  Wood). Same P12 scoring, Legacy, politics, seasons and crises; no balance
  change beyond trade.
- One **consolidated Challenges menu** (Trade first, then the P12 Sick harvest
  in the P12 scene, then every earlier challenge) and an **Archive** with
  P12 Normal first (its own scene, saves and profile), then P11 to P5. Back
  returns to P13.
- Version `0.13.0-p13`, Android code 26, the existing single signed ARM64
  landscape APK with Debug.
- Not in P13: contracts, geography variations, research, new production
  chains, information uncertainty beyond the open month, maintenance, M4.

## Rules

Owned by `game/domain/p13_market.gd` (orders, quotes, capacity, the two
trade steps) and `game/domain/p13_rules.gd` (the month). One simulation
serves the forecast and the Seal.

### Standing orders

One order per stored good (Food, Wood, Stone):

| Field | Values |
| --- | --- |
| side | Off, Import (buy toward the reserve), Export (sell above it) |
| reserve ("keep") | 0-100000 units |
| limit | 0-1000 units a month |
| priority | High, Normal, Low |
| price | tenths of Coin per unit, 0 = any. Import: highest buy price; export: lowest sell price |

One side per good, so a good is never bought and sold in the same month.
Orders are standing choices like job assignments: a plan opens with the
committed orders, edits are free (no action point), Reset orders restores
the committed orders, and the sealed orders carry into the next month
through forecasts, draft edits, Seals and reopens. Nothing trades while
every order is off.

### Quotes and availability

Fixed for the open month from the month's season, the active crises and the
town's trade momentum. No draw is made; changing the plan or reloading never
changes them. Quotes are in tenths of Coin per unit (shown as `1.6`).

```
pct    = season % x crisis % x history % / 10000
buy    = clamp(ceil(base_buy x pct / 100), buy_min, buy_max)
sell   = clamp(floor(base_sell x pct / 100), sell_min, sell_max)
crisis % = min(200, 100 + (100 - kept %))   drought for Food, storms for Wood
history % = 100 + clamp(trunc(momentum / 2), -20, +30)
supply = floor(supply_base x supply season % / 100) x kept % / 100 - max(0, momentum) / 6   (at least 0)
demand = floor(demand_base x demand season % / 100) - max(0, -momentum) / 6                  (at least 0)
momentum next = clamp(trunc(momentum x 2 / 3) + bought - sold, -120, 120)
```

`sell_max < buy_min` for every good, so buying always costs more than
selling and no round trip, in one month or across months, makes Coin.

### Shared trade capacity

One number of units for every import and export of the month: 12, plus 8 per
finished Market counted from the opening buildings (a Market finished this
month counts from the next month).

### Imports (before household needs)

After production and any project put ahead of households (the Lord's
override), just before the first household need:

```
protected = this month's household claim (Food: the need capped by the ration stance; Wood: the heating need; Stone: 0)
measured  = stock now - the up-front cost of a planned commission not yet paid
wanted    = max(0, protected + reserve - measured)
filled    = min(wanted, limit, supply, capacity left, store room, affordable)   (0 if buy > price cap)
budget    = opening Coin left now - the commission's up-front Coin (no taxes, no sales, no credit)
affordable = floor(budget left x 10 / buy); cost = ceil(filled x buy / 10)
store room = storage + protected - stock now
```

Order: priority (High, Normal, Low); within a priority, goods whose household
claim is not yet covered first; then Food, Wood, Stone. Imports never pay a
new commission's up-front cost: uses after the import step consume imported
goods first, and at its turn a commission needs `stock - imported goods still
unused >= up-front` (with no trade this is exactly P12's check). The
commission's eligibility is still checked on the opening stock.

Owner fixtures (verified by the reference): Food 35 after production and
up-front costs, need 45, keep 10, limit 20, supply 12 → buy 12, all fed,
Food 2 left, reserve short 8. With supply 9 → buy 9, 1 household unit unmet.

### Exports (after every local use)

After every household, home and project step, before taxes and the closing
store cap:

```
wanted = max(0, stock now - reserve)
filled = min(wanted, limit, demand, capacity left)   (0 if sell < price floor;
         0 if households are short of that good this month)
proceeds = floor(filled x sell / 10)
```

Order: priority, then Food, Wood, Stone. Imports always run first and share
the capacity. Owner fixture: Food import uses 12 of 20 capacity; Wood 112,
keep 100, limit 15 → sell 8 (capacity), Wood 104.

### Ledger

```
closing = opening + background + production + tax + bought + earned
          - household - project up-front - project work - housing - sold - paid - overflow
```

(`bought`/`sold` for goods, `paid`/`earned` for Coin, integer Coin.) The store
cap stays the last step; imports above the store are refused (store room)
rather than lost. Rationing and the Lord's override keep their P12 meaning.

### The Market building

A sixth project kind: no job places, no storage, no maintenance; +8 trade
capacity from the month after it is finished. Tier 0 costs 15 Coin, 6 Stone,
8 Wood up front, 1 Stone and 1 Wood per work unit, 8 work units, up to 4
workers; each further Market costs 30 % more (locked at commission, like the
other kinds).

## Coefficients (provisional)

| Good | base buy / sell | buy min-max | sell min-max | supply base | demand base |
| --- | --- | --- | --- | --- | --- |
| Food | 1.0 / 0.6 | 0.8-3.0 | 0.2-0.7 | 18 | 14 |
| Stone | 1.2 / 0.7 | 1.0-3.6 | 0.3-0.9 | 12 | 10 |
| Wood | 0.8 / 0.5 | 0.6-2.4 | 0.2-0.5 | 16 | 16 |

| Season % | price Food/Stone/Wood | supply Food/Stone/Wood | demand Food/Stone/Wood |
| --- | --- | --- | --- |
| Spring | 110/100/95 | 90/100/110 | 110/110/90 |
| Summer | 95/95/85 | 120/110/120 | 90/110/80 |
| Autumn | 85/100/105 | 130/100/100 | 90/100/110 |
| Winter | 115/110/125 | 70/80/70 | 110/80/130 |

Scale check against P12 (by reasoning, not measured): a P12 town of 40 needs
18 Food a month and opens with 40 Coin; 12 units of Food at 1.0-1.6 cost
12-20 Coin, so a full month's import is a real expense next to work-based
taxes, and selling 12 Wood brings only 4-6 Coin. Trade relieves a shortage or an overflow; it does not
replace production. Severe drought (Food kept 40 %) gives Food buy 1.6 and
supply 8 in summer.

## Opening and the Trade challenge

P13 Normal is exactly P12 Normal (calendar 1250, political stream (42, 54),
P12 event stream (1250, 12)) with every order off and no Market.

**Trade (practice, no Legacy Points).** July 1253, 40 people (24 adults: 12
Food, 8 Wood workers) in 10 full homes, 30 Coin, 10 Food, 10 Stone, 110 Wood
(store 120), immigration Closed, full rations, normal taxes, a known severe
drought (Food work kept at 40 %) from July to September, normal summer
weather, no new crises. Goal: seal July and August with food and heating fully
met and sell at least 16 Wood at the Regional Market. It fails at once on a
month with unmet food or heating, and at the end of August with less than 16
Wood sold.

Exact route (verified by the reference model and the rules/UI suites):

1. Home > Challenges > **Trade**.
2. **Economy** > Regional Market > **Food** row > Details > **Import**; tap
   the keep ▼ four times (Keep 20 → 0). Limit stays 12.
3. **Wood** row > Details > **Export**; tap the keep ▲ sixteen times
   (Keep 20 → 100). Limit stays 12.
4. **Seal July.** Expected: production 12 Food, 16 Wood; Food 22 covers the
   18 needed, so nothing is bought; 12 Wood sold at 0.4 (4 Coin; demand 12,
   capacity 12). Food 4, Wood 114 after the month.
5. **Seal August** without changes (the orders stand). Expected: Food 16 <
   18, so 2 Food are bought at 1.6 (4 Coin; supply 8); 10 Wood sold at 0.3 (3
   Coin; demand 10 after July's sales, 10 capacity left). Food 0, Wood 120.
   **Challenge complete: 22 Wood sold.**

Without the Food import August is 2 Food short (failed); without the Wood
export nothing is sold (failed, and July loses 6 Wood to the full store).
Putting more adults on Food also prevents the hunger; the Wood sale is still
required.

## Interface

Compact additions to the accepted P12 ledger pages (`game/ui/p13_main_ui.gd`,
`game/ui/p13_feedback.gd`):

- **Economy > Regional Market** card: a trade-capacity chip (`Trade used /
  capacity`) and a market Coin chip; one row per good with the side arrow,
  the order (`Import · keep 25 · up to 12 · High · max 1.6`), the month's
  quote and availability and the exact forecast fill with its limiting
  reasons. Each row's Details opens its editor (Off / Import / Export, ▼/▲
  for keep, limit and price, priority) and the exact sentence; the card's
  Details holds the capacity and Coin sentence and Reset orders.
- **Overview** Stores card: a trade chip. **Projects:** the Market as a
  sixth kind. **Report** and **Chronicle:** the month's trade actuals in one
  row (`Market: +2 food, −10 wood; paid 4, earned 3 Coin; 12 of 12 trade
  units.`), saved in the Chronicle row's `trade` block.
- **Debug:** the P13 market replay (market-aware route, the Trade route and
  a 24-month no-trade identity against P12, run twice).

## Architecture

New files (P13 wrappers over P12, P12 semantic rules unchanged):

- `domain/`: p13_market.gd, p13_rules.gd, p13_town.gd, p13_state.gd,
  p13_plan.gd, p13_forecast.gd, p13_month.gd, p13_score.gd
- `app/`: p13_run_kind.gd, p13_month_controller.gd, p13_record_book.gd,
  p13_strategy.gd, p13_replay_diagnostic.gd
- `persistence/`: p13_generation_codec.gd (envelope version 13),
  p13_records_codec.gd
- `ui/`: p13_main.tscn, p13_main_ui.gd, p13_feedback.gd
- `tests/`: test_p13_rules.gd, test_p13_persistence.gd, test_p13_ui_flow.gd,
  p13_cold_reopen.gd, p13_layout_probe.gd, run_p13_reference.gd,
  run_p13_calibration.gd, reference/p13_market_reference.py
- `scripts/verify_p13.ps1`, `scripts/calibrate_p13.ps1`

Saves: `user://towngame/p13/<normal|trade>`, `records`, `profile`. P1-P12
directories are refused before any storage access; P12 files are
unsupported for the P13 codec and P13 files for the P12 codec. The P12
Normal no-trade identity is checked by stripping only the versioned wrapper
(`P13Rules.strip_wrapper`: the market block, the four market ledger keys,
the Market building count, orders, momentum, the trade row and rules ids).

Changed files: `project.godot` (entry `res://ui/p13_main.tscn`),
`export_presets.cfg` (code 26, `0.13.0-p13`,
`build/android/TownGame-P13-v0.13.0-debug.apk`), the default-entry
assertions of the P2-P12 UI suites, and `tests/p12_cold_reopen.gd`, which now
mounts `res://ui/p12_main.tscn` explicitly. No P12 rule file changed.

## Verification

```powershell
# Full gate: every P1-P13 suite, P5-P13 cold create/reopen pairs, entry diagnostics
# (P4-P12 pins incl. P12 a1a6be21, P13 a158cea2), Python references P2-P13.
.\scripts\verify_p13.ps1
# Focused P13 suites (+ the P13 cold pair and the P13 reference)
.\scripts\verify_p13.ps1 -Only test_p13_rules,test_p13_persistence,test_p13_ui_flow
# Native layout probes (window/GPU): 1280x590, 1600x900, POCO 2772x1280 with insets
.\scripts\verify_p13.ps1 -Only test_p13_ui_flow -Native
# Calibration: 24 paired no-trade runs + market and stress runs
.\scripts\verify_p13.ps1 -Only test_p13_rules -Calibrate
.\scripts\calibrate_p13.ps1
```

- **Independent reference** (`tests/reference/p13_market_reference.py`,
  written from this document): quotes over every season, crisis and
  momentum sample; bounds over every quote; momentum; capacity; Coin
  rounding; eleven synthetic fixtures (the owner's examples, shared
  capacity, affordability after up-front costs, priorities, urgent
  tie-break, price cap and floor, no orders, households short, store room,
  limits); and an independent model of the Trade route. The Godot runner
  must print every line.
- **Paired no-trade parity**: `P13ReplayDiagnostic.identity_step` seals the
  P12 player's exact choices on P12 Normal and, with every order off, on P13
  Normal, and requires identical records and slots (stocks, needs,
  politics, scores, crisis draws, world pressure, both streams, Chronicle
  rows) every month; the rules suite runs it for the four P12 strategies, the
  calibration for 4 strategies x 6 seeds = 24 runs.
- **Replay pin**: `P13ReplayDiagnostic.PINNED_SHA256` = `a158cea21e7924c17582f7cad135b089c39434b80e13ebd9a746d8fa74b5cdc9`. Two separate disposable processes agreed, each with two internal replays; all eight inherited pins matched. Independent Python/Godot market reference: `a1d75b7ea040d5d1825cf7f442772ab254e15086dbad4a616fde0aaf826454e8`. Focused 569 suite + 50 cold checks passed.

## Calibration (measured 2026-12-27)

Twenty-year horizon (240 months), seeds 1250, 1251, 1252, 1300, 1301, 1302, matching P12. All 24 no-trade pairs were identical every sealed month and all 36 runs ended in genuine overthrow. No calibration failures. No changes to the provisional market coefficients were needed.

| Strategy | Mean years | Mean LP | Overthrows |
|---|---:|---:|---:|
| Naive, trade off | 4.65 | 1.83 | 6/6 |
| Tax-farm/closed immigration, trade off | 1.47 | 0 | 6/6 |
| Adaptive, trade off | 9.63 | 9.00 | 6/6 |
| Max Legacy, trade off | 8.65 | 9.00 | 6/6 |
| Market-aware | 9.68 | 8.83 | 6/6 |
| Stress trade/market construction | 8.43 | 7.33 | 6/6 |

Market-aware runs averaged -164.3 net Coin from trade and -6.7 score versus paired adaptive; stress averaged -133.8 Coin and -168.3 score. No strategy survived the horizon. Trade provides flexibility rather than unlimited profit. This is provisional calibration, not proof of optimal player strategy.

## Verification and owner acceptance

- Full staged regression passed: 42 suites, 50,063 checks; 762 separate cold create/reopen checks; 432 inherited P12 and 606 P13 native layout checks. All nine pinned replay diagnostics and all independent references matched. Native screenshots inspected at 1280x590, 1600x900 and 2772x1280. No failures. The same full regression and native checks passed again on the synchronized Cukipuki checkout. Windows startup twice and packaged nine-pin diagnostic passed. Signed single APK `TownGame-P13-v0.13.0-debug.apk`: version 0.13.0-p13/code 26, arm64-v8a, landscape, no added permissions, v2/v3 signature verified with unchanged certificate; SHA-256 `f73bd4a945007420cfa9884081b2556ef12434a1d557debb790c6d8f9c2f57d3`, 28,763,368 bytes. Delivered to owner for playtest 2026-12-27 04:06 CET. Owner accepted P13 on 2026-12-27 at 16:59 CET, confirming Trade challenge completion and Debug MATCH (a158cea2). Publication and project reporting follow; device type was not specified.
