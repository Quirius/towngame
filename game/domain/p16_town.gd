class_name P16Town
extends "res://domain/p15_town.gd"
## Committed town of a P16 month: the P15 town (same fields, same P15 opening
## and coefficients) plus the geography block (the fixed region identity and
## the production carry of hundredths), under its own format
## towngame.p16_town, so it never reads, writes or reinterprets a P15 town.
## It is a P15Town subclass only so the shared plan, slot and controller code
## can hold it; to_opening() stays P15's (the region is never an opening
## field), and every regional rule is P16Rules' / P16Geography's.
const P16R := preload("res://domain/p16_rules.gd")
const Geo := preload("res://domain/p16_geography.gd")

const P16_FORMAT := "towngame.p16_town"
const P16_SCHEMA_VERSION := 1
const P16_RUN_KIND := "p16_geography"
const P16_KEYS := [
	"assignments", "buildings", "fixture_inputs", "format", "generation", "geography", "hardship_streak", "housing_units", "market_momentum",
	"market_orders", "month", "next_project_seq", "population", "projects", "research", "rng", "run_id", "run_kind", "schema_version",
	"stocks", "works",
]

## {archetype, carry {food, stone, wood}, trait}.
var geography: Dictionary = {}


## The P15 opening town (March 1250) in the given region, carry zero.
static func make_p16_opening(region_value: Dictionary) -> P16Town:
	var state := P16Town.new()
	state._copy_p15(P15Town.make_p15_opening())
	state.run_id = "p16-town"
	state.geography = P16R.default_geography(region_value)
	return state


func _copy_p15(other: Variant) -> void:
	run_id = other.run_id
	month = other.month
	generation = other.generation
	stocks = other.stocks.duplicate(true)
	housing_units = other.housing_units
	population = other.population.duplicate(true)
	assignments = other.assignments.duplicate(true)
	hardship_streak = other.hardship_streak
	projects = other.projects.duplicate(true)
	buildings = other.buildings.duplicate(true)
	next_project_seq = other.next_project_seq
	fixture_inputs = other.fixture_inputs.duplicate(true)
	rng = other.rng.duplicate_rng() if other.rng != null else null
	market_orders = other.market_orders.duplicate(true)
	market_momentum = other.market_momentum.duplicate(true)
	works = other.works.duplicate(true)
	research = other.research.duplicate(true)


func duplicate_state() -> P4MonthState:
	var copy := P16Town.new()
	copy._copy_p15(self)
	copy.geography = geography.duplicate(true)
	return copy


func region() -> Dictionary:
	return P16R.region_of(geography)


func geo_carry() -> Dictionary:
	return (geography.get("carry", P16R.zero_carry()) as Dictionary).duplicate()


## P15's checks plus the geography block (structure, a compatible region or
## the neutral fixture, carry below one unit). The slot checks that the
## region is the one of its run.
func validate() -> Array[String]:
	var errors := super.validate()
	errors.append_array(P16R.validate_geography(geography, true))
	return errors


## The regional trade capacity of the opening buildings.
func trade_capacity() -> int:
	return P16R.trade_capacity(fixture_inputs, buildings, region())


func to_dict() -> Dictionary:
	var data := super.to_dict()
	var ignored: Array[String] = []
	data["format"] = P16_FORMAT
	data["run_kind"] = P16_RUN_KIND
	data["schema_version"] = str(P16_SCHEMA_VERSION)
	data["geography"] = WireScript.to_wire(geography, P16R.geography_schema(), "geography", ignored)
	return data


## Strict inverse of to_dict() (null and errors when malformed, of another
## format or kind, or invalid under the P16 rules): the P15 part is decoded
## by P15Town's own strict decoder, then the geography block.
static func decode_p16(data: Variant, errors: Array[String]) -> P16Town:
	if typeof(data) != TYPE_DICTIONARY:
		errors.append("p16_town: expected a dictionary")
		return null
	var d: Dictionary = data
	if d.size() != P16_KEYS.size() or not d.has_all(P16_KEYS):
		errors.append("p16_town: expected exactly keys %s" % [P16_KEYS])
		return null
	if typeof(d["format"]) != TYPE_STRING or d["format"] != P16_FORMAT or typeof(d["schema_version"]) != TYPE_STRING \
			or d["schema_version"] != str(P16_SCHEMA_VERSION) or typeof(d["run_kind"]) != TYPE_STRING or d["run_kind"] != P16_RUN_KIND:
		errors.append("p16_town: unsupported format, schema version or run kind")
		return null
	var geography_value: Variant = WireScript.from_wire(d["geography"], P16R.geography_schema(), "p16_town.geography", errors)
	if typeof(geography_value) == TYPE_NIL:
		return null
	var p15_part: Dictionary = d.duplicate(true)
	p15_part.erase("geography")
	p15_part["format"] = P15_FORMAT
	p15_part["run_kind"] = P15_RUN_KIND
	p15_part["schema_version"] = str(P15_SCHEMA_VERSION)
	var base := P15Town.decode_p15(p15_part, errors)
	if base == null:
		return null
	var state := P16Town.new()
	state._copy_p15(base)
	state.geography = geography_value
	var problems := state.validate()
	if not problems.is_empty():
		for problem in problems:
			errors.append("p16_town: " + problem)
		return null
	return state
