extends "res://app/p6_run_kind.gd"
## P6 plan, forecast and resolver with the P7 political month attached to the
## pending result. The forecast is P6's unchanged P4 forecast; its political
## projection (P7Politics.project) never touches the political stream. Only
## resolve(), i.e. an actual Seal, draws the month's single political roll, on
## a copy of the baseline stream that becomes part of the pending state, so
## retry and reconciliation reuse the same roll and random state.
const PoliticalSlot := preload("res://domain/p7_state.gd")
const Politics := preload("res://domain/p7_politics.gd")


func make_initial_state() -> Variant:
	return PoliticalSlot.start(scenario)


## Political projection of a forecast record from the committed baseline;
## {} without a valid forecast.
static func project_politics(baseline: Variant, forecast: Variant) -> Dictionary:
	if baseline == null or forecast == null or not forecast.is_ok():
		return {}
	return Politics.project(baseline.political, forecast.get_record())


func resolve(baseline: Variant, plan: FrozenPlanScript) -> Variant:
	var month_view: Dictionary = baseline.climate()
	if month_view.is_empty() or Climate.view(baseline.calendar, baseline.town.month + 1).is_empty():
		var errors: Array[String] = ["calendar: month out of range"]
		return P4ResolutionScript.failed(errors)
	if baseline.rng == null or baseline.rng.has_overrun():
		var errors: Array[String] = ["politics: random state unavailable"]
		return P4ResolutionScript.failed(errors)
	var resolution: Variant = P4ResolverScript.resolve(baseline.town, plan, Climate.modifiers(month_view))
	if not resolution.is_ok():
		return resolution
	var step := Step.new()
	step.outcome = resolution.get_outcome()
	var state: PoliticalSlot = baseline.duplicate_state()
	state.generation += 1
	state.town = resolution.get_state()
	state.politics = Politics.resolve(baseline.political, step.outcome.record, state.rng)
	if state.rng.has_overrun():
		var errors: Array[String] = ["politics: random stream exhausted"]
		return P4ResolutionScript.failed(errors)
	state.political = Politics.values_after(state.politics)
	state.previous = baseline.objective.duplicate(true)
	state.objective = PoliticalSlot.advance_objective(scenario, baseline.objective, state.politics)
	step.state = state
	return step
