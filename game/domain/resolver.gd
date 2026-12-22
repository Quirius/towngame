class_name Resolver
extends RefCounted
## Pure deterministic month resolver (P1 contract).
##
## resolve(baseline, frozen plan) -> Resolution. Inputs are never mutated: the
## next baseline is built on a deep copy, so a failed resolution leaves no
## trace. Month and generation each advance by exactly one. The RNG is used
## only here, in a fixed order (sample_c rolls, in sequence). Any invalid input,
## int64 overflow or exhausted counter (month, generation, RNG draws) yields a
## failed Resolution; a successful one always carries a valid state.

const MonthStateScript := preload("res://domain/month_state.gd")
const RulesScript := preload("res://domain/fixture_rules.gd")
const FrozenPlanScript := preload("res://domain/frozen_plan.gd")
const ResolutionScript := preload("res://domain/resolution.gd")


static func resolve(baseline: MonthStateScript, plan: FrozenPlanScript) -> ResolutionScript:
	var errors: Array[String] = []
	if baseline == null or plan == null:
		errors.append("resolve: baseline and plan are required")
		return ResolutionScript.failed(errors)
	errors = baseline.validate()
	if errors.is_empty():
		errors = RulesScript.validate_state(baseline)
	if not errors.is_empty():
		return ResolutionScript.failed(errors)
	if plan.get_run_id() != baseline.run_id or plan.get_month() != baseline.month or plan.get_generation() != baseline.generation:
		errors.append("resolve: plan was not made from this baseline")
		return ResolutionScript.failed(errors)
	var raw_choices := plan.get_choices()
	errors = RulesScript.validate_choices(raw_choices)
	if not errors.is_empty():
		return ResolutionScript.failed(errors)
	if baseline.month >= MonthStateScript.INT64_MAX:
		errors.append("resolve: month counter exhausted")
	if baseline.generation >= MonthStateScript.INT64_MAX:
		errors.append("resolve: generation counter exhausted")
	if not errors.is_empty():
		return ResolutionScript.failed(errors)

	var choices := RulesScript.to_typed_choices(raw_choices)
	var next := baseline.duplicate_state()

	# Known effects, identical to Forecast.
	var known := RulesScript.project_known(baseline.fixture_values, choices, errors)
	if not errors.is_empty():
		return ResolutionScript.failed(errors)
	for id in RulesScript.required_ids():
		if known.has(id):
			next.fixture_values[id] = known[id]

	# Hidden effect: the only RNG use in the monthly transaction.
	var draws_before := next.rng.get_draw_count()
	var rolls: Array[int] = []
	for i in choices[RulesScript.ROLL_COUNT_ID]:
		rolls.append(next.rng.next_int_range(RulesScript.ROLL_MIN, RulesScript.ROLL_MAX))
	if next.rng.has_overrun():
		errors.append("resolve: rng draw counter exhausted")
		return ResolutionScript.failed(errors)
	var roll_sum := 0
	for roll in rolls:
		roll_sum += roll
	var roll_total := RulesScript.checked_add(next.fixture_values[RulesScript.ROLL_TOTAL_ID], roll_sum)
	if roll_total.is_empty():
		errors.append("resolve: '%s' would overflow int64" % RulesScript.ROLL_TOTAL_ID)
		return ResolutionScript.failed(errors)
	next.fixture_values[RulesScript.ROLL_TOTAL_ID] = roll_total[0]

	next.month = baseline.month + 1
	next.generation = baseline.generation + 1

	errors = next.validate()
	if errors.is_empty():
		errors = RulesScript.validate_state(next)
	if not errors.is_empty():
		return ResolutionScript.failed(errors)

	var changes: Array[Dictionary] = []
	for id in RulesScript.required_ids():
		var from: int = baseline.fixture_values[id]
		var to: int = next.fixture_values[id]
		if from != to:
			changes.append({"id": id, "from": from, "to": to})
	var outcome := {
		"from_month": baseline.month,
		"to_month": next.month,
		"generation": next.generation,
		"rolls": rolls,
		"roll_sum": roll_sum,
		"draws_used": next.rng.get_draw_count() - draws_before,
		"changes": changes,
	}
	return ResolutionScript.succeeded(next, outcome)
