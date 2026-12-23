# P2: Resources and households

**Approved 2026-12-23.** This packet follows the accepted P1 monthly transaction
and save/recovery foundation. It adds a resource-accounting fixture, not a fully
balanced economy. See [the approved development roadmap](DEVELOPMENT_ROADMAP.md),
[design Decision 005 and 006](TOWNGAME_DESIGN.md), and
[P1 monthly transaction contract](P1_MONTHLY_TRANSACTION.md).

## Accepted scope and rules

- Four stocks: Food, Wood, Stone and Coin. Food remains abstract. Housing is
  capacity, measured in whole household units, not an inventory resource.
- The Lord's stock is net of ordinary private household production and
  consumption. The monthly routine flow is already net; only additional unmet
  basic needs supplied from that stock are new debits. Do not model a separate
  private household inventory or charge ordinary household use again.
- Basic needs are protected by default. Deliberate override allows a competing
  claim to receive resources before household needs; quantify the hardship
  (unmet need and amount diverted). No unsupported morale, unrest or political
  formula. The P2 override resets every month to avoid accidental carryover.
- Automatic ordinary housing competes for remaining materials at normal
  priority, not protected ahead of urgent claims. Materials and labor must be
  available; only completed whole units incur costs, calculated once. Forecast
  requested/built units, materials, labor and resulting housing capacity.
- A monthly allocation ledger reconciles opening stock + applied net routine
  flow - household top-ups - competing paid uses - housing materials = closing
  stock. Stock never becomes negative. Negative net flows are limited to
  available stock, with unapplied demand reported separately; do not create
  hidden debt. Exact tie-break order in this fixture is stable and provisional.

## Implementation boundary

P2 uses two adjustable sample competing claims to expose the rules, not a
functional buildings/project catalogue. Choices persist in the next committed
month except the deliberate override. Provisional initial stocks, constant
households, net routine flows, household needs, housing unit costs and available
construction labor are fixture parameters, not gameplay balance.

No P3 workforce allocation, ordinary production formulas, demographics or
population growth; no P4 complete project/AP system, crises, political rolls,
trade, 3D or final visuals. Discuss and approve each next packet separately.

## Transaction and save

Reuse the P1 shared transaction state machine, including validated generation
writes, immutable committed state, undo and net pending plan, no repeated Seal
or reroll, cold reopen, fault visibility, recovery and safe retry. P2 forecast
and resolution use the same deterministic allocator and do not consume hidden
RNG. P2 has its own strict versioned state and envelope, and separate active
save directory, without migrating or touching old P1 fixture saves. Unsupported
or corrupt state is never silently reset. Power-loss durability, concurrency,
cloud sync and save migration remain outside the verified contract.

## Acceptance checks

- Default 8 Wood (6 opening + 2 net routine flow), 6 heating and 5 competing
  requested: allocate 6/2, other claim short 3. Deliberate override: 3/5,
  heating short 3; both close at zero.
- All resource ledger identities reconcile; exact bounds and nonnegative
  inventory; shortage, zero material/labor and higher-priority claim scenarios.
- Organic housing grows within capacity, labor and materials; no charge twice
  or charge for unbuilt units.
- Forecast is exact and side-effect-free, Seal commits once, repeat and stale
  tokens rejected. Cold reopen, interrupted writes, corrupt latest file, full
  storage, schema/version rejection, P1 path isolation and in-packet signed
  update. Golden 100-month replay independently agrees with Python.
- Conventional shared UI with fixed navigation and Overview-only Seal; readable
  four stocks, committed vs forecast, unmet needs, claim editing, explicit
  reserve override, housing and undo/reset. Real engine touch/tap/swipe
  regressions at phone layouts, actual Windows render/start/reopen and signed
  ARM64 export; separately record physical Android confirmation and limits.

## Owner acceptance (2026-12-23)

P2 v0.2.3 was accepted on the physical POCO: controls, inertial touch scrolling,
replay MATCH (ef4ea62c), and retention of the sealed month and saved claim across
the signed update. All 1,897 automated checks passed. Scroll speed tuning is
deferred to later UI polish; no additional P2 work is required. See the
[verification record](../game/README.md#p2-measured-finger-momentum-correction-2026-12-23).

## Future Android presentation

Owner requested landscape Android on 2026-12-23. P2's portrait builds remain the
acceptance fixture; target landscape for the next packet and test the layout and
touch input before its release. The Android presentation remains text/UI, not 3D.
