extends SceneTree
## P15 saves: the version 15 slot codec (openings, a sealed indebted month
## with the scholars, focus and new discovery, recomputation of the month, its
## research and treasury on decode, the signed treasury as a canonical signed
## decimal string and every other stock non-negative, tampered choices,
## research and debt refused, P14 files unsupported and P15 files unsupported
## for the P14 codec, wrong scenario), the P15 records codec, and the P15
## controller: refused locations (P5-P14 roots), the scholars, focus and
## debt persisted through a Seal and a cold reopen, the reopened forecast
## equal to the forecast before closing, the Chronicle's signed treasury and
## the Research challenge recording nothing.
## Runs only in a disposable user directory (scripts/verify_p15.ps1).
const Slot := preload("res://domain/p15_state.gd")
const Month := preload("res://domain/p15_month.gd")
const Rules := preload("res://domain/p15_rules.gd")
const Codec := preload("res://persistence/p15_generation_codec.gd")
const RecordsCodec := preload("res://persistence/p15_records_codec.gd")
const P14Codec := preload("res://persistence/p14_generation_codec.gd")
const P14RecordsCodec := preload("res://persistence/p14_records_codec.gd")
const P14Slot := preload("res://domain/p14_state.gd")
const Controller := preload("res://app/p15_month_controller.gd")
const Legacy := preload("res://domain/p11_legacy.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_test_openings()
	_test_sealed_debt_month()
	_test_tampering()
	_test_foreign_files()
	_test_records()
	_test_controller()
	print("test_p15_persistence: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + label)


func _eq(actual: Variant, expected: Variant, label: String) -> void:
	_check(typeof(actual) == typeof(expected) and actual == expected, "%s (expected %s, got %s)" % [label, expected, actual])


func _sealed(key: String, edits: Dictionary) -> Array:
	var slot: Variant = Slot.open_p15(key, 0, 1, Legacy.empty_ranks())
	var errors: Array[String] = []
	var plan: Variant = Month.open_plan(slot, errors)
	_check(plan.apply_edits(edits, errors), "%s edits accepted: %s" % [key, errors])
	var step := Month.resolve(slot, plan.freeze())
	return [slot, step]


func _granaries() -> Dictionary:
	return {Rules.RESEARCH_COMMISSION_ID: "granaries", Rules.RESEARCH_FOCUS_ID: "granaries"}


func _test_openings() -> void:
	for key in ["normal", "research"]:
		var slot: Variant = Slot.open_p15(key, 0, 1, Legacy.empty_ranks())
		var errors: Array[String] = []
		var text: String = Codec.new(key).encode(slot, {}, errors)
		_check(not text.is_empty(), key + ": the opening encodes: %s" % [errors])
		var back: Variant = Codec.new(key).decode(text)
		_check(back.is_valid() and back.get_state().to_text() == slot.to_text(), key + ": the opening decodes exactly")
		var other: Variant = Codec.new("research" if key == "normal" else "normal").decode(text)
		_check(not other.is_valid() and other.is_unsupported(), key + ": another slot's codec refuses it")
		_check(text.contains("\"envelope_version\":\"15\""), key + ": save version 15")


func _test_sealed_debt_month() -> void:
	var pair := _sealed("research", _granaries())
	var step: Variant = pair[1]
	_check(step.is_ok(), "the June research month seals")
	if not step.is_ok():
		return
	var next: Variant = step.get_state()
	_eq(next.town.stocks["coin"], -2, "the slot closes at -2 Coin")
	var errors: Array[String] = []
	var text: String = Codec.new("research").encode(next, step.get_outcome(), errors)
	_check(not text.is_empty(), "the indebted month encodes: %s" % [errors])
	_check(text.contains("\"coin\":\"-2\""), "the treasury is saved as a signed decimal string")
	var back: Variant = Codec.new("research").decode(text)
	_check(back.is_valid(), "the indebted month decodes: %s" % [back.get_errors()])
	if not back.is_valid():
		return
	_eq(back.get_state().to_text(), next.to_text(), "the slot is reproduced byte for byte")
	var record: Dictionary = back.get_outcome()["record"]
	_eq([record["treasury"]["closing"], record["treasury"]["pressure"], record["research"]["work"]["points"]], [-2, 5, 6],
		"research and the treasury are recomputed on decode")
	var town: Variant = back.get_state().town
	_eq([town.stocks["coin"], town.research["debt_months"], town.research["active"], town.research["scholars"],
		town.research["discoveries"]["granaries"]["progress"], town.research["discoveries"]["granaries"]["funded"]], [-2, 1, "granaries", 6, 6, true],
		"Coin, debt months, focus, scholars and the paid progress are saved")
	for r in ["food", "stone", "wood"]:
		_check(int(town.stocks[r]) >= 0, r + " stays non-negative")
	_check(text.contains(Rules.SCHOLARS_ID) and text.contains(Rules.RESEARCH_COMMISSION_ID) and text.contains(Rules.RESEARCH_FOCUS_ID),
		"the saved plan holds the P15 choices")


func _test_tampering() -> void:
	var pair := _sealed("research", _granaries())
	var step: Variant = pair[1]
	if not step.is_ok():
		_check(false, "seal for tampering")
		return
	var next: Variant = step.get_state()
	var outcome: Dictionary = step.get_outcome()
	var errors: Array[String] = []
	var text: String = Codec.new("research").encode(next, outcome, errors)
	var forged := outcome.duplicate(true)
	forged["choices"][Rules.SCHOLARS_ID] = 5
	errors.clear()
	_eq(Codec.new("research").encode(next, forged, errors), "", "choices that do not give the slot are refused")
	var cleared: Variant = next.duplicate_state()
	cleared.town.stocks["coin"] = 0
	errors.clear()
	_eq(Codec.new("research").encode(cleared, outcome, errors), "", "a forgiven debt is refused")
	var no_months: Variant = next.duplicate_state()
	no_months.town.research["debt_months"] = 0
	_check(not no_months.validate().is_empty(), "a debt without indebted months fails validation")
	var hidden: Variant = next.duplicate_state()
	hidden.town.research["discoveries"]["granaries"]["progress"] = 7
	errors.clear()
	_eq(Codec.new("research").encode(hidden, outcome, errors), "", "forged research progress is refused")
	var crowd: Variant = next.duplicate_state()
	crowd.town.research["scholars"] = 7
	_check(not crowd.validate().is_empty(), "more scholars than places fail validation")
	var negative: Variant = next.duplicate_state()
	negative.town.stocks["food"] = -1
	_check(not negative.validate().is_empty(), "negative Food fails validation (only Coin is signed)")
	if not text.is_empty():
		_check(not Codec.new("research").decode(text.replace("\"coin\":\"-2\"", "\"coin\":\"-02\"")).is_valid(), "a non-canonical signed Coin fails")
		_check(not Codec.new("research").decode(text.replace("\"coin\":\"-2\"", "\"coin\":\"2\"")).is_valid(), "a flipped sign fails")
		_check(not Codec.new("research").decode(text.substr(0, text.length() - 3)).is_valid(), "a truncated file fails")


func _test_foreign_files() -> void:
	var p14: Variant = P14Slot.open_p14("normal", 0, 1, Legacy.empty_ranks())
	var errors: Array[String] = []
	var p14_text: String = P14Codec.new("normal").encode(p14, {}, errors)
	_check(not p14_text.is_empty(), "a P14 opening encodes under P14")
	var read: Variant = Codec.new("normal").decode(p14_text)
	_check(not read.is_valid() and read.is_unsupported(), "a P14 file is unsupported for P15 (never read or migrated)")
	var p15: Variant = Slot.open_p15("normal", 0, 1, Legacy.empty_ranks())
	var p15_text: String = Codec.new("normal").encode(p15, {}, errors)
	var old: Variant = P14Codec.new("normal").decode(p15_text)
	_check(not old.is_valid() and old.is_unsupported(), "a P15 file is unsupported for P14")
	_check(not Codec.new("normal").decode(p15_text.replace("\"envelope_version\":\"15\"", "\"envelope_version\":\"14\"")).is_valid(), "a changed version fails")


func _test_records() -> void:
	var errors: Array[String] = []
	var book: Variant = RecordsCodec.new_book()
	var text: String = RecordsCodec.new().encode(book, {}, errors)
	_check(not text.is_empty(), "an empty P15 records book encodes: %s" % [errors])
	_check(RecordsCodec.new().decode(text).is_valid(), "and decodes")
	var p14_text: String = P14RecordsCodec.new().encode(P14RecordsCodec.new_book(), {}, errors)
	_check(not RecordsCodec.new().decode(p14_text).is_valid() and RecordsCodec.new().decode(p14_text).is_unsupported(), "P14 records are unsupported for P15")
	_check(not P14RecordsCodec.new().decode(text).is_valid(), "P15 records are unsupported for P14")
	_check(not RecordsCodec.p15_record_errors({"id": "x"}).is_empty(), "a malformed record is refused")


func _test_controller() -> void:
	for root in ["user://towngame/p14", "user://towngame/p13", "user://towngame/p12", "user://towngame/p11", "user://towngame/p5", "user://towngame"]:
		var refused := Controller.new("normal", root)
		_check(not refused.open(), "P15 refuses the earlier root " + root)
	var root := "user://p15_persistence_%d" % Time.get_ticks_usec()
	var desk := Controller.new("research", root)
	_check(desk.open() and desk.is_practice(), "the Research challenge opens as practice in a disposable root")
	_eq(desk.get_directory(), root + "/research", "its own slot directory")
	_check(desk.commission_research("granaries"), "commission Improved granaries")
	var view := desk.get_treasury_view()
	_check(view.get("forecast", false) and int(view["treasury"]["closing"]) == -2 and int(view["treasury"]["pressure"]) == 5,
		"the forecast closes at -2 with +5 pressure")
	_check(desk.seal(desk.get_seal_token()), "seal June")
	_eq(desk.get_treasury_view()["coin"], -2, "the treasury is -2 after the Seal")
	var row: Dictionary = desk.get_chronicle().back()
	_eq(int(row["treasury"]["closing"]), -2, "the Chronicle row keeps the signed closing")
	_eq(int(row["research"]["points"]), 6, "the Chronicle row keeps the research points")
	_check(not desk.get_last_research().is_empty(), "the last research is shown")
	var before := JSON.stringify(desk.get_research_view(), "", true) + JSON.stringify(desk.get_treasury_view(), "", true)
	var reopened := Controller.new("research", root)
	_check(reopened.open(), "a cold reopen")
	_eq(JSON.stringify(reopened.get_research_view(), "", true) + JSON.stringify(reopened.get_treasury_view(), "", true), before,
		"the reopened research and treasury equal the ones before closing (no reroll)")
	_eq([reopened.get_treasury_view()["coin"], reopened.get_treasury_view()["debt_months"]], [-2, 1], "the debt survives a reopen")
	_eq(JSON.stringify(reopened.get_chronicle()), JSON.stringify(desk.get_chronicle()), "the Chronicle survives a reopen")
	_check(not reopened.get_last_research().is_empty(), "the last research is shown after a reopen")
	_check(reopened.get_records().is_empty() and reopened.get_award_preview() == -1, "the challenge has no records and no Legacy award")
	var normal := Controller.new("normal", root)
	_check(normal.open() and not normal.is_practice(), "P15 Normal opens")
	_eq(normal.get_research_view()["places"], 0, "no scholar places in Normal")
	_eq(normal.get_treasury_view()["coin"], P14Slot.open_p14("normal", 0, 1, Legacy.empty_ranks()).town.stocks["coin"],
		"P15 Normal opens with the P14 Normal treasury")
	_eq(normal.get_directory(), root + "/normal", "its own slot directory")
	_check(not normal.set_scholars(1) and int(normal.get_research_view()["planned"]) == 0, "no scholars without a Hall")
