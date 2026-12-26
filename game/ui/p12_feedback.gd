extends RefCounted
## Player-facing P12 text: score, storage, taxes, cover and the Sick harvest
## goal. Every number comes from the controller's exact forecast, a saved
## Chronicle row or the committed slot; no roll or hidden duration is shown.
const ChronicleFeedback := preload("res://ui/p10_feedback.gd")
const ScoreRules := preload("res://domain/p12_score.gd")
const Rules := preload("res://domain/p12_rules.gd")
const Tax := preload("res://domain/p12_policy.gd")
const SlotScript := preload("res://domain/p12_state.gd")
const Policy := preload("res://domain/p9_policy.gd")

const RESOURCE_NAMES := {"coin": "Coin", "food": "Food", "stone": "Stone", "wood": "Wood"}


static func rule_line() -> String:
	return "Score comes from milestones and years survived. Milestones pay once each: residents (50, 75, 100, 150, 200 ...) and staffed production places (24, 36, 50, 70 ...), counted as the lowest of the last three survived months; empty places and the sick do not count. Only fully supplied months score (food and heating met, no overcrowding); a shortage month scores nothing and restarts the three-month streak, but earned points stay. Every 12 fully supplied months pay a year: 100, 90, 80 ... down to 10 in year 12, then nothing. An overthrow scores 0 and ends the run; floor(score / 100) Legacy Points are earned once."


static func milestone_name(id: String) -> String:
	var parts := id.split("_")
	if parts.size() != 2:
		return id
	return ("%s residents" if parts[0] == "pop" else "%s staffed places") % parts[1]


static func _milestones_text(ids: Array) -> String:
	var names := PackedStringArray()
	for id in ids:
		names.append(milestone_name(str(id)))
	return ", ".join(names)


## Overview line of the current plan (contingent on surviving the Seal).
static func estimate_line(estimate: Dictionary, view: Dictionary) -> String:
	if estimate.is_empty():
		return ""
	var parts := PackedStringArray()
	if int(estimate["milestone_points"]) > 0:
		parts.append("milestones %s (+%d)" % [_milestones_text(estimate["milestones"]), estimate["milestone_points"]])
	if int(estimate["survival_points"]) > 0:
		parts.append("year %d supplied (+%d)" % [int(estimate["supplied_after"]) / 12, estimate["survival_points"]])
	var text := ("If this Seal survives: +%d (%s)." % [estimate["points"], "; ".join(parts)]) if not parts.is_empty() \
		else ("No points from this Seal; it counts as a survived month." if estimate["supplied"]
			else "Shortage or overcrowding: this Seal scores nothing and restarts the 3-month milestone streak.")
	text += " Sustained: %d residents, %d staffed places." % [estimate["sustained_population"], estimate["sustained_worked"]]
	var next: Dictionary = view.get("next", {})
	var bits := PackedStringArray()
	if not (next.get("pop", []) as Array).is_empty():
		bits.append("%d residents +%d" % [next["pop"][0], next["pop"][1]])
	if not (next.get("work", []) as Array).is_empty():
		bits.append("%d staffed places +%d" % [next["work"][0], next["work"][1]])
	if int(view.get("year_points", 0)) > 0:
		bits.append("%d supplied month%s to payout +%d" % [view["months_to_next_year"], "" if int(view["months_to_next_year"]) == 1 else "s", view["year_points"]])
	if not bits.is_empty():
		text += " Next: " + ", ".join(bits) + "."
	return text


static func chip_text(estimate: Dictionary, view: Dictionary) -> String:
	if estimate.is_empty():
		return ""
	if int(estimate["points"]) > 0:
		return "+%d if the Seal survives" % estimate["points"]
	return "%d to payout" % view.get("months_to_next_year", 12) if int(view.get("year_points", 0)) > 0 else "No more year points"


## One saved month's score.
static func breakdown_line(month: Dictionary) -> String:
	if not month["survived"]:
		return "0 points: the Seal ended in an overthrow."
	var parts := PackedStringArray()
	if int(month.get("milestone_points", 0)) > 0:
		parts.append("milestones %s +%d" % [_milestones_text(month.get("milestones", [])), month["milestone_points"]])
	if int(month.get("survival_points", 0)) > 0:
		parts.append("a year survived +%d" % month["survival_points"])
	if parts.is_empty() and not month.get("supplied", true):
		return "+0: a shortage or overcrowded month (%d residents, %d staffed places)." % [month["population"], month.get("worked", 0)]
	if parts.is_empty():
		return "+0: a survived month (%d residents, %d staffed places)." % [month["population"], month.get("worked", 0)]
	return "+%d: %s." % [month["points"], "; ".join(parts)]


static func last_line(month: Dictionary) -> String:
	if month.is_empty():
		return ""
	return "Last month (%s): %s" % [ChronicleFeedback.date(month["index"]), breakdown_line(month)]


