extends SceneTree
## Disposable P8 controller/persistence regressions. Run headless from game/.
## Every accessed save directory belongs to user://p8_tests/.

const ControllerScript := preload("res://app/p8_month_controller.gd")
const P7ControllerScript := preload("res://app/p7_month_controller.gd")
const P6ControllerScript := preload("res://app/p6_month_controller.gd")
const P5ControllerScript := preload("res://app/p5_month_controller.gd")
const P4ControllerScript := preload("res://app/p4_month_controller.gd")
const CodecScript := preload("res://persistence/p8_generation_codec.gd")
const P7CodecScript := preload("res://persistence/p7_generation_codec.gd")
const P6CodecScript := preload("res://persistence/p6_generation_codec.gd")
const P5CodecScript := preload("res://persistence/p5_generation_codec.gd")
const EnvelopeScript := preload("res://persistence/generation_envelope.gd")
const FaultIOScript := preload("res://tests/fault_storage_io.gd")
const Climate := preload("res://domain/p6_climate.gd")
const Politics := preload("res://domain/p7_politics.gd")
const Crises := preload("res://domain/p8_crises.gd")
const RngScript := preload("res://domain/deterministic_rng.gd")
const P4Diagnostic := preload("res://app/p4_replay_diagnostic.gd")
const Replay := preload("res://app/p8_replay_diagnostic.gd")
const TEST_ROOT := "user://p8_tests"
const PATH := {"food": 18, "stone": 0, "wood": 6}
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_test_slots_and_cold_reopen()
	_test_forecast_draws_nothing()
	_test_compound_success_and_terminal()
	_test_compound_overthrow_and_restart()
	_test_failed_write_retry_discard()
	_test_uncertain_promotion_and_crash()
	_test_restart_failure_and_stale_tokens()
	_test_codec_and_tampering()
	_test_foreign_files()
	_test_refused_directories()
	_test_long_replay()
	_remove_tree(TEST_ROOT)
	print("test_p8_persistence: %d checks, %d failures" % [_checks, _failures])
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


## Seals the open month; the committed month, politics and crisis effects
## must equal what was shown before Seal, with one roll and one generation.
func _seal_exact(controller: ControllerScript, label: String) -> bool:
	var forecast := controller.get_forecast()
	_check(forecast != null and forecast.is_ok(), label + ": forecast valid")
	if forecast == null or not forecast.is_ok():
		return false
	var record: Dictionary = forecast.get_record()
	var projected := controller.get_political_forecast()
	var effects := controller.get_crisis_effects()
	var views := controller.get_crisis_views()
	var draws := controller.get_political_draws()
	var events := controller.get_event_draws()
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
		_eq(_canon(controller.get_last_crisis_effects()), _canon(effects), label + ": crisis effects equal the sealed month")
		_eq(_canon(controller.get_last_crisis_views().map(func(v: Dictionary) -> Array: return [v.kind, v.severity])),
			_canon(views.map(func(v: Dictionary) -> Array: return [v.kind, v.severity])), label + ": sealed with the crises shown before planning")
		_eq(resolved.overthrown, resolved.roll < resolved.risk_bp, label + ": overthrow iff roll below the risk")
		_check(controller.get_political_draws() > draws, label + ": the Seal drew its roll")
		_check(controller.get_event_draws() >= events + Crises.GENERATION_CALLS, label + ": the Seal made one generation")
		_check(not controller.seal(token), label + ": duplicate token rejected")
	return ok


func _assert_locked(controller: ControllerScript, label: String) -> void:
	var baseline: String = _canon(controller.get_baseline().to_dict())
	var objective: String = _canon(controller.get_objective())
	var political := controller.get_political()
	var draws := controller.get_political_draws()
	var events := controller.get_event_draws()
	var files := _snapshot(controller.get_directory())
	_check(controller.is_terminal() and not controller.can_seal(), label + ": terminal")
	_check(controller.get_forecast() == null and controller.get_political_forecast().is_empty() and controller.get_crisis_effects().is_empty(), label + ": no future month")
	_check(not controller.set_assignment("wood", 0), label + ": workforce edit rejected")
	_check(not controller.seal(controller.get_seal_token()), label + ": seal rejected")
	_eq(_canon(controller.get_baseline().to_dict()), baseline, label + ": baseline unchanged")
	_eq(_canon(controller.get_objective()), objective, label + ": objective unchanged")
	_eq(controller.get_political(), political, label + ": political values unchanged")
	_eq([controller.get_political_draws(), controller.get_event_draws()], [draws, events], label + ": no further draw")
	_eq(_snapshot(controller.get_directory()), files, label + ": files unchanged")


