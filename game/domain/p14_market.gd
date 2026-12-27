class_name P14Market
extends RefCounted
## P14 Planks at the Regional Market (owner-approved P14 packet, 0.14.0): the
## standing Plank order, the monthly Plank quote and the two trade steps over
## all four traded goods (Food, Stone, Wood and Planks) that P14Rules.simulate
## calls. Pure and deterministic: no RNG, no storage, no UI.
## docs/P14_PRODUCTION_MARKET_UPGRADES.md is the player-facing statement of
## the same rules; every Plank coefficient here is PROVISIONAL.
##
## The Food, Stone and Wood orders, quotes and momentum are P13Market's,
## unchanged. Planks add one more order of the same shape (side, reserve,
## limit, priority, price; choice ids trade_planks_<field>), one quote by
## P13Market's formula with the Plank tables below (storms make timber
## scarce, as for Wood), and one signed momentum with P13's decay.
##
## run_imports / run_exports are P13Market.run_imports / run_exports over
## TRADE_GOODS: the same steps, reasons, rounding, priorities and tie-break,
## with Planks last in the fixed order (food, wood, stone, planks) and no
## household claim on Planks. With the Plank order off the Food, Stone and
## Wood entries, order, Coin and capacity are exactly P13's.
##
## Wood export floor. While at least one Sawmill stands at the opening, the
## Wood export keeps max(its own reserve, the milling reserve), so Wood
## protected from the mill is never sold either. With no Sawmill nothing
## changes.
const P3 := preload("res://domain/p3_rules.gd")
const Market := preload("res://domain/p13_market.gd")
const Wire := preload("res://domain/p4_wire.gd")
const Climate := preload("res://domain/p6_climate.gd")

const RULES_ID := "p14_planks_v1"
const PLANKS := "planks"
const TRADE_GOODS: Array[String] = ["food", "planks", "stone", "wood"]
## Fixed tie-break inside a priority: P13's order, then Planks.
const ORDER_GOODS: Array[String] = ["food", "wood", "stone", "planks"]
const CRISIS := "storms"

const BASE_BUY := 16
const BASE_SELL := 9
const BUY_MIN := 12
const BUY_MAX := 36
const SELL_MIN := 6
const SELL_MAX := 11
const PRICE_SEASON_PCT := {"spring": 105, "summer": 100, "autumn": 95, "winter": 110}
const SUPPLY_BASE := 10
const SUPPLY_SEASON_PCT := {"spring": 100, "summer": 110, "autumn": 100, "winter": 70}
const DEMAND_BASE := 10
const DEMAND_SEASON_PCT := {"spring": 120, "summer": 110, "autumn": 90, "winter": 70}
const DEFAULT_RESERVE := 10


# --- The Plank order ------------------------------------------------------------------

static func choice_id(field: String) -> String:
	return Market.choice_id(PLANKS, field)


static func choice_ids() -> Array[String]:
	var ids: Array[String] = []
	for field in Market.FIELDS:
		ids.append(choice_id(field))
	ids.sort()
	return ids


## The field of a Plank order choice id, or "".
static func parse_choice(id: Variant) -> String:
	if typeof(id) != TYPE_STRING or not (id as String).begins_with(Market.CHOICE_PREFIX + PLANKS + "_"):
		return ""
	var field: String = (id as String).substr((Market.CHOICE_PREFIX + PLANKS + "_").length())
	return field if Market.FIELDS.has(field) else ""


static func default_order() -> Dictionary:
	return {"limit": Market.DEFAULT_LIMIT, "price": 0, "priority": "normal", "reserve": DEFAULT_RESERVE, "side": "off"}


static func validate_order(order: Variant) -> Array[String]:
	var errors: Array[String] = []
	if typeof(Wire.to_wire(order, Market.order_schema(), "plank_order", errors)) == TYPE_NIL:
		return errors
	for field in Market.FIELDS:
		if not Market.is_valid_field(field, order[field]):
			errors.append("plank_order.%s: out of range" % field)
	return errors


static func choices_of(order: Dictionary) -> Dictionary:
	var values := {}
	for field in Market.FIELDS:
		values[choice_id(field)] = order[field]
	return values


static func order_from_choices(choices: Dictionary) -> Dictionary:
	var order := {}
	for field in Market.FIELDS:
		order[field] = choices[choice_id(field)]
	return order


