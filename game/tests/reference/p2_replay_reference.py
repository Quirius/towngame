"""Independent reference for the P2 100-month golden replay (no Godot needed).

Re-implements, from the documented P2 rules (domain/p2_rules.gd header), the
fixture start (P2MonthState.make_fixture), the replay choices
(P2ReplayDiagnostic.choices_for_month), the allocation order and the canonical
state JSON, then prints the final state JSON and its SHA-256. The digest must
equal the one tests/test_p2_persistence.gd reports before it is pinned in
app/p2_replay_diagnostic.gd.

    python -I tests/reference/p2_replay_reference.py
"""

import hashlib
import json

M64 = (1 << 64) - 1
PCG_MULT = 6364136223846793005

RESOURCES = ["coin", "food", "stone", "wood"]
NEED_IDS = ["food", "heating"]
NEED_RESOURCES = {"food": "food", "heating": "wood"}
CLAIM_IDS = ["claim_a", "claim_b"]
PRIORITIES = ["high", "normal", "low"]
STOCK_MAX = 1000000000000


def pcg32_seed(initstate, initseq):
    inc = ((initseq << 1) | 1) & M64
    state = (0 * PCG_MULT + inc) & M64
    state = (state + initstate) & M64
    state = (state * PCG_MULT + inc) & M64
    return state, inc


def fixture():
    rng_state, rng_inc = pcg32_seed(42, 54)
    return {
        "run_id": "p2-fixture-run-0001",
        "month": 1,
        "generation": 0,
        "stocks": {"coin": 40, "food": 60, "stone": 24, "wood": 30},
        "housing_units": 8,
        "households": 12,
        "claims": {
            "claim_a": {"amount": 0, "priority": "normal", "resource": "wood"},
            "claim_b": {"amount": 0, "priority": "low", "resource": "stone"},
        },
        "inputs": {
            "construction_labor": 4,
            "housing_labor_per_unit": 3,
            "housing_unit_cost": {"coin": 0, "food": 0, "stone": 2, "wood": 4},
            "organic_housing_max_units": 2,
            "routine_flow": {"coin": 3, "food": 5, "stone": 2, "wood": 4},
            "unmet_need": {"food": 4, "heating": 3},
        },
        "rng": {"state": rng_state, "increment": rng_inc, "draws": 0},
    }


def choices_for_month(month):
    return {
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


def order_for(choices):
    order = []
    for p in PRIORITIES:
        for c in CLAIM_IDS:
            if choices[c]["reserve"] and choices[c]["priority"] == p:
                order.append(c)
    order += ["need_" + n for n in NEED_IDS]
    for p in PRIORITIES:
        if p == "normal":
            order.append("housing")
        for c in CLAIM_IDS:
            if not choices[c]["reserve"] and choices[c]["priority"] == p:
                order.append(c)
    return order


def resolve(s, choices):
    inp = s["inputs"]
    avail = {}
    for r in RESOURCES:
        gross = s["stocks"][r] + inp["routine_flow"][r]
        assert gross <= STOCK_MAX
        avail[r] = max(gross, 0)
    units = s["housing_units"]
    for step in order_for(choices):
        if step == "housing":
            desired = min(max(0, s["households"] - units), inp["organic_housing_max_units"])
            built = desired
            for r in RESOURCES:
                cost = inp["housing_unit_cost"][r]
                if cost > 0:
                    built = min(built, avail[r] // cost)
            lpu = inp["housing_labor_per_unit"]
            if lpu > 0:
                built = min(built, inp["construction_labor"] // lpu)
            for r in RESOURCES:
                avail[r] -= built * inp["housing_unit_cost"][r]
            units += built
        elif step.startswith("need_"):
            need = step[len("need_"):]
            r = NEED_RESOURCES[need]
            avail[r] -= min(inp["unmet_need"][need], avail[r])
        else:
            r = choices[step]["resource"]
            avail[r] -= min(choices[step]["amount"], avail[r])
        assert all(v >= 0 for v in avail.values())
    nxt = dict(s)
    nxt["stocks"] = avail
    nxt["housing_units"] = units
    nxt["claims"] = {
        c: {k: choices[c][k] for k in ("amount", "priority", "resource")} for c in CLAIM_IDS
    }
    nxt["month"] = s["month"] + 1
    nxt["generation"] = s["generation"] + 1
    return nxt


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
        "claims": wire(s["claims"]),
        "fixture_inputs": wire(s["inputs"]),
        "format": "towngame.p2_month_state",
        "generation": str(s["generation"]),
        "households": str(s["households"]),
        "housing_units": str(s["housing_units"]),
        "month": str(s["month"]),
        "rng": {
            "algorithm": "pcg32-xsh-rr",
            "draws": str(s["rng"]["draws"]),
            "increment": str(s["rng"]["increment"]),
            "state": str(s["rng"]["state"]),
            "version": "1",
        },
        "run_id": s["run_id"],
        "run_kind": "p2_resources",
        "schema_version": "1",
        "stocks": wire(s["stocks"]),
    }
    return json.dumps(data, sort_keys=True, separators=(",", ":"), ensure_ascii=False)


def main():
    s = fixture()
    for _ in range(100):
        s = resolve(s, choices_for_month(s["month"]))
    text = canonical(s)
    print(text)
    print(hashlib.sha256(text.encode("utf-8")).hexdigest())


if __name__ == "__main__":
    main()
