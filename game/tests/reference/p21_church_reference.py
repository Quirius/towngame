"""Independent reference for the P21 Church rules (docs/P21_CHURCH.md).

Re-implements, without reading any Godot source at run time, the provisional
P21 rules: the households' tithe (means, subsistence, residual after the
Lord's tax, the hardship factor, the treasury bound), the Church month
(subsidy all or nothing from the Lord's closing, support and its credibility
weight with the Legitimacy ceiling, charity relief bought from the Church's
own funds, the Open Control transition, credibility steps and ceilings, the
P7 risk of the result), and the seeded milestone hands with the four Church
cards (PCG32 XSH-RR with TownGame's rejection-sampled ranges, the P18
catalogue restated for a fresh ledger, region weights, tier odds and gates,
the Church eligibility), over the same inputs as tests/run_p21_reference.gd.
Prints every line, then the SHA-256 of the lines.
Run: python -I tests/reference/p21_church_reference.py --quiet
"""
import hashlib
import sys

CASES = 300
M32 = 0xFFFFFFFF
M64 = 0xFFFFFFFFFFFFFFFF
MULT = 6364136223846793005
STREAM = 18018
STANCES = ["very_low", "low", "normal", "high", "very_high"]
BURDEN = {"very_low": 0, "low": 0, "normal": 0, "high": 10, "very_high": 20}
REGIONS = [("plains", "rich_soil"), ("plains", "open_fields"), ("uplands", "dense_forest"), ("uplands", "rocky_ridge"),
           ("crossroads", "river_port"), ("crossroads", "sheltered_bend")]
THRESHOLDS = [70, 80, 100, 130, 160]
CLAIM_STATES = [(0, 0, 0, 0), (1, 0, 0, 0), (1, 1, 1, 0), (1, 1, 1, 1)]

# --- P7 politics (restated) ---------------------------------------------------------------
KNOTS = [(80, 59), (85, 130), (90, 350), (95, 1000), (97, 1700), (99, 3000), (100, 5000)]
SAFE_BELOW = 80
RISK_CAP = 5000


def step_unrest(unrest, target):
    after = unrest
    if target > unrest:
        after = min(target, unrest + 10)
    elif target < unrest:
        after = max(target, unrest - 6)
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


# --- Church rules (restated) -------------------------------------------------------------
CRED_MAX = 100
CEILING = {"independent": 80, "controlled": 60}
CHAPTER_BONUS = 10
STEP_MAX = 2
TRANSITION_LEGITIMACY = 2
SUPPORT_MAX = 3
SUPPORT_TAX = {"very_low": 1, "low": 1, "normal": 0, "high": -1, "very_high": -2}
CONTROLLED_SUPPORT = 2
LEGITIMACY_CEILING = 60
TITHE_MAX = 40
TREASURY_MAX = 999
CHARITY_COST = 4


