extends RefCounted
## Player-facing P15 text: scholars, research (focus, discoveries, their
## costs and locked reasons), the unlocked institutions, the signed treasury
## and its debt pressure, the research and treasury rows of the Chronicle and
## the Research challenge goal. Every number comes from the controller's
## exact forecast, a saved Chronicle row or the committed slot; no roll is
## shown.
const P14Text := preload("res://ui/p14_feedback.gd")
const Rules := preload("res://domain/p15_rules.gd")
const SlotScript := preload("res://domain/p15_state.gd")

const STATE_LABELS := {"open": "Not started", "active": "Researching", "paused": "Paused", "done": "Discovered"}


## "-12" for a debt, "8" otherwise (the sign is never colour alone).
static func coin(value: int) -> String:
	return str(value)


static func kind_bonus(option: Dictionary) -> String:
	if option.get("new_kind", false):
		return str(option["bonus_text"]) + " when finished"
	return P14Text.kind_bonus(option)


## The scholars row on People: "Scholars 6 of 6 places · 6 research".
static func scholars_row(view: Dictionary) -> String:
	var text := "Scholars: %d of %d places" % [view["planned"], view["places"]]
	if view.get("forecast", false):
		text += " · %d research" % view["work"]["points"]
	return text


## The limit sentence of the forecast research ("" when it runs fully).
static func research_short(work: Dictionary) -> String:
	if work.is_empty() or int(work["planned"]) == 0:
		return ""
	if int(work["lost"]) > 0:
		return "%d of %d research used: %s. Unused research is lost." % [work["points"], work["capacity"], Rules.research_reasons_text(work["reasons"])]
	if (work["reasons"] as Array).has("sick"):
		return "%d scholars sick: cover them on Cover the sick." % (int(work["sick"]) - int(work["cover"]))
	return ""


## The month's research forecast: "Improved granaries 6 → 10 of 10 · 8 Coin · complete".
static func research_line(view: Dictionary) -> String:
	if view.is_empty() or not view.get("forecast", false):
		return ""
	var work: Dictionary = view["work"]
	if work["focus"] == Rules.NO_DISCOVERY:
		return "No research this month (no focus): scholars cost nothing and their research is lost."
	var text := "%s: %d → %d of %d · %d research · %d Coin" % [Rules.DISCOVERY_LABELS[work["focus"]], work["progress_before"], work["progress_after"],
		work["work"], work["points"], work["cost"]]
	if work["completed"] != Rules.NO_DISCOVERY:
		text += " · complete: %s can be built from next month" % Rules.KIND_LABELS[work["unlocks"]]
	return text


## One discovery row of the Research card.
static func discovery_line(option: Dictionary) -> String:
	var text := "%s · %s · %d of %d" % [option["label"], STATE_LABELS.get(option["state"], option["state"]), option["progress"], option["work"]]
	if option["state"] == "done":
		return text + " · %s unlocked" % option["unlocks_label"]
	if not option["funded"]:
		text += " · %d Coin up front, %d per research" % [option["coin_upfront"], option["coin_unit"]]
	else:
		text += " · %d Coin to finish" % option["coin_left"]
	return text + " · unlocks %s" % option["unlocks_label"]


## The reason shown under a discovery ("" when it can be commissioned or
## resumed).
static func discovery_reason(option: Dictionary) -> String:
	if option["state"] == "done" or option["planned"] or option["eligible"] or option["resumable"]:
		return ""
	return "; ".join(PackedStringArray(option["reasons"])) + "."


## The treasury chip: "Coin 10 → -2" (sign included).
static func treasury_chip(view: Dictionary) -> String:
	if view.is_empty():
		return ""
	if not view.get("forecast", false):
		return "Coin %d" % view["coin"]
	return "Coin %d → %d" % [view["coin"], view["treasury"]["closing"]]


## The treasury sentence of the forecast: research charges, debt depth,
## duration, the expected pressure and the Legitimacy loss.
static func treasury_line(view: Dictionary) -> String:
	if view.is_empty() or not view.get("forecast", false):
		return ""
	var t: Dictionary = view["treasury"]
	var text := ""
	if int(t["research_upfront"]) + int(t["research_work"]) > 0:
		text = "Research costs %d Coin this month (%d up front, %d for work). " % [int(t["research_upfront"]) + int(t["research_work"]), t["research_upfront"],
			t["research_work"]]
	if not t["indebted"]:
		if int(t["opening"]) < 0:
			return text + "The debt is repaid this month: Coin closes at %d. No debt pressure." % t["closing"]
		return text + "Coin closes at %d. No debt." % t["closing"]
	text += "In debt: Coin closes at %d, %d month%s in a row (%d%% of a Normal month's taxes). Expected pressure +%d unrest" % [t["closing"],
		t["debt_months_after"], "" if int(t["debt_months_after"]) == 1 else "s", t["depth_pct"], t["pressure"]]
	if int(t["erosion"]) > 0:
		text += ", Legitimacy -%d" % t["erosion"]
	text += ". New projects and discoveries wait until Coin is above zero at the start of a month; taxes and exports repay the debt."
	var politics: Dictionary = view.get("politics", {})
	if not politics.is_empty():
		text += " Expected Unrest %d, Legitimacy %d, overthrow risk %d.%02d %%." % [politics["unrest_after"], politics["legitimacy_after"],
			int(politics["risk_bp"]) / 100, int(politics["risk_bp"]) % 100]
	return text


