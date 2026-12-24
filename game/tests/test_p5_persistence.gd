extends SceneTree
## Disposable P5 controller/persistence regressions. Run headless from game/.
## Every accessed save directory belongs to user://p5_tests/.

const ControllerScript := preload("res://app/p5_month_controller.gd")
const P4ControllerScript := preload("res://app/p4_month_controller.gd")
const CodecScript := preload("res://persistence/p5_generation_codec.gd")
const EnvelopeScript := preload("res://persistence/generation_envelope.gd")
const FaultIOScript := preload("res://tests/fault_storage_io.gd")
const TEST_ROOT := "user://p5_tests"
const FARM := "project_000001"
const QUARRY := "project_000002"
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_test_slots_and_cold_reopen()
	_test_heating_streak_and_terminal()
	_test_construction_and_terminal()
	_test_cancellation_and_hardship()
	_test_failed_write_retry_discard()
	_test_uncertain_promotion_and_crash()
	_test_restart_failure_and_stale_tokens()
	_test_codec_and_foreign_files()
	_test_replay_and_strict_transition()
	_test_late_farm_and_winning_retry()
	_remove_tree(TEST_ROOT)
	print("test_p5_persistence: %d checks, %d failures" % [_checks, _failures])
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
	var token: int = controller.get_seal_token()
	var ok: bool = controller.seal(token)
	_check(ok, label + ": seal succeeds")
	if ok:
		_eq(_canon(controller.get_last_outcome()["record"]), _canon(record), label + ": forecast equals sealed record")
		_eq(_canon(controller.get_baseline().stocks), _canon(stocks), label + ": forecast equals saved stocks")
		_check(not controller.seal(token), label + ": duplicate token rejected")
	return ok


func _assert_locked(controller: ControllerScript, label: String) -> void:
	var baseline: String = _canon(controller.get_baseline().to_dict())
	var objective: String = _canon(controller.get_objective())
	var files := _snapshot(controller.get_directory())
	_check(controller.is_terminal() and not controller.can_seal(), label + ": terminal")
	_check(not controller.set_assignment("wood", 0), label + ": workforce edit rejected")
	_check(not controller.apply_edits({"assign_food": 0}), label + ": generic edit rejected")
	_check(not controller.commission_project("farm"), label + ": commission rejected")
	_check(not controller.cancel_project(FARM), label + ": cancellation rejected")
	_check(not controller.reset_all() and not controller.undo(), label + ": reset and undo rejected")
	_check(not controller.seal(controller.get_seal_token()), label + ": seal rejected")
	_eq(_canon(controller.get_baseline().to_dict()), baseline, label + ": baseline unchanged")
	_eq(_canon(controller.get_objective()), objective, label + ": objective unchanged")
	_eq(_snapshot(controller.get_directory()), files, label + ": files unchanged")


