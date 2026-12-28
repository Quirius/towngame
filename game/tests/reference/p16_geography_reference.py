"""Independent P16 Starting Geography reference (no Godot code is read).

Computes, from docs/P16_STARTING_GEOGRAPHY.md alone, every region's derived
percentages (archetype + trait, neutral fixture included), the region drawn
for run numbers 1-600 on the geography stream (PCG32 XSH-RR, seed = run
number, stream 16017; archetype then trait, equal weights), the regional job
yield with its carry of hundredths, the crisis severity rounding, the market
availability of every good in every season (P13 quote, no momentum, no
crisis), the regional trade capacity, and the Timber Road route and its
unchanged plan month by month. Prints one line per case and, last, the
SHA-256 of the lines before it; tests/run_p16_reference.gd must print every
line from the real P16 functions and resolver (scripts/verify_p16.ps1).

Run: python -I tests/reference/p16_geography_reference.py [--quiet]
"""
import hashlib
import sys

M64 = (1 << 64) - 1
MULT = 6364136223846793005
STREAM = 16017

ARCHETYPES = ["plains", "uplands", "crossroads"]
TRAITS = {"plains": ["rich_soil", "open_fields"], "uplands": ["dense_forest", "rocky_ridge"], "crossroads": ["river_port", "sheltered_bend"]}
RESOURCES = ["food", "stone", "wood"]
GOODS = ["food", "planks", "stone", "wood"]
CRISES = ["drought", "storms", "epidemic"]
# Percentage-point deltas (docs/P16_STARTING_GEOGRAPHY.md, Tables).
BASE = {
    "plains": {"production": {"food": 15, "wood": -10}, "capacity": 0, "supply": {"food": 15, "wood": -10}, "demand": {"food": 10},
               "crisis": {"drought": 20}},
    "uplands": {"production": {"food": -10, "stone": 15, "wood": 15}, "capacity": -20, "supply": {"food": -25},
                "demand": {"stone": 10, "wood": 10}, "crisis": {"drought": -10}},
    "crossroads": {"production": {"stone": -10}, "capacity": 20, "supply": {"food": 15, "planks": 15, "stone": 15, "wood": 15},
                   "demand": {"food": 15, "planks": 15, "stone": 15, "wood": 15}, "crisis": {"epidemic": 10, "storms": 20}},
}
TRAIT = {
    "rich_soil": {"production": {"food": 10}, "crisis": {"drought": 5}},
    "open_fields": {"capacity": 10, "crisis": {"storms": 15}},
    "dense_forest": {"production": {"food": -5, "wood": 10}},
    "rocky_ridge": {"production": {"stone": 10}, "crisis": {"storms": 15}},
    "river_port": {"capacity": 5, "crisis": {"epidemic": 15}},
    "sheltered_bend": {"capacity": -10, "crisis": {"storms": -15}},
}
PCT_MIN, PCT_MAX = 75, 125

# P13 market (docs/P13_MARKET*.md): summer and the other seasons, no momentum.
SUPPLY_BASE = {"food": 18, "stone": 12, "wood": 16}
SUPPLY_SEASON = {"food": {"spring": 90, "summer": 120, "autumn": 130, "winter": 70},
                 "stone": {"spring": 100, "summer": 110, "autumn": 100, "winter": 80},
                 "wood": {"spring": 110, "summer": 120, "autumn": 100, "winter": 70}}
DEMAND_BASE = {"food": 14, "stone": 10, "wood": 16}
DEMAND_SEASON = {"food": {"spring": 110, "summer": 90, "autumn": 90, "winter": 110},
                 "stone": {"spring": 110, "summer": 110, "autumn": 100, "winter": 80},
                 "wood": {"spring": 90, "summer": 80, "autumn": 110, "winter": 130}}
PRICE_SEASON = {"stone": {"summer": 95}, "wood": {"summer": 85}}
BASE_SELL = {"stone": 7, "wood": 5}
SELL_MIN = {"stone": 3, "wood": 2}
SELL_MAX = {"stone": 9, "wood": 5}
SEASONS = ["spring", "summer", "autumn", "winter"]


