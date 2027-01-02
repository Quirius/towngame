class_name P21Month
extends RefCounted
## The one P21 resolver: the forecast, the Seal, the card commits, the two
## founding decisions and the Church subsidy commit; the save check
## (persistence/p21_generation_codec.gd), the tests and the reference all call
## these functions.
##
## Month. The economy is P20Month's (P20Month.simulate / project / _simulate
## at the run's level, called unchanged): the Church never changes a stock,
## a need, migration, production, housing, the market or the forecast record.
##
## Seal (_seal). P20Month._seal step for step at the run's level (Normal and
## Hard; P20's own Hard copy, which is P19's byte for byte at Normal), with
## three marked differences ("P21:"):
##   the Church month (P21Church.turn) on the political month after the Hard
##     extras and before the one political roll;
##   the subsidy the Church month paid taken from the Lord's treasury after
##     the whole month (next_town), never into debt;
##   the milestone offers drawn by P21Cards (P18's draw when no Church card
##     is eligible).
## Without a Church the Church month returns the political month unchanged
## and pays nothing, so a run that never founds one is P20's in its economy,
## politics, crises, streams, score and Legacy; only an offer drawn at a
## milestone where a Church card is eligible may differ (test_p21_rules).
##
## Card commits. P18Month.apply_event with P21Cards: a P18 card has its P18
## town effect; a Church card changes nothing in the town but its generation
## and applies its Church effect (P21Church.after_card) at once. Both are
## refused while the difficulty or the Ambition is pending.
##
## Subsidy commit. event {action "subsidy", amount, generation}: the slot's
## generation (stale, repeated or late requests refused), a founded Church,
## 0..SUBSIDY_MAX, a change, and a nonzero amount only when the Lord's
## treasury of the open month covers it. It changes nothing but the Church's
## standing subsidy, its commit count and the generation counters.
const SlotScript := preload("res://domain/p21_state.gd")
const P20M := preload("res://domain/p20_month.gd")
const P19M := preload("res://domain/p19_month.gd")
const P18M := preload("res://domain/p18_month.gd")
const P16M := preload("res://domain/p16_month.gd")
const P18SlotScript := preload("res://domain/p18_state.gd")
const P16SlotScript := preload("res://domain/p16_state.gd")
const Church := preload("res://domain/p21_church.gd")
const ChurchCards := preload("res://domain/p21_cards.gd")
const Cards := preload("res://domain/p18_cards.gd")
const Difficulty := preload("res://domain/p20_difficulty.gd")
const PressureRules := preload("res://domain/p20_pressure.gd")
const Ambitions := preload("res://domain/p19_ambitions.gd")
const PoliticsRules := preload("res://domain/p15_politics.gd")
const CrisisRules := preload("res://domain/p12_crises.gd")
const ScoreRules := preload("res://domain/p12_score.gd")
const RowRules := preload("res://domain/p15_score.gd")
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


# --- Month ----------------------------------------------------------------------

static func open_plan(slot: Variant, errors: Array[String]) -> Variant:
	if not _is_slot(slot):
		errors.append("plan: not a P21 slot")
		return null
	return P20M.open_plan(slot, errors)


static func modifiers_for(slot: Variant, stances: Dictionary) -> Dictionary:
	return P20M.modifiers_for(slot, stances) if _is_slot(slot) else {}


static func regional_modifiers_for(slot: Variant, stances: Dictionary) -> Dictionary:
	return P20M.regional_modifiers_for(slot, stances) if _is_slot(slot) else {}


static func quotes_for(slot: Variant) -> Dictionary:
	return P20M.quotes_for(slot) if _is_slot(slot) else {}


static func plank_quote_for(slot: Variant) -> Dictionary:
	return P20M.plank_quote_for(slot) if _is_slot(slot) else {}


static func simulate(slot: Variant, plan: FrozenPlanScript, errors: Array[String]) -> Dictionary:
	if not _is_slot(slot):
		errors.append("p21: a P21 slot is required")
		return {}
	return P20M.simulate(slot, plan, errors)


## The exact forecast (P20's: the Church never changes the month record).
static func project(slot: Variant, plan: FrozenPlanScript) -> Variant:
	if not _is_slot(slot):
		var failure: Array[String] = ["p21: a P21 slot is required"]
		return P18M.ForecastScript.p16_failure(failure)
	return P20M.project(slot, plan)


