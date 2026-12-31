"""Independent P18 milestone-card reference (no Godot code is read).

Computes, from docs/P18_SPECIALIZATION.md alone: the milestone thresholds of
every Swift counsel rank, the tier odds at the gates with Fortune's favour
and Patronage, and a scripted card run for run numbers 1-24 in their P16
regions (PCG32 XSH-RR region draw, seed = run number, stream 16017) with
three Progression snapshots: 30 offers each, every hand drawn on the card
stream (seed = run x 10^6 + offer x 10 + hand, stream 18018), a reroll on
offers where (run + offer) % 4 == 0 while a reroll is left, and the card at
position (3 x run + offer) % 3 of the current hand chosen; then the final
ledger. Prints one line per case and, last, the SHA-256 of the lines before
it; tests/run_p18_reference.gd must print every line from the real P18
functions.

Run: python -I tests/reference/p18_cards_reference.py [--quiet]
"""
import hashlib
import sys

M64 = (1 << 64) - 1
MULT = 6364136223846793005
GEO_STREAM = 16017
CARD_STREAM = 18018
ARCHETYPES = ["plains", "uplands", "crossroads"]
TRAITS = {"plains": ["rich_soil", "open_fields"], "uplands": ["dense_forest", "rocky_ridge"], "crossroads": ["river_port", "sheltered_bend"]}

ORIGIN = 40
HAND_SIZE = 3
HISTORY_MAX = 400
HANDS_MAX = 7
STARTING_REROLLS = 1
REROLL_HELD_MAX = 6
SPACING_MIN = 6
HOMES_PER_COTTAGE = 2
GATES = {"common": 0, "advanced": 60, "exceptional": 120}
BASE_ODDS = {"advanced": 20, "exceptional": 6}
CAPS = {"advanced": 35, "exceptional": 12}
FALLBACK = {"common": ["common"], "advanced": ["advanced", "common"], "exceptional": ["exceptional", "advanced", "common"]}
AFFINITIES = ["agriculture", "civic", "forestry", "mining", "preparedness", "trade_craft"]
REGION_AFFINITY = {
    "plains": ["agriculture"], "uplands": ["forestry", "mining"], "crossroads": ["trade_craft"],
    "rich_soil": ["agriculture"], "open_fields": ["trade_craft"], "dense_forest": ["forestry"], "rocky_ridge": ["mining"],
    "river_port": ["trade_craft"], "sheltered_bend": ["preparedness"],
}
BUILDING_KINDS = ["farm", "granary", "granary_upgrade", "infirmary", "irrigation_works", "logging_camp", "market", "market_upgrade",
                  "quarry", "sawmill", "stockyard"]
UPGRADE_BASES = {"granary_upgrade": "granary", "irrigation_works": "farm", "market_upgrade": "market"}
REROLL_AMOUNT = {"surveyors": 1, "royal_charter": 2}
FORTUNE_ODDS = {"patronage": {"advanced": 4, "exceptional": 2}}

