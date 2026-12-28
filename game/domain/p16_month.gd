class_name P16Month
extends RefCounted
## The one P16 month resolver: the forecast, the Seal (through
## app/p16_run_kind.gd), the save check (persistence/p16_generation_codec.gd),
## the tests, the replay diagnostic and the calibration runner all call these
## functions, so a forecast and its Seal agree exactly and a reload recomputes
## the same month.
##
## Seal order of one month: exactly P15Month's, except that the simulation is
## P16Rules.simulate with the town's region (production yield and carry,
## trade capacity and availability, crisis severity), the town after the month
## also carries the regional production carry, and the objective is P16's.
## The month's quotes, crises, climate, politics and both random streams are
## P15's unchanged: the region adds no draw, and the crisis transition
## (schedule, timing, durations, World Pressure) never sees the region.
const SlotScript := preload("res://domain/p16_state.gd")
const Rules := preload("res://domain/p16_rules.gd")
const P15R := preload("res://domain/p15_rules.gd")
const Geo := preload("res://domain/p16_geography.gd")
const MarketRules := preload("res://domain/p13_market.gd")
const PlankMarket := preload("res://domain/p14_market.gd")
const P12M := preload("res://domain/p12_month.gd")
const PoliticsRules := preload("res://domain/p15_politics.gd")
const CrisisRules := preload("res://domain/p12_crises.gd")
const ScoreRules := preload("res://domain/p12_score.gd")
const RowRules := preload("res://domain/p15_score.gd")
const PlanScript := preload("res://domain/p15_plan.gd")
const ForecastScript := preload("res://domain/p16_forecast.gd")
const Policy := preload("res://domain/p9_policy.gd")
const Tax := preload("res://domain/p12_policy.gd")
const Politics := preload("res://domain/p7_politics.gd")
const Climate := preload("res://domain/p6_climate.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const Chronicle := preload("res://domain/p10_chronicle.gd")
const FrozenPlanScript := preload("res://domain/frozen_plan.gd")
const MonthStateScript := preload("res://domain/month_state.gd")


class Step:
	var ok := false
	var errors: Array[String] = []
	var state: Variant = null
	var outcome: Dictionary = {}

	func is_ok() -> bool:
		return ok

	func get_errors() -> Array[String]:
		return errors.duplicate()

	func get_state() -> Variant:
		return state.duplicate_state() if state != null else null

	func get_outcome() -> Dictionary:
		return outcome.duplicate(true)


static func _failed(errors: Array[String]) -> Step:
	var step := Step.new()
	step.errors = errors.duplicate()
	if step.errors.is_empty():
		step.errors.append("resolve: failed")
	return step


## The P15 plan (the same choices) over the P16 town.
static func open_plan(slot: Variant, errors: Array[String]) -> Variant:
	if slot == null or not slot is SlotScript:
		errors.append("plan: not a P16 slot")
		return null
	return PlanScript.open_p15(slot.town, slot.policy, slot.eligible, slot.month_index(), errors)


static func split(plan: FrozenPlanScript) -> Array:
	return P12M.split(plan)


## The month modifiers the simulation receives: P12's climate, crises,
## stances, talents and carry WITHOUT the region (P16Rules.simulate applies
## the regional severity once).
static func modifiers_for(slot: Variant, stances: Dictionary) -> Dictionary:
	if slot == null or not slot is SlotScript:
		return {}
	var crisis: Dictionary = slot.base_crisis_modifiers()
	if crisis.is_empty() or not Policy.plan_errors(slot.policy, slot.eligible, slot.month_index(), stances).is_empty():
		return {}
	return Tax.modifiers(crisis, stances, slot.talents, slot.carry)


## The same modifiers with the regional crisis severity (previews and views).
static func regional_modifiers_for(slot: Variant, stances: Dictionary) -> Dictionary:
	var base := modifiers_for(slot, stances)
	return Geo.scale_crisis(slot.region(), base) if not base.is_empty() else {}


## The open month's P13 quotes without the region (the simulation's input).
static func base_quotes_for(slot: Variant) -> Dictionary:
	if slot == null or not slot is SlotScript:
		return {}
	return MarketRules.quotes(slot.month_index(), slot.crises, slot.town.market_momentum)


static func base_plank_quote_for(slot: Variant) -> Dictionary:
	if slot == null or not slot is SlotScript:
		return {}
	return PlankMarket.quote(slot.month_index(), slot.crises, int(slot.town.works["plank_momentum"]))


## The open month's Food, Stone and Wood quotes with the regional
## availability, locked by the slot.
static func quotes_for(slot: Variant) -> Dictionary:
	var base := base_quotes_for(slot)
	return Rules.regional_quotes(slot.region(), base) if not base.is_empty() else {}


static func plank_quote_for(slot: Variant) -> Dictionary:
	var base := base_plank_quote_for(slot)
	return Rules.regional_plank_quote(slot.region(), base) if not base.is_empty() else {}


## The exact month record of plan on slot; {} with errors.
static func simulate(slot: Variant, plan: FrozenPlanScript, errors: Array[String]) -> Dictionary:
	if slot == null or plan == null or not slot is SlotScript:
		errors.append("p16: a P16 slot and a plan are required")
		return {}
	if slot.is_finished():
		errors.append("p16: this run has ended")
		return {}
	var town: Variant = slot.town
	if plan.get_run_id() != town.run_id or plan.get_month() != town.month or plan.get_generation() != town.generation:
		errors.append("p16: plan was not made from this baseline")
		return {}
	var parts := split(plan)
	var choices: Dictionary = parts[0]
	var stances: Dictionary = parts[1]
	if choices.is_empty():
		errors.append("policies: the plan has no governing policies")
		return {}
	var problems := Policy.plan_errors(slot.policy, slot.eligible, slot.month_index(), stances)
	if not problems.is_empty():
		errors.append_array(problems)
		return {}
	var ids: Array[String] = town.project_ids()
	problems = P15R.validate_choices(choices, ids)
	if not problems.is_empty():
		errors.append_array(problems)
		return {}
	var modifiers := modifiers_for(slot, stances)
	if modifiers.is_empty():
		errors.append("calendar: month out of range")
		return {}
	return Rules.simulate(town.to_opening(), town.fixture_inputs, P15R.plan_from_choices(choices, ids), errors, modifiers, base_quotes_for(slot),
		base_plank_quote_for(slot), town.geography)


static func project(slot: Variant, plan: FrozenPlanScript) -> ForecastScript:
	var errors: Array[String] = []
	var record := simulate(slot, plan, errors)
	if record.is_empty():
		return ForecastScript.p16_failure(errors)
	return ForecastScript.from_p16_record(slot.town.month, record, slot.town.fixture_inputs)


## The political month of record without the roll (P15's: debt included).
static func project_politics(slot: Variant, record: Dictionary, stances: Dictionary) -> Dictionary:
	if slot == null or not slot is SlotScript or record.is_empty():
		return {}
	var policy := Policy.transition(slot.policy, slot.eligible, slot.memory, stances, slot.month_index())
	if policy.is_empty():
		return {}
	return PoliticsRules.project_politics(slot.political, record, policy)


## The town after record (validated); null with errors.
static func next_town(town: Variant, record: Dictionary, errors: Array[String]) -> Variant:
	if town.month >= MonthStateScript.INT64_MAX or town.generation >= MonthStateScript.INT64_MAX:
		errors.append("resolve: month or generation counter exhausted")
		return null
	var next: Variant = town.duplicate_state()
	for r in P15R.RESOURCE_IDS:
		next.stocks[r] = record["ledger"][r]["closing"]
	next.housing_units = record["housing"]["units_after"]
	next.population = (record["migration"]["population_after"] as Dictionary).duplicate()
	next.assignments = (record["next_workforce"]["assigned_after"] as Dictionary).duplicate()
	next.hardship_streak = record["migration"]["hardship_streak_after"]
	next.projects = (record["projects_after"] as Array).duplicate(true)
	next.buildings = (record["buildings_after"] as Dictionary).duplicate()
	next.next_project_seq = record["next_project_seq_after"]
	next.market_orders = (record["plan"]["market_orders"] as Dictionary).duplicate(true)
	next.market_momentum = (record["market"]["momentum_after"] as Dictionary).duplicate()
	var works: Dictionary = record["works"]
	next.works = {"founded": (town.works["founded"] as Dictionary).duplicate(), "mill_reserve": works["plan"]["mill_reserve"],
		"mill_workers": works["mill_next"]["after"],
		"plank_momentum": works["plank_momentum_after"], "plank_order": (works["plan"]["plank_order"] as Dictionary).duplicate(),
		"planks": works["planks"]["closing"]}
	var research: Dictionary = record["research"]
	next.research = {"active": research["active_after"], "debt_months": record["treasury"]["debt_months_after"],
		"discoveries": (research["work"]["discoveries_after"] as Dictionary).duplicate(true), "scholars": research["scholars_next"]["after"]}
	next.geography = {"archetype": town.geography["archetype"], "carry": (record["geography"]["carry_after"] as Dictionary).duplicate(),
		"trait": town.geography["trait"]}
	next.month = town.month + 1
	next.generation = town.generation + 1
	var problems: Array[String] = next.validate()
	if not problems.is_empty():
		errors.append_array(problems)
		return null
	return next


## An actual Seal of plan on slot: Step {state, outcome}.
static func resolve(slot: Variant, plan: FrozenPlanScript) -> Step:
	var errors: Array[String] = []
	if slot == null or not slot is SlotScript:
		errors.append("p16: not a P16 slot")
		return _failed(errors)
	if slot.rng == null or slot.rng.has_overrun() or slot.events == null or slot.events.has_overrun():
		errors.append("random state unavailable")
		return _failed(errors)
	var record := simulate(slot, plan, errors)
	if record.is_empty():
		return _failed(errors)
	if Climate.view(slot.calendar, slot.town.month + 1).is_empty():
		errors.append("calendar: month out of range")
		return _failed(errors)
	var before_dict: Dictionary = slot.to_dict_checked(errors)
	if before_dict.is_empty():
		return _failed(errors)
	var stances: Dictionary = split(plan)[1]
	var index: int = slot.month_index()
	var state: Variant = slot.duplicate_state()
	state.generation += 1
	state.town = next_town(slot.town, record, errors)
	if state.town == null:
		return _failed(errors)
	var policy := Policy.transition(slot.policy, slot.eligible, slot.memory, stances, index)
	state.politics = PoliticsRules.resolve_politics(slot.political, record, policy, state.rng)
	if state.rng.has_overrun():
		errors.append("politics: random stream exhausted")
		return _failed(errors)
	state.political = Politics.values_after(state.politics)
	state.policy = stances.duplicate()
	state.eligible = (policy["eligible_after"] as Dictionary).duplicate()
	state.memory = Policy.memory_after(policy)
	state.policy_record = policy
	var turn := CrisisRules.transition(slot.crises, index, state.town, state.events, SlotScript.allows_new_crises_p16(slot.scenario))
	if state.events.has_overrun():
		errors.append("crises: event stream exhausted")
		return _failed(errors)
	state.crises = turn["crises"]
	state.crisis = turn["record"]
	var carry := Legacy.carry_after(record, slot.talents, slot.carry)
	if carry.is_empty():
		errors.append("legacy: the talent bonus is out of range")
		return _failed(errors)
	state.carry_before = (slot.carry as Dictionary).duplicate()
	state.carry = carry
	var survived: bool = not state.politics["overthrown"]
	var scored := ScoreRules.step(slot.score, record, survived)
	var resolved: Dictionary = Climate.view(slot.calendar, slot.town.month)
	var facts := {"base_capacity": slot.town.fixture_inputs["job_capacity"], "crisis": turn["record"], "generation": state.generation,
		"index": index, "policy_record": policy, "politics": state.politics, "survived": survived, "weather": resolved["severity"]}
	var row := RowRules.row(record, facts, scored, slot.total)
	if int(row["total"]) > RowRules.TOTAL_MAX:
		errors.append("score: the total is out of bounds")
		return _failed(errors)
	Chronicle.append(state.chronicle, state.folded, row)
	state.total = row["total"]
	state.score = scored["block"]
	state.previous = (slot.objective as Dictionary).duplicate(true)
	state.objective = SlotScript.advance_p16_objective(slot.scenario, slot.objective, state.politics, record)
	state.status = state.objective["status"]
	var problems: Array[String] = state.validate()
	if not problems.is_empty():
		errors.append_array(problems)
		return _failed(errors)
	var step := Step.new()
	step.ok = true
	step.state = state
	var score_view := scored.duplicate(true)
	score_view.erase("block")
	step.outcome = {"before": before_dict, "choices": plan.get_choices(), "draws_used": 1, "from_month": slot.town.month,
		"generation": state.generation, "record": record, "score": score_view, "to_month": state.town.month}
	return step


## A frozen plan of choices for slot (tests, replay, calibration, codec).
static func freeze(slot: Variant, choices: Dictionary) -> FrozenPlanScript:
	return FrozenPlanScript.create(slot.town.run_id, slot.town.month, slot.town.generation, choices)
