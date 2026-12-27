class_name P13Market
extends RefCounted
## P13 Regional Market (owner-approved P13 packet, 0.13.0): standing trade
## orders, monthly quotes, shared trade capacity and the two allocation steps
## P13Rules.simulate calls. Pure and deterministic: no RNG, no storage, no
## UI. docs/P13_REGIONAL_MARKET.md is the player-facing statement of the same
## rules; every coefficient here is PROVISIONAL.
##
## Orders. One standing order per stored good (food, stone, wood):
##   side      off | import (buy toward the reserve) | export (sell above it)
##   reserve   the stock to keep (import target above the protected household
##             need; export floor)
##   limit     at most this many units a month
##   priority  high | normal | low
##   price     tenths of Coin per unit; 0 = any price. Import: the highest buy
##             price accepted; export: the lowest sell price accepted.
## One side per good, so the same good is never bought and sold in a month.
## Orders are standing choices (like job assignments): the plan opens with the
## committed orders, edits are free and the sealed orders carry over.
##
## Quotes (tenths of Coin per unit), fixed for the open month from the month
## index (season), the active crises and the town's trade momentum; no draw:
##   pct   = season % x crisis % x history % / 10000
##   buy   = clamp(ceil(BASE_BUY x pct / 100), BUY_MIN, BUY_MAX)
##   sell  = clamp(floor(BASE_SELL x pct / 100), SELL_MIN, SELL_MAX)
## SELL_MAX < BUY_MIN for every good, so buy > sell always and no round trip
## (in one month or across months) can make Coin.
##   crisis %   drought (food) and storms (wood): 100 + (100 - kept output %),
##              at most 200; supply x kept % / 100
##   history %  100 + clamp(momentum / 2, -20, +30) (toward zero)
##   supply     floor(SUPPLY_BASE x season % / 100) x kept % / 100
##              - max(0, momentum) / 6, at least 0
##   demand     floor(DEMAND_BASE x season % / 100) - max(0, -momentum) / 6
## Momentum per good: next = clamp(trunc(momentum x 2 / 3) + bought - sold,
## -120, 120), so sustained trade moves prices and availability and the
## effect decays by a third a month once trade stops.
##
## Capacity. One shared number of units for every import and export of the
## month: base_capacity + Markets built x capacity_bonus (from the opening
## buildings, so a Market finished this month counts from the next month).
##
## Imports (P13Rules: after production and the projects put ahead of
## households, before the household needs). For each import order:
##   protected = the household claim on the good this month (food: the need
##               capped by the ration stance; wood: the heating need; stone 0)
##   measured  = stock now - the up-front cost of a planned commission that
##               has not been paid yet
##   wanted    = max(0, protected + reserve - measured)
## Orders run by priority (high, normal, low), within a priority the goods
## whose household claim is not yet covered (urgent) first, then the fixed
## order food, wood, stone. Each order fills
##   min(wanted, limit, supply, capacity left, store room, affordable)
## (0 when the buy quote is above its price); affordable = floor(budget x 10 /
## buy) from the Coin left after the commission's up-front Coin (no taxes, no
## sale proceeds, no credit). Cost = ceil(filled x buy / 10).
## Exports (after every household, project and housing step, before taxes
## and the closing store cap). For each export order by priority, then food,
## wood, stone:
##   surplus = max(0, stock now - reserve); none when the good's household
##   need is short this month (a household good is never sold while
##   households go without it)
##   filled  = min(surplus, limit, demand, capacity left) (0 when the sell
##   quote is below its price); proceeds = floor(filled x sell / 10).
## Imports always run before exports and share the capacity.
const P3 := preload("res://domain/p3_rules.gd")
const P8 := preload("res://domain/p8_crises.gd")
const Crises := preload("res://domain/p12_crises.gd")
const Climate := preload("res://domain/p6_climate.gd")
const Wire := preload("res://domain/p4_wire.gd")

