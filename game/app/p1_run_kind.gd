class_name P1RunKind
extends "res://app/run_kind.gd"
## P1 synthetic fixture rules (MonthState, Plan, Forecast, Resolver) for
## RunTransaction. Behaviour is exactly the approved P1 contract.

const MonthStateScript := preload("res://domain/month_state.gd")
const PlanScript := preload("res://domain/plan.gd")
const ForecastScript := preload("res://domain/forecast.gd")
const ResolverScript := preload("res://domain/resolver.gd")


func make_initial_state() -> Variant:
	return MonthStateScript.make_fixture()


func open_plan(baseline: Variant, errors: Array[String]) -> Variant:
	return PlanScript.from_baseline(baseline if baseline is MonthStateScript else null, errors)


func project(baseline: Variant, plan: FrozenPlanScript) -> Variant:
	return ForecastScript.project(baseline if baseline is MonthStateScript else null, plan)


func resolve(baseline: Variant, plan: FrozenPlanScript) -> Variant:
	return ResolverScript.resolve(baseline if baseline is MonthStateScript else null, plan)
