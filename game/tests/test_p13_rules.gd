extends SceneTree
## P13 Regional Market rules, in memory (no storage, no UI), through the real
## P13 simulation (P13Rules.simulate), market steps (P13Market) and month
## resolver (P13Month): the P13 opening, standing orders and their limits,
## quotes (season, drought, storms, momentum, bounds, locked for the month),
## the owner's import/export fixtures, the shared capacity and the Market's
## capacity from the next month, affordability after up-front costs,
## imports never paying a commission, forecast/Seal parity without extra
## draws, standing orders carried and reset, the paired no-trade identity
## with P12, the Trade challenge routes and long market/stress runs.
const Rules := preload("res://domain/p13_rules.gd")
const Market := preload("res://domain/p13_market.gd")
const Town := preload("res://domain/p13_town.gd")
const Slot := preload("res://domain/p13_state.gd")
const Month := preload("res://domain/p13_month.gd")
const Strategy := preload("res://app/p13_strategy.gd")
const Replay := preload("res://app/p13_replay_diagnostic.gd")
const Codec := preload("res://persistence/p13_generation_codec.gd")
const P12Town := preload("res://domain/p12_town.gd")
const P12Rules := preload("res://domain/p12_rules.gd")
const Tax := preload("res://domain/p12_policy.gd")
const Legacy := preload("res://domain/p11_legacy.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_test_opening()
	_test_orders()
	_test_quotes()
	_test_owner_fixtures()
	_test_capacity_next_month()
	_test_commission_and_imports()
	_test_month_parity()
	_test_standing_orders()
	_test_no_trade_identity()
	_test_trade_challenge()
	_test_long_runs()
	print("test_p13_rules: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + label)


func _eq(actual: Variant, expected: Variant, label: String) -> void:
	_check(typeof(actual) == typeof(expected) and actual == expected, "%s (expected %s, got %s)" % [label, expected, actual])


func _mods(heating_pct: int = 100, immigration: String = "controlled") -> Dictionary:
	var crisis := {"absent_pct": 0, "food_crisis_pct": 100, "food_output_pct": 100, "heating_need_pct": heating_pct, "wood_output_pct": 100}
	return Tax.modifiers(crisis, {"immigration": immigration, "rationing": "full", "taxation": "normal"}, Legacy.empty_ranks(), Legacy.zero_carry())


func _plan(town: Variant, edits: Dictionary = {}) -> Dictionary:
	var choices := Rules.baseline_choices(town.assignments, town.projects, town.market_orders)
	for id in edits:
		choices[id] = edits[id]
	return Rules.plan_from_choices(choices, town.project_ids())


func _order(good: String, side: String, reserve: int, limit: int, priority: String = "normal", price: int = 0) -> Dictionary:
	return {Market.choice_id(good, "side"): side, Market.choice_id(good, "reserve"): reserve, Market.choice_id(good, "limit"): limit,
		Market.choice_id(good, "priority"): priority, Market.choice_id(good, "price"): price}


func _ledger() -> Dictionary:
	var ledger := {"coin": {"market_earned": 0, "market_paid": 0}}
	for good in Market.GOODS:
		ledger[good] = {"market_bought": 0, "market_sold": 0}
	return ledger


func _orders(sides: Dictionary) -> Dictionary:
	var orders := Market.default_orders()
	for good in sides:
		var o: Array = sides[good]
		orders[good] = {"side": o[0], "reserve": o[1], "limit": o[2], "priority": o[3], "price": o[4]}
	return orders


func _quote(buy: int, sell: int, supply: int, demand: int) -> Dictionary:
	return {"buy": buy, "sell": sell, "supply": supply, "demand": demand}


func _test_opening() -> void:
	var town := Town.make_p13_opening()
	_eq(town.validate(), [] as Array[String], "the P13 opening is valid")
	var p12 := P12Town.make_opening()
	_eq([town.stocks, town.population, town.assignments, town.housing_units, town.month], [p12.stocks, p12.population, p12.assignments,
		p12.housing_units, p12.month], "the P13 opening is the P12 opening")
	var buildings: Dictionary = town.buildings.duplicate()
	_eq(buildings["market"], 0, "no Market at the start")
	buildings.erase("market")
	_eq(buildings, p12.buildings, "the same P12 buildings")
	_check(Market.is_off(town.market_orders), "every order is off at the start")
	_eq(town.trade_capacity(), 12, "provisional base trade capacity 12")
	var normal := Slot.open_p13("normal", 0, 1, Legacy.empty_ranks())
	var trade := Slot.open_p13("trade", 0, 1, Legacy.empty_ranks())
	_eq(normal.validate(), [] as Array[String], "P13 Normal opens valid")
	_eq(trade.validate(), [] as Array[String], "the Trade challenge opens valid")
	var people: int = int(trade.town.population["adults"]) + int(trade.town.population["children"]) + int(trade.town.population["elderly"])
	_eq([trade.month_index(), trade.town.stocks, people], [1253 * 12 + 6, {"coin": 30, "food": 10, "stone": 10, "wood": 110}, 40],
		"Trade opens in July 1253 with 40 people, 10 Food and 110 Wood")
	_eq(Market.kept_pct("food", trade.crises), 40, "the severe drought keeps 40 % of food work at world pressure 40")
	_eq(Market.kept_pct("wood", trade.crises), 100, "the drought does not touch Wood")


func _test_orders() -> void:
	_eq(Market.choice_ids().size(), 15, "five fields for each of three goods")
	_check(not Market.is_valid_field("side", "both"), "one side per good: no simultaneous buy and sell")
	_check(not Market.is_valid_field("priority", "urgent"), "three priorities only")
	_check(not Market.is_valid_field("reserve", -1) and not Market.is_valid_field("limit", 1001) and not Market.is_valid_field("price", 1000),
		"reserve, limit and price stay in range")
	_check(Market.is_valid_field("price", 999) and Market.is_valid_field("limit", 0), "bounds are inclusive")
	var slot := Slot.open_p13("normal", 0, 1, Legacy.empty_ranks())
	var errors: Array[String] = []
	var plan: Variant = Month.open_plan(slot, errors)
	_check(plan != null, "a P13 plan opens")
	if plan == null:
		return
	_check(not plan.apply_edits({"trade_food_side": "both"}, errors), "an invalid side is rejected")
	_check(plan.apply_edits(_order("food", "import", 30, 12, "high", 20), errors), "a Food import order is accepted")
	_check(not plan.has_pending_commission(), "orders use no action point")
	_eq(plan.get_orders()["food"], {"limit": 12, "price": 20, "priority": "high", "reserve": 30, "side": "import"}, "the planned order")
	_check(plan.reset_subpage(Rules.SUBPAGE_MARKET, errors), "Reset orders")
	_check(Market.is_off(plan.get_orders()), "reset restores the committed orders")


func _test_quotes() -> void:
	var dry := Market.quote_of("food", "summer", 40, 0)
	var calm := Market.quote_of("food", "summer", 100, 0)
	_check(int(dry["buy"]) > int(calm["buy"]) and int(dry["supply"]) < int(calm["supply"]), "drought: Food scarce and dear")
	var storm := Market.quote_of("wood", "autumn", 40, 0)
	var still := Market.quote_of("wood", "autumn", 100, 0)
	_check(int(storm["buy"]) > int(still["buy"]) and int(storm["supply"]) < int(still["supply"]), "storms: Wood scarce and dear")
	_check(int(Market.quote_of("wood", "winter", 100, 0)["buy"]) > int(Market.quote_of("wood", "summer", 100, 0)["buy"]), "Wood dearer in winter")
	_check(int(Market.quote_of("food", "spring", 100, 60)["buy"]) > int(calm["buy"]) or int(Market.quote_of("food", "spring", 100, 60)["supply"]) < 16,
		"sustained imports raise the price or thin supply")
	_check(int(Market.quote_of("wood", "summer", 100, -60)["demand"]) < int(Market.quote_of("wood", "summer", 100, 0)["demand"]),
		"sustained exports thin demand")
	var bad := 0
	for good in Market.GOODS:
		_check(int(Market.SELL_MAX[good]) < int(Market.BUY_MIN[good]), good + ": every sell quote is below every buy quote (no round trip)")
		for season in ["spring", "summer", "autumn", "winter"]:
			for kept in [100, 60, 30, 10]:
				for m in [-120, -7, 0, 9, 120]:
					var q := Market.quote_of(good, season, kept if Market.CRISIS_OF.has(good) else 100, m)
					if int(q["buy"]) <= int(q["sell"]) or int(q["buy"]) > int(Market.BUY_MAX[good]) or int(q["sell"]) < int(Market.SELL_MIN[good]):
						bad += 1
	_eq(bad, 0, "every quote is bounded and buy > sell")
	var m1 := Market.momentum_after(Market.zero_momentum(), {"food": 12, "stone": 0, "wood": 0}, {"food": 0, "stone": 0, "wood": 9})
	var m2 := Market.momentum_after(m1, Market.zero_momentum(), Market.zero_momentum())
	_eq([m1["food"], m1["wood"], m2["food"], m2["wood"]], [12, -9, 8, -6], "momentum moves with trade and decays by a third")
	var slot := Slot.open_p13("normal", 0, 1, Legacy.empty_ranks())
	var errors: Array[String] = []
	var plan: Variant = Month.open_plan(slot, errors)
	var draws := [slot.rng.get_draw_count(), slot.events.get_draw_count()]
	var a := Month.project(slot, plan.freeze())
	plan.apply_edits(_order("food", "import", 40, 12, "high"), errors)
	plan.apply_edits(_order("wood", "export", 0, 6, "low"), errors)
	var b := Month.project(slot, plan.freeze())
	_check(a.is_ok() and b.is_ok(), "both forecasts succeed")
	if a.is_ok() and b.is_ok():
		_eq(a.get_market()["quotes"], b.get_market()["quotes"], "plan changes never change the month's quotes")
		_eq(a.get_market()["quotes"], Month.quotes_for(slot), "the quotes are the slot's")
	_eq([slot.rng.get_draw_count(), slot.events.get_draw_count()], draws, "forecasts and quotes draw nothing")


func _test_owner_fixtures() -> void:
	# Food 35 after production and up-front costs, need 45, keep 10, limit 20, supply 12.
	for c in [[12, 12, 8, 2, 0], [9, 9, 11, 0, 1]]:
		var available := {"coin": 100, "food": 35, "stone": 0, "wood": 0}
		var ledger := _ledger()
		var orders := _orders({"food": ["import", 10, 20, "normal", 0]})
		var quotes := {"food": _quote(10, 6, c[0], 14), "stone": _quote(12, 7, 12, 10), "wood": _quote(8, 5, 16, 16)}
		var r := Market.run_imports(orders, quotes, {"food": 45, "stone": 0, "wood": 0}, {}, {"food": 150, "stone": 120, "wood": 120}, 30,
			available, available.duplicate(), ledger)
		var e: Dictionary = r["entries"]["food"]
		var after: int = int(available["food"]) - mini(45, int(available["food"]))
		var unmet: int = 45 - mini(45, int(available["food"]))
		_eq([e["filled"], e["short"], after, unmet], [c[1], c[2], c[3], c[4]],
			"supply %d: buy %d, reserve short %d, Food %d left, %d unmet" % [c[0], c[1], c[2], c[3], c[4]])
		_eq(e["reasons"], ["supply"], "limited by the market's supply")
	# Food takes 12 of 20 capacity; Wood 112 keep 100 limit 15 sells the 8 left.
	var available := {"coin": 100, "food": 33, "stone": 0, "wood": 112}
	var ledger := _ledger()
	var orders := _orders({"food": ["import", 0, 20, "normal", 0], "wood": ["export", 100, 15, "normal", 0]})
	var quotes := {"food": _quote(10, 6, 18, 14), "stone": _quote(12, 7, 12, 10), "wood": _quote(8, 5, 16, 16)}
	var r := Market.run_imports(orders, quotes, {"food": 45, "stone": 0, "wood": 0}, {}, {"food": 150, "stone": 120, "wood": 120}, 20,
		available, available.duplicate(), ledger)
	available["food"] -= 45
	var x := Market.run_exports(orders, quotes, {"food": 0, "stone": 0, "wood": 0}, 20 - int(r["used"]), available, ledger, r["entries"])
	_eq([r["used"], x["used"], r["entries"]["wood"]["filled"], available["wood"]], [12, 8, 8, 104], "export 8 into the capacity left: Wood 104")
	_eq(r["entries"]["wood"]["reasons"], ["capacity"], "the export is limited by trade capacity")
	# Coin after up-front costs only: 20 Coin, 10 of it for a commission, buy 1.6.
	available = {"coin": 20, "food": 10, "stone": 4, "wood": 10}
	ledger = _ledger()
	orders = _orders({"food": ["import", 30, 50, "normal", 0]})
	quotes["food"] = _quote(16, 6, 40, 14)
	r = Market.run_imports(orders, quotes, {"food": 18, "stone": 0, "wood": 0}, {"coin": 10, "food": 0, "stone": 4, "wood": 6},
		{"food": 150, "stone": 120, "wood": 120}, 60, available, available.duplicate(), ledger)
	_eq([r["budget"], r["entries"]["food"]["filled"], r["spent"], available["coin"]], [10, 6, 10, 10], "imports spend only Coin beyond the up-front Coin")
	_check(int(available["coin"]) >= 0, "never negative Coin, no lending")
	# No order: nothing moves.
	available = {"coin": 50, "food": 20, "stone": 5, "wood": 30}
	var before := available.duplicate()
	r = Market.run_imports(Market.default_orders(), quotes, {"food": 18, "stone": 0, "wood": 6}, {}, {"food": 150, "stone": 120, "wood": 120}, 12,
		available, available.duplicate(), _ledger())
	_eq([r["used"], r["spent"], available], [0, 0, before], "orders off: no trade, nothing changes")


func _test_capacity_next_month() -> void:
	var town := Town.make_p13_opening()
	var inputs: Dictionary = town.fixture_inputs
	var errors: Array[String] = []
	var plan := _plan(town, {Rules.COMMISSION_PREFIX + "kind": "market", Rules.COMMISSION_PREFIX + "workers": 4})
	var record := Rules.simulate(town.to_opening(), inputs, plan, errors, _mods(), Market.quotes(1250 * 12 + 2, [], town.market_momentum))
	_check(not record.is_empty(), "a Market can be commissioned: %s" % [errors])
	if record.is_empty():
		return
	_eq([record["commission"]["status"], record["market"]["capacity"], record["market"]["capacity_next"]], [Rules.STATUS_PROGRESSED, 12, 12],
		"a started Market adds nothing yet")
	var next: Variant = Month.next_town(town, record, errors)
	_check(next != null, "the town after the commission is valid")
	if next == null:
		return
	var record2 := Rules.simulate(next.to_opening(), inputs, _plan(next), errors, _mods(), Market.quotes(15003, [], next.market_momentum))
	_check(not record2.is_empty() and record2["projects"][0]["status"] == Rules.STATUS_COMPLETED, "the Market is finished in month 2")
	if record2.is_empty():
		return
	_eq([record2["market"]["capacity"], record2["market"]["capacity_next"]], [12, 20], "a finished Market counts from the next month only")
	var next2: Variant = Month.next_town(next, record2, errors)
	_eq(next2.trade_capacity() if next2 != null else -1, 20, "12 + 8 trade capacity with one Market")
	var cost0: Dictionary = Rules.cost_at(inputs, "market", 0)["upfront"]
	var cost1: Dictionary = Rules.next_cost(next2.to_opening(), inputs, "market")["upfront"] if next2 != null else {}
	_check(not cost1.is_empty() and int(cost1["coin"]) > int(cost0["coin"]), "the next Market costs more (tiered like the other kinds)")
	_eq(Rules.kind_view(town.to_opening(), inputs, "market")["job"], Rules.NO_JOB, "a Market has no job places and no maintenance")


func _test_commission_and_imports() -> void:
	# Spring, 40 people: heating 4 Wood. 8 Wood in store, a Market needs 8 up front.
	var town := Town.make_p13_opening()
	town.stocks["wood"] = 8
	town.assignments = {"food": 10, "stone": 2, "wood": 0}
	var inputs: Dictionary = town.fixture_inputs
	var commission := {Rules.COMMISSION_PREFIX + "kind": "market", Rules.COMMISSION_PREFIX + "priority": "high"}
	var errors: Array[String] = []
	var quotes := Market.quotes(15002, [], town.market_momentum)
	var without := Rules.simulate(town.to_opening(), inputs, _plan(town, commission), errors, _mods(100, "closed"), quotes)
	var with_edits := commission.duplicate()
	with_edits.merge(_order("wood", "import", 0, 12))
	var traded := Rules.simulate(town.to_opening(), inputs, _plan(town, with_edits), errors, _mods(100, "closed"), quotes)
	_check(not without.is_empty() and not traded.is_empty(), "both months simulate: %s" % [errors])
	if without.is_empty() or traded.is_empty():
		return
	_eq(without["commission"]["status"], Rules.STATUS_BLOCKED, "without trade the heating takes the Wood and the Market is blocked")
	var e: Dictionary = traded["market"]["entries"]["wood"]
	_eq([e["wanted"], e["filled"], traded["market"]["budget"]], [4, 4, 25], "import toward the protected heating need above the up-front cost")
	_check(traded["commission"]["status"] != Rules.STATUS_BLOCKED and int(traded["needs"]["heating"]["unmet"]) == 0,
		"imported Wood heats the homes, so the town's own Wood pays the Market")
	_eq(Rules.imported_left("wood", {"wood": 15}, {"wood": {"market_bought": 10}}, {"wood": 18}), 7, "unused imports are counted first-out")
	_eq(Rules.imported_left("wood", {"wood": 15}, {"wood": {"market_bought": 10}}, {}), 0, "before the import step nothing is imported")
	for r in Rules.RESOURCE_IDS:
		_eq(Rules.ledger_identity(traded["ledger"][r]), int(traded["ledger"][r]["closing"]), r + ": opening + production + imports - uses - exports - overflow")


func _test_month_parity() -> void:
	var slot := Slot.open_p13("normal", 0, 1, Legacy.empty_ranks())
	var errors: Array[String] = []
	var plan: Variant = Month.open_plan(slot, errors)
	plan.apply_edits(_order("food", "import", 40, 12, "high", 20), errors)
	plan.apply_edits(_order("wood", "export", 10, 6, "low", 3), errors)
	var lines := PackedStringArray()
	var next: Variant = Replay.seal(slot, plan, Codec.new("normal"), lines, errors)
	_check(next != null, "forecast equals Seal, draws nothing, identities hold: %s" % [errors])
	if next == null:
		return
	var row: Dictionary = next.chronicle.back()
	_check(row.has("trade") and int(row["trade"]["used"]) <= int(row["trade"]["capacity"]), "the Chronicle row carries the trade actuals")
	var encode_errors: Array[String] = []
	var outcome := Month.resolve(slot, plan.freeze()).get_outcome()
	var text: String = Codec.new("normal").encode(next, outcome, encode_errors)
	var back: Variant = Codec.new("normal").decode(text)
	_check(back != null and back.is_valid() and back.get_state().to_text() == next.to_text(), "the sealed month round-trips through the codec")


func _test_standing_orders() -> void:
	var slot := Slot.open_p13("normal", 0, 1, Legacy.empty_ranks())
	var errors: Array[String] = []
	var plan: Variant = Month.open_plan(slot, errors)
	plan.apply_edits(_order("stone", "export", 15, 4, "low", 5), errors)
	var orders: Dictionary = plan.get_orders()
	var step := Month.resolve(slot, plan.freeze())
	_check(step.is_ok(), "seal with a standing order")
	if not step.is_ok():
		return
	var next: Variant = step.get_state()
	_eq(next.town.market_orders, orders, "the sealed orders are the next month's committed orders")
	var reopened: Variant = Month.open_plan(next, errors)
	_eq(reopened.get_orders(), orders, "a new plan opens from the standing orders")
	reopened.apply_edits(_order("stone", "off", 15, 4, "low", 5), errors)
	_check(reopened.reset_subpage(Rules.SUBPAGE_MARKET, errors) and reopened.get_orders() == orders, "Reset orders restores the standing orders")
	_eq(next.rng.get_draw_count(), slot.rng.get_draw_count() + 1, "one political roll; trade adds no draw")


func _test_no_trade_identity() -> void:
	for name in ["adaptive", "naive", "taxfarm_closed", "max_legacy"]:
		var errors: Array[String] = []
		var result := Replay.identity(12, errors, name)
		_check(errors.is_empty() and int(result.get("months", 0)) >= 1, "%s: P13 with every order off is P12 month for month: %s" % [name, errors])


func _test_trade_challenge() -> void:
	var errors: Array[String] = []
	var lines := PackedStringArray()
	var route := Replay.trade_route(lines, errors)
	_eq([route.get("status", ""), route.get("sold", -1), route.get("months", -1)], ["complete", 22, 2],
		"the documented route completes with 22 Wood sold: %s" % [errors])
	_eq(route.get("stocks", []).size(), 2, "two sealed months")
	if route.get("stocks", []).size() == 2:
		_eq([route["stocks"][0][0], route["stocks"][0][1], route["stocks"][1][0], route["stocks"][1][1]], [4, 114, 0, 120],
			"July Food 4 Wood 114, August Food 0 Wood 120")
	for edits in [{}, _order("wood", "export", 100, 12), _order("food", "import", 0, 12)]:
		var slot: Variant = Slot.open_p13("trade", 0, 1, Legacy.empty_ranks())
		for i in Slot.TRADE_MONTHS:
			if slot.is_finished():
				break
			var plan: Variant = Month.open_plan(slot, errors)
			if i == 0 and not edits.is_empty():
				plan.apply_edits(edits, errors)
			var step := Month.resolve(slot, plan.freeze())
			if not step.is_ok():
				break
			slot = step.get_state()
		_eq(slot.status, "failed", "a partial route fails (%s)" % [edits.keys()])


func _test_long_runs() -> void:
	for name in Strategy.MARKET_NAMES:
		var slot: Variant = Slot.open_p13("normal", 0, 1, Legacy.empty_ranks())
		var errors: Array[String] = []
		var lines := PackedStringArray()
		var traded := 0
		var months := 0
		for i in 36:
			if slot.is_finished():
				break
			var plan: Variant = Strategy.plan_for(name, slot)
			var next: Variant = Replay.seal(slot, plan, Codec.new("normal") if i % 12 == 11 else null, lines, errors)
			if next == null:
				break
			traded += int(next.chronicle.back()["trade"]["used"])
			slot = next
			months += 1
		_check(errors.is_empty(), "%s: %d months with every identity: %s" % [name, months, errors])
		_check(traded > 0, name + ": the strategy actually trades")