def tithe_of(working, resting, tax, hardship_bp, opening):
    means = (max(0, working) * 80 + max(0, resting) * 20) // 100
    subsistence = means * 40 // 100
    residual = max(0, means - subsistence - max(0, tax))
    factor = max(0, 10000 - 4 * max(0, hardship_bp))
    tithe = min(TITHE_MAX, (residual * 25 // 100) * factor // 10000)
    tithe = max(0, min(tithe, TREASURY_MAX - opening))
    return means, subsistence, residual, factor, tithe


def support_of(status, f):
    if status == "controlled":
        return 0 if f["lord_failure"] else CONTROLLED_SUPPORT
    s = 0
    if not f["hardship"] and not f["diverted"]:
        s += 1
    if f["hardship"]:
        s -= 1
    if f["recurring"]:
        s -= 1
    s += SUPPORT_TAX[f["stance"]]
    if f["diverted"]:
        s -= 2
    if f["indebted"]:
        s -= 1
    return max(-SUPPORT_MAX, min(SUPPORT_MAX, s))


def weighted_support(support, credibility):
    amount = abs(support) * max(0, min(CRED_MAX, credibility)) // 100
    return amount if support >= 0 else -amount


def wanted(amount, pct, cap):
    if amount <= 0:
        return 0
    return min(cap, (amount * pct + 50) // 100)


def turn(b, f, m):
    status = b["status"]
    hardship = f["hardship"]
    opening = b["treasury"]
    _, _, _, _, tithe = tithe_of(f["working"], f["resting"], f["tax"], f["hardship_bp"], opening)
    planned = b["subsidy"]
    subsidy, sub_state = 0, "none"
    if planned > 0:
        if f["lord_closing"] < planned:
            sub_state = "unaffordable"
        elif opening + tithe + planned > TREASURY_MAX:
            sub_state = "full"
        else:
            subsidy, sub_state = planned, "paid"
    available = opening + tithe + subsidy
    support = support_of(status, f)
    credibility = b["credibility"]
    w = weighted_support(support, credibility)
    rise = max(0, m["ua"] - m["ub"])
    loss = max(0, m["lb"] + m["gain"] - m["la"])
    want_u = want_l = 0
    if hardship:
        pct = 40 if b["almshouse"] else 25
        want_u = wanted(rise, pct, 3 if b["almshouse"] else 2)
        want_l = wanted(loss, pct, 1)
    points = available // CHARITY_COST
    relief_u = min(want_u, points)
    relief_l = min(want_l, points - relief_u)
    charity = (relief_u + relief_l) * CHARITY_COST
    closing = available - charity
    unrest = m["ua"] - relief_u
    legitimacy = min(100, m["la"] + relief_l)
    applied = 0
    if w > 0:
        applied = min(w, max(0, LEGITIMACY_CEILING - legitimacy))
    elif w < 0:
        applied = -min(-w, legitimacy)
    legitimacy += applied
    transition = min(TRANSITION_LEGITIMACY, legitimacy) if b["transition"] > 0 else 0
    legitimacy -= transition
    risk = m["risk"]
    if unrest != m["ua"] or legitimacy != m["la"]:
        risk = risk_bp(unrest, legitimacy)
    top = CEILING[status] + (CHAPTER_BONUS if b["chapter_house"] else 0)
    gain = 0
    lost = 0
    if not hardship:
        gain += 1
    if relief_u + relief_l > 0:
        gain += 1
    if want_u + want_l > relief_u + relief_l:
        lost += 1
    if status == "controlled" and f["lord_failure"]:
        lost += 1
    step = max(-STEP_MAX, min(STEP_MAX, gain - lost))
    c = credibility
    if step > 0 and c < top:
        c = min(top, c + step)
    elif step < 0:
        c = max(0, c + step)
    elif c > top:
        c = max(top, c - 1)
    return {"tithe": tithe, "subsidy": subsidy, "state": sub_state, "charity": charity, "closing": closing, "support": support,
            "sl": applied, "ru": relief_u, "rl": relief_l, "trans": transition, "cred": c, "u": unrest, "l": legitimacy, "risk": risk}


# --- PCG32 and the seeded hands (restated) ------------------------------------------------

class Pcg:
    def __init__(self, seed, stream):
        self.inc = ((stream << 1) | 1) & M64
        self.state = 0
        self._step()
        self.state = (self.state + seed) & M64
        self._step()

    def _step(self):
        old = self.state
        self.state = (old * MULT + self.inc) & M64
        xorshifted = (((old >> 18) ^ old) >> 27) & M32
        rot = old >> 59
        return ((xorshifted >> rot) | (xorshifted << ((32 - rot) & 31))) & M32

    def int_range(self, lo, hi):
        span = hi - lo + 1
        limit = (1 << 32) - ((1 << 32) % span)
        r = self._step()
        while r >= limit:
            r = self._step()
        return lo + r % span


# id, tier, type, kind, affinity, weight, basic, max, flags ("spec" / "hybrid" make it ineligible on a fresh ledger)
CATALOGUE = [
    ("farm", "common", "building", "farm", "agriculture", 10, True, 0, ""),
    ("logging_camp", "common", "building", "logging_camp", "forestry", 10, True, 0, ""),
    ("quarry", "common", "building", "quarry", "mining", 10, True, 0, ""),
    ("granary", "common", "building", "granary", "agriculture", 10, True, 0, ""),
    ("stockyard", "common", "building", "stockyard", "preparedness", 10, True, 0, ""),
    ("market", "common", "building", "market", "trade_craft", 10, True, 0, ""),
    ("cottages", "common", "homes", "none", "preparedness", 10, True, 0, ""),
    ("sawmill", "common", "building", "sawmill", "trade_craft", 8, False, 3, ""),
    ("timber_framing", "common", "technology", "none", "forestry", 8, False, 1, ""),
    ("rubble_footings", "common", "technology", "none", "mining", 8, False, 1, ""),
    ("root_cellars", "common", "technology", "none", "preparedness", 8, False, 1, ""),
    ("surveyors", "common", "reroll", "none", "civic", 6, False, 2, "1"),
    ("market_upgrade", "advanced", "upgrade", "market_upgrade", "trade_craft", 8, False, 0, ""),
    ("irrigation_works", "advanced", "upgrade", "irrigation_works", "agriculture", 8, False, 0, ""),
    ("granary_upgrade", "advanced", "upgrade", "granary_upgrade", "preparedness", 8, False, 0, ""),
    ("infirmary", "advanced", "building", "infirmary", "preparedness", 8, False, 3, ""),
    ("crop_rotation", "advanced", "technology", "none", "agriculture", 8, False, 1, ""),
    ("felling_saws", "advanced", "technology", "none", "forestry", 8, False, 1, ""),
    ("masons_guild", "advanced", "technology", "none", "mining", 8, False, 1, ""),
    ("toll_charter", "advanced", "technology", "none", "trade_craft", 8, False, 1, ""),
    ("builders_guild", "advanced", "technology", "none", "preparedness", 8, False, 1, ""),
    ("patronage", "advanced", "fortune", "none", "civic", 6, False, 1, ""),
    ("irrigation_canals", "exceptional", "technology", "none", "agriculture", 6, False, 1, ""),
    ("coppice_rights", "exceptional", "technology", "none", "forestry", 6, False, 1, ""),
    ("deep_quarries", "exceptional", "technology", "none", "mining", 6, False, 1, ""),
    ("master_millwright", "exceptional", "technology", "none", "trade_craft", 6, False, 1, ""),
    ("merchant_league", "exceptional", "technology", "none", "trade_craft", 6, False, 1, ""),
    ("granary_vaults", "exceptional", "technology", "none", "preparedness", 6, False, 1, ""),
    ("field_hospital", "exceptional", "technology", "none", "preparedness", 6, False, 1, ""),
    ("royal_charter", "exceptional", "reroll", "none", "civic", 4, False, 1, "2"),
    ("field_boundaries", "common", "technology", "none", "agriculture", 8, False, 1, "spec"),
    ("harvest_sheds", "advanced", "technology", "none", "agriculture", 6, False, 1, "spec"),
    ("water_meadows", "exceptional", "technology", "none", "agriculture", 6, False, 1, "spec"),
    ("woodland_survey", "common", "technology", "none", "forestry", 8, False, 1, "spec"),
    ("forest_stewardship", "advanced", "technology", "none", "forestry", 6, False, 1, "spec"),
    ("foresters_guild", "exceptional", "technology", "none", "forestry", 6, False, 1, "spec"),
    ("vein_survey", "common", "technology", "none", "mining", 8, False, 1, "spec"),
    ("quarry_teams", "advanced", "technology", "none", "mining", 6, False, 1, "spec"),
    ("stonecutters_guild", "exceptional", "technology", "none", "mining", 6, False, 1, "spec"),
    ("merchant_charter", "common", "technology", "none", "trade_craft", 8, False, 1, "spec"),
    ("caravan_yard", "advanced", "technology", "none", "trade_craft", 6, False, 1, "spec"),
    ("regional_fair", "exceptional", "technology", "none", "trade_craft", 6, False, 1, "spec"),
    ("shelterbelts", "advanced", "technology", "none", "agriculture", 6, False, 1, "hybrid"),
    ("stone_granaries", "advanced", "technology", "none", "mining", 6, False, 1, "hybrid"),
    ("grain_exchange", "advanced", "technology", "none", "agriculture", 6, False, 1, "hybrid"),
    ("timbered_quarries", "advanced", "technology", "none", "forestry", 6, False, 1, "hybrid"),
    ("timber_merchants", "advanced", "technology", "none", "trade_craft", 6, False, 1, "hybrid"),
    ("masons_exchange", "advanced", "technology", "none", "trade_craft", 6, False, 1, "hybrid"),
]
# id, tier, weight, gate, requires
CHURCH = [("church", "common", 8, 80, "none"), ("almshouse", "advanced", 6, 0, "church"), ("chapter_house", "advanced", 6, 0, "church"),
          ("open_control", "exceptional", 2, 0, "independent")]
ORDER = [c[0] for c in CATALOGUE] + [c[0] for c in CHURCH]
TIER_GATES = {"common": 0, "advanced": 60, "exceptional": 120}
FALLBACK = {"common": ["common"], "advanced": ["advanced", "common"], "exceptional": ["exceptional", "advanced", "common"]}
REGION_AFFINITY = {"plains": ["agriculture"], "uplands": ["forestry", "mining"], "crossroads": ["trade_craft"], "rich_soil": ["agriculture"],
                   "open_fields": ["trade_craft"], "dense_forest": ["forestry"], "rocky_ridge": ["mining"], "river_port": ["trade_craft"],
                   "sheltered_bend": ["preparedness"]}
REROLLS = 1


def eligible_p18(card, t):
    cid, tier, typ, kind, aff, weight, basic, mx, flags = card
    if flags in ("spec", "hybrid"):
        return False
    if t < TIER_GATES[tier]:
        return False
    if typ == "upgrade":
        return False  # a fresh ledger has no building to upgrade
    if typ == "reroll" and REROLLS + int(flags) > 6:
        return False
    return True


def eligible_church(card, t, claims):
    cid, tier, weight, gate, requires = card
    if requires == "church" and claims["church"] < 1:
        return False
    if requires == "independent" and (claims["church"] < 1 or claims["open_control"] > 0):
        return False
    if t < max(TIER_GATES[tier], gate):
        return False
    return claims[cid] < 1


def region_affinities(region):
    out = []
    for key in region:
        for a in REGION_AFFINITY.get(key, []):
            if a not in out:
                out.append(a)
    return out


def weight_of(cid, weight, aff, affinities):
    if aff == "civic":
        return weight * 100
    return weight * (100 + (25 if aff in affinities else 0))


def pool(basic_only, tier, t, exclude, claims):
    out = []
    for card in CATALOGUE:
        if basic_only and not card[6]:
            continue
        if not basic_only and card[1] != tier:
            continue
        if card[0] in exclude or not eligible_p18(card, t):
            continue
        out.append((card[0], card[5], card[4]))
    if not basic_only:
        for card in CHURCH:
            if card[1] != tier or card[0] in exclude or not eligible_church(card, t, claims):
                continue
            out.append((card[0], card[2], "civic"))
    return out


def weighted(rng, entries, affinities):
    total = sum(weight_of(c, w, a, affinities) for c, w, a in entries)
    roll = rng.int_range(0, total - 1)
    for c, w, a in entries:
        roll -= weight_of(c, w, a, affinities)
        if roll < 0:
            return c
    return entries[-1][0]


def tier_odds(t):
    return (20 if t >= 60 else 0), (6 if t >= 120 else 0)


def tier_of_roll(roll, odds):
    adv, exc = odds
    if roll < exc:
        return "exceptional"
    if roll < exc + adv:
        return "advanced"
    return "common"


def draw_hand(serial, index, hand_no, t, region, claims):
    rng = Pcg(serial * 1000000 + index * 10 + hand_no, STREAM)
    affinities = region_affinities(region)
    odds = tier_odds(t)
    hand = [weighted(rng, pool(True, "", t, [], claims), affinities)]
    for _ in range(1, 3):
        tier = tier_of_roll(rng.int_range(0, 99), odds)
        pick = None
        for tt in FALLBACK[tier]:
            entries = pool(False, tt, t, list(hand), claims)
            if entries:
                pick = weighted(rng, entries, affinities)
                break
        hand.append(pick)
    return [c for c in ORDER if c in hand]


def claims_of(state):
    return {"church": state[0], "almshouse": state[1], "chapter_house": state[2], "open_control": state[3]}


# --- Lines -----------------------------------------------------------------------------------

class Lcg:
    def __init__(self, seed):
        self.x = seed

    def next(self):
        self.x = (self.x * 1103515245 + 12345) % 2147483648
        return self.x


def flag(value):
    return "true" if value else "false"


def main():
    lines = []
    for w in [0, 10, 50, 120, 400, 1000]:
        for r in [0, 10, 60]:
            for tax in [0, 8, 15, 40, 200]:
                for hb in [0, 999, 1000, 2499, 2500]:
                    for opening in [0, 990, 999]:
                        means, subs, residual, factor, tithe = tithe_of(w, r, tax, hb, opening)
                        lines.append("tithe w=%d r=%d tax=%d hb=%d open=%d -> means=%d subs=%d residual=%d factor=%d tithe=%d" % (
                            w, r, tax, hb, opening, means, subs, residual, factor, tithe))
    for c in range(CASES):
        rng = Lcg(31000 + c)
        v = [rng.next() for _ in range(20)]
        controlled = v[0] % 2 == 1
        status = "controlled" if controlled else "independent"
        hardship = v[9] % 2 == 0
        b = {"almshouse": v[4] % 2 == 0, "chapter_house": v[5] % 2 == 0, "credibility": v[1] % 101, "status": status, "subsidy": v[3] % 21,
             "transition": v[6] % 3 if controlled else 0, "treasury": v[2] % 400}
        ub = v[7] % 101
        target = v[8] % 101
        ua = step_unrest(ub, target)
        lb = v[10] % 101
        gain = 0 if hardship else 1
        la = max(0, min(100, lb + gain - (v[11] % 8 if hardship else 0)))
        stance = STANCES[v[15] % 5]
        diverted = v[17] % 5 == 0
        indebted = v[18] % 5 == 0
        f = {"diverted": diverted, "hardship": hardship, "hardship_bp": v[14] % 3000 if hardship else 0, "indebted": indebted,
             "lord_closing": v[16] % 80 - 20, "lord_failure": hardship or diverted or indebted or BURDEN[stance] > 0,
             "recurring": hardship and v[19] % 2 == 0, "resting": v[12] % 60, "stance": stance, "tax": v[13] % 50, "working": v[19] % 200}
        m = {"ub": ub, "ua": ua, "lb": lb, "gain": gain, "la": la, "risk": risk_bp(ua, la)}
        o = turn(b, f, m)
        lines.append("turn case=%d st=%s c=%d tr=%d sub=%d al=%s ch=%s tn=%d u=%d>%d l=%d+%d>%d | tithe=%d subsidy=%d(%s) charity=%d closing=%d "
                     "support=%d sl=%d relief=%d,%d trans=%d cred=%d -> u=%d l=%d risk=%d" % (
                         c, status, b["credibility"], b["treasury"], b["subsidy"], flag(b["almshouse"]), flag(b["chapter_house"]), b["transition"],
                         ub, ua, lb, gain, la, o["tithe"], o["subsidy"], o["state"], o["charity"], o["closing"], o["support"], o["sl"], o["ru"],
                         o["rl"], o["trans"], o["cred"], o["u"], o["l"], o["risk"]))
    for serial in range(1, 41):
        region = REGIONS[(serial - 1) % len(REGIONS)]
        for t in THRESHOLDS:
            for state in CLAIM_STATES:
                hand = draw_hand(serial, 6, 0, t, region, claims_of(state))
                lines.append("hand serial=%d t=%d claims=%d%d%d%d -> %s" % (serial, t, state[0], state[1], state[2], state[3], ",".join(hand)))
    hands = church = control = follow = 0
    for serial in range(1, 1001):
        region = REGIONS[(serial - 1) % len(REGIONS)]
        hands += 1
        if "church" in draw_hand(serial, 10, 0, 100, region, claims_of((0, 0, 0, 0))):
            church += 1
        later = draw_hand(serial, 10, 0, 160, region, claims_of((1, 0, 0, 0)))
        if "open_control" in later:
            control += 1
        if "almshouse" in later or "chapter_house" in later:
            follow += 1
    lines.append("rarity hands=%d church_at_100=%d follow_at_160=%d open_control_at_160=%d" % (hands, church, follow, control))
    digest = hashlib.sha256("\n".join(lines).encode("utf-8")).hexdigest()
    for line in lines:
        print(line)
    print(digest)
    if "--quiet" not in sys.argv:
        print("%d lines" % len(lines), file=sys.stderr)


if __name__ == "__main__":
    main()
