# TownGame development roadmap

**Roadmap reviewed and approved at principle level - 2026-12-21.** The 22 base systems are mostly settled. The milestone order is accepted, not a feature lock, deadline or implementation claim. The [living design](TOWNGAME_DESIGN.md) remains
authoritative, including the accepted revisions and its unresolved detail. Godot 4.8 with typed GDScript was approved on 2026-12-22 following M0 validation. P1 and P2 fixtures passed physical Android acceptance; P3 workforce and production is implemented and accepted by the owner. P4 projects and AP was approved, implemented and accepted by the owner after physical Android testing. P5 playable loop was approved and implemented with focused challenges and monthly reports; physical Android gate accepted by the owner on 2026-12-24; M1 complete. The owner approved P6 seasonal calendar and winter survival as the first M2 packet; P6 is implemented, verified and physically accepted by the owner, including the archive and report UX patch. The owner approved P7 political stability as the second M2 packet; P7 is implemented, locally verified and physically accepted by the owner. See [P1 technical plan](P1_MONTHLY_TRANSACTION.md) and [implementation evidence](../game/README.md).

## Owner-approved roadmap boundaries

- M1 uses a conventional management interface first. The first-person ruling chamber and representative town visualization come later; keep simulation and presentation separable.
- M1 is a monthly settlement sandbox. M2 is a separate complete-run survival and progression milestone.
- M3 develops economic depth before M4 introduces advanced institutions and regional strategy individually.
- After a small shared technical plan, detail, build and test one feature packet at a time; do not specify all M1 features before implementation. Revisit only when testing identifies a real problem.

The roadmap approval covered sequence; the engine was separately approved on 2026-12-22. Detailed packet scope still requires review before coding.

## How to develop and detail features

The design is intentionally richer than the first playable game needs. Treat it
as a pool of candidate mechanics, not a checklist to implement wholesale. Finish
a thin, playable milestone before opening the next one.

For each selected feature:

1. **Select the purpose.** Identify the meaningful player choice or problem and
   the smallest version that makes it playable. Link the relevant design sections
   using the [index](DESIGN_INDEX.md). Decide whether the feature belongs now,
   later or not at all. Do not revive decisions already accepted.
2. **Detail only this slice.** Define its inputs, outputs, dependencies, monthly
   resolution behavior, UI information/controls, failure and recovery behavior,
   provisional values and acceptance scenarios. Separate fixed rules from knobs
   that can be tuned. Bring unresolved design tradeoffs to the owner in chat.
3. **Implement and verify.** Choose technology only after the owner has agreed
   the initial delivery target. Preserve separation of simulation and presentation.
   Check the actual playable entry point, plus repeatable scenario tests for
   determinism, conservation, boundaries and persistence as relevant.
4. **Review against purpose.** Test meaningful decisions, clarity and workload.
   Keep the minimum satisfying implementation; rework or remove features that
   add complexity without improving play. Record evidence, known limitations
   and deferred items; decide the next slice with the owner.

Approval is for a milestone's scope, not an instruction to implement all future
features. Do not impose calendar dates or percentages without a basis. Do not
equate a design section marked settled with completed software.

## Approved milestone sequence

