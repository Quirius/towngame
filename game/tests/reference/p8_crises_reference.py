"""Independent reference for the P8 crisis rules and the fixed event stream.

Standard library only; no Godot code is read or executed. It re-implements,
from docs/P8_CRISES_ESCALATION.md:
  * PCG32 XSH-RR seeded like pcg32_srandom(1250, 8) (event stream) and
    pcg32_srandom(42, 54) (political stream), bounded draws 0..9999 by
    rejection sampling;
  * the chance, severity and duration tables (pressure 0..240, every kind,
    season and vulnerability step);
  * the epidemic split by largest remainder and the drought/storm yields of
    the documented Compound crisis March for both documented plans;
  * both documented Compound crisis routes from the documented household
    figures of each month (prepared: every month fully supplied; unchanged:
    March short 14 of 17 food and 2 of 6 heating wood, April short 15 of 17
    and 2 of 6, nobody overcrowded) and the documented crisis calendar.

It prints the same lines as tests/run_p8_reference.gd, which computes them
with the game code and the real P4 month records:

    python -I game/tests/reference/p8_crises_reference.py [--quiet]
"""
import hashlib
import sys

MASK32 = 0xFFFFFFFF
MASK64 = (1 << 64) - 1
MULT = 6364136223846793005

KINDS = ["drought", "storms", "epidemic"]
SEASONS = ["spring", "summer", "autumn", "winter"]
WEIGHT = {
    "drought": {"spring": 50, "summer": 200, "autumn": 75, "winter": 25},
    "storms": {"spring": 75, "summer": 50, "autumn": 150, "winter": 125},
    "epidemic": {"spring": 100, "summer": 75, "autumn": 75, "winter": 150},
}
DURATION = {"drought": (3, 6), "storms": (2, 4), "epidemic": (3, 5)}
KNOTS = [(80, 59), (85, 130), (90, 350), (95, 1000), (97, 1700), (99, 3000), (100, 5000)]


class Pcg32:
    def __init__(self, seed, seq):
        self.state = 0
        self.inc = ((seq << 1) | 1) & MASK64
        self.step()
        self.state = (self.state + seed) & MASK64
        self.step()

    def step(self):
        old = self.state
        self.state = (old * MULT + self.inc) & MASK64
        xorshifted = (((old >> 18) ^ old) >> 27) & MASK32
        rot = old >> 59
        return ((xorshifted >> rot) | (xorshifted << ((32 - rot) & 31))) & MASK32

    def bounded(self, low, high):
        span = high - low + 1
        limit = (1 << 32) - ((1 << 32) % span)
        r = self.step()
        while r >= limit:
            r = self.step()
        return low + r % span


