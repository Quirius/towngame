# P16 - Starting Geography (0.16.0)

**Status:** owner-approved 2026-12-28 01:51:44 CET. Staging verification passed: 52 suites (58,547 checks), cold pairs (941 checks), 4,605 native layout checks, 108 calibration runs, zero failures. All eleven earlier replay pins and independent Python/Godot reference matched. P16 pin: 429063c2539da46c079c43d996a7d232e0a516e460da0aee9f8385cb749e0947. Final actual-checkout verification repeated all 64,093 automated/native checks with zero failures. Windows exported binary passed two cold starts and twelve pinned replays; signed ARM64 landscape Android APK 0.16.0-p16 (code 29) verified with the previous signer and no permissions. Owner accepted P16 on 2026-12-28 at 14:37:30 CET, confirming Timber Road and Debug MATCH 429063c2. Coefficients remain provisional.

One fixed starting region per run (archetype plus one compatible trait)
that shifts production, trade access and crisis harm on top of the P15
economy. Geography favours some choices; it never adds score.

## Scope at a glance

- A fresh **P16 Normal** (March 1250, exactly the P15 Normal opening) in a
  region drawn once for the run and revealed before the first month, with
  its own saves, records and Legacy profile, and a short **Timber Road**
  practice challenge in a fixed region (no Legacy Points).
- **Challenges**: Timber Road first, then the P15 Research challenge (P15
  scene) and every earlier challenge. **Archive**: P15 Normal first (its own
  scene, saves and profile), then P14 to P5. Back returns to P16.
- Version `0.16.0-p16`, Android code 29, one signed ARM64 landscape APK
  with Debug, plus Windows.
- Unchanged: every P1-P15 rule, scene, save, record and profile; the eleven
  earlier replay pins; labour allocation, sickness, cover, milling, household
  rates, prices and base-price rules, the crisis schedule, frequency,
  duration and World Pressure, research, the treasury and arrears, politics,
  construction, policies, Legacy, the Chronicle and the season calendar.
- Not in P16: new buildings, resources or map; depletion; regional
  construction costs; specialization; Ambitions; Legacy changes; regional
  score bonuses (the score multiplier stays World Pressure only).

## Rules

The single home of every value is `game/domain/p16_geography.gd`
(`p16_geography_v1`); the month rules are in `game/domain/p16_rules.gd`. A
save stores only the region identity `{archetype, trait}` and the production
carry. Every coefficient is derived from the tables below; a saved
coefficient is never read.

### Region draw

- Archetype and trait come from a dedicated PCG stream, `STREAM 16017`,
  seeded with the run number: `region_for_run(serial) = generate(serial)`.
  Two draws, archetype then trait; no monthly political, climate, event or
  crisis draw is consumed, and nothing is drawn in a month.
- Weights (fixed): archetypes 1:1:1; the two traits of an archetype 1:1. So
  each of the six regions has probability 1/6.
- The opening slot, region included, is written before the reveal is shown.
  The region is fixed for the run. Backing out, Android Back, an exit, a
  stale token or retry, or a cold reopen shows the same region. A new region
  comes only with a new run number. Confirmed abandonment is blocked until
  at least one Normal month has been sealed; afterward abandoned runs earn no
  record and no Legacy Points. There is no free reroll
  and no manual choice.
- The challenge region is always Wooded uplands · Dense forest.

### Tables (percentage-point deltas from 100)

Archetype:

| Archetype | Production | Trade capacity | Imports (supply) | Buyers (demand) | Crisis harm |
| --- | --- | --- | --- | --- | --- |
| Fertile plains | Food +15, Wood -10 | 0 | Food +15, Wood -10 | Food +10 | Drought +20 |
| Wooded uplands | Food -10, Stone +15, Wood +15 | -20 | Food -25 | Stone +10, Wood +10 | Drought -10 |
| River crossroads | Stone -10 | +20 | every good +15 | every good +15 | Storms +20, Epidemic +10 |

Traits (each has an advantage and a drawback):

| Archetype | Trait | Advantage | Drawback |
| --- | --- | --- | --- |
| Fertile plains | Rich soil | Food output +10 | Drought harm +5 |
| Fertile plains | Open fields | Trade capacity +10 | Storm harm +15 |
| Wooded uplands | Dense forest | Wood output +10 | Food output -5 |
| Wooded uplands | Rocky ridge | Stone output +10 | Storm harm +15 |
| River crossroads | River port | Trade capacity +5 | Epidemic harm +15 |
| River crossroads | Sheltered bend | Storm harm -15 | Trade capacity -10 |

Combined percentages (every unlisted value is exactly 100; Planks are never
produced regionally, Planks trade only at the crossroads):

