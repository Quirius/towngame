extends SceneTree
## Disposable P9 controller/persistence regressions. Run headless from game/.
## Every accessed save directory belongs to user://p9_tests/.

const ControllerScript := preload("res://app/p9_month_controller.gd")
const P8ControllerScript := preload("res://app/p8_month_controller.gd")
const P7ControllerScript := preload("res://app/p7_month_controller.gd")
const P6ControllerScript := preload("res://app/p6_month_controller.gd")
const P5ControllerScript := preload("res://app/p5_month_controller.gd")
const P4ControllerScript := preload("res://app/p4_month_controller.gd")
const CodecScript := preload("res://persistence/p9_generation_codec.gd")
const P8CodecScript := preload("res://persistence/p8_generation_codec.gd")
const P7CodecScript := preload("res://persistence/p7_generation_codec.gd")
const P6CodecScript := preload("res://persistence/p6_generation_codec.gd")
const P5CodecScript := preload("res://persistence/p5_generation_codec.gd")
const EnvelopeScript := preload("res://persistence/generation_envelope.gd")
const FaultIOScript := preload("res://tests/fault_storage_io.gd")
const Climate := preload("res://domain/p6_climate.gd")
const Policy := preload("res://domain/p9_policy.gd")
const Slot := preload("res://domain/p9_state.gd")
const Crises := preload("res://domain/p8_crises.gd")
const RngScript := preload("res://domain/deterministic_rng.gd")
const P4Diagnostic := preload("res://app/p4_replay_diagnostic.gd")
const Replay := preload("res://app/p9_replay_diagnostic.gd")
const TEST_ROOT := "user://p9_tests"
const JUNE_1252 := 1252 * 12 + 5
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_test_slots_and_cold_reopen()
	_test_plan_is_not_saved()
	_test_governance_success_and_terminal()
	_test_governance_overthrow_and_restart()
	_test_failed_write_retry_discard()
	_test_uncertain_promotion_and_crash()
	_test_restart_failure_and_stale_tokens()
	_test_codec_and_tampering()
	_test_foreign_files()
	_test_refused_directories()
	_test_long_replay()
	_remove_tree(TEST_ROOT)
	print("test_p9_persistence: %d checks, %d failures" % [_checks, _failures])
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


## Plans the documented Governance route: Normal taxes, Full rations, five on food.
func _prepare(controller: ControllerScript) -> bool:
	return controller.set_policies({"taxation": "normal", "rationing": "full"}) and controller.set_assignment("food", 5)


## Seals the open month; the committed month, politics and policy record must
## equal what was shown before Seal, with one roll and one generation.
func _seal_exact(controller: ControllerScript, label: String) -> bool:
	var forecast := controller.get_forecast()
	_check(forecast != null and forecast.is_ok(), label + ": forecast valid")
	if forecast == null or not forecast.is_ok():
		return false
	var record: Dictionary = forecast.get_record()
	var projected := controller.get_political_forecast()
	var policy := controller.get_policy_forecast()
	var effects := controller.get_policy_effects()
	var planned := controller.get_planned_policies()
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
		_eq(_canon(controller.get_last_policy()), _canon(policy), label + ": policy forecast equals the sealed record")
		_eq(_canon(controller.get_last_policy_effects()), _canon(effects), label + ": policy effects equal the sealed month")
		_eq(controller.get_policies(), planned, label + ": the planned stances are committed")
		_eq(resolved.overthrown, resolved.roll < resolved.risk_bp, label + ": overthrow iff roll below the risk")
		_check(controller.get_political_draws() > draws, label + ": the Seal drew its roll")
		_check(controller.get_event_draws() >= events + Crises.GENERATION_CALLS, label + ": the Seal made one generation")
		_check(not controller.seal(token), label + ": duplicate token rejected")
	return ok


