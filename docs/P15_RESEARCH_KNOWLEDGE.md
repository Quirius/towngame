# P15 - Research and Knowledge, signed treasury (0.15.0)

**Status:** owner-approved 2026-12-27 20:30:11 CET (including the signed
Coin revision). Implemented; 52,436 automated checks, independent reference,
all eleven pinned replays and 36 calibration runs passed. 3,231 native layout checks passed; Windows and signed Android exports verified. Owner accepted P15 on 2026-12-27 at 23:47 CET, confirming the Research challenge and Debug MATCH a388c579.
Coefficients are calibrated provisionally, subject to future playtesting.

Scholars, three contextual discoveries that unlock real construction, and a
signed treasury that may close below zero, on top of the P14 economy.

## Scope at a glance

- A fresh **P15 Normal** (March 1250, exactly the P14 Normal opening: no
  Scholar's Hall, no scholars, no research, every order off) with its own
  saves, records and Legacy profile, and a short **Research** practice
  challenge. P14 rules for everything else.
- **Challenges**: Research first, then the P14 Production challenge (P14
  scene), then every earlier challenge. **Archive**: P14 Normal first (its
  own scene, saves and profile), then P13 to P5. Back returns to P15.
- Version `0.15.0-p15`, Android code 28, the single signed ARM64 landscape
  APK with Debug; Windows.
- Not in P15: banks, loans, interest, credit imports, Paper, geography,
  specialization, maintenance, spoilage, more discoveries, Legacy changes,
  any change to existing quantities.

## Rules

Owned by `game/domain/p15_rules.gd` (the month, research, institutions,
treasury) and `game/domain/p15_politics.gd` (debt pressure in the political
month). One simulation serves the forecast and the Seal.

### Scholar's Hall and scholars

A project kind (14 Coin, 6 Stone, 8 Wood up front; 1 Stone + 1 Wood per
work unit; 8 units; up to 4 builders; each further Hall 30 % dearer, locked
at commission). Each finished Hall opens **6 scholar places** from the next
month. No P12 job places, so no development score.

Scholars are a **standing job** (`scholars_workers`), never filled
automatically, counted in the exact workforce (jobs + Sawmill + scholars +
projects ≤ adults). Sickness is shared over them like every role (role
`scholars`, right after the Sawmill); sick scholars can be covered from the
healthy free adults for the month (`scholars_cover`, the Cover the sick card);
covering workers return to idle the next month. When fewer adults remain the
scholars shrink with every role by the same largest remainder. Every healthy
scholar on duty counts as **working for taxes** (employed).

### Research

```
capacity = healthy scholars x 1          (planned - sick + cover; linear, opening places)
points   = min(capacity, work left of the focus)   unused capacity is lost, nothing stored
cost     = points x the discovery's Coin per point (charged after the taxes)
```

- One **focus** per month (`research_focus`). Pausing (focus none) and
  switching keep the paid progress; resuming a funded discovery is free.
- A **new discovery** (`research_commission`) costs the month's **one action
  point** (shared with Projects: not both in one month) and its up-front Coin
  from the **opening** treasury (never this month's taxes, exports or
  imports), paid before the trade steps. It is the month's focus and works at
  once if scholars are on duty. Nothing is refunded; each discovery
  completes once per run; no RNG, no tree, no automatic completion.
- A completed discovery unlocks its project kind **from the next month**; it
  has no effect of its own.

| Discovery | Needs (at the opening) | Work | Up front | Coin per point | Unlocks |
| --- | --- | ---: | ---: | ---: | --- |
| Irrigation works | a finished Farm | 12 | 10 | 2 | Irrigation works |
| Improved granaries | a finished Granary | 10 | 8 | 2 | Granary upgrade |
| Infirmary | 60 people | 14 | 12 | 2 | Infirmary |

All three also need a finished Scholar's Hall and opening Coin ≥ the up-front
cost (so never while in debt).

### Institutions (unlocked kinds)

Ordinary projects: one action point, the opening stock pays the up front,
builders and materials per work unit, priorities, pause, cancel (nothing
returned), effect from the next month. No unit Coin cost.

| Kind | Up front (Coin, Stone, Wood) | Per unit | Units | Builders | Limit | Effect |
| --- | --- | --- | ---: | ---: | --- | --- |
| Irrigation works | 10, 4, 6 | 1 Wood | 6 | 3 | one per finished Farm | 8 food places with 25% less drought loss |
| Granary upgrade | 6, 6, 4 | 1 Stone | 4 | 4 | one per finished Granary | +75 Food storage |
| Infirmary | 12, 6, 6 | 1 Stone + 1 Wood | 8 | 4 | repeatable (+30 %) | up to 2 fewer sick each |

- **Irrigation** (drought months only): `loss = food without drought - food
  with drought`; `relief = floor(loss x min(staff, 8 x works) / (4 x staff))` for
  the working food staff. No effect without a drought; never above the
  undisturbed output.
- **Granary upgrade**: one per finished Granary (finished + open ≤
  Granaries).
- **Infirmary** (epidemic months only): sick adults reduced by
  `min(2 x infirmaries, floor(sick / 2))` before they are shared over the
  roles; cover then works as before. Never a cure, never all sickness.

### Signed treasury

Coin may close below zero (unpaid obligations); bounded only by the
representation (|Coin| ≤ 10^12). Food, Stone, Wood and Planks stay
non-negative exactly as in P14.

```
coin closing = opening + background + production - project up-front - project work
               - imports + exports + tax - research up-front - research work - overflow
```

- New commissions (construction and research) need opening Coin ≥ their
  up-front Coin, so none while in debt. Imports keep P13's budget
  `max(0, available - pending up-front)` after the discovery's up-front Coin:
  no credit import.
- Research work is never blocked by the treasury; taxes and exports repay
  the debt naturally. No interest, no clamp, no double count.
- Saved as a canonical signed decimal string (`stocks.coin` of the P15 town,
  the Chronicle `stocks_before/after.coin` and `treasury.opening/closing`);
  every other stock keeps its non-negative schema.

### Debt pressure (closing Coin < 0 only)

```
normal tax = taxes the month's workforce would pay at Normal (same workers), at least 1
depth %    = floor(-closing x 100 / normal tax)
depth      = 5 (≤100 %), 10 (≤300 %), 20 (≤600 %), 30 (≤1200 %), else 40
months     = consecutive indebted closings (this one included)
duration   = min(30, 3 x max(0, months - 2))
erosion    = Legitimacy -1 from the 3rd, -2 from the 6th, -3 from the 12th month
```

`debt pressure = depth + duration` joins the P12 target like the tax burden
(and like it is left out of the remembered hardship, so it does not
compound). A closing at or above zero resets the months and the pressure;
Unrest then falls by the P7 steps (at most 6 a month). No debt pressure when
the closing is ≥ 0, even if Coin dipped during the month. Risk is still
exactly 0 below Unrest 80; the single political roll is unchanged.

## Research challenge (practice, no Legacy Points)

June 1255, 60 people (40 adults: 14 Food, 12 Stone, 8 Wood, 6 scholars) in
15 full homes, 10 Coin, 40 Food, 20 Stone, 30 Wood, one Granary and one
Scholar's Hall, immigration closed, full rations, normal taxes, a normal
summer and autumn, no crises. Goal: seal June to September with food and
heating fully met, discover Improved granaries, finish a Granary upgrade and
close September with Coin ≥ 0. It fails at once on a short month and at the
end of September otherwise.

Exact route (verified by the independent reference, rules/UI suites and replay):

1. Home > Challenges > **Research**.
2. **Projects** > Research card > Improved granaries > **Commission** (6 scholars on duty).
3. **Seal June.** 8 Coin up front, 6 research (12 Coin); taxes 8. Coin
   10 → **-2** (in debt 1 month, +5 unrest pressure).
4. **Seal July** unchanged. 4 research (8 Coin), Improved granaries
   complete; taxes 8. Coin **-2** (2 months, +5).
5. **Seal August** unchanged (no focus; the upgrade is unlocked but blocked
   by the debt). Taxes 8. Coin **6** (out of debt).
6. September: **People** > Scholars ▼ four times (6 → 2); **Projects** >
   Granary upgrade > **Plan**, + four times (4 builders). **Seal September.**
   6 Coin, 6 Stone, 4 Wood up front; 4 work units (4 Stone); upgrade
   finished (+75 Food storage from October). Coin 6 - 6 + 8 = **8**.
   **Challenge complete.**

Stocks along the route: Food 40 → 48 → 56 → 64 → 79; Stone 20 → 32 → 44 →
56 → 58; Wood 30 → 46 → 62 → 78 → 84.

## Interface

Same compact ledger (`ui/p15_main_ui.gd`): the **People** tab has
scholars with ▼/▲ and places. The **Projects** tab has the Research card, focus and three discoveries (state,
progress, costs, locked reasons, Commission / Resume / Pause), the shared
action point, and the unlocked institutions and their benefit. The **Economy** tab has the treasury card
(signed Coin in red when negative, closing forecast, research charges, debt
months, expected pressure and Legitimacy loss). The top bar keeps its five
counters; Coin turns red below zero. Report and Chronicle rows show research
and the treasury. Debug: the P15 research replay (60-month research route,
36-month debt stress, the Research route and a 24-month no-research identity
against P14, run twice); pinned MATCH `a388c579`.

## Architecture

New files (P15 wrappers over P14; no earlier rule or scene file changed):

- `domain/`: p15_rules.gd, p15_politics.gd, p15_town.gd, p15_state.gd,
  p15_plan.gd, p15_forecast.gd, p15_month.gd, p15_score.gd
- `app/`: p15_run_kind.gd, p15_month_controller.gd, p15_record_book.gd,
  p15_strategy.gd, p15_replay_diagnostic.gd
- `persistence/`: p15_generation_codec.gd (envelope version 15),
  p15_records_codec.gd
- `ui/`: p15_main.tscn, p15_main_ui.gd
- `tests/`: test_p15_rules.gd, test_p15_persistence.gd, test_p15_ui_flow.gd,
  p15_cold_reopen.gd, p15_layout_probe.gd, run_p15_reference.gd,
  run_p15_calibration.gd, reference/p15_research_reference.py
- `scripts/verify_p15.ps1`, `scripts/calibrate_p15.ps1`

Saves: `user://towngame/p15/<normal|research>`, `records`, `profile`. P1-P14
roots are refused before any storage access; P14 files are unsupported for
the P15 codec. The P14 no-research identity strips only the P15 wrapper
(`P15Rules.strip_wrapper`: the research and treasury blocks, the research
ledger keys, the four P15 kinds, the debt keys of the political record and
the rules ids) and compares records and slots every month.

## Verification

```powershell
.\scripts\verify_p15.ps1                                   # P1-P15 suites, P5-P15 cold pairs, pinned replays, references
.\scripts\verify_p15.ps1 -Only test_p15_rules,test_p15_persistence,test_p15_ui_flow
.\scripts\verify_p15.ps1 -Only test_p15_ui_flow -Native     # 1280x590, 1600x900, 2772x1280 with insets
.\scripts\calibrate_p15.ps1                                # 24 paired no-research runs + research/debt strategies
```

The final automated regression passed 51,577 checks across 48 suites plus
859 separate create/reopen checks. All eleven replay pins match; P15 replay
SHA-256 `a388c5795e8eec9e1ebdfaf6495c879cb0220286e7abcc8f45cb6b707199b37c`.
Independent Python/Godot reference SHA-256
`860ce3143e836a477c326375c2d805411382445731c9736c1141098277f714f4`.

Calibration: all 24 paired no-research paths match P14 month by month;
all 36 runs ended in genuine defeat (no horizon survivors), with zero failures.
Six research-aware runs averaged 10.50 years and 8.67 LP; six debt-aware
runs averaged 9.47 years and 9.00 LP and 4.8 debt months. All three
contextual discoveries were reached. Compared with P14 adaptive (9.63 years,
9 LP), these results support useful research without an indefinite-survival
exploit. Irrigation protects 25% of drought loss for covered food workers.
The rules suite also verifies a combined debt case: opening debt blocks an
import and new commission; late exports repay it, clear pressure, persist
exactly and allow next-month commissioning when affordable.

Native layouts passed at 1280×590, 1600×900 and 2772×1280 (432 P12, 606 P13, 1,050 P14, 1,143 P15 checks). Visual review confirmed Research, Scholars and signed Treasury fit the ledger layout. Windows export passed two clean start-ups and all eleven replay pins. Signed Android 0.15.0-p15 (versionCode 28), ARM64, landscape, same v2/v3 signer and no permissions; APK SHA-256 `b9106c80790a2fbd1feaceecd00b3a77a3d3517dfba5aa03ff08062cba78be06`. Owner confirmed both the Research challenge and Debug replay passed on 2026-12-27.
