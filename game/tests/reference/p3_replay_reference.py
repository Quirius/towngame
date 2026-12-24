"""Independent reference for the P3 100-month golden replay (no Godot needed).

Re-implements, from the documented P3 rules (domain/p3_rules.gd header), the
fixture start (P3MonthState.make_fixture), the replay choices
(P3ReplayDiagnostic.choices_for_month), the allocation order, housing,
migration, largest-remainder apportionment and the canonical state JSON, then
prints a per-month trace line, the final state JSON and its SHA-256. The
digest must equal the one tests/test_p3_persistence.gd and
tests/test_p3_rules.gd report before it is pinned in
app/p3_replay_diagnostic.gd.

    python -I tests/reference/p3_replay_reference.py

Plain integers only (no floats anywhere).
"""

import hashlib
import json
import sys

M64 = (1 << 64) - 1
PCG_MULT = 6364136223846793005

RESOURCES = ["coin", "food", "stone", "wood"]
JOBS = ["food", "stone", "wood"]
GROUPS = ["adults", "children", "elderly"]
NEED_IDS = ["food", "heating"]
NEED_RESOURCES = {"food": "food", "heating": "wood"}
CLAIM_IDS = ["claim_a", "claim_b"]
PRIORITIES = ["high", "normal", "low"]
STOCK_MAX = 1000000000000
POPULATION_MAX = 1000000000


def pcg32_seed(initstate, initseq):
    inc = ((initseq << 1) | 1) & M64
    state = (0 * PCG_MULT + inc) & M64
    state = (state + initstate) & M64
    state = (state * PCG_MULT + inc) & M64
    return state, inc


def fixture():
    rng_state, rng_inc = pcg32_seed(42, 54)
    return {
        "run_id": "p3-fixture-run-0001",
        "month": 1,
        "generation": 0,
        "stocks": {"coin": 40, "food": 60, "stone": 24, "wood": 30},
        "housing_units": 10,
        "population": {"adults": 24, "children": 10, "elderly": 6},
        "assignments": {"food": 8, "stone": 2, "wood": 4},
        "hardship_streak": 0,
        "claims": {
            "claim_a": {"amount": 0, "priority": "normal", "resource": "wood"},
            "claim_b": {"amount": 0, "priority": "low", "resource": "stone"},
        },
        "inputs": {
            "background_flow": {"coin": 3, "food": 0, "stone": 0, "wood": 0},
            "emigration_after_hardship_months": 2,
            "emigration_max_per_month": 4,
            "housing_max_units_per_month": 2,
            "housing_unit_cost": {"coin": 0, "food": 0, "stone": 2, "wood": 4},
            "housing_vacancy_target_units": 1,
            "housing_workers_per_unit": 3,
            "immigration_max_per_month": 3,
            "job_capacity": {"food": 30, "stone": 30, "wood": 40},
            "job_output_per_worker": {"food": 2, "stone": 1, "wood": 2},
            "need_per_100_people": {"food": 30, "heating": 10},
            "residents_per_unit": 4,
        },
        "rng": {"state": rng_state, "increment": rng_inc, "draws": 0},
    }


def choices_for_month(month, s):
    phase = month % 20
    if 13 <= phase <= 18:
        raw = {"food": 0, "stone": 30, "wood": 40}
    elif month % 6 == 5:
        raw = dict(s["assignments"])
    else:
        raw = {"food": 6 + month % 5, "stone": 1 + month % 3, "wood": 3 + month % 4}
    left = s["population"]["adults"]
    assign = {}
    for job in JOBS:
        n = min(raw[job], s["inputs"]["job_capacity"][job], left)
        assign[job] = n
        left -= n
    claims = {
        "claim_a": {
            "amount": (month * 7) % 13,
            "priority": PRIORITIES[month % 3],
            "resource": RESOURCES[month % 4],
            "reserve": month % 10 == 3,
        },
        "claim_b": {
            "amount": (month * 5) % 11,
            "priority": PRIORITIES[(month + 1) % 3],
            "resource": RESOURCES[(month * 3 + 1) % 4],
            "reserve": month % 15 == 7,
        },
    }
    return assign, claims


def order_for(claims):
    order = []
    for p in PRIORITIES:
        for c in CLAIM_IDS:
            if claims[c]["reserve"] and claims[c]["priority"] == p:
                order.append(c)
    order += ["need_" + n for n in NEED_IDS]
    for p in PRIORITIES:
        if p == "normal":
            order.append("housing")
        for c in CLAIM_IDS:
            if not claims[c]["reserve"] and claims[c]["priority"] == p:
                order.append(c)
    return order