func _assert_locked(controller: ControllerScript, label: String) -> void:
	var baseline: String = _canon(controller.get_baseline().to_dict())
	var objective: String = _canon(controller.get_objective())
	var policies := controller.get_policies()
	var draws := controller.get_political_draws()
	var files := _snapshot(controller.get_directory())
	_check(controller.is_terminal() and not controller.can_seal(), label + ": terminal")
	_check(controller.get_forecast() == null and controller.get_political_forecast().is_empty() and controller.get_policy_forecast().is_empty()
		and controller.get_policy_effects().is_empty() and controller.get_committed_comparison().is_empty(), label + ": no future month")
	_check(not controller.set_policy("taxation", "low"), label + ": policy edit rejected")
	_check(not controller.set_assignment("food", 0), label + ": workforce edit rejected")
	_check(not controller.seal(controller.get_seal_token()), label + ": seal rejected")
	_eq(_canon(controller.get_baseline().to_dict()), baseline, label + ": baseline unchanged")
	_eq(_canon(controller.get_objective()), objective, label + ": objective unchanged")
	_eq(controller.get_policies(), policies, label + ": policies unchanged")
	_eq(controller.get_political_draws(), draws, label + ": no further draw")
	_eq(_snapshot(controller.get_directory()), files, label + ": files unchanged")


func _governance_until(root: String, sealed: int, io: StorageIO = null) -> ControllerScript:
	var controller := _opened("governance", root, io)
	_check(_prepare(controller), "governance route planned")
	for i in sealed:
		_seal_exact(controller, "governance setup %d" % i)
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
	var legacy8 := P8ControllerScript.new("compound", root + "/legacy_p8")
	_check(legacy8.open() and legacy8.seal(legacy8.get_seal_token()), "disposable P8 slot")
	var before := {}
	for controller in [legacy4, legacy5, legacy6, legacy7, legacy8]:
		before[controller.get_directory()] = _snapshot(controller.get_directory())
	var saved := {}
	for scenario: String in ["normal", "governance"]:
		var controller := _opened(scenario, root + "/p9")
		_eq(controller.get_directory(), root + "/p9/" + scenario, scenario + ": separate slot")
		_eq(controller.get_objective(), {"met": 0, "status": "active"}, scenario + ": objective")
		_eq([controller.get_political_draws(), controller.get_event_draws()], [0, 0], scenario + ": fresh streams")
		_check(controller.get_last_outcome().is_empty() and controller.get_last_policy().is_empty(), scenario + ": no invented report")
		var reopened := _opened(scenario, root + "/p9")
		_check(reopened.get_baseline().equals(controller.get_baseline()), scenario + ": cold reopen preserves town")
		_eq([reopened.get_policies(), reopened.get_policy_eligibility(), reopened.get_policy_memory()],
			[controller.get_policies(), controller.get_policy_eligibility(), controller.get_policy_memory()], scenario + ": cold reopen preserves the policy state")
		saved[scenario] = _snapshot(controller.get_directory())
	var normal := _opened("normal", root + "/p9")
	_eq([Climate.date_label(normal.get_climate()), normal.get_policies(), normal.get_political()],
		["March 1250", Policy.DEFAULTS, {"legitimacy": 60, "unrest": 10}], "Normal opens in March 1250 with the default policies")
	var governance := _opened("governance", root + "/p9")
	_eq([Climate.date_label(governance.get_climate()), governance.get_policies(), governance.get_political()],
		["June 1252", Slot.GOVERNANCE_POLICY, {"legitimacy": 30, "unrest": 85}], "Governance opens in June 1252 under the old lord's policies")
	_check(normal.set_policy("taxation", "high"), "Normal plans High taxes")
	_seal_exact(normal, "normal March")
	_eq([normal.get_political(), normal.get_policies().taxation, normal.get_policy_eligibility().taxation], [{"legitimacy": 61, "unrest": 10}, "high", 1250 * 12 + 5],
		"High taxes in March: Unrest held at 10, next change from June")
	_eq(_snapshot(root + "/p9/governance"), saved.governance, "Normal leaves the challenge byte-identical")
	_check(_prepare(governance), "governance plan")
	_seal_exact(governance, "governance June")
	var reopened := _opened("normal", root + "/p9")
	_eq([reopened.get_baseline().month, reopened.get_policies().taxation, reopened.get_last_policy().changed], [2, "high", ["taxation"]], "Normal policy change persists independently")
	for controller in [legacy4, legacy5, legacy6, legacy7, legacy8]:
		_eq(_snapshot(controller.get_directory()), before[controller.get_directory()], "P9 leaves %s byte-identical" % controller.get_directory())


