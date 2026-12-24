extends RefCounted
## Player-facing season text. Exact numbers come only from the open month's
## forecast or a saved record; the future is described only by its outlook
## band, never by a guessed value.

const Climate := preload("res://domain/p6_climate.gd")
const Feedback := preload("res://ui/p5_feedback.gd")
const RulesScript := preload("res://domain/p4_rules.gd")
const P3RulesScript := preload("res://domain/p3_rules.gd")


## "March 1250  ·  Spring 1250  ·  Normal weather"
static func heading(view: Dictionary) -> String:
	return "%s  ·  %s  ·  %s weather" % [Climate.date_label(view), Climate.season_label(view.season_index),
		Climate.SEVERITY_LABELS[view.severity]]


## Exact food and heating effects of the open month from its forecast summary.
static func effects(view: Dictionary, summary: Dictionary, inputs: Dictionary) -> String:
	var workers: int = summary.workforce.assigned.food
	var usual: int = workers * inputs.job_output_per_worker.food
	var line := "Food work %d%%: %d food workers make %d food (%d in a usual month)." % [
		view.food_pct, workers, summary.workforce.output.food, usual]
	if view.heating_pct == 0:
		return line + " No heating is needed this month."
	var base := P3RulesScript.ceil_div(summary.population.total * inputs.need_per_100_people.heating, 100)
	return line + " Heating needs %d wood (%d%% of the usual %d)." % [summary.needs.heating.required, view.heating_pct, base]


## Rates only, when no forecast exists (ended attempt or unresolvable plan).
static func rates(view: Dictionary) -> String:
	if view.heating_pct == 0:
		return "Food work %d%%. No heating is needed this month." % view.food_pct
	return "Food work %d%%. Heating %d%% of the usual need." % [view.food_pct, view.heating_pct]


## Broad outlook of the rest of this season and of the next one.
static func outlook(view: Dictionary) -> String:
	var now := "Rest of %s: %s." % [Climate.season_label(view.season_index), Climate.outlook_text(view.outlook, view.season)]
	var next := "%s outlook: %s." % [Climate.season_label(view.season_index + 1), Climate.outlook_text(view.next_outlook, view.next_season)]
	return now + "\n" + next + "\nEach month's exact weather is revealed when it begins."


## Short reserve check in autumn and winter from the exact forecast; "" otherwise.
static func reserve(view: Dictionary, summary: Dictionary) -> String:
	if view.season not in ["autumn", "winter"] or not summary.has("stocks"):
		return ""
	var food: int = summary.stocks.food.closing
	var wood: int = summary.stocks.wood.closing
	var text := "Stores after this Seal: Food %d, Wood %d." % [food, wood]
	if food < summary.needs.food.required or wood < summary.needs.heating.required:
		text += " Not enough for another month like this one."
	return text


