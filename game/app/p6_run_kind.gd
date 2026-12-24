extends "res://app/p4_run_kind.gd"
## Keep P4's plan, forecast and resolver. The month's climate modifiers come
## only from the committed baseline (calendar and town month), never from the
## plan, so a month's forecast and its Seal use the same exact weather. The
## objective is attached only to the pending result, so retry and
## reconciliation expose it exactly once.
const Slot := preload("res://domain/p6_state.gd")
const Climate := preload("res://domain/p6_climate.gd")
const P4ResolutionScript := preload("res://domain/p4_resolution.gd")
var scenario: String


class Step:
	var state: Slot
	var outcome: Dictionary

	func is_ok() -> bool:
		return true

	func get_state() -> Slot:
		return state.duplicate_state()

	func get_outcome() -> Dictionary:
		return outcome.duplicate(true)


func _init(key: String) -> void:
	scenario = key


func make_initial_state() -> Variant:
	return Slot.opening(scenario)


func open_plan(baseline: Variant, errors: Array[String]) -> Variant:
	return super.open_plan(baseline.town, errors)


func project(baseline: Variant, plan: FrozenPlanScript) -> Variant:
	var month_view: Dictionary = baseline.climate()
	if month_view.is_empty():
		return P4ForecastScript.project(null, plan)
	return P4ForecastScript.project(baseline.town, plan, Climate.modifiers(month_view))


func resolve(baseline: Variant, plan: FrozenPlanScript) -> Variant:
	var month_view: Dictionary = baseline.climate()
	if month_view.is_empty() or Climate.view(baseline.calendar, baseline.town.month + 1).is_empty():
		var errors: Array[String] = ["calendar: month out of range"]
		return P4ResolutionScript.failed(errors)
	var resolution: Variant = P4ResolverScript.resolve(baseline.town, plan, Climate.modifiers(month_view))
	if not resolution.is_ok():
		return resolution
	var step := Step.new()
	step.outcome = resolution.get_outcome()
	step.state = baseline.duplicate_state()
	step.state.generation += 1
	step.state.town = resolution.get_state()
	step.state.previous = baseline.objective.duplicate(true)
	step.state.objective = Slot.advance(scenario, baseline.objective, step.outcome.record, month_view)
	return step
