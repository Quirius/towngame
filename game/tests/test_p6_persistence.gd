extends SceneTree
## Disposable P6 controller/persistence regressions. Run headless from game/.
## Every accessed save directory belongs to user://p6_tests/.

const ControllerScript := preload("res://app/p6_month_controller.gd")
const P5ControllerScript := preload("res://app/p5_month_controller.gd")
const P4ControllerScript := preload("res://app/p4_month_controller.gd")
const CodecScript := preload("res://persistence/p6_generation_codec.gd")
const P5CodecScript := preload("res://persistence/p5_generation_codec.gd")
const EnvelopeScript := preload("res://persistence/generation_envelope.gd")
const FaultIOScript := preload("res://tests/fault_storage_io.gd")
const Climate := preload("res://domain/p6_climate.gd")
const Rules := preload("res://domain/p4_rules.gd")
const P4Diagnostic := preload("res://app/p4_replay_diagnostic.gd")
const SeasonReplay := preload("res://app/p6_replay_diagnostic.gd")
const TEST_ROOT := "user://p6_tests"
const PATH := {"food": 10, "stone": 0, "wood": 6}
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_test_slots_and_cold_reopen()
	_test_rollover_and_stable_month()
	_test_winter_success_and_terminal()
	_test_winter_failure_and_prewinter_hardship()
	_test_failed_write_retry_discard()
	_test_uncertain_promotion_and_crash()
	_test_restart_failure_and_stale_tokens()
	_test_codec_and_foreign_files()
	_test_refused_directories()
	_test_long_replay()
	_remove_tree(TEST_ROOT)
	print("test_p6_persistence: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + label)


func _eq(actual: Variant, expected: Variant, label: String) -> void:
	_check(typeof(actual) == typeof(expected) and actual == expected,
		"%s (expected %s, got %s)" % [label, expected, actual])


func _canon(value: Variant) -> String:
	return JSON.stringify(value, "", true)


func _remove_tree(path: String) -> void:
	assert(path == TEST_ROOT or path.begins_with(TEST_ROOT + "/"))
	if not DirAccess.dir_exists_absolute(path):
		return
	var directory := DirAccess.open(path)
	if directory == null:
		return
	for file in directory.get_files():
		DirAccess.remove_absolute(path + "/" + file)
	for sub in directory.get_directories():
		_remove_tree(path + "/" + sub)
	DirAccess.remove_absolute(path)


func _fresh(name: String) -> String:
	var path := TEST_ROOT + "/" + name
	_remove_tree(path)
	DirAccess.make_dir_recursive_absolute(path)
	return path


func _opened(scenario: String, root: String, io: StorageIO = null) -> ControllerScript:
	var controller := ControllerScript.new(scenario, root, io)
	_check(controller.open(), "%s opens: %s" % [scenario, controller.get_errors()])
	return controller


func _snapshot(directory: String) -> Dictionary:
	var texts: Dictionary = {}
	if DirAccess.dir_exists_absolute(directory):
		for file in DirAccess.get_files_at(directory):
			if file.ends_with(".tgsave"):
				texts[file] = FileAccess.get_file_as_string(directory + "/" + file)
	return texts


func _latest(directory: String) -> String:
	var snapshot := _snapshot(directory)
	var names: Array = snapshot.keys()
	names.sort()
	return snapshot[names.back()] if not names.is_empty() else ""


func _write(path: String, text: String) -> void:
	assert(path.begins_with(TEST_ROOT + "/"))
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	_check(file != null, "test fixture file opens")
	if file != null:
		file.store_string(text)
		file.close()


func _seal_exact(controller: ControllerScript, label: String) -> bool:
	var forecast := controller.get_forecast()
	_check(forecast != null and forecast.is_ok(), label + ": forecast valid")
	if forecast == null or not forecast.is_ok():
		return false
	var record: Dictionary = forecast.get_record()
	var stocks: Dictionary = forecast.get_closing_stocks()
	var climate := controller.get_climate()
	var token: int = controller.get_seal_token()
	var ok: bool = controller.seal(token)
	_check(ok, label + ": seal succeeds %s" % [controller.get_errors()])
	if ok:
		_eq(_canon(controller.get_last_outcome()["record"]), _canon(record), label + ": forecast equals sealed record")
		_eq(_canon(controller.get_baseline().stocks), _canon(stocks), label + ": forecast equals saved stocks")
		_eq(controller.get_last_climate(), climate, label + ": sealed with the climate shown before planning")
		_check(not controller.seal(token), label + ": duplicate token rejected")
	return ok


func _assert_locked(controller: ControllerScript, label: String) -> void:
	var baseline: String = _canon(controller.get_baseline().to_dict())
	var objective: String = _canon(controller.get_objective())
	var files := _snapshot(controller.get_directory())
	_check(controller.is_terminal() and not controller.can_seal(), label + ": terminal")
	_check(controller.get_forecast() == null, label + ": no future month")
	_check(not controller.set_assignment("wood", 0), label + ": workforce edit rejected")
	_check(not controller.commission_project("farm"), label + ": commission rejected")
	_check(not controller.reset_all() and not controller.undo(), label + ": reset and undo rejected")
	_check(not controller.seal(controller.get_seal_token()), label + ": seal rejected")
	_eq(_canon(controller.get_baseline().to_dict()), baseline, label + ": baseline unchanged")
	_eq(_canon(controller.get_objective()), objective, label + ": objective unchanged")
	_eq(_snapshot(controller.get_directory()), files, label + ": files unchanged")


## Seals the challenge with PATH through October, November and the first
## sealed_winter winter months. Returns the controller.
func _winter_until(root: String, sealed_winter: int, io: StorageIO = null) -> ControllerScript:
	var controller := _opened("winter", root, io)
	_check(controller.set_assignments(PATH), "challenge path assignment")
	for i in 2 + sealed_winter:
		_seal_exact(controller, "challenge setup %d" % i)
	return controller


func _test_slots_and_cold_reopen() -> void:
	var root := _fresh("slots")
	var legacy4 := P4ControllerScript.new(root + "/legacy_p4")
	_check(legacy4.open() and legacy4.seal(legacy4.get_seal_token()), "disposable P4 run")
	var legacy5 := P5ControllerScript.new("heating", root + "/legacy_p5")
	_check(legacy5.open() and legacy5.set_assignment("wood", 8) and legacy5.seal(legacy5.get_seal_token()), "disposable P5 slot")
	var before4 := _snapshot(legacy4.get_directory())
	var before5 := _snapshot(legacy5.get_directory())
	var saved := {}
	for scenario: String in ["normal", "winter"]:
		var controller := _opened(scenario, root + "/p6")
		_eq(controller.get_directory(), root + "/p6/" + scenario, scenario + ": separate slot")
		_eq(controller.get_objective(), {"met": 0, "status": "active"}, scenario + ": objective")
		_eq(controller.get_baseline().month, 1, scenario + ": run month index 1")
		_check(controller.get_last_outcome().is_empty() and controller.get_last_climate().is_empty(), scenario + ": no invented report")
		var reopened := _opened(scenario, root + "/p6")
		_check(reopened.get_baseline().equals(controller.get_baseline()), scenario + ": cold reopen preserves town")
		_eq(reopened.get_climate(), controller.get_climate(), scenario + ": cold reopen preserves revealed weather")
		saved[scenario] = _snapshot(controller.get_directory())
	var normal := _opened("normal", root + "/p6")
	_eq(Climate.date_label(normal.get_climate()), "March 1250", "Normal opens March 1250")
	_eq(normal.get_forecast().get_closing_stocks(), {"food": 64, "wood": 30, "stone": 24, "coin": 43}, "Normal March unchanged equals P5")
	_seal_exact(normal, "normal March")
	_eq(Climate.date_label(normal.get_climate()), "April 1250", "Normal advances to April")
	_eq(_snapshot(root + "/p6/winter"), saved.winter, "Normal leaves the challenge byte-identical")
	var winter := _opened("winter", root + "/p6")
	_eq(Climate.date_label(winter.get_climate()), "October 1250", "challenge opens October 1250")
	_eq([winter.get_climate().severity, winter.get_climate().next_outlook], ["normal", "harsh"], "October weather and winter outlook known before planning")
	_seal_exact(winter, "winter October")
	_eq(_snapshot(legacy4.get_directory()), before4, "P6 leaves P4 byte-identical")
	_eq(_snapshot(legacy5.get_directory()), before5, "P6 leaves P5 byte-identical")
	_check(_opened("normal", root + "/p6").get_baseline().month == 2, "Normal progress independent of the challenge")


func _test_rollover_and_stable_month() -> void:
	var root := _fresh("rollover")
	var controller := _opened("normal", root)
	var climate := controller.get_climate()
	var first := controller.get_forecast().get_record()
	_check(controller.set_assignment("wood", 6), "edit the plan")
	_eq(controller.get_climate(), climate, "plan edits never change the weather")
	_check(controller.undo(), "undo")
	_eq(_canon(controller.get_forecast().get_record()), _canon(first), "same plan, same exact forecast")
	_check(controller.set_assignment("wood", 6), "edit again")
	var reopened := _opened("normal", root)
	_eq(reopened.get_climate(), climate, "reload does not reroll the month")
	_eq(_canon(reopened.get_forecast().get_record()), _canon(first), "reload discards unsealed edits and keeps the forecast")
	controller = reopened
	var dates := []
	for i in 12:
		dates.append(Climate.date_label(controller.get_climate()))
		if not _seal_exact(controller, "rollover %d" % i):
			return
		if i % 4 == 3:
			controller = _opened("normal", root)
	_eq(dates.slice(8, 12), ["November 1250", "December 1250", "January 1251", "February 1251"], "December 1250 rolls to January 1251")
	_eq(Climate.date_label(controller.get_climate()), "March 1251", "a year later")
	_eq(controller.get_baseline().month, 13, "run month index keeps counting")
	_eq(controller.get_seal_token(), 12, "slot token independent of the date")


func _test_winter_success_and_terminal() -> void:
	var root := _fresh("winter_win")
	var controller := _opened("winter", root)
	_check(controller.set_assignments(PATH), "documented October reassignment")
	var expected := [[0, "active"], [0, "active"], [1, "active"], [2, "active"], [3, "complete"]]
	for i in 5:
		if not _seal_exact(controller, "winter success %d" % i):
			return
		_eq([controller.get_objective().met, controller.get_objective().status], expected[i], "objective after month %d" % (i + 1))
		var record: Dictionary = controller.get_last_outcome().record
		_eq([record.needs.food.unmet, record.needs.heating.unmet], [0, 0], "documented path supplied month %d" % (i + 1))
		controller = _opened("winter", root)
		_eq(controller.get_objective().met, expected[i][0], "objective persists through reopen %d" % (i + 1))
	_eq(Climate.date_label(controller.get_climate()), "March 1251", "challenge completes in March 1251")
	_eq(controller.get_baseline().stocks.food, 20, "food left in March")
	_eq(controller.get_baseline().stocks.wood, 13, "wood left in March")
	_assert_locked(controller, "winter complete")
	var token := controller.get_seal_token()
	_check(controller.restart_confirmed(token), "complete challenge can restart")
	_check(not controller.is_terminal() and not controller.seal(token), "restart unlocks and rejects the old token")
	_eq(Climate.date_label(controller.get_climate()), "October 1250", "restart returns to October 1250")
	_eq(_opened("winter", root).get_objective(), {"met": 0, "status": "active"}, "restart persists")


func _test_winter_failure_and_prewinter_hardship() -> void:
	var root := _fresh("winter_fail")
	var controller := _opened("winter", root)
	for i in 2:
		_seal_exact(controller, "unchanged autumn %d" % i)
		_eq(controller.get_objective().status, "active", "autumn keeps the attempt active")
	var forecast: Dictionary = controller.get_forecast().get_record()
	_eq([forecast.needs.heating.required, forecast.needs.heating.unmet], [15, 10], "December forecast shows the heating gap")
	_seal_exact(controller, "unchanged December")
	_eq(controller.get_objective(), {"met": 0, "status": "failed"}, "a short winter month fails the attempt")
	_assert_locked(_opened("winter", root), "failed after reopen")
	root = _fresh("prewinter")
	controller = _opened("winter", root)
	_check(controller.set_assignments({"food": 0, "stone": 16, "wood": 0}), "deliberately starve the autumn")
	_seal_exact(controller, "pre-winter October")
	_seal_exact(controller, "pre-winter November")
	_check(controller.get_last_outcome().record.migration.hardship, "November is a hard month")
	_eq(controller.get_objective(), {"met": 0, "status": "active"}, "hardship before December does not count")


func _test_failed_write_retry_discard() -> void:
	for discard: bool in [false, true]:
		var root := _fresh("failed_write_%s" % discard)
		var io := FaultIOScript.new()
		var controller := _winter_until(root, 0, io)
		var baseline := controller.get_baseline()
		var objective := controller.get_objective()
		var climate := controller.get_climate()
		var files := _snapshot(controller.get_directory())
		var record: Dictionary = controller.get_forecast().get_record()
		io.fail_write = true
		_check(not controller.seal(controller.get_seal_token()), "December write fault rejected")
		_eq(controller.get_phase(), ControllerScript.Phase.SAVE_FAILED, "write fault phase")
		_check(controller.get_baseline().equals(baseline), "failed write keeps the town")
		_eq(controller.get_objective(), objective, "failed write keeps the objective")
		_eq(controller.get_climate(), climate, "failed write keeps the month and its weather")
		_eq(_snapshot(controller.get_directory()), files, "failed write keeps the files")
		io.fail_write = false
		if discard:
			_check(controller.discard_failed_save(), "discard failed candidate")
			_eq(controller.get_climate(), climate, "discard keeps the same weather")
			_check(controller.seal(controller.get_seal_token()), "discarded plan seals again")
		else:
			_check(controller.retry_save(), "retry saves the frozen candidate")
		_eq(_canon(controller.get_last_outcome()["record"]), _canon(record), "recovery commits the exact forecast")
		_eq(controller.get_objective().met, 1, "December counts exactly once")
		_eq(_opened("winter", root).get_objective().met, 1, "recovery cold reopen")


func _test_uncertain_promotion_and_crash() -> void:
	for crash: bool in [false, true]:
		var root := _fresh("promotion_%s" % crash)
		var io := FaultIOScript.new()
		var controller := _winter_until(root, 2, io)
		var record: Dictionary = controller.get_forecast().get_record()
		if crash:
			io.die_after_rename = true
		else:
			io.rename_then_fail = true
		_check(not controller.seal(controller.get_seal_token()), "uncertain February save not exposed")
		_check(not controller.is_terminal() and controller.get_objective().met == 2, "no early win")
		if not crash:
			_eq(controller.get_phase(), ControllerScript.Phase.RECONCILE_REQUIRED, "reconcile required")
			_check(not controller.retry_save(), "no blind retry")
			io.rename_then_fail = false
			io.fail_reads = false
			_check(controller.reconcile(), "reconcile finds the promoted month")
			_check(not controller.reconcile(), "the winning month cannot apply twice")
		else:
			controller = _opened("winter", root)
		_eq(_canon(controller.get_last_outcome()["record"]), _canon(record), "promotion recovery exact outcome")
		_eq(controller.get_objective(), {"met": 3, "status": "complete"}, "win recorded once")


func _test_restart_failure_and_stale_tokens() -> void:
	var root := _fresh("restart")
	var io := FaultIOScript.new()
	var controller := _winter_until(root, 1, io)
	var token: int = controller.get_seal_token()
	var baseline := controller.get_baseline()
	var files := _snapshot(controller.get_directory())
	_check(not controller.restart_confirmed(token - 1), "stale restart rejected")
	io.fail_write = true
	_check(not controller.restart_confirmed(token), "restart write failure rejected")
	_check(controller.get_baseline().equals(baseline), "failed restart keeps the attempt")
	_eq(_snapshot(controller.get_directory()), files, "failed restart keeps the saves")
	io.fail_write = false
	if controller.get_phase() == ControllerScript.Phase.SAVE_FAILED:
		_check(controller.discard_failed_save(), "discard failed restart")
	_check(controller.restart_confirmed(controller.get_seal_token()), "confirmed restart succeeds")
	_eq(Climate.date_label(controller.get_climate()), "October 1250", "restart opening date")
	_check(controller.get_seal_token() > token, "restart advances the slot token")
	_check(not controller.seal(token) and not controller.restart_confirmed(token), "old callbacks cannot touch the new attempt")
	var reopened := _opened("winter", root)
	_check(reopened.get_baseline().equals(controller.get_baseline()), "restart survives cold reopen")
	_eq(reopened.get_seal_token(), controller.get_seal_token(), "restart token survives cold reopen")


func _test_codec_and_foreign_files() -> void:
	var root := _fresh("codec")
	var normal := _opened("normal", root)
	var opening := _latest(normal.get_directory())
	_seal_exact(normal, "codec month")
	var sealed := _latest(normal.get_directory())
	var codec := CodecScript.new("normal")
	_check(codec.decode(opening).is_valid() and codec.decode(sealed).is_valid(), "own files decode")
	var payload: Dictionary = JSON.parse_string(sealed)
	_eq(payload.envelope_version, "6", "P6 format version")
	_eq(payload.climate.severity, "normal", "revealed April weather persisted")
	_eq(payload.outcome_climate.month, "3", "resolved March climate persisted")
	_eq(payload.calendar.seed, "1250", "precommitted seed persisted")
	_check(not CodecScript.new("winter").decode(sealed).is_valid(), "cross-slot codec rejects the file")
	for mutation: String in ["severity", "food_pct", "outcome_climate", "seed", "fixed", "origin", "objective", "previous", "need", "month", "missing"]:
		var changed := payload.duplicate(true)
		match mutation:
			"severity": changed.climate.severity = "severe"
			"food_pct": changed.climate.food_pct = "50"
			"outcome_climate": changed.outcome_climate.severity = "mild"
			"seed": changed.calendar.seed = "7"
			"fixed": changed.calendar.fixed[0].months[0] = "mild"
			"origin": changed.calendar.origin = "15003"
			"objective": changed.objective.met = "1"
			"previous": changed.previous.status = "complete"
			"need": changed.outcome.record.needs.heating.required = "8"
			"month": changed.month = "3"
			"missing": changed.erase("outcome_climate")
		_check(not codec.decode(EnvelopeScript.seal_payload(changed)).is_valid(), "resealed tampered file rejected: " + mutation)
	# A consistent relabel of the sealed month's weather is still not what the calendar says.
	var relabelled := payload.duplicate(true)
	relabelled.outcome_climate.severity = "mild"
	relabelled.outcome_climate.food_pct = "120"
	relabelled.outcome_climate.heating_pct = "50"
	_check(not codec.decode(EnvelopeScript.seal_payload(relabelled)).is_valid(), "consistently relabelled weather rejected")
	var p5_root := _fresh("p5_files")
	var p5 := P5ControllerScript.new("normal", p5_root)
	_check(p5.open(), "disposable P5 slot")
	var p5_text := _latest(p5.get_directory())
	_check(not codec.decode(p5_text).is_valid() and codec.decode(p5_text).is_unsupported(), "P5 file is unsupported in P6")
	var refused := ControllerScript.new("normal", _fresh("p5_in_p6"))
	_write(refused.get_directory() + "/gen_00000000000000000000.tgsave", p5_text)
	var before := _snapshot(refused.get_directory())
	_check(not refused.open(), "P5 file in a P6 slot fails closed")
	_eq(_snapshot(refused.get_directory()), before, "P5 file left byte-identical")
	var reverse := P5ControllerScript.new("normal", _fresh("p6_in_p5"))
	_write(reverse.get_directory() + "/gen_00000000000000000000.tgsave", opening)
	before = _snapshot(reverse.get_directory())
	_check(not reverse.open(), "P6 file in a P5 slot fails closed")
	_eq(_snapshot(reverse.get_directory()), before, "P6 file left byte-identical in P5 slot")
	_check(P5CodecScript.new("normal").decode(opening).is_unsupported(), "P5 codec classifies P6 as unsupported")
	var p4_dir := _fresh("p6_in_p4") + "/run"
	_write(p4_dir + "/gen_00000000000000000000.tgsave", opening)
	before = _snapshot(p4_dir)
	_check(not P4ControllerScript.new(p4_dir).open(), "P6 file in a P4 directory fails closed")
	_eq(_snapshot(p4_dir), before, "P6 file left byte-identical in P4 directory")


func _test_refused_directories() -> void:
	for directory in ["user://towngame/p5", "user://towngame/p4_active_run", "user://towngame/active_run"]:
		var controller := ControllerScript.new("normal", directory)
		_check(not controller.open(), "P6 refuses %s" % directory)
		_eq(controller.get_phase(), ControllerScript.Phase.FAILED_CLOSED, "refusal fails closed before storage access: " + directory)
	var unknown := ControllerScript.new("heating", TEST_ROOT + "/unknown")
	_check(not unknown.open(), "unknown P6 scenario refused")


func _test_long_replay() -> void:
	var dirs := []
	var finals := []
	for run in 2:
		var root := _fresh("replay_%d" % run)
		var controller := _opened("normal", root)
		var outlook_ok := true
		for i in SeasonReplay.MONTHS:
			var climate := controller.get_climate()
			_eq(climate, Climate.view(controller.get_calendar(), controller.get_baseline().month), "persisted weather equals the calendar %d" % i)
			outlook_ok = outlook_ok and (Climate.BANDS[climate.outlook] as Array).has(climate.severity)
			var town := controller.get_baseline()
			var choices := P4Diagnostic.choices_for_month(town.month, town)
			_check(controller.apply_edits(choices), "replay choices month %d" % i)
			if not _seal_exact(controller, "replay %d month %d" % [run, i]):
				return
			if i % 30 == 29:
				controller = _opened("normal", root)
		_check(outlook_ok, "every persisted month inside its outlook band")
		dirs.append(root + "/normal")
		finals.append(controller.get_baseline().to_json_text())
	_eq(_snapshot(dirs[0]), _snapshot(dirs[1]), "120 persisted months byte-identical across runs")
	_eq(_snapshot(dirs[0]).size(), SeasonReplay.MONTHS + 1, "one generation per sealed month")
	_eq(finals[0], SeasonReplay.replay().final_town, "persisted replay equals the in-memory diagnostic")
	print("P6 normal replay SHA-256 ", _latest(dirs[0]).sha256_text())
