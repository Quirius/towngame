"""Independent reference of the P13 Regional Market (docs/P13_REGIONAL_MARKET.md).

Written from the document, not from the GDScript: monthly quotes (season,
drought or storms, trade momentum), momentum decay, the shared trade
capacity, integer Coin, the import step (reserve above the protected
household claim, up-front costs, priorities, urgent goods, limits, supply,
capacity, store room, affordability) and the export step (surplus above the
reserve, households short, price floor, limit, demand, capacity), the
owner's synthetic fixtures, price bounds over every quote and an
independent two-month model of the Trade challenge route. Prints one line
per fact and the SHA-256 of the lines; tests/run_p13_reference.gd must print
every line from the real P13 functions.

Run: python -I tests/reference/p13_market_reference.py [--quiet]
"""
import hashlib
import sys

GOODS = ["food", "stone", "wood"]
ORDER_GOODS = ["food", "wood", "stone"]
PRIORITIES = ["high", "normal", "low"]
SEASONS = ["spring", "summer", "autumn", "winter"]
SEASON_CYCLE = ["winter", "spring", "summer", "autumn"]

BASE_BUY = {"food": 10, "stone": 12, "wood": 8}
BASE_SELL = {"food": 6, "stone": 7, "wood": 5}
BUY_MIN = {"food": 8, "stone": 10, "wood": 6}
BUY_MAX = {"food": 30, "stone": 36, "wood": 24}
SELL_MIN = {"food": 2, "stone": 3, "wood": 2}
SELL_MAX = {"food": 7, "stone": 9, "wood": 5}
PRICE_SEASON = {
    "food": {"spring": 110, "summer": 95, "autumn": 85, "winter": 115},
    "stone": {"spring": 100, "summer": 95, "autumn": 100, "winter": 110},
    "wood": {"spring": 95, "summer": 85, "autumn": 105, "winter": 125},
}
SUPPLY_BASE = {"food": 18, "stone": 12, "wood": 16}
SUPPLY_SEASON = {
    "food": {"spring": 90, "summer": 120, "autumn": 130, "winter": 70},
    "stone": {"spring": 100, "summer": 110, "autumn": 100, "winter": 80},
    "wood": {"spring": 110, "summer": 120, "autumn": 100, "winter": 70},
}
DEMAND_BASE = {"food": 14, "stone": 10, "wood": 16}
DEMAND_SEASON = {
    "food": {"spring": 110, "summer": 90, "autumn": 90, "winter": 110},
    "stone": {"spring": 110, "summer": 110, "autumn": 100, "winter": 80},
    "wood": {"spring": 90, "summer": 80, "autumn": 110, "winter": 130},
}
CRISIS_OF = {"food": "drought", "wood": "storms"}
# P12 crisis kept output (docs/P12_BALANCE.md): base less a harsh cut per
# twelve months of world pressure from 24, at most four steps.
EFFECT = {"drought": {"moderate": 65, "severe": 45, "extreme": 30}, "storms": {"moderate": 60, "severe": 40, "extreme": 25}}
HARSH = {"drought": {"moderate": 3, "severe": 5, "extreme": 5}, "storms": {"moderate": 3, "severe": 5, "extreme": 4}}
PRESSURE_ORIGIN = 1250 * 12 + 2
MOMENTUM_MAX = 120

