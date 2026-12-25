extends RefCounted
## Player-facing crisis text. Current effects and severities are exact and
## come from the committed crises, the exact forecast of the current plan or
## a saved record. Durations are shown only as their honest range, and the
## future only as the broad world-pressure level; no draw, chance of a
## particular month or random state is ever shown.

const Crises := preload("res://domain/p8_crises.gd")
const Rules := preload("res://domain/p4_rules.gd")
const P3Rules := preload("res://domain/p3_rules.gd")


## "Crises this month: 3" or "No crisis this month".
static func title(views: Array) -> String:
	if views.is_empty():
		return "No crisis this month"
	return "Crisis this month" if views.size() == 1 else "Crises this month: %d at once" % views.size()


## "Drought · Severe: food work 65% after the season."
static func effect_text(view: Dictionary) -> String:
	var head := "%s · %s: " % [view.label, view.severity_label]
	match view.kind:
		"drought":
			return head + "food work %d%% after the season." % view.effect_pct
		"storms":
			return head + "wood work %d%%." % view.effect_pct
		"epidemic":
			return head + "%d%% of adults are sick and do no work; jobs keep their workers." % view.effect_pct
	return head


## One crisis row: its exact effect and the honest remaining range.
static func crisis_line(view: Dictionary) -> String:
	var start := "New: " if view.new else ""
	return "%s%s %s." % [start, effect_text(view), _cap(Crises.remaining_text(view.low, view.high))]


## First letter upper case, the rest unchanged.
static func _cap(text: String) -> String:
	return text.left(1).to_upper() + text.substr(1)


## Exact effects of the current plan, from its forecast. "" without crises.
static func effects_line(views: Array, effects: Dictionary) -> String:
	if views.is_empty() or effects.is_empty():
		return ""
	var parts := PackedStringArray()
	for view in views:
		match view.kind:
			"drought":
				var food: Dictionary = effects.jobs.food
				parts.append("food %d instead of %d (drought)" % [food.actual, food.uncut])
			"storms":
				var wood: Dictionary = effects.jobs.wood
				parts.append("wood %d instead of %d (storms)" % [wood.actual, wood.uncut])
			"epidemic":
				parts.append("%d of %d adults sick%s" % [effects.absent, effects.adults, _roles(effects)])
	return "This plan: " + "; ".join(parts) + "."


## " (Food 4, Wood 1)" for the roles that lose sick workers; "" for none.
static func _roles(effects: Dictionary) -> String:
	var parts := PackedStringArray()
	for role in effects.roles:
		if role.absent > 0:
			parts.append("%s %d" % [role.label, role.absent])
	return "" if parts.is_empty() else " (%s)" % ", ".join(parts)


## Broad world-pressure outlook; never a particular month's chance or draw.
static func outlook_line(outlook: Dictionary) -> String:
	var text := "World pressure %d, year %d · %s: %s." % [outlook.pressure, outlook.year, outlook.label, outlook.text]
	if not outlook.allow_new:
		return text + " Scenario rule: no new crisis begins in this settlement."
	var weak := PackedStringArray()
	for kind in outlook.vulnerable:
		match kind:
			"drought":
				weak.append("low food stores make a drought likelier")
			"storms":
				weak.append("low wood stores make storms likelier")
			"epidemic":
				weak.append("hardship or crowding makes an epidemic likelier")
	if not weak.is_empty():
		text += " " + _cap("; ".join(weak)) + "."
	return text


## Short line for one job row on People: "4 of 18 sick · drought 65%".
static func job_note(job: String, views: Array, effects: Dictionary) -> String:
	var parts := PackedStringArray()
	if not effects.is_empty() and effects.jobs[job].absent > 0:
		parts.append("%d of %d sick" % [effects.jobs[job].absent, effects.jobs[job].planned])
	for view in views:
		if view.kind == "drought" and job == "food":
			parts.append("drought %d%%" % view.effect_pct)
		elif view.kind == "storms" and job == "wood":
			parts.append("storms %d%%" % view.effect_pct)
	return " · ".join(parts)


## Season text without crediting the season with crisis losses.
static func season_effects(view: Dictionary, summary: Dictionary, inputs: Dictionary) -> String:
	var line := "Food work %d%% of a usual month." % view.food_pct
	if view.heating_pct == 0:
		return line + " No heating is needed this month."
	var base := P3Rules.ceil_div(summary.population.total * inputs.need_per_100_people.heating, 100)
	return line + " Heating needs %d wood (%d%% of the usual %d)." % [summary.needs.heating.required, view.heating_pct, base]


## Report rows of the crises a sealed month was resolved with:
## [{id, icon, text}]; one muted row when there was none.
static func report_rows(views: Array, effects: Dictionary, ended: Array) -> Array:
	var rows := []
	if views.is_empty():
		rows.append({"id": "none", "icon": "check", "text": "No crisis last month."})
		return rows
	for view in views:
		var text := effect_text(view)
		match view.kind:
			"drought":
				text += " Food made %d instead of %d." % [effects.jobs.food.actual, effects.jobs.food.uncut]
			"storms":
				text += " Wood made %d instead of %d." % [effects.jobs.wood.actual, effects.jobs.wood.uncut]
			"epidemic":
				text += " %d of %d adults were sick%s." % [effects.absent, effects.adults, _roles(effects)]
		rows.append({"id": view.kind, "icon": view.icon, "text": text})
	if not ended.is_empty():
		var names := PackedStringArray()
		for kind in ended:
			names.append(Crises.LABELS[kind])
		rows.append({"id": "ended", "icon": "check", "text": "Ended after that month: %s." % ", ".join(names)})
	return rows


## Report rows of the crises the open month begins with: [{id, icon, text}].
static func next_rows(views: Array, date: String) -> Array:
	var rows := []
	if views.is_empty():
		rows.append({"id": "none", "icon": "check", "text": "No crisis at the start of %s." % date})
		return rows
	for view in views:
		var state := "New" if view.new else "Continues"
		rows.append({"id": view.kind, "icon": view.icon, "text": "%s: %s (%s), %s." % [state, view.label, view.severity_label.to_lower(),
			Crises.remaining_text(view.low, view.high)]})
	return rows
