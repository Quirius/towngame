"""Independent P11 Legacy reference (plain Python, no Godot).

Recomputes, from the approved P11 rules only:
  * the exact talent bonus table: units = base * bp + carry, bonus = units // 10000,
    carry_after = units % 10000 (zero output mints nothing and keeps the carry);
  * a 36-month carry chain over the P4 fixture's job output (2 Food, 1 Stone and
    2 Wood per worker) with a fixed assignment schedule and ranks Food 3, Stone 5,
    Wood 1, including zero-output months, and the no-rounding-away identity;
  * the award table floor(score / 100) (zero allowed, no minimum);
  * the rank prices 5, 10, 20, 40, 80 and a scripted ledger: an award, purchases,
    refusals for an insufficient balance and the highest rank, and a stale request;
  * the Legacy challenge path from the independently verified P10 scheduled Normal
    route (58 survived months, final score 4,066): the award, Preparedness 1 for 5 LP
    and the next settlement's opening Food (60 + 5).
tests/run_p11_reference.gd prints the same lines from the Godot implementation;
scripts/verify_p11.ps1 requires every line printed here to appear there.
"""
import hashlib
import sys

UNIT = 10000
BP_PER_RANK = 100
COSTS = [5, 10, 20, 40, 80]
MAX_RANK = 5
FOOD_PER_RANK = 5
TALENTS = ["food", "wood", "stone", "preparedness"]
OUTPUT_PER_WORKER = {"food": 2, "stone": 1, "wood": 2}
CHAIN_RANKS = {"food": 3, "stone": 5, "wood": 1}
P10_SCHEDULE_SURVIVED = 58
P10_SCHEDULE_SCORE = 4066
NORMAL_OPENING_FOOD = 60


def bonus(base, bp, carry):
    if base == 0:
        return 0, carry
    units = base * bp + carry
    return units // UNIT, units % UNIT


def bonus_table():
    lines = []
    for base in [0, 1, 2, 3, 7, 10, 25, 50, 99, 100, 1000, 123456]:
        for bp in [0, 100, 200, 300, 400, 500]:
            for carry in [0, 1, 50, 4999, 5000, 9999]:
                b, c = bonus(base, bp, carry)
                lines.append("%d %d %d %d %d" % (base, bp, carry, b, c))
    text = "\n".join(lines)
    return ["bonus table %d cases %s" % (len(lines), hashlib.sha256(text.encode()).hexdigest())]


def assignments(month):
    return {"food": (month * 7) % 13, "stone": (month * 5) % 6, "wood": (month * 3) % 5}


def chain():
    lines = []
    carry = {"food": 0, "stone": 0, "wood": 0}
    sums = {r: [0, 0] for r in carry}
    for month in range(1, 37):
        workers = assignments(month)
        parts = []
        for r in ["food", "stone", "wood"]:
            base = workers[r] * OUTPUT_PER_WORKER[r]
            bp = CHAIN_RANKS[r] * BP_PER_RANK
            b, c = bonus(base, bp, carry[r])
            sums[r][0] += base * bp
            sums[r][1] += b
            carry[r] = c
            parts.append("%s %d+%d carry %d" % (r, base, b, c))
        lines.append("chain month %d: %s" % (month, ", ".join(parts)))
    for r in ["food", "stone", "wood"]:
        exact = sums[r][0] == UNIT * sums[r][1] + carry[r]
        lines.append("chain %s total bonus %d, final carry %d, exact %s" % (r, sums[r][1], carry[r], "yes" if exact else "no"))
    return lines


def awards():
    out = []
    for score in [0, 1, 99, 100, 101, 199, 200, 4066, 4099, 4100, 99999, 1000000000000000]:
        out.append("award score %d -> %d LP" % (score, score // 100))
    return out


## Scripted ledger: (op, talent or run serial, score). "stale" repeats a
## purchase with the generation shown before the previous change.
LEDGER_SCRIPT = [
    ("award", 1, 4066), ("award", 1, 4066), ("buy", "preparedness", 0), ("buy", "food", 0), ("buy", "food", 0),
    ("buy", "food", 0), ("buy", "food", 0), ("stale", "wood", 0), ("buy", "stone", 0), ("award", 2, 99),
    ("award", 3, 15500), ("buy", "stone", 0), ("buy", "stone", 0), ("buy", "stone", 0), ("buy", "stone", 0),
    ("buy", "stone", 0), ("buy", "stone", 0),
]


def ledger():
    lines = ["costs %s total %d" % (" ".join(str(c) for c in COSTS), sum(COSTS))]
    balance = 0
    ranks = {t: 0 for t in TALENTS}
    awarded = set()

    def state():
        return "balance %d ranks %s" % (balance, " ".join("%s=%d" % (t, ranks[t]) for t in sorted(ranks)))

    for op, what, score in LEDGER_SCRIPT:
        if op == "award":
            if what in awarded:
                lines.append("ledger award run %d score %d: ALREADY %s" % (what, score, state()))
                continue
            awarded.add(what)
            balance += score // 100
            lines.append("ledger award run %d score %d: ADDED %s" % (what, score, state()))
            continue
        if op == "stale":
            lines.append("ledger buy %s: REFUSED stale %s" % (what, state()))
            continue
        rank = ranks[what]
        if rank >= MAX_RANK:
            lines.append("ledger buy %s: REFUSED highest rank %s" % (what, state()))
            continue
        cost = COSTS[rank]
        if balance < cost:
            lines.append("ledger buy %s: REFUSED needs %d %s" % (what, cost, state()))
            continue
        balance -= cost
        ranks[what] = rank + 1
        lines.append("ledger buy %s: ADDED %s" % (what, state()))
    return lines


def challenge_path():
    lp = P10_SCHEDULE_SCORE // 100
    return ["challenge path: prepared %d, final score %d, award %d LP, after Preparedness 1 balance %d, next settlement Food %d" % (
        P10_SCHEDULE_SURVIVED, P10_SCHEDULE_SCORE, lp, lp - COSTS[0], NORMAL_OPENING_FOOD + FOOD_PER_RANK)]


def main():
    lines = bonus_table() + chain() + awards() + ledger() + challenge_path()
    digest = hashlib.sha256("\n".join(lines).encode()).hexdigest()
    lines.append(digest)
    quiet = "--quiet" in sys.argv
    for line in lines:
        print(line)
    if not quiet:
        print("%d lines" % len(lines), file=sys.stderr)


if __name__ == "__main__":
    main()