# Synthetic fixtures (the same literal is in tests/run_p13_reference.gd).
# orders: [side, reserve, limit, priority, price]; quotes: [buy, sell, supply, demand].
FIXTURES = [
    {"name": "owner_import", "cap": 30,
     "orders": {"food": ["import", 10, 20, "normal", 0], "stone": ["off", 10, 12, "normal", 0], "wood": ["off", 20, 12, "normal", 0]},
     "quotes": {"food": [10, 6, 12, 14], "stone": [12, 7, 12, 10], "wood": [8, 5, 16, 16]},
     "available": {"coin": 100, "food": 35, "stone": 0, "wood": 0}, "protected": {"food": 45, "stone": 0, "wood": 0},
     "required": {"food": 45, "stone": 0, "wood": 0}, "pending": {"coin": 0, "food": 0, "stone": 0, "wood": 0},
     "storage": {"food": 150, "stone": 120, "wood": 120}},
    {"name": "owner_partial", "cap": 30,
     "orders": {"food": ["import", 10, 20, "normal", 0], "stone": ["off", 10, 12, "normal", 0], "wood": ["off", 20, 12, "normal", 0]},
     "quotes": {"food": [10, 6, 9, 14], "stone": [12, 7, 12, 10], "wood": [8, 5, 16, 16]},
     "available": {"coin": 100, "food": 35, "stone": 0, "wood": 0}, "protected": {"food": 45, "stone": 0, "wood": 0},
     "required": {"food": 45, "stone": 0, "wood": 0}, "pending": {"coin": 0, "food": 0, "stone": 0, "wood": 0},
     "storage": {"food": 150, "stone": 120, "wood": 120}},
    {"name": "capacity_shared", "cap": 20,
     "orders": {"food": ["import", 0, 20, "normal", 0], "stone": ["off", 10, 12, "normal", 0], "wood": ["export", 100, 15, "normal", 0]},
     "quotes": {"food": [10, 6, 18, 14], "stone": [12, 7, 12, 10], "wood": [8, 5, 16, 16]},
     "available": {"coin": 100, "food": 33, "stone": 0, "wood": 112}, "protected": {"food": 45, "stone": 0, "wood": 0},
     "required": {"food": 45, "stone": 0, "wood": 0}, "pending": {"coin": 0, "food": 0, "stone": 0, "wood": 0},
     "storage": {"food": 150, "stone": 120, "wood": 120}},
    {"name": "afford_upfront", "cap": 60,
     "orders": {"food": ["import", 30, 50, "normal", 0], "stone": ["off", 10, 12, "normal", 0], "wood": ["import", 8, 20, "normal", 0]},
     "quotes": {"food": [16, 6, 40, 14], "stone": [12, 7, 12, 10], "wood": [8, 5, 16, 16]},
     "available": {"coin": 20, "food": 10, "stone": 4, "wood": 10}, "protected": {"food": 18, "stone": 0, "wood": 0},
     "required": {"food": 18, "stone": 0, "wood": 0}, "pending": {"coin": 10, "food": 0, "stone": 4, "wood": 6},
     "storage": {"food": 150, "stone": 120, "wood": 120}},
    {"name": "priority", "cap": 10,
     "orders": {"food": ["import", 20, 20, "normal", 0], "stone": ["off", 10, 12, "normal", 0], "wood": ["import", 0, 20, "high", 0]},
     "quotes": {"food": [10, 6, 30, 30], "stone": [12, 7, 30, 30], "wood": [8, 5, 30, 30]},
     "available": {"coin": 100, "food": 30, "stone": 0, "wood": 5}, "protected": {"food": 18, "stone": 0, "wood": 15},
     "required": {"food": 18, "stone": 0, "wood": 15}, "pending": {"coin": 0, "food": 0, "stone": 0, "wood": 0},
     "storage": {"food": 150, "stone": 120, "wood": 120}},
    {"name": "urgent_tiebreak", "cap": 15,
     "orders": {"food": ["import", 20, 20, "normal", 0], "stone": ["import", 5, 20, "normal", 0], "wood": ["import", 0, 20, "normal", 0]},
     "quotes": {"food": [10, 6, 30, 30], "stone": [12, 7, 30, 30], "wood": [8, 5, 30, 30]},
     "available": {"coin": 100, "food": 30, "stone": 0, "wood": 5}, "protected": {"food": 18, "stone": 0, "wood": 15},
     "required": {"food": 18, "stone": 0, "wood": 15}, "pending": {"coin": 0, "food": 0, "stone": 0, "wood": 0},
     "storage": {"food": 150, "stone": 120, "wood": 120}},
    {"name": "price_cap_floor", "cap": 40,
     "orders": {"food": ["import", 10, 20, "normal", 15], "stone": ["export", 10, 12, "low", 6], "wood": ["export", 20, 30, "normal", 5]},
     "quotes": {"food": [16, 6, 30, 30], "stone": [12, 7, 30, 10], "wood": [8, 4, 30, 30]},
     "available": {"coin": 100, "food": 10, "stone": 40, "wood": 50}, "protected": {"food": 18, "stone": 0, "wood": 0},
     "required": {"food": 18, "stone": 0, "wood": 0}, "pending": {"coin": 0, "food": 0, "stone": 0, "wood": 0},
     "storage": {"food": 150, "stone": 120, "wood": 120}},
    {"name": "no_orders", "cap": 12,
     "orders": {"food": ["off", 20, 12, "normal", 0], "stone": ["off", 10, 12, "normal", 0], "wood": ["off", 20, 12, "normal", 0]},
     "quotes": {"food": [10, 6, 30, 30], "stone": [12, 7, 30, 30], "wood": [8, 5, 30, 30]},
     "available": {"coin": 50, "food": 20, "stone": 5, "wood": 30}, "protected": {"food": 18, "stone": 0, "wood": 6},
     "required": {"food": 18, "stone": 0, "wood": 6}, "pending": {"coin": 0, "food": 0, "stone": 0, "wood": 0},
     "storage": {"food": 150, "stone": 120, "wood": 120}},
    {"name": "households_short", "cap": 20,
     "orders": {"food": ["export", 5, 10, "normal", 0], "stone": ["off", 10, 12, "normal", 0], "wood": ["export", 0, 10, "normal", 0]},
     "quotes": {"food": [10, 6, 30, 30], "stone": [12, 7, 30, 30], "wood": [8, 5, 30, 30]},
     "available": {"coin": 0, "food": 40, "stone": 0, "wood": 3}, "protected": {"food": 18, "stone": 0, "wood": 5},
     "required": {"food": 24, "stone": 0, "wood": 5}, "pending": {"coin": 0, "food": 0, "stone": 0, "wood": 0},
     "storage": {"food": 150, "stone": 120, "wood": 120}},
    {"name": "room", "cap": 30,
     "orders": {"food": ["import", 60, 30, "normal", 0], "stone": ["off", 10, 12, "normal", 0], "wood": ["off", 20, 12, "normal", 0]},
     "quotes": {"food": [10, 6, 30, 30], "stone": [12, 7, 30, 30], "wood": [8, 5, 30, 30]},
     "available": {"coin": 100, "food": 40, "stone": 0, "wood": 0}, "protected": {"food": 5, "stone": 0, "wood": 0},
     "required": {"food": 5, "stone": 0, "wood": 0}, "pending": {"coin": 0, "food": 0, "stone": 0, "wood": 0},
     "storage": {"food": 50, "stone": 120, "wood": 120}},
    {"name": "stone_limit", "cap": 30,
     "orders": {"food": ["off", 20, 12, "normal", 0], "stone": ["import", 30, 4, "normal", 0], "wood": ["off", 20, 12, "normal", 0]},
     "quotes": {"food": [10, 6, 30, 30], "stone": [12, 7, 30, 30], "wood": [8, 5, 30, 30]},
     "available": {"coin": 100, "food": 0, "stone": 10, "wood": 0}, "protected": {"food": 0, "stone": 0, "wood": 0},
     "required": {"food": 0, "stone": 0, "wood": 0}, "pending": {"coin": 0, "food": 0, "stone": 0, "wood": 0},
     "storage": {"food": 150, "stone": 120, "wood": 120}},
]


