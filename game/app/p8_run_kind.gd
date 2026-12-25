extends "res://app/p7_run_kind.gd"
## P7 plan, forecast and resolver with the P8 crises. The open month's
## modifiers come only from the committed baseline (calendar, town month and
## the crises committed for it), never from the plan, so a month's forecast
## and its Seal use the same exact weather and crisis effects. The forecast
## draws nothing. Only resolve(), i.e. an actual Seal, resolves the month,
## draws its single political roll and then makes exactly one crisis
## generation for the next month, on copies of the baseline streams that
## become part of the pending state, so retry and reconciliation reuse the
## same outcome, roll, next crises and random states.
const CrisisSlot := preload("res://domain/p8_state.gd")
const Crises := preload("res://domain/p8_crises.gd")


func make_initial_state() -> Variant:
	return CrisisSlot.create(scenario)


## P4 crisis modifiers of the open month (P8Crises.modifiers); {} when the
## calendar month is out of range. The same function serves forecast and Seal.
static func month_modifiers(baseline: Variant) -> Dictionary:
	var month_view: Dictionary = baseline.climate()
	if month_view.is_empty():
		return {}
	return Crises.modifiers(Climate.modifiers(month_view), baseline.crises)


func project(baseline: Variant, plan: FrozenPlanScript) -> Variant:
	var modifiers := month_modifiers(baseline)
	if modifiers.is_empty():
		return P4ForecastScript.project(null, plan)
	return P4ForecastScript.project(baseline.town, plan, modifiers)


func resolve(baseline: Variant, plan: FrozenPlanScript) -> Variant:
	var modifiers := month_modifiers(baseline)
	if modifiers.is_empty() or Climate.view(baseline.calendar, baseline.town.month + 1).is_empty():
		var errors: Array[String] = ["calendar: month out of range"]
		return P4ResolutionScript.failed(errors)
	if baseline.rng == null or baseline.rng.has_overrun() or baseline.events == null or baseline.events.has_overrun():
		var errors: Array[String] = ["random state unavailable"]
		return P4ResolutionScript.failed(errors)
	var resolution: Variant = P4ResolverScript.resolve(baseline.town, plan, modifiers)
	if not resolution.is_ok():
		return resolution
	var step := Step.new()
	step.outcome = resolution.get_outcome()
	var state: CrisisSlot = baseline.duplicate_state()
	state.generation += 1
	state.town = resolution.get_state()
	state.politics = Politics.resolve(baseline.political, step.outcome.record, state.rng)
	if state.rng.has_overrun():
		var errors: Array[String] = ["politics: random stream exhausted"]
		return P4ResolutionScript.failed(errors)
	state.political = Politics.values_after(state.politics)
	# After the month and its political roll: crises advance and the next
	# month's crises are generated once, from the town after the month.
	var turn := Crises.transition(baseline.crises, baseline.month_index(), state.town, state.events, CrisisSlot.allows_new_crises(scenario))
	if state.events.has_overrun():
		var errors: Array[String] = ["crises: event stream exhausted"]
		return P4ResolutionScript.failed(errors)
	state.crises = turn.crises
	state.crisis = turn.record
	state.previous = baseline.objective.duplicate(true)
	state.objective = CrisisSlot.advance_crisis_objective(scenario, baseline.objective, state.politics, baseline.crises, state.crises)
	step.state = state
	return step
