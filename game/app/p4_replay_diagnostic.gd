class_name P4ReplayDiagnostic
extends RefCounted
## In-memory P4 golden replay (no storage access, no UI).
##
## Replays 100 months of the P4 fixture through P4Plan -> P4Resolver with the
## deterministic choices below and reports the canonical final state digest.
## tests/reference/p4_replay_reference.py reproduces the final state and
## digest independently (plain Python, no Godot). PINNED_SHA256 stays empty
## until the orchestrator has compared both; until then "ok" is false and
## "complete" tells whether all 100 months resolved.
##
## Choices per month m (depend only on m and the month's baseline); adults are
## handed out in this order and every number is clamped to the adults left:
##   1. committed projects in id order (seq = project number):
##        m % 17 == 0: the oldest open project is cancelled (0 workers)
##        otherwise workers = 0 when m % 9 == 4 (pause), else
##          1 + (m + seq) % max_workers; priority = PRIORITIES[(m + seq) % 3];
##          override on the first non-cancelled project when m % 10 == 3
##   2. commission when m % 3 == 1: farm when (m / 3) % 2 == 0, else quarry,
##      only if eligible at the opening (P4Rules.commission_blockers empty);
##      workers min(2 + m % 3, max_workers); priority PRIORITIES[(m / 3) % 3];
##      override when m % 20 == 10
##   3. jobs as in the P3 replay: m % 20 in 13..18 "lean food" (food 0, stone
##      30, wood 40); m % 6 == 5 standing assignments; otherwise food
##      6 + m % 5, stone 1 + m % 3, wood 3 + m % 4; each clamped to the
##      month's job capacity, in job id order.

const StateScript := preload("res://domain/p4_month_state.gd")
const PlanScript := preload("res://domain/p4_plan.gd")
const ResolverScript := preload("res://domain/p4_resolver.gd")
const RulesScript := preload("res://domain/p4_rules.gd")

const MONTHS := 100
## Pin only after independent agreement of Godot and
## tests/reference/p4_replay_reference.py (orchestrator comparison). Empty =
## pending.
const PINNED_SHA256 := "bba281d0d3e7cf67124e545bde8199a821d4a9d13e23c4fbaefda035455b559d"


@warning_ignore("integer_division")
static func choices_for_month(month: int, baseline: StateScript) -> Dictionary:
	var choices := {}
	var inputs: Dictionary = baseline.fixture_inputs
	var kinds: Dictionary = inputs["project_kinds"]
	var priorities: Array = RulesScript.PRIORITIES
	var left: int = baseline.population[RulesScript.WORKING_GROUP]
	var projects: Array = baseline.projects
	var cancel_id := ""
	if month % 17 == 0 and not projects.is_empty():
		cancel_id = projects[0]["id"]
	var reserve_given := false
	for p in projects:
		var pid: String = p["id"]
		var seq := RulesScript.project_seq(pid)
		if pid == cancel_id:
			choices[pid + "_cancel"] = true
			choices[pid + "_priority"] = p["priority"]
			choices[pid + "_reserve"] = false
			choices[pid + "_workers"] = 0
			continue
		var max_workers: int = kinds[p["kind"]]["max_workers"]
		var want := 0 if month % 9 == 4 else 1 + (month + seq) % max_workers
		var workers := mini(want, left)
		left -= workers
		var reserve := month % 10 == 3 and not reserve_given
		reserve_given = reserve_given or reserve
		choices[pid + "_cancel"] = false
		choices[pid + "_priority"] = priorities[(month + seq) % 3]
		choices[pid + "_reserve"] = reserve
		choices[pid + "_workers"] = workers

	var kind: String = RulesScript.NO_KIND
	if month % 3 == 1:
		var candidate := "farm" if (month / 3) % 2 == 0 else "quarry"
		if RulesScript.commission_blockers(baseline.to_opening(), inputs, candidate).is_empty():
			kind = candidate
	choices[RulesScript.COMMISSION_PREFIX + "kind"] = kind
	if kind != RulesScript.NO_KIND:
		var max_new: int = kinds[kind]["max_workers"]
		var new_workers := mini(mini(2 + month % 3, max_new), left)
		left -= new_workers
		choices[RulesScript.COMMISSION_PREFIX + "workers"] = new_workers
		choices[RulesScript.COMMISSION_PREFIX + "priority"] = priorities[(month / 3) % 3]
		choices[RulesScript.COMMISSION_PREFIX + "reserve"] = month % 20 == 10
	else:
		choices[RulesScript.COMMISSION_PREFIX + "workers"] = 0
		choices[RulesScript.COMMISSION_PREFIX + "priority"] = "normal"
		choices[RulesScript.COMMISSION_PREFIX + "reserve"] = false

	var raw := {}
	var phase := month % 20
	if phase >= 13 and phase <= 18:
		raw = {"food": 0, "stone": 30, "wood": 40}
	elif month % 6 == 5:
		raw = baseline.assignments.duplicate()
	else:
		raw = {"food": 6 + month % 5, "stone": 1 + month % 3, "wood": 3 + month % 4}
	var capacity := RulesScript.effective_capacity(inputs, baseline.buildings)
	for job in RulesScript.JOB_IDS:
		var job_workers: int = mini(mini(raw[job], capacity[job]), left)
		choices[RulesScript.ASSIGN_PREFIX + job] = job_workers
		left -= job_workers
	return choices


