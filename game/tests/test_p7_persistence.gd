extends SceneTree
## Disposable P7 controller/persistence regressions. Run headless from game/.
## Every accessed save directory belongs to user://p7_tests/.

const ControllerScript := preload("res://app/p7_month_controller.gd")
const P6ControllerScript := preload("res://app/p6_month_controller.gd")
const P5ControllerScript := preload("res://app/p5_month_controller.gd")
const P4ControllerScript := preload("res://app/p4_month_controller.gd")
const CodecScript := preload("res://persistence/p7_generation_codec.gd")
const P6CodecScript := preload("res://persistence/p6_generation_codec.gd")
const P5CodecScript := preload("res://persistence/p5_generation_codec.gd")
const EnvelopeScript := preload("res://persistence/generation_envelope.gd")
const FaultIOScript := preload("res://tests/fault_storage_io.gd")
const Climate := preload("res://domain/p6_climate.gd")
const Politics := preload("res://domain/p7_politics.gd")
const P4Diagnostic := preload("res://app/p4_replay_diagnostic.gd")
const Replay := preload("res://app/p7_replay_diagnostic.gd")
const TEST_ROOT := "user://p7_tests"
const PATH := {"food": 10, "stone": 0, "wood": 6}
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_test_slots_and_cold_reopen()
	_test_forecast_draws_nothing()
	_test_crisis_success_and_terminal()
	_test_crisis_overthrow_and_restart()
	_test_failed_write_retry_discard()
	_test_uncertain_promotion_and_crash()
	_test_restart_failure_and_stale_tokens()
	_test_codec_and_tampering()
	_test_foreign_files()
	_test_refused_directories()
	_test_long_replay()
	_remove_tree(TEST_ROOT)
	print("test_p7_persistence: %d checks, %d failures" % [_checks, _failures])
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


## Seals the open month; the committed political month must equal the
## projection shown before Seal, apart from its roll, and draw one roll.
func _seal_exact(controller: ControllerScript, label: String) -> bool:
	var forecast := controller.get_forecast()
	_check(forecast != null and forecast.is_ok(), label + ": forecast valid")
	if forecast == null or not forecast.is_ok():
		return false
	var record: Dictionary = forecast.get_record()
	var projected := controller.get_political_forecast()
	var draws := controller.get_political_draws()
	var token: int = controller.get_seal_token()
	var ok: bool = controller.seal(token)
	_check(ok, label + ": seal succeeds %s" % [controller.get_errors()])
	if ok:
		_eq(_canon(controller.get_last_outcome()["record"]), _canon(record), label + ": forecast equals sealed record")
		var resolved := controller.get_last_politics()
		var compared := resolved.duplicate()
		compared.roll = 0
		compared.overthrown = false
		_eq(_canon(compared), _canon(projected), label + ": political projection equals the sealed month")
		_eq(controller.get_political(), Politics.values_after(resolved), label + ": committed values are the sealed result")
		_eq(resolved.overthrown, resolved.roll < resolved.risk_bp, label + ": overthrow iff roll below the risk")
		_check(controller.get_political_draws() > draws, label + ": the Seal drew its roll")
		_check(not controller.seal(token), label + ": duplicate token rejected")
	return ok


func _assert_locked(controller: ControllerScript, label: String) -> void:
	var baseline: String = _canon(controller.get_baseline().to_dict())
	var objective: String = _canon(controller.get_objective())
	var political := controller.get_political()
	var draws := controller.get_political_draws()
	var files := _snapshot(controller.get_directory())
	_check(controller.is_terminal() and not controller.can_seal(), label + ": terminal")
	_check(controller.get_forecast() == null and controller.get_political_forecast().is_empty(), label + ": no future month")
	_check(not controller.set_assignment("wood", 0), label + ": workforce edit rejected")
	_check(not controller.seal(controller.get_seal_token()), label + ": seal rejected")
	_eq(_canon(controller.get_baseline().to_dict()), baseline, label + ": baseline unchanged")
	_eq(_canon(controller.get_objective()), objective, label + ": objective unchanged")
	_eq(controller.get_political(), political, label + ": political values unchanged")
	_eq(controller.get_political_draws(), draws, label + ": no further roll")
	_eq(_snapshot(controller.get_directory()), files, label + ": files unchanged")


