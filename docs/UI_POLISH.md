# P11 UI polish (pre-M3)

Owner request before M3: less text clutter, more icons and arrows, a more
stylized look, and more on screen without clutter. This packet is one
presentation-only patch on the accepted P11 baseline `4460d2b`.

Status: **implemented, verified in staging and actual checkout, and accepted by the owner on Android.**

Final staging and actual Cukipuki checkout verification: 49,266 automated checks (48,598 across 36 suites plus 668 separate cold-process checks), zero failures; all seven pinned replays including P11 MATCH b5e85ffa; independent Python/Godot reference. 1,086 native GPU route/layout checks (362 at each of 1280x590, 1600x900 and simulated POCO 2772x1280 with safe insets); screenshots visually inspected, including compact People columns on POCO. Windows startup/reopen and seven replay pins verified; signed single landscape ARM64 APK v0.11.1-p11-ui, code 24, 28413413 bytes, SHA-256 6EEB1EEF39FBD0DC44570BAAA2C5B354E845FADD9C79AAF8C43A18161732115F. Existing save hashes unchanged, Debug included. Owner accepted the redesigned Android UI on 2026-12-26 after a full-run playtest, describing it as much better and quite playable. Separate simulation balance issues were identified; see UI_POLISH.md.

## Scope

In scope, P11 scene only (`res://ui/p11_main.tscn`): Normal, Legacy, the
Legacy challenge and the Challenges and Archive menus.

Not changed: domain, app, persistence, `project.godot`, saved
data, transactions, replay digests and pins, challenge routes (`P11Route`),
test IDs and every earlier scene (P4 to P10 open with their own unchanged
P3 look). No new mechanics, assets, fonts, dependencies or services.

## Files

| File | Change |
| --- | --- |
| `game/ui/p11_ledger_theme.gd` | New. Ledger palette and theme built on `p3_theme.gd`: same variation names, font sizes and content margins; recoloured cards, rows, status bar, badges, dialogs; new `TitleLabel`, `KickerLabel`, `Chip*Label`, `Delta*Label`, `ChipPanel`, `DetailsPanel`. Ledger button boxes; `primary` (Seal), `field` and `danger` return the P3 boxes. |
| `game/ui/p11_tap_button.gd` | New. Extends `p3_tap_button.gd`; overrides `_draw()` only. Input, focus, touch/swipe rules and minimum sizes are the P3 ones. |
| `game/ui/p3_icons.gd` | Additive (shared): 14 new drawn kinds (`back`, `more`, `less`, `book`, `crown`, `gear`, `scales`, `laurel`, `calendar`, `hourglass`, `sprout`, `leaf`, `snow`, `info`) and a `KINDS` list. Earlier scenes never request the new kinds, so their drawing is unchanged. |
| `game/ui/p11_main_ui.gd` | P11-only overrides, listed below. |
| `game/tests/test_p11_ui_flow.gd` | Added `_ledger_p11()`, rank-pip and 58 px target checks. No assertion removed or weakened. |
| `docs/UI_POLISH.md`, `docs/README.md` | This document and its index row. |

## What changed on screen

- **Look.** Parchment text on charcoal and dark wood, antique gold trim on
  cards (top rule and soft shadow), ink rules under rows, gold kickers in
  bold small capitals. Type sizes are the P3 ones (16 to 28 logical px); none
  is smaller.
- **Status bar.** `Menu` (the former rail `Scenarios` button, same node name
  and handler) leads the bar. Then the season icon and date, people, the
  action point chip, and per resource: icon, the **saved** stock, and beside
  its name the exact signed change if this plan is sealed (drawn arrow, sign
  and colour). Where the bar would not fit it drops, in order, the
  `Stores · change if sealed` caption, the season icon, then the changes
  (still shown on Overview and Economy).
- **Rail.** Seven tabs with icons (Chronicle `book`, Debug `gear`) at the
  full 58 px target when the safe height allows (never below 46 px on very
  short screens); the active tab has a gold edge, fill and text.
