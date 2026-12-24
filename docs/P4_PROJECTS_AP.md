# P4: Projects and action points

**Scope approved 2026-12-24.** P4 follows the accepted P1 transaction, P2 household/resource and P3 workforce/production packets. See the [living design](TOWNGAME_DESIGN.md), [development roadmap](DEVELOPMENT_ROADMAP.md) and [P3 contract](P3_WORKFORCE_PRODUCTION.md). The numerical inputs below are provisional gameplay fixtures, not a balance decision.

## Approved construction rules

- One AP per month, no carryover. Each successfully commissioned project consumes one AP on Seal; continuing, assigning, changing priority, pausing and cancelling existing projects are free. Organic housing consumes no AP. An unsealed commission is reversible and reserves the month's AP; cancelling the plan returns it.
- Opening stock must contain the entire upfront cost before commissioning can be proposed; projected production cannot establish eligibility. The upfront payment must also be fully affordable at the commission's allocation step when sealing. A blocked proposal charges nothing, consumes no AP and creates no project; other valid decisions still seal. A project can begin work in its commissioning month. Progressive work can use this month's production.
- The player assigns adult workers directly to production and individual projects from a shared workforce. Project assignments persist even when stalled; no implicit transfer to other projects or housing. Cancellation/pausing frees planned workers; completion releases workers for the next month. Organic housing uses only the remaining unassigned workforce. Migration losses use idle capacity first, then proportional largest-remainder reductions across ordinary jobs and continuing projects with stable tie-breaks. No recalculation of already-resolved production.
- One integer work unit per assigned worker up to the project's worker cap and remaining progress. Afford only whole progressive bundles; never pay for unfunded, fractional or excess work. Zero workers pauses indefinitely with all progress intact. Cancel before Seal is reversible; cancelling a committed project upon Seal loses previously spent costs and progress, without a refund.
- Material priority is persistent, independent of labor: High before Normal before Low, oldest commissioned first within rank, stable project ID as tie-break. Household basic needs remain protected by default. Deliberate one-month project override can place that project's material claim before basic needs; impact is visible as hardship. Organic housing retains Normal priority, before other Normal projects, never after Low. No partial payment for an unaffordable housing unit.
- Completion increases the relevant job capacity from the following month, unstaffed until explicitly assigned. Project IDs monotonically increase once commissioning succeeds; cancelled/completed IDs are not reused. At most 32 open projects in this fixture.

## Provisional example buildings

| Type | Upfront | Per work unit | Total units | Max workers | Capacity bonus |
| --- | --- | --- | ---: | ---: | --- |
| Farm | 10 Coin, 2 Stone, 6 Wood | 1 Wood | 8 | 4 | +6 Food job places |
| Quarry | 12 Coin, 4 Wood | 1 Food, 1 Wood | 10 | 5 | +5 Stone job places |

Keep the P3 starting state: 40 residents, 24 adults, 14 workers already assigned, 10 homes, Food 60, Wood 30, Stone 24, Coin 40. No existing project or completed building. Starting AP 1. The P3 model for background stocks, household top-ups, ordinary production, organic housing and aggregate migration remains intact. Replace debug fixture competing claims with real construction demands; no hidden debt or double-spending. Stock identity: closing = opening + applied net background + staffed production - actual household top-ups - funded upfront payments - funded construction work - actual housing materials.

Example: commission Farm with four workers, High priority, on month 1, all other starting assignments unchanged. Four funded work units, 4/8 progress, one AP consumed, stocks Food64 Wood20 Stone22 Coin33; housing adds one home. Next month four workers remain assigned and complete the remaining work if funds suffice. Food capacity becomes 36 (from 30) on month 3; project workers released to idle, production assignments unchanged.

## Presentation and platform

Retain the approved P3 provisional landscape management interface on Android and Windows. Add a dedicated Projects tab, compact AP indicator, catalogue, active and pending projects, costs, work, priority, workforce, planned pause/cancellation, progress and recognizable warnings. Forecast is exact for this deterministic fixture. Show shortages, household protection/override, expected completion and next-month capacity before sealing. People reflects shared labor; Economy separately shows project upfront and progressive costs. Keep raw diagnostic and replay information in Debug; important gameplay warnings remain on player pages. Seal Month remains solely on Overview; do not introduce new systems or 3D assets.

## Transaction, persistence and verification

P4 uses the shared P1 transaction and generation-store safety contract and a separate P4 run kind, schema and active save path; no migration or alteration of P1/P2/P3 saves. Canonical decimal-string integer serialization, explicit stable project IDs, immutable baseline/plan, no repeated Seal, no reroll, validated save generation recovery. AP is derived from the current month/commission plan rather than an independently mutable save counter. Same seed and choices give the same result.

Core verification (2026-12-24): 5,236 automated checks across 14 suites (4,403 previous checks, 496 new rules, 337 new persistence), all pass against the actual staging source. Separately implemented Python and Godot 100-month replay matched SHA-256 `bba281d0d3e7cf67124e545bde8199a821d4a9d13e23c4fbaefda035455b559d`. Coverage: 30 commissions, 23 completions, 5 cancellations, 16 pauses, 75 stalled project months, 11 partially funded, 6 project workforce reductions, 39 job reductions, 49 unmet-needs months, 10 overrides, 38 emigration and 49 immigration months. Independent probes verified blocked commission (not covered in replay), whole material bundles, priority and housing ordering, stable workforce tie-breaks, forecast/Seal equality, stale token rejection and cold reopen with preserved projects. No extra production capacity during the commissioning/completion month.

**Release validated and owner accepted:** 15,244 automated checks, Windows native startup/reopen, final GPU render at POCO aspect and simulated safe insets, signed ARM64 v0.4.0/v0.4.1 (same package/signature) verified and delivered. See [game README](../game/README.md) for hashes, exact tests and device acceptance procedure. On 2026-12-24 the owner reported that everything was as it should be after receiving the physical POCO test procedure. This records overall owner acceptance, not independent observation of each on-device check. P5 is not authorized by P4 approval.