| Region | Food / Stone / Wood output | Capacity | Imports | Buyers | Drought / Storms / Epidemic |
| --- | --- | --- | --- | --- | --- |
| Plains · Rich soil | 125 / 100 / 90 | 100 | Food 115, Wood 90 | Food 110 | 125 / 100 / 100 |
| Plains · Open fields | 115 / 100 / 90 | 110 | Food 115, Wood 90 | Food 110 | 120 / 115 / 100 |
| Uplands · Dense forest | 85 / 115 / 125 | 80 | Food 75 | Stone 110, Wood 110 | 90 / 100 / 100 |
| Uplands · Rocky ridge | 90 / 125 / 115 | 80 | Food 75 | Stone 110, Wood 110 | 90 / 115 / 100 |
| Crossroads · River port | 100 / 90 / 100 | 125 | all 115 | all 115 | 100 / 120 / 125 |
| Crossroads · Sheltered bend | 100 / 90 / 100 | 110 | all 115 | all 115 | 100 / 105 / 110 |

Every result is clamped to 75..125 as a safety net; no combination exceeds
it (Rich soil Food, Dense forest Wood, Rocky ridge Stone, River port
capacity and epidemic reach 125 exactly; uplands Food imports reach 75).

### Production (integer, exact)

Each job's healthy output, after the season, the crisis and the Irrigation
relief and before the Legacy talent bonus and the storage caps, is scaled
with a per-resource carry of hundredths:

    units = output x pct + carry;  made = units / 100;  carry = units % 100

The carry (0..99 per Food, Stone and Wood) is saved with the town, starts at
0 and is paid out in later months. At 100 % the result is the P15 output and
the carry stays 0. Example: 22 Food at 85 % makes 18 (carry 70), then 22 Food
makes 19 (carry 40). Labour, sickness, cover, milling (1 Wood -> 1 Plank) and
household rates are unchanged; the Legacy bonus applies to the regional
output as to any output.

### Trade

- Shared trade capacity = floor(P15 capacity x capacity %), still raised by
  Markets and Market upgrades.
- Each good's monthly supply (imports) and demand (exports) = floor(P15
  quote x supply % or demand %).
- Prices, base prices, momentum, reserves, limits, store room, the Coin
  budget and the no-credit rule for imports are P13-P15's and still bind
  every order; geography never bypasses them.

### Crisis severity

Only the harm of an active crisis is scaled, rounded half up; its schedule,
start, duration, identity and World Pressure are those of the neutral
control (no RNG):

    drought, storms: kept = clamp(100 - ((100 - kept) x pct + 50) / 100, 1, 100)
    epidemic:        sick = clamp((sick x pct + 50) / 100, 0, 100)

Drought scales lost Food, storms lost Wood, an epidemic the absent share.
The Irrigation relief and the Infirmary act once on the regional harm; the
temporary-replacement (cover) rules are unchanged. Example: a moderate P12
drought keeps 65 %; Rich soil (125) keeps 56 %, the uplands (90) keep 68 %.
A 15 % epidemic at River port (125) makes 19 % sick.

The P15 crisis domain never produces kept 0 (P12's lowest kept output is 9 %,
storms, year 7+); the lower clamp of 1 only matters when a strong regional
severity meets a late extreme crisis (for example storms kept 9 at 120 %).

### Neutral fixture

The test-only region `neutral:none` has every percentage exactly 100. It is
never saved (the codec rejects it). A P16 month on it equals its P15 twin
once the `geography` wrapper is stripped: record, slot and both random
streams.

### Persistence and validation

`user://towngame/p16/<normal|geography>`, `records`, `profile`; version 16
generation files (`towngame.p16_slot`). Decoding validates a known
archetype with a compatible trait, that the region is exactly the run's
(`region_for_run(serial)`, or the challenge region), a carry of 0..99 (0 at
an opening), that an opening equals the fixed opening, and that a sealed
month re-resolves byte for byte. Tampered, incompatible, neutral or
coefficient-bearing data is rejected. No earlier file is read, migrated or
changed.

## Timber Road challenge (practice, no Legacy Points)

**Start:** June 1256, Wooded uplands · Dense forest. 40 people (30 adults:
8 Food, 4 Stone, 6 Wood), 10 full homes, 4 Coin, 2 Food, 10 Stone, 16 Wood,
one Market (trade capacity 20 -> 16), immigration closed, full rations,
normal taxes, a normal summer, no crises.

**Goal:** seal June, July and August with food and heating fully met, export
at least 40 Wood and Stone in total and close August with at least 30 Coin.

**Why it is not click-only:** the unchanged plan fails (8 field hands at 85 %
make 17 Food; Food 1 -> 0 -> 0, short in August). The forest pays in timber,
but the thin fields need an extra hand, and the remote Market (16 a month)
caps how much timber turns into Coin.

**Verified route (step by step):**

