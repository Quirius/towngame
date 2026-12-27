class_name P14Town
extends "res://domain/p13_town.gd"
## Committed town of a P14 month: the P13 town (same fields, same P13
## opening and coefficients) plus the Sawmill and Market upgrade kinds and
## the works block (Planks in store, standing Sawmill workers, the milling
## reserve, the standing Plank order and the Plank momentum), under its own
## format towngame.p14_town, so it never reads, writes or reinterprets a P13
## town. It is a P13Town subclass only so the shared slot and controller code
## can hold it; every rule, check and serialisation here is P14Rules'.
const P14R := preload("res://domain/p14_rules.gd")
const PlankMarket := preload("res://domain/p14_market.gd")

const P14_FORMAT := "towngame.p14_town"
const P14_SCHEMA_VERSION := 1
const P14_RUN_KIND := "p14_production"
const P14_KEYS := [
	"assignments", "buildings", "fixture_inputs", "format", "generation", "hardship_streak", "housing_units", "market_momentum",
	"market_orders", "month", "next_project_seq", "population", "projects", "rng", "run_id", "run_kind", "schema_version", "stocks", "works",
]

## {mill_reserve, mill_workers, plank_momentum, plank_order, planks}.
var works: Dictionary = {}


static func default_works() -> Dictionary:
	var founded := {}
	for kind in P14R.PROJECT_KIND_IDS:
		founded[kind] = 0
	return {"founded": founded, "mill_reserve": P14R.DEFAULT_MILL_RESERVE, "mill_workers": 0, "plank_momentum": 0,
		"plank_order": PlankMarket.default_order(), "planks": 0}


## PROVISIONAL P14 opening (March 1250): exactly the P13 opening town, no
## Sawmill, no Planks, the Plank order off, plus the two P14 kinds.
static func make_p14_opening() -> P14Town:
	var base := P13Town.make_p13_opening()
	var state := P14Town.new()
	state.run_id = "p14-town"
	state.month = base.month
	state.generation = base.generation
	state.stocks = base.stocks.duplicate(true)
	state.housing_units = base.housing_units
	state.population = base.population.duplicate(true)
	state.assignments = base.assignments.duplicate(true)
	state.hardship_streak = base.hardship_streak
	state.projects = []
	state.buildings = base.buildings.duplicate(true)
	state.buildings["sawmill"] = 0
	state.buildings["market_upgrade"] = 0
	state.next_project_seq = base.next_project_seq
	state.fixture_inputs = p14_inputs()
	state.rng = base.rng.duplicate_rng()
	state.market_orders = base.market_orders.duplicate(true)
	state.market_momentum = base.market_momentum.duplicate(true)
	state.works = default_works()
	return state


## Every P13 coefficient unchanged plus the two P14 kinds and the works
## (docs/P14_PRODUCTION_MARKET_UPGRADES.md, "Coefficients").
static func p14_inputs() -> Dictionary:
	var inputs := P13Town.p13_inputs()
	inputs["project_kinds"]["sawmill"] = {"capacity_bonus": 0, "growth_pct": 30, "job": "none", "max_workers": 4,
		"storage_bonus": _stored(0, 0, 0), "unit_cost": _cost(0, 0, 1, 1), "upfront_cost": _cost(18, 0, 8, 10), "work_units": 8}
	inputs["project_kinds"]["market_upgrade"] = {"capacity_bonus": 0, "growth_pct": 30, "job": "none", "max_workers": 3,
		"storage_bonus": _stored(0, 0, 0), "unit_cost": _cost(0, 0, 0, 0), "upfront_cost": _cost(12, 0, 0, 0), "work_units": 6}
	inputs["works"] = {"mill_jobs": 4, "mill_rate": 2, "plank_storage_base": 30, "plank_storage_bonus": 30, "upgrade_capacity_bonus": 8,
		"upgrade_plank_unit": 1, "upgrade_plank_upfront": 8}
	return inputs


func duplicate_state() -> P4MonthState:
	var copy := P14Town.new()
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
	return copy


func to_opening() -> Dictionary:
	var opening := super.to_opening()
	opening["works"] = works.duplicate(true)
	return opening


func validate() -> Array[String]:
	var errors: Array[String] = []
	if not MonthStateScript.is_valid_run_id(run_id):
		errors.append("run_id must be 1-64 chars of [a-z0-9-]")
	if generation < 0:
		errors.append("generation must be >= 0")
	var input_errors := P14R.validate_inputs(fixture_inputs)
	errors.append_array(input_errors)
	if input_errors.is_empty():
		errors.append_array(P14R.validate_opening(to_opening(), fixture_inputs))
	if rng == null:
		errors.append("rng is missing")
	elif rng.has_overrun():
		errors.append("rng draw counter exhausted")
	return errors