## The four orders {food, planks, stone, wood} the trade steps read.
static func all_orders(orders: Dictionary, plank_order: Dictionary) -> Dictionary:
	var out: Dictionary = orders.duplicate(true)
	out[PLANKS] = plank_order.duplicate()
	return out


# --- Momentum and quote --------------------------------------------------------------------

static func validate_momentum(momentum: Variant) -> Array[String]:
	var errors: Array[String] = []
	if typeof(momentum) != TYPE_INT or absi(int(momentum)) > Market.MOMENTUM_MAX:
		errors.append("plank_momentum: out of range")
	return errors


static func momentum_after(momentum: int, bought: int, sold: int) -> int:
	return clampi(Market.decayed(momentum) + bought - sold, -Market.MOMENTUM_MAX, Market.MOMENTUM_MAX)


## P13Market.quote_of's formula with the Plank tables.
@warning_ignore("integer_division")
static func plank_quote(season: String, kept: int, momentum: int) -> Dictionary:
	var season_pct: int = PRICE_SEASON_PCT[season]
	var crisis_pct: int = mini(Market.CRISIS_PCT_MAX, 100 + (100 - kept))
	var hist := Market.history_pct(momentum)
	var pct: int = season_pct * crisis_pct * hist / 10000
	var buy: int = clampi(P3.ceil_div(BASE_BUY * pct, 100), BUY_MIN, BUY_MAX)
	var sell: int = clampi(BASE_SELL * pct / 100, SELL_MIN, SELL_MAX)
	var supply: int = maxi(0, SUPPLY_BASE * int(SUPPLY_SEASON_PCT[season]) / 100 * kept / 100 - maxi(0, momentum) / Market.AVAILABILITY_DIVISOR)
	var demand: int = maxi(0, DEMAND_BASE * int(DEMAND_SEASON_PCT[season]) / 100 - maxi(0, -momentum) / Market.AVAILABILITY_DIVISOR)
	var factors := [season]
	if kept < 100:
		factors.append(CRISIS)
	if momentum > 0:
		factors.append("imports")
	elif momentum < 0:
		factors.append("exports")
	return {"buy": buy, "crisis_pct": crisis_pct, "demand": demand, "factors": factors, "history_pct": hist, "momentum": momentum, "pct": pct,
		"season_pct": season_pct, "sell": sell, "supply": supply}


## The open month's Plank quote (locked like P13's quotes: month index, the
## active storms and the Plank momentum; no draw).
static func quote(index: int, crises: Array, momentum: int) -> Dictionary:
	var season := Climate.season_kind(Climate.season_index(index))
	return plank_quote(season, Market.kept_pct("wood", crises), momentum)


static func validate_quote(q: Variant) -> Array[String]:
	var errors: Array[String] = []
	if typeof(q) != TYPE_DICTIONARY:
		errors.append("market: a Plank quote is required")
		return errors
	for key in ["buy", "sell", "supply", "demand"]:
		if typeof((q as Dictionary).get(key)) != TYPE_INT or int(q[key]) < 0:
			errors.append("market: planks %s out of range" % key)
			return errors
	if int(q["buy"]) < BUY_MIN or int(q["buy"]) > BUY_MAX or int(q["sell"]) < SELL_MIN or int(q["sell"]) > SELL_MAX or int(q["sell"]) >= int(q["buy"]) \
			or int(q["supply"]) > Market.CAPACITY_MAX or int(q["demand"]) > Market.CAPACITY_MAX:
		errors.append("market: planks quote outside its bounds")
	return errors


# --- The two trade steps over four goods ------------------------------------------------------

## P13Market.sequence over ORDER_GOODS.
static func sequence(orders: Dictionary, side: String, urgent: Dictionary) -> Array:
	var entries := []
	for i in ORDER_GOODS.size():
		var good: String = ORDER_GOODS[i]
		if orders[good]["side"] == side:
			entries.append([Market.PRIORITIES.find(orders[good]["priority"]), 0 if urgent.get(good, false) else 1, i, good])
	entries.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and (a[1] < b[1] or (a[1] == b[1] and a[2] < b[2]))))
	var out := []
	for e in entries:
		out.append(e[3])
	return out