# (id, tier, type, kind, affinity, weight, basic, max) in catalogue order.
CATALOGUE = [
    ("farm", "common", "building", "farm", "agriculture", 10, True, 0),
    ("logging_camp", "common", "building", "logging_camp", "forestry", 10, True, 0),
    ("quarry", "common", "building", "quarry", "mining", 10, True, 0),
    ("granary", "common", "building", "granary", "agriculture", 10, True, 0),
    ("stockyard", "common", "building", "stockyard", "preparedness", 10, True, 0),
    ("market", "common", "building", "market", "trade_craft", 10, True, 0),
    ("cottages", "common", "homes", "none", "preparedness", 10, True, 0),
    ("sawmill", "common", "building", "sawmill", "trade_craft", 8, False, 3),
    ("timber_framing", "common", "technology", "none", "forestry", 8, False, 1),
    ("rubble_footings", "common", "technology", "none", "mining", 8, False, 1),
    ("root_cellars", "common", "technology", "none", "preparedness", 8, False, 1),
    ("surveyors", "common", "reroll", "none", "civic", 6, False, 2),
    ("market_upgrade", "advanced", "upgrade", "market_upgrade", "trade_craft", 8, False, 0),
    ("irrigation_works", "advanced", "upgrade", "irrigation_works", "agriculture", 8, False, 0),
    ("granary_upgrade", "advanced", "upgrade", "granary_upgrade", "preparedness", 8, False, 0),
    ("infirmary", "advanced", "building", "infirmary", "preparedness", 8, False, 3),
    ("crop_rotation", "advanced", "technology", "none", "agriculture", 8, False, 1),
    ("felling_saws", "advanced", "technology", "none", "forestry", 8, False, 1),
    ("masons_guild", "advanced", "technology", "none", "mining", 8, False, 1),
    ("toll_charter", "advanced", "technology", "none", "trade_craft", 8, False, 1),
    ("builders_guild", "advanced", "technology", "none", "preparedness", 8, False, 1),
    ("patronage", "advanced", "fortune", "none", "civic", 6, False, 1),
    ("irrigation_canals", "exceptional", "technology", "none", "agriculture", 6, False, 1),
    ("coppice_rights", "exceptional", "technology", "none", "forestry", 6, False, 1),
    ("deep_quarries", "exceptional", "technology", "none", "mining", 6, False, 1),
    ("master_millwright", "exceptional", "technology", "none", "trade_craft", 6, False, 1),
    ("merchant_league", "exceptional", "technology", "none", "trade_craft", 6, False, 1),
    ("granary_vaults", "exceptional", "technology", "none", "preparedness", 6, False, 1),
    ("field_hospital", "exceptional", "technology", "none", "preparedness", 6, False, 1),
    ("royal_charter", "exceptional", "reroll", "none", "civic", 4, False, 1),
]
# Independently model the approved P18 catalogue and identity requirements.
EXCLUSIVE = {
    "field_boundaries": ("agriculture", 1), "harvest_sheds": ("agriculture", 2), "water_meadows": ("agriculture", 3),
    "woodland_survey": ("forestry", 1), "forest_stewardship": ("forestry", 2), "foresters_guild": ("forestry", 3),
    "vein_survey": ("mining", 1), "quarry_teams": ("mining", 2), "stonecutters_guild": ("mining", 3),
    "merchant_charter": ("trade_craft", 1), "caravan_yard": ("trade_craft", 2), "regional_fair": ("trade_craft", 3),
}
HYBRIDS = {
    "shelterbelts": ("agriculture", "forestry", "agriculture"),
    "stone_granaries": ("agriculture", "mining", "mining"),
    "grain_exchange": ("agriculture", "trade_craft", "agriculture"),
    "timbered_quarries": ("forestry", "mining", "forestry"),
    "timber_merchants": ("forestry", "trade_craft", "trade_craft"),
    "masons_exchange": ("mining", "trade_craft", "trade_craft"),
}
for cid, (aff, rank) in EXCLUSIVE.items():
    CATALOGUE.append((cid, ["common", "advanced", "exceptional"][rank-1], "technology", "none", aff, 8 if rank==1 else 6, False, 1))
for cid, (a, b, aff) in HYBRIDS.items():
    CATALOGUE.append((cid, "advanced", "technology", "none", aff, 6, False, 1))
BY_ID = {c[0]: c for c in CATALOGUE}
IDENTITIES = {"agriculture", "forestry", "mining", "trade_craft"}

PROGRESSIONS = [(0, 0, 0), (3, 3, 3), (1, 2, 0)]  # (fortune, pace, rerolls)


class Pcg:
    def __init__(self, seed, stream):
        self.state = 0
        self.inc = ((stream << 1) | 1) & M64
        self._step()
        self.state = (self.state + seed) & M64
        self._step()

    def _step(self):
        old = self.state
        self.state = (old * MULT + self.inc) & M64
        x = (((old >> 18) ^ old) >> 27) & 0xFFFFFFFF
        rot = old >> 59
        return ((x >> rot) | (x << ((32 - rot) & 31))) & 0xFFFFFFFF

    def int_range(self, low, high):
        span = high - low + 1
        limit = (1 << 32) - ((1 << 32) % span)
        r = self._step()
        while r >= limit:
            r = self._step()
        return low + r % span


def region_of_run(serial):
    rng = Pcg(max(0, serial), GEO_STREAM)
    archetype = ARCHETYPES[rng.int_range(0, len(ARCHETYPES) - 1)]
    traits = TRAITS[archetype]
    return archetype, traits[rng.int_range(0, len(traits) - 1)]


