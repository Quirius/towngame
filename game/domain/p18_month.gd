class_name P18Month
extends RefCounted
## The one P18 resolver: the forecast, the Seal, the card commits (choose,
## reroll), the save check (persistence/p18_generation_codec.gd), the tests
## and the reference all call these functions.
##
## Month. Exactly P16Month's simulation (P16Rules.simulate with the town's
## region and the town's inputs, which carry the claimed technologies) after
## P18Rules.forbidden_choice_errors: no construction, research or scholar
## command. The Seal is P16Month.resolve's order step for step, and is
## refused while a milestone card is waiting. After a survived Seal the card
## block records the new peak, queues every newly reached milestone in order
## and draws the first one at once (the draw is part of the Seal's
## generation, saved before it is shown); an overthrown month rewards nothing.
## The month's quotes, crises, climate, politics and both monthly random
## streams are P16's unchanged: the cards draw from their own stream only.
##
## Card commits. A choice or a reroll is its own generation, applied to the
## slot of the open month (never to the sealed record or an earlier report):
##   event {action: choose|reroll, card (reroll: "none"), generation, index,
##          hand} must name the slot's generation and its pending offer's
##   index and current hand (a token), so a stale or repeated request is
##   refused. choose claims the card (building counter and founded +1, homes
##   +2, the technology's inputs, rerolls or odds), records it in the history
##   and draws the next queued milestone, if any, in the same generation.
##   reroll spends one reroll and draws a whole new hand.
## Neither changes a stock, a price, a record or a monthly stream.
const SlotScript := preload("res://domain/p18_state.gd")
const Rules := preload("res://domain/p18_rules.gd")
const Cards := preload("res://domain/p18_cards.gd")
const P16M := preload("res://domain/p16_month.gd")
const P16SlotScript := preload("res://domain/p16_state.gd")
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

const ACTIONS: Array[String] = ["choose", "reroll"]
const NO_CARD := "none"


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


static func _is_slot(slot: Variant) -> bool:
	return slot != null and slot is SlotScript


# --- Month ----------------------------------------------------------------------

## The P15 plan over the P18 town (its commission and research choices must
## stay at their baseline; Stage B hides them).
static func open_plan(slot: Variant, errors: Array[String]) -> Variant:
	if not _is_slot(slot):
		errors.append("plan: not a P18 slot")
		return null
	return P16M.open_plan(slot, errors)


static func split(plan: FrozenPlanScript) -> Array:
	return P16M.split(plan)


static func modifiers_for(slot: Variant, stances: Dictionary) -> Dictionary:
	return P16M.modifiers_for(slot, stances) if _is_slot(slot) else {}


static func regional_modifiers_for(slot: Variant, stances: Dictionary) -> Dictionary:
	return P16M.regional_modifiers_for(slot, stances) if _is_slot(slot) else {}


static func quotes_for(slot: Variant) -> Dictionary:
	return P16M.quotes_for(slot) if _is_slot(slot) else {}


static func plank_quote_for(slot: Variant) -> Dictionary:
	return P16M.plank_quote_for(slot) if _is_slot(slot) else {}


## The exact month record of plan on slot (pure: nothing changes); {} with
## errors.
static func simulate(slot: Variant, plan: FrozenPlanScript, errors: Array[String]) -> Dictionary:
	if not _is_slot(slot) or plan == null:
		errors.append("p18: a P18 slot and a plan are required")
		return {}
	var choices: Dictionary = split(plan)[0]
	var problems := Rules.forbidden_choice_errors(choices)
	if not problems.is_empty():
		errors.append_array(problems)
		return {}
	return P16M.simulate(slot, plan, errors)


static func project(slot: Variant, plan: FrozenPlanScript) -> ForecastScript:
	var errors: Array[String] = []
	var record := simulate(slot, plan, errors)
	if record.is_empty():
		return ForecastScript.p16_failure(errors)
	return ForecastScript.from_p16_record(slot.town.month, record, slot.town.fixture_inputs)


static func project_politics(slot: Variant, record: Dictionary, stances: Dictionary) -> Dictionary:
	return P16M.project_politics(slot, record, stances) if _is_slot(slot) else {}


