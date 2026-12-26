class_name P12Town
extends "res://domain/p4_month_state.gd"
## Committed town of a P12 month: the P4 town fields with the P12 meaning
## (five building kinds, open projects with their locked tier and work
## units, finite storage) under its own format and schema, so it never
## reads, writes or reinterprets a P4 town. It is a P4MonthState subclass
## only so the shared slot classes (P6-P11 states) can hold it; every rule,
## check and serialisation here is P12Rules'.
const P12R := preload("res://domain/p12_rules.gd")

const P12_FORMAT := "towngame.p12_town"
const P12_SCHEMA_VERSION := 1
const P12_RUN_KIND := "p12_balance"


## PROVISIONAL P12 opening (March 1250): the P4 town of 40 people (24
## adults, 10 homes) with two more on food, no flat Coin, the P12 needs,
## five project kinds with cost growth and finite storage.
static func make_opening() -> P12Town:
	var state := P12Town.new()
	state.run_id = "p12-town"
	state.month = 1
	state.generation = 0
	state.stocks = {"coin": 40, "food": 60, "stone": 24, "wood": 30}
	state.housing_units = 10
	state.population = {"adults": 24, "children": 10, "elderly": 6}
	state.assignments = {"food": 10, "stone": 2, "wood": 4}
	state.hardship_streak = 0
	state.projects = []
	state.buildings = {"farm": 0, "granary": 0, "logging_camp": 0, "quarry": 0, "stockyard": 0}
	state.next_project_seq = 1
	state.fixture_inputs = default_inputs()
	state.rng = RngScript.from_seed(42, 54)
	return state


static func _stored(food: int, stone: int, wood: int) -> Dictionary:
	return {"food": food, "stone": stone, "wood": wood}


static func _cost(coin: int, food: int, stone: int, wood: int) -> Dictionary:
	return {"coin": coin, "food": food, "stone": stone, "wood": wood}


## Every P12 coefficient of the town (docs/P12_BALANCE.md, "Coefficients").
static func default_inputs() -> Dictionary:
	return {
		"background_flow": _cost(0, 0, 0, 0),
		"emigration_after_hardship_months": 2,
		"emigration_max_per_month": 4,
		"housing_max_units_per_month": 2,
		"housing_unit_cost": _cost(0, 0, 2, 4),
		"housing_vacancy_target_units": 0,
		"housing_workers_per_unit": 3,
		"immigration_max_per_month": 3,
		"job_capacity": {"food": 30, "stone": 30, "wood": 40},
		"job_output_per_worker": {"food": 2, "stone": 1, "wood": 2},
		"need_per_100_people": {"food": 45, "heating": 10},
		"project_kinds": {
			"farm": {"capacity_bonus": 6, "growth_pct": 20, "job": "food", "max_workers": 4, "storage_bonus": _stored(0, 0, 0),
				"unit_cost": _cost(0, 0, 0, 1), "upfront_cost": _cost(10, 0, 2, 6), "work_units": 8},
			"granary": {"capacity_bonus": 0, "growth_pct": 25, "job": "none", "max_workers": 4, "storage_bonus": _stored(150, 0, 0),
				"unit_cost": _cost(0, 0, 1, 1), "upfront_cost": _cost(8, 0, 6, 8), "work_units": 8},
			"logging_camp": {"capacity_bonus": 5, "growth_pct": 20, "job": "wood", "max_workers": 4, "storage_bonus": _stored(0, 0, 0),
				"unit_cost": _cost(0, 1, 0, 0), "upfront_cost": _cost(8, 0, 3, 2), "work_units": 8},
			"quarry": {"capacity_bonus": 5, "growth_pct": 20, "job": "stone", "max_workers": 5, "storage_bonus": _stored(0, 0, 0),
				"unit_cost": _cost(0, 1, 0, 1), "upfront_cost": _cost(12, 0, 0, 4), "work_units": 10},
			"stockyard": {"capacity_bonus": 0, "growth_pct": 25, "job": "none", "max_workers": 4, "storage_bonus": _stored(0, 100, 100),
				"unit_cost": _cost(0, 0, 0, 1), "upfront_cost": _cost(8, 0, 4, 8), "work_units": 8},
		},
		"residents_per_unit": 4,
		"storage_base": _stored(150, 120, 120),
	}