func _test_slots_and_cold_reopen() -> void:
	var root := _fresh("slots")
	# A genuine P4 generation lives under a disposable legacy directory only.
	var legacy := P4ControllerScript.new(root + "/legacy_p4")
	_check(legacy.open(), "disposable P4 opens")
	_check(legacy.seal(legacy.get_seal_token()), "disposable P4 seals")
	var legacy_files := _snapshot(legacy.get_directory())
	var saved: Dictionary = {}
	for scenario: String in ["normal", "heating", "construction"]:
		var controller := _opened(scenario, root)
		_eq(controller.get_directory(), root + "/" + scenario, scenario + ": separate slot")
		_eq(controller.get_objective()["status"], "active", scenario + ": initially active")
		_eq(controller.get_objective()["streak"], 0, scenario + ": initial streak")
		var baseline := controller.get_baseline()
		if scenario == "normal":
			_eq(baseline.month, 1, "normal initial month")
			_check(baseline.projects.is_empty(), "normal starts without projects")
		elif scenario == "heating":
			_eq(baseline.month, 2, "heating initial month")
			_eq([baseline.stocks["wood"], baseline.assignments["wood"]], [0, 0], "heating starts without wood")
			_eq([baseline.projects[0]["id"], baseline.projects[0]["progress"], baseline.projects[0]["workers"]], [FARM, 0, 4], "heating fixed Farm")
		else:
			_eq(baseline.month, 3, "construction initial month")
			_eq([baseline.projects[0]["id"], baseline.projects[1]["id"]], [FARM, QUARRY], "construction fixed identities")
			_eq([baseline.projects[0]["workers"], baseline.projects[1]["workers"]], [4, 5], "construction project workers")
			_eq(_canon(baseline.assignments), _canon({"food": 8, "wood": 2, "stone": 5}), "construction job workers")
		var reopened := _opened(scenario, root)
		_check(reopened.get_baseline().equals(baseline), scenario + ": cold reopen preserves fixture")
		_eq(reopened.get_objective(), controller.get_objective(), scenario + ": cold reopen preserves objective")
		saved[scenario] = _snapshot(controller.get_directory())
	var normal := _opened("normal", root)
	_seal_exact(normal, "normal month")
	_eq(normal.get_objective()["streak"], 0, "normal has no objective streak")
	_eq(normal.get_objective()["status"], "active", "normal remains active")
	_check(not normal.is_terminal(), "normal remains playable")
	for scenario: String in ["heating", "construction"]:
		_eq(_snapshot(root + "/" + scenario), saved[scenario], "normal leaves " + scenario + " byte-identical")
	_eq(_snapshot(legacy.get_directory()), legacy_files, "all P5 slots leave legacy P4 byte-identical")


func _test_heating_streak_and_terminal() -> void:
	var root := _fresh("heating_win")
	var controller := _opened("heating", root)
	_check(controller.set_assignment("wood", 8), "heating safe wood assignment")
	for step: int in range(1, 4):
		if not _seal_exact(controller, "heating month %d" % step):
			return
		_eq(controller.get_objective()["streak"], step, "heating streak counts committed safe month")
		controller = _opened("heating", root)
		_eq(controller.get_objective()["streak"], step, "heating streak persists through reopen")
	_eq(controller.get_objective()["status"], "complete", "three safe heating months win")
	_assert_locked(controller, "heating complete")
	var objective := controller.get_objective()
	objective["streak"] = 999
	_eq(controller.get_objective()["streak"], 3, "objective query returns a copy")
	var old_token: int = controller.get_seal_token()
	_check(controller.restart_confirmed(old_token), "completed challenge can restart")
	_check(not controller.is_terminal(), "completed restart unlocks planning")
	_eq(controller.get_objective()["streak"], 0, "completed restart resets streak")
	_check(not controller.seal(old_token), "completed restart rejects old callback")
	_eq(_opened("heating", root).get_objective(), controller.get_objective(), "completed restart persists")


func _test_construction_and_terminal() -> void:
	var root := _fresh("construction_win")
	var controller := _opened("construction", root)
	_seal_exact(controller, "construction default stall")
	_eq([controller.get_baseline().projects[0]["progress"], controller.get_baseline().projects[1]["progress"]], [0, 0], "default protection leaves both projects stalled")
	_eq(controller.get_objective()["status"], "active", "default stall keeps challenge active")
	_check(controller.set_assignment("stone", 0), "construction frees stone workers")
	_check(controller.set_assignment("wood", 7), "construction funds both targets")
	for step: int in range(2):
		if not _seal_exact(controller, "construction month %d" % step):
			return
		controller = _opened("construction", root)
	_eq(controller.get_objective()["status"], "complete", "original Farm and Quarry complete objective")
	_eq(controller.get_objective()["targets"][FARM], "completed", "original Farm tracked completed")
	_eq(controller.get_objective()["targets"][QUARRY], "completed", "original Quarry tracked completed")
	_assert_locked(controller, "construction complete")


