class_name P19Month
extends RefCounted
## The one P19 resolver: the forecast, the Seal, the card commits and the
## Ambition decision; the save check (persistence/p19_generation_codec.gd),
## the tests and the reference all call these functions.
##
## Month and cards. Exactly P18Month (P16 economy, P18 card offers, tokens and
## replay) on a P19 slot: nothing of the Ambition enters the simulation, the
## score, the political roll, the crises or any random stream. Two gates
## only: the Seal and every card commit are refused while the Ambition is
## pending. After a Seal that folds the oldest Chronicle row (more than 240
## months) the row's effect moves into ambition.carry, so progress stays a
## function of the history.
##
## Decision. One commit of its own, before the first Seal and before any card
## commit, on the slot of the founding generation:
##   event {action: choose|decline, family (decline: "none"), tier (decline:
##          0), generation} must name the slot's generation, so a stale,
##          repeated or late request is refused;
##   choose needs a family and a tier unlocked in the founding snapshot.
## The decision is irrevocable: it changes nothing but the ambition block and
## the generation counters (slot and town). No card is drawn, no random stream
## advanced; the opening hand, the region and the forecast stay exactly the
## founding ones.
const SlotScript := preload("res://domain/p19_state.gd")
const P18M := preload("res://domain/p18_month.gd")
const Ambitions := preload("res://domain/p19_ambitions.gd")
const Cards := preload("res://domain/p18_cards.gd")
const Wire := preload("res://domain/p4_wire.gd")
const FrozenPlanScript := preload("res://domain/frozen_plan.gd")

const NO_CARD := "none"


static func _is_slot(slot: Variant) -> bool:
	return slot != null and slot is SlotScript


static func _failed(errors: Array[String]) -> Variant:
	return P18M._failed(errors)


# --- Month ----------------------------------------------------------------------

static func open_plan(slot: Variant, errors: Array[String]) -> Variant:
	if not _is_slot(slot):
		errors.append("plan: not a P19 slot")
		return null
	return P18M.open_plan(slot, errors)


static func modifiers_for(slot: Variant, stances: Dictionary) -> Dictionary:
	return P18M.modifiers_for(slot, stances) if _is_slot(slot) else {}


static func simulate(slot: Variant, plan: FrozenPlanScript, errors: Array[String]) -> Dictionary:
	if not _is_slot(slot):
		errors.append("p19: a P19 slot is required")
		return {}
	return P18M.simulate(slot, plan, errors)


## The exact forecast (P18's; the Ambition never changes a month).
static func project(slot: Variant, plan: FrozenPlanScript) -> Variant:
	if not _is_slot(slot):
		var errors: Array[String] = ["p19: a P19 slot is required"]
		return P18M.ForecastScript.p16_failure(errors)
	return P18M.project(slot, plan)


static func freeze(slot: Variant, choices: Dictionary) -> FrozenPlanScript:
	return P18M.freeze(slot, choices)


## An actual Seal: P18Month.resolve, refused while the Ambition is pending;
## the outcome adds {ambition: {before, after}} (the derived progress, for
## the report only).
static func resolve(slot: Variant, plan: FrozenPlanScript) -> Variant:
	var errors: Array[String] = []
	if not _is_slot(slot):
		errors.append("p19: not a P19 slot")
		return _failed(errors)
	if slot.ambition_pending():
		errors.append("ambition: choose an Ambition (or no Ambition) before the first Seal")
		return _failed(errors)
	var step: Variant = P18M.resolve(slot, plan)
	if not step.is_ok():
		return step
	var state: Variant = step.state
	var folded_before: int = slot.folded.get("months", 0)
	if int(state.folded.get("months", 0)) > folded_before:
		# Chronicle.append folds at most one row per Seal: the oldest one.
		state.ambition = Ambitions.fold_carry(slot.ambition, slot.chronicle[0], folded_before + 1, slot.cards["history"])
		var problems: Array[String] = state.validate()
		if not problems.is_empty():
			errors.append_array(problems)
			return _failed(errors)
	step.outcome["ambition"] = {"after": state.ambition_progress(), "before": slot.ambition_progress()}
	return step


# --- Card commits ----------------------------------------------------------------

static func offer_token(slot: Variant) -> Dictionary:
	return P18M.offer_token(slot) if _is_slot(slot) else {}


static func offer_view(slot: Variant) -> Dictionary:
	return P18M.offer_view(slot) if _is_slot(slot) else {}


static func choose(slot: Variant, token: Dictionary, card_id: String) -> Variant:
	return apply_event(slot, P18M.choose_event(token, card_id))


