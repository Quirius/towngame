extends RefCounted
## Player-facing text from the P4 saved record and its existing summary.

const RulesScript := preload("res://domain/p4_rules.gd")
const ThemeScript := preload("res://ui/p3_theme.gd")
const RESOURCES: Array[String] = ["food", "wood", "stone", "coin"]
const JOBS: Array[String] = ["food", "wood", "stone"]


static func report(outcome: Dictionary, summary: Dictionary) -> String:
	if outcome.is_empty() or summary.is_empty():
		return "No month has been sealed yet."
	var lines := PackedStringArray()
	var stocks := PackedStringArray()
	for resource in RESOURCES:
		var stock: Dictionary = summary.stocks[resource]
		stocks.append("%s %s" % [RulesScript.RESOURCE_LABELS[resource], _signed(stock.expected_change)])
	lines.append("Month %d saved   ·   %s" % [outcome.from_month, "   ·   ".join(stocks)])
	var needs := PackedStringArray()
	for need in RulesScript.NEED_IDS:
		var entry: Dictionary = summary.needs[need]
		var text := "%s %d/%d" % [RulesScript.NEED_LABELS[need], entry.supplied, entry.required]
		if entry.unmet > 0:
			text += " (short %d %s)" % [entry.unmet, entry.resource]
		needs.append(text)
	lines.append("%s   ·   People %d → %d   ·   Homes %d → %d" % ["   ·   ".join(needs),
		summary.population.total, summary.migration.population_next.total, summary.housing.units, summary.housing.units_after])
	var workforce: Dictionary = summary.workforce
	lines.append("Labor   %s, projects %d, housing %d, idle %d" % [_jobs(workforce.assigned),
		workforce.project_workers, workforce.housing_workers, workforce.idle])
	var record: Dictionary = outcome["record"]
	var opening_jobs: Dictionary = record["opening"]["assignments"]
	var changes := PackedStringArray()
	for job in JOBS:
		if opening_jobs[job] != workforce["assigned"][job]:
			changes.append("%s %d → %d" % [RulesScript.JOB_LABELS[job], opening_jobs[job], workforce["assigned"][job]])
	var opening_projects := {}
	for project in record["opening"]["projects"]:
		opening_projects[project["id"]] = project["workers"]
	var projects: Array = (summary["projects"] as Array).duplicate()
	var commission: Dictionary = summary["commission"]
	if not commission.is_empty():
		projects.append(commission)
	for project in projects:
		var previous: int = opening_projects.get(project["id"], 0)
		if previous != project["workers"]:
			changes.append("%s %d → %d" % [project["label"], previous, project["workers"]])
	if not changes.is_empty():
		lines.append("Reassigned   " + ", ".join(changes))
	var next: Dictionary = summary["next_month"]
	if next.released > 0:
		lines.append("Projects released %d workers." % next.released)
	var reductions := PackedStringArray()
	for job in JOBS:
		if next["reduced"][job] > 0:
			reductions.append("%s -%d" % [RulesScript.JOB_LABELS[job], next["reduced"][job]])
	for reduction in record["next_workforce"]["project_reductions"]:
		for project in projects:
			if project["id"] == reduction["id"] and reduction["reduced"] > 0:
				reductions.append("%s %d → %d" % [project["label"], reduction["workers_before"], reduction["workers_after"]])
	if not reductions.is_empty():
		lines.append("Assignments reduced after migration   " + ", ".join(reductions) + ".")
	var progress := PackedStringArray()
	for project in projects:
		if project.status == RulesScript.STATUS_BLOCKED:
			progress.append("%s blocked (short %s, no charge)" % [project.label, _missing(project.upfront, project.blocked_by)])
		elif project.status == RulesScript.STATUS_CANCELLED:
			progress.append("%s cancelled (%d work lost)" % [project.label, project.progress_before])
		else:
			var event := "started, " if project.new else ""
			progress.append("%s %d → %d/%d (%s%s)" % [project.label, project.progress_before,
				project.progress_after, project.work_units, event, project.status])
	if not progress.is_empty():
		lines.append("   ·   ".join(progress))
	return "\n".join(lines)


## Same row contract as P4 _warning_rows: [text, icon, Color].
static func warnings(ov: Dictionary) -> Array:
	var rows: Array = []
	var overrides: Array = ov.get("overrides", [])
	if not overrides.is_empty():
		var names := PackedStringArray()
		for id in overrides:
			if id == RulesScript.COMMISSION_STEP:
				names.append((ov.get("pending_commission", {}) as Dictionary).get("label", "New project"))
			else:
				for project in ov.get("projects", []):
					if project["id"] == id:
						names.append(project["label"])
		rows.append(["%s ahead of households this month. Check protection on Projects." % ", ".join(names), "warn", ThemeScript.LOSS])
	for need in RulesScript.NEED_IDS:
		var entry: Dictionary = ov.needs[need]
		if entry.unmet > 0:
			var action := "Assign more %s workers on People." % entry.resource
			if entry.diverted_by_override > 0:
				action = "Restore household priority on Projects."
			rows.append(["%s short by %d %s (%d/%d supplied). %s" % [RulesScript.NEED_LABELS[need],
				entry.unmet, entry.resource, entry.supplied, entry.required, action], "warn", ThemeScript.LOSS])
	var projects: Array = (ov.get("projects", []) as Array).duplicate()
	var commission: Dictionary = ov.get("commission", {})
	if not commission.is_empty():
		projects.append(commission)
	for project in projects:
		if project.status == RulesScript.STATUS_BLOCKED:
			rows.append(["%s needs %s more up front. Review priority on Projects. No charge or action point spent." % [
				project.label, _missing(project.upfront, project.blocked_by)], "warn", ThemeScript.WARN])
		elif not project.limited_by.is_empty() and project.work_done < project.work_wanted:
			var reason := "stalled" if project.work_done == 0 else "partly funded"
			rows.append(["%s %s (%d/%d work). Short %s. Raise production on People or adjust priority on Projects." % [
				project.label, reason, project.work_done, project.work_wanted,
				_missing(project.work_materials, project.limited_by)], "warn", ThemeScript.WARN])
	for warning in ov.warnings:
		if warning.begins_with("Housing:"):
			rows.append([warning + " Check free workers on People and costs on Economy.", "warn", ThemeScript.WARN])
		elif warning.begins_with("People:") or warning.begins_with("Workers:"):
			rows.append([warning, "warn", ThemeScript.WARN])
	return rows


static func _jobs(assigned: Dictionary) -> String:
	var parts := PackedStringArray()
	for job in JOBS:
		parts.append("%s %d" % [RulesScript.JOB_LABELS[job], assigned[job]])
	return ", ".join(parts)


static func _missing(materials: Dictionary, resources: Array) -> String:
	var parts := PackedStringArray()
	for resource in resources:
		var entry: Dictionary = materials[resource]
		parts.append("%d %s" % [maxi(0, entry["needed"] - entry["available"]), resource])
	return ", ".join(parts)


static func _signed(value: int) -> String:
	return "+%d" % value if value > 0 else str(value)
