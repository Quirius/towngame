class_name P6State
extends RefCounted
## One P6 seasonal slot: the unchanged P4 town, its precommitted calendar and
## the challenge objective. The slot generation is also the Seal token and
## advances across restarts. The town keeps P4's own month and generation; the
## date is derived from the calendar (P6Climate) and never feeds P4 rules.
##
## Winter challenge objective {met, status}: only a sealed month of the
## challenge winter (WINTER_SEASON, December 1250 to February 1251) counts.
## A sealed winter month with any unmet food or heating need fails the
## attempt; the third supplied winter month completes it, so the attempt ends
## at the opening of March 1251. Shortages before December are ordinary P4
## hardship (migration still applies) but do not end the attempt. Normal has
## no objective and stays {met 0, status active}.
const Town := preload("res://domain/p4_month_state.gd")
const Climate := preload("res://domain/p6_climate.gd")
const TITLES := {"normal": "Normal", "winter": "Hard winter"}
const NORMAL_ORIGIN := 1250 * 12 + 2
const WINTER_ORIGIN := 1250 * 12 + 9
const WINTER_SEASON := 5004
const WINTER_MONTHS := 3

var scenario: String
var generation: int
var run_id: String
var town: Town
var calendar: Dictionary
var objective: Dictionary
var previous: Dictionary = {}


## Fixed opening of a slot at slot generation token.
static func opening(key: String, token: int = 0) -> P6State:
	var state := P6State.new()
	state.scenario = key
	state.run_id = "p6-" + key
	state.generation = token
	state.town = Town.make_fixture()
	state.town.run_id = state.run_id
	state.objective = {"met": 0, "status": "active"}
	if key == "winter":
		# October 1250: 48 people with only 16 adults, all assigned; no free
		# workers for housing and stores for barely a month.
		state.town.stocks = {"coin": 40, "food": 15, "stone": 10, "wood": 6}
		state.town.population = {"adults": 16, "children": 20, "elderly": 12}
		state.town.housing_units = 12
		state.town.assignments = {"food": 6, "stone": 8, "wood": 2}
		state.calendar = {"origin": WINTER_ORIGIN, "seed": 1251, "fixed": [
			{"season": WINTER_SEASON - 1, "outlook": "typical", "months": ["normal", "normal", "severe"]},
			{"season": WINTER_SEASON, "outlook": "harsh", "months": ["severe", "severe", "normal"]},
		]}
	else:
		# March 1250 with the P4 town; spring 1250 is precommitted, later
		# seasons come from the seed.
		state.calendar = {"origin": NORMAL_ORIGIN, "seed": 1250, "fixed": [
			{"season": Climate.season_index(NORMAL_ORIGIN), "outlook": "typical", "months": ["normal", "normal", "mild"]},
		]}
	return state


func duplicate_state() -> P6State:
	var copy := P6State.new()
	copy.scenario = scenario
	copy.run_id = run_id
	copy.generation = generation
	copy.town = town.duplicate_state()
	copy.calendar = calendar.duplicate(true)
	copy.objective = objective.duplicate(true)
	copy.previous = previous.duplicate(true)
	return copy


## Exact climate of the open month; {} when out of range.
func climate() -> Dictionary:
	return Climate.view(calendar, town.month)


## Climate the last sealed month was resolved with; {} at a fresh opening.
func resolved_climate() -> Dictionary:
	return Climate.view(calendar, town.month - 1) if town.month > 1 else {}


func modifiers() -> Dictionary:
	var view := climate()
	return Climate.modifiers(view) if not view.is_empty() else {}


## Winter months of the challenge among town months first..last (inclusive).
static func winter_months_between(key: String, calendar_data: Dictionary, first: int, last: int) -> int:
	if key != "winter":
		return 0
	var count := 0
	for month in range(first, last + 1):
		if Climate.season_index(Climate.month_index(calendar_data, month)) == WINTER_SEASON:
			count += 1
	return count


## Called only on a resolved month or when validating the saved transition.
## month_view is the climate the month was resolved with.
static func advance(key: String, before: Dictionary, record: Dictionary, month_view: Dictionary) -> Dictionary:
	var result := before.duplicate(true)
	if key != "winter" or before.status != "active" or month_view.season_index != WINTER_SEASON:
		return result
	if record.needs.food.unmet > 0 or record.needs.heating.unmet > 0:
		result.status = "failed"
	else:
		result.met = before.met + 1
		if result.met == WINTER_MONTHS:
			result.status = "complete"
	return result
