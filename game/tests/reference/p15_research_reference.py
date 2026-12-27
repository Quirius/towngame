"""Independent P15 Research and Knowledge reference (no Godot code is read).

Computes, from docs/P15_RESEARCH_KNOWLEDGE.md alone, the debt pressure of a
closing (normal tax at least 1, depth stages, duration after two months of
grace, Legitimacy erosion), the Infirmary relief, the month's research work
and its Coin, and the Research challenge route's signed treasury, Stone,
research and debt month by month. Prints one line per case and, last, the
SHA-256 of the lines before it; tests/run_p15_reference.gd must print every
line from the real P15 functions and resolver (scripts/verify_p15.ps1).

Run: python -I tests/reference/p15_research_reference.py [--quiet]
"""
import hashlib
import sys

TAX_WORK = 20  # Normal taxes, percent per working adult
TAX_IDLE = 5   # Normal taxes, percent per resting adult
DEPTH_STAGES = [(100, 5), (300, 10), (600, 20), (1200, 30)]
DEPTH_MAX = 40
EROSION_STAGES = [(3, 1), (6, 2), (12, 3)]
DISCOVERIES = {"granaries": (10, 8, 2), "infirmary": (14, 12, 2), "irrigation": (12, 10, 2)}  # work, up front, Coin per point
INFIRMARY_RELIEF = 2

CLOSINGS = [-500, -97, -49, -25, -9, -8, -2, -1, 0, 3]
BEFORE = [0, 1, 2, 4, 5, 10, 11, 20]
WORKFORCES = [(40, 0), (0, 0), (12, 30), (3, 1)]


def normal_tax(working, resting):
    return (working * TAX_WORK + resting * TAX_IDLE) // 100


def debt(closing, before, working, resting):
    tax = normal_tax(working, resting)
    depth = max(0, -closing)
    pct = depth * 100 // max(1, tax)
    months = before + 1 if closing < 0 else 0
    deep = 0
    if depth > 0:
        deep = DEPTH_MAX
        for limit, value in DEPTH_STAGES:
            if pct <= limit:
                deep = value
                break
    duration = min(30, 3 * max(0, months - 2)) if closing < 0 else 0
    erosion = 0
    if closing < 0:
        for start, loss in EROSION_STAGES:
            if months >= start:
                erosion = loss
    return tax, pct, deep, duration, erosion, months, deep + duration


def research(work, before, effective):
    capacity = effective * 1
    points = min(capacity, work - before)
    return capacity, points, capacity - points, "yes" if before + points == work else "no"


def route():
    """The documented Research route: 40 adults (34 in jobs), 6 scholars."""
    out = []
    coin, stone, progress, months = 10, 20, 0, 0
    work, upfront, unit = DISCOVERIES["granaries"]
    for month in range(1, 5):
        scholars = 2 if month == 4 else 6
        builders = 4 if month == 4 else 0
        working = 34 + scholars + builders
        tax = normal_tax(working, 40 - working)
        paid_upfront = upfront if month == 1 else 0
        points = min(scholars, work - progress) if progress < work and month <= 2 else 0
        progress += points
        project_upfront = 6 if month == 4 else 0
        coin = coin - paid_upfront - project_upfront - points * unit + tax
        stone = stone + 12 - (6 + 4 if month == 4 else 0)
        _, _, deep, duration, erosion, months, pressure = debt(coin, months, working, 40 - working)
        status = "active" if month < 4 else ("complete" if coin >= 0 and progress == work else "failed")
        out.append("route month=%d coin=%d stone=%d tax=%d upfront=%d research=%d points=%d debt_months=%d pressure=%d erosion=%d status=%s" % (
            month, coin, stone, tax, paid_upfront + project_upfront, points * unit, points, months, pressure, erosion, status))
    return out


def main():
    lines = []
    for closing in CLOSINGS:
        for before in BEFORE:
            for working, resting in WORKFORCES:
                tax, pct, deep, duration, erosion, months, pressure = debt(closing, before, working, resting)
                lines.append("debt closing=%d before=%d working=%d resting=%d tax=%d pct=%d depth=%d duration=%d erosion=%d months=%d pressure=%d" % (
                    closing, before, working, resting, tax, pct, deep, duration, erosion, months, pressure))
    for count in range(5):
        for sick in range(13):
            relief = min(count * INFIRMARY_RELIEF, sick // 2)
            lines.append("infirmary n=%d sick=%d after=%d relief=%d" % (count, sick, sick - relief, relief))
    for key in sorted(DISCOVERIES):
        work, _, unit = DISCOVERIES[key]
        for before in (0, 3, work - 1):
            for effective in (0, 1, 2, 6, 12):
                capacity, points, lost, done = research(work, before, effective)
                lines.append("research id=%s before=%d effective=%d capacity=%d points=%d lost=%d cost=%d completed=%s" % (
                    key, before, effective, capacity, points, lost, points * unit, done))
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
