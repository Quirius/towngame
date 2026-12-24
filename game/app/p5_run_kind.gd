extends "res://app/p4_run_kind.gd"
## Keep P4's plan, forecast and resolver unchanged. Attach the objective only
## to the pending result, so retry and reconciliation expose it exactly once.
const Slot := preload("res://domain/p5_state.gd")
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
	return Slot.start(scenario)


func open_plan(baseline: Variant, errors: Array[String]) -> Variant:
	return super.open_plan(baseline.town, errors)


func project(baseline: Variant, plan: FrozenPlanScript) -> Variant:
	return super.project(baseline.town, plan)


func resolve(baseline: Variant, plan: FrozenPlanScript) -> Variant:
	var resolution: Variant = super.resolve(baseline.town, plan)
	if not resolution.is_ok():
		return resolution
	var step := Step.new()
	step.outcome = resolution.get_outcome()
	step.state = baseline.duplicate_state()
	step.state.generation += 1
	step.state.town = resolution.get_state()
	step.state.previous = baseline.objective.duplicate(true)
	step.state.objective = Slot.advance(scenario, baseline.objective, step.outcome.record)
	return step
