class_name P2ReplayDiagnostic
extends RefCounted
## In-memory P2 golden replay (no storage access, no UI).
##
## Replays 100 months of the P2 fixture through P2Plan -> P2Resolver with the
## deterministic choices below (claims on every resource and priority, with
## occasional overrides) and compares the canonical final state digest with
## the pinned golden value. tests/reference/p2_replay_reference.py reproduces
## the same final state and digest independently (plain Python, no Godot).

const StateScript := preload("res://domain/p2_month_state.gd")
const PlanScript := preload("res://domain/p2_plan.gd")
const ResolverScript := preload("res://domain/p2_resolver.gd")
const RulesScript := preload("res://domain/p2_rules.gd")

const MONTHS := 100
## Pin independently verified against Godot and tests/reference/p2_replay_reference.py.
## A matching digest verifies the complete canonical fixture state.

const PINNED_SHA256 := "ef4ea62c4020e96169c9d3dd4bb633672ff05202b1b00e1a1e7e4dc0eacabe5b"


static func choices_for_month(month: int) -> Dictionary:
	return {
		"claim_a_amount": (month * 7) % 13,
		"claim_a_priority": RulesScript.PRIORITIES[month % 3],
		"claim_a_reserve": month % 10 == 3,
		"claim_a_resource": RulesScript.RESOURCE_IDS[month % 4],
		"claim_b_amount": (month * 5) % 11,
		"claim_b_priority": RulesScript.PRIORITIES[(month + 1) % 3],
		"claim_b_reserve": month % 15 == 7,
		"claim_b_resource": RulesScript.RESOURCE_IDS[(month * 3 + 1) % 4],
	}


## Returns {"ok", "months", "sha256", "expected", "state", "outcomes", "errors"};
## ok means every month resolved and the digest matched the pin.
static func run() -> Dictionary:
	var errors: Array[String] = []
	var state := StateScript.make_fixture()
	var outcomes: Array[Dictionary] = []
	var completed := 0
	for i in MONTHS:
		var plan := PlanScript.from_baseline(state, errors)
		if plan == null or not plan.apply_edits(choices_for_month(state.month), errors):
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
		"months": completed,
		"sha256": digest,
		"expected": PINNED_SHA256,
		"state": state,
		"outcomes": outcomes,
		"errors": errors,
	}
