extends RefCounted
## Player-facing Chronicle and score text. Every number comes from a saved
## Chronicle row, the run summary, a saved record or the exact forecast of
## the current plan (the contingent estimate). No roll value, random state or
## future crisis is ever shown.

const Chronicle := preload("res://domain/p10_chronicle.gd")
const Policy := preload("res://domain/p9_policy.gd")
const Crises := preload("res://domain/p8_crises.gd")
const Climate := preload("res://domain/p6_climate.gd")
const Rules := preload("res://domain/p4_rules.gd")
const PolicyFeedback := preload("res://ui/p9_feedback.gd")

const EVENT_LABELS := {
	"overthrown": "Overthrown", "crisis_began": "Crisis begins", "crisis_ended": "Crisis over", "built": "Building finished",
	"started": "Project started", "policy": "Policy changed", "shortage": "Shortage", "arrived": "Newcomers", "left": "People left",
}
const EVENT_ICONS := {
	"overthrown": "cross", "crisis_began": "warn", "crisis_ended": "check", "built": "build", "started": "build",
	"policy": "policy", "shortage": "warn", "arrived": "people", "left": "down",
}
const STATUS_LABELS := {"active": "Active", "overthrown": "Overthrown", "complete": "Challenge complete", "failed": "Challenge failed"}


## "June 1252" / "Jun 1252".
static func date(index: int) -> String:
	return Policy.date_text(index)


static func short_date(index: int) -> String:
	return "%s %d" % [Climate.MONTH_NAMES[Climate.month_of_year(index) - 1].left(3), Climate.year_of(index)]


## "100%", "91.66%", "0%".
@warning_ignore("integer_division")
static func percent(bp: int) -> String:
	if bp % 100 == 0:
		return "%d%%" % (bp / 100)
	return "%d.%02d%%" % [bp / 100, bp % 100]


## "×1.27"
@warning_ignore("integer_division")
static func multiplier(bp: int) -> String:
	return "×%d.%02d" % [bp / Chronicle.BP_ONE, (bp % Chronicle.BP_ONE) / 100]


## "1,234"
static func number(value: int) -> String:
	var digits := str(absi(value))
	var out := ""
	while digits.length() > 3:
		out = "," + digits.right(3) + out
		digits = digits.left(digits.length() - 3)
	return ("-" if value < 0 else "") + digits + out


static func points(value: int) -> String:
	return "%s point%s" % [number(value), "" if value == 1 else "s"]


## The score of one month from its facts (a row or an estimate).
static func breakdown_line(facts: Dictionary) -> String:
	if facts.population == 0:
		return "No residents at the opening: nothing to score."
	return "People %d + development %d = %d × coverage %s (food %s, heating %s, homes %s) × world pressure %d (%s)." % [
		facts.population, facts.development, facts.base, percent(facts.coverage_bp), percent(facts.food_bp),
		percent(facts.heating_bp), percent(facts.shelter_bp), facts.pressure, multiplier(facts.multiplier_bp)]


## Overview line of the current plan: contingent on surviving the Seal.
static func estimate_line(estimate: Dictionary) -> String:
	if estimate.is_empty():
		return ""
	return "If this Seal survives: +%s. %s Nothing scores before the Seal; a Seal that ends in an overthrow scores 0." % [
		points(estimate.points), breakdown_line(estimate)]


static func rule_line() -> String:
	return "Each sealed month scores (people + development) × the lowest of food, heating and homes coverage × world pressure (up to ×2). Shortages lower it; Unrest and crises do not change it directly. Only survived months score, and earlier points are always kept."


static func event_names(month: Dictionary) -> PackedStringArray:
	var names := PackedStringArray()
	for id in Chronicle.events_of(month):
		names.append(EVENT_LABELS[id])
	return names


## Compact timeline entry: "Jun 1252 · +50 · total 50 · Shortage, Newcomers".
static func row_line(month: Dictionary) -> String:
	var line := "%s · %s · total %s" % [short_date(month.index), ("+" + number(month.points)) if month.survived else "0", number(month.total)]
	var names := event_names(month)
	if names.size() > 2:
		names = PackedStringArray([names[0], names[1], "+%d" % (names.size() - 2)])
	if not names.is_empty():
		line += " · " + ", ".join(names)
	return line


