"""Independent reference for the P4 100-month replay (no Godot needed).

Re-implements, from the documented P4 rules (domain/p4_rules.gd header and
README "P4 core"), the fixture start (P4MonthState.make_fixture), the replay
choices (P4ReplayDiagnostic.choices_for_month), commission eligibility and
funding, the allocation order with projects, whole-unit project work, P3
housing and migration, completion/cancellation, the shared-workforce
largest-remainder reduction and the canonical P4 state JSON. Prints a
per-month trace line, the coverage counts, the final state JSON and its
SHA-256. The digest must be compared with the one printed by
tests/run_p4_replay.gd / tests/test_p4_rules.gd before it is pinned in
app/p4_replay_diagnostic.gd.

    python -I tests/reference/p4_replay_reference.py [--quiet]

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
PRIORITIES = ["high", "normal", "low"]
KINDS = ["farm", "quarry"]
NO_KIND = "none"
MAX_ACTIVE = 32
SEQ_MAX = 999999
STOCK_MAX = 1000000000000
POPULATION_MAX = 1000000000


def pcg32_seed(initstate, initseq):
    inc = ((initseq << 1) | 1) & M64
    state = (0 * PCG_MULT + inc) & M64
    state = (state + initstate) & M64
    state = (state * PCG_MULT + inc) & M64
    return state, inc


def costs(coin=0, food=0, stone=0, wood=0):
    return {"coin": coin, "food": food, "stone": stone, "wood": wood}


def fixture():
    rng_state, rng_inc = pcg32_seed(42, 54)
    return {
        "run_id": "p4-fixture-run-0001",
        "month": 1,
        "generation": 0,
        "stocks": {"coin": 40, "food": 60, "stone": 24, "wood": 30},
        "housing_units": 10,
        "population": {"adults": 24, "children": 10, "elderly": 6},
        "assignments": {"food": 8, "stone": 2, "wood": 4},
        "hardship_streak": 0,
        "projects": [],
        "buildings": {"farm": 0, "quarry": 0},
        "next_project_seq": 1,
        "inputs": {
            "background_flow": costs(coin=3),
            "emigration_after_hardship_months": 2,
            "emigration_max_per_month": 4,
            "housing_max_units_per_month": 2,
            "housing_unit_cost": costs(stone=2, wood=4),
            "housing_vacancy_target_units": 1,
            "housing_workers_per_unit": 3,
            "immigration_max_per_month": 3,
            "job_capacity": {"food": 30, "stone": 30, "wood": 40},
            "job_output_per_worker": {"food": 2, "stone": 1, "wood": 2},
            "need_per_100_people": {"food": 30, "heating": 10},
            "project_kinds": {
                "farm": {
                    "capacity_bonus": 6, "job": "food", "max_workers": 4,
                    "unit_cost": costs(wood=1),
                    "upfront_cost": costs(coin=10, stone=2, wood=6),
                    "work_units": 8,
                },
                "quarry": {
                    "capacity_bonus": 5, "job": "stone", "max_workers": 5,
                    "unit_cost": costs(food=1, wood=1),
                    "upfront_cost": costs(coin=12, wood=4),
                    "work_units": 10,
                },
            },
            "residents_per_unit": 4,
        },
        "rng": {"state": rng_state, "increment": rng_inc, "draws": 0},
    }


def project_id(seq):
    return "project_%06d" % seq


def project_seq(pid):
    assert pid.startswith("project_") and len(pid) == 14
    return int(pid[8:])


def capacity_of(inp, buildings):
    cap = dict(inp["job_capacity"])
    for kind in KINDS:
        spec = inp["project_kinds"][kind]
        cap[spec["job"]] += buildings[kind] * spec["capacity_bonus"]
    return cap


def eligible(s, kind):
    """Opening-stock eligibility: the whole upfront bundle must already be in store."""
    if len(s["projects"]) >= MAX_ACTIVE or s["next_project_seq"] > SEQ_MAX:
        return False
    cost = s["inputs"]["project_kinds"][kind]["upfront_cost"]
    return all(s["stocks"][r] >= cost[r] for r in RESOURCES)


def choices_for_month(m, s):
    kinds = s["inputs"]["project_kinds"]
    left = s["population"]["adults"]
    cancel_id = s["projects"][0]["id"] if (m % 17 == 0 and s["projects"]) else None
    reserve_given = False
    planned = []
    for p in s["projects"]:
        seq = project_seq(p["id"])
        if p["id"] == cancel_id:
            planned.append({"id": p["id"], "cancel": True, "workers": 0, "priority": p["priority"], "reserve": False})
            continue
        max_workers = kinds[p["kind"]]["max_workers"]
        want = 0 if m % 9 == 4 else 1 + (m + seq) % max_workers
        w = min(want, left)
        left -= w
        reserve = (m % 10 == 3) and not reserve_given
        reserve_given = reserve_given or reserve
        planned.append({"id": p["id"], "cancel": False, "workers": w, "priority": PRIORITIES[(m + seq) % 3], "reserve": reserve})

    kind = NO_KIND
    if m % 3 == 1:
        candidate = "farm" if (m // 3) % 2 == 0 else "quarry"
        if eligible(s, candidate):
            kind = candidate
    if kind != NO_KIND:
        w = min(2 + m % 3, kinds[kind]["max_workers"], left)
        left -= w
        commission = {"kind": kind, "workers": w, "priority": PRIORITIES[(m // 3) % 3], "reserve": m % 20 == 10}
    else:
        commission = {"kind": NO_KIND, "workers": 0, "priority": "normal", "reserve": False}

    phase = m % 20
    if 13 <= phase <= 18:
        raw = {"food": 0, "stone": 30, "wood": 40}
    elif m % 6 == 5:
        raw = dict(s["assignments"])
    else:
        raw = {"food": 6 + m % 5, "stone": 1 + m % 3, "wood": 3 + m % 4}
    cap = capacity_of(s["inputs"], s["buildings"])
    assign = {}
    for job in JOBS:
        n = min(raw[job], cap[job], left)
        assign[job] = n
        left -= n
    return assign, commission, planned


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


def status_of(workers, done, progress_after, work_units):
    if progress_after >= work_units:
        return "completed"
    if workers == 0:
        return "paused"
    if done == 0:
        return "stalled"
    return "progressed"


def resolve(s, assign, commission, planned):
    inp = s["inputs"]
    kinds = inp["project_kinds"]
    pop = s["population"]
    adults = pop["adults"]
    month = s["month"]
    cap = capacity_of(inp, s["buildings"])
    assert all(assign[j] <= cap[j] for j in JOBS)
    commissioning = commission["kind"] != NO_KIND
    if commissioning:
        assert eligible(s, commission["kind"])
    assigned_total = sum(assign.values())
    project_workers = sum(p["workers"] for p in planned) + (commission["workers"] if commissioning else 0)
    assert assigned_total + project_workers <= adults
    idle = adults - assigned_total - project_workers

    avail = {}
    for r in RESOURCES:
        made = assign[r] * inp["job_output_per_worker"][r] if r in JOBS else 0
        gross = s["stocks"][r] + inp["background_flow"][r] + made
        assert gross <= STOCK_MAX
        avail[r] = max(gross, 0)
    unreserved = dict(avail)

    # Allocation order.
    entries = []
    for i, p in enumerate(planned):
        if p["cancel"]:
            continue
        entries.append((s["projects"][i]["commissioned_month"], project_seq(p["id"]), p["id"], p["priority"], p["reserve"]))
    if commissioning:
        entries.append((month, s["next_project_seq"], "commission", commission["priority"], commission["reserve"]))
    entries.sort(key=lambda e: (e[0], e[1]))
    order = []
    for pr in PRIORITIES:
        order += [e[2] for e in entries if e[4] and e[3] == pr]
    order += ["need_" + n for n in NEED_IDS]
    for pr in PRIORITIES:
        if pr == "normal":
            order.append("housing")
        order += [e[2] for e in entries if not e[4] and e[3] == pr]

    def work(spec, workers, progress):
        wanted = min(workers, spec["work_units"] - progress)
        funded = wanted
        for r in RESOURCES:
            c = spec["unit_cost"][r]
            if c > 0:
                funded = min(funded, avail[r] // c)
        for r in RESOURCES:
            avail[r] -= funded * spec["unit_cost"][r]
        return wanted, funded

    committed = {p["id"]: p for p in s["projects"]}
    plan_by_id = {p["id"]: p for p in planned}
    results = {}
    comm = None
    total = sum(pop.values())
    units = s["housing_units"]
    housing_workers = 0
    needs_met = True
    diverted = 0
    for step in order:
        if step == "housing":
            rpu = inp["residents_per_unit"]
            target = ceil_div(total, rpu) + inp["housing_vacancy_target_units"]
            built = min(inp["housing_max_units_per_month"], max(0, target - units))
            for r in RESOURCES:
                c = inp["housing_unit_cost"][r]
                if c > 0:
                    built = min(built, avail[r] // c)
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
            by_default = min(required, unreserved[r])
            unreserved[r] -= by_default
            if by_default - supplied > 0:
                diverted += 1
            if supplied < required:
                needs_met = False
            avail[r] -= supplied
        elif step == "commission":
            spec = kinds[commission["kind"]]
            if any(avail[r] < spec["upfront_cost"][r] for r in RESOURCES):
                comm = {"status": "blocked", "workers": commission["workers"], "wanted": 0, "done": 0}
            else:
                for r in RESOURCES:
                    avail[r] -= spec["upfront_cost"][r]
                wanted, done = work(spec, commission["workers"], 0)
                comm = {
                    "status": status_of(commission["workers"], done, done, spec["work_units"]),
                    "workers": commission["workers"], "wanted": wanted, "done": done, "progress": done,
                    "priority": commission["priority"],
                }
        else:
            cp = committed[step]
            pp = plan_by_id[step]
            spec = kinds[cp["kind"]]
            wanted, done = work(spec, pp["workers"], cp["progress"])
            results[step] = {
                "status": status_of(pp["workers"], done, cp["progress"] + done, spec["work_units"]),
                "workers": pp["workers"], "wanted": wanted, "done": done, "progress": cp["progress"] + done,
                "priority": pp["priority"],
            }
        assert all(v >= 0 for v in avail.values())
    assert assigned_total + project_workers + housing_workers <= adults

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

    counts = {k: 0 for k in ["commissioned", "blocked", "completed", "cancelled", "paused", "stalled",
                             "partly_funded", "project_reductions", "job_reductions", "unmet_needs",
                             "override_hardship", "overrides", "emigration", "immigration",
                             "high_projects", "low_projects"]}
    buildings = dict(s["buildings"])
    continuing = []
    month_results = []
    for p in s["projects"]:
        pp = plan_by_id[p["id"]]
        if pp["cancel"]:
            counts["cancelled"] += 1
            continue
        res = results[p["id"]]
        month_results.append(res)
        if pp["reserve"]:
            counts["overrides"] += 1
        if res["status"] == "completed":
            buildings[p["kind"]] += 1
            continue
        continuing.append({
            "commissioned_month": p["commissioned_month"], "id": p["id"], "kind": p["kind"],
            "priority": pp["priority"], "progress": res["progress"], "workers": pp["workers"],
        })
    next_seq = s["next_project_seq"]
    if commissioning and commission["reserve"]:
        counts["overrides"] += 1
    if comm is not None:
        if comm["status"] == "blocked":
            counts["blocked"] += 1
        else:
            counts["commissioned"] += 1
            month_results.append(comm)
            new_id = project_id(next_seq)
            next_seq += 1
            if comm["status"] == "completed":
                buildings[commission["kind"]] += 1
            else:
                continuing.append({
                    "commissioned_month": month, "id": new_id, "kind": commission["kind"],
                    "priority": commission["priority"], "progress": comm["progress"], "workers": commission["workers"],
                })
    for res in month_results:
        for key in ["completed", "paused", "stalled"]:
            counts[key] += 1 if res["status"] == key else 0
        counts["partly_funded"] += 1 if 0 < res["done"] < res["wanted"] else 0
        counts["high_projects"] += 1 if res["priority"] == "high" else 0
        counts["low_projects"] += 1 if res["priority"] == "low" else 0

    # Next-month workforce: idle first, then job slots + continuing projects.
    ids = list(JOBS) + [p["id"] for p in continuing]
    slot = dict(assign)
    for p in continuing:
        slot[p["id"]] = p["workers"]
    kept = sum(slot[i] for i in ids)
    cut = {i: 0 for i in ids}
    if kept > new_pop["adults"]:
        cut = apportion(slot, ids, kept - new_pop["adults"])
    new_assign = {j: assign[j] - cut[j] for j in JOBS}
    for p in continuing:
        p["workers"] -= cut[p["id"]]
        counts["project_reductions"] += 1 if cut[p["id"]] > 0 else 0
    counts["job_reductions"] = sum(1 for j in JOBS if cut[j] > 0)
    counts["unmet_needs"] = 0 if needs_met else 1
    counts["override_hardship"] = diverted
    counts["emigration"] = 1 if emigrants > 0 else 0
    counts["immigration"] = 1 if immigrants > 0 else 0

    nxt = dict(s)
    nxt["stocks"] = avail
    nxt["housing_units"] = units
    nxt["population"] = new_pop
    nxt["assignments"] = new_assign
    nxt["hardship_streak"] = streak
    nxt["projects"] = continuing
    nxt["buildings"] = buildings
    nxt["next_project_seq"] = next_seq
    nxt["month"] = month + 1
    nxt["generation"] = s["generation"] + 1
    trace = {
        "immigrants": immigrants, "emigrants": emigrants, "reduced": sum(cut.values()),
        "streak": streak, "commission": comm["status"] if comm else NO_KIND,
    }
    return nxt, trace, counts


def wire(value):
    if isinstance(value, bool):
        return value
    if isinstance(value, int):
        return str(value)
    if isinstance(value, dict):
        return {k: wire(v) for k, v in value.items()}
    if isinstance(value, list):
        return [wire(v) for v in value]
    return value


def canonical(s):
    data = {
        "assignments": wire(s["assignments"]),
        "buildings": wire(s["buildings"]),
        "fixture_inputs": wire(s["inputs"]),
        "format": "towngame.p4_month_state",
        "generation": str(s["generation"]),
        "hardship_streak": str(s["hardship_streak"]),
        "housing_units": str(s["housing_units"]),
        "month": str(s["month"]),
        "next_project_seq": str(s["next_project_seq"]),
        "population": wire(s["population"]),
        "projects": wire(s["projects"]),
        "rng": {
            "algorithm": "pcg32-xsh-rr",
            "draws": str(s["rng"]["draws"]),
            "increment": str(s["rng"]["increment"]),
            "state": str(s["rng"]["state"]),
            "version": "1",
        },
        "run_id": s["run_id"],
        "run_kind": "p4_projects",
        "schema_version": "1",
        "stocks": wire(s["stocks"]),
    }
    return json.dumps(data, sort_keys=True, separators=(",", ":"), ensure_ascii=False)


def main():
    quiet = "--quiet" in sys.argv
    s = fixture()
    totals = None
    for _ in range(100):
        month = s["month"]
        assign, commission, planned = choices_for_month(month, s)
        s, t, counts = resolve(s, assign, commission, planned)
        if totals is None:
            totals = {k: 0 for k in counts}
        for k in counts:
            totals[k] += counts[k]
        if not quiet:
            print("month %d: pop %s assign %s projects %s buildings %s stocks %s units %d streak %d in %d out %d reduced %d commission %s" % (
                month, s["population"], s["assignments"],
                [(p["id"][-2:], p["kind"], p["progress"], p["workers"]) for p in s["projects"]],
                s["buildings"], s["stocks"], s["housing_units"], t["streak"], t["immigrants"],
                t["emigrants"], t["reduced"], t["commission"]))
    print("coverage: " + ", ".join("%s %d" % (k, v) for k, v in totals.items()))
    text = canonical(s)
    print(text)
    print(hashlib.sha256(text.encode("utf-8")).hexdigest())


if __name__ == "__main__":
    main()