## Planned stances are never saved: reopening discards them; nothing draws.
func _test_plan_is_not_saved() -> void:
	var root := _fresh("plan")
	var controller := _opened("governance", root)
	var first := controller.get_political_forecast()
	_eq([first.unrest_after, first.legitimacy_after, first.risk_bp], [95, 30, 775], "unchanged plan projects U95 L30 at 7.75%")
	var files := _snapshot(controller.get_directory())
	for stances in [{"taxation": "normal"}, {"rationing": "full"}, {"immigration": "welcoming"}, {"taxation": "very_low", "rationing": "cautious"}]:
		_check(controller.set_policies(stances), "plan edit %s" % [stances])
		controller.get_political_forecast()
		controller.get_policy_effects()
		controller.get_committed_comparison()
	_check(controller.revert_policies() and controller.policy_changes().is_empty(), "revert restores the committed stances")
	_check(_prepare(controller), "prepared plan")
	_eq([controller.get_political_forecast().unrest_after, controller.get_political_forecast().risk_bp], [79, 0], "prepared plan projects U79 with no risk")
	var kept := controller.get_committed_comparison()
	# The same five on food under the old policies: 7 of 15 given, hardship 53 + grievance 40.
	_eq([kept.politics.unrest_after, kept.effects.coin, kept.effects.food_withheld, kept.effects.food_physical], [93, 7, 8, 0], "comparison with the policies in force")
	_eq([controller.get_policy_effects().coin, controller.get_policy_effects().food_withheld], [3, 0], "the planned policies' exact effects")
	_eq([controller.get_political_draws(), controller.get_event_draws()], [0, 0], "forecast changes consume no draw")
	_eq(_snapshot(controller.get_directory()), files, "planning writes nothing")
	var reopened := _opened("governance", root)
	_eq([reopened.get_planned_policies(), reopened.policy_changes()], [Slot.GOVERNANCE_POLICY, [] as Array[Dictionary]], "reload discards the planned stances")
	_eq(_canon(reopened.get_political_forecast()), _canon(first), "reload projects from the same baseline")
	_eq([reopened.get_political_draws(), reopened.get_event_draws()], [0, 0], "reopening draws nothing")


func _test_governance_success_and_terminal() -> void:
	var root := _fresh("governance_win")
	var controller := _opened("governance", root)
	_check(_prepare(controller), "documented June plan")
	var expected := [[79, 31, 1, 18, "active"], [73, 32, 2, 21, "active"], [67, 33, 3, 24, "complete"]]
	for i in 3:
		if not _seal_exact(controller, "governance success %d" % i):
			return
		var month := controller.get_last_politics()
		_eq([month.unrest_after, month.legitimacy_after, controller.get_objective().met, controller.get_baseline().stocks.coin, controller.get_objective().status],
			expected[i], "politics, objective and treasury after month %d" % (i + 1))
		_check(month.fully_supplied and not month.overthrown and month.risk_bp == 0, "prepared month %d supplied, safe and survived" % (i + 1))
		var policy := controller.get_last_policy()
		controller = _opened("governance", root)
		_eq(controller.get_last_politics(), month, "political record persists through reopen %d" % (i + 1))
		_eq(_canon(controller.get_last_policy()), _canon(policy), "policy record persists through reopen %d" % (i + 1))
		_eq(controller.get_policy_eligibility(), {"immigration": JUNE_1252, "rationing": JUNE_1252 + 3, "taxation": JUNE_1252 + 3}, "eligibility persists %d" % (i + 1))
		_eq(controller.get_political_draws(), i + 1, "one persisted roll per Seal %d" % (i + 1))
	_eq(Climate.date_label(controller.get_climate()), "September 1252", "challenge completes in September 1252")
	_assert_locked(controller, "governance complete")
	var token := controller.get_seal_token()
	_check(controller.restart_confirmed(token), "complete challenge can restart")
	_check(not controller.is_terminal() and not controller.seal(token), "restart unlocks and rejects the old token")
	_eq([controller.get_political(), controller.get_policies(), controller.get_policy_memory(), controller.get_political_draws(), controller.get_event_draws()],
		[{"legitimacy": 30, "unrest": 85}, Slot.GOVERNANCE_POLICY, Slot.GOVERNANCE_MEMORY, 0, 0], "restart resets values, policies, memory and both streams")
	_eq(_opened("governance", root).get_policy_eligibility(), Policy.open_eligibility(JUNE_1252), "restart persists the opening eligibility")


