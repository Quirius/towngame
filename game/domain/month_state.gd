class_name MonthState
extends RefCounted
## Committed month baseline (P1 contract).
##
## Pure value object: no scene/UI dependencies. Planning and forecasting must
## work on duplicate_state() copies so the committed baseline (including its
## RNG position) is never mutated outside the single commit path.
##
## P1 carries only a synthetic fixture of named integer values; real resources,
## households, workforce and production belong to later packets.
##
## Serialization is strict and canonical: every integer is a decimal string
## (64-bit safe, no JSON floats), exact key sets, unknown schema versions are
## reported rather than loaded.

const RngScript := preload("res://domain/deterministic_rng.gd")

const FORMAT := "towngame.month_state"
const SCHEMA_VERSION := 1
const INT64_MAX := 9223372036854775807
const INT64_MIN := -9223372036854775807 - 1

const _KEYS := ["format", "schema_version", "run_id", "month", "generation", "fixture_values", "rng"]
const _ID_MAX_LENGTH := 64
const _INT64_MAX_TEXT := "9223372036854775807"
const _INT64_MIN_ABS_TEXT := "9223372036854775808"

var run_id: String = ""
## 1-based month number of this baseline.
var month: int = 1
## Save generation that produced this baseline (0 = initial generation).
var generation: int = 0
## Synthetic fixture values keyed by stable ID. Test data only, no economics.
var fixture_values: Dictionary[String, int] = {}
var rng: RngScript = null


## Synthetic baseline used by tests. Contains no personal data; the wide value
## (2^53 + 1) checks that 64-bit integers survive serialization exactly. The
## ids match FixtureRules (sample_a/b/c editable, the others derived).
static func make_fixture() -> MonthState:
	var state := MonthState.new()
	state.run_id = "fixture-run-0001"
	state.month = 1
	state.generation = 0
	state.fixture_values["sample_a"] = 10
	state.fixture_values["sample_b"] = -3
	state.fixture_values["sample_c"] = 4
	state.fixture_values["sample_roll_total"] = 0
	state.fixture_values["sample_wide"] = 9007199254740993
	state.rng = RngScript.from_seed(42, 54)
	return state


## Deep copy, including an independent RNG.
func duplicate_state() -> MonthState:
	var copy := MonthState.new()
	copy.run_id = run_id
	copy.month = month
	copy.generation = generation
	for id in fixture_values:
		copy.fixture_values[id] = fixture_values[id]
	copy.rng = rng.duplicate_rng() if rng != null else null
	return copy


func equals(other: MonthState) -> bool:
	return other != null and to_json_text() == other.to_json_text()


## Returns a list of problems; empty when the state is valid.
func validate() -> Array[String]:
	var errors: Array[String] = []
	if not is_valid_run_id(run_id):
		errors.append("run_id must be 1-%d chars of [a-z0-9-]" % _ID_MAX_LENGTH)
	if month < 1:
		errors.append("month must be >= 1")
	if generation < 0:
		errors.append("generation must be >= 0")
	for id in fixture_values:
		if not is_valid_stable_id(id):
			errors.append("fixture id '%s' is not a stable id" % id)
	if rng == null:
		errors.append("rng is missing")
	elif rng.has_overrun():
		errors.append("rng draw counter exhausted")
	return errors


func to_dict() -> Dictionary:
	var values := {}
	var ids := fixture_values.keys()
	ids.sort()
	for id in ids:
		values[id] = str(fixture_values[id])
	return {
		"format": FORMAT,
		"schema_version": str(SCHEMA_VERSION),
		"run_id": run_id,
		"month": str(month),
		"generation": str(generation),
		"fixture_values": values,
		"rng": rng.to_dict() if rng != null else null,
	}


## Canonical JSON text (sorted keys, no indentation).
func to_json_text() -> String:
	return JSON.stringify(to_dict(), "", true)


