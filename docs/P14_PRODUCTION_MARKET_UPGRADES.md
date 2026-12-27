# P14 - Production and Market upgrades (0.14.0)

**Status:** owner-approved 2026-12-27 17:14:50 CET. Implemented and verified; **owner accepted on 2026-12-27 at 19:15:26 CET**, completing the Production challenge and confirming Debug MATCH. Device not specified.
Every new coefficient below is **provisional**: chosen by reasoning against
the P13 economy scale, not tuned in play. Project HQ reporting follows owner acceptance.

One processing chain and one building upgrade on top of the P13 Regional
Market. Design revision:
[Accepted revision — Production and Market upgrades (P14)](TOWNGAME_DESIGN.md#accepted-revision--production-and-market-upgrades-p14).

## Scope at a glance

- A fresh **P14 Normal** (March 1250, exactly the P13 Normal opening, no
  Sawmill, no Planks, every order off) with its own saves, records and Legacy
  profile, and a short **Production** practice challenge. P13 rules for
  everything else: scoring, Legacy, politics, seasons, crises, trade.
- **Challenges**: Production first, then the P13 Trade challenge (in the P13
  scene), then every earlier challenge. **Archive**: P13 Normal first (its
  own scene, saves and profile), then P12 to P5. Back returns to P14.
- Version `0.14.0-p14`, Android code 27, the single signed ARM64 landscape
  APK with Debug; Windows.
- Not in P14: research, geography, specialization, maintenance, spoilage,
  other upgrades, new household needs, any change to existing quantities.

## Rules

Owned by `game/domain/p14_rules.gd` (the month, the Sawmill, the upgrade) and
`game/domain/p14_market.gd` (the Plank order and quote, the two trade steps
over four goods). One simulation serves the forecast and the Seal.

### Planks

A separate stored good: its own stock, ledger and store. Store = 30 + 30 per
finished Stockyard (Food, Stone and Wood storage unchanged). Initial stock 0.
No spoilage; never eaten or burnt; no new household need.

```
planks closing = opening + bought + produced - sold - project up-front - project work - overflow
```

### Sawmill and its workers

A project kind (18 Coin, 8 Stone, 10 Wood up front; 1 Stone + 1 Wood per work
unit; 8 units; up to 4 builders; each further Sawmill 30 % dearer, locked at
commission). A finished Sawmill opens **4 Sawmill places** from the next
month. No P12 job places, so no development score.

Sawmill workers are a **standing job** (`sawmill_workers`), kept month to
month like the P12 jobs, never filled automatically, counted in the exact
workforce (jobs + Sawmill + projects ≤ adults). Sickness is shared over them
like every role (role `sawmill`, right after the three jobs); sick Sawmill
workers can be covered from the healthy free adults (`sawmill_cover`, the
Cover the sick card); covering workers return to idle the next month. When
fewer adults remain, the Sawmill shrinks with every other role by the same
largest remainder.

### Milling (after every local use)

After imports and every household, home and project step, before exports,
taxes and the store cap:

```
requested = healthy Sawmill workers x 2               (sick - cover)
eligible  = 0 while heating is short this month, else max(0, Wood now - Wood reserve)
room      = Plank store - Planks now
made      = min(requested, eligible, room)            1 Wood -> 1 Plank, no draw
workers used = ceil(made / 2) (they work and pay work tax); the rest wait (idle tax)
```

The **Wood reserve** (`sawmill_reserve`, default 20) is a standing choice,
free to edit; Reset orders restores it. Owner fixture: 28 Wood left, reserve
24, 8 requested → 4 milled, 4 Planks, Wood 24. Limits are named: reserve,
not enough Wood, heating short, sick workers, Plank storage full. Milling
never exceeds the room, so Planks are not lost to it. The Lord's override
keeps its P13 meaning: overridden projects take Wood before households, and
milling still comes after both.

New Planks are sold the same month (late exports) and can pay construction
from the next month. Up-front costs need the **opening** stock; Planks made
or imported this month never pay a commission (P13's imported-goods rule
extends to Planks); Planks in store at the opening, imported earlier, pay
ongoing work.

### Wood export floor

While at least one Sawmill stands at the opening, a Wood export keeps
`max(its own reserve, the Wood reserve)`. With no Sawmill nothing changes.

### Planks at the Regional Market

One more standing order (`trade_planks_<side|reserve|limit|priority|price>`)
in P13's import and export steps, sharing the one trade capacity, one side
only, the same priorities, limits, prices, rounding and order (Planks last in
the tie-break; no household claim). Quote by P13's formula, locked for the
month, from the season, storms and the Plank momentum:

| | base buy / sell | buy min-max | sell min-max | supply | demand |
| --- | --- | --- | --- | --- | --- |
| Planks | 1.6 / 0.9 | 1.2-3.6 | 0.6-1.1 | 10 | 10 |

| Season % | price | supply | demand |
| --- | --- | --- | --- |
| Spring | 105 | 100 | 120 |
| Summer | 100 | 110 | 110 |
| Autumn | 95 | 100 | 90 |
| Winter | 110 | 70 | 70 |

`sell_max 1.1 < buy_min 1.2`, so no Plank round trip makes Coin; Plank sell
(≥ 0.6) is always above Wood sell (≤ 0.5), so milling your own surplus is
worth about 0.5 Coin a unit over selling the Wood. Bought Wood milled and
sold is no free profit: in summer 8 Wood cost 6 Coin, 8 Planks bring 7, for
16 trade units and 4 worker-months; in winter it loses.

### Market upgrade

One per finished Market: finished upgrades + open upgrades ≤ finished
Markets; no upgrade without a Market, no duplicate. Commission (1 action
point): 12 Coin and 8 Planks up front, 1 Plank per work unit, 6 units, up to
3 builders; each further upgrade 30 % dearer (locked). +8 trade capacity
from the month after it is finished. Pause keeps progress; cancel frees the
Market and returns nothing. Counts are auditable from the slot (buildings
`market`, `market_upgrade` and open `market_upgrade` projects).

### Fixed openings

`works.founded` records buildings a fixed opening starts with (the
challenge's Market and Sawmill; zero in Normal): they count as built for
every rule but are left out of the commission bookkeeping.

## Production challenge (practice, no Legacy Points)

June 1254, 40 people (24 adults: 8 Food, 6 Wood, 4 Sawmill workers) in 10
full homes, 30 Coin, 20 Food, 10 Stone, 40 Wood, 10 Planks, one Market and
one Sawmill, Wood reserve 20, immigration closed, full rations, normal taxes,
a normal summer, no crises. Goal: seal June, July and August with food and
heating fully met and at least 20 Wood every month, finish one Market
upgrade and sell at least 8 Planks. It fails at once on a short month and at
the end of August without the upgrade or the sales.

Exact route (verified by the reference model and the rules/UI suites — to be
run):

1. Home > Challenges > **Production**.
2. **Projects** > Market upgrade > **Plan**; on the New Market upgrade card tap
   **+** three times (3 workers).
3. **Seal June.** Expected: 12 Coin and 8 Planks up front; 2 of 3 work units
   (2 Planks); the Sawmill makes 8 Planks from 8 Wood (52 → 44, keeps 20).
   Planks 8, Wood 44.
4. **Economy** > Regional Market > **Planks** row > Details > **Export**; tap
   the keep ▼ once (Keep 10 → 5).
5. **Seal July.** Expected: 3 work units (5 of 6); 8 Planks made; 8 sold at
   0.9 (7 Coin). Planks 5, Wood 48.
6. **Seal August** unchanged. Expected: the last unit, the upgrade finished
   (+8 trade capacity from September); 8 Planks made; 7 sold at 0.8 (5 Coin;
   demand 10). Planks 5, Wood 52. **Challenge complete: 15 Planks sold.**

Without the export no Plank is sold (failed). Planning the upgrade in July
instead also finishes it in August.

## Interface

Same compact ledger (`ui/p14_main_ui.gd`, `ui/p14_feedback.gd`), no new tab:

- **Top bar:** Planks as a fifth counter. On narrow screens the stores
  caption, the season icon and the signed changes drop first (P11), then the
  resource names; icons and numbers stay.
- **People:** a Sawmill card (places, standing workers with ▼/▲, the
  forecast Planks and the limit sentence); sick Sawmill workers appear on the
  Cover the sick card.
- **Economy:** a Planks row in the Regional Market card (the P13 row editor);
  a Sawmill and Planks card: Plank stock → closing / room, the mill chip
  (−Wood +Planks), the Wood reserve with ▼/▲ and the limit; the full
  sentence under Details.
- **Projects:** the Sawmill and Market upgrade as kinds with their tier
  costs and Plank costs; the upgrade line shows Markets, upgraded, queued,
  can upgrade and trade capacity; the blocked reason names Planks or the
  missing Market.
- **Report** and **Chronicle:** the Plank trade and milling in one row each
  (Chronicle row `works` block).
- **Debug:** the P14 production replay (production-aware 60-month route, the
  Production route and a 24-month no-production identity against P13, run
  twice). Pinned: MATCH aaf1579e.

## Architecture

New files (P14 wrappers over P13; no P12 or P13 rule file changed):

- `domain/`: p14_market.gd, p14_rules.gd, p14_town.gd, p14_state.gd,
  p14_plan.gd, p14_forecast.gd, p14_month.gd, p14_score.gd
- `app/`: p14_run_kind.gd, p14_month_controller.gd, p14_record_book.gd,
  p14_strategy.gd, p14_replay_diagnostic.gd
- `persistence/`: p14_generation_codec.gd (envelope version 14),
  p14_records_codec.gd
- `ui/`: p14_main.tscn, p14_main_ui.gd, p14_feedback.gd
- `tests/`: test_p14_rules.gd, test_p14_persistence.gd, test_p14_ui_flow.gd,
  p14_cold_reopen.gd, p14_layout_probe.gd, run_p14_reference.gd,
  run_p14_calibration.gd, reference/p14_production_reference.py
- `scripts/verify_p14.ps1`, `scripts/calibrate_p14.ps1`

Saves: `user://towngame/p14/<normal|production>`, `records`, `profile`.
P1-P13 roots are refused before any storage access; P13 files are
unsupported for the P14 codec and P14 files for the P13 codec. The P13
Normal no-production identity strips only the P14 wrapper
(`P14Rules.strip_wrapper`: the `works` blocks, the `planks` entries, the
`sawmill` and `market_upgrade` keys, the Wood `milled` key, the milling-floor
mark and the rules ids) and compares records and slots every month.

Changed files: `project.godot` (entry `res://ui/p14_main.tscn`),
`export_presets.cfg` (code 27, `0.14.0-p14`,
`build/android/TownGame-P14-v0.14.0-debug.apk`), `ui/p3_icons.gd` (added
icon `planks`), `ui/p3_theme.gd` (added Planks colour), the default-entry
assertions of the P2-P13 UI suites, and `tests/p13_cold_reopen.gd`, which now
mounts `res://ui/p13_main.tscn` explicitly.

## Verification

```powershell
.\scripts\verify_p14.ps1                                   # P1-P14 suites, P5-P14 cold pairs, 10 pinned replay diagnostics, references
.\scripts\verify_p14.ps1 -Only test_p14_rules,test_p14_persistence,test_p14_ui_flow
.\scripts\verify_p14.ps1 -Only test_p14_ui_flow -Native     # 1280x590, 1600x900, POCO 2772x1280 with insets
.\scripts\verify_p14.ps1 -Only test_p14_rules -Calibrate    # 24 paired no-production runs + production/processing
.\scripts\calibrate_p14.ps1
```

- Independent reference (`tests/reference/p14_production_reference.py`,
  written from this document): Plank quotes over every season, storm level
  and momentum sample; nine milling fixtures (owner 28/24/8 → 4, input, room,
  heating, sick, covered, reserve, odd units, no workers); upgrade tiers 0-4;
  an independent model of the Production route.
- Calibration: 24 paired P13 no-new-feature runs (4 P13 strategies × seeds
  1250, 1251, 1252, 1300, 1301, 1302, 240 months) plus the production-aware
  and raw-import processing strategies, recording trade net, Planks, LP and
  survival against paired adaptive. All 36 runs completed with zero failures; 24 paired no-production routes identical every month and all 36 defeated.


### Measured calibration (2026-12-27)

240-month horizon and same six seeds as P13. No dominant exploit emerged; no coefficient changes were needed. All pairs matched through defeat.

| Strategy | Mean years | Mean LP | Overthrows |
|---|---:|---:|---:|
| Naive, new features off | 4.65 | 1.83 | 6/6 |
| Tax-farm/closed immigration, new features off | 1.47 | 0 | 6/6 |
| Adaptive, new features off | 9.63 | 9.00 | 6/6 |
| Max Legacy, new features off | 8.65 | 9.00 | 6/6 |
| Production-aware | 9.44 | 8.83 | 6/6 |
| Raw-import processing stress | 7.86 | 7.83 | 6/6 |

Production-aware players made mean 323 Planks, net +57.5 Coin from all trades and -16.7 score versus paired adaptive. Processing stress made mean 448 Planks, net +42.3 Coin, and -118.3 score. No strategy survived the horizon. Calibration is provisional, not proof of optimal player behavior.

Focused checks passed after P14 presentation fixes: 1,081 suite checks (including 349 inherited P2 checks) + 50 cold reopen checks. Independent Python/Godot reference `cb87e691a644cb552e65ca5e7ed1d9f668cb1e98931f35ac28fc9481106ddf09`. Two independent entry-point replays agreed with all nine existing pins and P14 SHA-256 `aaf1579e4d1279bbe518e54751d704547b888177cc1250bfe51cd9e097136321`. P14 now pinned. Full staging and actual-checkout regression each passed: 51,607 automated checks (45 suites and separate cold processes), plus 2,088 native checks at three landscape sizes. Ten pinned replays and independent references matched. Windows debug export started twice with disposable saves and matched all ten replay pins. Signed Android v0.14.0-p14 (code 27), ARM64 landscape, same v2/v3 certificate, no additional permissions; APK SHA-256 `e926cb8e15579851a8619148766e0e0f67d5fe256e256e605ea980bcc3a62eb8`. Both builds delivered 2026-12-27; owner reported Production challenge complete and Debug MATCH (aaf1579e) at 19:15:26 CET on 2026-12-27. Physical device not specified.
