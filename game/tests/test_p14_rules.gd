extends SceneTree
## P14 Production and Market upgrade rules, in memory (no storage, no UI),
## through the real P14 simulation (P14Rules.simulate), Plank market steps
## (P14Market) and month resolver (P14Month): the P14 opening, the new
## choices and their limits, the owner's milling fixture (28 Wood left,
## reserve 24, 8 requested -> 4 milled), heating protected first, the late
## Wood export kept above the milling reserve, 1 Wood -> 1 Plank with no
## double use and no overdraft, healthy workers and manual cover, Plank
## storage, quotes (bounds, premium over Wood, no risk-free round trip),
## shared capacity, priorities and affordability with Planks, the commission
## opening prerequisite (forecast milling and imports never fund it), the
## Market upgrade limit, duplicate, pause, cancel (no refund) and capacity
## from the next month, forecast/Seal parity without extra draws, the paired
## no-production identity with P13 and the Production challenge route.
const Rules := preload("res://domain/p14_rules.gd")
const PMarket := preload("res://domain/p14_market.gd")
const Market := preload("res://domain/p13_market.gd")
const Town := preload("res://domain/p14_town.gd")
const Slot := preload("res://domain/p14_state.gd")
const Month := preload("res://domain/p14_month.gd")
const Strategy := preload("res://app/p14_strategy.gd")
const Replay := preload("res://app/p14_replay_diagnostic.gd")
const P13Town := preload("res://domain/p13_town.gd")
const P13Rules := preload("res://domain/p13_rules.gd")
const P13Strategy := preload("res://app/p13_strategy.gd")
const Legacy := preload("res://domain/p11_legacy.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_test_opening()
	_test_choices()
	_test_mill_step()
	_test_owner_fixture_in_month()
	_test_heating_first()
	_test_workers_and_cover()
	_test_plank_quotes()
	_test_plank_trade()
	_test_commission_prerequisite()
	_test_upgrades()
	_test_storage()
	_test_month_parity()
	_test_no_production_identity()
	_test_challenge()
	_test_long_runs()
	print("test_p14_rules: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + label)


func _eq(actual: Variant, expected: Variant, label: String) -> void:
	_check(typeof(actual) == typeof(expected) and actual == expected, "%s (expected %s, got %s)" % [label, expected, actual])


func _production() -> Variant:
	return Slot.open_p14("production", 0, 1, Legacy.empty_ranks())


func _plan(slot: Variant, edits: Dictionary = {}) -> Variant:
	var errors: Array[String] = []
	var plan: Variant = Month.open_plan(slot, errors)
	if plan != null and not edits.is_empty() and not plan.apply_edits(edits, errors):
		printerr("edits rejected: %s" % [errors])
		return null
	return plan


func _record(slot: Variant, edits: Dictionary = {}) -> Dictionary:
	var plan: Variant = _plan(slot, edits)
	if plan == null:
		return {}
	var errors: Array[String] = []
	var record := Month.simulate(slot, plan.freeze(), errors)
	if record.is_empty():
		printerr("simulate: %s" % [errors])
	return record


func _plank_order(side: String, reserve: int, limit: int = 12, priority: String = "normal", price: int = 0) -> Dictionary:
	return {PMarket.choice_id("side"): side, PMarket.choice_id("reserve"): reserve, PMarket.choice_id("limit"): limit,
		PMarket.choice_id("priority"): priority, PMarket.choice_id("price"): price}


func _identities(record: Dictionary, label: String) -> void:
	var problems := Replay.labor_problems(record)
	problems.append_array(Replay.works_problems(record))
	_eq(problems, [] as Array[String], label + ": every P12, P13 and P14 identity holds")


func _test_opening() -> void:
	var town := Town.make_p14_opening()
	_eq(town.validate(), [] as Array[String], "the P14 opening is valid")
	var p13 := P13Town.make_p13_opening()
	_eq(JSON.stringify(Rules.strip_wrapper(town.to_opening()), "", true), JSON.stringify(Rules.strip_wrapper(p13.to_opening()), "", true),
		"the P14 opening is the P13 opening without the P14 wrapper")
	_eq([town.buildings["sawmill"], town.buildings["market_upgrade"], town.works["planks"], town.works["mill_workers"]], [0, 0, 0, 0],
		"no Sawmill, no upgrade, no Planks and no Sawmill workers at the start")
	_eq(town.works["plank_order"]["side"], "off", "the Plank order is off")
	_eq([town.plank_storage(), town.mill_places(), town.trade_capacity()], [30, 0, 12], "Plank storage 30, no Sawmill places, trade 12")
	for r in ["food", "stone", "wood"]:
		_eq(town.storage_capacity()[r], p13.storage_capacity()[r], "the %s store is unchanged" % r)
	var normal: Variant = Slot.open_p14("normal", 0, 1, Legacy.empty_ranks())
	var production: Variant = _production()
	_eq(normal.validate(), [] as Array[String], "P14 Normal opens valid")
	_eq(production.validate(), [] as Array[String], "the Production challenge opens valid")
	_eq([production.month_index(), production.town.works["planks"], production.town.buildings["sawmill"], production.town.buildings["market"],
		production.town.works["mill_workers"], production.town.works["mill_reserve"]], [1254 * 12 + 5, 10, 1, 1, 4, 20],
		"Production opens in June 1254 with 10 Planks, a Market, a Sawmill with 4 workers and a 20 Wood reserve")


func _test_choices() -> void:
	var slot: Variant = Slot.open_p14("normal", 0, 1, Legacy.empty_ranks())
	var ids := Rules.choice_ids([])
	_eq(ids.size(), P13Rules.choice_ids([]).size() + 8, "P13's choices plus five Plank order fields and three Sawmill choices")
	var plan: Variant = _plan(slot)
	var errors: Array[String] = []
	_check(not plan.apply_edits({Rules.MILL_WORKERS_ID: 1}, errors), "no Sawmill workers without a finished Sawmill")
	var prod: Variant = _production()
	var p2: Variant = _plan(prod)
	errors.clear()
	_check(not p2.apply_edits({Rules.MILL_WORKERS_ID: 5}, errors), "no more Sawmill workers than places")
	errors.clear()
	_check(not p2.apply_edits({Rules.MILL_COVER_ID: 5}, errors), "no more cover than Sawmill workers")
	errors.clear()
	_check(p2.apply_edits({Rules.MILL_RESERVE_ID: 30}, errors), "the milling reserve is free to edit")
	_check(not p2.has_pending_commission(), "the reserve uses no action point")
	_check(p2.reset_subpage(Rules.SUBPAGE_MARKET, errors) and int(p2.get_mill_reserve()) == 20, "Reset orders restores the reserve")
	errors.clear()
	_check(not p2.apply_edits({"assign_food": 15}, errors), "Sawmill workers count in the adults (no hidden labour): 15 + 6 + 4 > 24")
	_eq(p2.get_assigned_total(), 18, "8 food + 6 wood + 4 Sawmill workers are assigned")


func _mill(wood: int, reserve: int, workers: int, planks: int, cap: int, heating_unmet: int = 0, sick: int = 0, covered: int = 0) -> Array:
	var inputs := Town.p14_inputs()
	var works := {"mill_cover": covered, "mill_reserve": reserve, "mill_workers": workers}
	var available := {"planks": planks, "wood": wood}
	var ledger := {"planks": {"produced": 0}, "wood": {}}
	var block := Rules.mill_step(inputs, {"sawmill": 1}, works, {"sawmill": sick}, {"by_role": {"sawmill": covered}}, heating_unmet, cap, available, ledger)
	return [block, available, ledger]


func _test_mill_step() -> void:
	var r := _mill(28, 24, 4, 0, 30)
	var block: Dictionary = r[0]
	_eq([block["requested"], block["made"], r[1]["wood"], r[1]["planks"]], [8, 4, 24, 4], "owner fixture: 28 Wood, reserve 24, 8 asked -> 4 milled, 4 Planks")
	_eq(block["reasons"], ["reserve"], "limited by the Wood reserve")
	_eq([r[2]["wood"]["milled"], r[2]["planks"]["produced"]], [4, 4], "1 Wood -> 1 Plank in both ledgers")
	_eq(block["workers_used"], 2, "two workers do the 4 units; two wait")
	r = _mill(5, 0, 4, 0, 30)
	_eq([r[0]["made"], r[0]["reasons"]], [5, ["input"]], "not enough Wood: everything above the reserve, no debt")
	r = _mill(100, 20, 4, 26, 30)
	_eq([r[0]["made"], r[0]["reasons"], r[1]["planks"]], [4, ["storage"], 30], "Plank room limits milling: nothing is lost")
	r = _mill(100, 0, 4, 0, 30, 3)
	_eq([r[0]["made"], r[0]["reasons"]], [0, ["households"]], "never while heating is short")
	r = _mill(100, 0, 4, 0, 30, 0, 2, 0)
	_eq([r[0]["requested"], r[0]["made"], r[0]["reasons"]], [4, 4, ["sick"]], "two sick workers halve the throughput")
	r = _mill(100, 0, 4, 0, 30, 0, 2, 2)
	_eq([r[0]["requested"], r[0]["made"]], [8, 8], "manual cover restores it")
	r = _mill(24, 24, 4, 0, 30)
	_eq([r[0]["made"], r[1]["wood"]], [0, 24], "never below the reserve")


func _test_owner_fixture_in_month() -> void:
	var slot: Variant = _production()
	slot.town.stocks["wood"] = 16
	slot.town.works["mill_reserve"] = 24
	var record := _record(slot, {"trade_wood_side": "export", "trade_wood_reserve": 0, "trade_wood_limit": 12})
	_check(not record.is_empty(), "the month simulates")
	if record.is_empty():
		return
	var mill: Dictionary = record["works"]["mill"]
	_eq([mill["wood_before"], mill["requested"], mill["made"]], [28, 8, 4], "in the month: 28 Wood left after every use, 8 asked, 4 milled")
	_eq(record["ledger"]["wood"]["market_sold"], 0, "the later Wood export keeps max(order reserve 0, milling reserve 24)")
	_eq([record["ledger"]["wood"]["closing"], record["works"]["planks"]["closing"]], [24, 14], "Wood 24 and Planks 10 + 4 at closing")
	_check(record["market"]["entries"]["wood"].get("milling_floor", false), "the export shows the milling floor")
	_identities(record, "owner fixture")
	var plain: Variant = Slot.open_p14("normal", 0, 1, Legacy.empty_ranks())
	var normal := _record(plain, {"trade_wood_side": "export", "trade_wood_reserve": 0, "trade_wood_limit": 12})
	_check(not normal.is_empty() and not normal["market"]["entries"]["wood"].has("milling_floor"), "no Sawmill: the Wood export is P13's")


func _test_heating_first() -> void:
	# A late-autumn Production town: heating need with too little Wood.
	var slot: Variant = _production()
	var errors: Array[String] = []
	var inputs: Dictionary = slot.town.fixture_inputs
	var opening: Dictionary = slot.town.to_opening()
	opening["stocks"]["wood"] = 2
	opening["assignments"]["wood"] = 0
	var plan: Variant = _plan(slot)
	var structured := Rules.plan_from_choices(plan.get_values(), [])
	structured["assignments"]["wood"] = 0
	var mods := Month.modifiers_for(slot, slot.policy)
	mods["heating_need_pct"] = 200
	var record := Rules.simulate(opening, inputs, structured, errors, mods, Month.quotes_for(slot), Month.plank_quote_for(slot))
	_check(not record.is_empty(), "a cold month simulates: %s" % [errors])
	if record.is_empty():
		return
	_check(int(record["needs"]["heating"]["unmet"]) > 0, "heating is short")
	_eq(record["works"]["mill"]["made"], 0, "the Sawmill takes no Wood while heating is short")
	_eq(record["works"]["mill"]["reasons"], ["households"], "the reason is shown")


func _test_workers_and_cover() -> void:
	var slot: Variant = _production()
	var errors: Array[String] = []
	var inputs: Dictionary = slot.town.fixture_inputs
	var plan: Variant = _plan(slot)
	var structured := Rules.plan_from_choices(plan.get_values(), [])
	var mods := Month.modifiers_for(slot, slot.policy)
	mods["absent_pct"] = 25
	var record := Rules.simulate(slot.town.to_opening(), inputs, structured, errors, mods, Month.quotes_for(slot), Month.plank_quote_for(slot))
	_check(not record.is_empty(), "an epidemic month simulates")
	if record.is_empty():
		return
	var sick := 0
	for role in record["cover"]["roles"]:
		if role["id"] == Rules.MILL_ROLE:
			sick = role["absent"]
	_check(sick > 0, "Sawmill workers fall sick like every other role")
	_eq(record["works"]["mill"]["requested"], (4 - sick) * 2, "throughput is linear in healthy workers")
	_identities(record, "epidemic")
	structured["works"]["mill_cover"] = sick
	errors.clear()
	var covered := Rules.simulate(slot.town.to_opening(), inputs, structured, errors, mods, Month.quotes_for(slot), Month.plank_quote_for(slot))
	_eq(covered["works"]["mill"]["requested"], 8, "manual cover from the idle adults restores the Sawmill")
	_eq(covered["works"]["mill_next"]["after"], 4, "the replacements return to idle; the 4 standing workers stay")
	_identities(covered, "covered epidemic")
	# Workforce shrink: the Sawmill shrinks with every other role.
	var shrink := Rules.next_workforce({"food": 8, "stone": 0, "wood": 6}, 4, [], {"population_after": {"adults": 9, "children": 0, "elderly": 0}}, 0)
	_eq(shrink[0]["reduced_total"] + 0, 9, "18 standing workers, 9 adults: 9 fewer")
	_eq([shrink[0]["assigned_after"]["food"], shrink[0]["assigned_after"]["wood"], shrink[1]["after"]], [4, 3, 2], "proportional shrink incl. the Sawmill")


func _test_plank_quotes() -> void:
	for season in ["spring", "summer", "autumn", "winter"]:
		for kept in [40, 70, 100]:
			for momentum in [-120, -30, 0, 30, 120]:
				var q := PMarket.plank_quote(season, kept, momentum)
				_check(int(q["buy"]) > int(q["sell"]) and int(q["buy"]) >= PMarket.BUY_MIN and int(q["sell"]) <= PMarket.SELL_MAX,
					"Plank buy > sell within bounds (%s %d %d)" % [season, kept, momentum])
				var w := Market.quote_of("wood", season, kept, momentum)
				_check(int(q["sell"]) > int(w["sell"]), "Planks sell above Wood (%s %d %d)" % [season, kept, momentum])
	_check(PMarket.SELL_MAX < PMarket.BUY_MIN, "no Plank round trip makes Coin")
	var calm := PMarket.plank_quote("summer", 100, 0)
	_eq([calm["buy"], calm["sell"], calm["supply"], calm["demand"]], [16, 9, 11, 11], "summer Plank quote 1.6 / 0.9, supply 11, demand 11")
	var wood := Market.quote_of("wood", "summer", 100, 0)
	# Buying 8 Wood and selling the 8 Planks it makes: rounding keeps the margin tiny.
	var cost := Market.cost_of(8, wood["buy"])
	var proceeds := Market.proceeds_of(8, calm["sell"])
	_check(proceeds - cost <= 1, "bought Wood milled and sold gives at most 1 Coin for 16 trade units and 4 worker-months")
	var slot: Variant = _production()
	_eq(Month.plank_quote_for(slot), Month.plank_quote_for(slot.duplicate_state()), "the Plank quote is locked by the slot")


func _test_plank_trade() -> void:
	var slot: Variant = _production()
	var record := _record(slot, _plank_order("export", 0, 12))
	_check(not record.is_empty(), "a Plank export month simulates")
	if record.is_empty():
		return
	var e: Dictionary = record["works"]["plank_entry"]
	_eq([e["stock"], e["filled"]], [18, 11], "the export sells the Planks made this month too (10 + 8), up to demand 11")
	_eq(int(record["market"]["used"]), 11, "Planks use the shared trade capacity")
	_identities(record, "Plank export")
	var both := _record(slot, _plank_order("import", 40, 12, "low").merged({"trade_food_side": "import", "trade_food_reserve": 40,
		"trade_food_limit": 12, "trade_food_priority": "high"}))
	if both.is_empty():
		_check(false, "imports simulate")
		return
	_eq(both["works"]["import_order"], ["food", "planks"], "priority: Food (high) before Planks (low)")
	_eq(int(both["market"]["used"]), 20, "Food and Planks share the 20 trade units")
	_check(int(both["works"]["plank_entry"]["filled"]) < 12 and (both["works"]["plank_entry"]["reasons"] as Array).has("capacity"),
		"the low-priority Plank import is cut by capacity")
	_identities(both, "Plank and Food imports")
	var poor: Variant = _production()
	poor.town.stocks["coin"] = 1
	var cheap := _record(poor, _plank_order("import", 40, 12))
	_eq(int(cheap["works"]["plank_entry"]["filled"]), 0, "no Coin, no Planks bought (no credit)")


func _test_commission_prerequisite() -> void:
	var slot: Variant = _production()
	slot.town.works["planks"] = 7
	var plan: Variant = _plan(slot)
	var errors: Array[String] = []
	_check(not plan.apply_edits({Rules.COMMISSION_PREFIX + "kind": Rules.UPGRADE_KIND}, errors), "7 Planks in store: the upgrade cannot be planned")
	_check(", ".join(PackedStringArray(errors)).contains("planks up front"), "the reason names the Planks")
	# Imported Planks never fund the commission at its turn.
	var opening: Dictionary = _production().town.to_opening()
	var inputs: Dictionary = _production().town.fixture_inputs
	var available := {"coin": 30, "food": 0, "planks": 10, "stone": 0, "wood": 0}
	var ledger := {"coin": {"market_bought": 0, "project_upfront_paid": 0, "project_work_paid": 0}, "planks": {"market_bought": 6,
		"project_upfront_paid": 0, "project_work_paid": 0}, "food": {"market_bought": 0, "project_upfront_paid": 0, "project_work_paid": 0},
		"stone": {"market_bought": 0, "project_upfront_paid": 0, "project_work_paid": 0}, "wood": {"market_bought": 0, "project_upfront_paid": 0,
		"project_work_paid": 0}}
	var after := available.duplicate()
	var commission := {"cover": 0, "kind": Rules.UPGRADE_KIND, "priority": "normal", "reserve": false, "workers": 0}
	var result := Rules._commission_step(opening, inputs, commission, available, ledger, errors, 0, after)
	_eq([result["status"], result["blocked_by"]], [Rules.STATUS_BLOCKED, ["planks"]], "10 Planks of which 6 imported this month: blocked")
	_eq(available["planks"], 10, "nothing is charged")


func _test_upgrades() -> void:
	var normal: Variant = Slot.open_p14("normal", 0, 1, Legacy.empty_ranks())
	var reasons := Rules.commission_blockers(normal.town.to_opening(), normal.town.fixture_inputs, Rules.UPGRADE_KIND)
	_check(", ".join(PackedStringArray(reasons)).contains("needs a finished Market"), "no upgrade without a Market")
	var slot: Variant = _production()
	var plan: Variant = _plan(slot, {Rules.COMMISSION_PREFIX + "kind": Rules.UPGRADE_KIND, Rules.COMMISSION_PREFIX + "workers": 3})
	_check(plan != null, "one upgrade for the one Market")
	var step := Month.resolve(slot, plan.freeze())
	_check(step.is_ok(), "June seals")
	if not step.is_ok():
		return
	var record: Dictionary = step.get_outcome()["record"]
	_eq([record["commission"]["planks"]["upfront"]["paid"], record["commission"]["work_done"], record["commission"]["limited_by"]], [8, 2, ["planks"]],
		"8 Planks up front, then only 2 of 3 units (new Planks come after construction)")
	_eq(record["market"]["capacity_next"], 20, "an open upgrade adds no capacity")
	var july: Variant = step.get_state()
	var errors: Array[String] = []
	var again: Variant = _plan(july)
	_check(not again.apply_edits({Rules.COMMISSION_PREFIX + "kind": Rules.UPGRADE_KIND}, errors), "a second upgrade for the same Market is refused")
	_check(", ".join(PackedStringArray(errors)).contains("already upgraded or queued"), "the reason says why")
	var tier1 := Rules.plank_cost_at(july.town.fixture_inputs, Rules.UPGRADE_KIND, 1)
	_check(int(tier1["upfront"]) > 8, "the next upgrade costs more Planks (rising tier)")
	var pid: String = july.town.projects[0]["id"]
	var paused := _record(july, {pid + "_workers": 0})
	_eq([paused["projects"][0]["status"], paused["projects"][0]["progress_after"]], [Rules.STATUS_PAUSED, 2], "paused keeps its progress")
	var cancelled_plan: Variant = _plan(july, {pid + "_cancel": true, pid + "_workers": 0})
	var cancelled := Month.resolve(july, cancelled_plan.freeze())
	_check(cancelled.is_ok(), "the upgrade can be cancelled")
	if cancelled.is_ok():
		var after: Variant = cancelled.get_state()
		_eq(after.town.works["planks"], int(july.town.works["planks"]) + 8, "cancel returns no Planks (only this month's milling is added)")
		_eq(Rules.upgrade_counts(after.town.to_opening())["eligible"], 1, "cancelling frees the Market for an upgrade")
	var done: Variant = july
	for i in 2:
		var p: Variant = _plan(done)
		var s := Month.resolve(done, p.freeze())
		if not s.is_ok():
			_check(false, "seal toward completion")
			return
		if i == 1:
			var rec: Dictionary = s.get_outcome()["record"]
			_eq([rec["projects"][0]["status"], rec["market"]["capacity"], rec["market"]["capacity_next"]], [Rules.STATUS_COMPLETED, 20, 28],
				"finished in August: +8 trade capacity from September only")
		done = s.get_state()
	_eq(done.town.trade_capacity(), 28, "September opens with 28 trade units")
	_eq(Rules.upgrade_counts(done.town.to_opening()), {"eligible": 0, "markets": 1, "queued": 0, "upgraded": 1}, "one finished upgrade, none left")


func _test_storage() -> void:
	var slot: Variant = _production()
	slot.town.works["planks"] = 29
	var record := _record(slot)
	_eq([record["works"]["mill"]["made"], record["works"]["planks"]["closing"], record["works"]["plank_storage"]["lost"]], [1, 30, 0],
		"a full Plank store: the Sawmill makes only what fits; nothing is lost")
	var p13 := P13Town.make_p13_opening()
	var town := Town.make_p14_opening()
	town.buildings["stockyard"] = 1
	p13.buildings["stockyard"] = 1
	_eq(town.plank_storage(), 60, "a Stockyard adds 30 Plank room")
	_eq(town.storage_capacity(), p13.storage_capacity(), "and exactly P13's Food, Stone and Wood room")


func _test_month_parity() -> void:
	var slot: Variant = _production()
	var plan: Variant = _plan(slot, _plank_order("export", 5))
	var draws := [slot.rng.get_draw_count(), slot.events.get_draw_count()]
	var forecast := Month.project(slot, plan.freeze())
	_check(forecast.is_ok(), "the forecast is ok")
	_eq([slot.rng.get_draw_count(), slot.events.get_draw_count()], draws, "the forecast draws nothing")
	var step := Month.resolve(slot, plan.freeze())
	_check(step.is_ok(), "the Seal is ok")
	if forecast.is_ok() and step.is_ok():
		_eq(Rules.record_text(forecast.get_record()), Rules.record_text(step.get_outcome()["record"]), "forecast == Seal")
		var next: Variant = step.get_state()
		_eq(next.town.works["plank_order"]["side"], "export", "the Plank order stands")
		_eq(next.town.works["mill_workers"], 4, "the Sawmill workers stand")
		_eq(int(next.rng.get_draw_count()) - int(draws[0]), 1, "one political roll, no extra draw")


func _test_no_production_identity() -> void:
	for name in ["naive", "taxfarm_closed", "adaptive", "max_legacy", "market"]:
		var errors: Array[String] = []
		var result := Replay.identity(24, errors, name)
		_eq(errors, [] as Array[String], "no-production identity with P13: " + name)
		_check(int(result.get("months", 0)) > 0, name + ": months compared")


func _test_challenge() -> void:
	var errors: Array[String] = []
	var lines := PackedStringArray()
	var route := Replay.challenge_route(lines, errors)
	_eq(errors, [] as Array[String], "the Production route seals")
	_eq(route.get("status", ""), "complete", "the Production route completes")
	if (route.get("stocks", []) as Array).size() != 3:
		_check(false, "three months of stocks")
		return
	_eq(route.get("stocks", []), [[8, 44, route["stocks"][0][2], 0], [5, 48, route["stocks"][1][2], 0], [5, 52, route["stocks"][2][2], 1]],
		"Planks 8, 5, 5 and Wood 44, 48, 52; upgrade finished in August")
	_eq([route.get("sold", 0), route.get("upgraded", 0)], [15, 1], "15 Planks sold, one upgrade")
	# Without the Plank export: no Planks sold, failed.
	var slot: Variant = _production()
	for i in Slot.PRODUCTION_MONTHS:
		var plan: Variant = _plan(slot, {Rules.COMMISSION_PREFIX + "kind": Rules.UPGRADE_KIND, Rules.COMMISSION_PREFIX + "workers": 3} if i == 0 else {})
		var step := Month.resolve(slot, plan.freeze())
		if not step.is_ok():
			_check(false, "the no-export route seals")
			return
		slot = step.get_state()
	_eq(slot.status, "failed", "without selling Planks the challenge fails")


func _test_long_runs() -> void:
	for name in Strategy.PRODUCTION_NAMES:
		var errors: Array[String] = []
		var lines := PackedStringArray()
		var result := Replay.play(name, 60, 1250, lines, errors)
		_eq(errors, [] as Array[String], name + ": 60 months keep every identity")
		_check(int(result.get("months", 0)) > 0, name + ": months sealed")