func _compound_until(root: String, sealed: int, io: StorageIO = null) -> ControllerScript:
	var controller := _opened("compound", root, io)
	_check(controller.set_assignments(PATH), "compound path assignment")
	for i in sealed:
		_seal_exact(controller, "compound setup %d" % i)
	return controller


func _test_slots_and_cold_reopen() -> void:
	var root := _fresh("slots")
	var legacy4 := P4ControllerScript.new(root + "/legacy_p4")
	_check(legacy4.open() and legacy4.seal(legacy4.get_seal_token()), "disposable P4 run")
	var legacy5 := P5ControllerScript.new("heating", root + "/legacy_p5")
	_check(legacy5.open() and legacy5.seal(legacy5.get_seal_token()), "disposable P5 slot")
	var legacy6 := P6ControllerScript.new("winter", root + "/legacy_p6")
	_check(legacy6.open() and legacy6.seal(legacy6.get_seal_token()), "disposable P6 slot")
	var legacy7 := P7ControllerScript.new("crisis", root + "/legacy_p7")
	_check(legacy7.open() and legacy7.seal(legacy7.get_seal_token()), "disposable P7 slot")
	var before := {}
	for controller in [legacy4, legacy5, legacy6, legacy7]:
		before[controller.get_directory()] = _snapshot(controller.get_directory())
	var saved := {}
	for scenario: String in ["normal", "compound"]:
		var controller := _opened(scenario, root + "/p8")
		_eq(controller.get_directory(), root + "/p8/" + scenario, scenario + ": separate slot")
		_eq(controller.get_objective(), {"met": 0, "status": "active"}, scenario + ": objective")
		_eq([controller.get_political_draws(), controller.get_event_draws()], [0, 0], scenario + ": fresh streams")
		_check(controller.get_last_outcome().is_empty() and controller.get_last_crisis().is_empty(), scenario + ": no invented report")
		var reopened := _opened(scenario, root + "/p8")
		_check(reopened.get_baseline().equals(controller.get_baseline()), scenario + ": cold reopen preserves town")
		_eq(_canon(reopened.get_crisis_views()), _canon(controller.get_crisis_views()), scenario + ": cold reopen preserves the crises")
		saved[scenario] = _snapshot(controller.get_directory())
	var normal := _opened("normal", root + "/p8")
	_eq([Climate.date_label(normal.get_climate()), normal.get_crisis_count(), normal.get_world_pressure().pressure], ["March 1250", 0, 0], "Normal opens calm in March 1250")
	var compound := _opened("compound", root + "/p8")
	_eq([Climate.date_label(compound.get_climate()), compound.get_crisis_count(), compound.get_world_pressure().pressure], ["March 1256", 3, 72], "Compound opens in March 1256 with three crises")
	_eq(compound.get_political(), {"legitimacy": 30, "unrest": 85}, "compound U85 L30")
	_seal_exact(normal, "normal March")
	_eq(normal.get_political(), {"legitimacy": 61, "unrest": 4}, "a calm Normal March is the P7 month")
	_eq(_snapshot(root + "/p8/compound"), saved.compound, "Normal leaves the challenge byte-identical")
	_check(compound.set_assignments(PATH), "compound reassignment")
	_seal_exact(compound, "compound March")
	_eq(_opened("normal", root + "/p8").get_baseline().month, 2, "Normal progress independent of the challenge")
	for controller in [legacy4, legacy5, legacy6, legacy7]:
		_eq(_snapshot(controller.get_directory()), before[controller.get_directory()], "P8 leaves %s byte-identical" % controller.get_directory())