func job_capacity() -> Dictionary:
	return P14R.job_capacity(fixture_inputs, buildings)


func trade_capacity() -> int:
	return P14R.trade_capacity(fixture_inputs, buildings)


func plank_storage() -> int:
	return P14R.plank_storage(fixture_inputs, buildings)


func mill_places() -> int:
	return P14R.mill_places(fixture_inputs, buildings)


func to_dict() -> Dictionary:
	var ignored: Array[String] = []
	return {
		"assignments": WireScript.to_wire(assignments, RulesScript.jobs_schema(), "assignments", ignored),
		"buildings": WireScript.to_wire(buildings, P14R.buildings_schema(), "buildings", ignored),
		"fixture_inputs": WireScript.to_wire(fixture_inputs, P14R.inputs_schema(), "fixture_inputs", ignored),
		"format": P14_FORMAT,
		"generation": str(generation),
		"hardship_streak": str(hardship_streak),
		"housing_units": str(housing_units),
		"market_momentum": WireScript.to_wire(market_momentum, MarketRules.momentum_schema(), "market_momentum", ignored),
		"market_orders": WireScript.to_wire(market_orders, MarketRules.orders_schema(), "market_orders", ignored),
		"month": str(month),
		"next_project_seq": str(next_project_seq),
		"population": WireScript.to_wire(population, RulesScript.population_schema(), "population", ignored),
		"projects": WireScript.to_wire(projects, P14R.projects_schema(), "projects", ignored),
		"rng": rng.to_dict() if rng != null else null,
		"run_id": run_id,
		"run_kind": P14_RUN_KIND,
		"schema_version": str(P14_SCHEMA_VERSION),
		"stocks": WireScript.to_wire(stocks, RulesScript.stocks_schema(), "stocks", ignored),
		"works": WireScript.to_wire(works, P14R.works_opening_schema(), "works", ignored),
	}


## Strict inverse of to_dict() (null and errors when malformed, of another
## format or kind, or invalid under the P14 rules).
static func decode_p14(data: Variant, errors: Array[String]) -> P14Town:
	if typeof(data) != TYPE_DICTIONARY:
		errors.append("p14_town: expected a dictionary")
		return null
	var d: Dictionary = data
	if d.size() != P14_KEYS.size() or not d.has_all(P14_KEYS):
		errors.append("p14_town: expected exactly keys %s" % [P14_KEYS])
		return null
	if typeof(d["format"]) != TYPE_STRING or d["format"] != P14_FORMAT or typeof(d["schema_version"]) != TYPE_STRING \
			or d["schema_version"] != str(P14_SCHEMA_VERSION) or typeof(d["run_kind"]) != TYPE_STRING or d["run_kind"] != P14_RUN_KIND:
		errors.append("p14_town: unsupported format, schema version or run kind")
		return null
	if typeof(d["run_id"]) != TYPE_STRING:
		errors.append("p14_town: run_id must be a string")
		return null
	var counters := {}
	for key in ["generation", "hardship_streak", "housing_units", "month", "next_project_seq"]:
		var value: Variant = WireScript.from_wire(d[key], "int", "p14_town." + key, errors)
		if typeof(value) == TYPE_NIL:
			return null
		counters[key] = value
	var schemas := {
		"assignments": RulesScript.jobs_schema(), "buildings": P14R.buildings_schema(), "fixture_inputs": P14R.inputs_schema(),
		"market_momentum": MarketRules.momentum_schema(), "market_orders": MarketRules.orders_schema(),
		"population": RulesScript.population_schema(), "projects": P14R.projects_schema(), "stocks": RulesScript.stocks_schema(),
		"works": P14R.works_opening_schema(),
	}
	var parts := {}
	for key in schemas:
		var value: Variant = WireScript.from_wire(d[key], schemas[key], "p14_town." + key, errors)
		if typeof(value) == TYPE_NIL:
			return null
		parts[key] = value
	var state := P14Town.new()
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
	state.rng = RngScript.from_dict(d["rng"], errors)
	if state.rng == null:
		return null
	var problems := state.validate()
	if not problems.is_empty():
		for problem in problems:
			errors.append("p14_town: " + problem)
		return null
	return state
