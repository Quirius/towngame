"""Independent reference for the P9 governing-policy rules.

Standard library only; no Godot code is read or executed. It re-implements,
from docs/P9_GOVERNING_POLICIES.md:
  * the household top-up need under each tax stance (food and heating,
    multiplier before the single ceiling) for many populations and heating
    percentages, and the food provided under each ration stance from an
    ample store;
  * the Coin each tax stance brings with the fixture's 3 Coin;
  * the immigration limit against spare homes;
  * expectations, transition shock and grievance over a fixed 40-month
    schedule of tax and ration stances;
  * PCG32 XSH-RR seeded like pcg32_srandom(42, 54) (political stream) with
    bounded draws 0..9999 by rejection sampling, and the P7 political month
    with the policy grievance added to the target;
  * four Governance routes from the documented fixture (June 1252, 40
    people, 12 homes, Food 1, Coin 15, two on food, four on stone, summer:
    food work 125 %, no heating, no crisis): unchanged, prepared (Normal,
    Full, five on food), stalled (Very low, Full, four on food) and an
    alternative (High, Full, six on food).

It prints the same lines as tests/run_p9_reference.gd, which computes them
with the game code and the real P4 month records:

    python -I game/tests/reference/p9_policies_reference.py [--quiet]
"""
import hashlib
import sys

MASK32 = 0xFFFFFFFF
MASK64 = (1 << 64) - 1
MULT = 6364136223846793005

TAX = ["very_low", "low", "normal", "high", "very_high"]
RATION = ["full", "cautious", "strict"]
IMMIGRATION = ["closed", "controlled", "welcoming"]
TAX_COIN = {"very_low": 1, "low": 2, "normal": 3, "high": 5, "very_high": 7}
TOPUP = {"very_low": 80, "low": 90, "normal": 100, "high": 110, "very_high": 120}
RATION_PCT = {"full": 100, "cautious": 75, "strict": 50}
IMMIGRATION_PCT = {"closed": 0, "controlled": 100, "welcoming": 200}
SEVERITY = {"taxation": TAX, "rationing": RATION}
KNOTS = [(80, 59), (85, 130), (90, 350), (95, 1000), (97, 1700), (99, 3000), (100, 5000)]
STEP, SHOCK_PER_STEP, SHOCK_MAX, SHOCK_DECAY, GAP_DIVISOR = 12, 6, 24, 2, 3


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


def food_need(people, tax):
    return ceil_div(people * 30 * TOPUP[tax], 10000)


def heating_need(people, heating_pct, tax):
    return ceil_div(people * 10 * heating_pct * TOPUP[tax], 1000000)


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
        shock = min(SHOCK_MAX, shock + SHOCK_PER_STEP * (new - old))
    elif new < old:
        shock = max(0, shock - SHOCK_PER_STEP * (old - new))
    current = STEP * new
    gap = max(0, current - expectation)
    grievance = gap // GAP_DIVISOR + shock
    after = expectation + (current > expectation) - (current < expectation)
    return grievance, gap, shock, after, max(0, shock - SHOCK_DECAY)