func _test_forecast_draws_nothing() -> void:
	var root := _fresh("forecast")
	var controller := _opened("compound", root)
	var first := controller.get_political_forecast()
	_eq([first.unrest_after, first.legitimacy_after, first.risk_bp], [95, 30, 775], "unchanged plan projects U95 L30 at 7.75%")
	var effects := controller.get_crisis_effects()
	_eq([effects.absent, effects.jobs.food.actual, effects.jobs.wood.actual], [5, 2, 4], "unchanged plan: 5 sick, food 2, wood 4")
	for value in [6, 10, 14, 18]:
		_check(controller.set_assignments({"food": value, "stone": 0, "wood": 24 - value}), "plan edit %d" % value)
		controller.get_political_forecast()
		controller.get_crisis_effects()
		controller.preview_job_output("food", value + 1)
	_check(controller.set_assignments(PATH), "prepared plan")
	_eq([controller.get_political_forecast().unrest_after, controller.get_political_forecast().risk_bp], [79, 0], "prepared plan projects U79 with no risk")
	_eq([controller.preview_job_output("food", 18), controller.preview_job_output("wood", 6), controller.preview_job_output("food", 17)], [18, 7, 16],
		"slider previews are the exact crisis-adjusted output")
	_eq([controller.get_political_draws(), controller.get_event_draws()], [0, 0], "forecast changes consume no draw")
	var files := _snapshot(controller.get_directory())
	var reopened := _opened("compound", root)
	_eq(_canon(reopened.get_political_forecast()), _canon(first), "reload discards edits and projects from the same baseline")
	_eq(_canon(reopened.get_crisis_views()), _canon(controller.get_crisis_views()), "reload keeps the month's crises")
	_eq([reopened.get_political_draws(), reopened.get_event_draws()], [0, 0], "reopening draws nothing")
	_eq(_snapshot(controller.get_directory()), files, "forecasting writes nothing")


func _test_compound_success_and_terminal() -> void:
	var root := _fresh("compound_win")
	var controller := _opened("compound", root)
	_check(controller.set_assignments(PATH), "documented March reassignment")
	var expected := [[79, 31, 0, 3, "active"], [73, 32, 0, 1, "active"], [67, 33, 0, 0, "active"],
		[61, 34, 1, 0, "active"], [55, 35, 2, 0, "active"], [49, 36, 3, 0, "complete"]]
	for i in 6:
		if not _seal_exact(controller, "compound success %d" % i):
			return
		var month := controller.get_last_politics()
		_eq([month.unrest_after, month.legitimacy_after, controller.get_objective().met, controller.get_crisis_count(), controller.get_objective().status],
			expected[i], "politics, objective and crises after month %d" % (i + 1))
		_check(month.fully_supplied and not month.overthrown and month.risk_bp == 0, "prepared month %d supplied, safe and survived" % (i + 1))
		var crisis := controller.get_last_crisis()
		controller = _opened("compound", root)
		_eq(controller.get_last_politics(), month, "political record persists through reopen %d" % (i + 1))
		_eq(_canon(controller.get_last_crisis()), _canon(crisis), "crisis record persists through reopen %d" % (i + 1))
		_eq(controller.get_political_draws(), i + 1, "one persisted roll per Seal %d" % (i + 1))
	_eq(Climate.date_label(controller.get_climate()), "September 1256", "challenge completes in September 1256")
	_assert_locked(controller, "compound complete")
	var token := controller.get_seal_token()
	_check(controller.restart_confirmed(token), "complete challenge can restart")
	_check(not controller.is_terminal() and not controller.seal(token), "restart unlocks and rejects the old token")
	_eq([controller.get_political(), controller.get_political_draws(), controller.get_event_draws(), controller.get_crisis_count()],
		[{"legitimacy": 30, "unrest": 85}, 0, 0, 3], "restart resets the values, the crises and both fixed streams")
	_eq(_opened("compound", root).get_objective(), {"met": 0, "status": "active"}, "restart persists")


