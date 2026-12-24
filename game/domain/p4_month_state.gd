class_name P4MonthState
extends RefCounted
## Committed month baseline of a P4 construction-project run.
##
## Pure value object like P3MonthState, but a distinct format, schema and run
## kind: it never contains, reads or reinterprets P1, P2 or P3 state. Planning
## and forecasting work on duplicate_state() copies; the committed baseline
## (including its RNG position) changes only through the commit path.
##
## Serialization is strict and canonical: every integer is a decimal string,
## exact key sets at every level, sorted keys, projects in ascending id order,
## unknown versions/run kinds are reported rather than loaded. Action points
## are not stored: every month starts with P4Rules.ACTION_POINTS_PER_MONTH.
## See P4Rules for the meaning of each field.

const MonthStateScript := preload("res://domain/month_state.gd")
const RngScript := preload("res://domain/deterministic_rng.gd")
const RulesScript := preload("res://domain/p4_rules.gd")
const WireScript := preload("res://domain/p4_wire.gd")

const FORMAT := "towngame.p4_month_state"
const SCHEMA_VERSION := 1
const RUN_KIND := RulesScript.RUN_KIND

const _KEYS := [
	"assignments", "buildings", "fixture_inputs", "format", "generation", "hardship_streak", "housing_units",
	"month", "next_project_seq", "population", "projects", "rng", "run_id", "run_kind", "schema_version", "stocks",
]

var run_id: String = ""
## 1-based month number of this baseline.
var month: int = 1
## Save generation that produced this baseline (0 = initial generation).
var generation: int = 0
## Actual stockpile, non-negative integers keyed by P4Rules.RESOURCE_IDS.
var stocks: Dictionary = {}
## Housing capacity in whole household units (not an inventory stock).
var housing_units: int = 0
## Aggregate population {adults, children, elderly}; adults are the workforce.
var population: Dictionary = {}
## Standing job assignments {food, stone, wood}; persist across months.
var assignments: Dictionary = {}
## Sealed months in a row with hardship (unmet basic need or overcrowding).
var hardship_streak: int = 0
## Open committed projects in ascending id order:
## {commissioned_month, id, kind, priority, progress, workers}.
var projects: Array = []
## Completed projects per kind {farm, quarry}; each adds its capacity bonus.
var buildings: Dictionary = {}
## Number of the next commissioned project (ids are never reused).
var next_project_seq: int = 1
## PROVISIONAL P3 + P4 FIXTURE KNOBS (P4Rules.inputs_schema()); constant for
## the run; not balance.
var fixture_inputs: Dictionary = {}
## Preserved unchanged: P4 rules draw nothing.
var rng: RngScript = null


## Provisional fixture start of a P4 run: the P3 starter town (40 people, 24
## adults in 10 units; 14 adults assigned, 10 idle; same stocks, jobs and
## housing), no projects, no buildings, the month's action point available.
## Project kinds are provisional knobs (see P4Rules header).
static func make_fixture() -> P4MonthState:
	var state := P4MonthState.new()
	state.run_id = "p4-fixture-run-0001"
	state.month = 1
	state.generation = 0
	state.stocks = {"coin": 40, "food": 60, "stone": 24, "wood": 30}
	state.housing_units = 10
	state.population = {"adults": 24, "children": 10, "elderly": 6}
	state.assignments = {"food": 8, "stone": 2, "wood": 4}
	state.hardship_streak = 0
	state.projects = []
	state.buildings = {"farm": 0, "quarry": 0}
	state.next_project_seq = 1
	state.fixture_inputs = {
		"background_flow": {"coin": 3, "food": 0, "stone": 0, "wood": 0},
		"emigration_after_hardship_months": 2,
		"emigration_max_per_month": 4,
		"housing_max_units_per_month": 2,
		"housing_unit_cost": {"coin": 0, "food": 0, "stone": 2, "wood": 4},
		"housing_vacancy_target_units": 1,
		"housing_workers_per_unit": 3,
		"immigration_max_per_month": 3,
		"job_capacity": {"food": 30, "stone": 30, "wood": 40},
		"job_output_per_worker": {"food": 2, "stone": 1, "wood": 2},
		"need_per_100_people": {"food": 30, "heating": 10},
		"project_kinds": {
			"farm": {
				"capacity_bonus": 6, "job": "food", "max_workers": 4,
				"unit_cost": {"coin": 0, "food": 0, "stone": 0, "wood": 1},
				"upfront_cost": {"coin": 10, "food": 0, "stone": 2, "wood": 6},
				"work_units": 8,
			},
			"quarry": {
				"capacity_bonus": 5, "job": "stone", "max_workers": 5,
				"unit_cost": {"coin": 0, "food": 1, "stone": 0, "wood": 1},
				"upfront_cost": {"coin": 12, "food": 0, "stone": 0, "wood": 4},
				"work_units": 10,
			},
		},
		"residents_per_unit": 4,
	}
	state.rng = RngScript.from_seed(42, 54)
	return state


