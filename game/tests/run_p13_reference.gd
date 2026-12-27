extends SceneTree
## Prints, from the real P13 functions, the lines of the independent Python
## reference tests/reference/p13_market_reference.py: quotes (P13Market.
## quote_of and quotes), price bounds, momentum, capacity, Coin rounding, the
## synthetic import/export fixtures through P13Market.run_imports and
## run_exports (households take their protected claim in between, exactly as
## the fixture scaffold of the reference), and the Trade challenge route
## sealed through the real P13 resolver. The last line is the SHA-256 of the
## lines before it.
const Market := preload("res://domain/p13_market.gd")
const Town := preload("res://domain/p13_town.gd")
const Slot := preload("res://domain/p13_state.gd")
const Month := preload("res://domain/p13_month.gd")
const Climate := preload("res://domain/p6_climate.gd")
const Legacy := preload("res://domain/p11_legacy.gd")

const SEASONS: Array[String] = ["spring", "summer", "autumn", "winter"]
## The same literal as FIXTURES in the Python reference.
const FIXTURES := [
	{"name": "owner_import", "cap": 30,
	 "orders": {"food": ["import", 10, 20, "normal", 0], "stone": ["off", 10, 12, "normal", 0], "wood": ["off", 20, 12, "normal", 0]},
	 "quotes": {"food": [10, 6, 12, 14], "stone": [12, 7, 12, 10], "wood": [8, 5, 16, 16]},
	 "available": {"coin": 100, "food": 35, "stone": 0, "wood": 0}, "protected": {"food": 45, "stone": 0, "wood": 0},
	 "required": {"food": 45, "stone": 0, "wood": 0}, "pending": {"coin": 0, "food": 0, "stone": 0, "wood": 0},
	 "storage": {"food": 150, "stone": 120, "wood": 120}},
	{"name": "owner_partial", "cap": 30,
	 "orders": {"food": ["import", 10, 20, "normal", 0], "stone": ["off", 10, 12, "normal", 0], "wood": ["off", 20, 12, "normal", 0]},
	 "quotes": {"food": [10, 6, 9, 14], "stone": [12, 7, 12, 10], "wood": [8, 5, 16, 16]},
	 "available": {"coin": 100, "food": 35, "stone": 0, "wood": 0}, "protected": {"food": 45, "stone": 0, "wood": 0},
	 "required": {"food": 45, "stone": 0, "wood": 0}, "pending": {"coin": 0, "food": 0, "stone": 0, "wood": 0},
	 "storage": {"food": 150, "stone": 120, "wood": 120}},
	{"name": "capacity_shared", "cap": 20,
	 "orders": {"food": ["import", 0, 20, "normal", 0], "stone": ["off", 10, 12, "normal", 0], "wood": ["export", 100, 15, "normal", 0]},
	 "quotes": {"food": [10, 6, 18, 14], "stone": [12, 7, 12, 10], "wood": [8, 5, 16, 16]},
	 "available": {"coin": 100, "food": 33, "stone": 0, "wood": 112}, "protected": {"food": 45, "stone": 0, "wood": 0},
	 "required": {"food": 45, "stone": 0, "wood": 0}, "pending": {"coin": 0, "food": 0, "stone": 0, "wood": 0},
	 "storage": {"food": 150, "stone": 120, "wood": 120}},
	{"name": "afford_upfront", "cap": 60,
	 "orders": {"food": ["import", 30, 50, "normal", 0], "stone": ["off", 10, 12, "normal", 0], "wood": ["import", 8, 20, "normal", 0]},
	 "quotes": {"food": [16, 6, 40, 14], "stone": [12, 7, 12, 10], "wood": [8, 5, 16, 16]},
	 "available": {"coin": 20, "food": 10, "stone": 4, "wood": 10}, "protected": {"food": 18, "stone": 0, "wood": 0},
	 "required": {"food": 18, "stone": 0, "wood": 0}, "pending": {"coin": 10, "food": 0, "stone": 4, "wood": 6},
	 "storage": {"food": 150, "stone": 120, "wood": 120}},
	{"name": "priority", "cap": 10,
	 "orders": {"food": ["import", 20, 20, "normal", 0], "stone": ["off", 10, 12, "normal", 0], "wood": ["import", 0, 20, "high", 0]},
	 "quotes": {"food": [10, 6, 30, 30], "stone": [12, 7, 30, 30], "wood": [8, 5, 30, 30]},
	 "available": {"coin": 100, "food": 30, "stone": 0, "wood": 5}, "protected": {"food": 18, "stone": 0, "wood": 15},
	 "required": {"food": 18, "stone": 0, "wood": 15}, "pending": {"coin": 0, "food": 0, "stone": 0, "wood": 0},
	 "storage": {"food": 150, "stone": 120, "wood": 120}},
	{"name": "urgent_tiebreak", "cap": 15,
	 "orders": {"food": ["import", 20, 20, "normal", 0], "stone": ["import", 5, 20, "normal", 0], "wood": ["import", 0, 20, "normal", 0]},
	 "quotes": {"food": [10, 6, 30, 30], "stone": [12, 7, 30, 30], "wood": [8, 5, 30, 30]},
	 "available": {"coin": 100, "food": 30, "stone": 0, "wood": 5}, "protected": {"food": 18, "stone": 0, "wood": 15},
	 "required": {"food": 18, "stone": 0, "wood": 15}, "pending": {"coin": 0, "food": 0, "stone": 0, "wood": 0},
	 "storage": {"food": 150, "stone": 120, "wood": 120}},
	{"name": "price_cap_floor", "cap": 40,
	 "orders": {"food": ["import", 10, 20, "normal", 15], "stone": ["export", 10, 12, "low", 6], "wood": ["export", 20, 30, "normal", 5]},
	 "quotes": {"food": [16, 6, 30, 30], "stone": [12, 7, 30, 10], "wood": [8, 4, 30, 30]},
	 "available": {"coin": 100, "food": 10, "stone": 40, "wood": 50}, "protected": {"food": 18, "stone": 0, "wood": 0},
	 "required": {"food": 18, "stone": 0, "wood": 0}, "pending": {"coin": 0, "food": 0, "stone": 0, "wood": 0},
	 "storage": {"food": 150, "stone": 120, "wood": 120}},
	{"name": "no_orders", "cap": 12,
	 "orders": {"food": ["off", 20, 12, "normal", 0], "stone": ["off", 10, 12, "normal", 0], "wood": ["off", 20, 12, "normal", 0]},
	 "quotes": {"food": [10, 6, 30, 30], "stone": [12, 7, 30, 30], "wood": [8, 5, 30, 30]},
	 "available": {"coin": 50, "food": 20, "stone": 5, "wood": 30}, "protected": {"food": 18, "stone": 0, "wood": 6},
	 "required": {"food": 18, "stone": 0, "wood": 6}, "pending": {"coin": 0, "food": 0, "stone": 0, "wood": 0},
	 "storage": {"food": 150, "stone": 120, "wood": 120}},
	{"name": "households_short", "cap": 20,
	 "orders": {"food": ["export", 5, 10, "normal", 0], "stone": ["off", 10, 12, "normal", 0], "wood": ["export", 0, 10, "normal", 0]},
	 "quotes": {"food": [10, 6, 30, 30], "stone": [12, 7, 30, 30], "wood": [8, 5, 30, 30]},
	 "available": {"coin": 0, "food": 40, "stone": 0, "wood": 3}, "protected": {"food": 18, "stone": 0, "wood": 5},
	 "required": {"food": 24, "stone": 0, "wood": 5}, "pending": {"coin": 0, "food": 0, "stone": 0, "wood": 0},
	 "storage": {"food": 150, "stone": 120, "wood": 120}},
	{"name": "room", "cap": 30,
	 "orders": {"food": ["import", 60, 30, "normal", 0], "stone": ["off", 10, 12, "normal", 0], "wood": ["off", 20, 12, "normal", 0]},
	 "quotes": {"food": [10, 6, 30, 30], "stone": [12, 7, 30, 30], "wood": [8, 5, 30, 30]},
	 "available": {"coin": 100, "food": 40, "stone": 0, "wood": 0}, "protected": {"food": 5, "stone": 0, "wood": 0},
	 "required": {"food": 5, "stone": 0, "wood": 0}, "pending": {"coin": 0, "food": 0, "stone": 0, "wood": 0},
	 "storage": {"food": 50, "stone": 120, "wood": 120}},
	{"name": "stone_limit", "cap": 30,
	 "orders": {"food": ["off", 20, 12, "normal", 0], "stone": ["import", 30, 4, "normal", 0], "wood": ["off", 20, 12, "normal", 0]},
	 "quotes": {"food": [10, 6, 30, 30], "stone": [12, 7, 30, 30], "wood": [8, 5, 30, 30]},
	 "available": {"coin": 100, "food": 0, "stone": 10, "wood": 0}, "protected": {"food": 0, "stone": 0, "wood": 0},
	 "required": {"food": 0, "stone": 0, "wood": 0}, "pending": {"coin": 0, "food": 0, "stone": 0, "wood": 0},
	 "storage": {"food": 150, "stone": 120, "wood": 120}},
]