func _test_compound_overthrow_and_restart() -> void:
	var root := _fresh("compound_fail")
	var controller := _opened("compound", root)
	_seal_exact(controller, "unchanged March")
	_eq([controller.get_last_politics().unrest_after, controller.get_last_politics().risk_bp, controller.get_objective().status], [95, 775, "active"], "unchanged March survives")
	_seal_exact(controller, "unchanged April")
	var month := controller.get_last_politics()
	_eq([month.unrest_after, month.risk_bp, month.roll, month.overthrown], [100, 4025, 3097, true], "unchanged April is overthrown")
	_eq(controller.get_objective(), {"met": 0, "status": "overthrown"}, "overthrow ends the attempt")
	_assert_locked(controller, "overthrown")
	var reopened := _opened("compound", root)
	_assert_locked(reopened, "overthrown after reopen")
	_eq(reopened.get_last_politics(), month, "no reroll on reopening")
	_check(not reopened.get_last_outcome().is_empty() and not reopened.get_last_crisis().is_empty(), "the real last month remains readable")
	_check(reopened.restart_confirmed(reopened.get_seal_token()), "overthrown attempt can restart")
	_check(reopened.set_assignments(PATH), "restart plans again")
	_check(_seal_exact(reopened, "restarted March"), "restarted attempt seals")
	_eq([reopened.get_last_politics().roll, reopened.get_last_politics().unrest_after], [1783, 79], "restart reuses the fixed stream")
	# Normal is endless: every Seal draws its roll and one generation but cannot end it at low Unrest.
	root = _fresh("normal_endless")
	var normal := _opened("normal", root)
	for i in 3:
		_seal_exact(normal, "Normal month %d" % i)
	_check(normal.get_objective().status == "active" and normal.can_seal(), "Normal continues")
	_eq(normal.get_political_draws(), 3, "a roll for every Normal Seal, even at zero risk")
	var replayed := RngScript.from_seed(Crises.EVENT_SEED, Crises.EVENT_STREAM)
	for i in 3:
		Crises.skip_generation(replayed)
	_eq(normal.get_event_draws(), replayed.get_draw_count(), "exactly one generation per Normal Seal")


func _test_failed_write_retry_discard() -> void:
	for discard: bool in [false, true]:
		var root := _fresh("failed_write_%s" % discard)
		var io := FaultIOScript.new()
		var controller := _compound_until(root, 0, io)
		var baseline := controller.get_baseline()
		var political := controller.get_political()
		var projected := controller.get_political_forecast()
		var views := controller.get_crisis_views()
		var files := _snapshot(controller.get_directory())
		io.fail_write = true
		_check(not controller.seal(controller.get_seal_token()), "March write fault rejected")
		_eq(controller.get_phase(), ControllerScript.Phase.SAVE_FAILED, "write fault phase")
		_check(controller.get_baseline().equals(baseline), "failed write keeps the town")
		_eq(controller.get_political(), political, "failed write keeps the values")
		_eq([controller.get_political_draws(), controller.get_event_draws()], [0, 0], "failed write keeps the committed streams")
		_eq(_canon(controller.get_crisis_views()), _canon(views), "failed write keeps the month's crises")
		_eq(_snapshot(controller.get_directory()), files, "failed write keeps the files")
		io.fail_write = false
		if discard:
			_check(controller.discard_failed_save(), "discard failed candidate")
			_eq(_canon(controller.get_political_forecast()), _canon(projected), "discard keeps the projection")
			_check(controller.seal(controller.get_seal_token()), "discarded plan seals again")
		else:
			_check(controller.retry_save(), "retry saves the frozen candidate")
		var month := controller.get_last_politics()
		_eq([month.unrest_after, month.risk_bp, month.roll, month.overthrown], [79, 0, 1783, false], "recovery commits the same roll, never a reroll")
		_eq(controller.get_political_draws(), 1, "exactly one roll committed")
		var probe := RngScript.from_seed(Crises.EVENT_SEED, Crises.EVENT_STREAM)
		Crises.skip_generation(probe)
		_eq(controller.get_event_draws(), probe.get_draw_count(), "exactly one generation committed")
		var reopened := _opened("compound", root)
		_eq(reopened.get_last_politics(), month, "recovery cold reopen")
		_eq(_canon(reopened.get_last_crisis()), _canon(controller.get_last_crisis()), "recovery keeps the same next crises")