## Deep copy, including an independent RNG.
func duplicate_state() -> P4MonthState:
	var copy := P4MonthState.new()
	copy.run_id = run_id
	copy.month = month
	copy.generation = generation
	copy.stocks = stocks.duplicate(true)
	copy.housing_units = housing_units
	copy.population = population.duplicate(true)
	copy.assignments = assignments.duplicate(true)
	copy.hardship_streak = hardship_streak
	copy.projects = projects.duplicate(true)
	copy.buildings = buildings.duplicate(true)
	copy.next_project_seq = next_project_seq
	copy.fixture_inputs = fixture_inputs.duplicate(true)
	copy.rng = rng.duplicate_rng() if rng != null else null
	return copy


func equals(other: P4MonthState) -> bool:
	return other != null and to_json_text() == other.to_json_text()


## The committed values a month starts from (P4Rules.opening_schema()); deep copy.
func to_opening() -> Dictionary:
	return {
		"assignments": assignments.duplicate(true), "buildings": buildings.duplicate(true),
		"hardship_streak": hardship_streak, "housing_units": housing_units, "month": month,
		"next_project_seq": next_project_seq, "population": population.duplicate(true),
		"projects": projects.duplicate(true), "stocks": stocks.duplicate(true),
	}


## Committed project ids in ascending order.
func project_ids() -> Array[String]:
	return RulesScript.project_ids_of(projects)


## Returns a list of problems; empty when the state is valid.
func validate() -> Array[String]:
	var errors: Array[String] = []
	if not MonthStateScript.is_valid_run_id(run_id):
		errors.append("run_id must be 1-64 chars of [a-z0-9-]")
	if generation < 0:
		errors.append("generation must be >= 0")
	var input_errors := RulesScript.validate_inputs(fixture_inputs)
	errors.append_array(input_errors)
	if input_errors.is_empty():
		errors.append_array(RulesScript.validate_opening(to_opening(), fixture_inputs))
	if rng == null:
		errors.append("rng is missing")
	elif rng.has_overrun():
		errors.append("rng draw counter exhausted")
	return errors


## Canonical serialized form. Parts that are malformed in memory serialize as
## null (such a state never validates, so it is never saved).
func to_dict() -> Dictionary:
	var ignored: Array[String] = []
	return {
		"assignments": WireScript.to_wire(assignments, RulesScript.jobs_schema(), "assignments", ignored),
		"buildings": WireScript.to_wire(buildings, RulesScript.buildings_schema(), "buildings", ignored),
		"fixture_inputs": WireScript.to_wire(fixture_inputs, RulesScript.inputs_schema(), "fixture_inputs", ignored),
		"format": FORMAT,
		"generation": str(generation),
		"hardship_streak": str(hardship_streak),
		"housing_units": str(housing_units),
		"month": str(month),
		"next_project_seq": str(next_project_seq),
		"population": WireScript.to_wire(population, RulesScript.population_schema(), "population", ignored),
		"projects": WireScript.to_wire(projects, RulesScript.projects_schema(), "projects", ignored),
		"rng": rng.to_dict() if rng != null else null,
		"run_id": run_id,
		"run_kind": RUN_KIND,
		"schema_version": str(SCHEMA_VERSION),
		"stocks": WireScript.to_wire(stocks, RulesScript.stocks_schema(), "stocks", ignored),
	}


