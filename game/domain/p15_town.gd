class_name P15Town
extends "res://domain/p14_town.gd"
## Committed town of a P15 month: the P14 town (same fields, same P14 opening
## and coefficients) plus the four P15 kinds, a signed treasury and the
## research block (standing scholars, active focus, each discovery's paid
## progress and completion month, consecutive indebted closings), under its
## own format towngame.p15_town, so it never reads, writes or reinterprets a
## P14 town. It is a P14Town subclass only so the shared slot and controller
## code can hold it; every rule, check and serialisation here is P15Rules'.
const P15R := preload("res://domain/p15_rules.gd")

const P15_FORMAT := "towngame.p15_town"
const P15_SCHEMA_VERSION := 1
const P15_RUN_KIND := "p15_research"
const P15_KEYS := [
	"assignments", "buildings", "fixture_inputs", "format", "generation", "hardship_streak", "housing_units", "market_momentum",
	"market_orders", "month", "next_project_seq", "population", "projects", "research", "rng", "run_id", "run_kind", "schema_version",
	"stocks", "works",
]

## {active, debt_months, discoveries {id: {done, funded, progress}}, scholars}.
var research: Dictionary = {}


static func default_p15_works() -> Dictionary:
	var works_block := default_works()
	for kind in P15R.NEW_KINDS:
		works_block["founded"][kind] = 0
	return works_block


## PROVISIONAL P15 opening (March 1250): exactly the P14 opening town (so the
## P13 one), no Scholar's Hall, no scholars, no research, plus the four P15
## kinds.
static func make_p15_opening() -> P15Town:
	var base := P14Town.make_p14_opening()
	var state := P15Town.new()
	state.run_id = "p15-town"
	state.month = base.month
	state.generation = base.generation
	state.stocks = base.stocks.duplicate(true)
	state.housing_units = base.housing_units
	state.population = base.population.duplicate(true)
	state.assignments = base.assignments.duplicate(true)
	state.hardship_streak = base.hardship_streak
	state.projects = []
	state.buildings = base.buildings.duplicate(true)
	for kind in P15R.NEW_KINDS:
		state.buildings[kind] = 0
	state.next_project_seq = base.next_project_seq
	state.fixture_inputs = p15_inputs()
	state.rng = base.rng.duplicate_rng()
	state.market_orders = base.market_orders.duplicate(true)
	state.market_momentum = base.market_momentum.duplicate(true)
	state.works = default_p15_works()
	state.research = P15R.default_research()
	return state


## Every P14 coefficient unchanged plus the four P15 kinds and the research
## coefficients (docs/P15_RESEARCH_KNOWLEDGE.md, "Coefficients").
static func p15_inputs() -> Dictionary:
	var inputs := P14Town.p14_inputs()
	inputs["project_kinds"]["scholars_hall"] = {"capacity_bonus": 0, "growth_pct": 30, "job": "none", "max_workers": 4,
		"storage_bonus": _stored(0, 0, 0), "unit_cost": _cost(0, 0, 1, 1), "upfront_cost": _cost(14, 0, 6, 8), "work_units": 8}
	inputs["project_kinds"]["irrigation_works"] = {"capacity_bonus": 0, "growth_pct": 30, "job": "none", "max_workers": 3,
		"storage_bonus": _stored(0, 0, 0), "unit_cost": _cost(0, 0, 0, 1), "upfront_cost": _cost(10, 0, 4, 6), "work_units": 6}
	inputs["project_kinds"]["granary_upgrade"] = {"capacity_bonus": 0, "growth_pct": 30, "job": "none", "max_workers": 4,
		"storage_bonus": _stored(0, 0, 0), "unit_cost": _cost(0, 0, 1, 0), "upfront_cost": _cost(6, 0, 6, 4), "work_units": 4}
	inputs["project_kinds"]["infirmary"] = {"capacity_bonus": 0, "growth_pct": 30, "job": "none", "max_workers": 4,
		"storage_bonus": _stored(0, 0, 0), "unit_cost": _cost(0, 0, 1, 1), "upfront_cost": _cost(12, 0, 6, 6), "work_units": 8}
	inputs["research"] = {
		"discoveries": {
			"granaries": {"coin_unit": 2, "coin_upfront": 8, "work": 10},
			"infirmary": {"coin_unit": 2, "coin_upfront": 12, "work": 14},
			"irrigation": {"coin_unit": 2, "coin_upfront": 10, "work": 12},
		},
		"granary_upgrade_food": 75, "hall_places": 6, "infirmary_population": 60, "infirmary_relief": 2, "irrigation_places": 8,
		"scholar_rate": 1,
	}
	return inputs


func duplicate_state() -> P4MonthState:
	var copy := P15Town.new()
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
	copy.market_orders = market_orders.duplicate(true)
	copy.market_momentum = market_momentum.duplicate(true)
	copy.works = works.duplicate(true)
	copy.research = research.duplicate(true)
	return copy


func to_opening() -> Dictionary:
	var opening := super.to_opening()
	opening["research"] = research.duplicate(true)
	return opening