static func freeze(slot: Variant, choices: Dictionary) -> FrozenPlanScript:
	return P18M.freeze(slot, choices)


## The political month of record under policy_record without the roll, at the
## slot's level and with its Church: {month, unrest_extra, legitimacy_extra,
## church (the Church month's report, {} without a Church)}. The Seal computes
## exactly this before its roll, so the forecast and the Seal agree.
static func politics_of(slot: Variant, record: Dictionary, policy_record: Dictionary) -> Dictionary:
	if not _is_slot(slot) or record.is_empty() or policy_record.is_empty():
		return {}
	var hardened := Difficulty.politics_of(slot.applied_level(), PoliticsRules.project_politics(slot.political, record, policy_record))
	var turn := Church.turn(slot.church, record, policy_record, hardened["month"], int(slot.town.month))
	return {"church": turn["report"], "legitimacy_extra": hardened["legitimacy_extra"], "month": turn["month"],
		"unrest_extra": hardened["unrest_extra"]}


## An actual Seal (refused while the difficulty is pending): _seal at the run's
## level. The outcome adds {difficulty (P20's report), church (the Church
## month's report, {} without a Church)}.
static func resolve(slot: Variant, plan: FrozenPlanScript) -> Variant:
	var errors: Array[String] = []
	if not _is_slot(slot):
		errors.append("p21: not a P21 slot")
		return _failed(errors)
	if slot.difficulty_pending():
		errors.append("difficulty: choose Normal or Hard before the first Seal")
		return _failed(errors)
	return _seal(slot, plan, slot.applied_level())


## P20Month._seal step for step at level (see the header for the marked
## differences).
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
	var record: Dictionary = P20M._simulate(slot, plan, level, errors)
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
	var hardened := Difficulty.politics_of(level, PoliticsRules.project_politics(slot.political, record, policy))
	# P21: the Church month on the political month, before the one roll.
	var turn := Church.turn(slot.church, record, policy, hardened["month"], int(slot.town.month))
	var politics: Dictionary = turn["month"]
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
	state.church = turn["block"]
	var report: Dictionary = turn["report"]
	var turn_crises := PressureRules.transition(level, slot.crises, index, state.town, state.events, P16SlotScript.allows_new_crises_p16(slot.scenario))
	if state.events.has_overrun():
		errors.append("crises: event stream exhausted")
		return _failed(errors)
	state.crises = turn_crises["crises"]
	state.crisis = turn_crises["record"]
	var carry := Legacy.carry_after(record, slot.talents, slot.carry)
	if carry.is_empty():
		errors.append("legacy: the talent bonus is out of range")
		return _failed(errors)
	state.carry_before = (slot.carry as Dictionary).duplicate()
	state.carry = carry
	var survived: bool = not state.politics["overthrown"]
	var scored := ScoreRules.step(slot.score, record, survived)
	var resolved: Dictionary = Climate.view(slot.calendar, slot.town.month)
	var facts := {"base_capacity": slot.town.fixture_inputs["job_capacity"], "crisis": turn_crises["record"], "generation": state.generation,
		"index": index, "policy_record": policy, "politics": state.politics, "survived": survived, "weather": resolved["severity"]}
	var row := RowRules.row(record, facts, scored, slot.total)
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
	# P21: the subsidy the Church month paid leaves the Lord's closing
	# treasury after everything else of the month has read the town (paid
	# only when the closing covers it, so never into debt).
	var paid: int = int(report.get("subsidy", 0))
	if paid > 0:
		if int(state.town.stocks["coin"]) < paid:
			errors.append("church: the subsidy is not covered by the treasury")
			return _failed(errors)
		state.town.stocks["coin"] = int(state.town.stocks["coin"]) - paid
	var card_turn := {"offered": [], "peak_after": slot.cards["peak"], "peak_before": slot.cards["peak"], "survived": survived}
	if survived:
		# P21: the milestone offers of the P21 catalogue.
		var after := ChurchCards.after_month(slot.cards, slot.serial, slot.region(), int(record["migration"]["total_after"]), state.town.month)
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
		state.ambition = Ambitions.fold_carry(slot.ambition, slot.chronicle[0], folded_before + 1, ChurchCards.p18_history(slot.cards["history"]))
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
	step.outcome["difficulty"] = P20M._report(slot, state, int(hardened["unrest_extra"]), int(hardened["legitimacy_extra"]))
	step.outcome["church"] = report.duplicate(true)
	return step