func _test_uncertain_promotion_and_crash() -> void:
	for crash: bool in [false, true]:
		var root := _fresh("promotion_%s" % crash)
		var io := FaultIOScript.new()
		var controller := _compound_until(root, 5, io)
		var record: Dictionary = controller.get_forecast().get_record()
		if crash:
			io.die_after_rename = true
		else:
			io.rename_then_fail = true
		_check(not controller.seal(controller.get_seal_token()), "uncertain August save not exposed")
		_check(not controller.is_terminal() and controller.get_objective().met == 2, "no early win")
		if not crash:
			_eq(controller.get_phase(), ControllerScript.Phase.RECONCILE_REQUIRED, "reconcile required")
			_check(not controller.retry_save(), "no blind retry")
			io.rename_then_fail = false
			io.fail_reads = false
			_check(controller.reconcile(), "reconcile finds the promoted month")
			_check(not controller.reconcile(), "the winning month cannot apply twice")
		else:
			controller = _opened("compound", root)
		_eq(_canon(controller.get_last_outcome()["record"]), _canon(record), "promotion recovery exact outcome")
		_eq(controller.get_objective(), {"met": 3, "status": "complete"}, "win recorded once")
		_eq([controller.get_last_politics().roll, controller.get_political_draws()], [1566, 6], "the pending roll and stream survive reconciliation")


func _test_restart_failure_and_stale_tokens() -> void:
	var root := _fresh("restart")
	var io := FaultIOScript.new()
	var controller := _compound_until(root, 2, io)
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
	_eq([Climate.date_label(controller.get_climate()), controller.get_crisis_count()], ["March 1256", 3], "restart opening date and crises")
	_check(controller.get_seal_token() > token, "restart advances the slot token")
	_check(not controller.seal(token) and not controller.restart_confirmed(token), "old callbacks cannot touch the new attempt")
	var reopened := _opened("compound", root)
	_check(reopened.get_baseline().equals(controller.get_baseline()), "restart survives cold reopen")
	_eq([reopened.get_political(), reopened.get_political_draws(), reopened.get_event_draws()], [{"legitimacy": 30, "unrest": 85}, 0, 0], "restart streams survive cold reopen")
	_eq(reopened.get_seal_token(), controller.get_seal_token(), "restart token survives cold reopen")


