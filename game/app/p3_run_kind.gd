class_name P3RunKind
extends "res://app/run_kind.gd"
## P3 workforce/production/population rules (P3MonthState, P3Plan,
## P3Forecast, P3Resolver) for RunTransaction.

const P3StateScript := preload("res://domain/p3_month_state.gd")
const P3PlanScript := preload("res://domain/p3_plan.gd")
const P3ForecastScript := preload("res://domain/p3_forecast.gd")
const P3ResolverScript := preload("res://domain/p3_resolver.gd")


func make_initial_state() -> Variant:
	return P3StateScript.make_fixture()


func open_plan(baseline: Variant, errors: Array[String]) -> Variant:
	return P3PlanScript.from_baseline(baseline if baseline is P3StateScript else null, errors)


func project(baseline: Variant, plan: FrozenPlanScript) -> Variant:
	return P3ForecastScript.project(baseline if baseline is P3StateScript else null, plan)


func resolve(baseline: Variant, plan: FrozenPlanScript) -> Variant:
	return P3ResolverScript.resolve(baseline if baseline is P3StateScript else null, plan)