static func reroll(slot: Variant, token: Dictionary) -> Variant:
	return apply_event(slot, P18M.reroll_event(token))


## One card commit (P18Month.apply_event), refused while the Ambition is
## pending: the Ambition comes before the first milestone card.
static func apply_event(slot: Variant, event: Dictionary) -> Variant:
	var errors: Array[String] = []
	if not _is_slot(slot):
		errors.append("cards: not a P19 slot")
		return _failed(errors)
	if slot.ambition_pending():
		errors.append("ambition: choose an Ambition (or no Ambition) before the first milestone card")
		return _failed(errors)
	return P18M.apply_event(slot, event)


# --- Ambition decision -------------------------------------------------------------

## The token of the pending decision ({} once decided or without a slot).
static func ambition_token(slot: Variant) -> Dictionary:
	if not _is_slot(slot) or not slot.ambition_pending() or slot.is_finished():
		return {}
	return {"generation": slot.generation}


static func choose_ambition_event(token: Dictionary, family: String, tier: int) -> Dictionary:
	return {"action": "choose", "family": family, "generation": token.get("generation", -1), "tier": tier}


static func decline_event(token: Dictionary) -> Dictionary:
	return {"action": "decline", "family": Ambitions.NONE, "generation": token.get("generation", -1), "tier": 0}


## The decision commit on slot: Step {state, outcome {before, ambition_event,
## generation}}.
static func select(slot: Variant, event: Dictionary) -> Variant:
	var errors: Array[String] = []
	if not _is_slot(slot):
		errors.append("ambition: not a P19 slot")
		return _failed(errors)
	if typeof(Wire.to_wire(event, Ambitions.event_schema(), "ambition_event", errors)) == TYPE_NIL:
		return _failed(errors)
	if not Ambitions.ACTIONS.has(event["action"]):
		errors.append("ambition: unknown action '%s'" % event["action"])
		return _failed(errors)
	if slot.is_finished():
		errors.append("ambition: this run has ended")
		return _failed(errors)
	if not slot.ambition_pending():
		errors.append("ambition: this run's Ambition is already decided")
		return _failed(errors)
	if int(event["generation"]) != int(slot.generation):
		errors.append("ambition: this choice has changed (stale or repeated request)")
		return _failed(errors)
	if slot.sealed_months() != 0 or slot.card_commits() != 0:
		errors.append("ambition: the Ambition is chosen before the first card and the first Seal")
		return _failed(errors)
	if slot.generation >= 9223372036854775807 or slot.town.generation >= 9223372036854775807:
		errors.append("ambition: generation counter exhausted")
		return _failed(errors)
	var block := Ambitions.decide(slot.ambition, event["action"], event["family"], int(event["tier"]), errors)
	if block.is_empty():
		return _failed(errors)
	var before_dict: Dictionary = slot.to_dict_checked(errors)
	if before_dict.is_empty():
		return _failed(errors)
	var state: Variant = slot.duplicate_state()
	state.generation += 1
	state.town = slot.town.duplicate_state()
	state.town.generation = int(slot.town.generation) + 1
	state.ambition = block
	var problems: Array[String] = state.validate()
	if not problems.is_empty():
		errors.append_array(problems)
		return _failed(errors)
	var step: Variant = P18M.Step.new()
	step.ok = true
	step.state = state
	step.outcome = {"ambition_event": event.duplicate(), "before": before_dict, "generation": state.generation}
	return step


## The decision event that produced block (for the unsealed rebuild).
static func event_of(block: Dictionary, generation: int) -> Dictionary:
	if Ambitions.is_chosen(block):
		return {"action": "choose", "family": block["family"], "generation": generation, "tier": block["tier"]}
	return {"action": "decline", "family": Ambitions.NONE, "generation": generation, "tier": 0}


## Before the first Seal no month separates the commits from the fixed
## opening: the slot rebuilt from open_p19 by replaying the decision and then
## every reroll and choice of its card history (null when slot has a sealed
## month or a step fails). The codec requires it to reproduce such a slot
## exactly, so neither the opening hand nor the unlock snapshot can be
## swapped.
static func rebuild_unsealed(slot: Variant) -> Variant:
	if not _is_slot(slot) or slot.sealed_months() != 0:
		return null
	var state: Variant = SlotScript.open_p19(slot.started, slot.serial, slot.talents, slot.cards["progression"], slot.ambition["unlocked"])
	if state == null:
		return null
	if slot.ambition_pending():
		return state
	var decided: Variant = select(state, event_of(slot.ambition, state.generation))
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
