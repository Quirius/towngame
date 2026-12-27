extends RefCounted
## Player-facing P14 text: the Sawmill (jobs, milling reserve, exact milling
## forecast and its limits), the Planks (stock, storage, the Plank order and
## quote), the Market upgrade, the works row of the Chronicle and the
## Production challenge goal. Every number comes from the controller's exact
## forecast, a saved Chronicle row or the committed slot; no roll is shown.
const P12Text := preload("res://ui/p12_feedback.gd")
const P13Text := preload("res://ui/p13_feedback.gd")
const Rules := preload("res://domain/p14_rules.gd")
const MarketRules := preload("res://domain/p13_market.gd")
const SlotScript := preload("res://domain/p14_state.gd")

const RESOURCE_NAMES := {"coin": "Coin", "food": "Food", "planks": "Planks", "stone": "Stone", "wood": "Wood"}
## Display order of the market rows: household goods first, then Planks.
const ROWS: Array[String] = ["food", "wood", "stone", "planks"]


static func price(tenths: int) -> String:
	return P13Text.price(tenths)


## P13Text.fill_text with the Plank name.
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


## P13Text.detail_text with the Plank name and the milling floor.
static func detail_text(entry: Dictionary, quote: Dictionary) -> String:
	var good: String = entry["good"]
	var label: String = RESOURCE_NAMES[good]
	var text := "%s quote this month: buy %s, sell %s Coin per unit (%s); the market can sell %d and buy %d." % [label, price(quote["buy"]),
		price(quote["sell"]), P13Text.factors_text(quote), quote["supply"], quote["demand"]]
	match entry["side"]:
		"import":
			text += " Import keeps %d %s above this month's household claim of %d: %d in store now, so %d wanted, %d bought." % [entry["reserve"],
				label.to_lower(), entry["protected"], entry["measured"], entry["wanted"], entry["filled"]]
		"export":
			text += " Export keeps %d: %d left after households, homes, projects and the Sawmill, so %d above the reserve, %d sold." % [
				entry["reserve"], entry["stock"], entry["wanted"], entry["filled"]]
			if entry.get("milling_floor", false):
				text += " (The Sawmill's Wood reserve is larger than this order's, so it is kept.)"
		_:
			text += " No order: nothing is bought or sold."
	if not (entry["reasons"] as Array).is_empty() and entry["side"] != "off":
		text += " Limited by " + MarketRules.reasons_text(entry["reasons"]) + "."
	return text


static func kind_bonus(option: Dictionary) -> String:
	if option.get("sawmill", false) or option.get("upgrade", false):
		return str(option["bonus_text"]) + " when finished"
	return P13Text.kind_bonus(option)


## "8 planks up front · 1 per work unit" ("" without Planks).
static func plank_cost_text(upfront: int, unit: int) -> String:
	if upfront == 0 and unit == 0:
		return ""
	var parts := PackedStringArray()
	if upfront > 0:
		parts.append("%d planks up front" % upfront)
	if unit > 0:
		parts.append("%d per work unit" % unit)
	return " · ".join(parts)


## The upgrade line of the catalogue: finished, queued, eligible, capacity.
static func upgrade_line(counts: Dictionary, capacity: int, bonus: int) -> String:
	return "Markets %d · upgraded %d · queued %d · can upgrade %d · trade %d now, +%d each" % [counts["markets"], counts["upgraded"],
		counts["queued"], counts["eligible"], capacity, bonus]


## The Sawmill row on People: "Sawmill 4 / 8 · 8 planks".
static func mill_row(view: Dictionary) -> String:
	var text := "Sawmill: %d of %d places" % [view["planned"], view["places"]]
	if view.get("forecast", false):
		var mill: Dictionary = view["mill"]
		text += " · makes %d planks" % mill["made"]
	return text


## The limit sentence of the forecast mill ("" when it runs fully).
static func mill_short(mill: Dictionary) -> String:
	if mill.is_empty() or int(mill["planned"]) == 0 or int(mill["short"]) == 0:
		return ""
	return "%d of %d planks: limited by %s." % [mill["made"], mill["requested"], Rules.mill_reasons_text(mill["reasons"])]


## The exact milling sentence under Details on Economy.
static func mill_line(view: Dictionary) -> String:
	if view.is_empty():
		return ""
	var text := "Each Sawmill gives %d places; each healthy worker turns up to %d Wood into Planks a month (1 Wood → 1 Plank). Milling runs after households, homes and projects, never while heating is short, and always leaves the Wood reserve (%d); a Wood export keeps it too." % [
		view["jobs"], view["rate"], view["reserve"]]
	if not view.get("forecast", false):
		return text
	var mill: Dictionary = view["mill"]
	text += " This month: %d healthy workers ask for %d Wood; %d Wood is left after every use, %d above the reserve; Plank room %d; %d Planks made, %d workers used." % [
		mill["effective"], mill["requested"], mill["wood_before"], mill["eligible"], mill["room"], mill["made"], mill["workers_used"]]
	var short := mill_short(mill)
	if not short.is_empty():
		text += " " + short
	text += " New Planks can be sold this month and built with from next month."
	return text