## Structured model of the saved monthly report for the Last month popup, read
## only from the committed outcome, its summary and the climate it resolved
## with. {} when any of them is missing (no report yet).
static func report_view(outcome: Dictionary, summary: Dictionary, view: Dictionary) -> Dictionary:
	if outcome.is_empty() or summary.is_empty() or view.is_empty():
		return {}
	var stocks: Array = []
	for resource in Feedback.RESOURCES:
		var stock: Dictionary = summary.stocks[resource]
		stocks.append({"id": resource, "label": RulesScript.RESOURCE_LABELS[resource],
			"opening": stock.opening, "closing": stock.closing, "delta": stock.expected_change})
	var needs: Array = []
	for need in RulesScript.NEED_IDS:
		var entry: Dictionary = summary.needs[need]
		needs.append({"id": need, "label": RulesScript.NEED_LABELS[need], "resource": entry.resource,
			"required": entry.required, "supplied": entry.supplied, "unmet": entry.unmet})
	var workforce: Dictionary = summary.workforce
	var jobs: Array = []
	for job in Feedback.JOBS:
		jobs.append({"id": job, "label": RulesScript.JOB_LABELS[job], "count": workforce.assigned[job]})
	var record: Dictionary = outcome["record"]
	var projects: Array = (summary["projects"] as Array).duplicate()
	var commission: Dictionary = summary["commission"]
	if not commission.is_empty():
		projects.append(commission)
	var changes: Array = []
	var opening_jobs: Dictionary = record["opening"]["assignments"]
	for job in Feedback.JOBS:
		if opening_jobs[job] != workforce.assigned[job]:
			changes.append({"label": RulesScript.JOB_LABELS[job], "before": opening_jobs[job], "after": workforce.assigned[job]})
	var opening_projects := {}
	for project in record["opening"]["projects"]:
		opening_projects[project["id"]] = project["workers"]
	for project in projects:
		var previous: int = opening_projects.get(project["id"], 0)
		if previous != project["workers"]:
			changes.append({"label": project["label"], "before": previous, "after": project["workers"]})
	var next: Dictionary = summary["next_month"]
	var reductions: Array = []
	for job in Feedback.JOBS:
		if next["reduced"][job] > 0:
			reductions.append({"label": RulesScript.JOB_LABELS[job], "before": workforce.assigned[job],
				"after": workforce.assigned[job] - next["reduced"][job]})
	for reduction in record["next_workforce"]["project_reductions"]:
		for project in projects:
			if project["id"] == reduction["id"] and reduction["reduced"] > 0:
				reductions.append({"label": project["label"], "before": reduction["workers_before"], "after": reduction["workers_after"]})
	var rows: Array = []
	for project in projects:
		rows.append(_project_row(project))
	return {
		"date": Climate.date_label(view),
		"season": Climate.season_label(view.season_index),
		"severity": Climate.SEVERITY_LABELS[view.severity],
		"food_pct": view.food_pct,
		"heating_pct": view.heating_pct,
		"stocks": stocks,
		"needs": needs,
		"people": {"before": summary.population.total, "after": summary.migration.population_next.total},
		"homes": {"before": summary.housing.units, "after": summary.housing.units_after},
		"jobs": jobs,
		"project_workers": workforce.project_workers,
		"housing_workers": workforce.housing_workers,
		"idle": workforce.idle,
		"changes": changes,
		"released": next["released"],
		"reductions": reductions,
		"projects": rows,
	}


## One project row of the report: {label, text, icon, tone} with tone one of
## gain, warn, loss or muted.
static func _project_row(project: Dictionary) -> Dictionary:
	var label: String = project["label"]
	match project["status"]:
		RulesScript.STATUS_BLOCKED:
			return {"label": label, "icon": "warn", "tone": "warn",
				"text": "blocked: short %s, nothing charged" % _short(project["upfront"], project["blocked_by"])}
		RulesScript.STATUS_CANCELLED:
			return {"label": label, "icon": "cross", "tone": "loss",
				"text": "cancelled, %d work lost" % project["progress_before"]}
	var progress := "%d → %d of %d work" % [project["progress_before"], project["progress_after"], project["work_units"]]
	var start := "started, " if project["new"] else ""
	match project["status"]:
		RulesScript.STATUS_COMPLETED:
			return {"label": label, "icon": "check", "tone": "gain", "text": "%s%s, finished" % [start, progress]}
		RulesScript.STATUS_STALLED:
			return {"label": label, "icon": "warn", "tone": "warn", "text": "%s%s, stalled" % [start, progress]}
		RulesScript.STATUS_PAUSED:
			return {"label": label, "icon": "pause", "tone": "muted", "text": "%s%s, paused" % [start, progress]}
		RulesScript.STATUS_PROGRESSED:
			return {"label": label, "icon": "build", "tone": "muted", "text": "%s%s" % [start, progress]}
	return {"label": label, "icon": "build", "tone": "muted", "text": "%s%s, no work done" % [start, progress]}


static func _short(materials: Dictionary, resources: Array) -> String:
	var parts := PackedStringArray()
	for resource in resources:
		var entry: Dictionary = materials[resource]
		parts.append("%d %s" % [maxi(0, entry["needed"] - entry["available"]), resource])
	return ", ".join(parts)
