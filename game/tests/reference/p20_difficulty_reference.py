"""Independent reference for the P20 difficulty rules (docs/P20_DIFFICULTY.md).

Re-implements, without reading any Godot source at run time, the provisional
P20 rules: the effective World Pressure (Normal p, Hard floor(5p / 4)), the
final score (Normal exact, Hard floor(3 x total / 2)) and its LP, the Hard
political month (+round half up 15 % of an Unrest rise, capped at 79 below a
target of 80, -round half up 15 % of the Legitimacy lost, the P7 risk of the
result), and the achievement ladder (Ambitions at 5 LP from the score, Hard
after a completed Ambition, permanent), over the same inputs as
tests/run_p20_reference.gd (300 synthetic political months from the same
31-bit LCG). Prints every line, then the SHA-256 of the lines.
Run: python -I tests/reference/p20_difficulty_reference.py --quiet
"""
import hashlib
import sys

CASES = 300
BASES = [0, 1, 2, 3, 99, 100, 101, 199, 333, 334, 499, 500, 666, 667, 1000, 1879, 1880]
LADDER = [(1, 380, "none"), (2, 499, "none"), (3, 500, "none"), (4, 260, "thriving"), (5, 900, "none"), (6, 120, "trade")]
KNOTS = [(80, 59), (85, 130), (90, 350), (95, 1000), (97, 1700), (99, 3000), (100, 5000)]
SAFE_BELOW = 80
RISK_CAP = 5000
RISE_MAX = 10
FALL_MAX = 6
EXTRA_PCT = 15
AMBITIONS_LP = 5


class Lcg:
    def __init__(self, seed):
        self.x = seed

    def next(self):
        self.x = (self.x * 1103515245 + 12345) % 2147483648
        return self.x


def pressure(level, p):
    p = max(0, p)
    return p * 5 // 4 if level == "hard" else p


def final_score(level, base):
    base = max(0, base)
    return base * 3 // 2 if level == "hard" else base


def award_lp(score):
    return score // 100


def step_unrest(unrest, target):
    after = unrest
    if target > unrest:
        after = min(target, unrest + RISE_MAX)
    elif target < unrest:
        after = max(target, unrest - FALL_MAX)
    return max(0, min(100, after))


def base_risk(u):
    if u < SAFE_BELOW:
        return 0
    u = min(u, 100)
    for i in range(len(KNOTS) - 1):
        low, high = KNOTS[i], KNOTS[i + 1]
        if low[0] <= u <= high[0]:
            span = high[0] - low[0]
            return low[1] + ((high[1] - low[1]) * (u - low[0]) * 2 + span) // (2 * span)
    return KNOTS[-1][1]


def risk_bp(u, l):
    b = base_risk(u)
    if b == 0:
        return 0
    l = max(0, min(100, l))
    return min(RISK_CAP, (b * (400 - 3 * l) + 200) // 400)


def extra(amount):
    return (amount * EXTRA_PCT + 50) // 100 if amount > 0 else 0


def hard_politics(ub, ua, target, lb, gain, la):
    ue = extra(ua - ub)
    le = extra(lb + gain - la)
    hu, hl = ua, la
    if ue > 0:
        raised = min(100, ua + ue)
        if target < SAFE_BELOW:
            raised = min(raised, max(ua, SAFE_BELOW - 1))
        ue = raised - ua
        hu = raised
    if le > 0:
        lowered = max(0, la - le)
        le = la - lowered
        hl = lowered
    return hu, hl, risk_bp(hu, hl), ue, le


def flag(value):
    return "true" if value else "false"


def main():
    lines = []
    for p in range(0, 241):
        lines.append("pressure %d normal=%d hard=%d" % (p, pressure("normal", p), pressure("hard", p)))
    for base in BASES:
        n = final_score("normal", base)
        h = final_score("hard", base)
        lines.append("score base=%d normal=%d hard=%d lp_normal=%d lp_hard=%d" % (base, n, h, award_lp(n), award_lp(h)))
    for c in range(CASES):
        rng = Lcg(5000 + c)
        ub = rng.next() % 101
        target = rng.next() % 101
        ua = step_unrest(ub, target)
        lb = rng.next() % 101
        gain = 1 if rng.next() % 3 == 0 else 0
        loss = rng.next() % 8
        la = max(0, min(100, lb + gain - loss))
        hu, hl, risk, ue, le = hard_politics(ub, ua, target, lb, gain, la)
        lines.append("politics case=%d u=%d>%d t=%d l=%d+%d>%d hard u=%d l=%d risk=%d extra=%d,%d" % (c, ub, ua, target, lb, gain, la, hu, hl, risk, ue, le))
    ambitions, ambitions_by, hard, hard_by = False, 0, False, 0
    for serial, score, ambition in LADDER:
        lp = award_lp(score)
        hard_ok = hard
        ambition_ok = ambitions
        if not ambitions and lp >= AMBITIONS_LP:
            ambitions, ambitions_by = True, serial
        if not hard and ambition != "none":
            hard, hard_by = True, serial
        lines.append("achieve serial=%d lp=%d before hard=%s ambition=%s -> %s,%d,%s,%d" % (serial, lp, flag(hard_ok), flag(ambition_ok), flag(ambitions),
                                                                                         ambitions_by, flag(hard), hard_by))
    digest = hashlib.sha256("\n".join(lines).encode("utf-8")).hexdigest()
    for line in lines:
        print(line)
    print(digest)
    if "--quiet" not in sys.argv:
        print("%d lines" % len(lines), file=sys.stderr)


if __name__ == "__main__":
    main()
