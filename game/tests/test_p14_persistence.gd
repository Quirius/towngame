extends SceneTree
## P14 saves: the version 14 slot codec (openings, sealed months with the
## Plank order, Sawmill workers, cover and milling reserve, recomputation of
## the month, its milling and quotes on decode, tampered choices, Planks,
## momentum, works and founding buildings refused, P13 files unsupported and
## P14 files unsupported for the P13 codec, wrong scenario), the P14 records
## codec, and the P14 controller: refused locations (P5-P13 roots), the
## standing Sawmill workers, reserve, Plank order and upgrade persisted
## through a Seal and a cold reopen, the reopened forecast equal to the
## forecast before closing, and the Production challenge recording nothing.
## Runs only in a disposable user directory (scripts/verify_p14.ps1).
const Slot := preload("res://domain/p14_state.gd")
const Month := preload("res://domain/p14_month.gd")
const Rules := preload("res://domain/p14_rules.gd")
const PMarket := preload("res://domain/p14_market.gd")
const Codec := preload("res://persistence/p14_generation_codec.gd")
const RecordsCodec := preload("res://persistence/p14_records_codec.gd")
const P13Codec := preload("res://persistence/p13_generation_codec.gd")
const P13RecordsCodec := preload("res://persistence/p13_records_codec.gd")
const P13Slot := preload("res://domain/p13_state.gd")
const Controller := preload("res://app/p14_month_controller.gd")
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
	print("test_p14_persistence: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + label)


func _eq(actual: Variant, expected: Variant, label: String) -> void:
	_check(typeof(actual) == typeof(expected) and actual == expected, "%s (expected %s, got %s)" % [label, expected, actual])


func _sealed(key: String, edits: Dictionary) -> Array:
	var slot: Variant = Slot.open_p14(key, 0, 1, Legacy.empty_ranks())
	var errors: Array[String] = []
	var plan: Variant = Month.open_plan(slot, errors)
	_check(plan.apply_edits(edits, errors), "%s edits accepted: %s" % [key, errors])
	var step := Month.resolve(slot, plan.freeze())
	return [slot, step]


func _test_openings() -> void:
	for key in ["normal", "production"]:
		var slot: Variant = Slot.open_p14(key, 0, 1, Legacy.empty_ranks())
		var errors: Array[String] = []
		var text: String = Codec.new(key).encode(slot, {}, errors)
		_check(not text.is_empty(), key + ": the opening encodes: %s" % [errors])
		var back: Variant = Codec.new(key).decode(text)
		_check(back.is_valid() and back.get_state().to_text() == slot.to_text(), key + ": the opening decodes exactly")
		var other: Variant = Codec.new("production" if key == "normal" else "normal").decode(text)
		_check(not other.is_valid() and other.is_unsupported(), key + ": another slot's codec refuses it")
		_check(text.contains("\"envelope_version\":\"14\""), key + ": save version 14")


func _test_sealed_month() -> void:
	var edits := {Rules.COMMISSION_PREFIX + "kind": Rules.UPGRADE_KIND, Rules.COMMISSION_PREFIX + "workers": 3, Rules.MILL_RESERVE_ID: 25,
		PMarket.choice_id("side"): "export", PMarket.choice_id("reserve"): 5}
	var pair := _sealed("production", edits)
	var step: Variant = pair[1]
	_check(step.is_ok(), "a production month seals")
	if not step.is_ok():
		return
	var next: Variant = step.get_state()
	var errors: Array[String] = []
	var text: String = Codec.new("production").encode(next, step.get_outcome(), errors)
	_check(not text.is_empty(), "the sealed month encodes: %s" % [errors])
	var back: Variant = Codec.new("production").decode(text)
	_check(back.is_valid(), "the sealed month decodes: %s" % [back.get_errors()])
	if not back.is_valid():
		return
	_eq(back.get_state().to_text(), next.to_text(), "the slot is reproduced byte for byte")
	_eq(back.get_outcome()["record"]["works"], step.get_outcome()["record"]["works"], "milling, Planks and the Plank quote are recomputed on decode")
	var town: Variant = back.get_state().town
	_eq([town.works["mill_reserve"], town.works["mill_workers"], town.works["plank_order"]["side"], town.projects.size()], [25, 4, "export", 1],
		"reserve, Sawmill workers, Plank order and the open upgrade are saved")
	_check(text.contains(Rules.MILL_WORKERS_ID) and text.contains(PMarket.choice_id("reserve")), "the saved plan holds the P14 choices")


func _test_tampering() -> void:
	var pair := _sealed("production", {PMarket.choice_id("side"): "export", PMarket.choice_id("reserve"): 0})
	var step: Variant = pair[1]
	if not step.is_ok():
		_check(false, "seal for tampering")
		return
	var next: Variant = step.get_state()
	var outcome: Dictionary = step.get_outcome()
	var errors: Array[String] = []
	var forged := outcome.duplicate(true)
	forged["choices"][Rules.MILL_RESERVE_ID] = 21
	_eq(Codec.new("production").encode(next, forged, errors), "", "choices that do not give the slot are refused")
	var more: Variant = next.duplicate_state()
	more.town.works["planks"] = int(more.town.works["planks"]) + 1
	errors.clear()
	_eq(Codec.new("production").encode(more, outcome, errors), "", "forged Planks are refused")
	var moved: Variant = next.duplicate_state()
	moved.town.works["plank_momentum"] = int(moved.town.works["plank_momentum"]) + 1
	errors.clear()
	_eq(Codec.new("production").encode(moved, outcome, errors), "", "a forged Plank momentum is refused")
	var crowd: Variant = next.duplicate_state()
	crowd.town.works["mill_workers"] = 5
	_check(not crowd.validate().is_empty(), "more Sawmill workers than places fail validation")
	var founded: Variant = next.duplicate_state()
	founded.town.works["founded"]["market"] = 2
	_check(not founded.validate().is_empty(), "more founding buildings than buildings fail validation")
	var upgraded: Variant = next.duplicate_state()
	upgraded.town.buildings["market_upgrade"] = 2
	_check(not upgraded.validate().is_empty(), "more upgrades than Markets fail validation")
	var full: Variant = next.duplicate_state()
	full.town.works["planks"] = 31
	_check(not full.validate().is_empty(), "Planks above their storage fail validation")


func _test_foreign_files() -> void:
	var p13: Variant = P13Slot.open_p13("normal", 0, 1, Legacy.empty_ranks())
	var errors: Array[String] = []
	var p13_text: String = P13Codec.new("normal").encode(p13, {}, errors)
	_check(not p13_text.is_empty(), "a P13 opening encodes under P13")
	var read: Variant = Codec.new("normal").decode(p13_text)
	_check(not read.is_valid() and read.is_unsupported(), "a P13 file is unsupported for P14 (never read or migrated)")
	var p14: Variant = Slot.open_p14("normal", 0, 1, Legacy.empty_ranks())
	var p14_text: String = Codec.new("normal").encode(p14, {}, errors)
	var old: Variant = P13Codec.new("normal").decode(p14_text)
	_check(not old.is_valid() and old.is_unsupported(), "a P14 file is unsupported for P13")
	_check(not Codec.new("normal").decode(p14_text.replace("\"14\"", "\"13\"")).is_valid(), "a changed version fails")
	_check(not Codec.new("normal").decode(p14_text.substr(0, p14_text.length() - 3)).is_valid(), "a truncated file fails")


func _test_records() -> void:
	var errors: Array[String] = []
	var book: Variant = RecordsCodec.new_book()
	var text: String = RecordsCodec.new().encode(book, {}, errors)
	_check(not text.is_empty(), "an empty P14 records book encodes: %s" % [errors])
	_check(RecordsCodec.new().decode(text).is_valid(), "and decodes")
	var p13_text: String = P13RecordsCodec.new().encode(P13RecordsCodec.new_book(), {}, errors)
	_check(not RecordsCodec.new().decode(p13_text).is_valid() and RecordsCodec.new().decode(p13_text).is_unsupported(), "P13 records are unsupported for P14")
	_check(not P13RecordsCodec.new().decode(text).is_valid(), "P14 records are unsupported for P13")
	_check(not RecordsCodec.p14_record_errors({"id": "x"}).is_empty(), "a malformed record is refused")


func _test_controller() -> void:
	for root in ["user://towngame/p13", "user://towngame/p12", "user://towngame/p11", "user://towngame/p5", "user://towngame"]:
		var refused := Controller.new("normal", root)
		_check(not refused.open(), "P14 refuses the earlier root " + root)
	var root := "user://p14_persistence_%d" % Time.get_ticks_usec()
	var desk := Controller.new("production", root)
	_check(desk.open() and desk.is_practice(), "the Production challenge opens as practice in a disposable root")
	_eq(desk.get_directory(), root + "/production", "its own slot directory")
	_check(desk.commission_project(Rules.UPGRADE_KIND, 3, "normal"), "plan the Market upgrade")
	_check(desk.set_mill_reserve(25), "edit the milling reserve")
	_check(desk.set_order_fields("planks", {"side": "export", "reserve": 5}), "edit the Plank order")
	var view := desk.get_works_view()
	_check(view.get("forecast", false) and int(view["mill"]["made"]) == 8, "the works view has the exact milling forecast")
	_check(desk.seal(desk.get_seal_token()), "seal June")
	var committed := desk.get_committed_orders()
	_eq(committed["planks"]["side"], "export", "the sealed Plank order is committed")
	var before := JSON.stringify(desk.get_works_view(), "", true) + JSON.stringify(desk.get_market_view(), "", true)
	var reopened := Controller.new("production", root)
	_check(reopened.open(), "a cold reopen")
	_eq(reopened.get_committed_orders(), committed, "the Plank order survives a reopen")
	_eq(JSON.stringify(reopened.get_works_view(), "", true) + JSON.stringify(reopened.get_market_view(), "", true), before,
		"the reopened forecast equals the one before closing (no reroll)")
	_eq(reopened.get_works_view()["reserve"], 25, "the milling reserve survives")
	_eq(reopened.get_projects().size(), 1, "the open upgrade survives")
	_check(not reopened.get_last_works().is_empty(), "the last sealed works are shown after a reopen")
	_check(reopened.get_records().is_empty() and reopened.get_award_preview() == -1, "the challenge has no records and no Legacy award")
	var normal := Controller.new("normal", root)
	_check(normal.open() and not normal.is_practice(), "P14 Normal opens")
	_eq(normal.get_works_view()["places"], 0, "no Sawmill in Normal")
	_eq(normal.get_directory(), root + "/normal", "its own slot directory")