## Canonical JSON text (sorted keys, no indentation).
func to_json_text() -> String:
	return JSON.stringify(to_dict(), "", true)


## Strict inverse of to_dict(). Returns null and appends to errors when the
## data is malformed, incomplete, has unknown keys, another run kind or an
## unsupported version.
static func from_dict(data: Variant, errors: Array[String]) -> P4MonthState:
	if typeof(data) != TYPE_DICTIONARY:
		errors.append("p4_month_state: expected a dictionary")
		return null
	var d: Dictionary = data
	if d.size() != _KEYS.size():
		errors.append("p4_month_state: expected exactly keys %s" % [_KEYS])
		return null
	for key in _KEYS:
		if not d.has(key):
			errors.append("p4_month_state: missing key '%s'" % key)
			return null
	if typeof(d["format"]) != TYPE_STRING or d["format"] != FORMAT:
		errors.append("p4_month_state: format must be '%s'" % FORMAT)
		return null
	if typeof(d["schema_version"]) != TYPE_STRING or d["schema_version"] != str(SCHEMA_VERSION):
		errors.append("p4_month_state: unsupported schema_version (expected '%d')" % SCHEMA_VERSION)
		return null
	if typeof(d["run_kind"]) != TYPE_STRING or d["run_kind"] != RUN_KIND:
		errors.append("p4_month_state: run_kind must be '%s'" % RUN_KIND)
		return null
	if typeof(d["run_id"]) != TYPE_STRING:
		errors.append("p4_month_state: run_id must be a string")
		return null
	var counters := {}
	for key in ["generation", "hardship_streak", "housing_units", "month", "next_project_seq"]:
		var value: Variant = WireScript.from_wire(d[key], "int", "p4_month_state." + key, errors)
		if typeof(value) == TYPE_NIL:
			return null
		counters[key] = value
	var parts := {}
	var schemas := {
		"assignments": RulesScript.jobs_schema(), "buildings": RulesScript.buildings_schema(),
		"fixture_inputs": RulesScript.inputs_schema(), "population": RulesScript.population_schema(),
		"projects": RulesScript.projects_schema(), "stocks": RulesScript.stocks_schema(),
	}
	for key in ["assignments", "buildings", "fixture_inputs", "population", "projects", "stocks"]:
		var value: Variant = WireScript.from_wire(d[key], schemas[key], "p4_month_state." + key, errors)
		if typeof(value) == TYPE_NIL:
			return null
		parts[key] = value

	var state := P4MonthState.new()
	state.run_id = d["run_id"]
	state.month = counters["month"]
	state.generation = counters["generation"]
	state.hardship_streak = counters["hardship_streak"]
	state.housing_units = counters["housing_units"]
	state.next_project_seq = counters["next_project_seq"]
	state.stocks = parts["stocks"]
	state.population = parts["population"]
	state.assignments = parts["assignments"]
	state.projects = parts["projects"]
	state.buildings = parts["buildings"]
	state.fixture_inputs = parts["fixture_inputs"]
	state.rng = RngScript.from_dict(d["rng"], errors)
	if state.rng == null:
		return null

	var problems := state.validate()
	if not problems.is_empty():
		for problem in problems:
			errors.append("p4_month_state: " + problem)
		return null
	return state


static func from_json_text(text: String, errors: Array[String]) -> P4MonthState:
	var json := JSON.new()
	if json.parse(text) != OK:
		errors.append("p4_month_state: invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()])
		return null
	return from_dict(json.data, errors)
