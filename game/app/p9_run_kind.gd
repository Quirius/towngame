extends "res://app/p8_run_kind.gd"
## P8 plan, forecast and resolver with the P9 governing policies. The plan is
## a P9Plan: the P4 choices plus one choice per policy family. Forecast and
## Seal split a frozen plan into the unchanged P4 plan and the planned stances
## and run the shared P4 simulation with the month's P8 crisis modifiers plus
## the policy modifiers (P9Policy.modifiers), so a forecast and its Seal agree
## exactly. Stances are checked against the committed baseline (eligibility)
## at both. The forecast draws nothing. Only resolve(), an actual Seal,
## resolves the month, draws its single political roll (with the policy
## grievance in the target) and makes exactly one crisis generation, then
## commits the stances, eligibility and policy memory; retry and
## reconciliation reuse the same pending state.
const PolicySlot := preload("res://domain/p9_state.gd")
const Policy := preload("res://domain/p9_policy.gd")
const PolicyPlan := preload("res://domain/p9_plan.gd")
const CrisisKind := preload("res://app/p8_run_kind.gd")


func make_initial_state() -> Variant:
	return PolicySlot.establish(scenario)


func open_plan(baseline: Variant, errors: Array[String]) -> Variant:
	return PolicyPlan.from_slot(baseline.town, baseline.policy, baseline.eligible, baseline.month_index(), errors)


## [P4 frozen plan, planned stances]; [null, {}] when the plan has no policy
## choices.
static func split_plan(plan: FrozenPlanScript) -> Array:
	if plan == null:
		return [null, {}]
	var choices := plan.get_choices()
	var stances := {}
	for family in Policy.FAMILIES:
		var id := Policy.choice_id(family)
		if not choices.has(id):
			return [null, {}]
		stances[family] = choices[id]
		choices.erase(id)
	return [FrozenPlanScript.create(plan.get_run_id(), plan.get_month(), plan.get_generation(), choices), stances]


## P4 policy modifiers of the open month for stances; {} when the calendar
## month is out of range or the stances may not be planned this month.
static func policy_modifiers(baseline: Variant, stances: Dictionary) -> Dictionary:
	var crisis := CrisisKind.month_modifiers(baseline)
	if crisis.is_empty() or not Policy.plan_errors(baseline.policy, baseline.eligible, baseline.month_index(), stances).is_empty():
		return {}
	return Policy.modifiers(crisis, stances)


## The policy record a Seal of stances would make (no draw).
static func project_policy(baseline: Variant, stances: Dictionary) -> Dictionary:
	if baseline == null or not Policy.plan_errors(baseline.policy, baseline.eligible, baseline.month_index(), stances).is_empty():
		return {}
	return Policy.transition(baseline.policy, baseline.eligible, baseline.memory, stances, baseline.month_index())


## Political projection of a forecast record with the grievance of stances;
## {} without a valid forecast.
static func project_policy_politics(baseline: Variant, forecast: Variant, stances: Dictionary) -> Dictionary:
	if baseline == null or forecast == null or not forecast.is_ok():
		return {}
	var policy := project_policy(baseline, stances)
	if policy.is_empty():
		return {}
	return Policy.project_politics(baseline.political, forecast.get_record(), policy.grievance)


## P4 modifiers the forecast and the Seal of stances use; {} when the month
## cannot be planned. P9 (and P10) use exactly policy_modifiers(); a later run
## kind may add its own exact keys here (P11 Legacy talents).
func month_modifiers_for(baseline: Variant, stances: Dictionary) -> Dictionary:
	return policy_modifiers(baseline, stances)


func project(baseline: Variant, plan: FrozenPlanScript) -> Variant:
	var parts := split_plan(plan)
	var modifiers := month_modifiers_for(baseline, parts[1]) if parts[0] != null else {}
	if modifiers.is_empty():
		return P4ForecastScript.project(null, parts[0] if parts[0] != null else plan)
	return P4ForecastScript.project(baseline.town, parts[0], modifiers)


func resolve(baseline: Variant, plan: FrozenPlanScript) -> Variant:
	var parts := split_plan(plan)
	if parts[0] == null:
		var errors: Array[String] = ["policies: the plan has no governing policies"]
		return P4ResolutionScript.failed(errors)
	var stances: Dictionary = parts[1]
	var problems := Policy.plan_errors(baseline.policy, baseline.eligible, baseline.month_index(), stances)
	if not problems.is_empty():
		return P4ResolutionScript.failed(problems)
	var modifiers := month_modifiers_for(baseline, stances)
	if modifiers.is_empty() or Climate.view(baseline.calendar, baseline.town.month + 1).is_empty():
		var errors: Array[String] = ["calendar: month out of range"]
		return P4ResolutionScript.failed(errors)
	if baseline.rng == null or baseline.rng.has_overrun() or baseline.events == null or baseline.events.has_overrun():
		var errors: Array[String] = ["random state unavailable"]
		return P4ResolutionScript.failed(errors)
	var resolution: Variant = P4ResolverScript.resolve(baseline.town, parts[0], modifiers)
	if not resolution.is_ok():
		return resolution
	var step := Step.new()
	step.outcome = resolution.get_outcome()
	var state: PolicySlot = baseline.duplicate_state()
	state.generation += 1
	state.town = resolution.get_state()
	var policy := Policy.transition(baseline.policy, baseline.eligible, baseline.memory, stances, baseline.month_index())
	state.politics = Policy.resolve_politics(baseline.political, step.outcome.record, policy.grievance, state.rng)
	if state.rng.has_overrun():
		var errors: Array[String] = ["politics: random stream exhausted"]
		return P4ResolutionScript.failed(errors)
	state.political = Politics.values_after(state.politics)
	state.policy = stances.duplicate()
	state.eligible = (policy.eligible_after as Dictionary).duplicate()
	state.memory = Policy.memory_after(policy)
	state.policy_record = policy
	# After the month and its political roll: crises advance and the next
	# month's crises are generated once (P8, unchanged).
	var turn := Crises.transition(baseline.crises, baseline.month_index(), state.town, state.events, PolicySlot.allows_policy_crises(scenario))
	if state.events.has_overrun():
		var errors: Array[String] = ["crises: event stream exhausted"]
		return P4ResolutionScript.failed(errors)
	state.crises = turn.crises
	state.crisis = turn.record
	state.previous = baseline.objective.duplicate(true)
	state.objective = PolicySlot.advance_policy_objective(scenario, baseline.objective, state.politics, baseline.crises, state.crises,
		state.town.stocks["coin"])
	step.state = state
	return step