def spacing(t, pace):
    base = 10 if t < 100 else min(20, 10 + 2 * (t // 100))
    return max(SPACING_MIN, base - pace)


def thresholds(pace, count):
    out, t = [], ORIGIN
    for _ in range(count):
        out.append(t)
        t += spacing(t, pace)
    return out


def empty_ledger(rerolls_rank):
    return {"affinity": {a: 0 for a in AFFINITIES}, "built": {k: 0 for k in BUILDING_KINDS}, "claims": {c[0]: 0 for c in CATALOGUE},
            "homes": 0, "odds": {"advanced": 0, "exceptional": 0}, "rerolls": min(REROLL_HELD_MAX, STARTING_REROLLS + rerolls_rank),
            "techs": [], "primary": "none", "rank": 0, "promised": 0}


def tier_odds(threshold, ledger, fortune):
    adv = exc = 0
    if threshold >= GATES["advanced"]:
        adv = min(CAPS["advanced"], BASE_ODDS["advanced"] + 2 * fortune + ledger["odds"]["advanced"])
    if threshold >= GATES["exceptional"]:
        exc = min(CAPS["exceptional"], BASE_ODDS["exceptional"] + fortune + ledger["odds"]["exceptional"])
    return adv, exc


def eligible(c, ledger, threshold):
    cid, tier, ctype, kind, _aff, _w, _basic, cmax = c
    if cid in EXCLUSIVE:
        affinity, rank = EXCLUSIVE[cid]
        if ledger["primary"] != affinity or ledger["rank"] < rank:
            return False
    if cid in HYBRIDS:
        a, b, _ = HYBRIDS[cid]
        if ledger["primary"] not in (a, b):
            return False
        secondary = b if ledger["primary"] == a else a
        if ledger["affinity"][secondary] < 3:
            return False
    if threshold < GATES[tier]:
        return False
    if cmax > 0 and ledger["claims"][cid] >= cmax:
        return False
    if ctype == "upgrade":
        return ledger["built"][UPGRADE_BASES[kind]] > ledger["built"][kind]
    if ctype == "technology":
        return cid not in ledger["techs"]
    if ctype == "reroll":
        return ledger["rerolls"] + REROLL_AMOUNT[cid] <= REROLL_HELD_MAX
    return True


def weight(c, ledger, affs):
    aff = c[4]
    bonus = 0
    if aff != "civic":
        bonus = (25 if aff in affs else 0) + min(25, 5 * ledger["affinity"][aff])
    return c[5] * (100 + bonus)


def pool(basic_only, tier, ledger, threshold, exclude):
    return [c for c in CATALOGUE if (c[6] if basic_only else c[1] == tier) and c[0] not in exclude and eligible(c, ledger, threshold)]


def weighted(rng, cards, ledger, affs):
    total = sum(weight(c, ledger, affs) for c in cards)
    roll = rng.int_range(0, total - 1)
    for c in cards:
        roll -= weight(c, ledger, affs)
        if roll < 0:
            return c[0]
    return cards[-1][0]


def region_affs(region):
    out = []
    for key in region:
        for a in REGION_AFFINITY.get(key, []):
            if a not in out:
                out.append(a)
    return out


def promised_card(ledger, threshold):
    for cid, (aff, rank) in EXCLUSIVE.items():
        if rank == ledger["promised"] and aff == ledger["primary"] and eligible(BY_ID[cid], ledger, threshold):
            return cid
    return None


def draw(serial, index, hand_no, threshold, ledger, region, fortune, seen):
    rng = Pcg(serial * 1000000 + index * 10 + hand_no, CARD_STREAM)
    affs = region_affs(region)
    adv, exc = tier_odds(threshold, ledger, fortune)
    basics = pool(True, "", ledger, threshold, seen) or pool(True, "", ledger, threshold, [])
    hand = [weighted(rng, basics, ledger, affs)]
    promise = promised_card(ledger, threshold)
    if promise is not None:
        hand.append(promise)
    for _ in range(len(hand), HAND_SIZE):
        roll = rng.int_range(0, 99)
        tier = "exceptional" if roll < exc else ("advanced" if roll < exc + adv else "common")
        pick = None
        for allow_seen in (False, True):
            for t in FALLBACK[tier]:
                exclude = list(hand) + ([] if allow_seen else list(seen))
                cards = pool(False, t, ledger, threshold, exclude)
                if cards:
                    pick = weighted(rng, cards, ledger, affs)
                    break
            if pick is not None:
                break
        hand.append(pick)
    return [c[0] for c in CATALOGUE if c[0] in hand]


def apply(ledger, cid, delivered=False):
    c = BY_ID[cid]
    target = 0
    if c[2] in ("building", "upgrade"):
        ledger["built"][c[3]] += 1
        target = ledger["built"][c[3]]
    elif c[2] == "homes":
        ledger["homes"] += HOMES_PER_COTTAGE
    elif c[2] == "technology":
        ledger["techs"] = sorted(ledger["techs"] + [cid])
    elif c[2] == "reroll":
        ledger["rerolls"] += REROLL_AMOUNT[cid]
    elif c[2] == "fortune":
        for t in ("advanced", "exceptional"):
            ledger["odds"][t] += FORTUNE_ODDS[cid][t]
    ledger["claims"][cid] += 1
    aff = c[4]
    ledger["affinity"][aff] += 1
    if delivered:
        ledger["promised"] = 0
    if ledger["primary"] == "none" and aff in IDENTITIES and ledger["affinity"][aff] == 4:
        ledger["primary"] = aff
    if ledger["primary"] != "none":
        points = ledger["affinity"][ledger["primary"]]
        rank = sum(points >= gate for gate in (4,7,10))
        if rank > ledger["rank"]:
            ledger["rank"] = rank
            ledger["promised"] = rank
    return target


def main():
    lines = []
    for pace in range(4):
        lines.append("thresholds pace=%d %s" % (pace, ",".join(str(t) for t in thresholds(pace, 40))))
    for threshold in (40, 59, 60, 119, 120, 500):
        for fortune in range(4):
            for patron in (0, 1):
                ledger = empty_ledger(0)
                if patron:
                    apply(ledger, "patronage")
                adv, exc = tier_odds(threshold, ledger, fortune)
                lines.append("odds threshold=%d fortune=%d patronage=%d advanced=%d exceptional=%d" % (threshold, fortune, patron, adv, exc))
    for serial in range(1, 25):
        region = region_of_run(serial)
        for fortune, pace, rerolls in PROGRESSIONS:
            ledger = empty_ledger(rerolls)
            ts = thresholds(pace, 30)
            tag = "%d%d%d" % (fortune, pace, rerolls)
            for index in range(30):
                odds = tier_odds(ts[index], ledger, fortune)
                hands = [draw(serial, index, 0, ts[index], ledger, region, fortune, [])]
                if (serial + index) % 4 == 0 and ledger["rerolls"] > 0:
                    ledger["rerolls"] -= 1
                    hands.append(draw(serial, index, 1, ts[index], ledger, region, fortune, hands[0]))
                chosen = hands[-1][(3 * serial + index) % 3]
                target = apply(ledger, chosen, promised_card(ledger, ts[index]) in hands[-1])
                lines.append("offer run=%d region=%s:%s prog=%s index=%d threshold=%d odds=%d/%d hands=%s chosen=%s target=%d rerolls=%d spec=%s/%d/%d" % (
                    serial, region[0], region[1], tag, index, ts[index], odds[0], odds[1], "|".join(",".join(h) for h in hands), chosen, target,
                    ledger["rerolls"], ledger["primary"], ledger["rank"], ledger["promised"]))
            lines.append("ledger run=%d prog=%s built=%s homes=%d techs=%s rerolls=%d odds=%d/%d affinity=%s" % (
                serial, tag, ",".join("%s:%d" % (k, ledger["built"][k]) for k in BUILDING_KINDS), ledger["homes"], ",".join(ledger["techs"]),
                ledger["rerolls"], ledger["odds"]["advanced"], ledger["odds"]["exceptional"],
                ",".join("%s:%d" % (a, ledger["affinity"][a]) for a in AFFINITIES)))
    digest = hashlib.sha256("\n".join(lines).encode("utf-8")).hexdigest()
    quiet = "--quiet" in sys.argv
    for line in lines:
        print(line)
    print(digest)
    if not quiet:
        print("%d lines" % len(lines), file=sys.stderr)


if __name__ == "__main__":
    main()