def tables():
    needs = []
    rations = []
    for people in range(14, 135, 4):
        for tax in TAX:
            for heat in (0, 100, 200, 300):
                needs.append("%d,%s,%d,%d,%d" % (people, tax, heat, food_need(people, tax), heating_need(people, heat, tax)))
            for ration in RATION:
                rations.append("%d,%s,%s,%d" % (people, tax, ration, food_need(people, tax) * RATION_PCT[ration] // 100))
    coin = ",".join("%s:%d" % (tax, TAX_COIN[tax]) for tax in TAX)
    immigration = []
    for units in (10, 11, 12, 13):
        spare = max(0, units * 4 - 40)
        for stance in IMMIGRATION:
            immigration.append("%d:%s:%d" % (units, stance, min(spare, 3 * IMMIGRATION_PCT[stance] // 100)))
    return [
        "need table " + hashlib.sha256("\n".join(needs).encode("utf-8")).hexdigest(),
        "ration table " + hashlib.sha256("\n".join(rations).encode("utf-8")).hexdigest(),
        "tax coin " + coin,
        "immigration " + ",".join(immigration),
    ]


# Month (1-based) -> (taxation, rationing) changes of the memory schedule.
SCHEDULE = {1: ("high", None), 4: ("very_high", "cautious"), 9: (None, "strict"), 13: ("normal", None),
            16: ("very_low", "full"), 22: ("very_high", None), 30: ("low", "cautious"), 36: ("normal", "full")}


def memory_schedule():
    stances = {"taxation": "normal", "rationing": "full"}
    memory = {"taxation": [24, 0], "rationing": [0, 0]}
    rows = []
    for month in range(1, 41):
        planned = dict(stances)
        change = SCHEDULE.get(month, (None, None))
        if change[0]:
            planned["taxation"] = change[0]
        if change[1]:
            planned["rationing"] = change[1]
        parts = []
        for family in ("taxation", "rationing"):
            grievance, gap, shock, after, shock_after = family_step(family, stances[family], planned[family], *memory[family])
            parts.append("%d/%d/%d/%d" % (grievance, gap, shock, memory[family][0]))
            memory[family] = [after, shock_after]
        rows.append("%d:%s" % (month, ";".join(parts)))
        stances = planned
    return "memory schedule " + hashlib.sha256("\n".join(rows).encode("utf-8")).hexdigest()


def governance(name, plan, months):
    """The documented Governance fixture under one plan sealed in June."""
    rng = Pcg32(42, 54)
    stances = {"taxation": "very_high", "rationing": "strict"}
    memory = {"taxation": [24, 12], "rationing": [0, 12]}
    unrest, legitimacy, met, status = 85, 30, 0, "active"
    food, coin, streak, workers = 1, 15, 0, 2
    lines = []
    for month in range(1, months + 1):
        if status != "active":
            break
        planned = dict(stances)
        if month == 1 and plan:
            planned = {"taxation": plan[0], "rationing": plan[1]}
            workers = plan[2]
        made = workers * 2 * 125 // 100
        coin += TAX_COIN[planned["taxation"]]
        required = food_need(40, planned["taxation"])
        cap = required * RATION_PCT[planned["rationing"]] // 100
        available = food + made
        supplied = min(cap, available)
        food = available - supplied
        unmet = required - supplied
        hardship = unmet > 0
        grievances = []
        for family in ("taxation", "rationing"):
            grievance, gap, shock, after, shock_after = family_step(family, stances[family], planned[family], *memory[family])
            grievances.append(grievance)
            memory[family] = [after, shock_after]
        stances = planned
        food_bp = 0 if unmet <= 0 else min(10000, unmet * 10000 // required)
        base = food_bp
        amplify = 100 + 15 * min(streak, 6) if hardship else 100
        hardship_target = min(100, (base * amplify // 100 + 50) // 100)
        target = min(100, hardship_target + sum(grievances))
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
        streak = streak + 1 if hardship else 0
        if overthrown:
            status = "overthrown"
        elif not hardship and unrest < 80:
            met = min(3, met + 1)
            if met >= 3 and coin >= 24:
                status = "complete"
        else:
            met = 0
        # Emigration (after two hard months) would change the town; no documented
        # route continues past such a month.
        assert streak < 2 or status != "active", "route %s continues after emigration" % name
        lines.append("governance %s month=%d food=%d/%d/%d coin=%d grievance=%d+%d target=%d unrest=%d legitimacy=%d risk=%d roll=%d met=%d status=%s" % (
            name, month, required, cap, supplied, coin, grievances[0], grievances[1], target, unrest, legitimacy, risk_bp, roll, met, status))
    return lines


def main():
    quiet = "--quiet" in sys.argv[1:]
    lines = tables()
    lines.append(memory_schedule())
    lines += governance("unchanged", None, 24)
    lines += governance("prepared", ("normal", "full", 5), 24)
    lines += governance("stalled", ("very_low", "full", 4), 3)
    lines += governance("alternative", ("high", "full", 6), 24)
    digest = hashlib.sha256("\n".join(lines).encode("utf-8")).hexdigest()
    if not quiet:
        print("P9 policy reference (Python, standard library only)")
    for line in lines:
        print(line)
    print(digest)


if __name__ == "__main__":
    main()
