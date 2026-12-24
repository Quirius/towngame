class_name P3ReplayDiagnostic
extends RefCounted
## In-memory P3 golden replay (no storage access, no UI).
##
## Replays 100 months of the P3 fixture through P3Plan -> P3Resolver with the
## deterministic choices below and compares the canonical final state digest
## with the pinned golden value. tests/reference/p3_replay_reference.py
## reproduces the same final state and digest independently (plain Python,
## no Godot).
##
## Choices per month (depend only on the month and the month's baseline):
##   months with month % 20 in 13..18: "lean food" - no food workers, stone and
##     wood filled up to the available adults (exercises shortages,
##     emigration and proportional job reduction)
##   other months with month % 6 == 5: standing assignments kept unchanged
##   otherwise: food 6 + month % 5, stone 1 + month % 3, wood 3 + month % 4
##   each job is clamped to its capacity and to the adults still unassigned,
##   in job id order (food, stone, wood); sample claims as in the P2 replay.

const StateScript := preload("res://domain/p3_month_state.gd")
const PlanScript := preload("res://domain/p3_plan.gd")
const ResolverScript := preload("res://domain/p3_resolver.gd")
const RulesScript := preload("res://domain/p3_rules.gd")

const MONTHS := 100
## Pin only after independent agreement of Godot and
## tests/reference/p3_replay_reference.py (root verification). Empty = pending.
const PINNED_SHA256 := "d5c118ee2278f8bc69d9bfc8744f67d5aab24e3bfd7cf3b04bbdbbe564a60a22"


static func choices_for_month(month: int, baseline: StateScript) -> Dictionary:
	var raw := {}
	var phase := month % 20
	if phase >= 13 and phase <= 18:
		raw = {"food": 0, "stone": 30, "wood": 40}
	elif month % 6 == 5:
		raw = baseline.assignments.duplicate()
	else:
		raw = {"food": 6 + month % 5, "stone": 1 + month % 3, "wood": 3 + month % 4}
	var left: int = baseline.population[RulesScript.WORKING_GROUP]
	var capacity: Dictionary = baseline.fixture_inputs["job_capacity"]
	var choices := {}
	for job in RulesScript.JOB_IDS:
		var workers: int = mini(mini(raw[job], capacity[job]), left)
		choices[RulesScript.ASSIGN_PREFIX + job] = workers
		left -= workers
	choices["claim_a_amount"] = (month * 7) % 13
	choices["claim_a_priority"] = RulesScript.PRIORITIES[month % 3]
	choices["claim_a_reserve"] = month % 10 == 3
	choices["claim_a_resource"] = RulesScript.RESOURCE_IDS[month % 4]
	choices["claim_b_amount"] = (month * 5) % 11
	choices["claim_b_priority"] = RulesScript.PRIORITIES[(month + 1) % 3]
	choices["claim_b_reserve"] = month % 15 == 7
	choices["claim_b_resource"] = RulesScript.RESOURCE_IDS[(month * 3 + 1) % 4]
	return choices


## Returns {"ok", "pinned", "months", "sha256", "expected", "state",
## "outcomes", "errors"}; ok means every month resolved and the digest matched
## a non-empty pin.
static func run() -> Dictionary:
	var errors: Array[String] = []
	var state := StateScript.make_fixture()
	var outcomes: Array[Dictionary] = []
	var completed := 0
	for i in MONTHS:
		var plan := PlanScript.from_baseline(state, errors)
		if plan == null or not plan.apply_edits(choices_for_month(state.month, state), errors):
			break
		var resolution := ResolverScript.resolve(state, plan.freeze())
		if not resolution.is_ok():
			errors.append_array(resolution.get_errors())
			break
		outcomes.append(resolution.get_outcome())
		state = resolution.get_state()
		completed += 1
	var digest := state.to_json_text().sha256_text()
	return {
		"ok": completed == MONTHS and not PINNED_SHA256.is_empty() and digest == PINNED_SHA256 and errors.is_empty(),
		"pinned": not PINNED_SHA256.is_empty(),
		"months": completed,
		"sha256": digest,
		"expected": PINNED_SHA256,
		"state": state,
		"outcomes": outcomes,
		"errors": errors,
	}
