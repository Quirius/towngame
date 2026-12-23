class_name P2MonthState
extends RefCounted
## Committed month baseline of a P2 resources/households run.
##
## Pure value object like MonthState (P1), but a distinct format and run kind:
## it never contains, reads or reinterprets the P1 sample_* fixture counters.
## Planning and forecasting work on duplicate_state() copies; the committed
## baseline (including its RNG position) changes only through the commit path.
##
## Serialization is strict and canonical: every integer is a decimal string,
## exact key sets at every level, sorted keys, unknown versions/run kinds are
## reported rather than loaded. See P2Rules for the meaning of each field.

const MonthStateScript := preload("res://domain/month_state.gd")
const RngScript := preload("res://domain/deterministic_rng.gd")
const RulesScript := preload("res://domain/p2_rules.gd")
const WireScript := preload("res://domain/p2_wire.gd")

const FORMAT := "towngame.p2_month_state"
const SCHEMA_VERSION := 1
const RUN_KIND := RulesScript.RUN_KIND

const _KEYS := [
	"claims", "fixture_inputs", "format", "generation", "households", "housing_units",
	"month", "rng", "run_id", "run_kind", "schema_version", "stocks",
]

var run_id: String = ""
## 1-based month number of this baseline.
var month: int = 1
## Save generation that produced this baseline (0 = initial generation).
var generation: int = 0
## Actual stockpile, non-negative integers keyed by P2Rules.RESOURCE_IDS.
var stocks: Dictionary[String, int] = {}
## Housing capacity in whole household units (kept separately from stocks).
var housing_units: int = 0
## Constant fixture household count (P3 owns population change).
var households: int = 0
## Standing sample claims {claim id: {"amount": int, "priority": String,
## "resource": String}}; carried into the next month like plan choices.
var claims: Dictionary = {}
## PROVISIONAL P2 FIXTURE PARAMETERS (see P2Rules.inputs_schema()); constant
## for the run; not balance.
var fixture_inputs: Dictionary = {}
## Preserved unchanged: P2 rules draw nothing.
var rng: RngScript = null


## Provisional fixture start of a P2 run: modest values, no balance intent.
## 12 households in 8 housing units; housing costs 4 wood + 2 stone + 3
## worker-equivalents per unit with 4 worker-equivalents available, so labor
## limits organic housing to one unit a month at first.
static func make_fixture() -> P2MonthState:
	var state := P2MonthState.new()
	state.run_id = "p2-fixture-run-0001"
	state.month = 1
	state.generation = 0
	state.stocks = {"coin": 40, "food": 60, "stone": 24, "wood": 30}
	state.housing_units = 8
	state.households = 12
	state.claims = {
		"claim_a": {"amount": 0, "priority": "normal", "resource": "wood"},
		"claim_b": {"amount": 0, "priority": "low", "resource": "stone"},
	}
	state.fixture_inputs = {
		"construction_labor": 4,
		"housing_labor_per_unit": 3,
		"housing_unit_cost": {"coin": 0, "food": 0, "stone": 2, "wood": 4},
		"organic_housing_max_units": 2,
		"routine_flow": {"coin": 3, "food": 5, "stone": 2, "wood": 4},
		"unmet_need": {"food": 4, "heating": 3},
	}
	state.rng = RngScript.from_seed(42, 54)
	return state


## Deep copy, including an independent RNG.
func duplicate_state() -> P2MonthState:
	var copy := P2MonthState.new()
	copy.run_id = run_id
	copy.month = month
	copy.generation = generation
	for id in stocks:
		copy.stocks[id] = stocks[id]
	copy.housing_units = housing_units
	copy.households = households
	copy.claims = claims.duplicate(true)
	copy.fixture_inputs = fixture_inputs.duplicate(true)
	copy.rng = rng.duplicate_rng() if rng != null else null
	return copy


func equals(other: P2MonthState) -> bool:
	return other != null and to_json_text() == other.to_json_text()


