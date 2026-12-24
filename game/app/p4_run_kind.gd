class_name P4RunKind
extends "res://app/run_kind.gd"
## P4 construction-project rules (P4MonthState, P4Plan, P4Forecast,
## P4Resolver) for RunTransaction.

const P4StateScript := preload("res://domain/p4_month_state.gd")
const P4PlanScript := preload("res://domain/p4_plan.gd")
const P4ForecastScript := preload("res://domain/p4_forecast.gd")
const P4ResolverScript := preload("res://domain/p4_resolver.gd")


func make_initial_state() -> Variant:
	return P4StateScript.make_fixture()


func open_plan(baseline: Variant, errors: Array[String]) -> Variant:
	return P4PlanScript.from_baseline(baseline if baseline is P4StateScript else null, errors)


func project(baseline: Variant, plan: FrozenPlanScript) -> Variant:
	return P4ForecastScript.project(baseline if baseline is P4StateScript else null, plan)


func resolve(baseline: Variant, plan: FrozenPlanScript) -> Variant:
	return P4ResolverScript.resolve(baseline if baseline is P4StateScript else null, plan)