def tdiv(a, b):
    """Integer division truncating toward zero (GDScript)."""
    q = abs(a) // abs(b)
    return q if (a >= 0) == (b > 0) else -q


class Pcg:
    def __init__(self, seed, stream):
        self.state = 0
        self.inc = ((stream << 1) | 1) & M64
        self._step()
        self.state = (self.state + seed) & M64
        self._step()

    def _step(self):
        old = self.state
        self.state = (old * MULT + self.inc) & M64
        x = (((old >> 18) ^ old) >> 27) & 0xFFFFFFFF
        rot = old >> 59
        return ((x >> rot) | (x << ((32 - rot) & 31))) & 0xFFFFFFFF

    def int_range(self, low, high):
        span = high - low + 1
        limit = (1 << 32) - ((1 << 32) % span)
        r = self._step()
        while r >= limit:
            r = self._step()
        return low + r % span


def region_of_run(serial):
    rng = Pcg(max(0, serial), STREAM)
    archetype = ARCHETYPES[rng.int_range(0, len(ARCHETYPES) - 1)]
    traits = TRAITS[archetype]
    return archetype, traits[rng.int_range(0, len(traits) - 1)]


def delta(region, category, key=None):
    a, t = region
    if a == "neutral":
        return 0
    base = BASE[a].get(category, {} if key else 0)
    extra = TRAIT[t].get(category, {} if key else 0)
    if key is None:
        return base + extra
    return base.get(key, 0) + extra.get(key, 0)


def pct(region, category, key=None):
    return min(PCT_MAX, max(PCT_MIN, 100 + delta(region, category, key)))