func _test_codec_and_tampering() -> void:
	var root := _fresh("codec")
	var compound := _compound_until(root, 2)
	var opening_root := _fresh("codec_opening")
	var opening := _latest(_opened("compound", opening_root).get_directory())
	var sealed := _latest(compound.get_directory())
	var codec := CodecScript.new("compound")
	_check(codec.decode(opening).is_valid() and codec.decode(sealed).is_valid(), "own files decode")
	var payload: Dictionary = JSON.parse_string(sealed)
	_eq(payload.envelope_version, "8", "P8 format version")
	_eq(payload.run_kind, "p8_crises", "P8 run kind")
	_eq(payload.political, {"legitimacy": "32", "unrest": "73"}, "political values persisted")
	_eq([payload.politics.roll, payload.politics.risk_bp, payload.politics.overthrown], ["3097", "0", false], "resolved roll, risk and result persisted")
	_eq([payload.rng.draws, payload.rng_before.draws], ["2", "1"], "political stream before and after persisted")
	_eq(payload.crisis.ended, ["storms", "epidemic"], "ended crises persisted")
	_eq(payload.crises.size(), 1, "the open month's crises persisted")
	_eq(payload.crises[0].kind, "drought", "the drought continues")
	var events_after := RngScript.from_seed(Crises.EVENT_SEED, Crises.EVENT_STREAM)
	Crises.skip_generation(events_after)
	var events_before := events_after.to_dict()
	Crises.skip_generation(events_after)
	_eq([payload.events_before, payload.events], [events_before, events_after.to_dict()], "event stream before and after persisted")
	_check(not CodecScript.new("normal").decode(sealed).is_valid(), "cross-slot codec rejects the file")
	for mutation: String in ["unrest", "roll", "risk", "crisis_severity", "crisis_duration", "crisis_started", "crises_dropped", "crises_added",
			"record_roll", "record_chance", "record_spawned", "record_ended", "record_active", "record_index", "record_pressure",
			"events_state", "events_draws", "events_before_draws", "events_before_null", "rng_before_draws", "objective", "previous",
			"fixture", "need", "missing", "extra", "town_rng"]:
		var changed := payload.duplicate(true)
		match mutation:
			"unrest": changed.political.unrest = "72"
			"roll": changed.politics.roll = "3098"
			"risk": changed.politics.risk_bp = "1"
			"crisis_severity": changed.crises[0].severity = "extreme"
			"crisis_duration": changed.crises[0].duration = "5"
			"crisis_started": changed.crises[0].started = str(int(changed.crises[0].started) + 1)
			"crises_dropped": changed.crises = []
			"crises_added": changed.crises.append({"duration": "2", "high": "6", "kind": "storms", "low": "2", "severity": "moderate", "started": str(15076)})
			"record_roll": changed.crisis.generation[0].roll = "1"
			"record_chance": changed.crisis.generation[1].chance_bp = "1"
			"record_spawned": changed.crisis.generation[1].spawned = true
			"record_ended": changed.crisis.ended = ["storms"]
			"record_active": changed.crisis.active = []
			"record_index": changed.crisis.index = "15076"
			"record_pressure": changed.crisis.pressure_next = "1"
			"events_state": changed.events.state = "12345"
			"events_draws": changed.events.draws = str(int(changed.events.draws) + 1)
			"events_before_draws": changed.events_before.draws = "0"
			"events_before_null": changed.events_before = null
			"rng_before_draws": changed.rng_before.draws = "0"
			"objective": changed.objective.met = "1"
			"previous": changed.previous.met = "2"
			"fixture": changed.state.fixture_inputs.residents_per_unit = "5"
			"need": changed.outcome.record.needs.heating.required = "8"
			"missing": changed.erase("events_before")
			"extra": changed["relief"] = "1"
			"town_rng": changed.state.rng.draws = "1"
		_check(not codec.decode(EnvelopeScript.seal_payload(changed)).is_valid(), "resealed tampered file rejected: " + mutation)
	# A replayed earlier event stream (a reroll of the next month's crises) is rejected.
	var rerolled := payload.duplicate(true)
	rerolled.events = rerolled.events_before.duplicate()
	_check(not codec.decode(EnvelopeScript.seal_payload(rerolled)).is_valid(), "event stream that did not advance rejected")
	# A consistent forgery: the April month resolved without its crises.
	var forged := payload.duplicate(true)
	forged.crisis.active = []
	forged.crises = []
	_check(not codec.decode(EnvelopeScript.seal_payload(forged)).is_valid(), "a month cannot be relabelled as crisis-free")
	var future := payload.duplicate(true)
	future.events.version = "2"
	_check(codec.decode(EnvelopeScript.seal_payload(future)).is_unsupported(), "a future event generator is unsupported, not reinterpreted")
	var opening_payload: Dictionary = JSON.parse_string(opening)
	for mutation: String in ["crisis", "events", "crisis_record"]:
		var changed := opening_payload.duplicate(true)
		match mutation:
			"crisis": changed.crises[0].severity = "moderate"
			"events": changed.events.state = "1"
			"crisis_record": changed.crisis = payload.crisis.duplicate(true)
		_check(not codec.decode(EnvelopeScript.seal_payload(changed)).is_valid(), "opening must be the fixture: " + mutation)
	var checksum := sealed.replace("\"unrest\":\"73\"", "\"unrest\":\"70\"")
	_check(checksum != sealed and not codec.decode(checksum).is_valid(), "edited file without a new checksum rejected")