- **Overview, decision first.** Scenario strip (title, one-line goal, full
  goal under Details, Last month, Restart), the end-of-run card, *Needs
  attention*, then Score, Legacy and Crisis, then Politics, Policies and
  Season side by side (three, two or one column by measured width). Each
  card leads with chips of exact values:
  - Score: `+N if the Seal survives`; the full exact formula is under Details.
  - Legacy: award if the run ended now, one chip per owned talent with its
    bonus if sealed; the prepared-plan warning stays visible.
  - Crisis: world pressure; the crisis rows and this plan's effects stay
    visible.
  - Politics: `Unrest a → b (±n)`, `Legitimacy a → b (±n)`, overthrow risk.
  - Policies: tax Coin, food withheld, newcomer limit, policy grievance.
  - Season: food-work and heating rates; the reserve warning stays visible.

  Under **Details** (UI state only, never saved, never part of a plan) stay
  the unchanged full sentences: goal, score formula and last month's score breakdown, Legacy
  rank and bonus lines, crisis outlook, political forecast, risk and
  reasons, policy overview line, season effects and outlook.
- **People.** Two columns whenever the measured cards fit beside the rail
  (previously one column below a 1180 px viewport).
- **Economy.** A supplied / short bar under each household need.
- **Governance.** The three policy families side by side when they fit; how
  policies work under Details.
- **Chronicle.** Book icon; the scoring rule under Details; month rows 58 px.
- **Menus.** Each card: the choice button, a kicker, a one-line summary and
  Details with the unchanged full description (`<id>_info`). The Legacy
  balance sits on the Legacy card.
- **Legacy.** Five rank pips per talent next to `Rank n of 5`; the rules line
  under Details.

Unchanged: the Seal button (P3 primary look, size, text, debounce), the Seal
bar, the Last month report contents, scrolling and inertia, every Debug
replay, every control's node name and handler, and every route.

## Tests

From the checkout root in PowerShell (Godot 4.8; the script imports first and
runs in a disposable user data directory):

```powershell
# Focused: P11 UI suite and the P11 create/reopen pair
.\scripts\verify_p11.ps1 -Only test_p11_ui_flow
# Earlier scenes share p3_icons.gd: confirm they are unchanged
.\scripts\verify_p11.ps1 -Only test_p10_ui_flow,test_p9_ui_flow,test_p8_ui_flow,test_p7_ui_flow,test_p6_ui_flow,test_p5_ui_flow,test_p4_ui_flow,test_p4_ui_touch,test_p3_ui_flow,test_p3_ui_touch
# Full gate (every suite, cold pairs, entry diagnostics with pinned digests, Python references)
.\scripts\verify_p11.ps1
```

New checks in `test_p11_ui_flow.gd`: every new icon kind is listed and draws;
the scene uses the ledger theme and buttons; no drawn icon kind is unknown;
menu summaries visible, full descriptions behind Details with unchanged text,
toggling writes no save; `Menu` sits in the status bar; tab icons and labels;
season icon; saved stock and exact signed change with a direction arrow per
resource; *Needs attention* before the score card; Seal unchanged; score,
Unrest, Legitimacy, risk, season, tax and award chips equal the controller's
exact values; goal, political sentences, Governance and Chronicle text behind
Details, unchanged when shown, kept across tabs, never changing the plan or
sealing; exact Economy need bars; rank pips (0, then 1 after buying
Preparedness); at all four layouts the seven tabs and Menu are at least 58 px
and inside the safe area, Details toggles are full targets, and the
conditions grid does not clip.

Visual inspection: run the game (`godot --path game`) at 1280x590, 1600x900
and 2772x1280 with safe insets, and open Normal, Legacy, the Legacy
challenge, Challenges and Archive.

## Known limits

- Header widths were sized by estimate; at unusual widths the bar drops its
  least needed parts, as described above, rather than clipping.
- Details state is per session and not saved.
- Owner's physical Android playtest accepted the UI; individual physical-device checks were not independently observed.

Visual audit refinement: wider menu action rows with full-width summary below; folded score formula (exact Details still available); more compact People row widths and concise scenario summary. The full touch target heights and all simulation rules remain unchanged.

Release-only export preset bump to version 24 / 0.11.1-p11-ui; no package ID or signing change.

## Owner playtest findings (2026-12-26; separate balance work)

The owner reported a July 1257 town with 384 residents, 13,297 Food, 2,581 Wood, 1,912 Stone, and a projected +302 Food/month. The sustained first run without Legacy talents could yield 424 LP. The owner flagged one-house-per-month behavior under Welcoming immigration, inability to supplement sick workers in jobs/projects, temporary rather than persistent high-tax unrest, weak crises relative to accumulating stockpiles, and score farming after closing immigration. The proposed balance pass should address housing targets, healthy staffing and idle labor, persistent taxation consequences, sustainable resource scarcity and first-run reward pacing. These are playtest findings and proposed scope, not approved formula changes. The UI patch does not change simulation rules. Review balance before implementing M3.
