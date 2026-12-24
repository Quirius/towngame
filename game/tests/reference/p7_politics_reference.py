"""Independent reference for the P7 political rules and the fixed political stream.

Standard library only; no Godot code is read or executed. It re-implements,
from docs/P7_POLITICAL_STABILITY.md:
  * PCG32 XSH-RR seeded like pcg32_srandom(42, 54) and the bounded roll
    0..9999 by rejection sampling;
  * the overthrow risk table (Unrest 0..100 x Legitimacy 0..100);
  * the political month (pressure, Unrest step, Legitimacy, risk, roll);
  * both documented Political crisis routes, using the documented household
    figures of each month (prepared: every month fully supplied; unchanged:
    March short 10 of 15 food and 3 of 5 wood, nobody overcrowded).

It prints the same lines as tests/run_p7_reference.gd, which computes them
with the game code and the real P4 month records:

    python -I game/tests/reference/p7_politics_reference.py [--quiet]
"""
import hashlib
import sys

MASK32 = 0xFFFFFFFF
MASK64 = (1 << 64) - 1
MULT = 6364136223846793005

KNOTS = [(80, 59), (85, 130), (90, 350), (95, 1000), (97, 1700), (99, 3000), (100, 5000)]


class Pcg32:
    def __init__(self, seed, seq):
        self.state = 0
        self.inc = ((seq << 1) | 1) & MASK64
        self.step()
        self.state = (self.state + seed) & MASK64
        self.step()
        self.draws = 0

    def step(self):
        old = self.state
        self.state = (old * MULT + self.inc) & MASK64
        xorshifted = (((old >> 18) ^ old) >> 27) & MASK32
        rot = old >> 59
        return ((xorshifted >> rot) | (xorshifted << ((32 - rot) & 31))) & MASK32

    def next_u32(self):
        self.draws += 1
        return self.step()

    def bounded(self, low, high):
        span = high - low + 1
        limit = (1 << 32) - ((1 << 32) % span)
        r = self.next_u32()
        while r >= limit:
            r = self.next_u32()
        return low + r % span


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
    if base == 0:
        return 0
    return min(5000, (base * (400 - 3 * legitimacy) + 200) // 400)


def fraction(part, whole):
    if whole <= 0 or part <= 0:
        return 0
    return min(10000, part * 10000 // whole)


def step_unrest(unrest, target):
    if target > unrest:
        unrest = min(target, unrest + 10)
    elif target < unrest:
        unrest = max(target, unrest - 6)
    return max(0, min(100, unrest))


def month(unrest, legitimacy, food_unmet, food_required, heat_unmet, heat_required, overcrowded, population, streak,
          diverted, rng):
    food_bp = fraction(food_unmet, food_required)
    heat_bp = fraction(heat_unmet, heat_required)
    house_bp = fraction(overcrowded, population)
    hardship = food_unmet > 0 or heat_unmet > 0 or overcrowded > 0
    base = (100 * food_bp + 70 * heat_bp + 55 * house_bp) // 100
    amplify = 100 + 15 * min(streak, 6) if hardship else 100
    pressure = base * amplify // 100
    target = min(100, (pressure + 50) // 100)
    gain = 1 if not hardship and diverted == 0 else 0
    erosion = max(1, min(4, (base + 2499) // 2500)) if hardship and streak >= 1 else 0
    cost = 3 if diverted > 0 else 0
    unrest_after = step_unrest(unrest, target)
    legitimacy_after = max(0, min(100, legitimacy + gain - erosion - cost))
    risk_bp = risk(unrest_after, legitimacy_after)
    roll = rng.bounded(0, 9999)
    return unrest_after, legitimacy_after, risk_bp, roll, roll < risk_bp, not hardship


def route(name, months):
    rng = Pcg32(42, 54)
    unrest, legitimacy, met, status = 92, 25, 0, "active"
    lines = []
    for index, needs in enumerate(months):
        if status != "active":
            break
        unrest, legitimacy, risk_bp, roll, overthrown, supplied = month(unrest, legitimacy, *needs, rng)
        if overthrown:
            status = "overthrown"
        elif supplied and unrest < 80:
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
    table = "\n".join("%d,%d,%d" % (u, l, risk(u, l)) for u in range(101) for l in range(101))
    rng = Pcg32(42, 54)
    rolls = [rng.bounded(0, 9999) for _ in range(6)]
    supplied = (0, 15, 0, 5, 0, 48, 0, 0)
    lines = ["risk table " + hashlib.sha256(table.encode("utf-8")).hexdigest(),
             "rolls " + ",".join(str(r) for r in rolls)]
    lines += route("prepared", [supplied] * 5)
    lines += route("unchanged", [(10, 15, 3, 5, 0, 48, 0, 0)])
    digest = hashlib.sha256("\n".join(lines).encode("utf-8")).hexdigest()
    if not quiet:
        print("P7 political reference (Python, standard library only)")
    for line in lines:
        print(line)
    print(digest)


if __name__ == "__main__":
    main()
