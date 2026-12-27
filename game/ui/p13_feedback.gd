extends RefCounted
## Player-facing P13 text: the Regional Market (quotes, orders, fills and
## reasons), the Market building, the trade row of the Chronicle and the
## Trade challenge goal. Every number comes from the controller's exact
## forecast, a saved Chronicle row or the committed slot; no roll is shown.
const ChronicleFeedback := preload("res://ui/p10_feedback.gd")
const P12Text := preload("res://ui/p12_feedback.gd")
const Rules := preload("res://domain/p13_rules.gd")
const MarketRules := preload("res://domain/p13_market.gd")
const SlotScript := preload("res://domain/p13_state.gd")

const RESOURCE_NAMES := P12Text.RESOURCE_NAMES
const PRIORITY_LABELS := {"high": "High", "normal": "Normal", "low": "Low"}
## Display order of the market rows: household goods first.
const ROWS: Array[String] = ["food", "wood", "stone"]


## Tenths of Coin per unit as "1.6".
@warning_ignore("integer_division")
static func price(tenths: int) -> String:
	return "%d.%d" % [tenths / 10, tenths % 10]


static func quote_text(quote: Dictionary) -> String:
	return "buy %s · sell %s" % [price(quote["buy"]), price(quote["sell"])]


## "summer, drought" for a quote's factors.
static func factors_text(quote: Dictionary) -> String:
	var parts := PackedStringArray()
	for f in quote.get("factors", []):
		parts.append(str(MarketRules.FACTOR_LABELS.get(f, f)))
	return ", ".join(parts)


static func side_icon(side: String) -> String:
	match side:
		"import":
			return "down"
		"export":
			return "up"
	return "cross"


## One compact order line: "Import · keep 20 · up to 12 · High · max 1.6".
static func order_text(order: Dictionary) -> String:
	if order["side"] == "off":
		return "Off"
	var text := "%s · keep %d · up to %d · %s" % [MarketRules.SIDE_LABELS[order["side"]], order["reserve"], order["limit"],
		PRIORITY_LABELS[order["priority"]]]
	if int(order["price"]) > 0:
		text += (" · max %s" if order["side"] == "import" else " · min %s") % price(order["price"])
	return text


## The forecast fill of one entry: "+12 Food for 20 Coin" or "−8 Wood for 3 Coin".
static func fill_text(entry: Dictionary) -> String:
	var good: String = entry["good"]
	if entry["side"] == "off":
		return "No order"
	if int(entry["filled"]) == 0:
		return "Nothing this month (%s)" % MarketRules.reasons_text(entry["reasons"])
	var mark := "+" if entry["side"] == "import" else "−"
	var text := "%s%d %s for %d Coin" % [mark, entry["filled"], RESOURCE_NAMES[good], entry["coin"]]
	if int(entry["short"]) > 0:
		text += " · %d of %d (%s)" % [entry["filled"], entry["wanted"], MarketRules.reasons_text(entry["reasons"])]
	return text


## The full sentence of one row under Details.
static func detail_text(entry: Dictionary, quote: Dictionary) -> String:
	var good: String = entry["good"]
	var label: String = RESOURCE_NAMES[good]
	var text := "%s quote this month: buy %s, sell %s Coin per unit (%s); the market can sell %d and buy %d." % [label, price(quote["buy"]),
		price(quote["sell"]), factors_text(quote), quote["supply"], quote["demand"]]
	match entry["side"]:
		"import":
			text += " Import keeps %d %s above this month's household claim of %d: %d in store now, so %d wanted, %d bought." % [entry["reserve"],
				label.to_lower(), entry["protected"], entry["measured"], entry["wanted"], entry["filled"]]
		"export":
			text += " Export keeps %d: %d left after households, homes and projects, so %d above the reserve, %d sold." % [entry["reserve"],
				entry["stock"], entry["wanted"], entry["filled"]]
		_:
			text += " No order: nothing is bought or sold."
	if not (entry["reasons"] as Array).is_empty() and entry["side"] != "off":
		text += " Limited by " + MarketRules.reasons_text(entry["reasons"]) + "."
	return text


static func capacity_chip(view: Dictionary) -> String:
	if view.is_empty():
		return ""
	if not view.get("forecast", false):
		return "Trade %d units" % view["capacity"]
	return "Trade %d / %d" % [view["used"], view["capacity"]]


