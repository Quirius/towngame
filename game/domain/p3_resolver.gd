class_name P3Resolver
extends RefCounted
## Pure deterministic P3 month resolver.
##
## resolve(baseline, frozen plan) -> P3Resolution. Uses exactly the
## simulation of P3Forecast.simulate_month(), so a forecast and the Seal of
## the same plan always agree. Inputs are never mutated: the next baseline is
## built on a deep copy. Month and generation each advance by exactly one; the
## RNG is carried over unchanged (draws_used 0). The next baseline takes the
## closing stocks and housing, the migrated population, the (possibly
## reduced) assignments, the hardship streak and the plan's claim settings,
## but not its override. Any invalid input yields a failed resolution.

const StateScript := preload("res://domain/p3_month_state.gd")
const RulesScript := preload("res://domain/p3_rules.gd")
const ForecastScript := preload("res://domain/p3_forecast.gd")
const FrozenPlanScript := preload("res://domain/frozen_plan.gd")
const ResolutionScript := preload("res://domain/p3_resolution.gd")
const MonthStateScript := preload("res://domain/month_state.gd")


static func resolve(baseline: StateScript, plan: FrozenPlanScript) -> ResolutionScript:
	var errors: Array[String] = []
	var record := ForecastScript.simulate_month(baseline, plan, errors)
	if record.is_empty():
		return ResolutionScript.failed(errors)
	if baseline.month >= MonthStateScript.INT64_MAX:
		errors.append("resolve: month counter exhausted")
	if baseline.generation >= MonthStateScript.INT64_MAX:
		errors.append("resolve: generation counter exhausted")
	if not errors.is_empty():
		return ResolutionScript.failed(errors)

	var next := baseline.duplicate_state()
	for r in RulesScript.RESOURCE_IDS:
		next.stocks[r] = record["ledger"][r]["closing"]
	next.housing_units = record["housing"]["units_after"]
	next.population = (record["migration"]["population_after"] as Dictionary).duplicate()
	next.assignments = (record["next_workforce"]["assigned_after"] as Dictionary).duplicate()
	next.hardship_streak = record["migration"]["hardship_streak_after"]
	next.claims = RulesScript.claims_from_choices(plan.get_choices())
	next.month = baseline.month + 1
	next.generation = baseline.generation + 1

	errors = next.validate()
	if errors.is_empty() and not next.rng.equals(baseline.rng):
		errors.append("resolve: rng must be preserved unchanged")
	if not errors.is_empty():
		return ResolutionScript.failed(errors)
	var outcome := {
		"draws_used": 0,
		"from_month": baseline.month,
		"generation": next.generation,
		"record": record,
		"to_month": next.month,
	}
	return ResolutionScript.succeeded(next, outcome)