func _test_cancellation_and_hardship() -> void:
	var root := _fresh("cancel")
	var controller := _opened("construction", root)
	_check(controller.cancel_project(FARM), "plan cancellation of original Farm")
	_check(controller.set_assignment("stone", 0) and controller.set_assignment("wood", 7), "cancel path protects households")
	_seal_exact(controller, "cancel original target")
	_eq(controller.get_objective()["status"], "cancelled", "cancelled original makes objective impossible")
	_eq(controller.get_objective()["targets"][FARM], "cancelled", "cancelled identity persists")
	_check(not controller.commission_project("farm"), "replacement cannot bypass cancelled identity")
	_assert_locked(_opened("construction", root), "cancelled after reopen")
	root = _fresh("construction_hardship")
	controller = _opened("construction", root)
	_check(controller.set_assignment("wood", 0), "construction deliberately leaves heating unmet")
	_seal_exact(controller, "construction hardship")
	_eq(controller.get_objective()["status"], "hardship", "construction hardship makes challenge impossible")
	_assert_locked(_opened("construction", root), "hardship after reopen")
	root = _fresh("heating_reset")
	controller = _opened("heating", root)
	_check(controller.set_assignment("wood", 8), "heating reset starts safe")
	_seal_exact(controller, "heating reset first safe")
	_check(controller.set_assignment("wood", 0), "heating reset stops production")
	# Residual wood may cover an initial month; continue until hardship occurs.
	for step: int in range(8):
		if controller.get_objective()["streak"] == 0:
			break
		_seal_exact(controller, "heating reset depletion %d" % step)
	_eq(controller.get_objective()["streak"], 0, "heating hardship resets safe streak")
	_check(not controller.is_terminal(), "heating hardship is recoverable")
	_check(controller.set_assignment("wood", 8), "heating can recover after hardship")
	_seal_exact(controller, "heating recovery")
	_eq(controller.get_objective()["streak"], 1, "heating recovery begins fresh streak")


func _test_failed_write_retry_discard() -> void:
	for discard: bool in [false, true]:
		var root := _fresh("failed_write_%s" % discard)
		var io := FaultIOScript.new()
		var controller := _opened("heating", root, io)
		_check(controller.set_assignment("wood", 8), "failed write safe plan")
		var baseline := controller.get_baseline()
		var objective := controller.get_objective()
		var files := _snapshot(controller.get_directory())
		var record: Dictionary = controller.get_forecast().get_record()
		io.fail_write = true
		_check(not controller.seal(controller.get_seal_token()), "actual write fault rejected")
		_eq(controller.get_phase(), ControllerScript.Phase.SAVE_FAILED, "write fault phase")
		_check(controller.get_baseline().equals(baseline), "failed write leaves town committed baseline")
		_eq(controller.get_objective(), objective, "failed write leaves objective baseline")
		_eq(_snapshot(controller.get_directory()), files, "failed write leaves final files")
		_check(not controller.set_assignment("wood", 0), "failed write locks plan")
		io.fail_write = false
		if discard:
			_check(controller.discard_failed_save(), "discard failed candidate")
			_eq(controller.get_objective(), objective, "discard preserves objective baseline")
			_check(controller.seal(controller.get_seal_token()), "discarded plan seals again")
		else:
			_check(controller.retry_save(), "retry saves frozen candidate")
		_eq(_canon(controller.get_last_outcome()["record"]), _canon(record), "recovery commits exact original forecast")
		_eq(controller.get_objective()["streak"], 1, "recovery increments objective exactly once")
		var reopened := _opened("heating", root)
		_check(reopened.get_baseline().equals(controller.get_baseline()), "recovery cold reopen town")
		_eq(reopened.get_objective(), controller.get_objective(), "recovery cold reopen objective")


func _test_uncertain_promotion_and_crash() -> void:
	for crash: bool in [false, true]:
		var root := _fresh("promotion_%s" % crash)
		var io := FaultIOScript.new()
		var controller := _opened("heating", root, io)
		_check(controller.set_assignment("wood", 8), "promotion safe plan")
		var baseline := controller.get_baseline()
		var objective := controller.get_objective()
		var record: Dictionary = controller.get_forecast().get_record()
		if crash:
			io.die_after_rename = true
		else:
			io.rename_then_fail = true
		_check(not controller.seal(controller.get_seal_token()), "uncertain save not exposed")
		_check(controller.get_baseline().equals(baseline), "uncertain promotion keeps old town")
		_eq(controller.get_objective(), objective, "uncertain promotion keeps old objective")
		if not crash:
			_eq(controller.get_phase(), ControllerScript.Phase.RECONCILE_REQUIRED, "uncertain promotion requires reconcile")
			_check(not controller.retry_save(), "uncertain promotion blocks blind retry")
			io.rename_then_fail = false
			io.fail_reads = false
			_check(controller.reconcile(), "reconcile finds promoted candidate")
		else:
			controller = _opened("heating", root)
		_eq(_canon(controller.get_last_outcome()["record"]), _canon(record), "promotion recovery exact outcome")
		_eq(controller.get_objective()["streak"], 1, "promotion recovery objective exactly once")
		_eq(_opened("heating", root).get_objective(), controller.get_objective(), "promotion recovery cold reopen")