## Event counts over month records (replay coverage report).
static func coverage(records: Array) -> Dictionary:
	var counts := {
		"commissioned": 0, "blocked": 0, "completed": 0, "cancelled": 0, "paused": 0, "stalled": 0,
		"partly_funded": 0, "project_reductions": 0, "job_reductions": 0, "unmet_needs": 0, "override_hardship": 0,
		"overrides": 0, "emigration": 0, "immigration": 0, "high_projects": 0, "low_projects": 0,
	}
	for record in records:
		var r: Dictionary = record
		var results: Array = (r["projects"] as Array).duplicate()
		var commission: Dictionary = r["commission"]
		if commission["status"] == RulesScript.STATUS_BLOCKED:
			counts["blocked"] += 1
		elif commission["status"] != RulesScript.STATUS_NONE:
			counts["commissioned"] += 1
			results.append(commission)
		for res in results:
			for status in ["completed", "cancelled", "paused", "stalled"]:
				counts[status] += 1 if res["status"] == status else 0
			if res["work_done"] > 0 and res["work_done"] < res["work_wanted"]:
				counts["partly_funded"] += 1
			if res["status"] != RulesScript.STATUS_CANCELLED:
				counts["high_projects"] += 1 if res["priority"] == "high" else 0
				counts["low_projects"] += 1 if res["priority"] == "low" else 0
		for entry in r["next_workforce"]["project_reductions"]:
			counts["project_reductions"] += 1 if entry["reduced"] > 0 else 0
		for job in RulesScript.JOB_IDS:
			counts["job_reductions"] += 1 if r["next_workforce"]["reduced"][job] > 0 else 0
		counts["unmet_needs"] += 0 if r["migration"]["needs_met"] else 1
		for need in RulesScript.NEED_IDS:
			counts["override_hardship"] += 1 if r["needs"][need]["diverted_by_override"] > 0 else 0
		counts["overrides"] += (r["override_projects"] as Array).size()
		counts["emigration"] += 1 if r["migration"]["emigrants"] > 0 else 0
		counts["immigration"] += 1 if r["migration"]["immigrants"] > 0 else 0
	return counts


## Returns {"ok", "complete", "pinned", "months", "sha256", "expected",
## "state", "outcomes", "coverage", "errors"}; ok means every month resolved
## and the digest matched a non-empty pin.
static func run() -> Dictionary:
	var errors: Array[String] = []
	var state := StateScript.make_fixture()
	var outcomes: Array[Dictionary] = []
	var records := []
	var completed := 0
	for i in MONTHS:
		var plan := PlanScript.from_baseline(state, errors)
		if plan == null or not plan.apply_edits(choices_for_month(state.month, state), errors):
			errors.append("month %d choices rejected" % state.month)
			break
		var resolution := ResolverScript.resolve(state, plan.freeze())
		if not resolution.is_ok():
			errors.append_array(resolution.get_errors())
			break
		var outcome := resolution.get_outcome()
		outcomes.append(outcome)
		records.append(outcome["record"])
		state = resolution.get_state()
		completed += 1
	var digest := state.to_json_text().sha256_text()
	var complete := completed == MONTHS and errors.is_empty()
	return {
		"ok": complete and not PINNED_SHA256.is_empty() and digest == PINNED_SHA256,
		"complete": complete,
		"pinned": not PINNED_SHA256.is_empty(),
		"months": completed,
		"sha256": digest,
		"expected": PINNED_SHA256,
		"state": state,
		"outcomes": outcomes,
		"coverage": coverage(records),
		"errors": errors,
	}