static func coin_chip(view: Dictionary) -> String:
	if view.is_empty() or not view.get("forecast", false):
		return ""
	var net: int = int(view["earned"]) - int(view["paid"])
	return "Market %s%d Coin" % ["+" if net >= 0 else "−", absi(net)]


## The capacity and Coin sentence of the Market card.
static func market_line(view: Dictionary) -> String:
	if view.is_empty() or not view.get("forecast", false):
		return ""
	var text := "Trade capacity %d units this month (shared by every import and export): %d used, %d left." % [view["capacity"], view["used"],
		view["left"]]
	if int(view["capacity_next"]) != int(view["capacity"]):
		text += " %d from next month." % view["capacity_next"]
	text += " Imports may spend %d Coin (the Coin now, less a new project's up-front Coin; never taxes or sales): %d spent. Sales bring %d Coin at closing." % [
		view["budget"], view["paid"], view["earned"]]
	text += " Imports run before households, exports after every local use; quotes are fixed for the month."
	return text


static func rule_line() -> String:
	return "Regional Market: one standing order per good (Off, Import up to a reserve, Export above it), with a monthly limit, priority and optional price. Quotes are fixed for the month by the season, drought or storms and recent trade; buying always costs more than selling. Imports come before household needs and use only the Coin left after a new project's up-front Coin; exports sell only what is left after households, homes and projects. Every import and export shares one trade capacity; a Market adds more from the month after it is finished."


## The trade row of a saved Chronicle month ("" without trade).
static func trade_line(month: Dictionary) -> String:
	var t: Dictionary = month.get("trade", {})
	if t.is_empty() or int(t["used"]) == 0:
		return ""
	var parts := PackedStringArray()
	for good in ROWS:
		if int(t["bought"][good]) > 0:
			parts.append("+%d %s" % [t["bought"][good], str(RESOURCE_NAMES[good]).to_lower()])
		if int(t["sold"][good]) > 0:
			parts.append("−%d %s" % [t["sold"][good], str(RESOURCE_NAMES[good]).to_lower()])
	return "Market: %s; paid %d, earned %d Coin; %d of %d trade units." % [", ".join(parts), t["paid"], t["earned"], t["used"], t["capacity"]]


## The P12 month rows with the trade row (and the Markets started or
## finished, which P12's project counts do not list).
static func detail_rows(month: Dictionary) -> Array:
	var rows: Array = P12Text.detail_rows(month)
	var line := trade_line(month)
	if not line.is_empty():
		rows.insert(mini(6, rows.size()), ["trade", "coin", "muted", line])
	var started: int = month.get("projects_started", {}).get(Rules.MARKET_KIND, 0)
	var finished: int = month.get("projects_completed", {}).get(Rules.MARKET_KIND, 0)
	if started > 0 or finished > 0:
		var parts := PackedStringArray()
		if started > 0:
			parts.append("%d Market started" % started)
		if finished > 0:
			parts.append("%d Market finished (more trade capacity from the next month)" % finished)
		rows.insert(mini(7, rows.size()), ["market_built", "coin", "muted", "; ".join(parts) + "."])
	return rows


static func kind_bonus(option: Dictionary) -> String:
	if option.get("market", false):
		return "+%d trade capacity when finished" % option["trade_bonus"]
	return P12Text.kind_bonus(option)


static func trade_goal(objective: Dictionary) -> String:
	return "Trade (practice): seal July and August 1253 with food and heating fully met and sell at least %d Wood at the Regional Market. A severe drought keeps only 40 %% of food work; the stores are full of Wood. Set orders on Economy > Market. Months met: %d/%d · Wood sold %d/%d." % [
		SlotScript.TRADE_WOOD, objective.get("met", 0), SlotScript.TRADE_MONTHS, objective.get("sold", 0), SlotScript.TRADE_WOOD]


static func trade_short() -> String:
	return "Import Food to prevent hunger; sell %d surplus Wood." % SlotScript.TRADE_WOOD


static func trade_end(status: String) -> String:
	match status:
		"complete":
			return "Challenge complete: July and August fully supplied and at least %d Wood sold." % SlotScript.TRADE_WOOD
		"failed":
			return "Challenge failed: a shortage, or less than %d Wood sold by the end of August. Restart to try again; it never counts for Legacy." % SlotScript.TRADE_WOOD
		"overthrown":
			return "The townsfolk removed the Lord from power. Restart to try again."
	return ""