1. Challenges -> Timber Road. The region card shows Wooded uplands · Dense
   forest with its chips. Press **Begin** (the Seal is off until then).
2. People: Food 9, Stone 8, Wood 8.
3. Economy: Wood **Export**, Stone **Export**.
4. Seal June, July and August without other changes.

**Expected values:**

| | June | July | August |
| --- | --- | --- | --- |
| Output (Food / Stone / Wood) | 22 -> 18, 8 -> 9, 16 -> 20 | regional, with carry | regional, with carry |
| Market | capacity 16: 12 Wood + 4 Stone | 16 | 16 |
| Food closing | 2 | 3 | 4 |
| Exported total | 16 | 32 | 48 |
| Coin closing | 15 | 26 | 37 |

June quotes: Wood buyers 13, Stone buyers 12, Food supply 15. Result:
**Challenge complete**, 48 exported, 37 Coin; "Practice only: no record and
no Legacy Points."

## Interface

- **Overview, Region card.** Before the first month: "Your region ·
  revealed", archetype · trait, two short blurbs, signed chips (output %,
  capacity, imports and buyers, crisis harm; advantages first, green, then
  drawbacks), the advantages and drawbacks lines, "fixed for this run, no
  reroll" and **Begin**. The Seal hint says to press Begin. After Begin: the
  title and chips, the open month's regional line, and Details with the
  blurbs and rule.
- **Economy.** The Regional Market card names the regional capacity (for
  example "capacity 16 (-20% of 20)") and every changed supply or demand.
- **Report.** One Region row: regional output, trade limit and crisis
  severity of the sealed month. Forecast and Seal use the same numbers.
- **Chronicle** rule line explains the region; **Debug** adds the P16
  geography replay card.
- The five-counter top bar and the tabs are unchanged. Probed at 1280x590,
  1600x900 and 2772x1280 (scale 2.166, insets 48,20,60,24).

## Architecture

- `domain/`: p16_geography.gd (tables, draw, scaling, views), p16_rules.gd,
  p16_town.gd, p16_state.gd, p16_month.gd, p16_forecast.gd
- `persistence/`: p16_generation_codec.gd, p16_records_codec.gd
- `app/`: p16_run_kind.gd, p16_month_controller.gd, p16_record_book.gd,
  p16_strategy.gd, p16_replay_diagnostic.gd
- `ui/`: p16_main.tscn, p16_main_ui.gd, p16_feedback.gd
- `tests/`: test_p16_geography_coefficients.gd, test_p16_rules.gd,
  test_p16_persistence.gd, test_p16_ui_flow.gd, p16_cold_reopen.gd,
  p16_layout_probe.gd, run_p16_reference.gd, run_p16_calibration.gd,
  reference/p16_geography_reference.py
- `scripts/`: verify_p16.ps1, calibrate_p16.ps1

## Verification

```powershell
.\scripts\verify_p16.ps1 -Native -Calibrate
.\scripts\verify_p16.ps1 -Only test_p16_geography_coefficients,test_p16_rules,test_p16_persistence,test_p16_ui_flow
.\scripts\calibrate_p16.ps1
```

`verify_p16.ps1` runs every P1-P16 suite, the P5-P16 cold create/reopen
pairs (the P16 pair keeps the Normal reveal pending across processes and
compares the region lines), all twelve pinned replays including the P16
match, the P2-P16 Python references and, with `-Native`, the P12-P16
layout probes at the three sizes.

### Calibration

36 paired neutral runs (four P13 strategies and two P15 players x seeds
1250, 1251, 1252, 1300, 1301, 1302, 240 months) must be identical to P15
without the geography block. Every region is then played by the
region-blind P15 research player and the region-aware player
(`app/p16_strategy.gd`) on the same seeds. Targets (reported, not enforced
in code): natural defeats, best-to-worst mean LP spread at most 3.0, first
Normal run about 5-9 LP (P15: adaptive 9.63 years / 9 LP, research 10.5
years / 8.67 LP). **Results:** 108 runs, zero failures; 36/36 neutral control paths matched P15 exactly and all 72 regional runs ended by overthrow. Region-blind research averaged 9.66 years and 8.47 LP (region mean LP 8.00-8.83). The region-aware strategy averaged 9.57 years and 8.47 LP (region mean LP 7.67-9.17, spread 1.50). No region exceeded the calibration spread limit. Tune only geography values if a
region dominates or is hopeless.

## Open items and continuation note

- **Resolved before verification:** neutral crisis coefficients preserve the exact input (including zero); the Python reference uses the same identity. Normal abandonment is unavailable before the first sealed month, even after Begin.
- **Predictable draw.** The region depends only on the run number, so run 1
  has the same region for every player. Acceptable under "stable seed
  derivation"; a per-profile salt would change it (and the pins).
- **Accepted:** Timber Road and Debug MATCH; reporting follows publication.
