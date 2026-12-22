extends SceneTree
## Headless RNG golden-vector and MonthState copy/serialization tests.
##
##   godot --headless --path . --script res://tests/test_rng_state.gd
##
## Exit code 0 when every check passes, 1 otherwise.

const RngScript := preload("res://domain/deterministic_rng.gd")
const MonthStateScript := preload("res://domain/month_state.gd")

## Published PCG32 reference vectors: pcg32_srandom(42, 54), first six
## pcg32_random() outputs ("Round 1, 32bit" of the reference pcg32-demo).
const PCG32_SEED := 42
const PCG32_STREAM := 54
const PCG32_GOLDEN := [0xa15c02b7, 0x7b47f409, 0xba1d3330, 0x83d2f293, 0xbfa4784b, 0xcbed606e]

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_test_reference_vectors()
	_test_bounded_vectors()
	_test_range_validation()
	_test_rejection_redraw()
	_test_draw_exhaustion()
	_test_decimal_codec()
	_test_rng_copy_independence()
	_test_rng_serialization_round_trip()
	_test_rng_serialization_strict()
	_test_parse_int64()
	_test_month_state_fixture()
	_test_month_state_copy()
	_test_month_state_round_trip()
	_test_month_state_strict()
	print("test_rng_state: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + label)


func _check_eq(actual: Variant, expected: Variant, label: String) -> void:
	_checks += 1
	if actual != expected:
		_failures += 1
		printerr("FAIL: %s\n  expected: %s\n  actual:   %s" % [label, expected, actual])


func _golden_rng() -> RngScript:
	return RngScript.from_seed(PCG32_SEED, PCG32_STREAM)


func _draw_range(rng: RngScript, count: int, min_value: int, max_value: int) -> Array:
	var out := []
	for i in count:
		out.append(rng.next_int_range(min_value, max_value))
	return out


func _test_reference_vectors() -> void:
	var rng := _golden_rng()
	_check_eq(rng.get_draw_count(), 0, "seeding consumes no counted draws")
	var out := []
	for i in PCG32_GOLDEN.size():
		out.append(rng.next_u32())
	_check_eq(out, PCG32_GOLDEN, "pcg32(42, 54) reference outputs")
	_check_eq(rng.get_draw_count(), 6, "six raw draws counted")


func _test_bounded_vectors() -> void:
	# Expected values derived by hand from PCG32_GOLDEN for rule version 1.
	_check_eq(_draw_range(_golden_rng(), 6, 1, 16), [8, 10, 1, 4, 12, 15], "range 1..16 (low nibble + 1)")
	_check_eq(_draw_range(_golden_rng(), 6, 0, 255), [183, 9, 48, 147, 75, 110], "range 0..255 (low byte)")
	_check_eq(_draw_range(_golden_rng(), 6, -128, 127), [55, -119, -80, 19, -53, -18], "range -128..127")
	_check_eq(_draw_range(_golden_rng(), 6, 1, 3), [1, 1, 3, 2, 2, 2], "range 1..3 (non power of two)")
	_check_eq(_draw_range(_golden_rng(), 6, 0, 4), [3, 2, 4, 0, 0, 1], "range 0..4")
	_check_eq(_draw_range(_golden_rng(), 6, 1, 6), [4, 4, 3, 2, 2, 5], "range 1..6")
	_check_eq(_draw_range(_golden_rng(), 6, 0, 0xFFFFFFFF), PCG32_GOLDEN, "full 32-bit span equals raw output")

	var rng := _golden_rng()
	_check_eq(rng.next_int_range(5, 5), 5, "single-value range")
	_check_eq(rng.get_draw_count(), 1, "single-value range still consumes one draw")
	_check_eq(rng.next_u32(), PCG32_GOLDEN[1], "sequence continues after single-value range")


func _test_range_validation() -> void:
	_check(RngScript.is_valid_range(0, 0), "0..0 valid")
	_check(RngScript.is_valid_range(0, 0xFFFFFFFF), "2^32 values valid")
	_check(not RngScript.is_valid_range(0, 0x100000000), "2^32 + 1 values invalid")
	_check(not RngScript.is_valid_range(5, 4), "min > max invalid")
	_check(not RngScript.is_valid_range(-(1 << 62) - 1, 0), "span far above 2^32 invalid")

	# Boundaries where a naive max - min overflows int64.
	var int64_max := 9223372036854775807
	var int64_min := -9223372036854775807 - 1
	_check(not RngScript.is_valid_range(-(1 << 62), 1 << 62), "-2^62..2^62 invalid (span 2^63 + 1)")
	_check(not RngScript.is_valid_range(int64_min, int64_max), "full int64 invalid")
	_check(not RngScript.is_valid_range(int64_min, 0), "int64 min..0 invalid")
	_check(not RngScript.is_valid_range(-1, int64_max), "-1..int64 max invalid")
	_check(RngScript.is_valid_range(-0x80000000, 0x7FFFFFFF), "2^32 values across zero valid")
	_check(not RngScript.is_valid_range(-0x80000000, 0x80000000), "2^32 + 1 values across zero invalid")
	_check(RngScript.is_valid_range(int64_max - 0xFFFFFFFF, int64_max), "top 2^32 values valid")
	_check(not RngScript.is_valid_range(int64_max - 0x100000000, int64_max), "top 2^32 + 1 values invalid")
	_check(RngScript.is_valid_range(int64_min, int64_min + 0xFFFFFFFF), "bottom 2^32 values valid")
	_check(not RngScript.is_valid_range(int64_min, int64_min + 0x100000000), "bottom 2^32 + 1 values invalid")
	_check(RngScript.is_valid_range(int64_max, int64_max), "int64 max single value valid")
	_check(RngScript.is_valid_range(int64_min, int64_min), "int64 min single value valid")

	_check_eq(_draw_range(_golden_rng(), 6, int64_max - 255, int64_max),
		[int64_max - 72, int64_max - 246, int64_max - 207, int64_max - 108, int64_max - 180, int64_max - 145],
		"top-of-int64 byte range")
	_check_eq(_draw_range(_golden_rng(), 6, int64_min, int64_min + 255),
		[int64_min + 183, int64_min + 9, int64_min + 48, int64_min + 147, int64_min + 75, int64_min + 110],
		"bottom-of-int64 byte range")


func _test_rejection_redraw() -> void:
	# Span 2^31 + 1: 2^32 mod span = 2^31 - 1, so outputs >= 0x80000001 are
	# rejected. Golden[0] = 0xa15c02b7 is rejected; golden[1] = 0x7b47f409 is
	# accepted and (being below the span) returned unchanged.
	var rng := _golden_rng()
	_check_eq(rng.next_int_range(0, 0x80000000), 0x7b47f409, "redraw returns first accepted output")
	_check_eq(rng.get_draw_count(), 2, "rejected output counted as a draw")
	_check_eq(rng.next_u32(), PCG32_GOLDEN[2], "sequence continues after redraw")

	rng = _golden_rng()
	_check_eq(rng.next_int_range(-0x40000000, 0x40000000), -0x40000000 + 0x7b47f409, "redraw with negative minimum")
	_check_eq(rng.get_draw_count(), 2, "negative-minimum redraw count")


func _test_draw_exhaustion() -> void:
	_check_eq(RngScript.MAX_DRAWS, 1 << 62, "MAX_DRAWS value")
	var d := _golden_rng().to_dict()
	d["draws"] = str(RngScript.MAX_DRAWS - 1)
	var errors: Array[String] = []
	var rng := RngScript.from_dict(d, errors)
	_check(rng != null, "rng one draw before exhaustion loads")
	if rng == null:
		return
	_check_eq(rng.remaining_draws(), 1, "one draw remaining")
	_check_eq(rng.next_u32(), PCG32_GOLDEN[0], "last permitted draw still advances")
	_check(not rng.has_overrun(), "no overrun at exactly MAX_DRAWS")
	var frozen := rng.to_dict()
	_check_eq(rng.next_u32(), 0, "draw past MAX_DRAWS returns 0")
	_check(rng.has_overrun(), "draw past MAX_DRAWS reports overrun")
	_check_eq(rng.to_dict(), frozen, "overrun does not advance state or counter")
	_check(rng.duplicate_rng().has_overrun(), "copy keeps overrun flag")

	var month_state := MonthStateScript.make_fixture()
	month_state.rng = rng
	_check(not month_state.validate().is_empty(), "month_state with overrun rng is invalid")

	d["draws"] = str(RngScript.MAX_DRAWS + 1)
	_expect_rng_rejected(d, "draws above MAX_DRAWS")


func _test_decimal_codec() -> void:
	_check_eq(RngScript.u64_to_decimal(0, 0), "0", "u64 zero")
	_check_eq(RngScript.u64_to_decimal(0xFFFFFFFF, 0xFFFFFFFF), "18446744073709551615", "u64 max")
	_check_eq(RngScript.u64_to_decimal(0x5851F42D, 0x4C957F2D), "6364136223846793005", "u64 PCG multiplier")
	_check_eq(RngScript.decimal_to_u64("6364136223846793005"), PackedInt64Array([0x5851F42D, 0x4C957F2D]), "parse PCG multiplier")
	_check_eq(RngScript.decimal_to_u64("18446744073709551615"), PackedInt64Array([0xFFFFFFFF, 0xFFFFFFFF]), "parse u64 max")
	_check(RngScript.decimal_to_u64("18446744073709551616").is_empty(), "reject u64 overflow")
	_check(RngScript.decimal_to_u64("").is_empty(), "reject empty")
	_check(RngScript.decimal_to_u64("01").is_empty(), "reject leading zero")
	_check(RngScript.decimal_to_u64("-1").is_empty(), "reject sign")
	_check(RngScript.decimal_to_u64("1.0").is_empty(), "reject fraction")


func _test_rng_copy_independence() -> void:
	var original := _golden_rng()
	original.next_u32()
	var copy := original.duplicate_rng()
	_check(copy.equals(original), "copy equals original")
	copy.next_u32()
	copy.next_u32()
	_check(not copy.equals(original), "copy diverges after drawing")
	_check_eq(original.get_draw_count(), 1, "original draw count unchanged by copy")
	_check_eq(original.next_u32(), PCG32_GOLDEN[1], "original sequence unaffected by copy")


func _test_rng_serialization_round_trip() -> void:
	var fresh := _golden_rng().to_dict()
	_check_eq(fresh["algorithm"], "pcg32-xsh-rr", "serialized algorithm")
	_check_eq(fresh["version"], "1", "serialized version")
	_check_eq(fresh["increment"], "109", "serialized increment for stream 54")
	_check_eq(fresh["draws"], "0", "serialized draw count")

	var rng := _golden_rng()
	for i in 3:
		rng.next_u32()
	var errors: Array[String] = []
	var restored := RngScript.from_dict(rng.to_dict(), errors)
	_check(restored != null and errors.is_empty(), "restore valid rng dict")
	if restored == null:
		return
	_check(restored.equals(rng), "restored equals source")
	var continued := []
	for i in 3:
		continued.append(restored.next_u32())
	_check_eq(continued, PCG32_GOLDEN.slice(3), "restored rng continues the golden sequence")

	var via_json := RngScript.from_dict(JSON.parse_string(JSON.stringify(rng.to_dict())), errors)
	_check(via_json != null and via_json.equals(rng), "rng survives JSON text round trip")


func _expect_rng_rejected(data: Variant, label: String) -> void:
	var errors: Array[String] = []
	var result := RngScript.from_dict(data, errors)
	_check(result == null and not errors.is_empty(), "rng rejects " + label)


func _test_rng_serialization_strict() -> void:
	var base := _golden_rng().to_dict()
	_expect_rng_rejected("not a dict", "non-dictionary")
	var d := base.duplicate()
	d.erase("draws")
	_expect_rng_rejected(d, "missing key")
	d = base.duplicate()
	d["extra"] = "1"
	_expect_rng_rejected(d, "unknown key")
	d = base.duplicate()
	d["algorithm"] = "xorshift32"
	_expect_rng_rejected(d, "other algorithm")
	d = base.duplicate()
	d["state"] = 5
	_expect_rng_rejected(d, "numeric state")
	d = base.duplicate()
	d["state"] = "042"
	_expect_rng_rejected(d, "leading-zero state")
	d = base.duplicate()
	d["state"] = "18446744073709551616"
	_expect_rng_rejected(d, "state overflow")
	d = base.duplicate()
	d["increment"] = "108"
	_expect_rng_rejected(d, "even increment")
	d = base.duplicate()
	d["draws"] = "-1"
	_expect_rng_rejected(d, "negative draws")
	d = base.duplicate()
	d["draws"] = "9223372036854775808"
	_expect_rng_rejected(d, "draws beyond int64")

	d = base.duplicate()
	d["version"] = "2"
	var errors: Array[String] = []
	_check(RngScript.from_dict(d, errors) == null, "rng rejects future version")
	_check(errors.size() == 1 and errors[0].contains("unsupported version"), "future rng version reported as unsupported")


func _test_parse_int64() -> void:
	_check_eq(MonthStateScript.parse_int64("0"), PackedInt64Array([0]), "parse 0")
	_check_eq(MonthStateScript.parse_int64("-12"), PackedInt64Array([-12]), "parse -12")
	_check_eq(MonthStateScript.parse_int64("9223372036854775807"), PackedInt64Array([9223372036854775807]), "parse int64 max")
	_check_eq(MonthStateScript.parse_int64("-9223372036854775808"), PackedInt64Array([-9223372036854775807 - 1]), "parse int64 min")
	for bad in ["", "-", "-0", "+1", "01", "1e3", "1.0", " 1", "9223372036854775808", "-9223372036854775809"]:
		_check(MonthStateScript.parse_int64(bad).is_empty(), "parse_int64 rejects '%s'" % bad)
	_check(MonthStateScript.parse_int64(7).is_empty(), "parse_int64 rejects non-string")


func _test_month_state_fixture() -> void:
	var state := MonthStateScript.make_fixture()
	_check(state.validate().is_empty(), "fixture is valid")
	_check_eq(state.month, 1, "fixture month")
	_check_eq(state.generation, 0, "fixture generation")
	_check_eq(state.fixture_values["sample_wide"], 9007199254740993, "fixture wide value")
	_check(state.rng.equals(_golden_rng()), "fixture rng is the golden seed")


func _test_month_state_copy() -> void:
	var baseline := MonthStateScript.make_fixture()
	var before := baseline.to_json_text()
	var copy := baseline.duplicate_state()
	_check(copy.equals(baseline), "copy equals baseline")

	copy.fixture_values["sample_a"] = 99
	copy.fixture_values["sample_new"] = 1
	copy.month = 2
	copy.generation = 1
	copy.rng.next_int_range(1, 6)
	_check_eq(baseline.to_json_text(), before, "baseline unchanged after editing copy")
	_check_eq(baseline.fixture_values["sample_a"], 10, "baseline fixture value unchanged")
	_check(not baseline.fixture_values.has("sample_new"), "baseline has no added id")
	_check_eq(baseline.rng.get_draw_count(), 0, "baseline rng not consumed by copy")
	_check_eq(baseline.rng.next_u32(), PCG32_GOLDEN[0], "baseline rng sequence intact")


func _test_month_state_round_trip() -> void:
	var state := MonthStateScript.make_fixture()
	state.rng.next_u32()
	state.rng.next_u32()
	var text := state.to_json_text()
	_check(text.contains("\"sample_wide\":\"9007199254740993\""), "wide value serialized as exact decimal string")
	_check_eq(text, state.duplicate_state().to_json_text(), "serialization is canonical")

	var errors: Array[String] = []
	var restored := MonthStateScript.from_json_text(text, errors)
	_check(restored != null and errors.is_empty(), "restore fixture from JSON")
	if restored == null:
		printerr(errors)
		return
	_check(restored.equals(state), "restored state equals source")
	_check_eq(restored.fixture_values["sample_wide"], 9007199254740993, "wide value exact after reload")
	_check_eq(restored.rng.next_u32(), PCG32_GOLDEN[2], "restored rng continues golden sequence")


func _expect_state_rejected(data: Variant, label: String) -> Array[String]:
	var errors: Array[String] = []
	var result := MonthStateScript.from_dict(data, errors)
	_check(result == null and not errors.is_empty(), "month_state rejects " + label)
	return errors


func _test_month_state_strict() -> void:
	var base := MonthStateScript.make_fixture().to_dict()
	_expect_state_rejected([], "array")
	var d := base.duplicate(true)
	d["schema_version"] = "2"
	var errors := _expect_state_rejected(d, "future schema")
	_check(errors.size() == 1 and errors[0].contains("unsupported schema_version"), "future schema reported as unsupported")
	d = base.duplicate(true)
	d["schema_version"] = 1.0
	_expect_state_rejected(d, "float schema_version")
	d = base.duplicate(true)
	d["unknown"] = "x"
	_expect_state_rejected(d, "unknown key")
	d = base.duplicate(true)
	d.erase("rng")
	_expect_state_rejected(d, "missing rng")
	d = base.duplicate(true)
	d["format"] = "other.format"
	_expect_state_rejected(d, "wrong format")
	d = base.duplicate(true)
	d["run_id"] = ""
	_expect_state_rejected(d, "empty run_id")
	d = base.duplicate(true)
	d["run_id"] = "Run ID"
	_expect_state_rejected(d, "run_id outside [a-z0-9-]")
	d = base.duplicate(true)
	d["month"] = "0"
	_expect_state_rejected(d, "month 0")
	d = base.duplicate(true)
	d["generation"] = "-1"
	_expect_state_rejected(d, "negative generation")
	d = base.duplicate(true)
	d["fixture_values"]["sample_a"] = 10.0
	_expect_state_rejected(d, "float fixture value")
	d = base.duplicate(true)
	d["fixture_values"]["sample_a"] = "1.5"
	_expect_state_rejected(d, "fractional fixture value")
	d = base.duplicate(true)
	d["fixture_values"]["sample_a"] = "9223372036854775808"
	_expect_state_rejected(d, "fixture value beyond int64")
	d = base.duplicate(true)
	d["fixture_values"]["Bad-Id"] = "1"
	_expect_state_rejected(d, "invalid fixture id")
	d = base.duplicate(true)
	d["rng"]["increment"] = "108"
	_expect_state_rejected(d, "invalid nested rng")

	errors = []
	_check(MonthStateScript.from_json_text("{not json", errors) == null and not errors.is_empty(), "month_state rejects malformed JSON")