func _crisis_until(root: String, sealed: int, io: StorageIO = null) -> ControllerScript:
	var controller := _opened("crisis", root, io)
	_check(controller.set_assignments(PATH), "crisis path assignment")
	for i in sealed:
		_seal_exact(controller, "crisis setup %d" % i)
	return controller


func _test_slots_and_cold_reopen() -> void:
	var root := _fresh("slots")
	var legacy4 := P4ControllerScript.new(root + "/legacy_p4")
	_check(legacy4.open() and legacy4.seal(legacy4.get_seal_token()), "disposable P4 run")
	var legacy5 := P5ControllerScript.new("heating", root + "/legacy_p5")
	_check(legacy5.open() and legacy5.seal(legacy5.get_seal_token()), "disposable P5 slot")
	var legacy6 := P6ControllerScript.new("winter", root + "/legacy_p6")
	_check(legacy6.open() and legacy6.seal(legacy6.get_seal_token()), "disposable P6 slot")
	var before := {}
	for controller in [legacy4, legacy5, legacy6]:
		before[controller.get_directory()] = _snapshot(controller.get_directory())
	var saved := {}
	for scenario: String in ["normal", "crisis"]:
		var controller := _opened(scenario, root + "/p7")
		_eq(controller.get_directory(), root + "/p7/" + scenario, scenario + ": separate slot")
		_eq(controller.get_objective(), {"met": 0, "status": "active"}, scenario + ": objective")
		_eq(Climate.date_label(controller.get_climate()), "March 1250", scenario + ": March 1250")
		_eq(controller.get_political_draws(), 0, scenario + ": fresh political stream")
		_check(controller.get_last_outcome().is_empty() and controller.get_last_politics().is_empty(), scenario + ": no invented report")
		var reopened := _opened(scenario, root + "/p7")
		_check(reopened.get_baseline().equals(controller.get_baseline()), scenario + ": cold reopen preserves town")
		_eq(reopened.get_political(), controller.get_political(), scenario + ": cold reopen preserves politics")
		saved[scenario] = _snapshot(controller.get_directory())
	_eq(_opened("normal", root + "/p7").get_political(), {"legitimacy": 60, "unrest": 10}, "Normal U10 L60")
	_eq(_opened("crisis", root + "/p7").get_political(), {"legitimacy": 25, "unrest": 92}, "crisis U92 L25")
	var normal := _opened("normal", root + "/p7")
	_seal_exact(normal, "normal March")
	_eq(normal.get_political(), {"legitimacy": 61, "unrest": 4}, "supplied Normal month eases Unrest and builds Legitimacy")
	_eq(normal.get_last_politics().risk_bp, 0, "Normal March is safe")
	_eq(_snapshot(root + "/p7/crisis"), saved.crisis, "Normal leaves the challenge byte-identical")
	var crisis := _opened("crisis", root + "/p7")
	_check(crisis.set_assignments(PATH), "crisis reassignment")
	_seal_exact(crisis, "crisis March")
	_eq(_opened("normal", root + "/p7").get_baseline().month, 2, "Normal progress independent of the challenge")
	for controller in [legacy4, legacy5, legacy6]:
		_eq(_snapshot(controller.get_directory()), before[controller.get_directory()], "P7 leaves %s byte-identical" % controller.get_directory())


func _test_forecast_draws_nothing() -> void:
	var root := _fresh("forecast")
	var controller := _opened("crisis", root)
	var first := controller.get_political_forecast()
	_eq([first.unrest_after, first.legitimacy_after, first.risk_bp], [100, 25, 4063], "unchanged plan projects U100 L25 at 40.63%")
	for value in [4, 6, 8, 10]:
		_check(controller.set_assignments({"food": value, "stone": 0, "wood": 16 - value}), "plan edit %d" % value)
		controller.get_political_forecast()
	_check(controller.set_assignments(PATH), "prepared plan")
	_eq([controller.get_political_forecast().unrest_after, controller.get_political_forecast().risk_bp], [86, 140], "prepared plan projects U86 at 1.40%")
	_eq(controller.get_political_draws(), 0, "forecast changes consume no roll")
	var files := _snapshot(controller.get_directory())
	var reopened := _opened("crisis", root)
	_eq(_canon(reopened.get_political_forecast()), _canon(first), "reload discards edits and projects from the same baseline")
	_eq(reopened.get_political_draws(), 0, "reopening draws nothing")
	_eq(_snapshot(controller.get_directory()), files, "forecasting writes nothing")