const RULES_ID := "p13_market_v1"
const GOODS: Array[String] = ["food", "stone", "wood"]
## Fixed tie-break of orders inside a priority (household goods first).
const ORDER_GOODS: Array[String] = ["food", "wood", "stone"]
const SIDES: Array[String] = ["off", "import", "export"]
const PRIORITIES: Array[String] = ["high", "normal", "low"]
const FIELDS: Array[String] = ["limit", "price", "priority", "reserve", "side"]
const CHOICE_PREFIX := "trade_"
const SUBPAGE := "market"
const HOUSEHOLD_NEED := {"food": "food", "wood": "heating"}

const RESERVE_MAX := 100000
const LIMIT_MAX := 1000
const PRICE_MAX := 999
const MOMENTUM_MAX := 120
const MOMENTUM_KEEP_NUM := 2
const MOMENTUM_KEEP_DEN := 3
const HISTORY_DIVISOR := 2
const HISTORY_MIN := -20
const HISTORY_MAX := 30
const AVAILABILITY_DIVISOR := 6
const CRISIS_PCT_MAX := 200
const TENTHS := 10
const CAPACITY_MAX := 100000

const BASE_BUY := {"food": 10, "stone": 12, "wood": 8}
const BASE_SELL := {"food": 6, "stone": 7, "wood": 5}
const BUY_MIN := {"food": 8, "stone": 10, "wood": 6}
const BUY_MAX := {"food": 30, "stone": 36, "wood": 24}
const SELL_MIN := {"food": 2, "stone": 3, "wood": 2}
const SELL_MAX := {"food": 7, "stone": 9, "wood": 5}
const PRICE_SEASON_PCT := {
	"food": {"spring": 110, "summer": 95, "autumn": 85, "winter": 115},
	"stone": {"spring": 100, "summer": 95, "autumn": 100, "winter": 110},
	"wood": {"spring": 95, "summer": 85, "autumn": 105, "winter": 125},
}
const SUPPLY_BASE := {"food": 18, "stone": 12, "wood": 16}
const SUPPLY_SEASON_PCT := {
	"food": {"spring": 90, "summer": 120, "autumn": 130, "winter": 70},
	"stone": {"spring": 100, "summer": 110, "autumn": 100, "winter": 80},
	"wood": {"spring": 110, "summer": 120, "autumn": 100, "winter": 70},
}
const DEMAND_BASE := {"food": 14, "stone": 10, "wood": 16}
const DEMAND_SEASON_PCT := {
	"food": {"spring": 110, "summer": 90, "autumn": 90, "winter": 110},
	"stone": {"spring": 110, "summer": 110, "autumn": 100, "winter": 80},
	"wood": {"spring": 90, "summer": 80, "autumn": 110, "winter": 130},
}
## The crisis that makes each good scarce and dear.
const CRISIS_OF := {"food": "drought", "wood": "storms"}

## Default standing orders: off, with a sensible reserve and limit ready.
const DEFAULT_RESERVE := {"food": 20, "stone": 10, "wood": 20}
const DEFAULT_LIMIT := 12

const SIDE_LABELS := {"off": "Off", "import": "Import", "export": "Export"}
const REASON_LABELS := {
	"off": "no order",
	"reserve_met": "the reserve is already met",
	"limit": "your monthly limit",
	"price_cap": "the buy price is above your maximum",
	"price_floor": "the sell price is below your minimum",
	"supply": "the market's supply",
	"demand": "the market's demand",
	"capacity": "trade capacity",
	"coin": "Coin left after up-front costs",
	"room": "store room",
	"surplus": "nothing above your reserve",
	"households": "households are short of it this month",
}
const FACTOR_LABELS := {
	"spring": "spring", "summer": "summer", "autumn": "autumn", "winter": "winter", "drought": "drought", "storms": "storms",
	"imports": "recent imports", "exports": "recent exports",
}


# --- Orders -------------------------------------------------------------------------

static func choice_id(good: String, field: String) -> String:
	return "%s%s_%s" % [CHOICE_PREFIX, good, field]