## An actual Seal of plan on slot: Step {state, outcome}. Refused while a
## milestone card is waiting.
static func resolve(slot: Variant, plan: FrozenPlanScript) -> Step:
	var errors: Array[String] = []
	if not _is_slot(slot):
		errors.append("p18: not a P18 slot")
		return _failed(errors)
	if not Cards.pending(slot.cards).is_empty():
		errors.append("cards: choose this milestone's card before the Seal")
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
	state.town = P16M.next_town(slot.town, record, errors)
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
	var turn := CrisisRules.transition(slot.crises, index, state.town, state.events, P16SlotScript.allows_new_crises_p16(slot.scenario))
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
	state.objective = P16SlotScript.advance_p16_objective(slot.scenario, slot.objective, state.politics, record)
	state.status = state.objective["status"]
	var card_turn := {"offered": [], "peak_after": slot.cards["peak"], "peak_before": slot.cards["peak"], "survived": survived}
	if survived:
		var after := Cards.after_month(slot.cards, slot.serial, slot.region(), int(record["migration"]["total_after"]), state.town.month)
		if after.is_empty():
			errors.append("cards: the milestone offer cannot be drawn")
			return _failed(errors)
		var offered := []
		for t in Cards.thresholds(SlotScript.opening_population(), int(after["progression"]["pace"]), Cards.allocated(after)).slice(
				Cards.allocated(slot.cards)):
			offered.append(t)
		card_turn["offered"] = offered
		card_turn["peak_after"] = after["peak"]
		state.cards = after
	var problems: Array[String] = state.validate()
	if not problems.is_empty():
		errors.append_array(problems)
		return _failed(errors)
	var step := Step.new()
	step.ok = true
	step.state = state
	var score_view := scored.duplicate(true)
	score_view.erase("block")
	step.outcome = {"before": before_dict, "cards": card_turn, "choices": plan.get_choices(), "draws_used": 1, "from_month": slot.town.month,
		"generation": state.generation, "record": record, "score": score_view, "to_month": state.town.month}
	return step


static func freeze(slot: Variant, choices: Dictionary) -> FrozenPlanScript:
	return FrozenPlanScript.create(slot.town.run_id, slot.town.month, slot.town.generation, choices)


# --- Card commits ----------------------------------------------------------------

static func event_schema() -> Dictionary:
	return {"action": "id", "card": "id", "generation": "nat", "hand": "nat", "index": "nat"}


## The token of the pending offer ({} when none): what a choose or reroll
## request must name.
static func offer_token(slot: Variant) -> Dictionary:
	if not _is_slot(slot):
		return {}
	var offer := Cards.pending(slot.cards)
	if offer.is_empty():
		return {}
	return {"generation": slot.generation, "hand": (offer["hands"] as Array).size() - 1, "index": offer["index"]}


static func choose_event(token: Dictionary, card_id: String) -> Dictionary:
	return {"action": "choose", "card": card_id, "generation": token.get("generation", -1), "hand": token.get("hand", -1),
		"index": token.get("index", -1)}


static func reroll_event(token: Dictionary) -> Dictionary:
	return {"action": "reroll", "card": NO_CARD, "generation": token.get("generation", -1), "hand": token.get("hand", -1),
		"index": token.get("index", -1)}


## The view of the pending offer for the interface ({} when none): card
## faces, tier odds, rerolls, the queue and the token.
static func offer_view(slot: Variant) -> Dictionary:
	if not _is_slot(slot):
		return {}
	var view := Cards.offer_view(slot.cards, slot.town.fixture_inputs, slot.region())
	if not view.is_empty():
		view["token"] = offer_token(slot)
	return view


static func choose(slot: Variant, token: Dictionary, card_id: String) -> Step:
	return apply_event(slot, choose_event(token, card_id))


static func reroll(slot: Variant, token: Dictionary) -> Step:
	return apply_event(slot, reroll_event(token))


## The claimed card on a copy of town (building counter and its founding,
## homes or the technologies' inputs) with the town generation advanced.
static func _town_after(town: Variant, card_id: String, ledger: Dictionary) -> Variant:
	var next: Variant = town.duplicate_state()
	var c := Cards.card(card_id)
	match c["type"]:
		"building", "upgrade":
			var kind: String = c["kind"]
			next.buildings[kind] = int(next.buildings[kind]) + 1
			next.works["founded"][kind] = int(next.works["founded"][kind]) + 1
		"homes":
			next.housing_units = int(next.housing_units) + Cards.HOMES_PER_COTTAGE
		"technology":
			next.fixture_inputs = Rules.inputs_for(ledger["technologies"])
	next.generation = int(town.generation) + 1
	return next