def kept_after(region, kind, kept):
    if kept >= 100:
        return 100
    if pct(region, "crisis", kind) == 100:
        return kept
    return min(100, max(1, 100 - ((100 - kept) * pct(region, "crisis", kind) + 50) // 100))


def sick_after(region, sick):
    if sick <= 0:
        return 0
    return min(100, max(0, (sick * pct(region, "crisis", "epidemic") + 50) // 100))


def regions():
    out = []
    for a in ARCHETYPES:
        for t in TRAITS[a]:
            out.append((a, t))
    return out + [("neutral", "none")]


def key(region):
    return "%s:%s" % region


def route(unchanged):
    """Timber Road: Wooded uplands, Dense forest (food 85%, stone 115%, wood 125%,
    capacity 80% of 20 = 16, stone and wood buyers 110%), June-August 1256,
    a normal summer (food 125%, no heating), 40 people eating 18 Food."""
    region = ("uplands", "dense_forest")
    food, stone, wood, coin = 2, 10, 16, 4
    hands = (8, 4, 6) if unchanged else (9, 8, 8)
    idle = 30 - sum(hands)
    carry = {"food": 0, "stone": 0, "wood": 0}
    momentum = {"stone": 0, "wood": 0}
    capacity = 20 * pct(region, "capacity") // 100
    exported, out, status = 0, [], "active"
    for month in range(1, 4):
        healthy = {"food": hands[0] * 2 * 125 // 100, "stone": hands[1], "wood": hands[2] * 2}
        made = {}
        for r in RESOURCES:
            units = healthy[r] * pct(region, "production", r) + carry[r]
            made[r] = units // 100
            carry[r] = units % 100
        food += made["food"]
        stone += made["stone"]
        wood += made["wood"]
        short = max(0, 18 - food)
        food = max(0, food - 18)
        left = capacity
        earned = 0
        sold = {"stone": 0, "wood": 0}
        if not unchanged:
            for good, reserve in (("wood", 20), ("stone", 10)):
                m = momentum[good]
                hist = 100 + min(30, max(-20, tdiv(m, 2)))
                price = PRICE_SEASON[good]["summer"] * 100 * hist // 10000
                sell = min(SELL_MAX[good], max(SELL_MIN[good], BASE_SELL[good] * price // 100))
                demand = max(0, DEMAND_BASE[good] * DEMAND_SEASON[good]["summer"] // 100 - max(0, -m) // 6)
                demand = demand * pct(region, "demand", good) // 100
                stock = stone if good == "stone" else wood
                n = min(max(0, stock - reserve), 12, demand, left)
                left -= n
                sold[good] = n
                earned += n * sell // 10
            stone -= sold["stone"]
            wood -= sold["wood"]
            for good in ("stone", "wood"):
                momentum[good] = min(120, max(-120, tdiv(momentum[good] * 2, 3) - sold[good]))
        tax = ((30 - idle) * 20 + idle * 5) // 100
        coin += earned + tax
        stone = min(stone, 120)
        wood = min(wood, 120)
        exported += sold["stone"] + sold["wood"]
        if short > 0:
            status = "failed"
        elif month == 3:
            status = "complete" if exported >= 40 and coin >= 30 else "failed"
        out.append("%s month=%d food=%d stone=%d wood=%d coin=%d sold_wood=%d sold_stone=%d exported=%d tax=%d status=%s" % (
            "unchanged" if unchanged else "route", month, food, stone, wood, coin, sold["wood"], sold["stone"], exported, tax, status))
        if status != "active":
            break
    return out


def main():
    lines = []
    for region in regions():
        production = ",".join(str(pct(region, "production", r)) for r in RESOURCES)
        supply = ",".join(str(pct(region, "supply", g)) for g in GOODS)
        demand = ",".join(str(pct(region, "demand", g)) for g in GOODS)
        crisis = ",".join(str(pct(region, "crisis", k)) for k in CRISES)
        lines.append("coef region=%s production=%s capacity=%d supply=%s demand=%s crisis=%s" % (
            key(region), production, pct(region, "capacity"), supply, demand, crisis))
    counts = {}
    for serial in range(1, 601):
        r = region_of_run(serial)
        counts[key(r)] = counts.get(key(r), 0) + 1
        if serial <= 120:
            lines.append("draw run=%d region=%s" % (serial, key(r)))
    lines.append("draws 1-600 " + " ".join("%s=%d" % (key(r), counts.get(key(r), 0)) for r in regions()[:-1]))
    for amount in (0, 1, 7, 8, 16, 18, 22, 37, 60):
        for p in (85, 90, 100, 110, 115, 125):
            for carry in (0, 20, 70, 99):
                units = amount * p + carry
                lines.append("yield amount=%d pct=%d carry=%d made=%d carry_after=%d" % (amount, p, carry, units // 100, units % 100))
    for region in regions():
        drought = ",".join(str(kept_after(region, "drought", k)) for k in (40, 50, 55, 65, 75, 80, 100))
        storms = ",".join(str(kept_after(region, "storms", k)) for k in (40, 50, 55, 65, 75, 80, 100))
        epidemic = ",".join(str(sick_after(region, s)) for s in (0, 10, 20, 30))
        lines.append("harm region=%s drought=%s storms=%s epidemic=%s" % (key(region), drought, storms, epidemic))
    for region in regions():
        for season in SEASONS:
            for good in ("food", "stone", "wood"):
                supply = SUPPLY_BASE[good] * SUPPLY_SEASON[good][season] // 100 * 100 // 100
                demand = DEMAND_BASE[good] * DEMAND_SEASON[good][season] // 100
                lines.append("market region=%s season=%s good=%s supply=%d/%d demand=%d/%d" % (
                    key(region), season, good, supply * pct(region, "supply", good) // 100, supply,
                    demand * pct(region, "demand", good) // 100, demand))
        lines.append("capacity region=%s %s" % (key(region), " ".join(
            "%d->%d" % (base, base * pct(region, "capacity") // 100) for base in (12, 20, 28, 36))))
    lines.extend(route(False))
    lines.extend(route(True))
    digest = hashlib.sha256("\n".join(lines).encode("utf-8")).hexdigest()
    quiet = "--quiet" in sys.argv
    for line in lines:
        print(line)
    print(digest)
    if not quiet:
        print("%d lines" % len(lines), file=sys.stderr)


if __name__ == "__main__":
    main()