static func choice_ids() -> Array[String]:
	var ids: Array[String] = []
	for good in GOODS:
		for field in FIELDS:
			ids.append(choice_id(good, field))
	ids.sort()
	return ids


## [good, field] of a trade choice id, or [].
static func parse_choice(id: Variant) -> Array:
	if typeof(id) != TYPE_STRING or not (id as String).begins_with(CHOICE_PREFIX):
		return []
	var rest: String = (id as String).substr(CHOICE_PREFIX.length())
	for good in GOODS:
		if rest.begins_with(good + "_") and FIELDS.has(rest.substr(good.length() + 1)):
			return [good, rest.substr(good.length() + 1)]
	return []


static func is_valid_field(field: String, value: Variant) -> bool:
	match field:
		"side":
			return typeof(value) == TYPE_STRING and SIDES.has(value)
		"priority":
			return typeof(value) == TYPE_STRING and PRIORITIES.has(value)
		"reserve":
			return typeof(value) == TYPE_INT and value >= 0 and value <= RESERVE_MAX
		"limit":
			return typeof(value) == TYPE_INT and value >= 0 and value <= LIMIT_MAX
		"price":
			return typeof(value) == TYPE_INT and value >= 0 and value <= PRICE_MAX
	return false


static func order_schema() -> Dictionary:
	return {"limit": "nat", "price": "nat", "priority": "id", "reserve": "nat", "side": "id"}


static func orders_schema() -> Dictionary:
	var schema := {}
	for good in GOODS:
		schema[good] = order_schema()
	return schema


static func default_orders() -> Dictionary:
	var orders := {}
	for good in GOODS:
		orders[good] = {"limit": DEFAULT_LIMIT, "price": 0, "priority": "normal", "reserve": DEFAULT_RESERVE[good], "side": "off"}
	return orders


static func validate_orders(orders: Variant) -> Array[String]:
	var errors: Array[String] = []
	if typeof(Wire.to_wire(orders, orders_schema(), "market_orders", errors)) == TYPE_NIL:
		return errors
	for good in GOODS:
		for field in FIELDS:
			if not is_valid_field(field, orders[good][field]):
				errors.append("market_orders.%s.%s: out of range" % [good, field])
	return errors


## Choices of orders (choice id -> value).
static func choices_of(orders: Dictionary) -> Dictionary:
	var values := {}
	for good in GOODS:
		for field in FIELDS:
			values[choice_id(good, field)] = orders[good][field]
	return values


static func orders_from_choices(choices: Dictionary) -> Dictionary:
	var orders := {}
	for good in GOODS:
		var order := {}
		for field in FIELDS:
			order[field] = choices[choice_id(good, field)]
		orders[good] = order
	return orders


static func is_off(orders: Dictionary) -> bool:
	for good in GOODS:
		if orders[good]["side"] != "off":
			return false
	return true


# --- Momentum -----------------------------------------------------------------------

static func momentum_schema() -> Dictionary:
	return {"food": "int", "stone": "int", "wood": "int"}


static func zero_momentum() -> Dictionary:
	return {"food": 0, "stone": 0, "wood": 0}


static func validate_momentum(momentum: Variant) -> Array[String]:
	var errors: Array[String] = []
	if typeof(Wire.to_wire(momentum, momentum_schema(), "market_momentum", errors)) == TYPE_NIL:
		return errors
	for good in GOODS:
		if absi(int(momentum[good])) > MOMENTUM_MAX:
			errors.append("market_momentum.%s: above %d" % [good, MOMENTUM_MAX])
	return errors


## Truncating toward zero, the same for positive and negative momentum.
@warning_ignore("integer_division")
static func decayed(value: int) -> int:
	return value * MOMENTUM_KEEP_NUM / MOMENTUM_KEEP_DEN


static func momentum_after(momentum: Dictionary, bought: Dictionary, sold: Dictionary) -> Dictionary:
	var out := {}
	for good in GOODS:
		out[good] = clampi(decayed(int(momentum[good])) + int(bought[good]) - int(sold[good]), -MOMENTUM_MAX, MOMENTUM_MAX)
	return out