## One card commit on slot: Step {state, outcome {before, card_event,
## generation, entry (choose), offer (the pending offer after it, or {})}}.
static func apply_event(slot: Variant, event: Dictionary) -> Step:
	var errors: Array[String] = []
	if not _is_slot(slot):
		errors.append("cards: not a P18 slot")
		return _failed(errors)
	if typeof(Wire.to_wire(event, event_schema(), "card_event", errors)) == TYPE_NIL:
		return _failed(errors)
	if not ACTIONS.has(event["action"]):
		errors.append("cards: unknown action '%s'" % event["action"])
		return _failed(errors)
	if slot.is_finished():
		errors.append("cards: this run has ended")
		return _failed(errors)
	var offer := Cards.pending(slot.cards)
	if offer.is_empty():
		errors.append("cards: no milestone card is waiting")
		return _failed(errors)
	if int(event["generation"]) != int(slot.generation) or int(event["index"]) != int(offer["index"]) \
			or int(event["hand"]) != (offer["hands"] as Array).size() - 1:
		errors.append("cards: this offer has changed (stale or repeated request)")
		return _failed(errors)
	if slot.generation >= 9223372036854775807 or slot.town.generation >= 9223372036854775807:
		errors.append("cards: generation counter exhausted")
		return _failed(errors)
	var before_dict: Dictionary = slot.to_dict_checked(errors)
	if before_dict.is_empty():
		return _failed(errors)
	var state: Variant = slot.duplicate_state()
	state.generation += 1
	var entry := {}
	if event["action"] == "choose":
		if not Cards.is_card(event["card"]):
			errors.append("cards: unknown card '%s'" % event["card"])
			return _failed(errors)
		var chosen := Cards.choose(slot.cards, slot.serial, slot.region(), event["card"], slot.town.month, errors)
		if chosen.is_empty():
			return _failed(errors)
		state.cards = chosen["block"]
		entry = chosen["entry"]
		state.town = _town_after(slot.town, event["card"], chosen["block"]["ledger"])
	else:
		if event["card"] != NO_CARD:
			errors.append("cards: a reroll names no card")
			return _failed(errors)
		var block := Cards.reroll(slot.cards, slot.serial, slot.region(), errors)
		if block.is_empty():
			return _failed(errors)
		state.cards = block
		state.town = slot.town.duplicate_state()
		state.town.generation = int(slot.town.generation) + 1
	var problems: Array[String] = state.validate()
	if not problems.is_empty():
		errors.append_array(problems)
		return _failed(errors)
	var step := Step.new()
	step.ok = true
	step.state = state
	step.outcome = {"before": before_dict, "card_event": event.duplicate(), "entry": entry, "generation": state.generation,
		"offer": Cards.pending(state.cards)}
	return step


## Before the first Seal no month separates the card commits from the fixed
## opening: the slot rebuilt from open_p18 by replaying every reroll and
## choice its card history records (null when slot has a sealed month or a
## step fails). The codec requires it to reproduce such a slot exactly.
static func rebuild_unsealed(slot: Variant) -> Variant:
	if not _is_slot(slot) or slot.sealed_months() != 0:
		return null
	var state: Variant = SlotScript.open_p18(slot.started, slot.serial, slot.talents, slot.cards["progression"])
	if state == null:
		return null
	var events := []
	for e in slot.cards["history"]:
		for h in range(1, (e["hands"] as Array).size()):
			events.append(["reroll", NO_CARD, h - 1, e["index"]])
		events.append(["choose", e["chosen"], (e["hands"] as Array).size() - 1, e["index"]])
	for o in slot.cards["offer"]:
		for h in range(1, (o["hands"] as Array).size()):
			events.append(["reroll", NO_CARD, h - 1, o["index"]])
	for ev in events:
		var step := apply_event(state, {"action": ev[0], "card": ev[1], "generation": state.generation, "hand": ev[2], "index": ev[3]})
		if not step.is_ok():
			return null
		state = step.state
	return state