| Milestone | What to detail and develop next | Exit gate | Leave for later |
| --- | --- | --- | --- |
| M0 — Design and development setup | Reconcile accepted designs; select first playable target; compare suitable engine/stack, data/save approach and testing method. | Owner agrees the first playable milestone and technology direction. Current documentation is internally consistent. | Full engine architecture, artwork, comprehensive feature specs. |
| M1 — Core monthly settlement | 01–06; minimum of 19. One starting settlement; Food, Wood, Stone, Coin; aggregate population and jobs; existing production and upkeep; one non-carryover AP; multi-month projects; household and material priorities; provisional plan, forecast, commit, save/reload; minimal usable Overview and management UI. | Play multiple monthly turns, including a shortage, project stall and recovery. No resources/workers are double-spent. Forecast matches known effects, staff can be reassigned, a zero-worker project pauses, and reload cannot reroll committed outcomes. | Full resource catalogue, specialist professions, complex construction, full chamber, all UI customization. |
| M2 — Survival and complete run | 07–11, 16, minimum 09/13. Seasons and a small set of crises; Unrest and Legitimacy; political overthrow; simple governing policies; difficulty progression; readable outcomes, Chronicle, scoring and a minimal Legacy loop. | A complete run can succeed through recovery or end fairly. Warnings are readable; one political roll per resolved month; maximum 50%; no planning-phase reroll. Score and new-run persistence work. | Large event library, advanced crisis chains, full Legacy tree, complete Ambitions list, final death cinematics. |
| M3 - Development and distinct settlements | 12-17 with supporting 04-06/19. Regional Market, processed goods, starting geography, milestone-card rewards (replacing project and research queues), specialization, Ambitions and progressive onboarding/difficulty. | Different starting conditions and card choices yield meaningfully different viable settlements. Trade and development reuse the monthly forecast and resolver; new choices unlock gradually. | Complete trade network, broader building and technology card catalogue, every geography and specialization variant. |
| M4 — Advanced institutions and regional strategy | 18, 21, 22. Split into independently playable feature packets, introduced only when dependencies mature: Church and institutional credibility; optional credit; lightweight regional politics/defense; strategic armies and tributaries. | Each packet adds a distinct strategic tradeoff without becoming mandatory micromanagement. Keep peaceful play viable. Military defeat is distinct from political overthrow. No second town, tactical mode, or full bank simulation. | Advanced missions, detailed loan catalogues, full army/unit content, complex regional simulation; include only if needed. |
| M5 — Presentation, integration and balance | 02, 19, 20 plus all accepted simulation boundaries. Iterate prototype UI throughout earlier milestones; now evaluate first-person chamber and modular representative town, animation, accessibility, content and pacing. | Usable monthly decisions with clear Attention/Forecast, Overview-only Seal, natural town updates and no required repetitive walking. Complete-run playtesting validates balance, recovery, readability, and performance. | Additional content, ambitious rendering, cosmetic variants unless proven worthwhile. |

M0–M5 describe dependencies rather than rigid release dates. UI, testing and
feedback begin in M1; final chamber and visual assets need not hold up the
simulation. Aggregate early game values and fixtures are provisional until
playtested; no numerical formula is being approved here. The accepted
long-term design is not reduced to the M1 scope.

## First feature packets (proposed, not implementation authorization)

Order within M1:

- **P1: Monthly transaction and saved state.** Month-start snapshot, provisional
  decisions, one Seal commit, resolved outcome and atomic next-month save with
  random state; no manual save and no rewind.
- **P2: Resources and households.** Early four resources, stocks/flows,
  existing net household-economic abstraction, basic needs protected by default,
  deliberate override with consequences; organic housing consumes real materials
  and labor once. Specify forecast and stock accounting before choosing numbers.
- **P3: Workforce and production.** Shared labor pool, allocation and capacity,
  ordinary production/consumption, with aggregate population and housing
  feedback. Defer detailed specialist training and exact cohort parameters.
- **P4: Projects and AP.** Initial resource commitment plus progressive
  work/materials; individual labor assignment; persistent High/Normal/Low
  material priority; predictable stalls and zero-worker pause. Choose simple
  real examples to test the mechanism rather than a full building catalogue.
- **P5: Playable loop and feedback.** Minimal management interface, Overview-only
  Seal, contextual forecasts and outcomes, meaningful shortage scenario and
  save/load checks. Start with conventional presentation; retain simulation/
  presentation separability.

First M2 packet (owner-approved 2026-12-24):

