"""Independent reference for the P10 monthly score and the Score challenge.

Standard library only; no Godot code is read or executed. It re-implements,
from docs/P10_CHRONICLE_SCORING.md:
  * the monthly score: base = residents + development (0 without residents),
    food and heating coverage = floor(supplied x 10000 / required) (10000
    when nothing is required), homes coverage = min(10000, floor(places x
    10000 / residents)) (0 without residents), coverage = the lowest of the
    three, multiplier = 10000 + 100 x min(100, max(0, pressure)) and points =
    floor(base x coverage x multiplier / 10^8), 0 for an overthrown month;
    checked over a table of 3,600 combinations;
  * the Score challenge on the P9 Governance fixture (June 1252, 40 people
    in 12 homes of 4, Food 1, two on food, summer food work 125 %, no
    heating, no crisis, Closed immigration, PCG32 political stream (42, 54)),
    with the P9 policy grievance, the P7 political month, the P3 emigration
    after two hard months (4 people, largest remainder over adults, children
    and elders) and the P10 status: overthrown first, complete with 150
    points after three survived months, failed after three months below it.
    Routes: unchanged, prepared (Normal, Full, five on food) and underfed
    (Normal, Full, four on food).

It prints the same lines as tests/run_p10_reference.gd, which computes them
with the game code and the real P4 month records:

    python -I game/tests/reference/p10_chronicle_reference.py [--quiet]
"""
import hashlib
import sys

MASK32 = 0xFFFFFFFF
MASK64 = (1 << 64) - 1
MULT = 6364136223846793005
BP = 10000

TAX = ["very_low", "low", "normal", "high", "very_high"]
RATION = ["full", "cautious", "strict"]
TOPUP = {"very_low": 80, "low": 90, "normal": 100, "high": 110, "very_high": 120}
RATION_PCT = {"full": 100, "cautious": 75, "strict": 50}
SEVERITY = {"taxation": TAX, "rationing": RATION}
KNOTS = [(80, 59), (85, 130), (90, 350), (95, 1000), (97, 1700), (99, 3000), (100, 5000)]
TARGET, MIN_SURVIVED, WINDOW = 150, 3, 3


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


def ceil_div(a, b):
    return -(-a // b)


def coverage(supplied, required):
    if required <= 0 or supplied >= required:
        return BP
    return max(0, supplied) * BP // required


def shelter(places, people):
    if people <= 0:
        return 0
    if places >= people:
        return BP
    return max(0, places) * BP // people


def multiplier(pressure):
    return BP + 100 * min(100, max(0, pressure))


def points(people, development, food, heating, places, pressure, survived=True):
    base = people + development if people > 0 else 0
    cover = min(coverage(*food), coverage(*heating), shelter(places, people))
    return (base * cover * multiplier(pressure) // (BP * BP)) if survived else 0, cover


def table():
    rows = []
    for people in (0, 1, 7, 40, 123):
        for development in (0, 6, 17):
            for food in ((0, 0), (5, 0), (0, 12), (11, 12), (12, 12), (6, 15)):
                for heating in ((0, 0), (3, 4)):
                    for places in (0, 30, 40, 48):
                        for pressure in (-3, 0, 27, 100, 150):
                            value, cover = points(people, development, food, heating, places, pressure)
                            rows.append("%d,%d,%d/%d,%d/%d,%d,%d:%d,%d" % (people, development, food[0], food[1], heating[0], heating[1],
                                                                       places, pressure, cover, value))
    return "score table %d %s" % (len(rows), hashlib.sha256("\n".join(rows).encode("utf-8")).hexdigest())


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


def family_step(family, before, planned, expectation, shock):
    old, new = SEVERITY[family].index(before), SEVERITY[family].index(planned)
    if new > old:
        shock = min(24, shock + 6 * (new - old))
    elif new < old:
        shock = max(0, shock - 6 * (old - new))
    current = 12 * new
    gap = max(0, current - expectation)
    after = expectation + (current > expectation) - (current < expectation)
    return gap // 3 + shock, after, max(0, shock - 2)


def apportion(total, groups):
    """Largest remainder of total over the groups (ties in group order)."""
    people = sum(groups)
    shares = [total * g // people for g in groups]
    remainders = [total * g % people for g in groups]
    left = total - sum(shares)
    for i in sorted(range(len(groups)), key=lambda i: (-remainders[i], i))[:left]:
        shares[i] += 1
    return shares


def scoring(name, plan):
    """The Score challenge under one plan sealed in June 1252."""
    rng = Pcg32(42, 54)
    stances = {"taxation": "very_high", "rationing": "strict"}
    memory = {"taxation": [24, 12], "rationing": [0, 12]}
    unrest, legitimacy = 85, 30
    food, streak, workers = 1, 0, 2
    groups = [20, 12, 8]
    total, sealed, status = 0, 0, "active"
    lines = []
    for month in range(1, 7):
        if status != "active":
            break
        planned = dict(stances)
        if month == 1 and plan:
            planned = {"taxation": plan[0], "rationing": plan[1]}
            workers = plan[2]
        people = sum(groups)
        made = workers * 2 * 125 // 100
        required = ceil_div(people * 30 * TOPUP[planned["taxation"]], 10000)
        cap = required * RATION_PCT[planned["rationing"]] // 100
        available = food + made
        supplied = min(cap, available)
        food = available - supplied
        unmet = required - supplied
        hardship = unmet > 0
        grievance = 0
        for family in ("taxation", "rationing"):
            value, after, shock_after = family_step(family, stances[family], planned[family], *memory[family])
            grievance += value
            memory[family] = [after, shock_after]
        stances = planned
        food_bp = 0 if unmet <= 0 else min(10000, unmet * 10000 // required)
        amplify = 100 + 15 * min(streak, 6) if hardship else 100
        target = min(100, min(100, (food_bp * amplify // 100 + 50) // 100) + grievance)
        if target > unrest:
            unrest = min(target, unrest + 10)
        elif target < unrest:
            unrest = max(target, unrest - 6)
        gain = 0 if hardship else 1
        erosion = max(1, min(4, (food_bp + 2499) // 2500)) if hardship and streak >= 1 else 0
        legitimacy = max(0, min(100, legitimacy + gain - erosion))
        overthrown = rng.bounded(0, 9999) < risk(unrest, legitimacy)
        pressure = 27 + month - 1
        value, cover = points(people, 0, (supplied, required), (0, 0), 48, pressure, not overthrown)
        total += value
        sealed += 1
        if overthrown:
            status = "overthrown"
        elif sealed >= MIN_SURVIVED and total >= TARGET:
            status = "complete"
        elif sealed >= WINDOW:
            status = "failed"
        streak = streak + 1 if hardship else 0
        if streak >= 2:
            leaving = apportion(min(4, people), groups)
            groups = [g - n for g, n in zip(groups, leaving)]
        lines.append("scoring %s month=%d people=%d food=%d/%d heating=0/0 homes=48 pressure=%d coverage=%d points=%d total=%d status=%s" % (
            name, month, people, supplied, required, pressure, cover, value, total, status))
    return lines


def main():
    quiet = "--quiet" in sys.argv[1:]
    lines = [table()]
    lines += scoring("unchanged", None)
    lines += scoring("prepared", ("normal", "full", 5))
    lines += scoring("underfed", ("normal", "full", 4))
    digest = hashlib.sha256("\n".join(lines).encode("utf-8")).hexdigest()
    if not quiet:
        print("P10 chronicle reference (Python, standard library only)")
    for line in lines:
        print(line)
    print(digest)


if __name__ == "__main__":
    main()