def ceil_div(a, b):
    return -((-a) // b)


def apportion(counts, ids, amount):
    """Largest remainder; ties by position in ids."""
    total = sum(counts[i] for i in ids)
    assert 0 <= amount <= total
    shares = {i: 0 for i in ids}
    if amount == 0:
        return shares
    rems = []
    for pos, i in enumerate(ids):
        q, r = divmod(counts[i] * amount, total)
        shares[i] = q
        rems.append((-r, pos))
    rems.sort()
    for k in range(amount - sum(shares.values())):
        shares[ids[rems[k][1]]] += 1
    for i in ids:
        assert shares[i] <= counts[i]
    return shares


def resolve(s, assign, claims):
    inp = s["inputs"]
    pop = s["population"]
    adults = pop["adults"]
    assert all(assign[j] <= inp["job_capacity"][j] for j in JOBS)
    assigned_total = sum(assign.values())
    assert assigned_total <= adults
    idle = adults - assigned_total

    avail = {}
    for r in RESOURCES:
        made = assign[r] * inp["job_output_per_worker"][r] if r in JOBS else 0
        gross = s["stocks"][r] + inp["background_flow"][r] + made
        assert gross <= STOCK_MAX
        avail[r] = max(gross, 0)

    total = sum(pop.values())
    units = s["housing_units"]
    needs_met = True
    housing_workers = 0
    for step in order_for(claims):
        if step == "housing":
            rpu = inp["residents_per_unit"]
            target = ceil_div(total, rpu) + inp["housing_vacancy_target_units"]
            built = min(inp["housing_max_units_per_month"], max(0, target - units))
            for r in RESOURCES:
                cost = inp["housing_unit_cost"][r]
                if cost > 0:
                    built = min(built, avail[r] // cost)
            wpu = inp["housing_workers_per_unit"]
            if wpu > 0:
                built = min(built, idle // wpu)
            for r in RESOURCES:
                avail[r] -= built * inp["housing_unit_cost"][r]
            housing_workers = built * wpu
            units += built
        elif step.startswith("need_"):
            need = step[len("need_"):]
            r = NEED_RESOURCES[need]
            required = ceil_div(total * inp["need_per_100_people"][need], 100)
            supplied = min(required, avail[r])
            if supplied < required:
                needs_met = False
            avail[r] -= supplied
        else:
            r = claims[step]["resource"]
            avail[r] -= min(claims[step]["amount"], avail[r])
        assert all(v >= 0 for v in avail.values())
    assert assigned_total + housing_workers <= adults

    supported = units * inp["residents_per_unit"]
    overcrowded = max(0, total - supported)
    spare = max(0, supported - total)
    hardship = (not needs_met) or overcrowded > 0
    streak = s["hardship_streak"] + 1 if hardship else 0
    immigrants = 0
    emigrants = 0
    if not hardship:
        immigrants = min(spare, inp["immigration_max_per_month"])
    elif streak >= inp["emigration_after_hardship_months"]:
        emigrants = min(inp["emigration_max_per_month"], total)
    leaving = apportion(pop, GROUPS, emigrants)
    new_pop = {g: pop[g] - leaving[g] for g in GROUPS}
    new_pop["adults"] += immigrants
    assert sum(new_pop.values()) <= POPULATION_MAX

    new_assign = dict(assign)
    reduced = 0
    if assigned_total > new_pop["adults"]:
        reduced = assigned_total - new_pop["adults"]
        loss = apportion(assign, JOBS, reduced)
        new_assign = {j: assign[j] - loss[j] for j in JOBS}

    nxt = dict(s)
    nxt["stocks"] = avail
    nxt["housing_units"] = units
    nxt["population"] = new_pop
    nxt["assignments"] = new_assign
    nxt["hardship_streak"] = streak
    nxt["claims"] = {
        c: {k: claims[c][k] for k in ("amount", "priority", "resource")} for c in CLAIM_IDS
    }
    nxt["month"] = s["month"] + 1
    nxt["generation"] = s["generation"] + 1
    trace = {
        "immigrants": immigrants, "emigrants": emigrants, "reduced": reduced,
        "needs_met": needs_met, "streak": streak,
    }
    return nxt, trace


def wire(value):
    if isinstance(value, bool):
        return value
    if isinstance(value, int):
        return str(value)
    if isinstance(value, dict):
        return {k: wire(v) for k, v in value.items()}
    return value


def canonical(s):
    data = {
        "assignments": wire(s["assignments"]),
        "claims": wire(s["claims"]),
        "fixture_inputs": wire(s["inputs"]),
        "format": "towngame.p3_month_state",
        "generation": str(s["generation"]),
        "hardship_streak": str(s["hardship_streak"]),
        "housing_units": str(s["housing_units"]),
        "month": str(s["month"]),
        "population": wire(s["population"]),
        "rng": {
            "algorithm": "pcg32-xsh-rr",
            "draws": str(s["rng"]["draws"]),
            "increment": str(s["rng"]["increment"]),
            "state": str(s["rng"]["state"]),
            "version": "1",
        },
        "run_id": s["run_id"],
        "run_kind": "p3_workforce",
        "schema_version": "1",
        "stocks": wire(s["stocks"]),
    }
    return json.dumps(data, sort_keys=True, separators=(",", ":"), ensure_ascii=False)


def main():
    quiet = "--quiet" in sys.argv
    s = fixture()
    counts = {"immigration": 0, "emigration": 0, "reduction": 0, "unmet": 0}
    for _ in range(100):
        month = s["month"]
        assign, claims = choices_for_month(month, s)
        s, t = resolve(s, assign, claims)
        counts["immigration"] += t["immigrants"] > 0
        counts["emigration"] += t["emigrants"] > 0
        counts["reduction"] += t["reduced"] > 0
        counts["unmet"] += not t["needs_met"]
        if not quiet:
            print("month %d: pop %s assign %s stocks %s units %d streak %d in %d out %d reduced %d" % (
                month, s["population"], s["assignments"], s["stocks"], s["housing_units"],
                t["streak"], t["immigrants"], t["emigrants"], t["reduced"]))
    print("months with immigration %(immigration)d, emigration %(emigration)d, "
          "job reduction %(reduction)d, unmet needs %(unmet)d" % counts)
    text = canonical(s)
    print(text)
    print(hashlib.sha256(text.encode("utf-8")).hexdigest())


if __name__ == "__main__":
    main()