func _test_governance_overthrow_and_restart() -> void:
	var root := _fresh("governance_fail")
	var controller := _opened("governance", root)
	_seal_exact(controller, "unchanged June")
	_eq([controller.get_last_politics().unrest_after, controller.get_last_politics().risk_bp, controller.get_objective().status], [95, 775, "active"], "unchanged June survives")
	_eq(controller.get_last_political_breakdown().hardship_target, 60, "June hardship target from the saved month")
	_seal_exact(controller, "unchanged July")
	var month := controller.get_last_politics()
	_eq([month.unrest_after, month.risk_bp, month.roll, month.overthrown], [100, 3988, 3097, true], "unchanged July is overthrown")
	_eq(controller.get_objective(), {"met": 0, "status": "overthrown"}, "overthrow ends the attempt")
	_assert_locked(controller, "overthrown")
	var reopened := _opened("governance", root)
	_assert_locked(reopened, "overthrown after reopen")
	_eq(reopened.get_last_politics(), month, "no reroll on reopening")
	_eq(reopened.get_last_policy().grievance, 34, "the last policy record remains readable")
	_check(reopened.restart_confirmed(reopened.get_seal_token()), "overthrown attempt can restart")
	_check(_prepare(reopened), "restart plans again")
	_check(_seal_exact(reopened, "restarted June"), "restarted attempt seals")
	_eq([reopened.get_last_politics().roll, reopened.get_last_politics().unrest_after], [1783, 79], "restart reuses the fixed stream")


func _test_failed_write_retry_discard() -> void:
	for discard: bool in [false, true]:
		var root := _fresh("failed_write_%s" % discard)
		var io := FaultIOScript.new()
		var controller := _governance_until(root, 0, io)
		var baseline := controller.get_baseline()
		var policies := controller.get_policies()
		var planned := controller.get_planned_policies()
		var projected := controller.get_political_forecast()
		var files := _snapshot(controller.get_directory())
		io.fail_write = true
		_check(not controller.seal(controller.get_seal_token()), "June write fault rejected")
		_eq(controller.get_phase(), ControllerScript.Phase.SAVE_FAILED, "write fault phase")
		_check(controller.get_baseline().equals(baseline), "failed write keeps the town")
		_eq([controller.get_policies(), controller.get_policy_eligibility()], [policies, Policy.open_eligibility(JUNE_1252)], "failed write commits no policy or cooldown")
		_check(not controller.set_policy("taxation", "high"), "no plan edit while the result is pending")
		_eq([controller.get_political_draws(), controller.get_event_draws()], [0, 0], "failed write keeps the committed streams")
		_eq(_snapshot(controller.get_directory()), files, "failed write keeps the files")
		io.fail_write = false
		if discard:
			_check(controller.discard_failed_save(), "discard failed candidate")
			_eq([controller.get_planned_policies(), _canon(controller.get_political_forecast())], [planned, _canon(projected)], "discard keeps the plan and its projection")
			_check(controller.seal(controller.get_seal_token()), "discarded plan seals again")
		else:
			_check(controller.retry_save(), "retry saves the frozen candidate")
		var month := controller.get_last_politics()
		_eq([month.unrest_after, month.risk_bp, month.roll, month.overthrown], [79, 0, 1783, false], "recovery commits the same roll, never a reroll")
		_eq([controller.get_political_draws(), controller.get_policies(), controller.get_policy_eligibility().taxation], [1, planned, JUNE_1252 + 3],
			"exactly one roll and one policy change committed")
		var reopened := _opened("governance", root)
		_eq(reopened.get_last_politics(), month, "recovery cold reopen")
		_eq(_canon(reopened.get_last_policy()), _canon(controller.get_last_policy()), "recovery keeps the same policy record")