## Returns a list of problems; empty when the state is valid.
func validate() -> Array[String]:
	var errors: Array[String] = []
	if not MonthStateScript.is_valid_run_id(run_id):
		errors.append("run_id must be 1-64 chars of [a-z0-9-]")
	if month < 1:
		errors.append("month must be >= 1")
	if generation < 0:
		errors.append("generation must be >= 0")
	errors.append_array(RulesScript.validate_stocks(stocks))
	errors.append_array(RulesScript.validate_counts(housing_units, households))
	errors.append_array(RulesScript.validate_claims(claims))
	errors.append_array(RulesScript.validate_inputs(fixture_inputs))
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
		"claims": WireScript.to_wire(claims, RulesScript.claims_schema(), "claims", ignored),
		"fixture_inputs": WireScript.to_wire(fixture_inputs, RulesScript.inputs_schema(), "fixture_inputs", ignored),
		"format": FORMAT,
		"generation": str(generation),
		"households": str(households),
		"housing_units": str(housing_units),
		"month": str(month),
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
static func from_dict(data: Variant, errors: Array[String]) -> P2MonthState:
	if typeof(data) != TYPE_DICTIONARY:
		errors.append("p2_month_state: expected a dictionary")
		return null
	var d: Dictionary = data
	if d.size() != _KEYS.size():
		errors.append("p2_month_state: expected exactly keys %s" % [_KEYS])
		return null
	for key in _KEYS:
		if not d.has(key):
			errors.append("p2_month_state: missing key '%s'" % key)
			return null
	if typeof(d["format"]) != TYPE_STRING or d["format"] != FORMAT:
		errors.append("p2_month_state: format must be '%s'" % FORMAT)
		return null
	if typeof(d["schema_version"]) != TYPE_STRING or d["schema_version"] != str(SCHEMA_VERSION):
		errors.append("p2_month_state: unsupported schema_version (expected '%d')" % SCHEMA_VERSION)
		return null
	if typeof(d["run_kind"]) != TYPE_STRING or d["run_kind"] != RUN_KIND:
		errors.append("p2_month_state: run_kind must be '%s'" % RUN_KIND)
		return null
	if typeof(d["run_id"]) != TYPE_STRING:
		errors.append("p2_month_state: run_id must be a string")
		return null
	var counters := {}
	for key in ["generation", "households", "housing_units", "month"]:
		var value: Variant = WireScript.from_wire(d[key], "int", "p2_month_state." + key, errors)
		if typeof(value) == TYPE_NIL:
			return null
		counters[key] = value
	var parsed_stocks: Variant = WireScript.from_wire(d["stocks"], RulesScript.stocks_schema(), "p2_month_state.stocks", errors)
	var parsed_claims: Variant = WireScript.from_wire(d["claims"], RulesScript.claims_schema(), "p2_month_state.claims", errors)
	var parsed_inputs: Variant = WireScript.from_wire(d["fixture_inputs"], RulesScript.inputs_schema(), "p2_month_state.fixture_inputs", errors)
	if typeof(parsed_stocks) == TYPE_NIL or typeof(parsed_claims) == TYPE_NIL or typeof(parsed_inputs) == TYPE_NIL:
		return null

	var state := P2MonthState.new()
	state.run_id = d["run_id"]
	state.month = counters["month"]
	state.generation = counters["generation"]
	state.households = counters["households"]
	state.housing_units = counters["housing_units"]
	for r in RulesScript.RESOURCE_IDS:
		state.stocks[r] = parsed_stocks[r]
	state.claims = parsed_claims
	state.fixture_inputs = parsed_inputs
	state.rng = RngScript.from_dict(d["rng"], errors)
	if state.rng == null:
		return null

	var problems := state.validate()
	if not problems.is_empty():
		for problem in problems:
			errors.append("p2_month_state: " + problem)
		return null
	return state


static func from_json_text(text: String, errors: Array[String]) -> P2MonthState:
	var json := JSON.new()
	if json.parse(text) != OK:
		errors.append("p2_month_state: invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()])
		return null
	return from_dict(json.data, errors)
