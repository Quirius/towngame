"""Independent reference for the P12 balance formulas (docs/P12_BALANCE.md).

Written from the documented rules, not from the GDScript. It prints one line
per case; tests/run_p12_reference.gd prints the same lines from the real P12
functions (P12Rules, P12Crises, P12Policy, P12Score and the shared P4
absent-share helper) and scripts/verify_p12.ps1 requires every line here to
appear there. The last line is the SHA-256 of all lines before it.

Run: python -I tests/reference/p12_balance_reference.py [--quiet]
"""
import hashlib
import sys

KINDS = {
    # base upfront (coin, food, stone, wood), unit cost, work units, growth %
    "farm": ((10, 0, 2, 6), (0, 0, 0, 1), 8, 20),
    "granary": ((8, 0, 6, 8), (0, 0, 1, 1), 8, 25),
    "logging_camp": ((8, 0, 3, 2), (0, 1, 0, 0), 8, 20),
    "quarry": ((12, 0, 0, 4), (0, 1, 0, 1), 10, 20),
    "stockyard": ((8, 0, 4, 8), (0, 0, 0, 1), 8, 25),
}
TAX_WORK = {"very_low": 8, "low": 14, "normal": 20, "high": 30, "very_high": 40}
TAX_IDLE = {"very_low": 2, "low": 3, "normal": 5, "high": 7, "very_high": 9}
STANCES = ["very_low", "low", "normal", "high", "very_high"]
SEASON_WEIGHT = {
    "drought": {"spring": 50, "summer": 200, "autumn": 75, "winter": 25},
    "storms": {"spring": 75, "summer": 50, "autumn": 150, "winter": 125},
    "epidemic": {"spring": 100, "summer": 75, "autumn": 75, "winter": 150},
}
DURATION = {"drought": (3, 6), "storms": (3, 5), "epidemic": (2, 4)}
EFFECT = {
    "drought": {"moderate": 65, "severe": 45, "extreme": 30},
    "storms": {"moderate": 60, "severe": 40, "extreme": 25},
    "epidemic": {"moderate": 15, "severe": 25, "extreme": 30},
}
HARSH_CUT = {"drought": {"moderate": 3, "severe": 5, "extreme": 5}, "storms": {"moderate": 3, "severe": 5, "extreme": 4}}
LATE_ADD = {"moderate": 2, "severe": 3, "extreme": 4}
YEAR_POINTS = [100, 90, 80, 70, 60, 50, 40, 30, 25, 20, 15, 10]
POP = [(50, 30), (75, 40), (100, 50), (150, 60), (200, 70), (300, 80), (400, 90), (600, 100), (800, 110), (1000, 120)]
WORK = [(24, 20), (36, 30), (50, 40), (70, 50), (100, 60), (140, 70), (200, 80), (280, 90), (400, 100)]