func _initialize() -> void:
	var lines := PackedStringArray()
	var kepts := [100, 65, 45, 40, 30, 25, 20, 9]
	var moments := [-120, -61, -60, -13, -1, 0, 1, 7, 12, 13, 40, 61, 120]
	for good in Market.GOODS:
		for season in SEASONS:
			for kept in (kepts if Market.CRISIS_OF.has(good) else [100]):
				for m in moments:
					var q := Market.quote_of(good, season, kept, m)
					lines.append("quote %s %s %d %d %d %d %d %d" % [good, season, kept, m, q["buy"], q["sell"], q["supply"], q["demand"]])
	var checked := 0
	for good in Market.GOODS:
		for season in SEASONS:
			var range_kept: Array = range(5, 101) if Market.CRISIS_OF.has(good) else [100]
			for kept in range_kept:
				for m in range(-Market.MOMENTUM_MAX, Market.MOMENTUM_MAX + 1):
					var q := Market.quote_of(good, season, kept, m)
					var buy: int = q["buy"]
					var sell: int = q["sell"]
					if buy >= int(Market.BUY_MIN[good]) and buy <= int(Market.BUY_MAX[good]) and sell >= int(Market.SELL_MIN[good]) \
							and sell <= int(Market.SELL_MAX[good]) and sell < buy and int(q["supply"]) >= 0 and int(q["supply"]) <= 30 \
							and int(q["demand"]) >= 0 and int(q["demand"]) <= 30:
						checked += 1
		lines.append("bounds %s %d min_buy=%d max_sell=%d" % [good, checked, Market.BUY_MIN[good], Market.SELL_MAX[good]])
	for index in [15002, 15006, 15042, 15043, 15045, 15071, 15120]:
		for crisis_set in [[], [["drought", "severe"]], [["storms", "extreme"]], [["drought", "moderate"], ["storms", "severe"]]]:
			var crises := []
			var labels := PackedStringArray()
			for c in crisis_set:
				crises.append({"duration": 3, "high": 6, "kind": c[0], "low": 3, "severity": c[1], "started": index})
				labels.append("%s_%s" % [c[0], c[1]])
			var momentum := {"food": 30, "stone": -50, "wood": 0}
			var quotes := Market.quotes(index, crises, momentum)
			var parts := PackedStringArray()
			for good in Market.GOODS:
				var q: Dictionary = quotes[good]
				parts.append("%s=%d/%d/%d/%d" % [good, q["buy"], q["sell"], q["supply"], q["demand"]])
			lines.append("month %d %s %s %s" % [index, Climate.season_kind(Climate.season_index(index)), ",".join(labels) if not labels.is_empty() else "none",
				" ".join(parts)])
	for series in [[[12, 0], [12, 0], [0, 0], [0, 0], [0, 0]], [[0, 12], [0, 12], [0, 10], [0, 0], [0, 0], [0, 0]], [[120, 0], [120, 0], [0, 0]],
			[[0, 1], [1, 0], [0, 1], [0, 0]]]:
		var momentum := Market.zero_momentum()
		var trail := PackedStringArray()
		var pairs := PackedStringArray()
		for s in series:
			momentum = Market.momentum_after(momentum, {"food": s[0], "stone": 0, "wood": 0}, {"food": s[1], "stone": 0, "wood": 0})
			trail.append(str(momentum["food"]))
			pairs.append("%d/%d" % [s[0], s[1]])
		lines.append("momentum %s -> %s" % [" ".join(pairs), " ".join(trail)])
	var inputs := Town.p13_inputs()
	for markets in 5:
		lines.append("capacity %d %d" % [markets, Market.capacity(inputs, {"market": markets})])
	for units in [0, 1, 2, 3, 7, 12, 13]:
		for price in [6, 7, 8, 16, 30]:
			lines.append("money %d %d cost=%d proceeds=%d afford=%d" % [units, price, Market.cost_of(units, price), Market.proceeds_of(units, price),
				Market.affordable(units * 3, price)])
	for fx in FIXTURES:
		lines.append_array(_fixture(fx))
	lines.append_array(_trade())
	for line in lines:
		print(line)
	print("\n".join(lines).sha256_text())
	quit(0)