def chance(kind, pressure, season, vulnerability):
    return min(6000, (pressure * pressure // 4) * WEIGHT[kind][season] * (100 + vulnerability) // 10000)


def severe(pressure):
    return min(9000, pressure * 60)


def extreme(pressure):
    return max(0, min(7000, (pressure - 36) * 50))


def duration_range(kind, pressure):
    low, high = DURATION[kind]
    return low, high + min(3, pressure // 36)


def apportion(counts, amount):
    total = sum(count for _, count in counts)
    shares = {name: count * amount // total for name, count in counts}
    order = sorted(range(len(counts)), key=lambda i: (-(counts[i][1] * amount % total), i))
    for i in order[:amount - sum(shares.values())]:
        shares[counts[i][0]] += 1
    return shares


def march(name, food, stone, wood):
    adults = 24
    absent = -(-adults * 20 // 100)
    shares = apportion([("food", food), ("stone", stone), ("wood", wood), ("idle", adults - food - stone - wood)], absent)
    made_food = (food - shares["food"]) * 2 * 100 // 100 * 65 // 100
    made_wood = (wood - shares["wood"]) * 2 * 75 // 100
    made_stone = stone - shares["stone"]
    return "compound march %s absent=%d food:%d,stone:%d,wood:%d,idle:%d food=%d wood=%d stone=%d" % (
        name, absent, shares["food"], shares["stone"], shares["wood"], shares["idle"], made_food, made_wood, made_stone)


def base_risk(unrest):
    if unrest < 80:
        return 0
    for (lu, lb), (hu, hb) in zip(KNOTS, KNOTS[1:]):
        if lu <= unrest <= hu:
            span = hu - lu
            return lb + ((hb - lb) * (unrest - lu) * 2 + span) // (2 * span)
    return KNOTS[-1][1]


def risk(unrest, legitimacy):
    base = base_risk(unrest)
    return 0 if base == 0 else min(5000, (base * (400 - 3 * legitimacy) + 200) // 400)


def fraction(part, whole):
    return 0 if whole <= 0 or part <= 0 else min(10000, part * 10000 // whole)


def route(name, months):
    rng = Pcg32(42, 54)
    unrest, legitimacy, met, status = 85, 30, 0, "active"
    lines = []
    for index, (food_unmet, food_required, heat_unmet, heat_required, streak, during, after) in enumerate(months):
        if status != "active":
            break
        hardship = food_unmet > 0 or heat_unmet > 0
        base = (100 * fraction(food_unmet, food_required) + 70 * fraction(heat_unmet, heat_required)) // 100
        amplify = 100 + 15 * min(streak, 6) if hardship else 100
        target = min(100, (base * amplify // 100 + 50) // 100)
        if target > unrest:
            unrest = min(target, unrest + 10)
        elif target < unrest:
            unrest = max(target, unrest - 6)
        gain = 0 if hardship else 1
        erosion = max(1, min(4, (base + 2499) // 2500)) if hardship and streak >= 1 else 0
        legitimacy = max(0, min(100, legitimacy + gain - erosion))
        risk_bp = risk(unrest, legitimacy)
        roll = rng.bounded(0, 9999)
        overthrown = roll < risk_bp
        if overthrown:
            status = "overthrown"
        elif not hardship and unrest < 80 and not during and not after:
            met += 1
            if met >= 3:
                status = "complete"
        else:
            met = 0
        lines.append("%s month=%d unrest=%d legitimacy=%d risk=%d roll=%d overthrown=%s met=%d status=%s" % (
            name, index + 1, unrest, legitimacy, risk_bp, roll, "true" if overthrown else "false", met, status))
    return lines


def main():
    quiet = "--quiet" in sys.argv[1:]
    chances = "\n".join("%d,%s,%s,%d,%d" % (p, kind, season, v, chance(kind, p, season, v))
                        for p in range(241) for kind in KINDS for season in SEASONS for v in (0, 25, 50))
    severities = "\n".join("%d,%d,%d" % (p, severe(p), extreme(p)) for p in range(241))
    durations = "\n".join("%d,%s,%d,%d" % ((p, kind) + duration_range(kind, p)) for p in range(241) for kind in KINDS)
    events = Pcg32(1250, 8)
    rolls = [events.bounded(0, 9999) for _ in range(27)]
    lines = ["chance table " + hashlib.sha256(chances.encode("utf-8")).hexdigest(),
             "severity table " + hashlib.sha256(severities.encode("utf-8")).hexdigest(),
             "duration table " + hashlib.sha256(durations.encode("utf-8")).hexdigest(),
             "event rolls " + ",".join(str(r) for r in rolls),
             march("prepared", 18, 0, 6),
             march("unchanged", 3, 17, 4)]
    calendar = [(True, True), (True, True), (True, False), (False, False), (False, False), (False, False)]
    lines += route("prepared", [(0, 17, 0, 6, 0) + c for c in calendar])
    lines += route("unchanged", [(14, 17, 2, 6, 0, True, True), (15, 17, 2, 6, 1, True, True)])
    digest = hashlib.sha256("\n".join(lines).encode("utf-8")).hexdigest()
    if not quiet:
        print("P8 crisis reference (Python, standard library only)")
    for line in lines:
        print(line)
    print(digest)


if __name__ == "__main__":
    main()
