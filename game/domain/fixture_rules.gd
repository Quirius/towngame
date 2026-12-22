class_name FixtureRules
extends RefCounted
## Synthetic P1 test-fixture rules shared by Plan, Forecast and Resolver.
##
## These are NOT game mechanics. They exist only to exercise the monthly
## transaction contract with stable IDs, bounded edits, a known deterministic
## effect and one hidden random effect. P2+ replace them with designed rules.
##
## Fixture ids:
##   sample_a, sample_b  editable on subpage "alpha"
##   sample_c            editable on subpage "beta" (also = number of rolls)
##   sample_wide         known effect: += sample_a + sample_b (exact int64)
##   sample_roll_total   hidden effect: += sum of sample_c rolls of 1..6
##
## This file deliberately has no RNG access; Forecast depends only on it.

const MonthStateScript := preload("res://domain/month_state.gd")

## Editable id -> [subpage, min, max] (inclusive bounds).
const EDITABLE := {
	"sample_a": ["alpha", 0, 100],
	"sample_b": ["alpha", -50, 50],
	"sample_c": ["beta", 0, 9],
}
const WIDE_ID := "sample_wide"
const ROLL_TOTAL_ID := "sample_roll_total"
const ROLL_COUNT_ID := "sample_c"
const ROLL_MIN := 1
const ROLL_MAX := 6


## Sorted editable ids (the stable iteration order).
static func editable_ids() -> Array[String]:
	var ids: Array[String] = []
	for id in EDITABLE:
		ids.append(id)
	ids.sort()
	return ids


## Sorted ids a valid fixture state must contain, no more and no less.
static func required_ids() -> Array[String]:
	var ids := editable_ids()
	ids.append(ROLL_TOTAL_ID)
	ids.append(WIDE_ID)
	ids.sort()
	return ids


## Derived ids whose next value depends on hidden randomness; forecasts omit them.
static func uncertain_ids() -> Array[String]:
	var ids: Array[String] = [ROLL_TOTAL_ID]
	return ids


static func subpage_ids() -> Array[String]:
	var ids: Array[String] = []
	for id in EDITABLE:
		var subpage: String = EDITABLE[id][0]
		if not ids.has(subpage):
			ids.append(subpage)
	ids.sort()
	return ids


static func ids_on_subpage(subpage: String) -> Array[String]:
	var ids: Array[String] = []
	for id in editable_ids():
		if EDITABLE[id][0] == subpage:
			ids.append(id)
	return ids


static func is_editable(id: Variant) -> bool:
	return typeof(id) == TYPE_STRING and EDITABLE.has(id)


## True when value is a plain int (not float/bool) within the id's bounds.
static func is_valid_value(id: Variant, value: Variant) -> bool:
	if not is_editable(id) or typeof(value) != TYPE_INT:
		return false
	var spec: Array = EDITABLE[id]
	return value >= spec[1] and value <= spec[2]


## Rule-level checks on top of MonthState.validate().
static func validate_state(state: MonthStateScript) -> Array[String]:
	var errors: Array[String] = []
	if state == null:
		errors.append("fixture: state is missing")
		return errors
	var required := required_ids()
	if state.fixture_values.size() != required.size():
		errors.append("fixture: expected exactly ids %s" % [required])
		return errors
	for id in required:
		if not state.fixture_values.has(id):
			errors.append("fixture: missing id '%s'" % id)
			return errors
	for id in editable_ids():
		if not is_valid_value(id, state.fixture_values[id]):
			errors.append("fixture: '%s' outside its bounds" % id)
	return errors


## Choices must name exactly every editable id with a valid int value.
static func validate_choices(choices: Variant) -> Array[String]:
	var errors: Array[String] = []
	if typeof(choices) != TYPE_DICTIONARY:
		errors.append("choices: expected a dictionary")
		return errors
	var d: Dictionary = choices
	for id in d:
		if not is_editable(id):
			errors.append("choices: unknown id '%s'" % [id])
	for id in editable_ids():
		if not d.has(id):
			errors.append("choices: missing id '%s'" % id)
		elif not is_valid_value(id, d[id]):
			errors.append("choices: invalid value for '%s'" % id)
	return errors


## Typed copy of choices already accepted by validate_choices().
static func to_typed_choices(choices: Dictionary) -> Dictionary[String, int]:
	var typed: Dictionary[String, int] = {}
	for id in editable_ids():
		typed[id] = choices[id]
	return typed


## Known (non-random) next values for every id except uncertain_ids().
## Returns an empty dictionary and appends to errors on int64 overflow.
static func project_known(values: Dictionary[String, int], choices: Dictionary[String, int], errors: Array[String]) -> Dictionary[String, int]:
	var projected: Dictionary[String, int] = {}
	for id in editable_ids():
		projected[id] = choices[id]
	var wide := checked_add(values[WIDE_ID], choices["sample_a"])
	if not wide.is_empty():
		wide = checked_add(wide[0], choices["sample_b"])
	if wide.is_empty():
		errors.append("fixture: '%s' would overflow int64" % WIDE_ID)
		projected.clear()
		return projected
	projected[WIDE_ID] = wide[0]
	return projected


## a + b, or an empty array when the sum leaves int64.
static func checked_add(a: int, b: int) -> PackedInt64Array:
	if b > 0 and a > MonthStateScript.INT64_MAX - b:
		return PackedInt64Array()
	if b < 0 and a < MonthStateScript.INT64_MIN - b:
		return PackedInt64Array()
	return PackedInt64Array([a + b])