## Strict inverse of to_dict(). Returns null and appends to errors when the
## data is malformed, incomplete, has unknown keys or an unsupported version.
static func from_dict(data: Variant, errors: Array[String]) -> MonthState:
	if typeof(data) != TYPE_DICTIONARY:
		errors.append("month_state: expected a dictionary")
		return null
	var d: Dictionary = data
	if d.size() != _KEYS.size():
		errors.append("month_state: expected exactly keys %s" % [_KEYS])
		return null
	for key in _KEYS:
		if not d.has(key):
			errors.append("month_state: missing key '%s'" % key)
			return null
	if typeof(d["format"]) != TYPE_STRING or d["format"] != FORMAT:
		errors.append("month_state: format must be '%s'" % FORMAT)
		return null
	var version := parse_int64(d["schema_version"])
	if version.is_empty():
		errors.append("month_state: schema_version must be a decimal string")
		return null
	if version[0] != SCHEMA_VERSION:
		errors.append("month_state: unsupported schema_version %d (expected %d)" % [version[0], SCHEMA_VERSION])
		return null
	if typeof(d["run_id"]) != TYPE_STRING:
		errors.append("month_state: run_id must be a string")
		return null
	var month_value := parse_int64(d["month"])
	if month_value.is_empty():
		errors.append("month_state: month must be a decimal string")
		return null
	var generation_value := parse_int64(d["generation"])
	if generation_value.is_empty():
		errors.append("month_state: generation must be a decimal string")
		return null
	if typeof(d["fixture_values"]) != TYPE_DICTIONARY:
		errors.append("month_state: fixture_values must be a dictionary")
		return null

	var state := MonthState.new()
	state.run_id = d["run_id"]
	state.month = month_value[0]
	state.generation = generation_value[0]
	var values: Dictionary = d["fixture_values"]
	for id in values:
		if typeof(id) != TYPE_STRING or not is_valid_stable_id(id):
			errors.append("month_state: fixture id '%s' is not a stable id" % [id])
			return null
		var value := parse_int64(values[id])
		if value.is_empty():
			errors.append("month_state: fixture value '%s' must be a 64-bit decimal string" % id)
			return null
		state.fixture_values[id] = value[0]
	state.rng = RngScript.from_dict(d["rng"], errors)
	if state.rng == null:
		return null

	var problems := state.validate()
	if not problems.is_empty():
		for problem in problems:
			errors.append("month_state: " + problem)
		return null
	return state


static func from_json_text(text: String, errors: Array[String]) -> MonthState:
	var json := JSON.new()
	if json.parse(text) != OK:
		errors.append("month_state: invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()])
		return null
	return from_dict(json.data, errors)


## Parses canonical signed 64-bit decimal text ("0", "-12", no "+", no leading
## zeros, no "-0"). Returns [value] or an empty array when invalid.
static func parse_int64(text: Variant) -> PackedInt64Array:
	var invalid := PackedInt64Array()
	if typeof(text) != TYPE_STRING:
		return invalid
	var s: String = text
	var negative := s.begins_with("-")
	var digits := s.substr(1) if negative else s
	if digits.is_empty() or digits.length() > 19:
		return invalid
	for i in digits.length():
		var c := digits.unicode_at(i)
		if c < 48 or c > 57:
			return invalid
	if digits.length() > 1 and digits.unicode_at(0) == 48:
		return invalid
	if negative and digits == "0":
		return invalid
	if digits.length() == 19 and digits > (_INT64_MIN_ABS_TEXT if negative else _INT64_MAX_TEXT):
		return invalid
	var value := 0
	for i in digits.length():
		var digit := digits.unicode_at(i) - 48
		value = value * 10 - digit if negative else value * 10 + digit
	return PackedInt64Array([value])


static func is_valid_run_id(text: String) -> bool:
	if text.is_empty() or text.length() > _ID_MAX_LENGTH:
		return false
	for i in text.length():
		var c := text.unicode_at(i)
		var ok := (c >= 97 and c <= 122) or (c >= 48 and c <= 57) or c == 45
		if not ok:
			return false
	return true


## Stable ID: lowercase letter first, then [a-z0-9_], at most 64 chars.
static func is_valid_stable_id(text: String) -> bool:
	if text.is_empty() or text.length() > _ID_MAX_LENGTH:
		return false
	var first := text.unicode_at(0)
	if first < 97 or first > 122:
		return false
	for i in text.length():
		var c := text.unicode_at(i)
		var ok := (c >= 97 and c <= 122) or (c >= 48 and c <= 57) or c == 95
		if not ok:
			return false
	return true
