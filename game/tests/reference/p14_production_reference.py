"""Independent reference of P14 Production and Market upgrades
(docs/P14_PRODUCTION_MARKET_UPGRADES.md).

Written from the document, not from the GDScript: the monthly Plank quote
(season, storms, Plank momentum, bounds), the milling step (healthy workers x
rate, the Wood reserve, heating first, Plank room, 1 Wood -> 1 Plank, workers
used), the Market upgrade's tier costs, and an independent three-month model
of the Production challenge route (Planks, Wood, Planks sold, upgrade
progress and the result). Prints one line per fact and the SHA-256 of the
lines; tests/run_p14_reference.gd must print every line from the real P14
functions.

Run: python -I tests/reference/p14_production_reference.py [--quiet]
"""
import hashlib
import sys

SEASONS = ["spring", "summer", "autumn", "winter"]
PRICE_SEASON = {"spring": 105, "summer": 100, "autumn": 95, "winter": 110}
SUPPLY_SEASON = {"spring": 100, "summer": 110, "autumn": 100, "winter": 70}
DEMAND_SEASON = {"spring": 120, "summer": 110, "autumn": 90, "winter": 70}
BASE_BUY, BASE_SELL = 16, 9
BUY_MIN, BUY_MAX, SELL_MIN, SELL_MAX = 12, 36, 6, 11
SUPPLY_BASE, DEMAND_BASE = 10, 10
MOMENTUM_MAX = 120
KEPT = [25, 40, 60, 100]
MOMENTA = [-120, -45, -8, -1, 0, 1, 7, 30, 120]

MILL_JOBS, MILL_RATE = 4, 2
PLANK_ROOM = 30
UPGRADE = {"coin": 12, "planks": 8, "unit": 1, "work_units": 6, "growth": 30}

# name, wood left, reserve, workers, planks, room, heating unmet, sick, covered
MILL_FIXTURES = [
    ("owner_28_24_8", 28, 24, 4, 0, 30, 0, 0, 0),
    ("input_short", 5, 0, 4, 0, 30, 0, 0, 0),
    ("room_short", 100, 20, 4, 26, 30, 0, 0, 0),
    ("heating_short", 100, 0, 4, 0, 30, 3, 0, 0),
    ("sick_two", 100, 0, 4, 0, 30, 0, 2, 0),
    ("sick_covered", 100, 0, 4, 0, 30, 0, 2, 2),
    ("at_reserve", 24, 24, 4, 0, 30, 0, 0, 0),
    ("odd_units", 27, 20, 4, 0, 30, 0, 0, 0),
    ("no_workers", 80, 0, 0, 0, 30, 0, 0, 0),
]


def tdiv(a, b):
    """Integer division truncating toward zero (as GDScript)."""
    q = abs(a) // abs(b)
    return q if (a >= 0) == (b > 0) else -q


def ceil_div(a, b):
    return (a + b - 1) // b


def clamp(v, lo, hi):
    return max(lo, min(hi, v))


def plank_quote(season, kept, momentum):
    crisis = min(200, 100 + (100 - kept))
    hist = 100 + clamp(tdiv(momentum, 2), -20, 30)
    pct = PRICE_SEASON[season] * crisis * hist // 10000
    buy = clamp(ceil_div(BASE_BUY * pct, 100), BUY_MIN, BUY_MAX)
    sell = clamp(BASE_SELL * pct // 100, SELL_MIN, SELL_MAX)
    supply = max(0, SUPPLY_BASE * SUPPLY_SEASON[season] // 100 * kept // 100 - max(0, momentum) // 6)
    demand = max(0, DEMAND_BASE * DEMAND_SEASON[season] // 100 - max(0, -momentum) // 6)
    return buy, sell, supply, demand


def mill(wood, reserve, workers, planks, room_cap, heating_unmet, sick, covered):
    effective = workers - sick + covered
    requested = effective * MILL_RATE
    eligible = 0 if heating_unmet > 0 else max(0, wood - reserve)
    room = max(0, room_cap - planks)
    made = min(requested, eligible, room)
    reasons = []
    if workers == 0:
        reasons.append("no_workers")
    else:
        if sick > covered:
            reasons.append("sick")
        if heating_unmet > 0:
            reasons.append("households")
        else:
            if wood < requested:
                reasons.append("input")
            if reserve > 0 and eligible < min(requested, wood):
                reasons.append("reserve")
        if room < min(requested, eligible):
            reasons.append("storage")
    used = ceil_div(made, MILL_RATE) if made > 0 else 0
    return made, wood - made, planks + made, used, reasons


def upgrade_cost(tier):
    scale = 100 + UPGRADE["growth"] * tier
    return (ceil_div(UPGRADE["planks"] * scale, 100), UPGRADE["unit"], ceil_div(UPGRADE["coin"] * scale, 100),
            ceil_div(UPGRADE["work_units"] * scale, 100))


def route():
    """June: upgrade with 3 workers; July: Planks Export keep 5 (limit 12);
    August unchanged. 6 Wood workers make 12 Wood a month; no heating in
    summer; the Sawmill (4 workers) keeps 20 Wood; trade capacity 20."""
    lines = []
    planks, wood, progress, sold_total, momentum = 10, 40, 0, 0, 0
    exporting = False
    for month in range(3):
        wood += 12
        if month == 0:
            planks -= upgrade_cost(0)[0]
        work = min(3, UPGRADE["work_units"] - progress, planks // UPGRADE["unit"])
        planks -= work * UPGRADE["unit"]
        progress += work
        made = min(4 * MILL_RATE, max(0, wood - 20), PLANK_ROOM - planks)
        wood -= made
        planks += made
        if month == 1:
            exporting = True
        sold = 0
        if exporting:
            _, sell, _, demand = plank_quote("summer", 100, momentum)
            sold = min(max(0, planks - 5), 12, demand, 20)
            planks -= sold
        sold_total += sold
        momentum = clamp(tdiv(momentum * 2, 3) - sold, -MOMENTUM_MAX, MOMENTUM_MAX)
        status = "active"
        if month == 2:
            status = "complete" if sold_total >= 8 and progress >= UPGRADE["work_units"] else "failed"
        lines.append("route month=%d planks=%d wood=%d sold=%d progress=%d status=%s" % (month + 1, planks, wood, sold_total, progress, status))
    return lines


def main():
    lines = []
    for season in SEASONS:
        for kept in KEPT:
            for m in MOMENTA:
                b, s, sp, d = plank_quote(season, kept, m)
                assert b > s
                lines.append("plank_quote %s kept=%d momentum=%d buy=%d sell=%d supply=%d demand=%d" % (season, kept, m, b, s, sp, d))
    for f in MILL_FIXTURES:
        made, wood, planks, used, reasons = mill(*f[1:])
        lines.append("mill %s made=%d wood=%d planks=%d used=%d reasons=%s" % (f[0], made, wood, planks, used, ",".join(reasons)))
    for tier in range(5):
        p, u, c, w = upgrade_cost(tier)
        lines.append("upgrade tier=%d planks_upfront=%d unit=%d coin_upfront=%d work_units=%d" % (tier, p, u, c, w))
    lines.extend(route())
    digest = hashlib.sha256("\n".join(lines).encode("utf-8")).hexdigest()
    quiet = "--quiet" in sys.argv
    for line in lines:
        print(line)
    print(digest)
    if not quiet:
        print("%d lines" % len(lines), file=sys.stderr)


if __name__ == "__main__":
    main()