func _test_uncertain_promotion_and_crash() -> void:
	for crash: bool in [false, true]:
		var root := _fresh("promotion_%s" % crash)
		var io := FaultIOScript.new()
		var controller := _governance_until(root, 2, io)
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
			controller = _opened("governance", root)
		_eq(_canon(controller.get_last_outcome()["record"]), _canon(record), "promotion recovery exact outcome")
		_eq(controller.get_objective(), {"met": 3, "status": "complete"}, "win recorded once")
		_eq([controller.get_last_politics().roll, controller.get_political_draws()], [5824, 3], "the pending roll and stream survive reconciliation")


func _test_restart_failure_and_stale_tokens() -> void:
	var root := _fresh("restart")
	var io := FaultIOScript.new()
	var controller := _governance_until(root, 1, io)
	var token: int = controller.get_seal_token()
	var baseline := controller.get_baseline()
	var policies := controller.get_policies()
	var files := _snapshot(controller.get_directory())
	_check(not controller.restart_confirmed(token - 1), "stale restart rejected")
	io.fail_write = true
	_check(not controller.restart_confirmed(token), "restart write failure rejected")
	_check(controller.get_baseline().equals(baseline), "failed restart keeps the attempt")
	_eq(controller.get_policies(), policies, "failed restart keeps the policies")
	_eq(_snapshot(controller.get_directory()), files, "failed restart keeps the saves")
	io.fail_write = false
	if controller.get_phase() == ControllerScript.Phase.SAVE_FAILED:
		_check(controller.discard_failed_save(), "discard failed restart")
	_check(controller.restart_confirmed(controller.get_seal_token()), "confirmed restart succeeds")
	_eq([Climate.date_label(controller.get_climate()), controller.get_policies()], ["June 1252", Slot.GOVERNANCE_POLICY], "restart opening date and policies")
	_check(controller.get_seal_token() > token, "restart advances the slot token")
	_check(not controller.seal(token) and not controller.restart_confirmed(token), "old callbacks cannot touch the new attempt")
	var reopened := _opened("governance", root)
	_check(reopened.get_baseline().equals(controller.get_baseline()), "restart survives cold reopen")
	_eq([reopened.get_policies(), reopened.get_policy_memory(), reopened.get_political_draws()], [Slot.GOVERNANCE_POLICY, Slot.GOVERNANCE_MEMORY, 0], "restart policy state survives cold reopen")