def ceil_div(a, b):
    return -((-a) // b)


def cost(kind, tier):
    upfront, unit, units, growth = KINDS[kind]
    scale = 100 + growth * tier
    up = [ceil_div(v * scale, 100) for v in upfront]
    work = ceil_div(units * scale, 100)
    return up, work


def tax(stance, working, resting):
    return (working * TAX_WORK[stance] + resting * TAX_IDLE[stance]) // 100


def housing(people, homes, openings, residents=4, most=2):
    return min(most, max(0, ceil_div(people + openings, residents) - homes))


def chance(kind, p, season, vuln):
    base = 40 + 5 * p + (p * p) // 3
    return min(6000, base * SEASON_WEIGHT[kind][season] * (100 + vuln) // 10000)


def severity(p, roll):
    extreme = max(0, min(7000, (p - 12) * 75))
    severe = min(8500, 1500 + 60 * p)
    if roll < extreme:
        return "extreme"
    if roll < severe:
        return "severe"
    return "moderate"


def duration(kind, p):
    low, high = DURATION[kind]
    return low + min(2, max(0, p) // 48), high + min(6, max(0, p) // 18)


def effect(kind, sev, p):
    """Kept output % (drought, storms) or adults sick % (epidemic), fixed at the start pressure p."""
    base = EFFECT[kind][sev]
    if kind == "epidemic":
        return base + LATE_ADD[sev] * min(5, max(0, p - 60) // 12)
    return base - HARSH_CUT[kind][sev] * min(4, max(0, p - 24) // 12)


def linger(unrest, burden, grievance):
    return max(0, unrest - burden - grievance) * 60 // 100


def apportion(counts, amount):
    """Largest remainder; equal remainders go to the earlier role."""
    total = sum(counts)
    shares = [c * amount // total if total else 0 for c in counts]
    rest = amount - sum(shares)
    order = sorted(range(len(counts)), key=lambda i: (-(counts[i] * amount % total if total else 0), i))
    for i in order[:rest]:
        shares[i] += 1
    return shares


def cover(roles, idle, sick_pct, requests):
    """roles: planned workers in role order; returns sick per role, idle sick, applied per role."""
    adults = sum(roles) + idle
    sick = min(adults, ceil_div(adults * sick_pct, 100))
    shares = apportion(roles + [idle], sick)
    left = idle - shares[-1]
    applied = []
    for planned_sick, ask in zip(shares[:-1], requests):
        a = min(ask, planned_sick, left)
        left -= a
        applied.append(a)
    return shares[:-1], shares[-1], applied


def score_series(series):
    """Entries (pop, worked, alive) or (pop, worked, alive, food short, homes short).

    A month is fully supplied when food (30) and heating (5) are met and the
    homes (ceil(pop / 4) - homes short, 4 each) hold the people. Hardship months
    enter the windows as 0 and pay nothing; years count supplied months."""
    claimed = set()
    window_pop, window_work = [], []
    survived = supplied_months = 0
    out = []
    for entry in series:
        pop, worked, alive = entry[:3]
        short, homes_short = (entry[3], entry[4]) if len(entry) > 3 else (0, 0)
        if not alive:
            out.append(0)
            continue
        supplied = short == 0 and ((pop + 3) // 4 - homes_short) * 4 >= pop
        if not supplied:
            pop = worked = 0
        full = len(window_pop) >= 2
        sp = min(window_pop + [pop]) if full else 0
        sw = min(window_work + [worked]) if full else 0
        gained = 0
        for t, pts in POP:
            if "pop_%d" % t not in claimed and sp >= t:
                claimed.add("pop_%d" % t)
                gained += pts
        for t, pts in WORK:
            if "work_%d" % t not in claimed and sw >= t:
                claimed.add("work_%d" % t)
                gained += pts
        survived += 1
        supplied_months += 1 if supplied else 0
        window_pop = (window_pop + [pop])[-2:]
        window_work = (window_work + [worked])[-2:]
        year = supplied_months // 12
        bonus = YEAR_POINTS[year - 1] if supplied and supplied_months % 12 == 0 and 1 <= year <= len(YEAR_POINTS) else 0
        out.append(gained + bonus)
    return out, sorted(claimed), survived, supplied_months


def score_lines(label, series):
    points, claimed, survived, supplied = score_series(series)
    return ["%s points %s" % (label, ",".join(map(str, points))), "%s claimed %s" % (label, ",".join(claimed)),
            "%s months %d %d" % (label, survived, supplied)]


def lines():
    out = []
    for kind in sorted(KINDS):
        for tier in range(11):
            up, work = cost(kind, tier)
            out.append("cost %s %d %d %d %d %d %d" % (kind, tier, up[0], up[1], up[2], up[3], work))
    for stance in STANCES:
        for working in (0, 7, 19, 36, 120):
            for resting in (0, 5, 13):
                out.append("tax %s %d %d %d" % (stance, working, resting, tax(stance, working, resting)))
    for people in (40, 43, 44, 56, 100):
        for homes in (10, 11, 14, 25):
            for openings in (0, 3, 6):
                out.append("housing %d %d %d %d" % (people, homes, openings, housing(people, homes, openings)))
    for before, cap in ((149, 150), (151, 150), (150, 150), (0, 120), (500, 300), (221, 220)):
        lost = max(0, before - cap)
        out.append("storage %d %d %d %d" % (before, cap, lost, before - lost))
    for kind in ("drought", "storms", "epidemic"):
        for p in range(0, 121, 12):
            for season in ("spring", "summer", "autumn", "winter"):
                for vuln in (0, 25, 50):
                    out.append("chance %s %d %s %d %d" % (kind, p, season, vuln, chance(kind, p, season, vuln)))
            low, high = duration(kind, p)
            out.append("duration %s %d %d %d" % (kind, p, low, high))
    for p in (0, 24, 48, 60, 84, 120):
        for roll in (0, 1499, 2159, 2160, 5099, 5100, 8499, 9999):
            out.append("severity %d %d %s" % (p, roll, severity(p, roll)))
    for kind in ("drought", "storms", "epidemic"):
        for sev in ("moderate", "severe", "extreme"):
            for p in (0, 35, 36, 43, 48, 60, 72, 84, 120, 240):
                out.append("effect %s %s %d %d" % (kind, sev, p, effect(kind, sev, p)))
    for unrest, burden, grievance in ((0, 0, 0), (10, 10, 0), (30, 10, 0), (90, 0, 0), (25, 10, 5), (18, 0, 0), (5, 20, 0)):
        out.append("linger %d %d %d %d" % (unrest, burden, grievance, linger(unrest, burden, grievance)))
    cases = [
        ([30, 0, 6], 4, 10, [3, 0, 1]),
        ([30, 0, 6], 4, 10, [10, 0, 6]),
        ([10, 2, 4], 8, 30, [4, 0, 0]),
        ([12, 0, 6], 6, 30, [4, 0, 0]),
        ([16, 0, 6], 2, 30, [5, 0, 0]),
        ([10, 2, 4, 4], 4, 30, [0, 0, 0, 4]),
        ([12, 0, 6, 4], 2, 30, [0, 0, 0, 1]),
        ([0, 0, 0], 24, 20, [0, 0, 0]),
    ]
    for roles, idle, pct, asks in cases:
        sick, idle_sick, applied = cover(roles, idle, pct, asks)
        out.append("cover %s %d %d %s -> %s %d %s" % (",".join(map(str, roles)), idle, pct, ",".join(map(str, asks)),
                                                      ",".join(map(str, sick)), idle_sick, ",".join(map(str, applied))))
    series = [(60, 30, True)] * 3 + [(40, 30, True), (80, 30, True), (80, 30, True), (80, 30, True), (40, 10, True)] \
        + [(80, 30, True)] * 3 + [(500, 220, True)] * 13 + [(500, 220, False)]
    out.extend(score_lines("score", series))
    hardship = [(60, 30, True, 1 if i == 4 else 0, 0) for i in range(11)] + [(60, 30, True, 0, 1)] \
        + [(80, 40, True, 0, 0)] * 4 + [(80, 40, True, 3, 0), (80, 40, False, 0, 0)]
    out.extend(score_lines("hardship", hardship))
    out.append("score max %d" % (sum(YEAR_POINTS) + sum(p for _, p in POP) + sum(p for _, p in WORK)))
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