# --- Quotes -------------------------------------------------------------------------

## Kept output % of the crisis that makes good scarce (100 = none).
static func kept_pct(good: String, crises: Array) -> int:
	if not CRISIS_OF.has(good):
		return 100
	var crisis := P8.find_kind(crises, CRISIS_OF[good])
	return 100 if crisis.is_empty() else Crises.crisis_effect_pct(crisis)


@warning_ignore("integer_division")
static func history_pct(momentum: int) -> int:
	return 100 + clampi(momentum / HISTORY_DIVISOR, HISTORY_MIN, HISTORY_MAX)


## The quote of one good for a season ("spring" ...), the kept % of its
## crisis and its momentum.
@warning_ignore("integer_division")
static func quote_of(good: String, season: String, kept: int, momentum: int) -> Dictionary:
	var season_pct: int = PRICE_SEASON_PCT[good][season]
	var crisis_pct: int = mini(CRISIS_PCT_MAX, 100 + (100 - kept))
	var hist := history_pct(momentum)
	var pct: int = season_pct * crisis_pct * hist / 10000
	var buy: int = clampi(P3.ceil_div(int(BASE_BUY[good]) * pct, 100), BUY_MIN[good], BUY_MAX[good])
	var sell: int = clampi(int(BASE_SELL[good]) * pct / 100, SELL_MIN[good], SELL_MAX[good])
	var supply: int = maxi(0, int(SUPPLY_BASE[good]) * int(SUPPLY_SEASON_PCT[good][season]) / 100 * kept / 100 - maxi(0, momentum) / AVAILABILITY_DIVISOR)
	var demand: int = maxi(0, int(DEMAND_BASE[good]) * int(DEMAND_SEASON_PCT[good][season]) / 100 - maxi(0, -momentum) / AVAILABILITY_DIVISOR)
	var factors := [season]
	if kept < 100:
		factors.append(CRISIS_OF[good])
	if momentum > 0:
		factors.append("imports")
	elif momentum < 0:
		factors.append("exports")
	return {"buy": buy, "crisis_pct": crisis_pct, "demand": demand, "factors": factors, "history_pct": hist, "momentum": momentum, "pct": pct,
		"season_pct": season_pct, "sell": sell, "supply": supply}


## The month's quotes {good: quote_of()} for month index with the active
## crises and the town's momentum. Locked for the open month: the same slot
## always gives the same quotes, and a plan cannot change them.
static func quotes(index: int, crises: Array, momentum: Dictionary) -> Dictionary:
	var season := Climate.season_kind(Climate.season_index(index))
	var out := {}
	for good in GOODS:
		out[good] = quote_of(good, season, kept_pct(good, crises), int(momentum[good]))
	return out


static func validate_quotes(q: Variant) -> Array[String]:
	var errors: Array[String] = []
	if typeof(q) != TYPE_DICTIONARY or (q as Dictionary).size() != GOODS.size():
		errors.append("market: quotes for food, stone and wood are required")
		return errors
	for good in GOODS:
		if not (q as Dictionary).has(good) or typeof(q[good]) != TYPE_DICTIONARY:
			errors.append("market: no quote for %s" % good)
			return errors
		var e: Dictionary = q[good]
		for key in ["buy", "sell", "supply", "demand"]:
			if typeof(e.get(key)) != TYPE_INT or int(e[key]) < 0:
				errors.append("market: %s %s out of range" % [good, key])
				return errors
		if int(e["buy"]) < int(BUY_MIN[good]) or int(e["buy"]) > int(BUY_MAX[good]) or int(e["sell"]) < int(SELL_MIN[good]) \
				or int(e["sell"]) > int(SELL_MAX[good]) or int(e["sell"]) >= int(e["buy"]) or int(e["supply"]) > CAPACITY_MAX \
				or int(e["demand"]) > CAPACITY_MAX:
			errors.append("market: %s quote outside its bounds" % good)
	return errors


# --- Capacity and money -------------------------------------------------------------