static func row_icon(month: Dictionary) -> String:
	var events := Chronicle.events_of(month)
	return EVENT_ICONS[events[0]] if not events.is_empty() else "flat"


static func crisis_text(id: String) -> String:
	for kind in Crises.KINDS:
		if id.begins_with(kind + "_"):
			var severity := id.substr(kind.length() + 1)
			return "%s (%s)" % [Crises.LABELS[kind], Crises.SEVERITY_LABELS.get(severity, severity).to_lower()]
	return Crises.LABELS.get(id, id)


static func _kinds_text(counts: Dictionary) -> String:
	var parts := PackedStringArray()
	for kind in Rules.PROJECT_KIND_IDS:
		if counts[kind] > 0:
			parts.append("%d %s" % [counts[kind], Rules.KIND_LABELS[kind]])
	return ", ".join(parts)


## Rows [id, icon, tone, text] of the expanded summary of one saved month
## (the Last month report style); tone is gain, warn, loss or muted.
static func detail_rows(month: Dictionary) -> Array:
	var rows := []
	if month.survived:
		rows.append(["score", "check", "gain", "Scored +%s (run total %s). %s" % [points(month.points), number(month.total), breakdown_line(month)]])
	else:
		rows.append(["score", "cross", "loss", "The townsfolk removed the Lord from power: this month scores 0; the run keeps its %s." % points(month.total)])
	var food_met: bool = month.food_supplied >= month.food_required
	var food := "Food %d of %d" % [month.food_supplied, month.food_required]
	if month.food_withheld > 0:
		food += " (%d withheld by rationing)" % month.food_withheld
	rows.append(["food", "food", "gain" if food_met else "warn", food + "."])
	rows.append(["heating", "wood", "gain" if month.heating_supplied >= month.heating_required else "warn",
		"Heating wood %d of %d." % [month.heating_supplied, month.heating_required] if month.heating_required > 0 else "No heating needed."])
	rows.append(["homes", "home", "gain" if month.shelter_bp == Chronicle.BP_ONE else "warn",
		"Homes for %d of %d people." % [mini(month.homes, month.population), month.population]])
	var people := "People %d → %d" % [month.population, month.population_after]
	if month.immigrants > 0:
		people += ", %d arrived" % month.immigrants
	if month.emigrants > 0:
		people += ", %d left" % month.emigrants
	rows.append(["people", "people", "muted", people + "."])
	var stores := PackedStringArray()
	for r in ["food", "wood", "stone", "coin"]:
		var change: int = month.stocks_after[r] - month.stocks_before[r]
		stores.append("%s %d → %d (%s)" % [Rules.RESOURCE_LABELS[r], month.stocks_before[r], month.stocks_after[r],
			("+%d" % change) if change > 0 else str(change)])
	rows.append(["stores", "coin", "muted", "Stores: " + ", ".join(stores) + "."])
	var policy := "Policies: " + PolicyFeedback.policies_line(month.policy)
	if not (month.policy_changed as Array).is_empty():
		var changed := PackedStringArray()
		for family in month.policy_changed:
			changed.append(Policy.FAMILY_LABELS[family])
		policy += " (changed: %s)" % ", ".join(changed)
	rows.append(["policy", "policy", "muted", policy + "."])
	var crises := PackedStringArray()
	for id in month.crises:
		crises.append(crisis_text(id))
	rows.append(["crises", "warn" if not crises.is_empty() else "check", "warn" if not crises.is_empty() else "muted",
		("Crises: " + ", ".join(crises) + ".") if not crises.is_empty() else "No crisis this month."])
	for id in month.crises_ended:
		rows.append(["ended_" + id, "check", "gain", "%s ended after this month." % Crises.LABELS.get(id, id)])
	for id in month.crises_began:
		rows.append(["began_" + id, "warn", "warn", "%s began with the next month." % crisis_text(id)])
	var built := _kinds_text(month.projects_completed)
	var started := _kinds_text(month.projects_started)
	if not started.is_empty():
		rows.append(["started", "build", "muted", "Started: %s." % started])
	if not built.is_empty():
		rows.append(["built", "build", "gain", "Finished: %s (counts from the next month)." % built])
	if month.projects_cancelled > 0:
		rows.append(["cancelled", "cross", "warn", "%d project%s cancelled." % [month.projects_cancelled, "" if month.projects_cancelled == 1 else "s"]])
	rows.append(["politics", "people", "warn" if month.risk_bp > 0 else "muted", "Unrest %d → %d, Legitimacy %d; overthrow risk %s." % [
		month.unrest_before, month.unrest_after, month.legitimacy_after, percent(month.risk_bp)]])
	return rows