func _fixture(fx: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	var orders := {}
	var quotes := {}
	for good in Market.GOODS:
		var o: Array = fx["orders"][good]
		orders[good] = {"side": o[0], "reserve": o[1], "limit": o[2], "priority": o[3], "price": o[4]}
		var q: Array = fx["quotes"][good]
		quotes[good] = {"buy": q[0], "sell": q[1], "supply": q[2], "demand": q[3]}
	var available: Dictionary = (fx["available"] as Dictionary).duplicate()
	var unreserved := available.duplicate()
	var ledger := {"coin": {"market_paid": 0, "market_earned": 0}}
	for good in Market.GOODS:
		ledger[good] = {"market_bought": 0, "market_sold": 0}
	var protected: Dictionary = (fx["protected"] as Dictionary).duplicate()
	var imports := Market.run_imports(orders, quotes, protected, (fx["pending"] as Dictionary).duplicate(), (fx["storage"] as Dictionary).duplicate(),
		fx["cap"], available, unreserved, ledger)
	var unmet := {"food": 0, "stone": 0, "wood": 0}
	for good in ["food", "wood"]:
		var took: int = mini(int(protected[good]), int(available[good]))
		available[good] -= took
		unmet[good] = int(fx["required"][good]) - took
	var exports := Market.run_exports(orders, quotes, unmet, int(fx["cap"]) - int(imports["used"]), available, ledger, imports["entries"])
	for good in Market.ORDER_GOODS:
		var e: Dictionary = imports["entries"][good]
		var reasons := "+".join(PackedStringArray(e["reasons"]))
		out.append("fx %s %s %s wanted=%d filled=%d coin=%d short=%d reasons=%s" % [fx["name"], good, e["side"], e["wanted"], e["filled"], e["coin"],
			e["short"], reasons if not reasons.is_empty() else "-"])
	var used: int = int(imports["used"]) + int(exports["used"])
	var iseq := ",".join(PackedStringArray(imports["order"]))
	var eseq := ",".join(PackedStringArray(exports["order"]))
	out.append("fx %s total budget=%d used=%d left=%d paid=%d earned=%d imports=%s exports=%s coin=%d food=%d stone=%d wood=%d unmet_food=%d unmet_wood=%d" % [
		fx["name"], imports["budget"], used, int(fx["cap"]) - used, imports["spent"], exports["earned"], iseq if not iseq.is_empty() else "-",
		eseq if not eseq.is_empty() else "-", available["coin"], available["food"], available["stone"], available["wood"], unmet["food"], unmet["wood"]])
	return out


## The Trade route sealed through the real resolver (P13Month.resolve).
func _trade() -> PackedStringArray:
	var out := PackedStringArray()
	var slot: Variant = Slot.open_p13("trade", 0, 1, Legacy.empty_ranks())
	for i in Slot.TRADE_MONTHS:
		var errors: Array[String] = []
		var plan: Variant = Month.open_plan(slot, errors)
		if plan == null:
			out.append("trade error %s" % [errors])
			return out
		if i == 0 and not plan.apply_edits({"trade_food_side": "import", "trade_food_reserve": 0, "trade_food_limit": 12,
				"trade_wood_side": "export", "trade_wood_reserve": 100, "trade_wood_limit": 12}, errors):
			out.append("trade error %s" % [errors])
			return out
		var index: int = slot.month_index()
		var step := Month.resolve(slot, plan.freeze())
		if not step.is_ok():
			out.append("trade error %s" % [step.get_errors()])
			return out
		var record: Dictionary = step.get_outcome()["record"]
		var m: Dictionary = record["market"]
		var qf: Dictionary = m["quotes"]["food"]
		var qw: Dictionary = m["quotes"]["wood"]
		out.append("trade month %d %s quote_food=%d/%d/%d/%d quote_wood=%d/%d/%d/%d food_bought=%d paid=%d wood_sold=%d earned=%d food=%d wood=%d unmet_food=%d unmet_heating=%d" % [
			i + 1, Climate.season_kind(Climate.season_index(index)), qf["buy"], qf["sell"], qf["supply"], qf["demand"], qw["buy"], qw["sell"],
			qw["supply"], qw["demand"], m["bought"]["food"], m["paid"], m["sold"]["wood"], m["earned"], record["ledger"]["food"]["closing"],
			record["ledger"]["wood"]["closing"], record["needs"]["food"]["unmet"], record["needs"]["heating"]["unmet"]])
		slot = step.get_state()
		if slot.is_finished():
			break
	out.append("trade status %s sold=%d" % [slot.status, slot.objective.get("sold", 0)])
	return out