func validate() -> Array[String]:
	var errors: Array[String] = []
	if not MonthStateScript.is_valid_run_id(run_id):
		errors.append("run_id must be 1-64 chars of [a-z0-9-]")
	if generation < 0:
		errors.append("generation must be >= 0")
	var input_errors := P15R.validate_inputs(fixture_inputs)
	errors.append_array(input_errors)
	if input_errors.is_empty():
		errors.append_array(P15R.validate_opening(to_opening(), fixture_inputs))
	if rng == null:
		errors.append("rng is missing")
	elif rng.has_overrun():
		errors.append("rng draw counter exhausted")
	return errors


func storage_capacity() -> Dictionary:
	return P15R.storage_capacity(fixture_inputs, buildings)


func scholar_places() -> int:
	return P15R.scholar_places(fixture_inputs, buildings)


func to_dict() -> Dictionary:
	var ignored: Array[String] = []
	return {
		"assignments": WireScript.to_wire(assignments, RulesScript.jobs_schema(), "assignments", ignored),
		"buildings": WireScript.to_wire(buildings, P15R.buildings_schema(), "buildings", ignored),
		"fixture_inputs": WireScript.to_wire(fixture_inputs, P15R.inputs_schema(), "fixture_inputs", ignored),
		"format": P15_FORMAT,
		"generation": str(generation),
		"hardship_streak": str(hardship_streak),
		"housing_units": str(housing_units),
		"market_momentum": WireScript.to_wire(market_momentum, MarketRules.momentum_schema(), "market_momentum", ignored),
		"market_orders": WireScript.to_wire(market_orders, MarketRules.orders_schema(), "market_orders", ignored),
		"month": str(month),
		"next_project_seq": str(next_project_seq),
		"population": WireScript.to_wire(population, RulesScript.population_schema(), "population", ignored),
		"projects": WireScript.to_wire(projects, P15R.projects_schema(), "projects", ignored),
		"research": WireScript.to_wire(research, P15R.research_opening_schema(), "research", ignored),
		"rng": rng.to_dict() if rng != null else null,
		"run_id": run_id,
		"run_kind": P15_RUN_KIND,
		"schema_version": str(P15_SCHEMA_VERSION),
		"stocks": WireScript.to_wire(stocks, P15R.stocks_schema(), "stocks", ignored),
		"works": WireScript.to_wire(works, P15R.works_opening_schema(), "works", ignored),
	}


## Strict inverse of to_dict() (null and errors when malformed, of another
## format or kind, or invalid under the P15 rules). The treasury is the only
## signed stock: a canonical signed decimal string within the representation.
static func decode_p15(data: Variant, errors: Array[String]) -> P15Town:
	if typeof(data) != TYPE_DICTIONARY:
		errors.append("p15_town: expected a dictionary")
		return null
	var d: Dictionary = data
	if d.size() != P15_KEYS.size() or not d.has_all(P15_KEYS):
		errors.append("p15_town: expected exactly keys %s" % [P15_KEYS])
		return null
	if typeof(d["format"]) != TYPE_STRING or d["format"] != P15_FORMAT or typeof(d["schema_version"]) != TYPE_STRING \
			or d["schema_version"] != str(P15_SCHEMA_VERSION) or typeof(d["run_kind"]) != TYPE_STRING or d["run_kind"] != P15_RUN_KIND:
		errors.append("p15_town: unsupported format, schema version or run kind")
		return null
	if typeof(d["run_id"]) != TYPE_STRING:
		errors.append("p15_town: run_id must be a string")
		return null
	var counters := {}
	for key in ["generation", "hardship_streak", "housing_units", "month", "next_project_seq"]:
		var value: Variant = WireScript.from_wire(d[key], "int", "p15_town." + key, errors)
		if typeof(value) == TYPE_NIL:
			return null
		counters[key] = value
	var schemas := {
		"assignments": RulesScript.jobs_schema(), "buildings": P15R.buildings_schema(), "fixture_inputs": P15R.inputs_schema(),
		"market_momentum": MarketRules.momentum_schema(), "market_orders": MarketRules.orders_schema(),
		"population": RulesScript.population_schema(), "projects": P15R.projects_schema(), "research": P15R.research_opening_schema(),
		"stocks": P15R.stocks_schema(), "works": P15R.works_opening_schema(),
	}
	var parts := {}
	for key in schemas:
		var value: Variant = WireScript.from_wire(d[key], schemas[key], "p15_town." + key, errors)
		if typeof(value) == TYPE_NIL:
			return null
		parts[key] = value
	var state := P15Town.new()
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
	state.market_orders = parts["market_orders"]
	state.market_momentum = parts["market_momentum"]
	state.works = parts["works"]
	state.research = parts["research"]
	state.rng = RngScript.from_dict(d["rng"], errors)
	if state.rng == null:
		return null
	var problems := state.validate()
	if not problems.is_empty():
		for problem in problems:
			errors.append("p15_town: " + problem)
		return null
	return state