func _test_crisis_success_and_terminal() -> void:
	var root := _fresh("crisis_win")
	var controller := _opened("crisis", root)
	_check(controller.set_assignments(PATH), "documented March reassignment")
	var expected := [[86, 26, 140, 0, "active"], [80, 27, 47, 0, "active"], [74, 28, 0, 1, "active"],
		[68, 29, 0, 2, "active"], [62, 30, 0, 3, "complete"]]
	for i in 5:
		if not _seal_exact(controller, "crisis success %d" % i):
			return
		var month := controller.get_last_politics()
		_eq([month.unrest_after, month.legitimacy_after, month.risk_bp, controller.get_objective().met, controller.get_objective().status],
			expected[i], "politics and objective after month %d" % (i + 1))
		_check(month.fully_supplied and not month.overthrown, "prepared month %d supplied and survived" % (i + 1))
		controller = _opened("crisis", root)
		_eq(controller.get_last_politics(), month, "political record persists through reopen %d" % (i + 1))
		_eq(controller.get_political_draws(), i + 1, "one persisted roll per Seal %d" % (i + 1))
	_eq(Climate.date_label(controller.get_climate()), "August 1250", "challenge completes in August 1250")
	_assert_locked(controller, "crisis complete")
	var token := controller.get_seal_token()
	_check(controller.restart_confirmed(token), "complete challenge can restart")
	_check(not controller.is_terminal() and not controller.seal(token), "restart unlocks and rejects the old token")
	_eq([controller.get_political(), controller.get_political_draws()], [{"legitimacy": 25, "unrest": 92}, 0], "restart resets the values and the fixed stream")
	_eq(_opened("crisis", root).get_objective(), {"met": 0, "status": "active"}, "restart persists")


func _test_crisis_overthrow_and_restart() -> void:
	var root := _fresh("crisis_fail")
	var controller := _opened("crisis", root)
	_seal_exact(controller, "unchanged March")
	var month := controller.get_last_politics()
	_eq([month.unrest_after, month.risk_bp, month.roll, month.overthrown], [100, 4063, 1783, true], "unchanged March is overthrown")
	_eq(controller.get_objective(), {"met": 0, "status": "overthrown"}, "overthrow ends the attempt")
	_assert_locked(controller, "overthrown")
	var reopened := _opened("crisis", root)
	_assert_locked(reopened, "overthrown after reopen")
	_eq(reopened.get_last_politics(), month, "no reroll on reopening")
	_check(not reopened.get_last_outcome().is_empty(), "the real last month remains readable")
	_check(reopened.restart_confirmed(reopened.get_seal_token()), "overthrown attempt can restart")
	_check(reopened.set_assignments(PATH), "restart plans again")
	_check(_seal_exact(reopened, "restarted March"), "restarted attempt seals")
	_eq([reopened.get_last_politics().roll, reopened.get_last_politics().overthrown], [1783, false], "restart reuses the fixed stream; a prepared plan survives the same roll")
	# Normal is endless: at low Unrest every Seal draws its roll but cannot end it.
	root = _fresh("normal_endless")
	var normal := _opened("normal", root)
	for i in 3:
		_seal_exact(normal, "Normal month %d" % i)
	_check(normal.get_objective().status == "active" and normal.can_seal(), "Normal continues")
	_check(normal.get_political().unrest < Politics.SAFE_BELOW and normal.get_last_politics().risk_bp == 0, "no risk below 80")
	_eq(normal.get_political_draws(), 3, "a roll for every Normal Seal, even at zero risk")


func _test_failed_write_retry_discard() -> void:
	for discard: bool in [false, true]:
		var root := _fresh("failed_write_%s" % discard)
		var io := FaultIOScript.new()
		var controller := _crisis_until(root, 0, io)
		var baseline := controller.get_baseline()
		var political := controller.get_political()
		var projected := controller.get_political_forecast()
		var files := _snapshot(controller.get_directory())
		io.fail_write = true
		_check(not controller.seal(controller.get_seal_token()), "March write fault rejected")
		_eq(controller.get_phase(), ControllerScript.Phase.SAVE_FAILED, "write fault phase")
		_check(controller.get_baseline().equals(baseline), "failed write keeps the town")
		_eq(controller.get_political(), political, "failed write keeps the values")
		_eq(controller.get_political_draws(), 0, "failed write keeps the committed stream")
		_eq(_snapshot(controller.get_directory()), files, "failed write keeps the files")
		io.fail_write = false
		if discard:
			_check(controller.discard_failed_save(), "discard failed candidate")
			_eq(_canon(controller.get_political_forecast()), _canon(projected), "discard keeps the projection")
			_check(controller.seal(controller.get_seal_token()), "discarded plan seals again")
		else:
			_check(controller.retry_save(), "retry saves the frozen candidate")
		var month := controller.get_last_politics()
		_eq([month.unrest_after, month.risk_bp, month.roll, month.overthrown], [86, 140, 1783, false], "recovery commits the same roll, never a reroll")
		_eq(controller.get_political_draws(), 1, "exactly one roll committed")
		_eq(_opened("crisis", root).get_last_politics(), month, "recovery cold reopen")