func duplicate_state() -> P4MonthState:
	var copy := P12Town.new()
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


func validate() -> Array[String]:
	var errors: Array[String] = []
	if not MonthStateScript.is_valid_run_id(run_id):
		errors.append("run_id must be 1-64 chars of [a-z0-9-]")
	if generation < 0:
		errors.append("generation must be >= 0")
	var input_errors := P12R.validate_inputs(fixture_inputs)
	errors.append_array(input_errors)
	if input_errors.is_empty():
		errors.append_array(P12R.validate_opening(to_opening(), fixture_inputs))
	if rng == null:
		errors.append("rng is missing")
	elif rng.has_overrun():
		errors.append("rng draw counter exhausted")
	return errors


func storage_capacity() -> Dictionary:
	return P12R.storage_capacity(fixture_inputs, buildings)


func job_capacity() -> Dictionary:
	return P12R.job_capacity(fixture_inputs, buildings)


func to_dict() -> Dictionary:
	var ignored: Array[String] = []
	return {
		"assignments": WireScript.to_wire(assignments, RulesScript.jobs_schema(), "assignments", ignored),
		"buildings": WireScript.to_wire(buildings, P12R.buildings_schema(), "buildings", ignored),
		"fixture_inputs": WireScript.to_wire(fixture_inputs, P12R.inputs_schema(), "fixture_inputs", ignored),
		"format": P12_FORMAT,
		"generation": str(generation),
		"hardship_streak": str(hardship_streak),
		"housing_units": str(housing_units),
		"month": str(month),
		"next_project_seq": str(next_project_seq),
		"population": WireScript.to_wire(population, RulesScript.population_schema(), "population", ignored),
		"projects": WireScript.to_wire(projects, P12R.projects_schema(), "projects", ignored),
		"rng": rng.to_dict() if rng != null else null,
		"run_id": run_id,
		"run_kind": P12_RUN_KIND,
		"schema_version": str(P12_SCHEMA_VERSION),
		"stocks": WireScript.to_wire(stocks, RulesScript.stocks_schema(), "stocks", ignored),
	}


## Strict inverse of to_dict() (null and errors when malformed, of another
## format or kind, or invalid under the P12 rules).
static func decode_dict(data: Variant, errors: Array[String]) -> P12Town:
	if typeof(data) != TYPE_DICTIONARY:
		errors.append("p12_town: expected a dictionary")
		return null
	var d: Dictionary = data
	if d.size() != _KEYS.size() or not d.has_all(_KEYS):
		errors.append("p12_town: expected exactly keys %s" % [_KEYS])
		return null
	if typeof(d["format"]) != TYPE_STRING or d["format"] != P12_FORMAT or typeof(d["schema_version"]) != TYPE_STRING \
			or d["schema_version"] != str(P12_SCHEMA_VERSION) or typeof(d["run_kind"]) != TYPE_STRING or d["run_kind"] != P12_RUN_KIND:
		errors.append("p12_town: unsupported format, schema version or run kind")
		return null
	if typeof(d["run_id"]) != TYPE_STRING:
		errors.append("p12_town: run_id must be a string")
		return null
	var counters := {}
	for key in ["generation", "hardship_streak", "housing_units", "month", "next_project_seq"]:
		var value: Variant = WireScript.from_wire(d[key], "int", "p12_town." + key, errors)
		if typeof(value) == TYPE_NIL:
			return null
		counters[key] = value
	var schemas := {
		"assignments": RulesScript.jobs_schema(), "buildings": P12R.buildings_schema(), "fixture_inputs": P12R.inputs_schema(),
		"population": RulesScript.population_schema(), "projects": P12R.projects_schema(), "stocks": RulesScript.stocks_schema(),
	}
	var parts := {}
	for key in schemas:
		var value: Variant = WireScript.from_wire(d[key], schemas[key], "p12_town." + key, errors)
		if typeof(value) == TYPE_NIL:
			return null
		parts[key] = value
	var state := P12Town.new()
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
			errors.append("p12_town: " + problem)
		return null
	return state