func _test_codec_and_tampering() -> void:
	var root := _fresh("codec")
	var governance := _governance_until(root, 2)
	var opening_root := _fresh("codec_opening")
	var opening := _latest(_opened("governance", opening_root).get_directory())
	var sealed := _latest(governance.get_directory())
	var codec := CodecScript.new("governance")
	_check(codec.decode(opening).is_valid() and codec.decode(sealed).is_valid(), "own files decode")
	var payload: Dictionary = JSON.parse_string(sealed)
	_eq(payload.envelope_version, "9", "P9 format version")
	_eq(payload.run_kind, "p9_policies", "P9 run kind")
	_eq(payload.political, {"legitimacy": "32", "unrest": "73"}, "political values persisted")
	_eq(payload.policy, {"immigration": "closed", "rationing": "full", "taxation": "normal"}, "policies in force persisted")
	_eq(payload.eligible, {"immigration": str(JUNE_1252), "rationing": str(JUNE_1252 + 3), "taxation": str(JUNE_1252 + 3)}, "eligibility persisted")
	_eq(payload.memory, {"rationing": {"expectation": "0", "shock": "0"}, "taxation": {"expectation": "24", "shock": "0"}}, "policy memory persisted")
	_eq([payload.policy_record.index, payload.policy_record.changed, payload.policy_record.grievance], [str(JUNE_1252 + 1), [], "0"], "July policy record persisted")
	_eq([payload.politics.roll, payload.rng.draws, payload.rng_before.draws], ["3097", "2", "1"], "roll and political stream persisted")
	var opening_payload: Dictionary = JSON.parse_string(opening)
	_eq([opening_payload.policy_record, opening_payload.policy.taxation, opening_payload.memory.taxation.shock], [null, "very_high", "12"], "opening policy state persisted")
	_check(not CodecScript.new("normal").decode(sealed).is_valid(), "cross-slot codec rejects the file")
	for mutation: String in ["policy_stance", "policy_unknown", "eligible", "eligible_far", "memory", "memory_shock", "record_plan", "record_before",
			"record_grievance", "record_expectation", "record_shock", "record_changed", "record_index", "record_eligible", "record_null",
			"politics_target", "unrest", "roll", "need", "coin", "objective", "previous", "missing", "extra", "events_draws", "rng_before_draws"]:
		var changed := payload.duplicate(true)
		match mutation:
			"policy_stance": changed.policy.taxation = "high"
			"policy_unknown": changed.policy.taxation = "medium"
			"eligible": changed.eligible.taxation = str(JUNE_1252 + 2)
			"eligible_far": changed.eligible.rationing = str(JUNE_1252 + 9)
			"memory": changed.memory.taxation.expectation = "23"
			"memory_shock": changed.memory.rationing.shock = "30"
			"record_plan": changed.policy_record.plan.taxation = "high"
			"record_before": changed.policy_record.before.taxation = "very_high"
			"record_grievance": changed.policy_record.grievance = "5"
			"record_expectation": changed.policy_record.taxation.expectation = "30"
			"record_shock": changed.policy_record.rationing.shock_before = "4"
			"record_changed": changed.policy_record.changed = ["taxation"]
			"record_index": changed.policy_record.index = str(JUNE_1252 + 2)
			"record_eligible": changed.policy_record.eligible_after.immigration = str(JUNE_1252 + 4)
			"record_null": changed.policy_record = null
			"politics_target": changed.politics.target = "1" if changed.politics.target == "0" else "0"
			"unrest": changed.political.unrest = "72"
			"roll": changed.politics.roll = "3098"
			"need": changed.outcome.record.needs.food.required = "13"
			"coin": changed.state.stocks.coin = "40"
			"objective": changed.objective.met = "1"
			"previous": changed.previous.met = "2"
			"missing": changed.erase("policy_record")
			"extra": changed["decree"] = "1"
			"events_draws": changed.events.draws = str(int(changed.events.draws) + 1)
			"rng_before_draws": changed.rng_before.draws = "0"
		_check(not codec.decode(EnvelopeScript.seal_payload(changed)).is_valid(), "resealed tampered file rejected: " + mutation)
	# A consistent forgery: the July month relabelled as sealed under the old taxes.
	var forged := payload.duplicate(true)
	forged.policy_record.before.taxation = "very_high"
	forged.policy_record.plan.taxation = "very_high"
	forged.policy.taxation = "very_high"
	_check(not codec.decode(EnvelopeScript.seal_payload(forged)).is_valid(), "a month cannot be relabelled with other policies")
	for mutation: String in ["policy", "memory", "eligible", "record"]:
		var changed := opening_payload.duplicate(true)
		match mutation:
			"policy": changed.policy.taxation = "normal"
			"memory": changed.memory.taxation.shock = "0"
			"eligible": changed.eligible.taxation = str(JUNE_1252 + 1)
			"record": changed.policy_record = payload.policy_record.duplicate(true)
		_check(not codec.decode(EnvelopeScript.seal_payload(changed)).is_valid(), "opening must be the fixture: " + mutation)
	var future := payload.duplicate(true)
	future.envelope_version = "10"
	_check(codec.decode(EnvelopeScript.seal_payload(future)).is_unsupported(), "a future version is unsupported, not reinterpreted")
	var checksum := sealed.replace("\"taxation\":\"normal\"", "\"taxation\":\"low\"")
	_check(checksum != sealed and not codec.decode(checksum).is_valid(), "edited file without a new checksum rejected")


