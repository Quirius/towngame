class_name P8State
extends "res://domain/p7_state.gd"
## One P8 crisis slot: the P7 slot (unchanged P4 town, precommitted calendar,
## Unrest, Legitimacy, political stream and record) plus the crises committed
## for the open month, the crisis record of the last sealed month and the
## slot's own event stream (P8Crises.EVENT_SEED / EVENT_STREAM; never the
## political stream, never the weather hash).
##
## The open month's crises are known before any plan exists. They come from
## the fixed opening, or from the single generation made when the previous
## month was sealed; planning, reloading and retrying never change them.
##
## Objective {met, status}. status: active, complete (Compound crisis only) or
## overthrown (both slots; always takes precedence). met counts the
## consecutive sealed Compound crisis months that were safe and fully
## supplied (P7Politics.is_safe_supplied) with no crisis active in the month
## and none at the following opening; any other month resets it to 0, and the
## third such month completes the challenge. Normal keeps met 0 and is endless
## until an actual overthrow.
const Crises := preload("res://domain/p8_crises.gd")
const SETTLEMENTS := {"normal": "Normal", "compound": "Compound crisis"}
## March 1256: 72 months after March 1250, world pressure 72.
const COMPOUND_ORIGIN := 1256 * 12 + 2
const COMPOUND_POLITICS := {"legitimacy": 30, "unrest": 85}
## Hidden durations are part of the documented test fixture (docs/P8): the
## drought ends after May 1256, the storms and the epidemic after April 1256.
const COMPOUND_CRISES := [
	{"duration": 4, "high": 7, "kind": "drought", "low": 3, "severity": "severe", "started": COMPOUND_ORIGIN - 1},
	{"duration": 2, "high": 6, "kind": "storms", "low": 2, "severity": "moderate", "started": COMPOUND_ORIGIN},
	{"duration": 3, "high": 6, "kind": "epidemic", "low": 3, "severity": "severe", "started": COMPOUND_ORIGIN - 1},
]

## Crises active in the open month (P8Crises.crises_schema()).
var crises: Array = []
## Crisis record of the last sealed month (P8Crises.record_schema()); {} at an opening.
var crisis: Dictionary = {}
var events: RngScript


## Fixed opening of a P8 slot at slot generation token.
static func create(key: String, token: int = 0) -> P8State:
	var state := P8State.new()
	state.scenario = key
	state.run_id = "p8-" + key
	state.generation = token
	state.town = Town.make_fixture()
	state.town.run_id = state.run_id
	state.objective = {"met": 0, "status": "active"}
	# Normal is the P7 Normal opening: March 1250 with the P6 Normal spring.
	state.calendar = {"origin": NORMAL_ORIGIN, "seed": 1250, "fixed": [
		{"season": Climate.season_index(NORMAL_ORIGIN), "outlook": "typical", "months": ["normal", "normal", "mild"]},
	]}
	state.political = (OPENING_POLITICS.normal as Dictionary).duplicate()
	state.crises = []
	if key == "compound":
		# An aged town of 56 people with 24 adults, all assigned, most of them
		# on stone; the stores cannot cover a month as planned, under three
		# crises at once. Spring and summer 1256 are precommitted.
		state.town.stocks = {"coin": 50, "food": 1, "stone": 20, "wood": 0}
		state.town.population = {"adults": 24, "children": 18, "elderly": 14}
		state.town.housing_units = 14
		state.town.assignments = {"food": 3, "stone": 17, "wood": 4}
		var spring := Climate.season_index(COMPOUND_ORIGIN)
		state.calendar = {"origin": COMPOUND_ORIGIN, "seed": 1256, "fixed": [
			{"season": spring, "outlook": "typical", "months": ["normal", "normal", "mild"]},
			{"season": spring + 1, "outlook": "typical", "months": ["normal", "normal", "normal"]},
		]}
		state.political = COMPOUND_POLITICS.duplicate()
		state.crises = COMPOUND_CRISES.duplicate(true)
	state.rng = RngScript.from_seed(POLITICAL_SEED, POLITICAL_STREAM)
	state.events = RngScript.from_seed(Crises.EVENT_SEED, Crises.EVENT_STREAM)
	return state


func duplicate_state() -> P6State:
	var copy := P8State.new()
	copy.scenario = scenario
	copy.run_id = run_id
	copy.generation = generation
	copy.town = town.duplicate_state()
	copy.calendar = calendar.duplicate(true)
	copy.objective = objective.duplicate(true)
	copy.previous = previous.duplicate(true)
	copy.political = political.duplicate(true)
	copy.rng = rng.duplicate_rng() if rng != null else null
	copy.politics = politics.duplicate(true)
	copy.crises = crises.duplicate(true)
	copy.crisis = crisis.duplicate(true)
	copy.events = events.duplicate_rng() if events != null else null
	return copy


## Month index of the open month.
func month_index() -> int:
	return Climate.month_index(calendar, town.month)


## Scenario-specific rule: the Compound crisis fixture starts no new crisis
## while it is being recovered (its documented routes stay deterministic).
## Normal generates new crises every month.
static func allows_new_crises(key: String) -> bool:
	return key != "compound"


## Called only on a resolved month or when validating the saved transition.
## month: the political month; during: crises the month was resolved with;
## after: crises of the following opening.
static func advance_crisis_objective(key: String, before: Dictionary, month: Dictionary, during: Array, after: Array) -> Dictionary:
	var result := before.duplicate(true)
	if before.status != "active":
		return result
	if month.overthrown:
		result.status = "overthrown"
		return result
	if key != "compound":
		return result
	if Politics.is_safe_supplied(month) and during.is_empty() and after.is_empty():
		result.met = before.met + 1
		if result.met >= SAFE_MONTHS:
			result.status = "complete"
	else:
		result.met = 0
	return result
