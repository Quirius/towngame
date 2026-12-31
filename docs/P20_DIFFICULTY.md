# P20 Difficulty and Progressive Onboarding — Stage A

Owner approved scope 2026-12-31 16:03 CET (a slice of [Decision 016](TOWNGAME_DESIGN.md#decision-016--ambitions-difficulty--run-setup) "Run setup order", "Difficulty and Challenge Tier" and "Progressive onboarding"; supplements [P19](P19_AMBITIONS.md), which stays playable in the Archive). Status: **Stages A and B verified; Stage C balance and two independent replay candidates verified.** Staging and installed-checkout regression, exports and package validation passed; owner confirmed Proving Ground completion and Debug MATCH on 2026-12-31 at 23:20 CET.

## Approved scope (as specified)

- A fresh **P20 Normal** settlement with its own saves, records, Legacy profile and practice challenge (`user://towngame/p20`). P19 and every earlier settlement stay playable through the Archive; nothing earlier is read, written or migrated.
- A new player starts Normal with **no difficulty and no Ambition screen**. Two permanent, free achievement gates (never LP purchases):
  - **Ambitions** — a completed, scored run (an eligible overthrow; not abandoned, not practice) whose score alone earns at least **5 LP** (`floor(score / 100) >= 5`).
  - **Hard** — a completed Ambition at an eligible scored overthrow (Tier I is every family's first tier, so any completion includes it).
- Founding order once unlocked: **difficulty** (Normal or Hard) → **random region** reveal → optional **P19 Ambition** → opening card. Locked screens are hidden; Legacy Achievements show each gate's requirement and state.
- The difficulty is locked for the run and saved in the slot, the record, the award and the Chronicle rows (their pressure).
- **Normal is exactly P19** for the equivalent workflow: economy, politics, crises, cards, random streams, score, LP and Ambitions.
- **Hard** (provisional): about +25 % effective World Pressure; moderately more Unrest and Legitimacy loss from existing negative causes only (+15 %); score ×1.5; same Ambition goals, tiers and fixed rewards.
- A guided, isolated practice challenge (**Proving Ground**) that exercises both gates' screens and Hard; no real profile effect; fast restarts and reopens; older attempts archived, never deleted.

## Rules (exact, provisional; one home: `game/domain/p20_difficulty.gd`)

| Rule | Normal | Hard |
|---|---|---|
| Effective World Pressure of month p (P8/P12 `p` = months since March 1250) | `p` | `floor(5p / 4)` = `p + floor(p / 4)` |
| Unrest rise of a month (`rise = after − before` of the P15 projection) | — | `+ round_half_up(rise × 15 / 100)`, Unrest ≤ 100; if the month's target is below 80, Unrest is never lifted above `max(after, 79)` |
| Legitimacy lost (`loss = before + gain − after`) | — | `− round_half_up(loss × 15 / 100)`, Legitimacy ≥ 0 |
| Overthrow risk | P7 `risk_bp` | P7 `risk_bp` of the Hard values (0 below Unrest 80, at most 50 %) |
| Final score | Chronicle total | `floor(total × 3 / 2)` |
| LP | `floor(final / 100)` + fixed Ambition reward (never multiplied) | same |

- **Pressure.** Computed only from the month index (`pressure_at(level, index)`), never from an earlier effective value, so it cannot be applied twice; monotonic; equal to Normal for p ≤ 3. Every reader of the pressure uses it (`game/domain/p20_pressure.gd`): crisis chance, severity and duration of the next month; the effect fixed at a crisis's start; the duration range validated for an active crisis; the month's crisis modifiers; the market's crisis price and supply (through the kept %); the outlook; and each Chronicle row's `pressure` and the crisis record's `pressure_next`. The P12 curves, caps (chance 60 %, severe 85 %, extreme 70 %, harsh and late steps, duration extras) and escalation order are unchanged; on Hard they are reached 25 % sooner.
- **Politics.** Applied to the month's own P15 projection before the one political roll (the same draw). A month without a rise or a loss is exactly P15's: falls, the +1 Legitimacy gain and the lingering-hardship recovery are untouched, and nothing passive is added. Rounding: rises or losses of 1–3 add nothing, 4–9 add 1, 10–12 add 2 (the P7 rise is at most 10 a month).
- **Score.** Only survived months score (P12); the factor applies once, to the run total. The P12 rows keep `multiplier_bp = 10000`.
- **Gates.** Folded from the award ledger in run order: an award may name an Ambition only after an earlier award opened the Ambitions, and a Hard run only after an earlier award opened Hard; both are permanent (`ambitions_by`, `hard_by` record the run that opened them).

## Findings and choices to review (surfaced, not resolved silently)

1. **"In addition to the existing World Pressure multiplier."** Since P12 the score has no pressure multiplier: P10's `10000 + 100 × min(100, pressure)` and its cap do not apply to P12–P19 rows (`multiplier_bp` is fixed at 10000). Decision 016's Challenge Tier reward is not implemented. So the existing multiplier is ×1.0, Hard ×1.5 is the only multiplier, and the P10 cap is untouched because nothing reads it.
2. **"BASE LP from score alone"** is read as the award's score LP, `floor(score / 100)`, excluding the Ambition reward. Whether that is the base or the Hard final score is moot: a Hard run is impossible before the Ambitions gate.
3. **"Completed scored Normal run" for the Ambitions gate and "eligible scored defeat" for Hard** are read as non-practice, non-abandoned overthrows. The Hard gate run is necessarily Normal (Hard is locked until then).
4. **Hard political rounding** is stateless round-half-up per month, so small changes add nothing and the average effect is below 15 %. An exact 15 % would need a persisted remainder per value; Stage C may choose either from the calibration.
5. **Proving Ground route on Hard** is the P19 Ambition Trial's genuine route (run 18, Guild warm-up cards, suggested plan; 10 Seals on Normal). Whether it still completes before month 31 on Hard is asserted by a test as a route sentinel and is not yet known.
6. **Decision 008** ("Meta-progression should not simply reduce World Pressure by a permanent percentage") concerns meta-progression, not a chosen difficulty; Hard's +25 % is read as compatible.

## Architecture (all new files; nothing existing changed)

- **State** (`p20_state.gd`): `P20State` extends `P19State` with a `difficulty` block `{level: normal|hard|pending, rules: p20_difficulty_v1, unlocked: {ambitions, hard}}` (the founding gate snapshot). Own format `towngame.p20_slot`, run id `p20-normal`.
  - Founding: Hard open → `pending` (its own commit, first); Hard locked → `normal` with no commit. Ambitions open → P19 `pending`; locked → `declined` with all Tier I and no commit.
  - Generation rule: `generation − started = sealed + card commits + ambition commit + difficulty commit` (each decision counts only when it was offered); the town generation counts the same.
  - `validate()` adds: the block's form (Hard only when open at founding; Hard never open without the Ambitions), locked Ambitions declined, the order (difficulty before Ambition, cards and Seals), active crises at the run's level, and every visible row's and the crisis record's pressure at the run's level.
- **Resolver** (`p20_month.gd`):
  - Normal calls P19Month unchanged (simulation, forecast, Seal, cards, Ambition decision).
  - Hard runs `_simulate`/`_seal`, step-for-step copies of `P18Month.simulate` + `P16Month.simulate` and `P18Month.resolve` + P19's Ambition carry. The only differences (marked `Hard:`) are the quotes, crisis modifiers, political month, crisis transition and row pressure. Called at `normal` they must equal P19's byte for byte (tested).
  - Decisions: `select_difficulty` (token = slot generation; stale, repeated, late, locked or unknown levels refused) and `select_ambition` (P19's, refused while the difficulty is pending or with the Ambitions locked).
  - `rebuild_unsealed` replays the opening, difficulty, Ambition and cards.
- **Persistence:**
  - `p20_generation_codec.gd` (v20, kind `p20_difficulty`): opening, difficulty, Ambition, Seal and card generations, each replayed byte for byte; unsealed slots rebuilt.
  - `p20_records_codec.gd` (v20): the P19 record plus `difficulty` and `base_score`, with `score = final_score(difficulty, base_score)`; the P18/P19 bounds apply to the base.
  - `p20_profile_codec.gd` (v20): awards add `difficulty` and `base_score`; `lp = floor(score / 100) + ambition_lp`; `unlocked` (tiers) and `achievements` are folded from awards and must equal the stored values.
  - P1–P19 files are unsupported here and P20 files there.
- **App:**
  - `p20_run_kind.gd` and `p20_transaction.gd` (`commit_difficulty`, the same write/retry/discard/reconcile path as the Seal), `p20_store_codec.gd` (memo), `p20_record_book.gd`, `p20_profile.gd` (`achievements()`, `gates()`).
  - `p20_month_controller.gd`, slots `normal` and `difficulty_trial`. Books are cross-checked on every load, difficulty and base score included; records without awards are re-awarded in run order, which restores the achievements. A founding snapshot above the verified profile (tiers or gates) fails closed. New-run preparation takes the gates from the verified profile only.
- **Trust boundary** (unchanged from P18/P19): files are checksummed and replayed, not signed; a wholly re-forged consistent history cannot be told from a genuine one.

## Controller API for Stage B

- Difficulty: `has_pending_difficulty()`, `difficulty_blocker()`, `get_difficulty_view()` (level, applied, pending, gates, effective and base pressure, score factor, base and final score; `options`, `token` and `blocker` only while pending), `choose_difficulty(token, level)`, `get_difficulty_outcome()`, `get_difficulty_errors()`.
- Order: `acknowledge_region()` refused while the difficulty is pending; `ambition_blocker()` / `card_blocker()` / `can_seal()` / `seal()` gate on it. `get_ambition_view()["locked"]` marks a run founded without the Ambitions (no `options`).
- Views at the run's level: `get_world_pressure()` (+ `base_pressure`, `difficulty`), `get_crisis_views()`, `get_last_crisis_views()`, `get_market_view()`, `get_political_forecast()` (+ `hard_unrest`, `hard_legitimacy`), `get_political_breakdown()`, `get_last_political_breakdown()`, `get_committed_comparison()`, `get_score_view()` (+ `final`, `base_total`, `score_bp`; `lp` from the final score), `get_final_score()`, `get_award_preview()`. Seal outcomes carry `difficulty: {level, pressure, effective, unrest_extra, legitimacy_extra, score_bp, base_total, final_score}`.
- Legacy: `get_profile_view()["achievements"]` and `["achievement_list"]` (each gate: label, unlocked, by run, requirement).
- Proving Ground (`difficulty_trial`):
  - Run 18 with both gates open and all Tier I; no talents, record, LP or achievement; the P18 practice store archives older attempts in `verified_history`.
  - `get_trial_view()` has three objectives: choose Hard, choose a Tier I Ambition (Thriving population I suggested), secure it before month 31. Its status: active, complete, failed (Normal, No Ambition or the deadline) or overthrown. The real gates' requirements are shown for information.
  - Restart: `restart_challenge(token)`. Inherited P19 helpers: the suggested card hint and the suggested plan.

## Stage A files

- `game/domain/`: p20_difficulty.gd, p20_pressure.gd, p20_state.gd, p20_month.gd
- `game/persistence/`: p20_generation_codec.gd, p20_records_codec.gd, p20_profile_codec.gd
- `game/app/`: p20_run_kind.gd, p20_store_codec.gd, p20_transaction.gd, p20_record_book.gd, p20_profile.gd, p20_month_controller.gd
- `game/tests/`: test_p20_difficulty.gd, test_p20_rules.gd, test_p20_persistence.gd, test_p20_controller.gd, run_p20_reference.gd, reference/p20_difficulty_reference.py
- `docs/P20_DIFFICULTY.md` (this file). No existing file, test, pin or script was changed; `DESIGN_INDEX.md`, `DEVELOPMENT_ROADMAP.md`, `status.md` and `game/README.md` are left for packaging.

## Stage A verification (passed)

From the checkout root, on disposable user data (the existing script globs every `tests/test_*.gd`, so the full run also picks up the four P20 suites):

```
.\scripts\verify_p19.ps1 -Only test_p20_difficulty,test_p20_rules,test_p20_persistence,test_p20_controller
.\scripts\verify_p19.ps1 -StageA
.\scripts\verify_p19.ps1
```

Reference (compare the exact ordered lines and the final digest, then pin it in Stage C):

```
godot --headless --path game --script res://tests/run_p20_reference.gd
python -I game/tests/reference/p20_difficulty_reference.py --quiet
```

Lines to report: `test_p20_rules: copied seal …`, `test_p20_rules: hard run …`, `p20 trial route …`, `p20 trial timing …`.

## Stage B — the player scene (written 2026-12-31, not run)

Stage A was verified independently (4 suites, 538 checks, 0 failures; reference `8ad05c95…de40c`; the Proving Ground route completes at 10 Seals with logging_camp, farm, logging_camp, rubble_footings on Hard and Thriving population I). Stage B was written without an engine or a shell, so no Stage B check, layout or timing is claimed here; Dot runs them on disposable data.

### Player flow (`ui/p20_main.tscn`, `ui/p20_main_ui.gd`, a subclass of the P19 scene script; texts in `ui/p20_feedback.gd`)

- **Order.** Hard open at founding: one full-screen **difficulty dialog** (Normal, Hard, each with its exact rules from `P20Difficulty.options()`) before anything else. The region card stays hidden, and the Ambition, the cards and the Seal stay off until it is decided. There is no Inspect town (no bypass); *Back to menu*, Android Back, a pause or a close leave the choice open with the same token. Each choice asks first and is shown only once `choose_difficulty` has saved it. The decision line then shows on the region card; then come the region reveal (Begin), the P19 Ambition and the opening card, as before.
- **Locked gates are hidden.** With Hard closed there is no dialog, no Normal/Hard chip and no Chronicle difficulty card. With the Ambitions closed there is no Ambition dialog, Overview card, Chronicle card or Ambition-tier card on Legacy. A fresh profile therefore sees the region and the cards exactly as before.
- **Errors.** A failed or uncertain difficulty write hides the dialog behind the existing save banner (Retry / Discard / Check). Retry saves the same decision once; after a discard the dialog returns.
- **Hard on the pages (compact).** A `Hard · score ×1.5` chip (or `Normal`) under the score headline, shown only once the run had the choice. On Hard:
  - The score line reads `Score B → final F (Hard ×1.5) · run N · L LP if it ended now`, with L = floor(F / 100).
  - The World Pressure chip shows the effective and base value.
  - A `Hard: +u Unrest, -l Legitimacy` chip (with a Details sentence) appears only in a month where Hard adds something; the Unrest and Legitimacy chips already include it.
  - The report has a Difficulty row, the Chronicle a Difficulty card (total → final, ×1.5 once at the end), and the title a `HARD` tag.
- **Score.** Only the difficulty factor is shown (Normal ×1, Hard ×1.5), applied once to the run total by the controller (`final_score`). No World Pressure score multiplier is shown or reintroduced; Chronicle rows keep `multiplier_bp = 10000`.
- **Run end and records.**
  - Hard titles read `Overthrown · final score F (base B ×1.5)`.
  - The award line names the base score, the factor and the final score, then the LP from the final score and the fixed Ambition reward separately (`fixed, never multiplied`), plus any achievement this award opened.
  - Each record line names its difficulty (Hard: `base B → final F points`).
  - The Legacy last-run line names the difficulty too.
- **Legacy Achievements** (new card on the P20 Legacy screen). Each gate shows:
  - its exact requirement;
  - its progress while locked (Ambitions: the best score LP so far of 5; Hard: "Ambitions open first" or "No Ambition completed yet");
  - once open, the run that opened it.
  Both are free and permanent and come from the verified profile only (`get_profile_view()["achievement_list"]`); practice never counts.
- **Menus.**
  - Home: Normal (P20), Legacy (P20 profile), Challenges (17), Archive (15).
  - Challenges: the **Proving Ground** first (this scene), then P19's list unchanged (the Ambition Trial in the P19 scene, the Guild Charter in the P18 scene, and every earlier challenge in its own scene).
  - Archive: **P19 Normal** first (P19 scene, saves and profile, Back returns to the P20 Archive), then P18 Normal and the earlier settlements.
- **Proving Ground** (`difficulty_trial`).
  - Both screens are open in practice only. The dialog marks Hard as suggested and Normal as failing.
  - The practice card shows three objectives (Done / To do), the real gates' requirements for information, the route line (Hard and Thriving population I only), *Prepare suggested plan* before each Seal and *Restart challenge*. The card dialog names the suggested card and offers *Restart challenge*.
  - There is no real LP, record, tier or achievement. Older attempts are archived by the P18 practice store, never deleted.

### Entry point

`run/main_scene` is `res://ui/p20_main.tscn`. In Stage B, the P20 scene did not override `_ready`, so `--towngame-replay-diagnostic` ran P19's diagnostic unchanged (all 15 earlier lines and pins). Stage C2 adds the compact P20 line as the 16th and stages code 37 (see below).

### Files

- New:
  - `game/ui/p20_main.tscn`, `game/ui/p20_main_ui.gd`, `game/ui/p20_feedback.gd`
  - `game/tests/test_p20_ui_flow.gd`, `game/tests/p20_cold_reopen.gd`, `game/tests/p20_layout_probe.gd`
  - `scripts/verify_p20.ps1`
- Changed (entry-point dispatch only, as P19 did):
  - `game/project.godot` (`run/main_scene`)
  - the exact `main_scene` assertion line in `test_p2_ui_flow` … `test_p19_ui_flow` (18 suites): the same exact equality with the new path; nothing else in them changed.
- Not changed: P1–P19 scenes, scripts, tests, cold pairs, probes, pins and references; the Stage A P20 core (no core edit was needed); `verify_p19.ps1`.

### Stage B tests (verified)

- `test_p20_ui_flow`:
  - the entry and the P20 root;
  - menus, the consolidated Challenges list and the Archive;
  - routes to P19 Normal, the Ambition Trial, P18 and P17, and Back;
  - the three gate states: both closed, the Ambitions only, both open;
  - the difficulty dialog: refusals, Back, Android Back, pause and resume, cold reopen with the same token, cancel, the confirmation, saved before shown, irrevocable;
  - region → Ambition → cards ordering;
  - Hard on Overview, pressure, politics, the report and the Chronicle (rows ×1.0, Hard pressure);
  - abandonment;
  - a failed difficulty write retried, and one discarded;
  - a genuine Normal run 2 completing Thriving population I (award breakdown, the Hard achievement notice, one record and one award, the same after a cold reopen, Legacy, the next run's dialog);
  - a genuine Hard run 3 (final = floor(base × 3 / 2) once, base = sum of the unmultiplied monthly points, records and Chronicle);
  - the Proving Ground through the pages: Normal fails; Restart from Overview and from the card dialog with the same hand, archived; the route sentinel of 10 Seals and the Stage A cards; No Ambition fails; nothing real; six restarts and a menu cold reopen timed;
  - the dialog layout at 1280×590, 1600×900, 2772×1280 ×2.166 with insets, and 960×600 ×1.5.
- `p20_cold_reopen` (separate processes, real `user://towngame/p20` on disposable data):
  - a fresh Normal with no gate screen (one Seal, then a second after the reopen);
  - the Proving Ground difficulty left open across processes with the same token, decided once, then a Hard month;
  - a real P20 → P19 Normal → Android Back round trip;
  - every P4–P19 file byte-identical.
- `p20_layout_probe`: the native probe at the four sizes, with both gates opened from two settled records in its throwaway root.

### Commands (from the checkout root, disposable data)

```
.\scripts\verify_p20.ps1                 # Stage B: P20 UI + Stage A suites, P19/P18 UI parity, cold p18 -> p19 -> p20, entry diagnostic (16 MATCH lines after C2)
.\scripts\verify_p20.ps1 -Native         # plus the P19 and P20 native layout probes (needs a GPU window)
.\scripts\verify_p20_full.ps1 -Native    # full regression, cold checks, references and all 16 replay pins
```

### Open points for review

1. The cross-process cold pair exercises the real-profile difficulty dialog only through the Proving Ground. A fresh real profile has both gates closed, and seeding records into the real root would replace the fresh-profile path. The real-profile dialog is covered in-process (seeded records, reconciled into the verified profile, a new controller and scene per reopen).
2. `_reward_p20` relies on a genuine Normal run 2 completing Thriving population I within 60 grow months with the Guild warm-up cards and the suggested plan, as P19's run 1 did within 40. If it does not, the check fails with that label; it is not weakened.
3. The route sentinel in the UI test asserts the Stage A route (10 Seals, the same four cards) through the pages. A mismatch would mean the page route differs from the controller route.

## Stage C (in progress)

- Calibration on the six regions, fresh and maxed Legacy, adaptive and exploit controls, comparing Normal and Hard like for like, with Hard not an easy LP farm.
- The Proving Ground route on Hard, the P20 replay and its pin in the entry diagnostic, packaging (version code 37, project description, presets), and native checks.

### Stage B and C1 evidence (reported by Dot; not re-run here)

- Stage B passed: 2,265 focused checks, 466 cold checks, the 15 earlier replay pins, 1,811 native P19 checks and 2,060 native P20 checks.
- C1 smoke calibration (48 runs): every natural defeat was genuine and 576/576 derived goals agreed. The 24 failed Normal record comparisons came only from the founding difficulty decision, which adds one generation. The comparator was corrected in the calibration and the replay; 18/18 locked Normal runs are identical. The corrected full calibration results are recorded below.
- Smoke calibration observation: adaptive fresh Hard runs were 21.5 % shorter with 29 % more LP; maxed runs were 14.3 % shorter with 36.5 % more LP. Effective pressure is about ×1.24, and the rounded political effects were observed.
- The full replay candidate (`app/p20_replay_diagnostic.gd`, unchanged in C2) matched digest `c1973c8c90cdb366a0630cf93cca36eb3aa5299f1ab8de63866a4aff093c9bc5` (411 lines) in two independent processes. In that run, the ladder opened the Ambitions by run 1 and Hard by run 2, Hard run 3 completed, and the Proving Ground was secured after 10 Seals. Two replays took 252–260 s while the smoke calibration was also running, which is too slow for player Debug. The full candidate source stays unpinned; the full verifier independently checks its reviewed external pin.

### Stage C2 — compact player diagnostic and packaging (written 2026-12-31, not run)

The compact replay was reproduced in two independent processes and pinned; final suite and packaging validation follow.

- **Compact P20 diagnostic** (`game/app/p20_compact_diagnostic.gd`, new):
  - It wraps the full candidate's real `play_trial` route, called unchanged. It plays twice in memory: no controller, storage or user data.
  - The route: Normal is shown to be choosable, then Hard is chosen, then Thriving population I. Then the genuine Guild warm-up cards and the suggested plan. Every generation is encoded by the real P20 codec, and play continues from the decoded slot. The route has `EXPECTED_SEALS` = 10 Seals until the Ambition is secured, then 2 more.
  - On top of `play_trial`'s checks, every sealed month must:
    - follow the previous month;
    - report the effective World Pressure `p + floor(p / 4)` of that month's base pressure;
    - carry the final score `floor(total × 3 / 2)`.
  - The Hard political extras are counted.
  - Digest: SHA-256 of the trial lines plus one `compact-summary` line.
  - `PINNED_SHA256` is set to the independently reproduced digest `791ad8cedc73246c3da087dd9810507deac8348cfdd6243848cf1606532f6968`.
  - Status lines:
    - `P20 difficulty replay: MATCH (xxxxxxxx)`
    - `SELF-MATCH (xxxxxxxx, not pinned)`
    - `FAIL (<errors>)`
    - `FAIL (independent runs differ)`
    - `FAIL (Proving Ground route: <level>, <n> + <m> Seals, expected hard, 10 + 2)`
    - `FAIL (xxxxxxxx, expected yyyyyyyy)`
  - Summary `run_kind`: `p20_compact`.
- **Separate process**: `game/tests/run_p20_compact_candidate.gd` (new). It prints the summary JSON, then these lines:
  - `p20 compact candidate status …`
  - `p20 compact candidate digest <64 hex>`
  - `p20 compact candidate lines <n> months 12`
  - `p20 compact candidate timing ms=…`

  It exits 1 unless the result is ok, complete and agreed.
- **Entry point** (`game/ui/p20_main_ui.gd`): `_ready` calls P19's `super._ready()` first (P4–P19, the 15 lines unchanged, with their quit code). Then it prints the 16th line, `towngame P20 difficulty replay diagnostic: {…}`. A P20 failure sets exit code 1, and nothing turns an earlier failure into a pass. A normal startup does no diagnostic work.
- **Debug**: a new `P20ReplayCard` sits after the P19 card, with the button `P20 difficulty replay` (`P20ReplayRun`) and the status `P20ReplayStatus`, which reads "P20 difficulty replay: not run" until pressed. A press:
  - disables the button;
  - shows "running" and runs the compact replay once;
  - updates only its own status line (no page refresh).

  The earlier Debug cards are unchanged. No user data is read or written. The full candidate never runs from Debug.
- **Tests**:
  - `test_p20_ui_flow` (`_both_p20`) checks:
    - the card, the label and the not-run status;
    - the P19 and P18 cards are kept;
    - one press gives the replay's own status, ok/complete/agree/route, 12 months and Hard;
    - the button is re-enabled;
    - no save, record or award is written and the run is untouched;
    - three synthetic `format_status` cases (SELF-MATCH, pinned mismatch, incomplete).
  - `p20_layout_probe` adds `P20ReplayCard` to the page-fit list.
- **Packaging (staged, not exported)**: `export_presets.cfg` Android uses `version/code=37`, `version/name="0.20.0-p20"` and `export_path="build/android/TownGame-P20-v0.20.0-debug.apk"`. Package name, ARM64-only, signing (empty keystore fields: the existing setup), permissions, Guild checkpoint include and landscape are unchanged. `project.godot` `config/description` names P20 on P19 on P18.
- **Verifiers**:
  - `scripts/verify_p20.ps1` (focused): 16 diagnostic lines, with the P20 line 16th. The compact digest must agree with a separate candidate process and equal `-P20CompactPin`, which must also be the source constant. With an empty pin the step stops after printing the digest.
  - `scripts/verify_p20_full.ps1` (new full regression, adapted from `verify_p19.ps1`): every suite (P20 first, at least 75, the five P20 suites required), every earlier cold pair and reference, and the 15 pins (P19 also checked against its source). It adds:
    - the P20 cold pair (6 lines per slot);
    - the P20 reference (exact ordered 565 lines, digest `8ad05c95…de40c`);
    - the P20 native probe at all four sizes;
    - the 16th line against `-P20CompactPin` and a separate process;
    - one full-candidate process against `-P20FullPin` (skip with `-SkipFullReplay`);
    - `-CalibrateP20 [-P20CalibrationRepeat]`;
    - the v0.20.0 code 37 presets.

    A full run with an empty pin stops before the first suite.
  - `verify_p19.ps1` is unchanged and now fails its v0.19.0 preset text by design.
- **Not changed**: every simulation, domain and persistence file, `app/p20_replay_diagnostic.gd`, `tests/run_p20_replay_candidate.gd`, `tests/run_p20_calibration.gd`, and all earlier scenes, pins and references.

### Stage C2 finalization (Dot)

1. Run two independent compact candidates and compare the digest lines: `godot --headless --path game --script res://tests/run_p20_compact_candidate.gd` (twice, separate processes).
2. Put the reviewed digest into `game/app/p20_compact_diagnostic.gd` `PINNED_SHA256`.
3. After final tuning, reproduce the full candidate in two processes. Pass its digest as `-P20FullPin`; the full candidate's source pin may stay empty.
4. Run `.\scripts\verify_p20.ps1 -P20CompactPin <digest>`, `.\scripts\verify_p20_full.ps1 -P20CompactPin <digest> -P20FullPin <digest> -Native` and, as wanted, `-CalibrateP20 -P20CalibrationRepeat`, on the actual checkout.
5. Export and sign Android v0.20.0-p20 code 37 and Windows, then the physical acceptance (Proving Ground, Debug P20 MATCH).

### Final calibration and replay evidence (2026-12-31)
- 168/168 complete runs, zero failures or month-cap endings. 84/84 paired P19 Normal results agree; 54/54 closed-gate Normal pairs agree; 48/48 Hard companions agree; 2,016/2,016 derived goal evaluations agree across all six regions. Calibration SHA-256 `ccf4bb35f7f93b329a0695446af5f18aa52e29b7436eadadbc0b5953d9ef0c8c`.
- Fresh adaptive Normal averaged 106.17 months and 8.00 LP, versus Hard 83.33 months and 10.33 LP (21.5% shorter; 29.2% more LP). Maxed Legacy Normal averaged 104 months and 8.67 LP, versus Hard 89.17 months and 11.83 LP. All six fresh adaptive Normal runs earned at least 5 base LP. No coefficients changed: pressure floor(5p/4), rounded negative political effects +15%, final score x1.5; fixed Ambition rewards unchanged.
- Compact replay 19 lines, 12 months (Hard Thriving I completed in ten Seals, then two more); both independent processes agreed on `791ad8cedc73246c3da087dd9810507deac8348cfdd6243848cf1606532f6968`. Full 411-line ladder replay reproduced `c1973c8c90cdb366a0630cf93cca36eb3aa5299f1ab8de63866a4aff093c9bc5`; independent Python/Godot reference 565 exact ordered lines, digest `8ad05c9552c3f43dc11819bfa10722bb3aa9258d3eedf62495df62c4fa9de40c`. Both verifier defaults set to reviewed pins.
- Full staging and installed-checkout regression each passed 90,578 checks (75 suites: 77,125; cold create/reopen: 1,555; native: 11,898, including P20 2,066), zero failures, all 16 entry replay pins and independent references. Windows package passed two startups and all 16 replay pins. Signed Android v0.20.0-p20 code 37 (ARM64 landscape, no permissions), 29,881,504 bytes, SHA-256 `2ac73265885486f064759372e030132dadd3be2490c15777128cd6fafca14f8c`; same signing lineage, v2/v3 verified. Exact Guild checkpoint retained; APK contains no tests. Owner confirmed Proving Ground completion and P20 Debug MATCH 791ad8ce on 2026-12-31 at 23:20 CET. P20 accepted.
