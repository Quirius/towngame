class_name P20Month
extends RefCounted
## The one P20 resolver: the forecast, the Seal, the card commits and the two
## decisions (difficulty, then Ambition); the save check
## (persistence/p20_generation_codec.gd), the tests and the reference all
## call these functions.
##
## Normal. Every month function is P19Month's, called unchanged on the P20
## slot (the P20 slot only adds the difficulty block), so a Normal run is
## exactly a P19 run: the same simulation, politics, crises, cards, random
## streams, score and Ambition progress.
##
## Hard. _simulate and _seal repeat P18Month.simulate (with P16Month.simulate)
## and P18Month.resolve (with P19Month's Ambition carry) step for step; the
## only differences, each marked "Hard:" below, are
##   the market quotes at the effective pressure (P20Pressure.quotes);
##   the crisis modifiers (the slot's base_crisis_modifiers, P20State);
##   the political month (P20Difficulty.politics_of before the one roll);
##   the crisis transition (P20Pressure.transition);
##   the Chronicle row's pressure (the effective pressure).
## Called with "normal" they are exactly P19's (test_p20_rules compares them
## byte for byte), so the copy cannot drift unseen.
##
## Gates. While the difficulty is pending nothing but the difficulty
## decision is allowed (no Ambition, card or Seal). The Ambition decision is
## P19Month.select, refused while the difficulty is pending or when the run
## was founded with the Ambitions locked.
##
## Difficulty decision. One commit of its own, only for a run founded with
## Hard open, before anything else: event {action "choose", level normal|
## hard, generation} must name the slot's generation (a stale, repeated or
## late request is refused). It changes nothing but the difficulty block and
## the generation counters; no card is drawn and no random stream advanced.
const SlotScript := preload("res://domain/p20_state.gd")
const P18SlotScript := preload("res://domain/p18_state.gd")
const P16SlotScript := preload("res://domain/p16_state.gd")
const P19M := preload("res://domain/p19_month.gd")
const P18M := preload("res://domain/p18_month.gd")
const P16M := preload("res://domain/p16_month.gd")
const Difficulty := preload("res://domain/p20_difficulty.gd")
const PressureRules := preload("res://domain/p20_pressure.gd")
const Ambitions := preload("res://domain/p19_ambitions.gd")
const Cards := preload("res://domain/p18_cards.gd")
const P18R := preload("res://domain/p18_rules.gd")
const P16Rules := preload("res://domain/p16_rules.gd")
const P15R := preload("res://domain/p15_rules.gd")
const PoliticsRules := preload("res://domain/p15_politics.gd")
const CrisisRules := preload("res://domain/p12_crises.gd")
const ScoreRules := preload("res://domain/p12_score.gd")
const RowRules := preload("res://domain/p15_score.gd")
const ForecastScript := preload("res://domain/p16_forecast.gd")
const Policy := preload("res://domain/p9_policy.gd")
const Politics := preload("res://domain/p7_politics.gd")
const Climate := preload("res://domain/p6_climate.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const Chronicle := preload("res://domain/p10_chronicle.gd")
const Wire := preload("res://domain/p4_wire.gd")
const FrozenPlanScript := preload("res://domain/frozen_plan.gd")

const NO_CARD := "none"


static func _is_slot(slot: Variant) -> bool:
	return slot != null and slot is SlotScript


static func _failed(errors: Array[String]) -> Variant:
	return P18M._failed(errors)


static func _hard(slot: Variant) -> bool:
	return slot.applied_level() == Difficulty.HARD


# --- Month ----------------------------------------------------------------------

static func open_plan(slot: Variant, errors: Array[String]) -> Variant:
	if not _is_slot(slot):
		errors.append("plan: not a P20 slot")
		return null
	return P19M.open_plan(slot, errors)


## The month modifiers (the slot's crisis modifiers are at its level).
static func modifiers_for(slot: Variant, stances: Dictionary) -> Dictionary:
	return P19M.modifiers_for(slot, stances) if _is_slot(slot) else {}


static func regional_modifiers_for(slot: Variant, stances: Dictionary) -> Dictionary:
	return P18M.regional_modifiers_for(slot, stances) if _is_slot(slot) else {}


## The open month's Food, Stone and Wood quotes with the region, at the level.
static func quotes_for(slot: Variant) -> Dictionary:
	if not _is_slot(slot):
		return {}
	if not _hard(slot):
		return P18M.quotes_for(slot)
	return P16Rules.regional_quotes(slot.region(), PressureRules.quotes(slot.applied_level(), slot.month_index(), slot.crises, slot.town.market_momentum))


static func plank_quote_for(slot: Variant) -> Dictionary:
	if not _is_slot(slot):
		return {}
	if not _hard(slot):
		return P18M.plank_quote_for(slot)
	return P16Rules.regional_plank_quote(slot.region(), PressureRules.plank_quote(slot.applied_level(), slot.month_index(), slot.crises,
		int(slot.town.works["plank_momentum"])))


static func simulate(slot: Variant, plan: FrozenPlanScript, errors: Array[String]) -> Dictionary:
	if not _is_slot(slot):
		errors.append("p20: a P20 slot is required")
		return {}
	if not _hard(slot):
		return P19M.simulate(slot, plan, errors)
	return _simulate(slot, plan, slot.applied_level(), errors)


## P18Month.simulate and P16Month.simulate step for step at level.
static func _simulate(slot: Variant, plan: FrozenPlanScript, level: String, errors: Array[String]) -> Dictionary:
	if plan == null:
		errors.append("p18: a P18 slot and a plan are required")
		return {}
	var choices: Dictionary = P18M.split(plan)[0]
	var problems := P18R.forbidden_choice_errors(choices)
	if not problems.is_empty():
		errors.append_array(problems)
		return {}
	if slot.is_finished():
		errors.append("p16: this run has ended")
		return {}
	var town: Variant = slot.town
	if plan.get_run_id() != town.run_id or plan.get_month() != town.month or plan.get_generation() != town.generation:
		errors.append("p16: plan was not made from this baseline")
		return {}
	var parts := P16M.split(plan)
	choices = parts[0]
	var stances: Dictionary = parts[1]
	if choices.is_empty():
		errors.append("policies: the plan has no governing policies")
		return {}
	problems = Policy.plan_errors(slot.policy, slot.eligible, slot.month_index(), stances)
	if not problems.is_empty():
		errors.append_array(problems)
		return {}
	var ids: Array[String] = town.project_ids()
	problems = P15R.validate_choices(choices, ids)
	if not problems.is_empty():
		errors.append_array(problems)
		return {}
	var modifiers := P16M.modifiers_for(slot, stances)
	if modifiers.is_empty():
		errors.append("calendar: month out of range")
		return {}
	var index: int = slot.month_index()
	# Hard: the quotes at the effective pressure (Normal: P16's base quotes).
	return P16Rules.simulate(town.to_opening(), town.fixture_inputs, P15R.plan_from_choices(choices, ids), errors, modifiers,
		PressureRules.quotes(level, index, slot.crises, town.market_momentum),
		PressureRules.plank_quote(level, index, slot.crises, int(town.works["plank_momentum"])), town.geography)


## The exact forecast at the run's level.
static func project(slot: Variant, plan: FrozenPlanScript) -> Variant:
	if not _is_slot(slot):
		var failure: Array[String] = ["p20: a P20 slot is required"]
		return ForecastScript.p16_failure(failure)
	if not _hard(slot):
		return P19M.project(slot, plan)
	var errors: Array[String] = []
	var record := _simulate(slot, plan, slot.applied_level(), errors)
	if record.is_empty():
		return ForecastScript.p16_failure(errors)
	return ForecastScript.from_p16_record(slot.town.month, record, slot.town.fixture_inputs)


static func freeze(slot: Variant, choices: Dictionary) -> FrozenPlanScript:
	return P18M.freeze(slot, choices)


## The political month of record under policy_record without the roll, at
## the slot's level: {month, unrest_extra, legitimacy_extra} (forecasts and
## breakdowns; the Seal computes the same before its roll).
static func politics_of(slot: Variant, record: Dictionary, policy_record: Dictionary) -> Dictionary:
	if not _is_slot(slot) or record.is_empty() or policy_record.is_empty():
		return {}
	return Difficulty.politics_of(slot.applied_level(), PoliticsRules.project_politics(slot.political, record, policy_record))


## An actual Seal: refused while the difficulty is pending; Normal is
## P19Month.resolve, Hard _seal. The outcome adds {difficulty: {level,
## pressure, effective, unrest_extra, legitimacy_extra, score_bp, base_total,
## final_score}} (for the report only).
static func resolve(slot: Variant, plan: FrozenPlanScript) -> Variant:
	var errors: Array[String] = []
	if not _is_slot(slot):
		errors.append("p20: not a P20 slot")
		return _failed(errors)
	if slot.difficulty_pending():
		errors.append("difficulty: choose Normal or Hard before the first Seal")
		return _failed(errors)
	if _hard(slot):
		return _seal(slot, plan, slot.applied_level())
	var step: Variant = P19M.resolve(slot, plan)
	if step.is_ok():
		step.outcome["difficulty"] = _report(slot, step.state, 0, 0)
	return step


static func _report(slot: Variant, state: Variant, unrest_extra: int, legitimacy_extra: int) -> Dictionary:
	var index: int = slot.month_index()
	return {"base_total": state.total, "effective": Difficulty.pressure_at(slot.applied_level(), index), "final_score": state.final_score(),
		"legitimacy_extra": legitimacy_extra, "level": slot.applied_level(), "pressure": CrisisRules.pressure(index),
		"score_bp": Difficulty.score_bp(slot.applied_level()), "unrest_extra": unrest_extra}


## P18Month.resolve with P19Month.resolve's Ambition carry, step for step at
## level (see the header for the marked differences).
static func _seal(slot: Variant, plan: FrozenPlanScript, level: String) -> Variant:
	var errors: Array[String] = []
	if slot.ambition_pending():
		errors.append("ambition: choose an Ambition (or no Ambition) before the first Seal")
		return _failed(errors)
	if not Cards.pending(slot.cards).is_empty():
		errors.append("cards: choose this milestone's card before the Seal")
		return _failed(errors)
	if slot.rng == null or slot.rng.has_overrun() or slot.events == null or slot.events.has_overrun():
		errors.append("random state unavailable")
		return _failed(errors)
	var record := _simulate(slot, plan, level, errors)
	if record.is_empty():
		return _failed(errors)
	if Climate.view(slot.calendar, slot.town.month + 1).is_empty():
		errors.append("calendar: month out of range")
		return _failed(errors)
	var before_dict: Dictionary = slot.to_dict_checked(errors)
	if before_dict.is_empty():
		return _failed(errors)
	var stances: Dictionary = P18M.split(plan)[1]
	var index: int = slot.month_index()
	var state: Variant = slot.duplicate_state()
	state.generation += 1
	state.town = P16M.next_town(slot.town, record, errors)
	if state.town == null:
		return _failed(errors)
	var policy := Policy.transition(slot.policy, slot.eligible, slot.memory, stances, index)
	# Hard: the political month with the Hard extras, then the one roll
	# (Normal: exactly P15Politics.resolve_politics).
	var hardened := Difficulty.politics_of(level, PoliticsRules.project_politics(slot.political, record, policy))
	var politics: Dictionary = hardened["month"]
	politics["roll"] = Politics.draw_roll(state.rng)
	politics["overthrown"] = int(politics["roll"]) < int(politics["risk_bp"])
	state.politics = politics
	if state.rng.has_overrun():
		errors.append("politics: random stream exhausted")
		return _failed(errors)
	state.political = Politics.values_after(state.politics)
	state.policy = stances.duplicate()
	state.eligible = (policy["eligible_after"] as Dictionary).duplicate()
	state.memory = Policy.memory_after(policy)
	state.policy_record = policy
	# Hard: the crisis transition at the effective pressure.
	var turn := PressureRules.transition(level, slot.crises, index, state.town, state.events, P16SlotScript.allows_new_crises_p16(slot.scenario))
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
	# Hard: the row keeps the effective pressure of its month.
	row["pressure"] = Difficulty.pressure_at(level, index)
	if int(row["total"]) > RowRules.TOTAL_MAX:
		errors.append("score: the total is out of bounds")
		return _failed(errors)
	Chronicle.append(state.chronicle, state.folded, row)
	state.total = row["total"]
	state.score = scored["block"]
	state.previous = (slot.objective as Dictionary).duplicate(true)
	state.objective = P16SlotScript.advance_p16_objective(slot.scenario, slot.objective, state.politics, record)
	state.status = state.objective["status"]
	var card_turn := {"offered": [], "peak_after": slot.cards["peak"], "peak_before": slot.cards["peak"], "survived": survived}
	if survived:
		var after := Cards.after_month(slot.cards, slot.serial, slot.region(), int(record["migration"]["total_after"]), state.town.month)
		if after.is_empty():
			errors.append("cards: the milestone offer cannot be drawn")
			return _failed(errors)
		var offered := []
		for t in Cards.thresholds(P18SlotScript.opening_population(), int(after["progression"]["pace"]), Cards.allocated(after)).slice(
				Cards.allocated(slot.cards)):
			offered.append(t)
		card_turn["offered"] = offered
		card_turn["peak_after"] = after["peak"]
		state.cards = after
	var problems: Array[String] = state.validate()
	if not problems.is_empty():
		errors.append_array(problems)
		return _failed(errors)
	var folded_before: int = slot.folded.get("months", 0)
	if int(state.folded.get("months", 0)) > folded_before:
		# Chronicle.append folds at most one row per Seal: the oldest one.
		state.ambition = Ambitions.fold_carry(slot.ambition, slot.chronicle[0], folded_before + 1, slot.cards["history"])
		problems = state.validate()
		if not problems.is_empty():
			errors.append_array(problems)
			return _failed(errors)
	var step: Variant = P18M.Step.new()
	step.ok = true
	step.state = state
	var score_view := scored.duplicate(true)
	score_view.erase("block")
	step.outcome = {"before": before_dict, "cards": card_turn, "choices": plan.get_choices(), "draws_used": 1, "from_month": slot.town.month,
		"generation": state.generation, "record": record, "score": score_view, "to_month": state.town.month}
	step.outcome["ambition"] = {"after": state.ambition_progress(), "before": slot.ambition_progress()}
	step.outcome["difficulty"] = _report(slot, state, int(hardened["unrest_extra"]), int(hardened["legitimacy_extra"]))
	return step


# --- Card commits ----------------------------------------------------------------

static func offer_token(slot: Variant) -> Dictionary:
	return P19M.offer_token(slot) if _is_slot(slot) else {}


static func offer_view(slot: Variant) -> Dictionary:
	return P19M.offer_view(slot) if _is_slot(slot) else {}


static func choose(slot: Variant, token: Dictionary, card_id: String) -> Variant:
	return apply_event(slot, P18M.choose_event(token, card_id))


static func reroll(slot: Variant, token: Dictionary) -> Variant:
	return apply_event(slot, P18M.reroll_event(token))


## One card commit (P19Month.apply_event), refused while the difficulty is
## pending.
static func apply_event(slot: Variant, event: Dictionary) -> Variant:
	var errors: Array[String] = []
	if not _is_slot(slot):
		errors.append("cards: not a P20 slot")
		return _failed(errors)
	if slot.difficulty_pending():
		errors.append("difficulty: choose Normal or Hard before the first milestone card")
		return _failed(errors)
	return P19M.apply_event(slot, event)


# --- Difficulty decision ------------------------------------------------------------

## The token of the pending difficulty ({} once decided, for a run founded
## with Hard locked, or without a slot).
static func difficulty_token(slot: Variant) -> Dictionary:
	if not _is_slot(slot) or not slot.difficulty_pending() or slot.is_finished():
		return {}
	return {"generation": slot.generation}


static func difficulty_event(token: Dictionary, level: String) -> Dictionary:
	return {"action": "choose", "generation": token.get("generation", -1), "level": level}


## The difficulty commit on slot: Step {state, outcome {before,
## difficulty_event, generation}}.
static func select_difficulty(slot: Variant, event: Dictionary) -> Variant:
	var errors: Array[String] = []
	if not _is_slot(slot):
		errors.append("difficulty: not a P20 slot")
		return _failed(errors)
	if typeof(Wire.to_wire(event, Difficulty.event_schema(), "difficulty_event", errors)) == TYPE_NIL:
		return _failed(errors)
	if slot.is_finished():
		errors.append("difficulty: this run has ended")
		return _failed(errors)
	if not slot.hard_open():
		errors.append("difficulty: Hard is locked, so this run is Normal")
		return _failed(errors)
	if not slot.difficulty_pending():
		errors.append("difficulty: this run's difficulty is already decided")
		return _failed(errors)
	if int(event["generation"]) != int(slot.generation):
		errors.append("difficulty: this choice has changed (stale or repeated request)")
		return _failed(errors)
	if slot.sealed_months() != 0 or slot.card_commits() != 0 or slot.ambition_commits() != 0:
		errors.append("difficulty: the difficulty is chosen before the Ambition, the first card and the first Seal")
		return _failed(errors)
	if slot.generation >= 9223372036854775807 or slot.town.generation >= 9223372036854775807:
		errors.append("difficulty: generation counter exhausted")
		return _failed(errors)
	var block := Difficulty.decide(slot.difficulty, event["action"], event["level"], errors)
	if block.is_empty():
		return _failed(errors)
	var before_dict: Dictionary = slot.to_dict_checked(errors)
	if before_dict.is_empty():
		return _failed(errors)
	var state: Variant = slot.duplicate_state()
	state.generation += 1
	state.town = slot.town.duplicate_state()
	state.town.generation = int(slot.town.generation) + 1
	state.difficulty = block
	var problems: Array[String] = state.validate()
	if not problems.is_empty():
		errors.append_array(problems)
		return _failed(errors)
	var step: Variant = P18M.Step.new()
	step.ok = true
	step.state = state
	step.outcome = {"before": before_dict, "difficulty_event": event.duplicate(), "generation": state.generation}
	return step


# --- Ambition decision -------------------------------------------------------------

## The token of the pending Ambition ({} while the difficulty is pending, for
## a run founded with the Ambitions locked, or once decided).
static func ambition_token(slot: Variant) -> Dictionary:
	if not _is_slot(slot) or slot.difficulty_pending() or not slot.ambitions_open():
		return {}
	return P19M.ambition_token(slot)


static func choose_ambition_event(token: Dictionary, family: String, tier: int) -> Dictionary:
	return P19M.choose_ambition_event(token, family, tier)


static func decline_event(token: Dictionary) -> Dictionary:
	return P19M.decline_event(token)


## The Ambition commit (P19Month.select), refused while the difficulty is
## pending and for a run founded with the Ambitions locked.
static func select_ambition(slot: Variant, event: Dictionary) -> Variant:
	var errors: Array[String] = []
	if not _is_slot(slot):
		errors.append("ambition: not a P20 slot")
		return _failed(errors)
	if not slot.ambitions_open():
		errors.append("ambition: the Ambitions are locked for this run")
		return _failed(errors)
	if slot.difficulty_pending():
		errors.append("ambition: choose the difficulty first")
		return _failed(errors)
	return P19M.select(slot, event)


## Before the first Seal no month separates the commits from the fixed
## opening: the slot rebuilt from open_p20 by replaying the difficulty, the
## Ambition and then every reroll and choice of its card history (null when
## slot has a sealed month or a step fails). The codec requires it to
## reproduce such a slot exactly, so neither the opening hand, the tiers nor
## the gate snapshot can be swapped.
static func rebuild_unsealed(slot: Variant) -> Variant:
	if not _is_slot(slot) or slot.sealed_months() != 0:
		return null
	var state: Variant = SlotScript.open_p20(slot.started, slot.serial, slot.talents, slot.cards["progression"], slot.ambition["unlocked"],
		slot.founding_gates())
	if state == null:
		return null
	if slot.difficulty_pending():
		return state
	if slot.hard_open():
		var chosen: Variant = select_difficulty(state, difficulty_event({"generation": state.generation}, slot.difficulty_level()))
		if not chosen.is_ok():
			return null
		state = chosen.state
	if slot.ambition_pending():
		return state
	if slot.ambitions_open():
		var decided: Variant = select_ambition(state, P19M.event_of(slot.ambition, state.generation))
		if not decided.is_ok():
			return null
		state = decided.state
	var events := []
	for e in slot.cards["history"]:
		for h in range(1, (e["hands"] as Array).size()):
			events.append(["reroll", NO_CARD, h - 1, e["index"]])
		events.append(["choose", e["chosen"], (e["hands"] as Array).size() - 1, e["index"]])
	for o in slot.cards["offer"]:
		for h in range(1, (o["hands"] as Array).size()):
			events.append(["reroll", NO_CARD, h - 1, o["index"]])
	for ev in events:
		var step: Variant = apply_event(state, {"action": ev[0], "card": ev[1], "generation": state.generation, "hand": ev[2], "index": ev[3]})
		if not step.is_ok():
			return null
		state = step.state
	return state