## Important months, most recent first: [text, icon kind, tone].
static func highlights(rows: Array, limit: int) -> Array:
	var out := []
	for i in range(rows.size() - 1, -1, -1):
		var month: Dictionary = rows[i]
		var events := Chronicle.events_of(month)
		if events.is_empty():
			continue
		var names := PackedStringArray()
		for id in events:
			names.append(EVENT_LABELS[id])
		out.append(["%s: %s" % [date(month.index), ", ".join(names)], EVENT_ICONS[events[0]], "loss" if not month.survived else "warn"])
		if out.size() >= limit:
			break
	return out


## Facts of a run summary in a few short lines.
static func summary_lines(summary: Dictionary) -> PackedStringArray:
	var lines := PackedStringArray()
	if summary.months == 0:
		lines.append("No month sealed yet.")
		return lines
	lines.append("%d month%s sealed, %d survived: %s to %s." % [summary.months, "" if summary.months == 1 else "s", summary.survived,
		date(summary.first_index), date(summary.last_index)])
	lines.append("Peak population %d; development +%d job places; best month %s (+%s)." % [summary.peak_population,
		summary.peak_development, date(summary.best_index), number(summary.best_points)])
	lines.append("%d crisis%s began, %d building%s finished, %d policy change%s, %d month%s with a shortage." % [
		summary.crises, "" if summary.crises == 1 else "es", summary.completed, "" if summary.completed == 1 else "s",
		summary.policy_changes, "" if summary.policy_changes == 1 else "s", summary.shortage_months, "" if summary.shortage_months == 1 else "s"])
	return lines


## End of a run: why it ended and its result.
static func end_title(key: String, status: String, total: int) -> String:
	match status:
		"overthrown":
			return "Overthrown · final score %s" % number(total)
		"complete":
			return "Challenge complete · %s" % points(total)
		"failed":
			return "Challenge failed · %s of %d" % [points(total), Chronicle.CHALLENGE_TARGET]
	return ("Score %s" % number(total)) if key == "normal" else ("%s of %d" % [points(total), Chronicle.CHALLENGE_TARGET])


static func end_reason(key: String, status: String, last: Dictionary) -> String:
	match status:
		"overthrown":
			return "After %s the townsfolk removed the Lord from power. That month scores 0; every earlier point is kept." % date(last.index)
		"complete":
			return "The challenge target of %d points was reached in %d survived months." % [Chronicle.CHALLENGE_TARGET, Chronicle.CHALLENGE_MIN_SURVIVED]
		"failed":
			return "After %d months the score stayed below %d. Restart to try again; the challenge never counts as a Normal record." % [
				Chronicle.CHALLENGE_WINDOW, Chronicle.CHALLENGE_TARGET]
	return ""


## Score challenge goal and progress.
static func challenge_line(challenge: Dictionary) -> String:
	return "Score at least %d points in %d sealed months from June 1252: %s after %d of %d months. Fully fed, heated and housed months score in full; an overthrow scores 0 and ends the attempt. Practice only: it never enters the Normal records." % [
		challenge.target, challenge.window, points(challenge.total), challenge.sealed, challenge.window]


static func record_line(record: Dictionary) -> String:
	return "Run %d · %s · %d month%s (%d survived) · ended %s · peak %d people" % [record.serial, points(record.score), record.months,
		"" if record.months == 1 else "s", record.survived, date(record.end_index), record.peak_population]


## Concise records view: best score and the most recent runs.
static func records_text(records: Array, recent: int) -> String:
	if records.is_empty():
		return "No ended Normal run yet. A Normal run is recorded once, when it ends in an overthrow; abandoned runs and the Score challenge never count."
	var best: Dictionary = records[0]
	for record in records:
		if record.score > best.score:
			best = record
	var lines := PackedStringArray(["Best: " + record_line(best)])
	for i in range(records.size() - 1, maxi(-1, records.size() - 1 - recent), -1):
		lines.append(record_line(records[i]))
	return "\n".join(lines)
