# P19 Ambitions — verified implementation

Owner approved scope 2026-12-31 04:37 CET (first slice of Decision 016's Ambitions; supplements P18, which stays playable through the Archive). Status: **Stage A verified by Dot** (4 suites, 3420 checks; 240-case exact Python/Godot reference `96bd43e7dc1dd8592e7509fc0113e5bfc9b2763f9a63d8f62c9b2ae5d334e7d5`, provisional pending Stage C retuning). **Stage B (player scene) verified by Dot** (578 P19 UI and 367 P18 UI checks, 329 separate create/reopen checks after Dot's compact-scroll fix for 960×600 ×1.5). **Stage C verified, calibrated and packaged (120 simulations, 87,039 checks, 15 replay pins; owner playtest passed)** — see [Stage C](#stage-c-calibration-replay-and-packaging-preparation).

## Approved rules (as implemented)

- One optional Ambition per run, chosen after the randomized region reveal (Begin) and before the first milestone card; an explicit **No Ambition** option. No region reroll; the decision is irrevocable for the run.
- Four distinct goals, three tiers each. Tier I of every goal is open at first; completing tier *t* of a goal on an eligible scored Normal defeat permanently opens tier *t + 1* of that goal (at most III). Lower open tiers may still be chosen.
- Progress counts only survived sealed months; an overthrown month never counts. Once a target is met the Ambition is complete and secured; later decline changes nothing.
- Reward (provisional): fixed +1 / +2 / +3 LP for tier I / II / III, repeatable, in addition to `floor(score / 100)`, paid once per run record at an eligible Normal defeat (overthrow). Abandonment forfeits reward and unlock; practice earns no LP and no unlock; replay and cold reopen cannot duplicate.
- Same targets and rewards in every region; the selection shows the region's pros and cons and each goal's dependencies and trade-off.
- No new milestone cards, slots, difficulty levels or score bonuses; no change to P18 balance, offers, region draw, score, political or crisis behaviour.

## Exact calibrated targets (`game/domain/p19_ambitions.gd`, `TARGETS`)

| Goal | Month rule | I | II | III |
|---|---|---|---|---|
| Thriving population | streak of fully supplied survived months (P12 *supplied*: food and heating met, no overcrowding) with at least *residents* at the month's opening | 6 months, 60 | 9 months, 100 | 12 months, 150 |
| Sustained local production | streak of fully supplied survived months with at least *worked* job workers at work (P12 *worked*) and no goods imported (Food, Stone, Wood, Planks bought = 0; exports allowed) | 6 months, 30 | 9 months, 45 | 9 months, 65 |
| Profitable net trade | cumulative Market Coin earned less Coin paid (Planks included, counted once); a month that is not fully supplied counts only its loss | 150 Coin | 200 Coin | 350 Coin |
| Recognized specialization | streak of fully supplied survived months sealed with the P18 Primary at the tier or above (4 / 7 / 10 points; cards claimed in a month count for its Seal) | 6 months, tier I | 6 months, tier II | 6 months, tier III |

Any survived month that does not qualify breaks a streak. Buying goods to sell them again pays the import price first, so a round trip cannot build the trade total. These values are **uncalibrated**; Stage C benchmarks them against the P18 adaptive and maximum-Legacy strategies across the six region variants.

## Architecture

- `P19State` extends `P18State` with an `ambition` block (status, family, tier, the founding unlock snapshot, and a carry used only after Chronicle rows fold beyond 240 months). Own format `towngame.p19_slot`, run id `p19-normal`, root `user://towngame/p19` (`normal`, `ambition_trial`, `records`, `profile`). No P1–P18 file is read, written or migrated.
- **Progress is never stored.** `P19Ambitions.progress_of` derives it from the canonical Chronicle rows (`survived`, `supplied`, `population`, `worked`, `trade`, `works`) and the card history; every decode re-validates it.
- The decision is its own generation (`ambition_event`), allowed only at the founding generation before any card commit or Seal, named by its token. Rule: `generation − started = sealed months + card commits + 1` once decided; the town generation follows, so plans frozen earlier are stale. No card draw and no random stream is touched; the P18 simulation is called unchanged.
- Codec v19 (`p19_ambitions`): opening, decision, card commit and Seal generations; each replayed byte for byte; unsealed slots rebuilt from the fixed opening plus decision plus card history.
- Records v19 add `ambition`, `ambition_tier`, `ambition_complete` and `ambition_month`, derived from the terminal slot. Profile v19: each award entry carries `ambition`, `ambition_tier` and `ambition_lp`, with `lp = floor(score / 100) + ambition_lp`. Unlocks are folded only from awards, so a tier can never be earned without the one below; the stored `unlocked` must equal the fold.
- Controller: books cross-check every award against its record, Ambition included. Records without awards, all later than the last award, are re-awarded in run order. This settles an interrupted finalization and restores a dropped profile; purchases lost with a dropped profile are not restored. A run whose founding snapshot exceeds the verified profile's unlocks is refused (fail closed).
- Trust boundary (unchanged from P18): files are checksummed and replayed, not signed; a wholly re-forged consistent history cannot be told from a genuine one.
- **Ambition Trial** (practice): run 18 (River crossroads, sheltered bend; the Guild Charter run), all Tier I open, no talents, records, LP or unlocks. Complete the chosen Tier I before town month 31 (provisional). Suggested plan = P18 `GuildFixture.suggested_plan`; suggested cards = the genuine Guild warm-up history when in hand; restart repeats the same hand. Fresh founding, so no prepared fixture or practice archive change is needed; the P18 practice store is reused for its bounded-recovery behaviour.

## Stage A files (all new; nothing existing changed)

- `game/domain/`: p19_ambitions.gd, p19_state.gd, p19_month.gd
- `game/persistence/`: p19_generation_codec.gd, p19_records_codec.gd, p19_profile_codec.gd
- `game/app/`: p19_run_kind.gd, p19_store_codec.gd, p19_transaction.gd, p19_record_book.gd, p19_profile.gd, p19_month_controller.gd
- `game/tests/`: test_p19_ambitions.gd, test_p19_rules.gd, test_p19_persistence.gd, test_p19_controller.gd, run_p19_reference.gd, reference/p19_ambitions_reference.py
- `scripts/verify_p19.ps1` (adds the four suites and the exact ordered P19 reference to every P18 check; the 14 pins are unchanged; `-StageA` runs only P19 plus the P18 domain/persistence/controller suites)

## Verification status

Stage A verified by Dot (see the status line). Original Stage A commands:

```
.\scripts\verify_p19.ps1 -StageA
.\scripts\verify_p19.ps1
```

The first run must report the `p19 trial route` lines (completion month per Tier I on the genuine route). It must also report the P19 reference digest, to be pinned in `verify_p19.ps1` after Python/Godot agreement.

## Stage B (player scene)

Status: verified by Dot on 2026-12-31: 578 P19 UI and 367 P18 UI checks, 329 separate create/reopen checks; the Trial's Thriving population I completed after 10 Seals (cards at 40 Logging camp, 50 Farm, 60 Logging camp, 70 Rubble footings). The first run found a 960×600 ×1.5 overflow; Dot fixed it with a compact scroll layout in `p19_main_ui.gd`. All final native probes passed.

Entry point: `run/main_scene` is `res://ui/p19_main.tscn` (`ui/p19_main_ui.gd`, a subclass of the P18 scene script; no P18 UI code copied or changed). Texts: `ui/p19_feedback.gd` (pure, views in, text out).

- **Order of a founding.** Region reveal (P16, unchanged) → Begin → the Ambition dialog (`AmbitionOverlay`) → only then the first card dialog. While the Ambition is open the card dialog stays closed, `Choose card` is disabled with the controller's blocker, and the Seal is off with its own hint; the controller refuses cards, rerolls and Seals as before (UI state never decides anything).
- **Ambition dialog.** Region line (label, P16 pros and cons). Four goals, each with its summary, trade-off, a short factual region hint (distinct per goal: food output and drought/epidemic harm; wood/stone output and storm harm; trade capacity and market buyers; favoured card affinities), one Choose button per *unlocked* tier with its exact target and reward, and a line saying how the next tier opens. Explicit **No Ambition** and **Inspect town** (hides the dialog; Overview's `Choose Ambition` reopens it; Back does the same). Every decision asks for confirmation (target, trade-off, reward, "cannot be changed or rerolled") and is shown only after `choose_ambition`/`decline_ambition` saved it with the dialog's token.
- **Overview.** `AmbitionCard`: goal and tier, exact target, derived progress line and pip bar, *Secured in month N* once complete; reward, trade-off and rule under Details. No new monthly control.
- **Chronicle and report.** `ChronicleAmbition`: the progress line plus the newest six counted months (and the completing month) from `get_ambition_timeline()`. The Seal report adds an Ambition row from the outcome's before/after progress.
- **Run end.** The saved award only: `Final score S earned N LP once: M LP from the score + R LP for <goal> <tier> (balance B). <goal> was complete in month X: Tier T+1 of <goal> is now open.` Incomplete or No Ambition say so; a pending award says it is not saved yet. Practice shows no LP. Abandoning (after the first Seal) asks first and names the Ambition it forfeits.
- **Legacy.** `AmbitionTiersCard`: the open tiers per goal from `get_profile_view().ambition_unlocks` (folded from saved awards), the Ambition share of earned LP, and the last run's breakdown.
- **Menus.** Home: Normal (P19), Legacy (P19 profile), Challenges, Archive. Challenges: **Ambition Trial** first (this scene), then the P18 Guild Charter (P18 scene, its own saves) and every earlier challenge in its own scene. Archive: **P18 Normal** first (P18 scene, saves, records and profile unchanged; Back returns to the P19 Archive), then P17 Normal and every earlier settlement, routed exactly as from P18.
- **Ambition Trial.** Tier I only, marked practice. Only *Thriving population I* is marked suggested; the suggested plan button and the suggested card (dialog line and face note) are offered **only when Thriving population I was chosen**; any other goal says it has no tuned route (Stage A route logs: the generic route does not complete Trade or Specialization within 30 months, so nothing promises them). Restart challenge on Overview and on the card dialog (asks first; same region and hands; the Ambition opens again). No Ambition ends the attempt as failed.

Changed existing files (narrow entry-point dispatch only): `game/project.godot` (`run/main_scene`), and the exact `main_scene` assertion in `test_p2_ui_flow` … `test_p18_ui_flow` (17 suites; same exact equality, new path; nothing else in them changed). The project description still names P18 (left for Stage C packaging; `test_p2_ui_flow` checks it).

New tests: `tests/test_p19_ui_flow.gd` (extends the P18 UI suite for its touch helpers), `tests/p19_cold_reopen.gd` (create leaves P19 Normal's Ambition open and seals three Trial months; reopen decides it once; real round trip P19 Archive → P18 Normal → Android Back), `tests/p19_layout_probe.gd` (1280×590, 1600×900, 2772×1280 ×2.166 with insets 48,20,60,24, and 960×600 ×1.5 `--cards-only`). `scripts/verify_p19.ps1`: adds the cold pair `cold-p19` after `cold-p18` (P19 file, card, offer, report and Ambition lines must match across processes, 5 per slot), the P19 native probe, the Trial route line, `-StageB`, and raises the minimum suite count to 70. Every earlier check and the 14 pins are unchanged.

Run in order (Dot):

```
.\scripts\verify_p19.ps1 -StageB
.\scripts\verify_p19.ps1
.\scripts\verify_p19.ps1 -Native -Only test_p19_ui_flow
```

The first must print `test_p19_ui_flow Ambition Trial route: seals=… -> {… "status":"complete" …}` and the `p19 route trial:` line of `cold-p19-create`.

Not covered: Android hardware, IME and real touch; the visual quality of the screenshots (listed by the probe for review); Chronicle folding past 240 months on the Chronicle page; balance (no retuning in Stage B).

## Stage C (calibration, replay and packaging preparation)

Status: source written 2026-12-31 without an engine or shell (restricted tools); **nothing in this section has been run, and no result, digest or rate below is claimed.** `TARGETS` and `REWARD_LP` are unchanged: per the owner, no target is tuned before Dot has run the calibration and reviewed its results.

### Calibration (`game/tests/run_p19_calibration.gd`)

Real resolvers only (P18 cards and months, P19 slot, decision and derived progress); no save, no storage, no mocked outcome. The script only reads `TARGETS` and `REWARD_LP`.

- **Regions.** The first two run numbers of each of the six region variants, scanning 1..999 in order (as `run_p18_calibration.gd`). The first uses the default seed 1250, the second is reseeded 1300 (the same reseeding as the P18 calibration). Serial 1 (the first run of every profile) is always included.
- **Players.** The P18 calibration player is copied verbatim; the only differences are the resolver passed in and the marked goal deltas. Controls (fresh Legacy): `naive`, `taxfarm`, `roundtrip` (buy Stone in odd months and sell it all in even months; the trade cheese), `dumping` (sell Food and Wood down to nothing every month). Players, each with fresh and maxed Legacy (maxed: talents 5, Progression 3, every tier III open): `adaptive` (P18 adaptive; maxed = P18 `max_legacy`), `goal_thriving` (adaptive plus safety imports up to three months of food and two of winter wood), `goal_local` (adaptive with 20 % more food and 15 % more wood workers and never an import order), `goal_trade` (P18 `trade`), `goal_spec` (P18 `spec_<the region's first favoured identity>`).
- **One run, every target.** Each run is a P19 slot with No Ambition, played to its natural end (an overthrow) or `--months` (reported `capped`, never awarded). No artificial ending: completing an Ambition does not stop a run. All 12 targets are evaluated on its sealed months with `P19Ambitions.step`, the same function the slot's derived progress uses.
- **Correctness of that shortcut and of parity.** *Pair*: the P18 slot of the same run and strategy, in lockstep (first serial of each region, every style and Legacy by default). The hands and picks, plans, month records, scores, milestones and streams must be the same every month, and so must every state field except the identity and the decision's generation (every `--every` months and at the end), followed by the same status, score, defeat month and card history. *Companion*: for goal players, the P19 slot with its own Ambition chosen (tier I fresh, III maxed) in lockstep. Its normalized state must equal the declined slot's and its Seal report's progress must equal the evaluation every month, and its record fields must match at the end. *Derived*: at the end of every unfolded run, `progress_of` over the whole canonical history must equal the evaluation for all 12 targets. Any difference is a failure.
- **Report.** One JSON line per run: region, seed, style, Legacy, status, capped, survived months, score, base LP, peak, population, Primary and tier, cards, supplied months, shortage months, net trade, the completion month and best streak/total for every family and tier, pair and companion results. Per style and Legacy: base LP stats and distribution, survival, per-region base LP; for each family and tier, achieved and eligible counts, completion-month stats and per-region achieved counts; LP when choosing the player's own goal at each tier (adaptive and controls: each family's Tier I), as Ambition LP and total; and a fresh first-run line against the 5 LP first-rank cost. The output ends with `p19 calibration summary pairs= identical= companions= agree= evaluated= derived= regions=`, the result digest (timing lines excluded) and `p19 calibration: N runs, F failures`.
- **Default size.** 168 runs (48 control, 120 player), 84 P18 pairs and 48 companions, each up to 240 months. `--serials=1` halves it. `--styles=…` and `--legacy=…` select subsets.

### P19 replay diagnostic (`game/app/p19_replay_diagnostic.gd`)

In memory and played twice. It has two routes. *Parity*: P19 Normal run 1 with No Ambition next to P18 run 1 for 18 months, using the P18 diagnostic's card policy and default plans. Before the decision a Seal, the first card and a stale decision token are refused; after it a repeated or second decision and the founding card token are refused. Every month the same hands, records, score, milestones and state (identity and decision generation excepted) are required, with no Ambition progress. *Trial*: run 18 with Thriving population I, Guild warm-up cards when in hand and the suggested plan. It must be secured before month 31, then two more Seals must not change it; each Seal's reported progress equals the derived progress and one `step`, and the record fields earn +1 LP. The decision, early card commits and sampled Seals round-trip the P19 codec. `PINNED_SHA256` is now pinned to 988cfb0be44c25dab2879c15d928880135fbb0fdea1ffa1fe4e1d504a3c79ec2 after independent reproduction; status must read MATCH.

- Entry point: `p19_main_ui.gd` `_ready` runs the inherited P18 `_ready` first (P4–P18 diagnostics printed exactly as before, with their exit code), then prints `towngame P19 ambitions replay diagnostic: {…}`. A P19 failure sets exit code 1; nothing turns an earlier failure into a pass. Debug page: a `P19 ambitions replay` card (`P19ReplayRun`, `P19ReplayStatus`) after the P18 card. No P18 file was changed.
- `game/tests/run_p19_replay_candidate.gd` runs the same diagnostic in its own process. `verify_p19.ps1` requires the entry-point and separate-process digests to be equal and prints `P19 ambitions replay digest candidate …`; `-P19ReplayPin <sha>` additionally requires a reviewed digest. The 14 existing pins and their checks are unchanged.

### Packaging and verification

- `game/export_presets.cfg` Android: `version/code=36`, `version/name="0.19.0-p19"`, `export_path="build/android/TownGame-P19-v0.19.0-debug.apk"`. ARM64 only, signed, no permissions, the same package name, the Guild checkpoint still included (P18 Archive). Keystore fields stay empty, so signing uses the existing setup. Landscape (`window/handheld/orientation=0`) unchanged.
- `game/project.godot` description now starts `TownGame P19 Ambitions: …` and still contains `TownGame P18 Settlement Specialization` (the `test_p2_ui_flow` assertion is unchanged).
- `verify_p19.ps1` checks these as text on every run. Windows and signed Android debug exports passed packaged replay and fixture checks and are installed on Cukipuki. Owner confirmed Ambition Trial and Debug MATCH on 2026-12-31.

### Stage C files

- New: `game/tests/run_p19_calibration.gd`, `game/app/p19_replay_diagnostic.gd`, `game/tests/run_p19_replay_candidate.gd`.
- Changed: `game/ui/p19_main_ui.gd` (entry `_ready`, Debug card; Dot's compact scroll fix untouched), `game/tests/test_p19_ui_flow.gd` (+4 checks: the Debug card, its not-run status, the P18 card kept), `game/tests/p19_layout_probe.gd` (`P19ReplayCard` added to the fit list), `scripts/verify_p19.ps1`, `game/export_presets.cfg`, `game/project.godot` (description only), this document, `game/README.md`, `docs/DEVELOPMENT_ROADMAP.md`, `docs/DESIGN_INDEX.md`.
- Unchanged: every P1–P18 file, test and pin; the P19 domain, persistence, controller and their suites; `TARGETS` and `REWARD_LP`.

### Commands (Dot, disposable data; in order)

```
.\scripts\verify_p19.ps1 -StageC
.\scripts\verify_p19.ps1 -CalibrateP19 -P19CalibrationRepeat -Only test_p19_ambitions
.\scripts\verify_p19.ps1
.\scripts\verify_p19.ps1 -Native
```

Quicker calibration first pass, if the full one is too slow: `.\scripts\verify_p19.ps1 -CalibrateP19 -Only test_p19_ambitions -P19CalibrationArgs '--serials=1'`.

### After the run (owner review, then tuning)

- Review the `p19 tiers`, `p19 lp` and `p19 first-run` lines against the goals: a first run plausibly earns about one first-rank node (5 LP), no easy farming (`roundtrip` and `dumping` should not complete trade), no passive scaling (compare maxed against fresh), and a plausible regional spread. Only then retune `TARGETS`/`REWARD_LP`. Any change to them invalidates the Stage A reference digest (`96bd43e7…`, still unpinned) and the P19 replay candidate.
- Pin order after the final targets: (1) the P19 Python/Godot reference digest in `verify_p19.ps1`; (2) `PINNED_SHA256` in `p19_replay_diagnostic.gd` and the entry check, from a digest reproduced by two processes. Never pin a digest this script printed only once.
- Not covered: Android hardware and timing, physical acceptance, exported artifacts and their hashes.

### Calibration decision (Dot, 2026-12-31)
First pass: 84 natural-defeat runs, all 84 P18 pairs identical, 48 chosen companions agree, 1008/1008 rederived targets match (digest `673042c452d36f3f2ae22d96ad2d159dc0de654bed9c11152f355c03e4865ef5`). Fresh adaptive mean 8 base LP. No round-trip trade control achieved tier I; dumping sacrificed two base LP on average. Local III was unattained even by the max-Legacy local strategy (best 7,7,7,11,9,9 months at 65 workers). Trade-oriented fresh completed I 4/6, maxed 5/6, neither completed II or III. Revised Local III to 9 consecutive months at 65 workers, Trade II/III to 200/350 Coin (I remains 150). All other goals and rewards unchanged. Targets are the same in every region; no P18 balance, score, or simulation adjustments. Retest: 36 natural defeats, 36 exact P18 pairs, 24/24 chosen companions and 432/432 derived targets agree, digest fa49fd4c9a75c0936c7dd1e78683aeb0c7d75ba1db03e6d37ed6c15f326f5df7. Local III fresh 1/6, maxed 3/6. Trade II targeted maxed 3/6; Trade III achieved by productive local/export strategy in 4/6 maxed runs. Dumping achieves net trade goals but sacrifices base LP; first-run tier I reward does not outweigh that sacrifice. Round-trip still 0/6 across all tiers. Revised independent reference 79f48f41b330f08768f258b965d5e197a6c883f6125af16efb2dde116ac313d0; both independent replay processes agree 988cfb0be44c25dab2879c15d928880135fbb0fdea1ffa1fe4e1d504a3c79ec2. All four native P19 probes passed (1811 checks). Full staged and installed checkout regression passed: 75,789 suite checks, 1,418 cold checks, 9,832 native checks (87,039 total), 15 replay pins. Owner confirmed Ambition Trial and Debug MATCH (988cfb0b) on 2026-12-31.