func _test_foreign_files() -> void:
	var root := _fresh("foreign")
	var p8 := _opened("normal", root + "/p8")
	var p8_text := _latest(p8.get_directory())
	var p7 := P7ControllerScript.new("normal", root + "/p7")
	_check(p7.open(), "disposable P7 slot")
	var p7_text := _latest(p7.get_directory())
	var codec := CodecScript.new("normal")
	_check(not codec.decode(p7_text).is_valid() and codec.decode(p7_text).is_unsupported(), "P7 file is unsupported in P8")
	_check(P7CodecScript.new("normal").decode(p8_text).is_unsupported(), "P7 codec classifies P8 as unsupported")
	_check(P6CodecScript.new("normal").decode(p8_text).is_unsupported(), "P6 codec classifies P8 as unsupported")
	_check(P5CodecScript.new("normal").decode(p8_text).is_unsupported(), "P5 codec classifies P8 as unsupported")
	var refused := ControllerScript.new("normal", _fresh("p7_in_p8"))
	_write(refused.get_directory() + "/gen_00000000000000000000.tgsave", p7_text)
	var before := _snapshot(refused.get_directory())
	_check(not refused.open(), "P7 file in a P8 slot fails closed")
	_eq(_snapshot(refused.get_directory()), before, "P7 file left byte-identical")
	for reverse in [P7ControllerScript.new("normal", _fresh("p8_in_p7")), P6ControllerScript.new("normal", _fresh("p8_in_p6")),
			P5ControllerScript.new("normal", _fresh("p8_in_p5"))]:
		_write(reverse.get_directory() + "/gen_00000000000000000000.tgsave", p8_text)
		before = _snapshot(reverse.get_directory())
		_check(not reverse.open(), "P8 file in an older slot fails closed: " + reverse.get_directory())
		_eq(_snapshot(reverse.get_directory()), before, "P8 file left byte-identical: " + reverse.get_directory())
	var p4_dir := _fresh("p8_in_p4") + "/run"
	_write(p4_dir + "/gen_00000000000000000000.tgsave", p8_text)
	before = _snapshot(p4_dir)
	_check(not P4ControllerScript.new(p4_dir).open(), "P8 file in a P4 directory fails closed")
	_eq(_snapshot(p4_dir), before, "P8 file left byte-identical in P4 directory")


func _test_refused_directories() -> void:
	for directory in ["user://towngame/p7", "user://towngame/p7/normal", "user://towngame/p6", "user://towngame/p5", "user://towngame/p4_active_run",
			"user://towngame/active_run", "user://TownGame/P7"]:
		var controller := ControllerScript.new("normal", directory)
		_check(not controller.open(), "P8 refuses %s" % directory)
		_eq(controller.get_phase(), ControllerScript.Phase.FAILED_CLOSED, "refusal fails closed before storage access: " + directory)
	for scenario in ["crisis", "winter", "heating", ""]:
		_check(not ControllerScript.new(scenario, TEST_ROOT + "/unknown").open(), "unknown P8 scenario refused: " + scenario)
	_eq(ControllerScript.new("compound").get_directory(), "user://towngame/p8/compound", "default P8 slot path")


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
			if i % 24 == 23:
				controller = _opened("normal", root)
		dirs.append(root + "/normal")
		finals.append([months, controller.get_baseline().to_json_text(), controller.get_political(), controller.get_objective().status, controller.get_crisis_count()])
	_eq(_snapshot(dirs[0]), _snapshot(dirs[1]), "persisted Normal months byte-identical across runs")
	_eq(_snapshot(dirs[0]).size(), finals[0][0] + 1, "one generation file per sealed month")
	_eq(finals[0], finals[1], "both persisted runs end alike")
	var normal: Dictionary = Replay.replay().routes.normal
	_eq([finals[0][0], finals[0][1], finals[0][2], finals[0][3], finals[0][4]],
		[normal.counts.months, normal.final_town, normal.political, normal.status, normal.crises], "persisted replay equals the in-memory diagnostic")
	print("P8 normal replay SHA-256 ", _latest(dirs[0]).sha256_text())