# --- Card commits ----------------------------------------------------------------

static func offer_token(slot: Variant) -> Dictionary:
	return P18M.offer_token(slot) if _is_slot(slot) else {}


## The pending offer (P21Cards.offer_view) with its token; {} when none.
static func offer_view(slot: Variant) -> Dictionary:
	if not _is_slot(slot):
		return {}
	var view := ChurchCards.offer_view(slot.cards, slot.town.fixture_inputs, slot.region())
	if not view.is_empty():
		view["token"] = offer_token(slot)
	return view


static func choose(slot: Variant, token: Dictionary, card_id: String) -> Variant:
	return apply_event(slot, P18M.choose_event(token, card_id))


static func reroll(slot: Variant, token: Dictionary) -> Variant:
	return apply_event(slot, P18M.reroll_event(token))


## The claimed card's town effect (P18Month._town_after for a P18 card; a
## Church card only advances the town generation).
static func _town_after(town: Variant, card_id: String, ledger: Dictionary) -> Variant:
	if not ChurchCards.is_church(card_id):
		return P18M._town_after(town, card_id, ledger)
	var next: Variant = town.duplicate_state()
	next.generation = int(town.generation) + 1
	return next


## One card commit on slot (P18Month.apply_event with the P21 cards):
## Step {state, outcome {before, card_event, entry, generation, offer,
## church (the Church view after a Church card, else {})}}.
static func apply_event(slot: Variant, event: Dictionary) -> Variant:
	var errors: Array[String] = []
	if not _is_slot(slot):
		errors.append("cards: not a P21 slot")
		return _failed(errors)
	if slot.difficulty_pending():
		errors.append("difficulty: choose Normal or Hard before the first milestone card")
		return _failed(errors)
	if slot.ambition_pending():
		errors.append("ambition: choose an Ambition (or no Ambition) before the first milestone card")
		return _failed(errors)
	if typeof(Wire.to_wire(event, P18M.event_schema(), "card_event", errors)) == TYPE_NIL:
		return _failed(errors)
	if not P18M.ACTIONS.has(event["action"]):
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
	var church_view := {}
	if event["action"] == "choose":
		if not ChurchCards.is_card(event["card"]):
			errors.append("cards: unknown card '%s'" % event["card"])
			return _failed(errors)
		var chosen := ChurchCards.choose(slot.cards, slot.serial, slot.region(), event["card"], slot.town.month, errors)
		if chosen.is_empty():
			return _failed(errors)
		state.cards = chosen["block"]
		entry = chosen["entry"]
		state.town = _town_after(slot.town, event["card"], chosen["block"]["ledger"])
		if ChurchCards.is_church(event["card"]):
			var block := Church.after_card(slot.church, event["card"], int(slot.town.month), errors)
			if block.is_empty():
				return _failed(errors)
			state.church = block
			church_view = Church.view(block)
	else:
		if event["card"] != NO_CARD:
			errors.append("cards: a reroll names no card")
			return _failed(errors)
		var rerolled := ChurchCards.reroll(slot.cards, slot.serial, slot.region(), errors)
		if rerolled.is_empty():
			return _failed(errors)
		state.cards = rerolled
		state.town = slot.town.duplicate_state()
		state.town.generation = int(slot.town.generation) + 1
	var problems: Array[String] = state.validate()
	if not problems.is_empty():
		errors.append_array(problems)
		return _failed(errors)
	var step: Variant = P18M.Step.new()
	step.ok = true
	step.state = state
	step.outcome = {"before": before_dict, "card_event": event.duplicate(), "church": church_view, "entry": entry, "generation": state.generation,
		"offer": Cards.pending(state.cards)}
	return step


# --- Church subsidy ----------------------------------------------------------------

## The token of a subsidy change ({} without a founded Church, once the run
## ended, or while a founding decision is pending).
static func church_token(slot: Variant) -> Dictionary:
	if not _is_slot(slot) or slot.is_finished() or not slot.church_founded() or slot.difficulty_pending() or slot.ambition_pending():
		return {}
	return {"generation": slot.generation}


static func subsidy_event(token: Dictionary, amount: int) -> Dictionary:
	return {"action": "subsidy", "amount": amount, "generation": token.get("generation", -1)}