func _test_restart_failure_and_stale_tokens() -> void:
	var root := _fresh("restart")
	var io := FaultIOScript.new()
	var controller := _opened("heating", root, io)
	_check(controller.set_assignment("wood", 8), "restart setup safe plan")
	_seal_exact(controller, "restart setup month")
	var token: int = controller.get_seal_token()
	var baseline := controller.get_baseline()
	var objective := controller.get_objective()
	var files := _snapshot(controller.get_directory())
	_check(not controller.restart_confirmed(token - 1), "stale restart rejected")
	_eq(_snapshot(controller.get_directory()), files, "stale restart writes nothing")
	io.fail_write = true
	_check(not controller.restart_confirmed(token), "restart write failure rejected")
	_check(controller.get_baseline().equals(baseline), "failed restart retains previous town")
	_eq(controller.get_objective(), objective, "failed restart retains previous objective")
	_eq(_snapshot(controller.get_directory()), files, "failed restart retains previous saves")
	io.fail_write = false
	# Definite failure may require discard before a fresh confirmed restart.
	if controller.get_phase() == ControllerScript.Phase.SAVE_FAILED:
		_check(controller.discard_failed_save(), "discard failed restart")
	_check(controller.restart_confirmed(controller.get_seal_token()), "confirmed restart succeeds")
	_eq(controller.get_baseline().month, 2, "restart returns to scenario fixture month")
	_eq(controller.get_objective()["streak"], 0, "restart resets objective streak")
	_eq(controller.get_objective()["status"], "active", "restart reopens challenge")
	_check(controller.get_seal_token() != token, "restart advances slot token")
	_check(not controller.seal(token) and not controller.restart_confirmed(token), "pre-restart callbacks cannot mutate fresh attempt")
	var reopened := _opened("heating", root)
	_check(reopened.get_baseline().equals(controller.get_baseline()), "restart survives cold reopen")
	_eq(reopened.get_objective(), controller.get_objective(), "restart objective survives cold reopen")
	_eq(reopened.get_seal_token(), controller.get_seal_token(), "restart slot token survives cold reopen")


func _test_codec_and_foreign_files() -> void:
	var root := _fresh("codec")
	var heating := _opened("heating", root)
	var original := _latest(heating.get_directory())
	var codec := CodecScript.new("heating")
	_check(codec.decode(original).is_valid(), "P5 generation decodes in own scenario")
	var payload: Dictionary = JSON.parse_string(original)
	_eq(payload["envelope_version"], "5", "P5 format version")
	_eq(payload["objective"]["streak"], "0", "objective integer uses decimal wire string")
	_check(not CodecScript.new("construction").decode(original).is_valid(), "cross-slot codec rejects heating file")
	for mutation: String in ["numeric_streak", "negative_streak", "unknown_status", "extra_objective", "missing_objective", "terminal_streak", "unknown_target", "missing_target"]:
		var changed := payload.duplicate(true)
		match mutation:
			"numeric_streak": changed["objective"]["streak"] = 0
			"negative_streak": changed["objective"]["streak"] = "-1"
			"unknown_status": changed["objective"]["status"] = "victorious"
			"extra_objective": changed["objective"]["surprise"] = "x"
			"missing_objective": changed.erase("objective")
			"terminal_streak": changed["objective"]["status"] = "complete"
			"unknown_target": changed["objective"]["targets"][FARM] = "vanished"
			"missing_target": changed["objective"]["targets"].erase(FARM)
		_check(not codec.decode(EnvelopeScript.seal_payload(changed)).is_valid(), "resealed malformed objective rejected: " + mutation)
	var foreign_root := _fresh("cross_slot")
	var foreign := ControllerScript.new("construction", foreign_root)
	_write(foreign.get_directory() + "/gen_00000000000000000000.tgsave", original)
	var before := _snapshot(foreign.get_directory())
	_check(not foreign.open(), "cross-slot generation fails closed")
	_eq(_snapshot(foreign.get_directory()), before, "cross-slot generation never overwritten")
	var legacy := P4ControllerScript.new(root + "/legacy")
	_check(legacy.open(), "codec legacy fixture opens")
	var legacy_text := _latest(legacy.get_directory())
	_check(not codec.decode(legacy_text).is_valid(), "P4 file is not a P5 generation")
	var legacy_root := _fresh("legacy_in_slot")
	var refused := ControllerScript.new("heating", legacy_root)
	_write(refused.get_directory() + "/gen_00000000000000000000.tgsave", legacy_text)
	before = _snapshot(refused.get_directory())
	_check(not refused.open(), "P4 file in P5 slot fails closed")
	_eq(_snapshot(refused.get_directory()), before, "P4 file in P5 slot remains byte-identical")


