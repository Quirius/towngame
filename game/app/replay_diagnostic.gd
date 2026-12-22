class_name ReplayDiagnostic
extends RefCounted
## In-memory smoke/replay diagnostic (no storage access, no UI).
##
## Replays the synthetic 100-month fixture through Plan -> Resolver and compares
## the canonical final state digest with the independently verified golden
## value. Reached only via a command-line user argument (see ui/main_ui.gd),
## never through a visible control.

const MonthStateScript := preload("res://domain/month_state.gd")
const PlanScript := preload("res://domain/plan.gd")
const ResolverScript := preload("res://domain/resolver.gd")

const COMMAND_ARG := "--towngame-replay-diagnostic"
const MONTHS := 100
const PINNED_SHA256 := "178d7ed98d0e710af51cd1767dc055dcdfd8f7694b5d4e5934d4771103a82b70"


static func choices_for_month(month: int) -> Dictionary:
	return {"sample_a": (month * 37) % 101, "sample_b": (month * 13) % 101 - 50, "sample_c": month % 10}


## Returns {"ok", "months", "sha256", "expected", "errors"}; ok means every
## month resolved and the digest matched.
static func run() -> Dictionary:
	var errors: Array[String] = []
	var state := MonthStateScript.make_fixture()
	var completed := 0
	for i in MONTHS:
		var plan := PlanScript.from_baseline(state, errors)
		if plan == null or not plan.apply_edits(choices_for_month(state.month), errors):
			break
		var resolution := ResolverScript.resolve(state, plan.freeze())
		if not resolution.is_ok():
			errors.append_array(resolution.get_errors())
			break
		state = resolution.get_state()
		completed += 1
	var digest := state.to_json_text().sha256_text()
	return {
		"ok": completed == MONTHS and digest == PINNED_SHA256 and errors.is_empty(),
		"months": completed,
		"sha256": digest,
		"expected": PINNED_SHA256,
		"errors": errors,
	}
