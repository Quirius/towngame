extends SceneTree
## P18 month and card commits over the real P16 economy (domain/p18_rules.gd,
## p18_town.gd, p18_state.gd, p18_month.gd): the technology inputs, the fresh
## opening (P16 opening, region, opening hand), the P16 month parity of an
## unchanged town, the refused construction and research commands, the Seal
## refused while a card waits, choose and reroll with their tokens (stale and
## repeated requests refused, no stock, record or monthly stream touched, a
## plan frozen before a claim stale), each card type's town effect, a pure
## forecast, and a 36-month run whose milestone offers follow the survived
## closings exactly. No storage.
const Slot := preload("res://domain/p18_state.gd")
const Month := preload("res://domain/p18_month.gd")
const Rules := preload("res://domain/p18_rules.gd")
const Cards := preload("res://domain/p18_cards.gd")
const Prog := preload("res://domain/p18_progression.gd")
const P16Slot := preload("res://domain/p16_state.gd")
const P16Month := preload("res://domain/p16_month.gd")
const P15R := preload("res://domain/p15_rules.gd")
const P15TownScript := preload("res://domain/p15_town.gd")
const Geo := preload("res://domain/p16_geography.gd")
const Legacy := preload("res://domain/p11_legacy.gd")

const PREFERRED := ["cottages", "market", "granary", "farm"]

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_test_inputs()
	_test_opening()
	_test_parity()
	_test_forbidden_commands()
	_test_commits()
	_test_card_effects()
	_test_run()
	_test_overthrow()
	print("test_p18_rules: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + label)


func _eq(actual: Variant, expected: Variant, label: String) -> void:
	_check(JSON.stringify(actual, "", true) == JSON.stringify(expected, "", true), "%s (expected %s, got %s)" % [label, expected, actual])


func _open(serial: int = 1, progression: Dictionary = {}) -> Variant:
	return Slot.open_p18(0, serial, Legacy.empty_ranks(), progression if not progression.is_empty() else Prog.empty_ranks())


func _plan(slot: Variant) -> Variant:
	var errors: Array[String] = []
	var plan: Variant = Month.open_plan(slot, errors)
	return plan.freeze() if plan != null else null


## slot after choosing card_id (or the preferred card of the hand).
func _choose(slot: Variant, card_id: String = "") -> Variant:
	var view := Month.offer_view(slot)
	if view.is_empty():
		return slot
	var pick := card_id
	if pick.is_empty():
		var ids := []
		for face in view["cards"]:
			ids.append(face["id"])
		pick = ids[0]
		for id in PREFERRED:
			if ids.has(id):
				pick = id
				break
	var step: Variant = Month.choose(slot, view["token"], pick)
	_check(step.is_ok(), "choose %s: %s" % [pick, step.get_errors()])
	return step.get_state() if step.is_ok() else slot


func _test_inputs() -> void:
	_eq(Rules.inputs_for([]), P15TownScript.p15_inputs(), "no technology: the P15/P16 inputs (no P18 balance delta yet)")
	var base := Rules.inputs_for([])
	for id in Cards.technology_ids():
		var inputs := Rules.inputs_for([id])
		_check(P15R.validate_inputs(inputs).is_empty(), id + ": valid inputs")
		_check(not Cards.same(inputs, base), id + ": changes the inputs")
		var expected := base.duplicate(true)
		for effect in Cards.TECH_EFFECTS[id]:
			_check(Rules.apply_effect(expected, effect), id + ": its path exists")
		_check(Cards.same(inputs, expected), id + ": changes exactly all its declared values")
	var all := Rules.inputs_for(Cards.technology_ids())
	_check(P15R.validate_inputs(all).is_empty(), "every technology together: valid inputs")
	_eq(all["housing_unit_cost"], {"coin": 0, "food": 0, "stone": 1, "wood": 3}, "cheaper homes")
	_eq(Rules.inputs_for(["felling_saws", "coppice_rights"])["project_kinds"]["logging_camp"]["capacity_bonus"], 10, "Felling saws and Coppice rights stack unchanged")
	_eq(all["project_kinds"]["logging_camp"]["capacity_bonus"], 17, "all logging camp bonuses stack exactly")
	_check(not Rules.apply_effect(base.duplicate(true), ["housing_unit_cost", "coin", -1]), "no negative input")
	_check(not Rules.apply_effect(base.duplicate(true), ["no_such_key", 1]), "no unknown input")


func _test_opening() -> void:
	var slot: Variant = _open(1)
	_check(slot != null and slot.validate().is_empty(), "the P18 opening is valid: %s" % [slot.validate() if slot != null else []])
	var p16: Variant = P16Slot.open_p16("normal", 0, 1, Legacy.empty_ranks())
	_eq(slot.region(), Geo.region_for_run(1), "the run's fixed P16 region")
	for field in ["stocks", "population", "buildings", "assignments", "fixture_inputs", "housing_units", "geography", "works", "research"]:
		_eq(slot.town.get(field), p16.town.get(field), "the P16 opening %s" % field)
	_eq([slot.calendar, slot.political, slot.policy], [p16.calendar, p16.political, p16.policy], "the P16 calendar, politics and policy")
	var offer: Dictionary = slot.pending_offer()
	_eq([offer["index"], offer["threshold"], offer["month"]], [0, Slot.opening_population(), 1], "the opening offer before the first month")
	_eq(Slot.opening_population(), 40, "T_0 is the opening population")
	_eq(_open(1).to_text(), slot.to_text(), "the same run opens the same hand")
	_check(_open(2).pending_offer()["hands"] != offer["hands"] or _open(3).pending_offer()["hands"] != offer["hands"],
		"other runs draw other hands")
	var prog: Variant = _open(1, {"fortune": 0, "pace": 2, "rerolls": 3})
	_eq([prog.cards["ledger"]["rerolls"], prog.cards["next_threshold"]], [4, 48], "the Progression snapshot (rerolls, pace)")
	_check(Slot.open_p18(0, 0, Legacy.empty_ranks(), Prog.empty_ranks()) == null, "no run 0")
	var food := Slot.open_p18(0, 1, {"food": 0, "preparedness": 2, "stone": 0, "wood": 0}, Prog.empty_ranks())
	_eq(food.town.stocks["food"], int(slot.town.stocks["food"]) + 2 * Legacy.FOOD_PER_RANK, "Preparedness still adds opening Food")
	var step: Variant = Month.resolve(slot, _plan(slot))
	_check(not step.is_ok() and str(step.get_errors()).contains("cards"), "the Seal is refused while a card waits")


func _test_parity() -> void:
	for serial in [1, 2, 3, 4, 5, 6]:
		var slot: Variant = _open(serial)
		var p16: Variant = P16Slot.open_p16("normal", 0, serial, Legacy.empty_ranks())
		var errors: Array[String] = []
		var a := Month.simulate(slot, _plan(slot), errors)
		var b := P16Month.simulate(p16, P16Month.open_plan(p16, errors).freeze(), errors)
		_check(not a.is_empty() and not b.is_empty(), "run %d: both months simulate: %s" % [serial, errors])
		for key in ["ledger", "needs", "migration", "housing", "market", "workforce", "geography", "treasury", "works", "storage"]:
			_eq(a.get(key), b.get(key), "run %d: the unchanged town's month is P16's (%s)" % [serial, key])
		_eq(a["action_points"]["spent"], 0, "run %d: no action point is spent" % serial)


func _test_forbidden_commands() -> void:
	var slot: Variant = _choose(_open(1))
	var base: Dictionary = _plan(slot).get_choices()
	var cases := {
		P15R.COMMISSION_PREFIX + "kind": "farm", P15R.COMMISSION_PREFIX + "workers": 2, P15R.RESEARCH_COMMISSION_ID: "irrigation",
		P15R.RESEARCH_FOCUS_ID: "granaries", P15R.SCHOLARS_ID: 1, P15R.COMMISSION_PREFIX + "reserve": true,
	}
	for id in cases:
		var choices := base.duplicate(true)
		choices[id] = cases[id]
		var errors: Array[String] = []
		var record := Month.simulate(slot, Month.freeze(slot, choices), errors)
		_check(record.is_empty() and str(errors).contains("P18"), "%s is not a P18 command" % id)
	var errors: Array[String] = []
	_check(not Month.simulate(slot, Month.freeze(slot, base), errors).is_empty(), "the baseline plan simulates: %s" % [errors])


func _test_commits() -> void:
	var slot: Variant = _open(1)
	var text: String = slot.to_text()
	var token := Month.offer_token(slot)
	_eq(token, {"generation": 0, "hand": 0, "index": 0}, "the opening token")
	var plan_before: Variant = _plan(slot)
	var rng_before: Dictionary = slot.rng.to_dict()
	var events_before: Dictionary = slot.events.to_dict()
	# Reroll.
	var rolled: Variant = Month.reroll(slot, token)
	_check(rolled.is_ok(), "the opening offer can be rerolled once: %s" % [rolled.get_errors()])
	_eq(slot.to_text(), text, "a commit never changes its input slot")
	var r: Variant = rolled.get_state()
	_eq([r.generation, r.town.generation, r.cards["ledger"]["rerolls"], (r.pending_offer()["hands"] as Array).size()], [1, 1, 0, 2],
		"a reroll: one generation, one reroll spent, a second hand")
	_eq([r.rng.to_dict(), r.events.to_dict(), r.town.stocks], [rng_before, events_before, slot.town.stocks], "no monthly draw, no stock")
	_eq(Month.reroll(slot, token).get_state().to_text(), r.to_text(), "the rerolled hand never changes")
	_check(not Month.reroll(r, Month.offer_token(r)).is_ok(), "no reroll left")
	_check(not Month.reroll(r, token).is_ok(), "a stale token is refused")
	var old_hand: Array = slot.pending_offer()["hands"][0]
	var new_hand: Array = r.pending_offer()["hands"][1]
	for id in old_hand:
		if not new_hand.has(id):
			_check(not Month.choose(r, Month.offer_token(r), id).is_ok(), "a discarded card (%s) cannot be claimed" % id)
			break
	# Choose.
	var t2 := Month.offer_token(r)
	var chosen: Variant = Month.choose(r, t2, new_hand[0])
	_check(chosen.is_ok(), "a card of the current hand is chosen: %s" % [chosen.get_errors()])
	var c: Variant = chosen.get_state()
	_check(c.pending_offer().is_empty() and (c.cards["history"] as Array).size() == 1, "nothing waits after the choice")
	_eq(chosen.get_outcome()["card_event"], {"action": "choose", "card": new_hand[0], "generation": 1, "hand": 1, "index": 0}, "the saved event")
	_check(not Month.choose(c, t2, new_hand[0]).is_ok(), "a repeated claim is refused")
	_check(not Month.choose(r, t2, "royal_charter").is_ok() or new_hand.has("royal_charter"), "an unoffered card is refused")
	var errors: Array[String] = []
	_check(Month.simulate(c, plan_before, errors).is_empty(), "a plan frozen before the claim is stale")
	errors.clear()
	_check(not Month.simulate(c, _plan(c), errors).is_empty(), "a fresh plan simulates")
	var forecast_text: String = c.to_text()
	Month.project(c, _plan(c))
	_eq(c.to_text(), forecast_text, "the forecast is pure")
	var sealed: Variant = Month.resolve(c, _plan(c))
	_check(sealed.is_ok(), "the first Seal after the choice: %s" % [sealed.get_errors()])
	if sealed.is_ok():
		var s: Variant = sealed.get_state()
		_eq([s.generation, s.town.generation, s.sealed_months()], [3, 3, 1], "two commits and one Seal")
		_check(not Month.choose(s, t2, new_hand[0]).is_ok(), "no claim after the Seal from an old token")


func _test_card_effects() -> void:
	var base: Variant = _open(1)
	var ledger: Dictionary = base.cards["ledger"]
	for id in Cards.card_ids():
		var c := Cards.card(id)
		if not Cards.blocker(id, ledger, 1000).is_empty():
			continue
		var town: Variant = Month._town_after(base.town, id, Cards.apply(ledger, id)["ledger"])
		match c["type"]:
			"building", "upgrade":
				pass
			"homes":
				_eq(town.housing_units, int(base.town.housing_units) + Cards.HOMES_PER_COTTAGE, id + ": homes at once")
			"technology":
				_eq(town.fixture_inputs, Rules.inputs_for([id]), id + ": the technology's inputs")
			_:
				_eq(town.to_dict()["fixture_inputs"], base.town.to_dict()["fixture_inputs"], id + ": no town change")
		if c["type"] == "building":
			var kind: String = c["kind"]
			_eq([town.buildings[kind], town.works["founded"][kind]], [1, 1], id + ": one founded building at once")
			_check(town.validate().is_empty(), id + ": the town stays valid: %s" % [town.validate()])
		_eq(town.stocks, base.town.stocks, id + ": no stock is touched")
		_eq(town.generation, int(base.town.generation) + 1, id + ": the town generation advances")
	# An upgrade improves exactly one existing building.
	var l1: Dictionary = Cards.apply(ledger, "market")["ledger"]
	var t1: Variant = Month._town_after(base.town, "market", l1)
	var t2: Variant = Month._town_after(t1, "market_upgrade", Cards.apply(l1, "market_upgrade")["ledger"])
	_eq([t2.buildings["market"], t2.buildings["market_upgrade"]], [1, 1], "Market #1 is upgraded")
	_check(t2.validate().is_empty(), "an upgraded Market is valid")
	_check(t2.trade_capacity() > t1.trade_capacity() and t1.trade_capacity() > base.town.trade_capacity(), "both raise trade capacity")


## A 36-month run choosing the preferred card each time: every Seal and
## choice succeeds, the offers are exactly the milestones the survived
## closings reached, choices never rewrite the Chronicle.
func _test_run() -> void:
	var slot: Variant = _choose(_open(11))
	var allocated := 1
	var offered := 1
	for m in 36:
		if slot.is_finished():
			break
		var view := Month.offer_view(slot)
		while not view.is_empty():
			var rows := JSON.stringify(slot.chronicle, "", true)
			var record_before := JSON.stringify([slot.previous, slot.politics, slot.crisis, slot.score], "", true)
			var chosen: Variant = _choose(slot)
			if chosen == slot:
				return
			slot = chosen
			_eq(JSON.stringify(slot.chronicle, "", true), rows, "month %d: a choice never rewrites the Chronicle" % (m + 1))
			_eq(JSON.stringify([slot.previous, slot.politics, slot.crisis, slot.score], "", true), record_before,
				"month %d: nor the last month's records" % (m + 1))
			offered += 1
			view = Month.offer_view(slot)
		var text: String = slot.to_text()
		Month.project(slot, _plan(slot))
		_eq(slot.to_text(), text, "month %d: the forecast is pure" % (m + 1))
		var step: Variant = Month.resolve(slot, _plan(slot))
		_check(step.is_ok(), "month %d seals: %s" % [m + 1, step.get_errors()])
		if not step.is_ok():
			return
		var next: Variant = step.get_state()
		var record: Dictionary = step.get_outcome()["record"]
		var turn: Dictionary = step.get_outcome()["cards"]
		var expected := []
		if turn["survived"]:
			var t := Cards.thresholds(Slot.opening_population(), 0, allocated + 50)
			for i in range(allocated, t.size()):
				if int(t[i]) <= int(next.cards["peak"]):
					expected.append(t[i])
		_eq(turn["offered"], expected, "month %d: the milestones newly reached (closing %d)" % [m + 1, record["migration"]["total_after"]])
		allocated += expected.size()
		_eq(Cards.allocated(next.cards), allocated, "month %d: every reached milestone is allocated once" % (m + 1))
		_check(next.validate().is_empty(), "month %d: the slot validates" % (m + 1))
		slot = next
	print("test_p18_rules: run 11 sealed %d months, %d offers, peak %d" % [slot.sealed_months(), offered, slot.cards["peak"]])
	_check(slot.sealed_months() > 0, "the run sealed months")


## An overthrown month rewards no milestone (checked when the forced roll
## overthrows; the political roll is the P16 one).
func _test_overthrow() -> void:
	var slot: Variant = _choose(_open(1))
	slot.political = {"legitimacy": 0, "unrest": 100}
	if not slot.validate().is_empty():
		return
	var step: Variant = Month.resolve(slot, _plan(slot))
	if step.is_ok() and step.get_state().is_finished():
		var s: Variant = step.get_state()
		_eq([s.cards["peak"], Cards.allocated(s.cards), s.pending_offer()], [slot.cards["peak"], Cards.allocated(slot.cards), {}],
			"an overthrown month queues nothing and keeps the peak")
		_check(not Month.choose(s, Month.offer_token(s), "farm").is_ok(), "no card in a finished run")
