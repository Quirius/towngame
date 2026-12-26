extends SceneTree
## P12 saves and runs in disposable directories under user://p12_tests: the
## P12 codec round trip of openings and sealed months (the month is
## recomputed from the saved earlier slot and plan), tamper and version
## checks, the controller's create / reopen with identical baseline,
## outcome and forecast, plan-only cover, the end of a Normal run (record,
## then exactly one award of floor(score / 100) LP, idempotent across
## reopens), the practice challenge (no record, no LP, restart), refusal of
## the earlier save roots and untouched earlier files.
const Slot := preload("res://domain/p12_state.gd")
const Month := preload("res://domain/p12_month.gd")
const Codec := preload("res://persistence/p12_generation_codec.gd")
const Controller := preload("res://app/p12_month_controller.gd")
const P11Controller := preload("res://app/p11_month_controller.gd")
const Strategy := preload("res://app/p12_strategy.gd")
const Book := preload("res://app/p12_record_book.gd")
const RecordsCodec := preload("res://persistence/p12_records_codec.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const StoreScript := preload("res://persistence/generation_store.gd")
const EnvelopeScript := preload("res://persistence/generation_envelope.gd")
const TEST_ROOT := "user://p12_tests"

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_remove_tree(TEST_ROOT)
	_test_codec_round_trip()
	_test_tampering()
	_test_controller_reopen()
	_test_normal_end_and_award()
	_test_challenge()
	_test_refusals_and_isolation()
	_remove_tree(TEST_ROOT)
	print("test_p12_persistence: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + label)


func _eq(actual: Variant, expected: Variant, label: String) -> void:
	_check(typeof(actual) == typeof(expected) and actual == expected, "%s (expected %s, got %s)" % [label, expected, actual])


func _remove_tree(path: String) -> void:
	assert(path == TEST_ROOT or path.begins_with(TEST_ROOT + "/"))
	if not DirAccess.dir_exists_absolute(path):
		return
	for file in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path + "/" + file)
	for sub in DirAccess.get_directories_at(path):
		_remove_tree(path + "/" + sub)
	DirAccess.remove_absolute(path)


func _fresh(name: String) -> String:
	var path := TEST_ROOT + "/" + name
	_remove_tree(path)
	DirAccess.make_dir_recursive_absolute(path)
	return path


func _hashes(directory: String) -> Dictionary:
	var out := {}
	if DirAccess.dir_exists_absolute(directory):
		for file in DirAccess.get_files_at(directory):
			out[file] = FileAccess.get_sha256(directory + "/" + file)
		for sub in DirAccess.get_directories_at(directory):
			var inner := _hashes(directory + "/" + sub)
			for key in inner:
				out[sub + "/" + key] = inner[key]
	return out


## Seals months of slot with strategy name; returns [slot, outcome].
func _play(slot: Variant, name: String, months: int) -> Array:
	var outcome := {}
	for i in months:
		if slot.is_finished():
			break
		var plan: Variant = Strategy.plan_for(name, slot)
		var step := Month.resolve(slot, plan.freeze())
		if not step.is_ok():
			_check(false, "%s month %d seals: %s" % [name, i + 1, step.get_errors()])
			break
		slot = step.get_state()
		outcome = step.get_outcome()
	return [slot, outcome]


func _test_codec_round_trip() -> void:
	var codec := Codec.new("normal")
	var opening := Slot.open_p12("normal", 0, 1, Legacy.empty_ranks())
	var errors: Array[String] = []
	var text := codec.encode(opening, {}, errors)
	_check(not text.is_empty(), "the opening encodes: %s" % [errors])
	var back: Variant = codec.decode(text)
	_check(back.is_valid() and back.get_state().to_text() == opening.to_text(), "the opening round-trips")
	_check(back.get_outcome().is_empty(), "an opening has no outcome")
	var played := _play(opening, "adaptive", 13)
	var slot: Variant = played[0]
	var outcome: Dictionary = played[1]
	errors.clear()
	text = codec.encode(slot, outcome, errors)
	_check(not text.is_empty() and text.length() < EnvelopeScript.MAX_FILE_BYTES, "month 13 encodes within the file limit: %s" % [errors])
	back = codec.decode(text)
	_check(back.is_valid(), "month 13 decodes: %s" % [back.get_errors()])
	if back.is_valid():
		_check(back.get_state().to_text() == slot.to_text(), "the slot round-trips exactly")
		_eq(JSON.stringify(back.get_outcome()["record"], "", true), JSON.stringify(outcome["record"], "", true), "the month is recomputed exactly")
	# A long run stays within one file (240 Chronicle rows, folded beyond).
	var long := _play(Slot.open_p12("normal", 0, 1, Legacy.empty_ranks()), "adaptive", 30)
	errors.clear()
	var long_text := codec.encode(long[0], long[1], errors)
	_check(not long_text.is_empty() and codec.decode(long_text).is_valid(), "a 30-month slot encodes and decodes")
	# Prepared openings and the challenge.
	var ranks := {"food": 2, "preparedness": 3, "stone": 1, "wood": 0}
	var prepared := Slot.open_p12("normal", 5, 2, ranks)
	errors.clear()
	var prepared_text := codec.encode(prepared, {}, errors)
	_check(not prepared_text.is_empty() and codec.decode(prepared_text).get_state().talents == ranks, "a later run with talents round-trips")
	var harvest_codec := Codec.new("harvest")
	errors.clear()
	_check(not harvest_codec.encode(Slot.open_p12("harvest", 0, 1, Legacy.empty_ranks()), {}, errors).is_empty(), "the challenge opening encodes")
	errors.clear()
	_check(codec.encode(Slot.open_p12("harvest", 0, 1, Legacy.empty_ranks()), {}, errors).is_empty(), "a slot never encodes under another key")


func _reseal(text: String, change: Callable) -> String:
	var json := JSON.new()
	json.parse(text)
	var data: Dictionary = json.data
	change.call(data)
	return EnvelopeScript.seal_payload(data)


func _test_tampering() -> void:
	var codec := Codec.new("normal")
	var played := _play(Slot.open_p12("normal", 0, 1, Legacy.empty_ranks()), "adaptive", 3)
	var errors: Array[String] = []
	var text := codec.encode(played[0], played[1], errors)
	_check(codec.decode(text).is_valid(), "the untouched file is valid")
	var cases := {
		"total": func(d: Dictionary) -> void: d["state"]["total"] = str(int(d["state"]["total"]) + 100),
		"stock": func(d: Dictionary) -> void: d["state"]["town"]["stocks"]["food"] = "1",
		"choice": func(d: Dictionary) -> void: d["choices"]["assign_food"] = str(int(d["choices"]["assign_food"]) + 1),
		"before": func(d: Dictionary) -> void: d["before"] = null,
		"claimed": func(d: Dictionary) -> void: d["state"]["score"]["claimed"] = ["pop_1000"],
		"roll": func(d: Dictionary) -> void: d["state"]["politics"]["roll"] = "1",
		"stream": func(d: Dictionary) -> void: d["state"]["rng"] = d["before"]["rng"],
	}
	for name in cases:
		var tampered := _reseal(text, cases[name])
		_check(not codec.decode(tampered).is_valid(), "a tampered %s fails" % name)
	var checksum := text.replace("\"payload_sha256\":\"", "\"payload_sha256\":\"0")
	_check(not codec.decode(checksum).is_valid(), "a broken checksum fails")
	var version := _reseal(text, func(d: Dictionary) -> void: d["envelope_version"] = "11")
	var old: Variant = codec.decode(version)
	_check(not old.is_valid() and old.is_unsupported(), "another version is unsupported, never reinterpreted")
	var other: Variant = Codec.new("harvest").decode(text)
	_check(not other.is_valid() and other.is_unsupported(), "a Normal file in the challenge slot is unsupported")
	var opening := Slot.open_p12("normal", 0, 1, Legacy.empty_ranks())
	var first := codec.encode(opening, {}, errors)
	var forged := _reseal(first, func(d: Dictionary) -> void: d["state"]["political"]["unrest"] = "90")
	_check(not codec.decode(forged).is_valid(), "an opening that is not the fixed opening fails")


func _test_controller_reopen() -> void:
	var root := _fresh("reopen")
	var desk := Controller.new("normal", root)
	_check(desk.open(), "a fresh P12 Normal opens: %s" % [desk.get_errors()])
	_eq(desk.get_directory(), root + "/normal", "its own slot directory")
	_check(desk.get_forecast() != null and desk.get_forecast().is_ok(), "the opening forecast is exact")
	_check(desk.get_storage()["food"]["capacity"] == 150, "storage is visible")
	for i in 3:
		_check(desk.seal(desk.get_seal_token()), "seal month %d" % (i + 1))
	_check(desk.set_assignment("food", 12), "plan more food workers")
	_check(desk.get_plan_values()["cover_food"] == 0, "cover starts at 0")
	var forecast: Variant = desk.get_forecast()
	var forecast_text: String = forecast.get_text()
	var baseline_text: String = (desk._legacy_slot() as Slot).to_text()
	var again := Controller.new("normal", root)
	_check(again.open(), "the slot reopens")
	_eq((again._legacy_slot() as Slot).to_text(), baseline_text, "the same baseline after reopening")
	_eq(JSON.stringify(again.get_last_outcome()["record"], "", true), JSON.stringify(desk.get_last_outcome()["record"], "", true), "the same last month")
	_check(again.set_assignment("food", 12), "the same plan again")
	var again_forecast: Variant = again.get_forecast()
	_eq(again_forecast.get_text(), forecast_text, "the same exact forecast")
	_eq(again.get_run()["months"], 3, "three months sealed")
	_check(not again.get_score_view().is_empty() and again.get_tax_view().has("income"), "score and tax views")


## A Normal run forced into an overthrow in memory (unrest 100, no food).
func _ended_run() -> Array:
	var slot: Variant = Slot.open_p12("normal", 0, 1, Legacy.empty_ranks())
	var outcome := {}
	var played := _play(slot, "adaptive", 2)
	slot = played[0]
	outcome = played[1]
	for i in 60:
		if slot.is_finished():
			break
		slot.political = {"legitimacy": 0, "unrest": 100}
		var errors: Array[String] = []
		var plan: Variant = Month.open_plan(slot, errors)
		plan.apply_edits({"assign_food": 0}, errors)
		var step := Month.resolve(slot, plan.freeze())
		if not step.is_ok():
			_check(false, "forced month seals: %s" % [step.get_errors()])
			break
		slot = step.get_state()
		outcome = step.get_outcome()
	return [slot, outcome]


func _test_normal_end_and_award() -> void:
	var root := _fresh("award")
	var ended := _ended_run()
	var slot: Variant = ended[0]
	_eq(slot.status, "overthrown", "the forced run ends in an overthrow")
	var record := Book.record_of_p12(slot)
	_check(not record.is_empty() and RecordsCodec.p12_record_errors(record).is_empty(), "a valid P12 record: %s" % [RecordsCodec.p12_record_errors(record)])
	_eq(record.get("rules", ""), "p12_score_v2", "the P12 score rule set (fully supplied months)")
	var store := StoreScript.new(root + "/normal", null, Codec.new("normal"))
	_check(store.write_generation(slot, ended[1]).is_committed(), "the terminal slot is saved")
	var desk := Controller.new("normal", root)
	_check(desk.open(), "the ended run opens: %s" % [desk.get_errors()])
	_eq([desk.is_terminal(), desk.get_final_state()], [true, "saved"], "the record and the award are saved on open")
	var view := desk.get_profile_view()
	_eq([view["awards"].size(), view["balance"]], [1, int(slot.total) / 100], "exactly one award of floor(score / 100) LP")
	_eq(desk.get_records().size(), 1, "one record")
	var again := Controller.new("normal", root)
	_check(again.open(), "reopen")
	_eq([again.get_profile_view()["awards"].size(), again.get_records().size()], [1, 1], "no duplicate award or record after a reopen")
	_check(again.start_new_run(again.get_seal_token(), false), "the next run starts after the award")
	_eq([again.get_run()["serial"], again.get_run()["months"], again.is_terminal()], [2, 0, false], "run 2 at its opening")
	var third := Controller.new("normal", root)
	_check(third.open() and third.get_profile_view()["awards"].size() == 1, "the award stays single")


func _test_challenge() -> void:
	var root := _fresh("challenge")
	var desk := Controller.new("harvest", root)
	_check(desk.open(), "the Sick harvest opens: %s" % [desk.get_errors()])
	_check(desk.is_practice() and desk.get_records().is_empty(), "practice, no records")
	_eq(desk.get_cover_view()["sick"], 8, "8 of 24 adults sick")
	for i in 3:
		_check(desk.cover_all_sick(), "cover the sick in month %d" % (i + 1))
		_check(desk.seal(desk.get_seal_token()), "seal month %d" % (i + 1))
	_eq([desk.get_run()["status"], desk.get_baseline().stocks["food"], desk.get_final_state()], ["complete", 60, "saved"],
		"covering every sick worker completes the challenge with 60 Food")
	_eq([DirAccess.dir_exists_absolute(root + "/records"), DirAccess.dir_exists_absolute(root + "/profile")], [false, false],
		"practice writes no record and no profile")
	_check(desk.restart_challenge(desk.get_seal_token()), "restart")
	_eq([desk.get_run()["serial"], desk.get_run()["months"], desk.get_baseline().stocks["food"]], [2, 0, 30], "run 2 at the challenge opening")


func _test_refusals_and_isolation() -> void:
	for root in ["user://towngame/p11", "user://towngame/p10", "user://towngame"]:
		var desk := Controller.new("normal", root)
		_check(not desk.open(), "a P12 slot refuses %s" % root)
	var bad := Controller.new("legacy", _fresh("bad"))
	_check(not bad.open(), "an unknown P12 slot is refused")
	# Earlier saves elsewhere are never touched by P12 play.
	var p11_root := _fresh("p11_saves")
	var old := P11Controller.new("normal", p11_root)
	_check(old.open() and old.seal(old.get_seal_token()), "an earlier P11 settlement exists")
	var before := _hashes(p11_root)
	var root := _fresh("p12_after_p11")
	var desk := Controller.new("normal", root)
	_check(desk.open() and desk.seal(desk.get_seal_token()), "P12 plays beside it")
	_eq(_hashes(p11_root), before, "the P11 files are byte-identical")
	var p11_again := P11Controller.new("normal", p11_root)
	_check(p11_again.open() and p11_again.get_run()["months"] == 1, "the P11 settlement still opens under its own rules")
