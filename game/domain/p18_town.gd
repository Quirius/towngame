class_name P18Town
extends "res://domain/p16_town.gd"
## Committed town of a P18 month: the P16 town (same fields: the P15 town and
## the region identity with its production carry) under its own format
## towngame.p18_town, so it never reads, writes or reinterprets a P16 town.
## It is a P16Town subclass only so the shared plan, month and slot code can
## hold it. P18 adds no field: the buildings claimed from cards are ordinary
## (founded) buildings and the technologies live in the fixture inputs
## (P18Rules.inputs_for); the slot checks both against its card ledger.
const P18R := preload("res://domain/p18_rules.gd")

const P18_FORMAT := "towngame.p18_town"
const P18_SCHEMA_VERSION := 1
const P18_RUN_KIND := "p18_cards"


## The P16 opening town (March 1250) in the given region with the P18 inputs
## (no technology yet).
static func make_p18_opening(region_value: Dictionary) -> P18Town:
	var base := P16Town.make_p16_opening(region_value)
	var state := P18Town.new()
	state._copy_p15(base)
	state.geography = base.geography.duplicate(true)
	state.run_id = "p18-town"
	state.fixture_inputs = P18R.inputs_for([])
	return state


func duplicate_state() -> P4MonthState:
	var copy := P18Town.new()
	copy._copy_p15(self)
	copy.geography = geography.duplicate(true)
	return copy


## P16's checks plus the P18 structure (no project, research or scholar;
## every building founded).
func validate() -> Array[String]:
	var errors := super.validate()
	if errors.is_empty():
		errors.append_array(P18R.validate_town(self))
	return errors


func to_dict() -> Dictionary:
	var data := super.to_dict()
	data["format"] = P18_FORMAT
	data["run_kind"] = P18_RUN_KIND
	data["schema_version"] = str(P18_SCHEMA_VERSION)
	return data


## Strict inverse of to_dict(): the P16 part is decoded by P16Town's own
## strict decoder, then the P18 checks.
static func decode_p18(data: Variant, errors: Array[String]) -> P18Town:
	if typeof(data) != TYPE_DICTIONARY:
		errors.append("p18_town: expected a dictionary")
		return null
	var d: Dictionary = data
	if d.size() != P16_KEYS.size() or not d.has_all(P16_KEYS):
		errors.append("p18_town: expected exactly keys %s" % [P16_KEYS])
		return null
	if typeof(d["format"]) != TYPE_STRING or d["format"] != P18_FORMAT or typeof(d["schema_version"]) != TYPE_STRING \
			or d["schema_version"] != str(P18_SCHEMA_VERSION) or typeof(d["run_kind"]) != TYPE_STRING or d["run_kind"] != P18_RUN_KIND:
		errors.append("p18_town: unsupported format, schema version or run kind")
		return null
	var p16_part: Dictionary = d.duplicate(true)
	p16_part["format"] = P16_FORMAT
	p16_part["run_kind"] = P16_RUN_KIND
	p16_part["schema_version"] = str(P16_SCHEMA_VERSION)
	var base := P16Town.decode_p16(p16_part, errors)
	if base == null:
		return null
	var state := P18Town.new()
	state._copy_p15(base)
	state.geography = base.geography.duplicate(true)
	var problems := state.validate()
	if not problems.is_empty():
		for problem in problems:
			errors.append("p18_town: " + problem)
		return null
	return state