## "Planks 8 / 30 → 16" chip of the Planks stock.
static func plank_chip(view: Dictionary) -> String:
	if view.is_empty():
		return ""
	if not view.get("forecast", false):
		return "Planks %d / %d" % [view["planks"], view["plank_capacity"]]
	return "Planks %d → %d / %d" % [view["planks"], view["plank"]["closing"], view["plank_capacity"]]


## "Mill −8 wood +8 planks" chip of the forecast.
static func mill_chip(view: Dictionary) -> String:
	if view.is_empty() or not view.get("forecast", false):
		return ""
	return "Mill −%d wood +%d planks" % [view["mill"]["made"], view["mill"]["made"]]


static func rule_line() -> String:
	return "Production: a finished Sawmill opens Sawmill places for the next month. Its workers turn surplus Wood into Planks (1 to 1) after households, homes and projects, always keeping your Wood reserve. Planks have their own store (Stockyards add room), trade at the Regional Market with one more standing order, and pay for Market upgrades: one per finished Market, adding trade capacity from the month after it is finished."


## The works row of a saved Chronicle month ("" without production).
static func works_line(month: Dictionary) -> String:
	var w: Dictionary = month.get("works", {})
	if w.is_empty() or int(w["planks_made"]) + int(w["planks_bought"]) + int(w["planks_sold"]) == 0:
		return ""
	var parts := PackedStringArray()
	if int(w["planks_made"]) > 0:
		parts.append("%d wood → %d planks" % [w["wood_milled"], w["planks_made"]])
	if int(w["planks_bought"]) > 0:
		parts.append("+%d planks for %d Coin" % [w["planks_bought"], w["plank_paid"]])
	if int(w["planks_sold"]) > 0:
		parts.append("−%d planks for %d Coin" % [w["planks_sold"], w["plank_earned"]])
	return "Sawmill: %s." % ", ".join(parts)


## P13's month rows with the works row and the P14 buildings.
static func detail_rows(month: Dictionary) -> Array:
	var rows: Array = P13Text.detail_rows(month)
	var line := works_line(month)
	if not line.is_empty():
		rows.insert(mini(7, rows.size()), ["works", "planks", "muted", line])
	var parts := PackedStringArray()
	for kind in [Rules.SAWMILL_KIND, Rules.UPGRADE_KIND]:
		var started: int = month.get("projects_started", {}).get(kind, 0)
		var finished: int = month.get("projects_completed", {}).get(kind, 0)
		if started > 0:
			parts.append("%d %s started" % [started, Rules.KIND_LABELS[kind]])
		if finished > 0:
			parts.append("%d %s finished (from next month)" % [finished, Rules.KIND_LABELS[kind]])
	if not parts.is_empty():
		rows.insert(mini(8, rows.size()), ["works_built", "build", "muted", "; ".join(parts) + "."])
	return rows


static func production_goal(objective: Dictionary) -> String:
	return "Production (practice): seal June, July and August 1254 with food and heating fully met and at least %d Wood left each month, finish one Market upgrade and sell at least %d Planks. The Sawmill already has 4 workers and keeps %d Wood. Months met: %d/%d · Planks sold %d/%d · upgrades %d/1." % [
		SlotScript.PRODUCTION_WOOD, SlotScript.PRODUCTION_PLANKS, SlotScript.PRODUCTION_WOOD, objective.get("met", 0), SlotScript.PRODUCTION_MONTHS,
		objective.get("sold", 0), SlotScript.PRODUCTION_PLANKS, objective.get("upgraded", 0)]


static func production_short() -> String:
	return "Mill surplus Wood, upgrade the Market, sell %d Planks." % SlotScript.PRODUCTION_PLANKS


static func production_end(status: String) -> String:
	match status:
		"complete":
			return "Challenge complete: three supplied months, a Market upgrade finished and at least %d Planks sold." % SlotScript.PRODUCTION_PLANKS
		"failed":
			return "Challenge failed: a shortage, Wood below %d, or no finished upgrade or fewer than %d Planks sold by the end of August. Restart to try again; it never counts for Legacy." % [
				SlotScript.PRODUCTION_WOOD, SlotScript.PRODUCTION_PLANKS]
		"overthrown":
			return "The townsfolk removed the Lord from power. Restart to try again."
	return ""