## Why the subsidy cannot be set to amount on slot now ("" when it can).
static func subsidy_blocker(slot: Variant, amount: int) -> String:
	if not _is_slot(slot):
		return "Not a P21 slot."
	if slot.is_finished():
		return "This run has ended."
	return Church.subsidy_blocker(slot.church, amount, int(slot.town.stocks["coin"]))


## The subsidy commit on slot: Step {state, outcome {before, church_event,
## generation, church (the Church view after it)}}.
static func set_subsidy(slot: Variant, event: Dictionary) -> Variant:
	var errors: Array[String] = []
	if not _is_slot(slot):
		errors.append("church: not a P21 slot")
		return _failed(errors)
	if typeof(Wire.to_wire(event, Church.event_schema(), "church_event", errors)) == TYPE_NIL:
		return _failed(errors)
	if not Church.ACTIONS.has(event["action"]):
		errors.append("church: unknown action '%s'" % event["action"])
		return _failed(errors)
	if slot.is_finished():
		errors.append("church: this run has ended")
		return _failed(errors)
	if slot.difficulty_pending() or slot.ambition_pending():
		errors.append("church: decide the run's founding first")
		return _failed(errors)
	if int(event["generation"]) != int(slot.generation):
		errors.append("church: this change has changed (stale or repeated request)")
		return _failed(errors)
	if slot.generation >= 9223372036854775807 or slot.town.generation >= 9223372036854775807:
		errors.append("church: generation counter exhausted")
		return _failed(errors)
	var block := Church.set_subsidy(slot.church, int(event["amount"]), int(slot.town.stocks["coin"]), errors)
	if block.is_empty():
		return _failed(errors)
	var before_dict: Dictionary = slot.to_dict_checked(errors)
	if before_dict.is_empty():
		return _failed(errors)
	var state: Variant = slot.duplicate_state()
	state.generation += 1
	state.town = slot.town.duplicate_state()
	state.town.generation = int(slot.town.generation) + 1
	state.church = block
	var problems: Array[String] = state.validate()
	if not problems.is_empty():
		errors.append_array(problems)
		return _failed(errors)
	var step: Variant = P18M.Step.new()
	step.ok = true
	step.state = state
	step.outcome = {"before": before_dict, "church": Church.view(block), "church_event": event.duplicate(), "generation": state.generation}
	return step


# --- Founding decisions ---------------------------------------------------------------

## P20's difficulty decision (it changes nothing but the difficulty block and
## the generations; the P21 slot validates itself).
static func difficulty_token(slot: Variant) -> Dictionary:
	return P20M.difficulty_token(slot) if _is_slot(slot) else {}


static func difficulty_event(token: Dictionary, level: String) -> Dictionary:
	return P20M.difficulty_event(token, level)


static func select_difficulty(slot: Variant, event: Dictionary) -> Variant:
	if not _is_slot(slot):
		var errors: Array[String] = ["difficulty: not a P21 slot"]
		return _failed(errors)
	return P20M.select_difficulty(slot, event)


static func ambition_token(slot: Variant) -> Dictionary:
	return P20M.ambition_token(slot) if _is_slot(slot) else {}


static func choose_ambition_event(token: Dictionary, family: String, tier: int) -> Dictionary:
	return P19M.choose_ambition_event(token, family, tier)


static func decline_event(token: Dictionary) -> Dictionary:
	return P19M.decline_event(token)


static func select_ambition(slot: Variant, event: Dictionary) -> Variant:
	if not _is_slot(slot):
		var errors: Array[String] = ["ambition: not a P21 slot"]
		return _failed(errors)
	return P20M.select_ambition(slot, event)


## Before the first Seal no month separates the commits from the fixed
## opening: the slot rebuilt from open_p21 by replaying the difficulty, the
## Ambition and every reroll and choice of its card history (null when slot
## has a sealed month, holds a Church, or a step fails; a Church needs a
## milestone of 80, which no unsealed run reaches).
static func rebuild_unsealed(slot: Variant) -> Variant:
	if not _is_slot(slot) or slot.sealed_months() != 0 or slot.church_founded() or slot.church_commits() != 0:
		return null
	var state: Variant = SlotScript.open_p21(slot.started, slot.serial, slot.talents, slot.cards["progression"], slot.ambition["unlocked"],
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
