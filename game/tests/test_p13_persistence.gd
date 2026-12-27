extends SceneTree
## P13 saves: the version 13 slot codec (openings, sealed months with trade
## orders, recomputation of the month and its quotes on decode, tampered
## choices, momentum and orders refused, P12 files unsupported and P13 files
## unsupported for the P12 codec, wrong scenario), the P13 records codec, and
## the P13 controller: refused locations (P5-P12 roots), standing orders and
## momentum persisted through a Seal and a cold reopen, the reopened forecast
## equal to the forecast before closing, and the Trade challenge recording
## nothing. Runs only in a disposable user directory (scripts/verify_p13.ps1).
const Slot := preload("res://domain/p13_state.gd")
const Month := preload("res://domain/p13_month.gd")
const Market := preload("res://domain/p13_market.gd")
const Codec := preload("res://persistence/p13_generation_codec.gd")
const RecordsCodec := preload("res://persistence/p13_records_codec.gd")
const P12Codec := preload("res://persistence/p12_generation_codec.gd")
const P12RecordsCodec := preload("res://persistence/p12_records_codec.gd")
const P12Slot := preload("res://domain/p12_state.gd")
const Controller := preload("res://app/p13_month_controller.gd")
const Legacy := preload("res://domain/p11_legacy.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_test_openings()
	_test_sealed_month()
	_test_tampering()
	_test_foreign_files()
	_test_records()
	_test_controller()
	print("test_p13_persistence: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + label)


func _eq(actual: Variant, expected: Variant, label: String) -> void:
	_check(typeof(actual) == typeof(expected) and actual == expected, "%s (expected %s, got %s)" % [label, expected, actual])


func _sealed(edits: Dictionary) -> Array:
	var slot: Variant = Slot.open_p13("normal", 0, 1, Legacy.empty_ranks())
	var errors: Array[String] = []
	var plan: Variant = Month.open_plan(slot, errors)
	plan.apply_edits(edits, errors)
	var step := Month.resolve(slot, plan.freeze())
	return [slot, step]


func _test_openings() -> void:
	for key in ["normal", "trade"]:
		var slot: Variant = Slot.open_p13(key, 0, 1, Legacy.empty_ranks())
		var errors: Array[String] = []
		var text: String = Codec.new(key).encode(slot, {}, errors)
		_check(not text.is_empty(), key + ": the opening encodes: %s" % [errors])
		var back: Variant = Codec.new(key).decode(text)
		_check(back.is_valid() and back.get_state().to_text() == slot.to_text(), key + ": the opening decodes exactly")
		var other: Variant = Codec.new("trade" if key == "normal" else "normal").decode(text)
		_check(not other.is_valid() and other.is_unsupported(), key + ": another slot's codec refuses it")


func _test_sealed_month() -> void:
	var edits := {"trade_food_side": "import", "trade_food_reserve": 30, "trade_food_limit": 12, "trade_food_priority": "high",
		"trade_wood_side": "export", "trade_wood_reserve": 10, "trade_wood_limit": 4}
	var pair := _sealed(edits)
	var step: Variant = pair[1]
	_check(step.is_ok(), "a month with orders seals")
	if not step.is_ok():
		return
	var next: Variant = step.get_state()
	var errors: Array[String] = []
	var text: String = Codec.new("normal").encode(next, step.get_outcome(), errors)
	_check(not text.is_empty(), "the sealed month encodes: %s" % [errors])
	var back: Variant = Codec.new("normal").decode(text)
	_check(back.is_valid(), "the sealed month decodes: %s" % [back.get_errors()])
	if not back.is_valid():
		return
	_eq(back.get_state().to_text(), next.to_text(), "the slot is reproduced byte for byte")
	_eq(back.get_outcome()["record"]["market"], step.get_outcome()["record"]["market"], "the trade and its quotes are recomputed on decode")
	_eq(back.get_state().town.market_orders["food"]["side"], "import", "the standing order is saved")
	_check(text.contains("trade_food_limit"), "the saved plan holds the trade choices")


func _test_tampering() -> void:
	var pair := _sealed({"trade_food_side": "import", "trade_food_reserve": 30, "trade_food_limit": 12})
	var step: Variant = pair[1]
	if not step.is_ok():
		_check(false, "seal for tampering")
		return
	var next: Variant = step.get_state()
	var outcome: Dictionary = step.get_outcome()
	var errors: Array[String] = []
	var forged := outcome.duplicate(true)
	forged["choices"]["trade_food_limit"] = 11
	_eq(Codec.new("normal").encode(next, forged, errors), "", "choices that do not give the slot are refused")
	var moved: Variant = next.duplicate_state()
	moved.town.market_momentum["food"] = int(moved.town.market_momentum["food"]) + 1
	errors.clear()
	_eq(Codec.new("normal").encode(moved, outcome, errors), "", "a forged momentum is refused")
	var bad: Variant = next.duplicate_state()
	bad.town.market_orders["food"]["side"] = "both"
	errors.clear()
	_eq(Codec.new("normal").encode(bad, outcome, errors), "", "an invalid order is refused")
	var high: Variant = next.duplicate_state()
	high.town.market_momentum["wood"] = Market.MOMENTUM_MAX + 1
	_check(not high.validate().is_empty(), "momentum out of range fails validation")


func _test_foreign_files() -> void:
	var p12: Variant = P12Slot.open_p12("normal", 0, 1, Legacy.empty_ranks())
	var errors: Array[String] = []
	var p12_text: String = P12Codec.new("normal").encode(p12, {}, errors)
	_check(not p12_text.is_empty(), "a P12 opening encodes under P12")
	var read: Variant = Codec.new("normal").decode(p12_text)
	_check(not read.is_valid() and read.is_unsupported(), "a P12 file is unsupported for P13 (never read or migrated)")
	var p13: Variant = Slot.open_p13("normal", 0, 1, Legacy.empty_ranks())
	var p13_text: String = Codec.new("normal").encode(p13, {}, errors)
	var old: Variant = P12Codec.new("normal").decode(p13_text)
	_check(not old.is_valid() and old.is_unsupported(), "a P13 file is unsupported for P12")
	_check(not Codec.new("normal").decode(p13_text.replace("\"13\"", "\"12\"")).is_valid(), "a changed version fails")
	_check(not Codec.new("normal").decode(p13_text.substr(0, p13_text.length() - 3)).is_valid(), "a truncated file fails")


func _test_records() -> void:
	var errors: Array[String] = []
	var book: Variant = RecordsCodec.new_book()
	var text: String = RecordsCodec.new().encode(book, {}, errors)
	_check(not text.is_empty(), "an empty P13 records book encodes: %s" % [errors])
	_check(RecordsCodec.new().decode(text).is_valid(), "and decodes")
	var p12_text: String = P12RecordsCodec.new().encode(P12RecordsCodec.new_book(), {}, errors)
	_check(not RecordsCodec.new().decode(p12_text).is_valid() and RecordsCodec.new().decode(p12_text).is_unsupported(), "P12 records are unsupported for P13")
	_check(not P12RecordsCodec.new().decode(text).is_valid(), "P13 records are unsupported for P12")
	_check(not RecordsCodec.p13_record_errors({"id": "x"}).is_empty(), "a malformed record is refused")


func _test_controller() -> void:
	for root in ["user://towngame/p12", "user://towngame/p11", "user://towngame/p5", "user://towngame"]:
		var refused := Controller.new("normal", root)
		_check(not refused.open(), "P13 refuses the earlier root " + root)
	var root := "user://p13_persistence_%d" % Time.get_ticks_usec()
	var desk := Controller.new("normal", root)
	_check(desk.open(), "P13 Normal opens in a disposable root")
	_eq(desk.get_directory(), root + "/normal", "its own slot directory")
	_check(desk.set_order_fields("food", {"side": "import", "reserve": 25, "limit": 10, "priority": "high"}), "edit a standing order")
	var view := desk.get_market_view()
	_check(view.get("forecast", false) and int(view["capacity"]) == 12, "the market view has the exact forecast and capacity 12")
	_check(desk.seal(desk.get_seal_token()), "seal month 1")
	var committed := desk.get_committed_orders()
	_eq(committed["food"]["side"], "import", "the sealed order is committed")
	var before := JSON.stringify(desk.get_market_view(), "", true)
	var baseline: Variant = desk.get_baseline()
	var momentum: Dictionary = (baseline.market_momentum as Dictionary).duplicate()
	var reopened := Controller.new("normal", root)
	_check(reopened.open(), "a cold reopen")
	_eq(reopened.get_committed_orders(), committed, "standing orders survive a reopen")
	var reopened_baseline: Variant = reopened.get_baseline()
	_eq(reopened_baseline.market_momentum, momentum, "trade momentum survives a reopen")
	_eq(JSON.stringify(reopened.get_market_view(), "", true), before, "the reopened forecast equals the one before closing (no reroll)")
	_check(not reopened.get_last_market().is_empty(), "the last sealed market is shown after a reopen")
	var trade := Controller.new("trade", root)
	_check(trade.open() and trade.is_practice(), "the Trade challenge opens as practice")
	_eq(trade.get_directory(), root + "/trade", "its own slot directory")
	_check(trade.get_records().is_empty(), "the challenge has no records")
	_eq(trade.get_award_preview(), -1, "and no Legacy award")
