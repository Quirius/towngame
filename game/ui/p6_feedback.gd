extends RefCounted
## Player-facing season text. Exact numbers come only from the open month's
## forecast or a saved record; the future is described only by its outlook
## band, never by a guessed value.

const Climate := preload("res://domain/p6_climate.gd")
const Feedback := preload("res://ui/p5_feedback.gd")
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


## Saved monthly report with the sealed month's date and weather first.
static func report(outcome: Dictionary, summary: Dictionary, view: Dictionary, inputs: Dictionary) -> String:
	var text := Feedback.report(outcome, summary)
	if outcome.is_empty() or summary.is_empty() or view.is_empty():
		return text
	var prefix := "Month %d saved" % outcome.from_month
	if text.begins_with(prefix):
		text = "%s sealed" % Climate.date_label(view) + text.substr(prefix.length())
	var lines := text.split("\n")
	var weather := "%s, %s weather   ·   %s" % [Climate.season_label(view.season_index),
		Climate.SEVERITY_LABELS[view.severity].to_lower(), effects(view, summary, inputs)]
	lines.insert(1, weather)
	return "\n".join(lines)
