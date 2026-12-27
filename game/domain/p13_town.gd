class_name P13Town
extends "res://domain/p12_town.gd"
## Committed town of a P13 month: the P12 town (same fields, same P12
## opening and coefficients) plus the Market kind, the standing trade orders
## and the trade momentum, under its own format towngame.p13_town, so it never
## reads, writes or reinterprets a P4 or P12 town. It is a P12Town subclass
## only so the shared slot and controller code can hold it; every rule, check
## and serialisation here is P13Rules'.
const P13R := preload("res://domain/p13_rules.gd")
const MarketRules := preload("res://domain/p13_market.gd")

const P13_FORMAT := "towngame.p13_town"
const P13_SCHEMA_VERSION := 1
const P13_RUN_KIND := "p13_market"
const P13_KEYS := [
	"assignments", "buildings", "fixture_inputs", "format", "generation", "hardship_streak", "housing_units", "market_momentum",
	"market_orders", "month", "next_project_seq", "population", "projects", "rng", "run_id", "run_kind", "schema_version", "stocks",
]

## Standing orders {food|stone|wood: {limit, price, priority, reserve, side}}.
var market_orders: Dictionary = {}
## Signed trade momentum per good (P13Market.momentum_after).
var market_momentum: Dictionary = {}


## PROVISIONAL P13 opening (March 1250): exactly the P12 opening town, every
## order off, no momentum, plus the Market kind.
static func make_p13_opening() -> P13Town:
	var base := P12Town.make_opening()
	var state := P13Town.new()
	state.run_id = "p13-town"
	state.month = base.month
	state.generation = base.generation
	state.stocks = base.stocks.duplicate(true)
	state.housing_units = base.housing_units
	state.population = base.population.duplicate(true)
	state.assignments = base.assignments.duplicate(true)
	state.hardship_streak = base.hardship_streak
	state.projects = []
	state.buildings = base.buildings.duplicate(true)
	state.buildings["market"] = 0
	state.next_project_seq = base.next_project_seq
	state.fixture_inputs = p13_inputs()
	state.rng = base.rng.duplicate_rng()
	state.market_orders = MarketRules.default_orders()
	state.market_momentum = MarketRules.zero_momentum()
	return state


## Every P12 coefficient unchanged plus the Market kind and the trade
## capacity (docs/P13_REGIONAL_MARKET.md, "Coefficients").
static func p13_inputs() -> Dictionary:
	var inputs := P12Town.default_inputs()
	inputs["project_kinds"]["market"] = {"capacity_bonus": 0, "growth_pct": 30, "job": "none", "max_workers": 4,
		"storage_bonus": _stored(0, 0, 0), "unit_cost": _cost(0, 0, 1, 1), "upfront_cost": _cost(15, 0, 6, 8), "work_units": 8}
	inputs["market"] = {"base_capacity": 12, "capacity_bonus": 8}
	return inputs


func duplicate_state() -> P4MonthState:
	var copy := P13Town.new()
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
	return copy


func to_opening() -> Dictionary:
	var opening := super.to_opening()
	opening["market_orders"] = market_orders.duplicate(true)
	opening["market_momentum"] = market_momentum.duplicate(true)
	return opening


func validate() -> Array[String]:
	var errors: Array[String] = []
	if not MonthStateScript.is_valid_run_id(run_id):
		errors.append("run_id must be 1-64 chars of [a-z0-9-]")
	if generation < 0:
		errors.append("generation must be >= 0")
	var input_errors := P13R.validate_inputs(fixture_inputs)
	errors.append_array(input_errors)
	if input_errors.is_empty():
		errors.append_array(P13R.validate_opening(to_opening(), fixture_inputs))
	if rng == null:
		errors.append("rng is missing")
	elif rng.has_overrun():
		errors.append("rng draw counter exhausted")
	return errors


func job_capacity() -> Dictionary:
	return P13R.job_capacity(fixture_inputs, buildings)


func trade_capacity() -> int:
	return P13R.trade_capacity(fixture_inputs, buildings)


func to_dict() -> Dictionary:
	var ignored: Array[String] = []
	return {
		"assignments": WireScript.to_wire(assignments, RulesScript.jobs_schema(), "assignments", ignored),
		"buildings": WireScript.to_wire(buildings, P13R.buildings_schema(), "buildings", ignored),
		"fixture_inputs": WireScript.to_wire(fixture_inputs, P13R.inputs_schema(), "fixture_inputs", ignored),
		"format": P13_FORMAT,
		"generation": str(generation),
		"hardship_streak": str(hardship_streak),
		"housing_units": str(housing_units),
		"market_momentum": WireScript.to_wire(market_momentum, MarketRules.momentum_schema(), "market_momentum", ignored),
		"market_orders": WireScript.to_wire(market_orders, MarketRules.orders_schema(), "market_orders", ignored),
		"month": str(month),
		"next_project_seq": str(next_project_seq),
		"population": WireScript.to_wire(population, RulesScript.population_schema(), "population", ignored),
		"projects": WireScript.to_wire(projects, P13R.projects_schema(), "projects", ignored),
		"rng": rng.to_dict() if rng != null else null,
		"run_id": run_id,
		"run_kind": P13_RUN_KIND,
		"schema_version": str(P13_SCHEMA_VERSION),
		"stocks": WireScript.to_wire(stocks, RulesScript.stocks_schema(), "stocks", ignored),
	}


## Strict inverse of to_dict() (null and errors when malformed, of another
## format or kind, or invalid under the P13 rules).
static func decode_p13(data: Variant, errors: Array[String]) -> P13Town:
	if typeof(data) != TYPE_DICTIONARY:
		errors.append("p13_town: expected a dictionary")
		return null
	var d: Dictionary = data
	if d.size() != P13_KEYS.size() or not d.has_all(P13_KEYS):
		errors.append("p13_town: expected exactly keys %s" % [P13_KEYS])
		return null
	if typeof(d["format"]) != TYPE_STRING or d["format"] != P13_FORMAT or typeof(d["schema_version"]) != TYPE_STRING \
			or d["schema_version"] != str(P13_SCHEMA_VERSION) or typeof(d["run_kind"]) != TYPE_STRING or d["run_kind"] != P13_RUN_KIND:
		errors.append("p13_town: unsupported format, schema version or run kind")
		return null
	if typeof(d["run_id"]) != TYPE_STRING:
		errors.append("p13_town: run_id must be a string")
		return null
	var counters := {}
	for key in ["generation", "hardship_streak", "housing_units", "month", "next_project_seq"]:
		var value: Variant = WireScript.from_wire(d[key], "int", "p13_town." + key, errors)
		if typeof(value) == TYPE_NIL:
			return null
		counters[key] = value
	var schemas := {
		"assignments": RulesScript.jobs_schema(), "buildings": P13R.buildings_schema(), "fixture_inputs": P13R.inputs_schema(),
		"market_momentum": MarketRules.momentum_schema(), "market_orders": MarketRules.orders_schema(),
		"population": RulesScript.population_schema(), "projects": P13R.projects_schema(), "stocks": RulesScript.stocks_schema(),
	}
	var parts := {}
	for key in schemas:
		var value: Variant = WireScript.from_wire(d[key], schemas[key], "p13_town." + key, errors)
		if typeof(value) == TYPE_NIL:
			return null
		parts[key] = value
	var state := P13Town.new()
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
	state.rng = RngScript.from_dict(d["rng"], errors)
	if state.rng == null:
		return null
	var problems := state.validate()
	if not problems.is_empty():
		for problem in problems:
			errors.append("p13_town: " + problem)
		return null
	return state
