class_name P7State
extends "res://domain/p6_state.gd"
## One P7 political slot: the P6 slot (unchanged P4 town, precommitted
## calendar, objective) plus Unrest and Legitimacy, the slot's own political
## random stream and the political record of the last sealed month.
##
## The political stream is a DeterministicRng owned by the slot and stored in
## the P7 envelope, separate from the P4 town's rng field (P4 draws nothing,
## so that field keeps its fixture value). Exactly one bounded political roll
## is drawn per actual Seal; a confirmed restart reseeds it to the fixed seed.
##
## Objective {met, status}. status: active, complete (Political crisis only)
## or overthrown (both slots; always takes precedence). met counts the
## consecutive safe, fully supplied sealed months of the Political crisis
## (P7Politics.is_safe_supplied); any other month resets it to 0, and the
## third such month completes the challenge. Normal keeps met 0 and is
## endless until an actual overthrow.
const Politics := preload("res://domain/p7_politics.gd")
const RngScript := preload("res://domain/deterministic_rng.gd")
const SLOTS := {"normal": "Normal", "crisis": "Political crisis"}
const SAFE_MONTHS := 3
## Fixed provisional political stream of both slots and of every restart: the
## published PCG32 reference parameters (initstate 42, initseq 54).
const POLITICAL_SEED := 42
const POLITICAL_STREAM := 54
const OPENING_POLITICS := {
	"normal": {"legitimacy": 60, "unrest": 10},
	"crisis": {"legitimacy": 25, "unrest": 92},
}

var political: Dictionary = {}
var rng: RngScript
## Political record of the last sealed month (P7Politics.record_schema()); {} at an opening.
var politics: Dictionary = {}


## Fixed opening of a P7 slot at slot generation token.
static func start(key: String, token: int = 0) -> P7State:
	var state := P7State.new()
	state.scenario = key
	state.run_id = "p7-" + key
	state.generation = token
	state.town = Town.make_fixture()
	state.town.run_id = state.run_id
	state.objective = {"met": 0, "status": "active"}
	# Both slots open in March 1250 with the P6 Normal spring (normal, normal, mild).
	state.calendar = {"origin": NORMAL_ORIGIN, "seed": 1250, "fixed": [
		{"season": Climate.season_index(NORMAL_ORIGIN), "outlook": "typical", "months": ["normal", "normal", "mild"]},
	]}
	if key == "crisis":
		# 48 people with only 16 adults, all assigned, most on stone; the
		# stores cannot cover a single month as planned.
		state.town.stocks = {"coin": 40, "food": 1, "stone": 10, "wood": 0}
		state.town.population = {"adults": 16, "children": 20, "elderly": 12}
		state.town.housing_units = 12
		state.town.assignments = {"food": 2, "stone": 13, "wood": 1}
	state.political = (OPENING_POLITICS.get(key, OPENING_POLITICS.normal) as Dictionary).duplicate()
	state.rng = RngScript.from_seed(POLITICAL_SEED, POLITICAL_STREAM)
	return state


func duplicate_state() -> P6State:
	var copy := P7State.new()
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
	return copy


## Called only on a resolved month or when validating the saved transition.
static func advance_objective(key: String, before: Dictionary, month: Dictionary) -> Dictionary:
	var result := before.duplicate(true)
	if before.status != "active":
		return result
	if month.overthrown:
		result.status = "overthrown"
		return result
	if key != "crisis":
		return result
	if Politics.is_safe_supplied(month):
		result.met = before.met + 1
		if result.met >= SAFE_MONTHS:
			result.status = "complete"
	else:
		result.met = 0
	return result