func _test_uncertain_promotion_and_crash() -> void:
	for crash: bool in [false, true]:
		var root := _fresh("promotion_%s" % crash)
		var io := FaultIOScript.new()
		var controller := _crisis_until(root, 4, io)
		var record: Dictionary = controller.get_forecast().get_record()
		if crash:
			io.die_after_rename = true
		else:
			io.rename_then_fail = true
		_check(not controller.seal(controller.get_seal_token()), "uncertain July save not exposed")
		_check(not controller.is_terminal() and controller.get_objective().met == 2, "no early win")
		if not crash:
			_eq(controller.get_phase(), ControllerScript.Phase.RECONCILE_REQUIRED, "reconcile required")
			_check(not controller.retry_save(), "no blind retry")
			io.rename_then_fail = false
			io.fail_reads = false
			_check(controller.reconcile(), "reconcile finds the promoted month")
			_check(not controller.reconcile(), "the winning month cannot apply twice")
		else:
			controller = _opened("crisis", root)
		_eq(_canon(controller.get_last_outcome()["record"]), _canon(record), "promotion recovery exact outcome")
		_eq(controller.get_objective(), {"met": 3, "status": "complete"}, "win recorded once")
		_eq([controller.get_last_politics().roll, controller.get_political_draws()], [6955, 5], "the pending roll and stream survive reconciliation")


func _test_restart_failure_and_stale_tokens() -> void:
	var root := _fresh("restart")
	var io := FaultIOScript.new()
	var controller := _crisis_until(root, 2, io)
	var token: int = controller.get_seal_token()
	var baseline := controller.get_baseline()
	var political := controller.get_political()
	var files := _snapshot(controller.get_directory())
	_check(not controller.restart_confirmed(token - 1), "stale restart rejected")
	io.fail_write = true
	_check(not controller.restart_confirmed(token), "restart write failure rejected")
	_check(controller.get_baseline().equals(baseline), "failed restart keeps the attempt")
	_eq(controller.get_political(), political, "failed restart keeps the values")
	_eq(_snapshot(controller.get_directory()), files, "failed restart keeps the saves")
	io.fail_write = false
	if controller.get_phase() == ControllerScript.Phase.SAVE_FAILED:
		_check(controller.discard_failed_save(), "discard failed restart")
	_check(controller.restart_confirmed(controller.get_seal_token()), "confirmed restart succeeds")
	_eq(Climate.date_label(controller.get_climate()), "March 1250", "restart opening date")
	_check(controller.get_seal_token() > token, "restart advances the slot token")
	_check(not controller.seal(token) and not controller.restart_confirmed(token), "old callbacks cannot touch the new attempt")
	var reopened := _opened("crisis", root)
	_check(reopened.get_baseline().equals(controller.get_baseline()), "restart survives cold reopen")
	_eq([reopened.get_political(), reopened.get_political_draws()], [{"legitimacy": 25, "unrest": 92}, 0], "restart politics survive cold reopen")
	_eq(reopened.get_seal_token(), controller.get_seal_token(), "restart token survives cold reopen")