func _test_foreign_files() -> void:
	var root := _fresh("foreign")
	var p9 := _opened("normal", root + "/p9")
	var p9_text := _latest(p9.get_directory())
	var p8 := P8ControllerScript.new("normal", root + "/p8")
	_check(p8.open(), "disposable P8 slot")
	var p8_text := _latest(p8.get_directory())
	var codec := CodecScript.new("normal")
	_check(not codec.decode(p8_text).is_valid() and codec.decode(p8_text).is_unsupported(), "P8 file is unsupported in P9")
	for older in [P8CodecScript.new("normal"), P7CodecScript.new("normal"), P6CodecScript.new("normal"), P5CodecScript.new("normal")]:
		_check(older.decode(p9_text).is_unsupported(), "older codec classifies P9 as unsupported")
	var refused := ControllerScript.new("normal", _fresh("p8_in_p9"))
	_write(refused.get_directory() + "/gen_00000000000000000000.tgsave", p8_text)
	var before := _snapshot(refused.get_directory())
	_check(not refused.open(), "P8 file in a P9 slot fails closed")
	_eq(_snapshot(refused.get_directory()), before, "P8 file left byte-identical")
	for reverse in [P8ControllerScript.new("normal", _fresh("p9_in_p8")), P7ControllerScript.new("normal", _fresh("p9_in_p7")),
			P6ControllerScript.new("normal", _fresh("p9_in_p6")), P5ControllerScript.new("normal", _fresh("p9_in_p5"))]:
		_write(reverse.get_directory() + "/gen_00000000000000000000.tgsave", p9_text)
		before = _snapshot(reverse.get_directory())
		_check(not reverse.open(), "P9 file in an older slot fails closed: " + reverse.get_directory())
		_eq(_snapshot(reverse.get_directory()), before, "P9 file left byte-identical: " + reverse.get_directory())
	var p4_dir := _fresh("p9_in_p4") + "/run"
	_write(p4_dir + "/gen_00000000000000000000.tgsave", p9_text)
	before = _snapshot(p4_dir)
	_check(not P4ControllerScript.new(p4_dir).open(), "P9 file in a P4 directory fails closed")
	_eq(_snapshot(p4_dir), before, "P9 file left byte-identical in P4 directory")


func _test_refused_directories() -> void:
	for directory in ["user://towngame/p8", "user://towngame/p8/normal", "user://towngame/p7", "user://towngame/p6", "user://towngame/p5",
			"user://towngame/p4_active_run", "user://towngame/active_run", "user://TownGame/P8"]:
		var controller := ControllerScript.new("normal", directory)
		_check(not controller.open(), "P9 refuses %s" % directory)
		_eq(controller.get_phase(), ControllerScript.Phase.FAILED_CLOSED, "refusal fails closed before storage access: " + directory)
	for scenario in ["compound", "crisis", "winter", ""]:
		_check(not ControllerScript.new(scenario, TEST_ROOT + "/unknown").open(), "unknown P9 scenario refused: " + scenario)
	_eq(ControllerScript.new("governance").get_directory(), "user://towngame/p9/governance", "default P9 slot path")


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
			var edits := P4Diagnostic.choices_for_month(town.month, town)
			for entry in Replay.NORMAL_POLICIES:
				if entry[0] == town.month and Policy.is_available(controller.get_policy_eligibility(), entry[1], Climate.month_index(controller.get_calendar(), town.month)):
					edits[Policy.choice_id(entry[1])] = entry[2]
			_check(controller.apply_edits(edits), "replay choices month %d %s" % [i, controller.get_errors()])
			if not _seal_exact(controller, "replay %d month %d" % [run, i]):
				return
			months += 1
			if i % 24 == 23:
				controller = _opened("normal", root)
		dirs.append(root + "/normal")
		finals.append([months, controller.get_baseline().to_json_text(), controller.get_political(), controller.get_objective().status, controller.get_policies()])
	_eq(_snapshot(dirs[0]), _snapshot(dirs[1]), "persisted Normal months byte-identical across runs")
	_eq(_snapshot(dirs[0]).size(), finals[0][0] + 1, "one generation file per sealed month")
	_eq(finals[0], finals[1], "both persisted runs end alike")
	var normal: Dictionary = Replay.replay().routes.normal
	_eq([finals[0][0], finals[0][1], finals[0][2], finals[0][3], finals[0][4]],
		[normal.counts.months, normal.final_town, normal.political, normal.status, normal.policy], "persisted replay equals the in-memory diagnostic")
	print("P9 normal replay SHA-256 ", _latest(dirs[0]).sha256_text())