- **P6: Seasonal calendar and winter survival.** Named months from March 1250,
  four seasons, deterministic weather known before planning, broad next-season
  outlook, seasonal food per worker and heating demand, a fresh Normal slot and a
  focused hard-winter challenge. No collapse, scoring or Legacy yet. See
  [P6 seasonal survival](P6_SEASONAL_SURVIVAL.md); soft full-run pacing targets
  live in the [design revision](TOWNGAME_DESIGN.md#accepted-revision--calendar-seasons-and-run-pacing-p6).

Second M2 packet (owner-approved 2026-12-24, 22:50:44 CET):

- **P7: Political stability.** Separate Unrest and Legitimacy from actual
  proportional hardship, gradual recovery, long-term trust with an actual
  override cost, and one saved political overthrow roll per Seal. The roll is
  exactly 0 below Unrest 80 and capped at 50 %, with no planning-phase roll. It
  adds a fresh Normal slot and a Political crisis challenge (three safe, fully
  supplied months in a row). No events, factions, policies, scoring or Legacy.
  See [P7 political stability](P7_POLITICAL_STABILITY.md) and the
  [design revision](TOWNGAME_DESIGN.md#accepted-revision--unrest-legitimacy-and-monthly-overthrow-p7).

Third M2 packet (owner-approved 2026-12-25, 00:04 CET):

- **P8: Crises and gradual world pressure.** Monthly time pressure, drought, storms, epidemic; opening effects known, duration approximate, existing economic responses and fixed compound-crisis recovery scenario. See [P8 crises and escalation](P8_CRISES_ESCALATION.md). Policies, scoring and Legacy remain separately approved future packets.

Fourth M2 packet (owner-approved 2026-12-25, 02:10 CET):

- **P9: Governing policies.** Free, discrete taxation, rationing and immigration stances on a Governance tab, each with its own three-month cooldown, committed at Seal and exactly forecast. Taxes and food support have slowly adapting expectations and a fading transition shock that raise the pressure target; immigration has none. Adds a fresh Normal slot and a fixed Governance challenge: three safe, fully supplied months and a treasury of 24 Coin. No laws, decrees, other policy families, scoring or Legacy. See [P9 governing policies](P9_GOVERNING_POLICIES.md) and the [design revision](TOWNGAME_DESIGN.md#accepted-revision--governing-policies-p9).

Fifth M2 packet (owner-approved 2026-12-25, 12:55 CET):

- **P10: Chronicle and scoring.** A persistent, exact monthly score from sustained residents plus completed development, times the lowest of food, heating and homes coverage, times world pressure (at most 2×). Only survived Seals score; an overthrow scores 0 and keeps earlier points. A Chronicle row per sealed month, a final result, persistent records of ended Normal runs (explicit abandonment earns none) and a fixed Score challenge. Legacy, achievements, Ambitions and difficulties follow in P11 or later. See [P10 Chronicle and scoring](P10_CHRONICLE_SCORING.md) and the [design revision](TOWNGAME_DESIGN.md#accepted-revision--chronicle-and-monthly-score-p10).

Sixth M2 packet (owner-approved 2026-12-25, 16:20 CET):

- **P11: Legacy progression.** Completes the minimum M2 roguelite loop. An actual Normal overthrow awards floor(final score / 100) Legacy Points once. Four permanent five-rank talents are bought between runs for 5, 10, 20, 40 and 80 LP: Food, Wood and Stone +1 % per rank of job output, with an exact carried remainder, and Preparedness +5 starting Food per rank. It adds a fresh real profile, a Legacy challenge with its own practice profile, one flat Challenges menu for every earlier challenge and a flat Archive of earlier Normal settlements. No Ambitions, achievements, difficulty selection, deep talent tree, new art or balancing. See [P11 Legacy progression](P11_LEGACY_PROGRESSION.md) and the [design revision](TOWNGAME_DESIGN.md#accepted-revision--legacy-points-and-talents-p11).
Pre-M3 balance packet (owner-approved 2026-12-26):

- **P12: Balance pass (0.12.0).** Systemic economic pressure for new P12 runs: finite, expandable storage with visible overflow, a Logging camp and gradually rising, locked expansion costs, homes that follow immigration openings (two a month), temporary cover for the sick, taxes earned by work with a lasting High/Very high burden, a harder crisis curve, and a milestone and diminishing survival score (good first run about 5–9 LP). A fresh P12 Normal with its own saves, records and profile, a Sick harvest economy challenge, and P11 Legacy Normal in the Archive. Every P1–P11 rule, save, pin and route is unchanged. See [P12 balance](P12_BALANCE.md) and the [design revision](TOWNGAME_DESIGN.md#accepted-revision--balance-pass-p12).

First M3 economic packet (owner-approved 2026-12-27, 02:18 CET):

- **P13: Regional Market (0.13.0).** The first slice of Decision 015 on the P12 rules: one standing order per Food, Wood and Stone (Off, Import to a reserve, Export above it; monthly limit, priority, optional price), visible monthly quotes and finite availability that follow the season, drought or storms and recent trade, one shared trade capacity raised by a repeatable Market building, imports before households from Coin left after up-front costs, exports of true surplus after every local use. A fresh P13 Normal, a short Trade practice challenge, P12 Normal in the Archive and one consolidated Challenges menu. No contracts, geography, research or new production chains. See [P13 Regional Market](P13_REGIONAL_MARKET.md) and the [design revision](TOWNGAME_DESIGN.md#accepted-revision--regional-market-p13).

Design packets are small enough to discuss in chat before changing the code.
Exact difficulty, resource costs, production ratios, workforce efficiency and
tie-breaking should be specified when a packet needs them and tuned in play.

## Deferred by explicit decision

- System 23 — Timed/Pressure Mode: evaluate near completion; may be optional,
  part of the base game, or omitted. Not part of this development sequence.
- No second managed settlement or tactical battles; no independent religious
  placement subsystem; no generic Faith/Piety currency; no mandatory loans or
  full currency simulator. These are scope boundaries, not missing tickets.
- No complete feature catalogue, final rendering technology or exhaustive rules
  required to approve M1.

## Next review

M0 engine validation and selection and [P1 monthly transaction and saved state](P1_MONTHLY_TRANSACTION.md) are complete. Owner approved [P2 resources and households](P2_RESOURCES_HOUSEHOLDS.md); implementation, desktop/export checks and physical Android v0.2.3 acceptance passed. Quantities remain provisional fixtures, not a balanced economy. Owner approved [P3 workforce and production](P3_WORKFORCE_PRODUCTION.md) and revised provisional game UI; implementation, local checks and signed exports passed. Owner accepted the physical P3 build and improved UI on 2026-12-24. Owner approved [P4 projects and AP](P4_PROJECTS_AP.md); implementation, 15,244 automated checks, native render, replay, Windows and signed Android builds verified. P4 physical acceptance was confirmed overall by the owner on 2026-12-24. Owner approved [P5 playable loop](P5_PLAYABLE_LOOP.md): fresh Normal sandbox, fixed Heating and Construction scenarios, independent saves/restarts, non-blocking reports and ending challenges on success. Implementation, 21,653 automated checks, 300 native render checks, deterministic replay, Windows and signed Android export verified. On 2026-12-24 the owner confirmed everything worked, Debug MATCH after updating, and completion of both challenges. Overall physical Android acceptance is recorded; individual on-device checks were not independently observed. M1 complete. The owner approved [P6 seasonal survival](P6_SEASONAL_SURVIVAL.md) as the first M2 packet. 32,753 automated checks (21 suites plus cold process checks) and 390 native GPU checks passed; all 32,753 automated checks also passed in the actual checkout. Windows and signed ARM64 v0.6.0/v0.6.1 Android builds verified. Owner completed Hard winter and confirmed the seasonal replay was shown. The v0.6.2 report popup and archive navigation patch passed 33,406 checks in both staging and the actual checkout and 642 native GPU checks; signed APK verified; owner accepted the targeted v0.6.2 phone retest on 2026-12-24. P6 complete. The owner approved [P7 political stability](P7_POLITICAL_STABILITY.md) (Unrest, Legitimacy and monthly overthrow) on 2026-12-24. 36,361 automated checks in both staging and actual checkout, 10,201 independent probability combinations and 693 native render/route checks passed; all three replays match, Windows and signed ARM64 v0.7.0/v0.7.1 verified and delivered. Owner confirmed overall physical P7 acceptance and replay MATCH on 2026-12-24. P7 complete. P8 crises and gradual world pressure approved and implemented; staging regression 40,597 checks, 807 native render checks, all four replay diagnostics, Windows and signed ARM64 v0.8.0/v0.8.1 verified. Owner accepted physical Android P8 and replay MATCH on 2026-12-25. P8 complete. The owner approved [P9 governing policies](P9_GOVERNING_POLICIES.md) on 2026-12-25 at 02:10 CET. P9 is implemented and verified in staging and the actual checkout: 44,707 automated checks, 711 native render checks, all five replay pins, Windows startup and a single signed ARM64 APK v0.9.0. Owner completed the Governance challenge and confirmed replay MATCH on 2026-12-25. P9 complete. The owner approved [P10 Chronicle and scoring](P10_CHRONICLE_SCORING.md) on 2026-12-25 at 12:55 CET; it is implemented and verified in staging and the actual checkout: 46,347 automated checks, 756 native render checks, all six replay pins, Windows startup and a signed ARM64 v0.10.0 APK. Owner confirmed the Score challenge worked and Debug MATCH on 2026-12-25; P10 complete. The owner approved [P11 Legacy progression](P11_LEGACY_PROGRESSION.md) on 2026-12-25 at 16:20 CET, including one grouped Challenges menu. P11 implemented and verified in staging and the actual checkout: 49,064 automated checks, 774 native render checks, all seven replay pins, Windows startup and a signed ARM64 v0.11.0 APK. Owner accepted P11 on Windows on 2026-12-25 at 18:51 CET, confirming challenge completion and Debug MATCH; physical Android testing of P11 was not reported. M2 complete. M3 economic development requires separate scope approval.

**Pre-M3 UI polish:** owner requested a more stylized, compact interface with more icons and less text clutter. [P11 UI polish](UI_POLISH.md) is presentation-only; no mechanics, scoring, saves or routes changed. Final staging and actual Cukipuki checkout verification: 49,266 automated checks (48,598 across 36 suites plus 668 separate cold-process checks), zero failures; all seven pinned replays including P11 MATCH b5e85ffa; independent Python/Godot reference. 1,086 native GPU route/layout checks (362 at each of 1280x590, 1600x900 and simulated POCO 2772x1280 with safe insets); screenshots visually inspected, including compact People columns on POCO. Windows startup/reopen and seven replay pins verified; signed single landscape ARM64 APK v0.11.1-p11-ui, code 24, 28413413 bytes, SHA-256 6EEB1EEF39FBD0DC44570BAAA2C5B354E845FADD9C79AAF8C43A18161732115F. Existing save hashes unchanged, Debug included. Owner accepted the redesigned Android UI on 2026-12-26 after a full-run playtest, describing it as much better and quite playable. Separate simulation balance issues were identified; see UI_POLISH.md.

**Pre-M3 balance (P12):** owner approved balance decisions 1-8 on 2026-12-26. [P12 balance](P12_BALANCE.md) implemented, verified in staging and actual checkout (50,203 automated checks, 432 native layout checks, eight replay pins), calibrated on 24 complete runs and delivered as Windows and signed Android builds. Owner accepted the provisional baseline and will report future balance issues. Physical challenge completion and on-device replay were not explicitly reported. M3 next: choose the first economic development packet; separate scope approval is required.

**M3 first packet (P13):** owner approved the [P13 Regional Market](P13_REGIONAL_MARKET.md) on 2026-12-27 at 02:18 CET. Implemented; full regression, 36-run calibration, signed Android/Windows export and synchronized checkout verification passed. Owner confirmed Trade challenge completion and Debug MATCH on 2026-12-27 at 16:59 CET; P13 is accepted. Next M3 packet: review development and production choices separately before implementation.

**M3 second packet (P14):** owner approved [P14 Production and Market upgrades](P14_PRODUCTION_MARKET_UPGRADES.md) on 2026-12-27 at 17:14:50 CET (Planks, the Sawmill, the Plank order, the Market upgrade, the Production challenge). Implemented, verified and owner-accepted on 2026-12-27 (Production challenge complete and Debug MATCH). 51,607 automated and 2,088 native checks, 36 calibration runs, 10 replay pins, Windows and signed Android exports. Next: review the next bounded M3 packet, including contextual research, before implementation.

**M3 third packet (P15):** owner approved [P15 Research and Knowledge](P15_RESEARCH_KNOWLEDGE.md) on 2026-12-27 at 20:30:11 CET: Scholar's Hall, scholars, a shared commissioning AP, up-front and monthly Coin, three contextual building unlocks, pause/switch with retained research, negative treasury for ongoing obligations only, and debt depth/duration political pressure. Implemented; 52,436 automated checks, independent reference, eleven replay pins and 36 calibration runs passed. 3,231 native layout checks passed. Windows and signed Android exports verified. Owner accepted the Research challenge and Debug MATCH a388c579 on 2026-12-27.

**M3 fourth packet (P16):** owner approved [P16 Starting Geography](P16_STARTING_GEOGRAPHY.md) on 2026-12-28 at 01:51:44 CET: one fixed region per run (three archetypes, two traits each with an advantage and a drawback), revealed before the first month with no reroll; bounded production, trade-access and crisis-severity percentages; no score bonus; the Timber Road challenge. Implemented, verified and accepted on 2026-12-28 (Timber Road and Debug MATCH 429063c2); 59,488 automated and 4,605 native checks, 108 calibration runs, signed Android and Windows builds. Next: review settlement specialization as a bounded packet.

**Android presentation:** owner requested landscape for future releases on 2026-12-23; P2 keeps the verified portrait fixture, and P3 targets landscape and validates layout and engine touch input, with physical device acceptance reported by the owner. Owner accepted inertial scrolling and deferred scroll speed tuning to later UI polish. Keep Android text/UI only; future Windows 3D remains separate.

Keep the report and Notion dashboard synchronized only with verified, authorized repository publication.

**M3 fifth packet (P17):** owner approved the [Milestone Cards overhaul](P17_MILESTONE_CARDS.md) on 2026-12-28 at 17:30:30 CET, replacing conventional projects and research in new runs with free immediate population milestone card choices. Three tiers, region and choice affinities, rerolls and Progression Legacy; AP hidden and housing automatic. Formal settlement specialization is deferred until the card loop is playtested. The core/controller/UI and Charter Year focused checks passed; 60 full resolver calibration runs passed. Final installed-checkout regression passed: 71,666 checks, all 13 replay pins matched, signed Android and Windows builds verified. Owner confirmed Charter Year and Debug MATCH on 2026-12-28; P17 accepted. Settlement specialization is the next review candidate; scope approval required.


**M3 sixth packet (P18):** owner approved [Primary settlement specialization](P18_SPECIALIZATION.md) on 2026-12-28 21:34 CET. Four card-driven identities, first four-point recognition lock, three tiers 4/7/10, guaranteed tier-up choice and later weighted exclusive cards, hybrids at secondary three. New 18 choice rewards, no passive tier buffs or score bonus; focused Guild Charter practice. Implementation verified: 108 balance simulations, independent review and recovery fix. Following owner P18 MATCH and challenge/performance feedback, P18.1 adds practice restart and a guided route, and reduces menu and Seal latency. 80,841 final checkout checks, all 14 replay pins, signed Android and Windows packages. P18.1 owner confirmed Guild Charter completion and Debug MATCH on 2026-12-30. P18.2 adds a strictly validated build-generated checkpoint with authentic fallback, reducing measured PC fresh entry from 2.225 s to 0.795 s; 80,868 final checkout checks and all 14 replay pins passed. Android diagnostics identified 52-53 accumulated checkpoint decodes taking roughly 10-11 seconds; restart took 575 ms. P18.3 archives verified older Guild Charter checkpoints without deletion (Normal unchanged); disposable PC history reduced from 52 active to four, 7.726 s first validation to 0.567 s reopen. Final 81,096 checkout checks and all 14 pins passed. Owner confirmed P18.3 Android reopen just over one second after the initial migration and approved publication on 2026-12-31. P18 accepted; next M3 packet requires separate owner scope review.

**M3 seventh packet (P19, accepted):** owner approved the first [Ambitions](P19_AMBITIONS.md) slice on 2026-12-31 04:37 CET (Decision 016, "Ambitions"): one optional, irrevocable run goal chosen after the region reveal, four goals with three tiers each, fixed provisional +1/+2/+3 LP rewards and tier unlocks from eligible Normal defeats. Stage A (domain, persistence, records, profile) and Stage B (player scene) verified by Dot. Stage C calibration (84 initial +36 revised runs), independent reference and replay pin, and four native layouts verified; full staged and installed regression passed (87,039 checks and 15 replay pins). Owner completed Ambition Trial and confirmed Debug MATCH on 2026-12-31.

**M3 eighth packet (P20, accepted):** user-approved [Difficulty and Progressive Onboarding](P20_DIFFICULTY.md). The Ambitions open, and then an irrevocable Normal or Hard choice before the region, as free permanent Legacy achievements. Hard is provisional: effective World Pressure floor(5p/4), a rounded extra 15 % on monthly Unrest rises and Legitimacy losses, and final score ×1.5.
- Stage A and Stage B verified; 168 full natural-defeat calibration runs passed, including 84 exact P19 Normal pairs, 54 closed Normal pairs, 48 Hard companions and 2,016 derived goal checks across six regions.
- Fresh adaptive Hard averaged 21.5% shorter runs and 29.2% more LP; constants retained. Two independent processes reproduced both compact and full replay pins; focused reference matched.
- Full staging and installed-checkout regressions passed 90,578 checks each (75 suites, cold pairs, native layouts), all 16 replay pins and independent references. Signed Android and Windows packages verified; owner confirmed Proving Ground completion and Debug MATCH 791ad8ce on 2026-12-31 at 23:20 CET. Owner closed M3 on 2026-12-31 at 23:27 CET and approved first M4 Church scope separately.

**M4 first packet (P21, accepted):** [Church and Institutional Credibility](P21_CHURCH.md). Optional independent Church via mid-game card; separate treasury, dynamic support/credibility, household tithes and optional subsidy, bounded political charity, Almshouse and Chapter house follow-ups, rare irreversible Open Control card after founding. No covert control, pilgrimage or religious specialization yet. Seventy-two calibration runs and 24 comparisons; 93,807 staged checks including four native layouts and all 17 replay pins; signed Android v0.21.1 and Windows verified. Owner completed Holy Patronage and confirmed P21 and P17 Debug MATCH on 2027-01-02. P21 accepted; scope next bounded M4 packet with owner before implementation.
