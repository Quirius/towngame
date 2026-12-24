# P3: Workforce, production and population feedback

**Approved 2026-12-24.** P3 follows the accepted P1 transaction and P2 resource/household fixtures. The approved [roadmap](DEVELOPMENT_ROADMAP.md), [living design](TOWNGAME_DESIGN.md) and [P2 contract](P2_RESOURCES_HOUSEHOLDS.md) remain authoritative. This is a provisional playable economic slice, not final balance or a full demographic system.

## Accepted rules

- Working-age adults form the shared assignable workforce. Children and elderly remain dependents. Ordinary jobs have practical capacities; no assignment exceeds the job capacity or available workforce, and no automatic transfer is implied. Assignments persist when the month is sealed. New adults enter the idle pool. Losses first consume idle workers, and remaining assigned jobs shrink proportionally by largest remainder with stable job-ID tie breaks.
- Ordinary production is linear up to capacity. Food, wood and stone jobs contribute explicit output once to the Lord's stock; Coin retains a net routine background contribution. Ordinary household activity remains netted. The new job-driven production is distinct from background flows, and only unmet household basic needs charged as top-ups. Stock identity: opening + applied net background + staffed production - paid needs - other paid claims - housing = closing. Never negative or hidden debt; report unmet amounts. Default household protection and conscious competing material override retain P2 semantics.
- Organic housing spends leftover unassigned labor and materials once for each completed whole unit. It retains normal material priority after household needs and higher-priority claims, and can never draw labor away from a staffed job. The monthly worker identity is staffed jobs + actual housing labor + idle = beginning-of-month workforce.
- Housing is whole household units, not an inventory stock or a hard population cap. P3 adds simple deterministic migration after production, household and housing resolution. Basic needs met and spare housing permit bounded immigration; sustained shortages or overcrowding permit bounded emigration. Next month's population/workforce alone changes; current month's production is never retrospectively recalculated. Detailed births, deaths, aging cohorts, professions and specialist training are deferred.
- Sample competing claims are debug fixtures only, default zero. Their priority and override remain testable; P4 owns real project/AP semantics. No crises, politics, morale, trade or additional resources.

## Provisional simulation parameters

The starter snapshot has 40 residents (24 adults, 10 children, 6 elderly), 10 homes, Food 60, Wood 30, Stone 24, Coin 40. Initially 8/4/2 adults work food/wood/stone, respectively. Their production rates are 2/2/1 per worker; job capacities 30/40/30; net Coin background +3 per month. Top-ups are rounded up from per-100-person rates of 30 food and 10 heating wood. Housing accommodates 4 people/unit, consumes 4 wood + 2 stone + 3 idle workers, with a one-unit vacancy target and maximum two units/month. Immigration adds at most 3 adults/month when all needs are met and housing has spare places; after 2 consecutive hardship months, at most 4 people/month leave, spread across age groups proportionally. Rates, caps, vacancy target and timing are adjustable provisional fixture inputs, not accepted numerical balance.

An unchanged first month forecasts Food 64, Wood 30, Stone 24, Coin 43; one home built with 14 assigned + 3 housing + 7 idle workers; population grows to 43 (27 adults), next-month jobs unchanged. No hidden RNG consumed.

## UI and platform scope

Owner requested a provisional game interface rather than a text-heavy test harness. Conventional management interface: compact committed top bar, Overview settlement status and concise forecast/warnings, People workforce controls with capacity bars, Economy resource gains/losses and needs, separate Debug for replay, technical details, raw ledger and fixture controls. Seal remains solely on Overview; important player-facing warnings and save recovery actions are never hidden. Landscape Android, no 3D assets or final artwork. Retain the accepted inertia behavior; defer general scroll speed tuning unless necessary for interaction.

## Transaction, persistence and verification

Reuse the P1 shared transaction and generation-store safety contract, with distinct P3 run kind and schema, active save directory isolated from P1/P2. No migration or silent corruption reset. No repeated Seal or planning-phase reroll. Forecast and resolution share the deterministic calculator, including migration. Duplicate/invalid edits and excessive labor are rejected atomically; planning changes remain editable and undoable. P1/P2 tests and golden digests remain runnable.

Automated acceptance includes arithmetic/labor/resource identities, hard limits, housing stalls and costs, household override, migration and proportional loss edge cases, forecast and transaction equality, save failure/recovery, cold reopen, 100-month replay independently matched by Python, regression suites, actual native engine layout and touch interaction, desktop render/start/reopen and signed ARM64 export. Physical POCO acceptance was required before closing P3.

Verified evidence and build hashes are recorded in [game README](../game/README.md). On 2026-12-24 the owner reported that everything seemed in order and the UI was much better after receiving the physical test procedure. P3 is accepted; individual on-device measurements were not independently observed. P4 was subsequently approved and [implemented](P4_PROJECTS_AP.md); physical P4 acceptance remains pending.