## P13Market.run_imports over TRADE_GOODS (orders, quotes, storage and the
## working dictionaries hold a "planks" entry; Planks have no household claim).
static func run_imports(orders: Dictionary, quotes_now: Dictionary, protected: Dictionary, pending: Dictionary, storage: Dictionary,
		cap: int, available: Dictionary, unreserved: Dictionary, ledger: Dictionary) -> Dictionary:
	var budget: int = maxi(0, int(available["coin"]) - int(pending.get("coin", 0)))
	var urgent := {}
	var entries := {}
	for good in TRADE_GOODS:
		var order: Dictionary = orders[good]
		var e := Market._entry(good, order, quotes_now[good])
		if order["side"] == "import":
			var measured: int = int(available[good]) - int(pending.get(good, 0))
			e["protected"] = protected.get(good, 0)
			e["measured"] = measured
			e["stock"] = available[good]
			e["wanted"] = maxi(0, int(e["protected"]) + int(order["reserve"]) - measured)
			e["urgent"] = measured < int(e["protected"])
			urgent[good] = e["urgent"]
		entries[good] = e
	var left := cap
	var spent := 0
	var order_seq := sequence(orders, "import", urgent)
	for good in order_seq:
		var e: Dictionary = entries[good]
		var q: Dictionary = quotes_now[good]
		var buy: int = q["buy"]
		var reasons := []
		var n: int = e["wanted"]
		if n == 0:
			reasons.append("reserve_met")
		if n > 0 and int(e["price"]) > 0 and buy > int(e["price"]):
			n = 0
			reasons.append("price_cap")
		if n > int(e["limit"]):
			n = e["limit"]
			reasons.append("limit")
		if n > int(q["supply"]):
			n = q["supply"]
			reasons.append("supply")
		if n > left:
			n = left
			reasons.append("capacity")
		var room: int = maxi(0, int(storage[good]) + int(e["protected"]) - int(available[good]))
		if n > room:
			n = room
			reasons.append("room")
		var afford := Market.affordable(budget - spent, buy)
		if n > afford:
			n = afford
			reasons.append("coin")
		var cost := Market.cost_of(n, buy)
		left -= n
		spent += cost
		available[good] += n
		unreserved[good] += n
		available["coin"] -= cost
		ledger[good]["market_bought"] += n
		ledger["coin"]["market_paid"] += cost
		e["filled"] = n
		e["coin"] = cost
		e["short"] = int(e["wanted"]) - n
		e["reasons"] = reasons
	for good in TRADE_GOODS:
		if orders[good]["side"] == "off":
			entries[good]["reasons"] = ["off"]
	return {"budget": budget, "entries": entries, "order": order_seq, "spent": spent, "used": cap - left}


## P13Market.run_exports over TRADE_GOODS; floors {good: reserve} replace an
## export order's reserve when larger (the milling reserve for Wood).
static func run_exports(orders: Dictionary, quotes_now: Dictionary, needs_unmet: Dictionary, cap_left: int, available: Dictionary,
		ledger: Dictionary, entries: Dictionary, floors: Dictionary) -> Dictionary:
	var left := cap_left
	var earned := 0
	var order_seq := sequence(orders, "export", {})
	for good in order_seq:
		var e: Dictionary = entries[good]
		var q: Dictionary = quotes_now[good]
		var sell: int = q["sell"]
		var reasons := []
		if int(floors.get(good, 0)) > int(e["reserve"]):
			e["reserve"] = int(floors[good])
			e["milling_floor"] = true
		e["stock"] = available[good]
		var n: int = maxi(0, int(available[good]) - int(e["reserve"]))
		e["wanted"] = n
		if int(needs_unmet.get(good, 0)) > 0:
			n = 0
			reasons.append("households")
		elif n == 0:
			reasons.append("surplus")
		if n > 0 and int(e["price"]) > 0 and sell < int(e["price"]):
			n = 0
			reasons.append("price_floor")
		if n > int(e["limit"]):
			n = e["limit"]
			reasons.append("limit")
		if n > int(q["demand"]):
			n = q["demand"]
			reasons.append("demand")
		if n > left:
			n = left
			reasons.append("capacity")
		var proceeds := Market.proceeds_of(n, sell)
		left -= n
		earned += proceeds
		available[good] -= n
		available["coin"] += proceeds
		ledger[good]["market_sold"] += n
		ledger["coin"]["market_earned"] += proceeds
		e["filled"] = n
		e["coin"] = proceeds
		e["short"] = int(e["wanted"]) - n
		e["reasons"] = reasons
	return {"earned": earned, "order": order_seq, "used": cap_left - left}