func _test_codec_and_tampering() -> void:
	var root := _fresh("codec")
	var crisis := _crisis_until(root, 2)
	var opening_root := _fresh("codec_opening")
	var opening := _latest(_opened("crisis", opening_root).get_directory())
	var sealed := _latest(crisis.get_directory())
	var codec := CodecScript.new("crisis")
	_check(codec.decode(opening).is_valid() and codec.decode(sealed).is_valid(), "own files decode")
	var payload: Dictionary = JSON.parse_string(sealed)
	_eq(payload.envelope_version, "7", "P7 format version")
	_eq(payload.run_kind, "p7_political", "P7 run kind")
	_eq(payload.political, {"legitimacy": "27", "unrest": "80"}, "political values persisted")
	_eq([payload.politics.roll, payload.politics.risk_bp, payload.politics.overthrown], ["3097", "47", false], "resolved roll, risk and result persisted")
	_eq(payload.rng.draws, "2", "stream after the Seal persisted")
	_eq(payload.rng_before.draws, "1", "stream before the Seal persisted")
	_check(not CodecScript.new("normal").decode(sealed).is_valid(), "cross-slot codec rejects the file")
	for mutation: String in ["unrest", "legitimacy", "roll", "risk", "overthrown", "unrest_before", "target", "diverted",
			"rng_state", "rng_draws", "rng_before_state", "rng_before_draws", "rng_before_null", "objective", "previous",
			"fixture", "seed", "need", "missing", "extra", "town_rng"]:
		var changed := payload.duplicate(true)
		match mutation:
			"unrest": changed.political.unrest = "79"
			"legitimacy": changed.political.legitimacy = "28"
			"roll": changed.politics.roll = "3098"
			"risk": changed.politics.risk_bp = "0"
			"overthrown": changed.politics.overthrown = true
			"unrest_before": changed.politics.unrest_before = "87"
			"target": changed.politics.target = "1"
			"diverted": changed.politics.diverted = "1"
			"rng_state": changed.rng.state = "12345"
			"rng_draws": changed.rng.draws = "3"
			"rng_before_state": changed.rng_before.state = "12345"
			"rng_before_draws": changed.rng_before.draws = "0"
			"rng_before_null": changed.rng_before = null
			"objective": changed.objective.met = "1"
			"previous": changed.previous.met = "2"
			"fixture": changed.state.fixture_inputs.residents_per_unit = "5"
			"seed": changed.calendar.seed = "7"
			"need": changed.outcome.record.needs.heating.required = "8"
			"missing": changed.erase("rng_before")
			"extra": changed["morale"] = "1"
			"town_rng": changed.state.rng.draws = "1"
		_check(not codec.decode(EnvelopeScript.seal_payload(changed)).is_valid(), "resealed tampered file rejected: " + mutation)
	# A consistent forgery of a luckier month is still not what the rules give.
	var forged := payload.duplicate(true)
	forged.politics.unrest_after = "74"
	forged.politics.risk_bp = "0"
	forged.political.unrest = "74"
	_check(not codec.decode(EnvelopeScript.seal_payload(forged)).is_valid(), "consistently forged politics rejected")
	# A replayed earlier stream (a reroll) is rejected even when internally consistent.
	var rerolled := payload.duplicate(true)
	rerolled.rng = rerolled.rng_before.duplicate()
	_check(not codec.decode(EnvelopeScript.seal_payload(rerolled)).is_valid(), "stream that did not advance rejected")
	var future := payload.duplicate(true)
	future.rng.version = "2"
	_check(codec.decode(EnvelopeScript.seal_payload(future)).is_unsupported(), "a future political generator is unsupported, not reinterpreted")
	var tampered_opening: Dictionary = JSON.parse_string(opening)
	tampered_opening.political.unrest = "10"
	_check(not codec.decode(EnvelopeScript.seal_payload(tampered_opening)).is_valid(), "opening values must be the fixture")
	var opening_rng: Dictionary = JSON.parse_string(opening)
	opening_rng.rng.state = "1"
	_check(not codec.decode(EnvelopeScript.seal_payload(opening_rng)).is_valid(), "opening stream must be the fixed seed")
	var checksum := sealed.replace("\"unrest\":\"80\"", "\"unrest\":\"70\"")
	_check(checksum != sealed and not codec.decode(checksum).is_valid(), "edited file without a new checksum rejected")