static func inputs_schema() -> Dictionary:
	return {"base_capacity": "nat", "capacity_bonus": "nat"}


static func capacity(inputs: Dictionary, buildings: Dictionary) -> int:
	return int(inputs["market"]["base_capacity"]) + int(buildings.get("market", 0)) * int(inputs["market"]["capacity_bonus"])


static func cost_of(units: int, buy: int) -> int:
	return P3.ceil_div(units * buy, TENTHS)


@warning_ignore("integer_division")
static func proceeds_of(units: int, sell: int) -> int:
	return units * sell / TENTHS


@warning_ignore("integer_division")
static func affordable(budget: int, buy: int) -> int:
	return 0 if budget <= 0 or buy <= 0 else budget * TENTHS / buy


static func _rank(priority: String) -> int:
	return PRIORITIES.find(priority)


## Goods of side in processing order: priority, then (imports) urgent goods
## first, then ORDER_GOODS.
static func sequence(orders: Dictionary, side: String, urgent: Dictionary) -> Array:
	var entries := []
	for i in ORDER_GOODS.size():
		var good: String = ORDER_GOODS[i]
		if orders[good]["side"] == side:
			entries.append([_rank(orders[good]["priority"]), 0 if urgent.get(good, false) else 1, i, good])
	entries.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and (a[1] < b[1] or (a[1] == b[1] and a[2] < b[2]))))
	var out := []
	for e in entries:
		out.append(e[3])
	return out


static func _entry(good: String, order: Dictionary, quote: Dictionary) -> Dictionary:
	return {"good": good, "side": order["side"], "priority": order["priority"], "reserve": order["reserve"], "limit": order["limit"],
		"price": order["price"], "quote": quote["buy"] if order["side"] == "import" else quote["sell"], "wanted": 0, "filled": 0, "coin": 0,
		"short": 0, "reasons": [], "urgent": false, "protected": 0, "measured": 0, "stock": 0}


## The import step. available/unreserved/ledger are P13Rules' working
## dictionaries and are debited and credited in place. protected: {good:
## household claim}; pending: {resource: up-front cost not yet paid};
## storage: {good: capacity}. Returns {entries {good: entry}, order [goods],
## budget, spent, used}.
static func run_imports(orders: Dictionary, quotes_now: Dictionary, protected: Dictionary, pending: Dictionary, storage: Dictionary,
		cap: int, available: Dictionary, unreserved: Dictionary, ledger: Dictionary) -> Dictionary:
	var budget: int = maxi(0, int(available["coin"]) - int(pending.get("coin", 0)))
	var urgent := {}
	var entries := {}
	for good in GOODS:
		var order: Dictionary = orders[good]
		var e := _entry(good, order, quotes_now[good])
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
		var afford := affordable(budget - spent, buy)
		if n > afford:
			n = afford
			reasons.append("coin")
		var cost := cost_of(n, buy)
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
	for good in GOODS:
		if orders[good]["side"] == "off":
			entries[good]["reasons"] = ["off"]
	return {"budget": budget, "entries": entries, "order": order_seq, "spent": spent, "used": cap - left}


## The export step after every local use of the month; needs_unmet: {good:
## unmet household need of that good this month}.
static func run_exports(orders: Dictionary, quotes_now: Dictionary, needs_unmet: Dictionary, cap_left: int, available: Dictionary,
		ledger: Dictionary, entries: Dictionary) -> Dictionary:
	var left := cap_left
	var earned := 0
	var order_seq := sequence(orders, "export", {})
	for good in order_seq:
		var e: Dictionary = entries[good]
		var q: Dictionary = quotes_now[good]
		var sell: int = q["sell"]
		var reasons := []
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
		var proceeds := proceeds_of(n, sell)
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


## Short player text of one entry's limiting reasons.
static func reasons_text(reasons: Array) -> String:
	var parts := PackedStringArray()
	for r in reasons:
		parts.append(str(REASON_LABELS.get(r, r)))
	return ", ".join(parts)