## The P10 month summary rows with the P12 score row and the stores' loss.
static func detail_rows(month: Dictionary) -> Array:
	var rows: Array = ChronicleFeedback.detail_rows(month)
	if month["survived"]:
		rows[0] = ["score", "check", "gain", "%s Run total %s." % [breakdown_line(month), ChronicleFeedback.number(month["total"])]]
	var lost: int = month.get("storage_lost", 0)
	if lost > 0:
		rows.insert(6, ["stores", "warn", "warn", "%d lost to full stores at the end of the month." % lost])
	return rows


## "Food 120 / 150" with the forecast loss.
static func storage_chip(r: String, entry: Dictionary) -> String:
	var closing: int = entry.get("closing", entry.get("stock", 0))
	var text := "%s %d / %d" % [RESOURCE_NAMES[r], closing, entry["capacity"]]
	if int(entry.get("lost", 0)) > 0:
		text += " · %d lost" % entry["lost"]
	return text


static func storage_line(storage: Dictionary) -> String:
	var parts := PackedStringArray()
	for r in Rules.STORED:
		if storage.has(r):
			var e: Dictionary = storage[r]
			var part := "%s %d of %d" % [RESOURCE_NAMES[r], e.get("closing", e["stock"]), e["capacity"]]
			if int(e.get("lost", 0)) > 0:
				part += " (%d above the store is lost at closing)" % e["lost"]
			parts.append(part)
	return "Stores after this Seal: " + ", ".join(parts) + ". This month's production can be used first; only what is left above capacity at closing is lost. Granaries and Stockyards add room from the month after they finish."


static func tax_chip(tax: Dictionary) -> String:
	if tax.is_empty():
		return ""
	return "Taxes +%d Coin" % tax["income"]


static func tax_line(tax: Dictionary) -> String:
	if tax.is_empty():
		return ""
	var text := "Taxes (%s): %d working adults x %d + %d not working x %d, per 100 = %d Coin; the %d sick pay nothing. Normal would give %d." % [
		Policy.STANCE_LABELS[tax["stance"]], tax["working"], tax["work_rate"], tax["resting"], tax["idle_rate"], tax["income"], tax["sick"],
		tax["normal"]]
	if int(tax["burden"]) > 0:
		text += " Lasting tax burden: +%d to unrest pressure every month" % tax["burden"]
		text += (", and Legitimacy -%d a month." % tax["erosion"]) if int(tax["erosion"]) > 0 else "."
	return text


static func cover_chip(cover: Dictionary) -> String:
	if cover.is_empty() or int(cover["sick"]) == 0:
		return ""
	return "Sick %d · covered %d" % [cover["sick"], cover["applied"]]


static func cover_line(cover: Dictionary) -> String:
	if cover.is_empty() or int(cover["sick"]) == 0:
		return "Nobody is sick this month."
	var uncovered := 0
	for role in cover["roles"]:
		uncovered += int(role["sick"]) - int(role["applied"])
	return "%d adults are sick (%d healthy). %d healthy free adults can cover sick workers this month; %d covered, %d still uncovered, %d left for homes. Cover lasts one month; standing jobs never change." % [
		cover["sick"], cover["healthy"], cover["pool"], cover["applied"], uncovered, cover["free_for_homes"]]


static func harvest_goal(objective: Dictionary) -> String:
	return "Sick harvest (practice): seal October, November and December 1253 with food and heating fully met and close December with at least %d Food. An extreme epidemic keeps 3 in 10 adults sick until December. Cover the sick from healthy free adults on People. Months met: %d/%d." % [
		SlotScript.HARVEST_FOOD, objective.get("met", 0), SlotScript.HARVEST_MONTHS]


static func harvest_short() -> String:
	return "Keep everyone fed through December and close with %d Food." % SlotScript.HARVEST_FOOD


static func harvest_end(status: String) -> String:
	match status:
		"complete":
			return "Challenge complete: three fully supplied months and at least %d Food at the end of December." % SlotScript.HARVEST_FOOD
		"failed":
			return "Challenge failed: a shortage, or less than %d Food at the end of December. Restart to try again; it never counts for Legacy." % SlotScript.HARVEST_FOOD
		"overthrown":
			return "The townsfolk removed the Lord from power. Restart to try again."
	return ""


static func kind_bonus(option: Dictionary) -> String:
	if option.get("storage", false):
		var parts := PackedStringArray()
		for r in Rules.STORED:
			if int(option["storage_bonus"][r]) > 0:
				parts.append("+%d %s" % [option["storage_bonus"][r], str(RESOURCE_NAMES[r]).to_lower()])
		return " and ".join(parts) + " storage when finished"
	return "+%d %s job places when finished" % [option["capacity_bonus"], str(Rules.JOB_LABELS[option["job"]]).to_lower()]


static func tier_text(option: Dictionary) -> String:
	var built: int = option.get("built", 0)
	return "Number %d of its kind (%d built): costs +%d%% over the first; %d work units, up to %d workers" % [int(option["tier"]) + 1, built,
		int(option["scale_pct"]) - 100, option["work_units"], option["max_workers"]]
