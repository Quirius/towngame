extends RefCounted
## Player-facing P16 text: the region reveal and overview (archetype, trait,
## pros and cons with exact signed percentages), the month's regional output,
## trade limits and crisis severity, and the Timber Road challenge goal.
## Every number comes from P16Geography's fixed tables, the controller's exact
## forecast or a sealed record; nothing is rolled or estimated.
const Geo := preload("res://domain/p16_geography.gd")
const SlotScript := preload("res://domain/p16_state.gd")

const ICON_OF := {"food": "food", "wood": "wood", "stone": "stone", "planks": "planks", "capacity": "coin", "drought": "drought",
	"storms": "storm", "epidemic": "epidemic"}
const SHORT := {"production": "", "capacity": "Trade", "supply": "imp.", "demand": "buy.", "crisis": "harm"}


static func rule_line() -> String:
	return "Region (P16): one fixed region per run, shown before the first month. Its yield applies to healthy job output before Legacy and stores; trade capacity and each good's market supply and demand are scaled; crisis harm is scaled, never its timing. No reroll, no score bonus."


## The icon of one effect row.
static func icon_of(row: Dictionary) -> String:
	return str(ICON_OF.get(row["key"], ICON_OF.get(row["kind"], "region")))


## A compact chip text: "+25%", "Trade -20%", "imp. -25%", "harm +20%".
static func chip_text(row: Dictionary) -> String:
	var prefix: String = SHORT.get(row["kind"], "")
	var value := Geo.signed(int(row["delta"]))
	return value if prefix.is_empty() else "%s %s" % [prefix, value]


## The reveal heading: "Fertile plains · Rich soil".
static func title(view: Dictionary) -> String:
	return str(view.get("label", ""))


static func pros_line(view: Dictionary) -> String:
	var parts := PackedStringArray()
	for row in view.get("pros", []):
		parts.append(str(row["text"]))
	return "Advantages: " + (", ".join(parts) if not parts.is_empty() else "none")


static func cons_line(view: Dictionary) -> String:
	var parts := PackedStringArray()
	for row in view.get("cons", []):
		parts.append(str(row["text"]))
	return "Drawbacks: " + (", ".join(parts) if not parts.is_empty() else "none")


static func reveal_note(view: Dictionary) -> String:
	if view.get("challenge", false):
		return "Timber Road is fixed in this region. Practice only."
	return "Fixed for this whole run (run %d). Begin to plan March; there is no reroll." % int(view.get("serial", 0))


## The month's regional line from a geography block: "Region: food -3, wood +5 · trade 16 of 20".
static func month_line(g: Dictionary) -> String:
	if g.is_empty():
		return ""
	var parts := PackedStringArray()
	for r in Geo.RESOURCES:
		var e: Dictionary = g["production"].get(r, {})
		if not e.is_empty() and int(e["delta"]) != 0:
			var d: int = e["delta"]
			parts.append("%s %s" % [r, ("+%d" % d) if d > 0 else str(d)])
	var t: Dictionary = g["trade"]
	if int(t["capacity"]) != int(t["capacity_base"]):
		parts.append("trade %d of %d" % [t["capacity"], t["capacity_base"]])
	var c: Dictionary = g["crisis"]
	for kind in ["drought", "storms"]:
		var e: Dictionary = c[kind]
		if e["active"] and int(e["kept"]) != int(e["kept_base"]):
			parts.append("%s %d%% kept (not %d%%)" % [kind, e["kept"], e["kept_base"]])
	var epi: Dictionary = c["epidemic"]
	if epi["active"] and int(epi["sick"]) != int(epi["sick_base"]):
		parts.append("epidemic %d sick (not %d)" % [epi["sick"], epi["sick_base"]])
	return ("Region: " + ", ".join(parts)) if not parts.is_empty() else "Region: no effect this month."


## The Market card's regional line: capacity and any changed availability.
static func market_line(g: Dictionary) -> String:
	if g.is_empty():
		return ""
	var t: Dictionary = g["trade"]
	var parts := PackedStringArray()
	parts.append("capacity %d (%s of %d)" % [t["capacity"], Geo.signed(int(t["capacity_pct"]) - 100), t["capacity_base"]])
	for good in Geo.GOODS:
		var a: Dictionary = t["availability"][good]
		if int(a["supply_pct"]) != 100:
			parts.append("%s supply %d (%s)" % [good, a["supply"], Geo.signed(int(a["supply_pct"]) - 100)])
		if int(a["demand_pct"]) != 100:
			parts.append("%s demand %d (%s)" % [good, a["demand"], Geo.signed(int(a["demand_pct"]) - 100)])
	return "Region: " + ", ".join(parts)


static func challenge_goal(objective: Dictionary) -> String:
	return "Timber Road (Wooded uplands · Dense forest), June to August 1256: keep food and heating fully met every month, export at least %d Wood and Stone in total (%d so far) and close August with at least %d Coin (now %d). Fields yield 15%% less here, timber 25%% more, buyers pay for Wood and Stone, but the Market moves only 16 goods a month. Practice only: no Legacy Points." % [
		SlotScript.CHALLENGE_EXPORTS, int(objective.get("exported", 0)), SlotScript.CHALLENGE_COIN, int(objective.get("coin", 0))]


static func challenge_short(objective: Dictionary) -> String:
	return "Feed 40, export %d of %d Wood/Stone, close August at %d+ Coin." % [int(objective.get("exported", 0)), SlotScript.CHALLENGE_EXPORTS,
		SlotScript.CHALLENGE_COIN]


static func challenge_end(status: String) -> String:
	match status:
		"complete":
			return "Timber Road complete: the town was fed, the timber sold and the treasury filled. Practice only: nothing is recorded."
		"failed":
			return "Timber Road failed: a month went short, or August closed below the export or Coin goal. Try again: more field hands, both export orders."
		"overthrown":
			return "Timber Road ended in an overthrow. Try again."
	return ""