def tdiv(a, b):
    """Integer division truncating toward zero (GDScript's int /)."""
    q = abs(a) // abs(b)
    return q if (a >= 0) == (b > 0) else -q


def cdiv(a, b):
    return -((-a) // b)


def clamp(v, lo, hi):
    return max(lo, min(hi, v))


def season_of(index):
    return SEASON_CYCLE[((index + 1) // 3) % 4]


def kept_pct(kind, severity, started):
    p = max(0, started - PRESSURE_ORIGIN)
    steps = min(4, max(0, p - 24) // 12)
    return EFFECT[kind][severity] - HARSH[kind][severity] * steps


def quote(good, season, kept, momentum):
    crisis = min(200, 100 + (100 - kept))
    hist = 100 + clamp(tdiv(momentum, 2), -20, 30)
    pct = PRICE_SEASON[good][season] * crisis * hist // 10000
    buy = clamp(cdiv(BASE_BUY[good] * pct, 100), BUY_MIN[good], BUY_MAX[good])
    sell = clamp(BASE_SELL[good] * pct // 100, SELL_MIN[good], SELL_MAX[good])
    supply = max(0, SUPPLY_BASE[good] * SUPPLY_SEASON[good][season] // 100 * kept // 100 - max(0, momentum) // 6)
    demand = max(0, DEMAND_BASE[good] * DEMAND_SEASON[good][season] // 100 - max(0, -momentum) // 6)
    return buy, sell, supply, demand


def momentum_next(m, bought, sold):
    return clamp(tdiv(m * 2, 3) + bought - sold, -MOMENTUM_MAX, MOMENTUM_MAX)


def cost(units, buy):
    return cdiv(units * buy, 10)


def proceeds(units, sell):
    return units * sell // 10


def afford(budget, buy):
    return 0 if budget <= 0 or buy <= 0 else budget * 10 // buy


def order_of(orders, side, urgent):
    goods = [g for g in ORDER_GOODS if orders[g][0] == side]
    return sorted(goods, key=lambda g: (PRIORITIES.index(orders[g][3]), 0 if urgent.get(g, False) else 1, ORDER_GOODS.index(g)))


def market_month(orders, quotes, available, protected, required, pending, storage, cap):
    """Imports, then households take their protected claim, then exports.
    Returns (entries, totals, available, unmet)."""
    avail = dict(available)
    entries = {g: {"side": orders[g][0], "wanted": 0, "filled": 0, "coin": 0, "short": 0, "reasons": []} for g in GOODS}
    budget = max(0, avail["coin"] - pending["coin"])
    urgent = {}
    for g in GOODS:
        side, reserve = orders[g][0], orders[g][1]
        if side == "import":
            measured = avail[g] - pending[g]
            entries[g]["wanted"] = max(0, protected[g] + reserve - measured)
            urgent[g] = measured < protected[g]
    left = cap
    spent = 0
    imports = order_of(orders, "import", urgent)
    for g in imports:
        _, reserve, limit, _, price = orders[g]
        buy, _, supply, _ = quotes[g]
        e = entries[g]
        n = e["wanted"]
        why = []
        if n == 0:
            why.append("reserve_met")
        if n > 0 and price > 0 and buy > price:
            n = 0
            why.append("price_cap")
        for value, reason in ((limit, "limit"), (supply, "supply"), (left, "capacity"),
                              (max(0, storage[g] + protected[g] - avail[g]), "room"), (afford(budget - spent, buy), "coin")):
            if n > value:
                n = value
                why.append(reason)
        c = cost(n, buy)
        left -= n
        spent += c
        avail[g] += n
        avail["coin"] -= c
        e.update(filled=n, coin=c, short=e["wanted"] - n, reasons=why)
    for g in GOODS:
        if orders[g][0] == "off":
            entries[g]["reasons"] = ["off"]
    used_imports = cap - left
    unmet = {"food": 0, "stone": 0, "wood": 0}
    for g in ["food", "wood"]:
        took = min(protected[g], avail[g])
        avail[g] -= took
        unmet[g] = required[g] - took
    earned = 0
    exports = order_of(orders, "export", {})
    for g in exports:
        _, reserve, limit, _, price = orders[g]
        _, sell, _, demand = quotes[g]
        e = entries[g]
        n = max(0, avail[g] - reserve)
        e["wanted"] = n
        why = []
        if unmet[g] > 0:
            n = 0
            why.append("households")
        elif n == 0:
            why.append("surplus")
        if n > 0 and price > 0 and sell < price:
            n = 0
            why.append("price_floor")
        for value, reason in ((limit, "limit"), (demand, "demand"), (left, "capacity")):
            if n > value:
                n = value
                why.append(reason)
        p = proceeds(n, sell)
        left -= n
        earned += p
        avail[g] -= n
        avail["coin"] += p
        e.update(filled=n, coin=p, short=e["wanted"] - n, reasons=why)
    totals = {"budget": budget, "used": cap - left, "left": left, "paid": spent, "earned": earned, "imports": imports,
              "exports": exports, "used_imports": used_imports}
    return entries, totals, avail, unmet


def fixture_lines(fx):
    out = []
    entries, t, avail, unmet = market_month(fx["orders"], fx["quotes"], fx["available"], fx["protected"], fx["required"],
                                            fx["pending"], fx["storage"], fx["cap"])
    for g in ORDER_GOODS:
        e = entries[g]
        out.append("fx %s %s %s wanted=%d filled=%d coin=%d short=%d reasons=%s" % (
            fx["name"], g, e["side"], e["wanted"], e["filled"], e["coin"], e["short"], "+".join(e["reasons"]) or "-"))
    out.append("fx %s total budget=%d used=%d left=%d paid=%d earned=%d imports=%s exports=%s coin=%d food=%d stone=%d wood=%d unmet_food=%d unmet_wood=%d" % (
        fx["name"], t["budget"], t["used"], t["left"], t["paid"], t["earned"], ",".join(t["imports"]) or "-", ",".join(t["exports"]) or "-",
        avail["coin"], avail["food"], avail["stone"], avail["wood"], unmet["food"], unmet["wood"]))
    return out


def trade_lines():
    """The Trade challenge route (docs/P13_REGIONAL_MARKET.md): July 1253, 40
    people (24 adults: 12 Food, 8 Wood), 10 Food, 110 Wood, a severe drought
    from July (world pressure 40), normal summer weather, full rations,
    normal taxes, immigration closed, base capacity 12, no Market. In July:
    Food Import keep 0 up to 12, Wood Export keep 100 up to 12 (standing into
    August). No projects, no sick, no homes are needed, so a month is
    production, imports, households, exports and the store cap."""
    out = []
    origin = 1253 * 12 + 6
    kept = kept_pct("drought", "severe", origin)
    stocks = {"coin": 30, "food": 10, "stone": 10, "wood": 110}
    orders = {"food": ["import", 0, 12, "normal", 0], "stone": ["off", 10, 12, "normal", 0], "wood": ["export", 100, 12, "normal", 0]}
    momentum = {"food": 0, "stone": 0, "wood": 0}
    storage = {"food": 150, "stone": 120, "wood": 120}
    people = 40
    sold = 0
    status = "active"
    for month in range(2):
        index = origin + month
        season = season_of(index)
        quotes = {g: quote(g, season, kept if g == "food" else 100, momentum[g]) for g in GOODS}
        food_made = 12 * 2 * 125 // 100 * kept // 100
        wood_made = 8 * 2 * 100 // 100
        avail = {"coin": stocks["coin"], "food": stocks["food"] + food_made, "stone": stocks["stone"], "wood": stocks["wood"] + wood_made}
        food_need = cdiv(people * 45 * 100, 10000)
        heat_need = cdiv(people * 10 * 0 * 100, 1000000)
        protected = {"food": food_need, "stone": 0, "wood": heat_need}
        entries, t, after, unmet = market_month(orders, quotes, avail, protected, protected, {"coin": 0, "food": 0, "stone": 0, "wood": 0},
                                                storage, 12)
        for g in ["food", "stone", "wood"]:
            after[g] = min(after[g], storage[g])
        bought = {g: entries[g]["filled"] if entries[g]["side"] == "import" else 0 for g in GOODS}
        sales = {g: entries[g]["filled"] if entries[g]["side"] == "export" else 0 for g in GOODS}
        out.append("trade month %d %s quote_food=%d/%d/%d/%d quote_wood=%d/%d/%d/%d food_bought=%d paid=%d wood_sold=%d earned=%d food=%d wood=%d unmet_food=%d unmet_heating=%d" % (
            month + 1, season, *quotes["food"], *quotes["wood"], bought["food"], t["paid"], sales["wood"], t["earned"], after["food"], after["wood"],
            unmet["food"], unmet["wood"]))
        sold += sales["wood"]
        if unmet["food"] > 0 or unmet["wood"] > 0:
            status = "failed"
            break
        momentum = {g: momentum_next(momentum[g], bought[g], sales[g]) for g in GOODS}
        stocks = {"coin": after["coin"], "food": after["food"], "stone": after["stone"], "wood": after["wood"]}
    if status == "active":
        status = "complete" if sold >= 16 else "failed"
    out.append("trade status %s sold=%d" % (status, sold))
    return out


def lines():
    out = []
    kepts = [100, 65, 45, 40, 30, 25, 20, 9]
    moments = [-120, -61, -60, -13, -1, 0, 1, 7, 12, 13, 40, 61, 120]
    for g in GOODS:
        for season in SEASONS:
            for kept in (kepts if g in CRISIS_OF else [100]):
                for m in moments:
                    out.append("quote %s %s %d %d %d %d %d %d" % ((g, season, kept, m) + quote(g, season, kept, m)))
    # Every quote in range: buy above sell, inside the bounds, finite availability.
    checked = 0
    for g in GOODS:
        for season in SEASONS:
            for kept in (range(5, 101) if g in CRISIS_OF else [100]):
                for m in range(-MOMENTUM_MAX, MOMENTUM_MAX + 1):
                    buy, sell, supply, demand = quote(g, season, kept, m)
                    if BUY_MIN[g] <= buy <= BUY_MAX[g] and SELL_MIN[g] <= sell <= SELL_MAX[g] and sell < buy and 0 <= supply <= 30 and 0 <= demand <= 30:
                        checked += 1
        out.append("bounds %s %d min_buy=%d max_sell=%d" % (g, checked, BUY_MIN[g], SELL_MAX[g]))
    for index in [15002, 15006, 15042, 15043, 15045, 15071, 15120]:
        for crises in [[], [("drought", "severe")], [("storms", "extreme")], [("drought", "moderate"), ("storms", "severe")]]:
            momentum = {"food": 30, "stone": -50, "wood": 0}
            season = season_of(index)
            parts = []
            for g in GOODS:
                kept = 100
                for kind, severity in crises:
                    if CRISIS_OF.get(g) == kind:
                        kept = kept_pct(kind, severity, index)
                parts.append("%s=%d/%d/%d/%d" % ((g,) + quote(g, season, kept, momentum[g])))
            label = ",".join("%s_%s" % c for c in crises) or "none"
            out.append("month %d %s %s %s" % (index, season, label, " ".join(parts)))
    for series in [[(12, 0), (12, 0), (0, 0), (0, 0), (0, 0)], [(0, 12), (0, 12), (0, 10), (0, 0), (0, 0), (0, 0)],
                   [(120, 0), (120, 0), (0, 0)], [(0, 1), (1, 0), (0, 1), (0, 0)]]:
        m = 0
        trail = []
        for bought, sold in series:
            m = momentum_next(m, bought, sold)
            trail.append(str(m))
        out.append("momentum %s -> %s" % (" ".join("%d/%d" % s for s in series), " ".join(trail)))
    for markets in range(5):
        out.append("capacity %d %d" % (markets, 12 + 8 * markets))
    for units in [0, 1, 2, 3, 7, 12, 13]:
        for price in [6, 7, 8, 16, 30]:
            out.append("money %d %d cost=%d proceeds=%d afford=%d" % (units, price, cost(units, price), proceeds(units, price), afford(units * 3, price)))
    for fx in FIXTURES:
        out.extend(fixture_lines(fx))
    out.extend(trade_lines())
    return out


def main():
    result = lines()
    digest = hashlib.sha256("\n".join(result).encode("utf-8")).hexdigest()
    if "--quiet" not in sys.argv:
        for line in result:
            print(line)
    else:
        for line in result:
            print(line)
    print(digest)


if __name__ == "__main__":
    main()