func _test_replay_and_strict_transition() -> void:
	for key in ["normal", "heating", "construction"]:
		var first := _opened(key, _fresh("first_" + key))
		var second := _opened(key, _fresh("second_" + key))
		for run in [first, second]:
			_seal_exact(run, key + " unchanged opening")
			if key == "construction":
				_check(run.set_assignment("stone", 0) and run.set_assignment("wood", 7), "construction recovery")
			elif key == "heating":
				_check(run.set_assignment("wood", 8), "heating recovery")
			else:
				_check(run.commission_project("farm", 4), "normal project")
			for i in (2 if key == "construction" else 3):
				_seal_exact(run, key + " recovery")
		_eq(_snapshot(first.get_directory()), _snapshot(second.get_directory()), key + " every replay byte matches")
		var text := _latest(first.get_directory())
		var codec := CodecScript.new(key)
		var payload: Dictionary = JSON.parse_string(text)
		for mutation in ["status", "streak", "previous", "outcome", "generation", "run_id", "extra", "wrong_type"]:
			var changed := payload.duplicate(true)
			match mutation:
				"status": changed.objective.status = "active" if key != "normal" else "complete"
				"streak": changed.objective.streak = "9"
				"previous": changed.previous.status = "complete"
				"outcome": changed.outcome.record.needs.food.unmet = "3"
				"generation": changed.generation = "0"
				"run_id": changed.state.run_id = "other"
				"extra": changed["extra"] = "unexpected"
				"wrong_type": changed.month = []
			_check(not codec.decode(EnvelopeScript.seal_payload(changed)).is_valid(), key + " rejects " + mutation)
		if key != "normal":
			_check(first.is_terminal() and first.get_forecast() == null, "terminal has no future month")
		print("P5 ", key, " replay SHA-256 ", text.sha256_text())


func _test_late_farm_and_winning_retry() -> void:
	var root := _fresh("late_farm")
	var io := FaultIOScript.new()
	var controller := _opened("heating", root, io)
	_check(controller.pause_project(FARM) and controller.set_assignment("wood", 8), "pause target and fund heat")
	for i in 3:
		_seal_exact(controller, "supplied but paused")
	_check(controller.can_seal() and controller.get_objective().streak == 3, "streak alone cannot win")
	_check(controller.set_project_workers(FARM, 4), "resume original")
	_seal_exact(controller, "resume target")
	var previous := controller.get_last_outcome()
	io.rename_then_fail = true
	_check(not controller.seal(controller.get_seal_token()), "winning promotion not confirmed")
	_check(not controller.is_terminal() and controller.get_last_outcome() == previous, "no early win or report")
	io.rename_then_fail = false
	io.fail_reads = false
	_check(controller.reconcile() and controller.is_terminal(), "confirmed winning result ends attempt")
	_check(not controller.reconcile(), "winning result cannot be applied twice")
	_assert_locked(_opened("heating", root), "late Farm after reopen")