static func rule_line() -> String:
	return "Research: a finished Scholar's Hall opens scholar places for the next month. Each healthy scholar gives 1 research a month to the one discovery in focus, paid in Coin after the taxes; unused research is lost. A new discovery takes the month's action point and its up-front Coin from the opening treasury. A discovery unlocks a building from the next month. Coin may close below zero: debt adds unrest, long debt costs Legitimacy, and new commissions wait until the treasury is above zero."


## The research and treasury rows of a saved Chronicle month.
static func research_rows(month: Dictionary) -> Array:
	var rows := []
	var r: Dictionary = month.get("research", {})
	if not r.is_empty() and (int(r["points"]) > 0 or r["commissioned"] != Rules.NO_DISCOVERY or r["discovered"] != Rules.NO_DISCOVERY):
		var parts := PackedStringArray()
		if r["commissioned"] != Rules.NO_DISCOVERY:
			parts.append("%s commissioned" % Rules.DISCOVERY_LABELS[r["commissioned"]])
		if int(r["points"]) > 0:
			parts.append("%d research by %d scholars" % [r["points"], r["scholars"]])
		if r["discovered"] != Rules.NO_DISCOVERY:
			parts.append("%s discovered" % Rules.DISCOVERY_LABELS[r["discovered"]])
		rows.append(["research", "research", "muted", "Research: %s; %d Coin." % [", ".join(parts), r["coin"]]])
	var t: Dictionary = month.get("treasury", {})
	if not t.is_empty() and (int(t["closing"]) < 0 or int(t["opening"]) < 0):
		var text := "Treasury: Coin %d → %d" % [t["opening"], t["closing"]]
		if int(t["closing"]) < 0:
			text += ", in debt %d month%s, +%d unrest pressure" % [t["debt_months"], "" if int(t["debt_months"]) == 1 else "s", t["pressure"]]
			if int(t["erosion"]) > 0:
				text += ", Legitimacy -%d" % t["erosion"]
		else:
			text += ", debt repaid"
		rows.append(["treasury", "coin", "warn" if int(t["closing"]) < 0 else "muted", text + "."])
	return rows


## P14's month rows with the research, the treasury and the P15 buildings.
static func detail_rows(month: Dictionary) -> Array:
	var rows: Array = P14Text.detail_rows(month)
	var extra := research_rows(month)
	for i in extra.size():
		rows.insert(mini(8 + i, rows.size()), extra[i])
	var parts := PackedStringArray()
	for kind in Rules.NEW_KINDS:
		var started: int = month.get("projects_started", {}).get(kind, 0)
		var finished: int = month.get("projects_completed", {}).get(kind, 0)
		if started > 0:
			parts.append("%d %s started" % [started, Rules.KIND_LABELS[kind]])
		if finished > 0:
			parts.append("%d %s finished (from next month)" % [finished, Rules.KIND_LABELS[kind]])
	if not parts.is_empty():
		rows.insert(mini(8 + extra.size(), rows.size()), ["research_built", "build", "muted", "; ".join(parts) + "."])
	return rows


static func research_goal(objective: Dictionary) -> String:
	return "Research (practice): seal June to September 1255 with food and heating fully met, discover Improved granaries, finish a Granary upgrade and close September with Coin at or above zero. The Scholar's Hall already has 6 scholars. Months met: %d/%d · discovered %d/1 · upgrades %d/1 · months in debt %d." % [
		objective.get("met", 0), SlotScript.RESEARCH_MONTHS, objective.get("discovered", 0), objective.get("upgraded", 0), objective.get("debt", 0)]


static func research_short_goal() -> String:
	return "Research Improved granaries, build the upgrade, end out of debt."


static func research_end(status: String) -> String:
	match status:
		"complete":
			return "Challenge complete: Improved granaries discovered, a Granary upgrade finished and the treasury out of debt."
		"failed":
			return "Challenge failed: a shortage, or by the end of September no discovery, no Granary upgrade or Coin below zero. Restart to try again; it never counts for Legacy."
		"overthrown":
			return "The townsfolk removed the Lord from power. Restart to try again."
	return ""