func _test_foreign_files() -> void:
	var root := _fresh("foreign")
	var p7 := _opened("normal", root + "/p7")
	var p7_text := _latest(p7.get_directory())
	var p6 := P6ControllerScript.new("normal", root + "/p6")
	_check(p6.open(), "disposable P6 slot")
	var p6_text := _latest(p6.get_directory())
	var codec := CodecScript.new("normal")
	_check(not codec.decode(p6_text).is_valid() and codec.decode(p6_text).is_unsupported(), "P6 file is unsupported in P7")
	_check(P6CodecScript.new("normal").decode(p7_text).is_unsupported(), "P6 codec classifies P7 as unsupported")
	_check(P5CodecScript.new("normal").decode(p7_text).is_unsupported(), "P5 codec classifies P7 as unsupported")
	var refused := ControllerScript.new("normal", _fresh("p6_in_p7"))
	_write(refused.get_directory() + "/gen_00000000000000000000.tgsave", p6_text)
	var before := _snapshot(refused.get_directory())
	_check(not refused.open(), "P6 file in a P7 slot fails closed")
	_eq(_snapshot(refused.get_directory()), before, "P6 file left byte-identical")
	var p5 := P5ControllerScript.new("normal", root + "/p5")
	_check(p5.open(), "disposable P5 slot")
	var p5_in_p7 := ControllerScript.new("normal", _fresh("p5_in_p7"))
	_write(p5_in_p7.get_directory() + "/gen_00000000000000000000.tgsave", _latest(p5.get_directory()))
	before = _snapshot(p5_in_p7.get_directory())
	_check(not p5_in_p7.open(), "P5 file in a P7 slot fails closed")
	_eq(_snapshot(p5_in_p7.get_directory()), before, "P5 file left byte-identical")
	for reverse in [P6ControllerScript.new("normal", _fresh("p7_in_p6")), P5ControllerScript.new("normal", _fresh("p7_in_p5"))]:
		_write(reverse.get_directory() + "/gen_00000000000000000000.tgsave", p7_text)
		before = _snapshot(reverse.get_directory())
		_check(not reverse.open(), "P7 file in an older slot fails closed: " + reverse.get_directory())
		_eq(_snapshot(reverse.get_directory()), before, "P7 file left byte-identical: " + reverse.get_directory())
	var p4_dir := _fresh("p7_in_p4") + "/run"
	_write(p4_dir + "/gen_00000000000000000000.tgsave", p7_text)
	before = _snapshot(p4_dir)
	_check(not P4ControllerScript.new(p4_dir).open(), "P7 file in a P4 directory fails closed")
	_eq(_snapshot(p4_dir), before, "P7 file left byte-identical in P4 directory")


func _test_refused_directories() -> void:
	for directory in ["user://towngame/p6", "user://towngame/p6/normal", "user://towngame/p5", "user://towngame/p4_active_run",
			"user://towngame/active_run", "user://TownGame/P6"]:
		var controller := ControllerScript.new("normal", directory)
		_check(not controller.open(), "P7 refuses %s" % directory)
		_eq(controller.get_phase(), ControllerScript.Phase.FAILED_CLOSED, "refusal fails closed before storage access: " + directory)
	for scenario in ["winter", "heating", ""]:
		_check(not ControllerScript.new(scenario, TEST_ROOT + "/unknown").open(), "unknown P7 scenario refused: " + scenario)
	_eq(ControllerScript.new("crisis").get_directory(), "user://towngame/p7/crisis", "default P7 slot path")


func _test_long_replay() -> void:
	var dirs := []
	var finals := []
	for run in 2:
		var root := _fresh("replay_%d" % run)
		var controller := _opened("normal", root)
		var months := 0
		for i in Replay.NORMAL_MONTHS:
			if controller.is_terminal():
				break
			var town := controller.get_baseline()
			_check(controller.apply_edits(P4Diagnostic.choices_for_month(town.month, town)), "replay choices month %d" % i)
			if not _seal_exact(controller, "replay %d month %d" % [run, i]):
				return
			months += 1
			if i % 20 == 19:
				controller = _opened("normal", root)
		dirs.append(root + "/normal")
		finals.append([months, controller.get_baseline().to_json_text(), controller.get_political(), controller.get_objective().status])
	_eq(_snapshot(dirs[0]), _snapshot(dirs[1]), "persisted Normal months byte-identical across runs")
	_eq(_snapshot(dirs[0]).size(), finals[0][0] + 1, "one generation per sealed month")
	_eq(finals[0], finals[1], "both persisted runs end alike")
	var normal: Dictionary = Replay.replay().routes.normal
	_eq([finals[0][0], finals[0][1], finals[0][2], finals[0][3]], [normal.counts.months, normal.final_town, normal.political, normal.status],
		"persisted replay equals the in-memory diagnostic")
	print("P7 normal replay SHA-256 ", _latest(dirs[0]).sha256_text())
