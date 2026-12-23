class_name P2RunKind
extends "res://app/run_kind.gd"
## P2 resources/households rules (P2MonthState, P2Plan, P2Forecast,
## P2Resolver) for RunTransaction.

const P2StateScript := preload("res://domain/p2_month_state.gd")
const P2PlanScript := preload("res://domain/p2_plan.gd")
const P2ForecastScript := preload("res://domain/p2_forecast.gd")
const P2ResolverScript := preload("res://domain/p2_resolver.gd")


func make_initial_state() -> Variant:
	return P2StateScript.make_fixture()


func open_plan(baseline: Variant, errors: Array[String]) -> Variant:
	return P2PlanScript.from_baseline(baseline if baseline is P2StateScript else null, errors)


func project(baseline: Variant, plan: FrozenPlanScript) -> Variant:
	return P2ForecastScript.project(baseline if baseline is P2StateScript else null, plan)


func resolve(baseline: Variant, plan: FrozenPlanScript) -> Variant:
	return P2ResolverScript.resolve(baseline if baseline is P2StateScript else null, plan)
