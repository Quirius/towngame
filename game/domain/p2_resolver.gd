class_name P2Resolver
extends RefCounted
## Pure deterministic P2 month resolver.
##
## resolve(baseline, frozen plan) -> P2Resolution. Uses exactly the allocation
## of P2Forecast.allocate_month(), so a forecast and the Seal of the same plan
## always agree. Inputs are never mutated: the next baseline is built on a deep
## copy. Month and generation each advance by exactly one; the RNG is carried
## over unchanged (draws_used 0). The next baseline keeps the plan's claim
## settings but not its override. Any invalid input, stock outside
## 0..STOCK_MAX or exhausted counter yields a failed resolution.

const StateScript := preload("res://domain/p2_month_state.gd")
const RulesScript := preload("res://domain/p2_rules.gd")
const ForecastScript := preload("res://domain/p2_forecast.gd")
const FrozenPlanScript := preload("res://domain/frozen_plan.gd")
const ResolutionScript := preload("res://domain/p2_resolution.gd")
const MonthStateScript := preload("res://domain/month_state.gd")


static func resolve(baseline: StateScript, plan: FrozenPlanScript) -> ResolutionScript:
	var errors: Array[String] = []
	var allocation := ForecastScript.allocate_month(baseline, plan, errors)
	if allocation.is_empty():
		return ResolutionScript.failed(errors)
	if baseline.month >= MonthStateScript.INT64_MAX:
		errors.append("resolve: month counter exhausted")
	if baseline.generation >= MonthStateScript.INT64_MAX:
		errors.append("resolve: generation counter exhausted")
	if not errors.is_empty():
		return ResolutionScript.failed(errors)

	var next := baseline.duplicate_state()
	for r in RulesScript.RESOURCE_IDS:
		next.stocks[r] = allocation["ledger"][r]["closing"]
	next.housing_units = allocation["housing"]["units_after"]
	next.claims = RulesScript.claims_from_choices(plan.get_choices())
	next.month = baseline.month + 1
	next.generation = baseline.generation + 1

	errors = next.validate()
	if errors.is_empty() and not next.rng.equals(baseline.rng):
		errors.append("resolve: rng must be preserved unchanged")
	if not errors.is_empty():
		return ResolutionScript.failed(errors)
	var outcome := {
		"allocation": allocation,
		"draws_used": 0,
		"from_month": baseline.month,
		"generation": next.generation,
		"to_month": next.month,
	}
	return ResolutionScript.succeeded(next, outcome)
