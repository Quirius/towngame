"""Independent reference for the P19 Ambitions (docs/P19_AMBITIONS.md).

Re-implements, without reading any Godot source at run time, the approved
P19 rules: the catalogue (targets and +1/+2/+3 LP), the unlock ladder, the
award LP (floor(score / 100) + the completed tier's reward), the P18 Primary
specialization tier from ordered card claims (4/7/10 points), the four
families' month rules (streaks of fully supplied survived months; net trade
counting only losses in months that are not fully supplied; nothing from an
overthrown month; progress stops once complete) and the per-row timeline, over
240 synthetic histories drawn from the same 31-bit LCG as
tests/run_p19_reference.gd. Prints every line, then the SHA-256 of the lines.
Run: python -I tests/reference/p19_ambitions_reference.py --quiet
"""
import hashlib
import sys

FAMILIES = ["thriving", "local", "trade", "specialization"]
TARGETS = {
    "thriving": [{"months": 6, "residents": 60}, {"months": 9, "residents": 100}, {"months": 12, "residents": 150}],
    "local": [{"months": 6, "worked": 30}, {"months": 9, "worked": 45}, {"months": 9, "worked": 65}],
    "trade": [{"coin": 150}, {"coin": 200}, {"coin": 350}],
    "specialization": [{"months": 6, "tier": 1}, {"months": 6, "tier": 2}, {"months": 6, "tier": 3}],
}
REWARD = [1, 2, 3]
IDENTITIES = ["agriculture", "forestry", "mining", "trade_craft"]
THRESHOLDS = [4, 7, 10]
CARD_AFFINITY = {"farm": "agriculture", "logging_camp": "forestry", "quarry": "mining", "market": "trade_craft"}
CARDS = ["farm", "logging_camp", "quarry", "market"]
CASES = 240


class Lcg:
    def __init__(self, seed):
        self.x = seed

    def next(self):
        self.x = (self.x * 1103515245 + 12345) % 2147483648
        return self.x


def reward(family, tier):
    return REWARD[tier - 1] if family in FAMILIES and 1 <= tier <= 3 else 0


def unlocks_after(unlocked, family, tier):
    out = dict(unlocked)
    if family in FAMILIES and 1 <= tier <= 3:
        out[family] = max(out[family], min(3, tier + 1))
    return out


def spec_steps(history):
    points = {}
    primary = None
    tier = 0
    steps = []
    for claim in history:
        affinity = CARD_AFFINITY[claim["chosen"]]
        points[affinity] = points.get(affinity, 0) + 1
        if primary is None and affinity in IDENTITIES and points[affinity] >= THRESHOLDS[0]:
            primary = affinity
        if primary is not None:
            reached = sum(1 for t in THRESHOLDS if points.get(primary, 0) >= t)
            tier = max(tier, reached)
        steps.append((claim["month"], tier))
    return steps


def tier_at(steps, month):
    tier = 0
    for m, t in steps:
        if m <= month:
            tier = t
    return tier


def qualifies(family, target, row, spec_tier):
    if not row["survived"] or not row["supplied"]:
        return False
    if family == "thriving":
        return row["population"] >= target["residents"]
    if family == "local":
        imported = row["planks"] > 0 or any(v > 0 for v in row["bought"].values())
        return not imported and row["worked"] >= target["worked"]
    if family == "specialization":
        return spec_tier >= target["tier"]
    return False


def counted_net(row):
    if not row["survived"]:
        return 0
    net = row["earned"] - row["paid"]
    return net if row["supplied"] else min(net, 0)


def progress(family, tier, rows, history):
    target = TARGETS[family][tier - 1]
    steps = spec_steps(history)
    p = {"best": 0, "complete": 0, "months": 0, "value": 0}
    values = []
    for i, row in enumerate(rows):
        month = i + 1
        if p["complete"] == 0 and row["survived"]:
            p["months"] += 1
            if family == "trade":
                p["value"] += counted_net(row)
                p["best"] = max(p["best"], p["value"])
                if p["value"] >= target["coin"]:
                    p["complete"] = month
            else:
                p["value"] = p["value"] + 1 if qualifies(family, target, row, tier_at(steps, month)) else 0
                p["best"] = max(p["best"], p["value"])
                if p["value"] >= target["months"]:
                    p["complete"] = month
        values.append(p["value"])
    return p, values


def main():
    lines = []
    for family in FAMILIES:
        for tier in (1, 2, 3):
            target = TARGETS[family][tier - 1]
            parts = ["%s=%d" % (key, target[key]) for key in ("coin", "months", "residents", "tier", "worked") if key in target]
            lines.append("target %s %d %s reward=%d" % (family, tier, " ".join(parts), reward(family, tier)))
    unlocked = {f: 1 for f in FAMILIES}
    for family, tier in [("thriving", 1), ("thriving", 1), ("trade", 2), ("thriving", 2), ("local", 3), ("thriving", 3), ("specialization", 1)]:
        unlocked = unlocks_after(unlocked, family, tier)
        lines.append("unlock %s %d -> %d,%d,%d,%d" % (family, tier, unlocked["thriving"], unlocked["local"], unlocked["trade"],
                                                      unlocked["specialization"]))
    for score in (0, 99, 100, 420, 1880):
        for tier in (0, 1, 2, 3):
            ambition_lp = reward("trade", tier) if tier > 0 else 0
            lines.append("award score=%d tier=%d lp=%d ambition_lp=%d" % (score, tier, score // 100 + ambition_lp, ambition_lp))
    for case in range(CASES):
        rng = Lcg(1000 + case)
        family = FAMILIES[case % 4]
        tier = 1 + (case // 4) % 3
        months = 10 + rng.next() % 40
        rows = []
        history = []
        for month in range(1, months + 1):
            survived = rng.next() % 50 != 0
            supplied = rng.next() % 7 != 0
            population = 30 + rng.next() % 160
            worked = 15 + rng.next() % 70
            bought = {}
            for good in ("food", "stone", "wood"):
                bought[good] = 0
                if rng.next() % 9 == 0:
                    bought[good] = 1 + rng.next() % 5
            planks = 0
            if rng.next() % 15 == 0:
                planks = 2
            earned = rng.next() % 60
            paid = rng.next() % 40
            if rng.next() % 3 == 0:
                card = CARDS[0]
                if rng.next() % 3 == 0:
                    card = CARDS[rng.next() % 4]
                history.append({"chosen": card, "month": month})
            rows.append({"survived": survived, "supplied": supplied, "population": population, "worked": worked, "bought": bought,
                         "planks": planks, "earned": earned, "paid": paid})
            if not survived:
                break
        p, values = progress(family, tier, rows, history)
        lines.append("case=%d %s %d rows=%d claims=%d best=%d complete=%d months=%d value=%d values=%s" % (
            case, family, tier, len(rows), len(history), p["best"], p["complete"], p["months"], p["value"],
            ",".join(str(v) for v in values)))
    digest = hashlib.sha256("\n".join(lines).encode("utf-8")).hexdigest()
    for line in lines:
        print(line)
    print(digest)
    if "--quiet" not in sys.argv:
        print("%d lines" % len(lines), file=sys.stderr)


if __name__ == "__main__":
    main()
