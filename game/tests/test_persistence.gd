extends SceneTree
## Headless persistence + commit controller tests (synthetic fixture only).
##
##   godot --headless --path . --script res://tests/test_persistence.gd
##
## Uses throwaway directories under user://p1_persistence_tests/ (recreated per
## test) and the test-only tests/fault_storage_io.gd for fault injection.
## Exit code 0 when every check passes, 1 otherwise.

const MonthStateScript := preload("res://domain/month_state.gd")
const PlanScript := preload("res://domain/plan.gd")
const ResolverScript := preload("res://domain/resolver.gd")
const EnvelopeScript := preload("res://persistence/generation_envelope.gd")
const StoreScript := preload("res://persistence/generation_store.gd")
const WriteResultScript := preload("res://persistence/write_result.gd")
const RecoveryResultScript := preload("res://persistence/recovery_result.gd")
const ControllerScript := preload("res://app/month_controller.gd")
const FaultIOScript := preload("res://tests/fault_storage_io.gd")

const TEST_ROOT := "user://p1_persistence_tests"
## Same pinned digest as tests/test_plan_resolver.gd (independently verified).
const REPLAY_100_SHA256 := "178d7ed98d0e710af51cd1767dc055dcdfd8f7694b5d4e5934d4771103a82b70"
const INT64_MAX := 9223372036854775807
const GEN0 := "gen_00000000000000000000.tgsave"
const GEN1 := "gen_00000000000000000001.tgsave"
const GEN1_R1 := "gen_00000000000000000001.r1.tgsave"
const GEN2 := "gen_00000000000000000002.tgsave"

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_test_new_run_and_reopen()
	_test_plan_and_forecast()
	_test_seal_once_and_stale_token()
	_test_reentrant_seal_is_busy()
	_test_write_failure_retry_and_discard()
	_test_full_storage_leaves_temp()
	_test_readback_faults()
	_test_promotion_faults()
	_test_reconcile_while_storage_unavailable()
	_test_crash_before_promotion_restart()
	_test_corrupt_latest()
	_test_unsupported_fails_closed()
	_test_invalid_or_incomplete_storage()
	_test_ambiguous_generations()
	_test_malformed_outcome()
	_test_wide_integer_roundtrip()
	_test_restart_continuation_100_months()
	_remove_tree(TEST_ROOT)
	print("test_persistence: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


# --- Harness ------------------------------------------------------------------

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


func _any_contains(lines: Array[String], fragment: String) -> bool:
	for line in lines:
		if line.contains(fragment):
			return true
	return false


func _fresh_dir(test_name: String) -> String:
	var path := TEST_ROOT + "/" + test_name
	_remove_tree(path)
	DirAccess.make_dir_recursive_absolute(path)
	return path


func _remove_tree(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for file in dir.get_files():
		DirAccess.remove_absolute(path + "/" + file)
	for sub in dir.get_directories():
		_remove_tree(path + "/" + sub)
	DirAccess.remove_absolute(path)


func _files(dir: String, suffix: String) -> Array[String]:
	var out: Array[String] = []
	if not DirAccess.dir_exists_absolute(dir):
		return out
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(suffix):
			out.append(file)
	out.sort()
	return out


func _finals(dir: String) -> Array[String]:
	return _files(dir, ".tgsave")


func _temps(dir: String) -> Array[String]:
	return _files(dir, ".tmp")


func _read_raw(path: String) -> String:
	return FileAccess.get_file_as_string(path)


## Test-only direct write (simulates foreign/corrupted files on disk).
func _write_raw(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _controller(dir: String, io: FaultIOScript = null) -> ControllerScript:
	return ControllerScript.new(StoreScript.new(dir, io))


func _opened(dir: String, io: FaultIOScript = null) -> ControllerScript:
	var controller := _controller(dir, io)
	if not controller.open():
		printerr("open failed: ", controller.get_errors())
	return controller


func _choices(a: int, b: int, c: int) -> Dictionary:
	return {"sample_a": a, "sample_b": b, "sample_c": c}


func _choices_for_month(month: int) -> Dictionary:
	return _choices((month * 37) % 101, (month * 13) % 101 - 50, month % 10)


## Pure (storage-free) resolution of one month from baseline with choices.
func _pure_resolve(baseline: MonthStateScript, choices: Dictionary) -> Dictionary:
	var errors: Array[String] = []
	var plan := PlanScript.from_baseline(baseline, errors)
	plan.apply_edits(choices, errors)
	var resolution := ResolverScript.resolve(baseline, plan.freeze())
	return {"state": resolution.get_state(), "outcome": resolution.get_outcome()}


const CHOICES_A := {"sample_a": 20, "sample_b": 5, "sample_c": 4}
const CHOICES_B := {"sample_a": 70, "sample_b": -40, "sample_c": 9}


func _seal_with(controller: ControllerScript, choices: Dictionary) -> bool:
	controller.apply_edits(choices)
	return controller.seal(controller.get_seal_token())


func _check_month2_matches(controller: ControllerScript, choices: Dictionary, label: String) -> void:
	var expected := _pure_resolve(MonthStateScript.make_fixture(), choices)
	_check_eq(controller.get_phase(), ControllerScript.Phase.READY, label + ": ready")
	var baseline := controller.get_baseline()
	_check(baseline != null and baseline.equals(expected["state"]), label + ": state equals uninterrupted resolution")
	_check_eq(controller.get_last_outcome(), expected["outcome"], label + ": outcome equals uninterrupted resolution")


# --- New run / plan / seal ----------------------------------------------------

func _test_new_run_and_reopen() -> void:
	var dir := _fresh_dir("new_run")
	_remove_tree(dir)
	var controller := _controller(dir)
	_check(controller.open(), "open on missing directory creates new run")
	_check_eq(controller.get_phase(), ControllerScript.Phase.READY, "new run ready")
	_check(controller.get_baseline().equals(MonthStateScript.make_fixture()), "new run baseline is the fixture")
	_check_eq(controller.get_seal_token(), 0, "initial seal token")
	_check(controller.get_last_outcome().is_empty(), "initial generation has no outcome")
	_check_eq(_finals(dir), [GEN0] as Array[String], "initial generation file written")
	_check(_temps(dir).is_empty(), "no temp left after initial write")
	_check(_read_raw(dir + "/" + GEN0).contains("\"9007199254740993\""), "wide fixture value stored as exact decimal string")

	var reopened := _opened(dir)
	_check_eq(reopened.get_phase(), ControllerScript.Phase.READY, "reopen ready")
	_check(reopened.get_baseline().equals(controller.get_baseline()), "reopen loads existing run")
	_check_eq(_finals(dir), [GEN0] as Array[String], "reopen does not create a new run")


func _test_plan_and_forecast() -> void:
	var dir := _fresh_dir("plan_forecast")
	var io := FaultIOScript.new()
	var controller := _opened(dir, io)
	var before := controller.get_baseline().to_json_text()
	_check(controller.apply_edits({"sample_a": 20, "sample_b": 5}), "controller edit")
	_check_eq(controller.pending_changes().size(), 2, "pending changes via controller")
	var forecast := controller.get_forecast()
	_check(forecast.is_ok(), "controller forecast ok")
	_check_eq(forecast.get_known_values()["sample_wide"], 9007199254740993 + 25, "controller forecast wide value")
	_check(controller.get_forecast().equals(forecast), "repeated controller forecast identical")
	_check_eq(controller.get_baseline().to_json_text(), before, "planning leaves baseline unchanged")
	_check_eq(controller.get_baseline().rng.get_draw_count(), 0, "planning consumes no RNG")
	_check(not controller.apply_edits({"sample_a": 500}) and not controller.get_errors().is_empty(), "invalid edit rejected with error")
	_check(controller.reset_subpage("alpha"), "controller reset subpage")
	_check(not controller.reset_subpage("nope"), "unknown subpage rejected")
	_check(controller.undo(), "controller undo")
	_check_eq(controller.get_plan_values()["sample_a"], 20, "undo restores edit")
	_check(controller.reset_all(), "controller reset all")
	_check(controller.pending_changes().is_empty(), "reset all clears pending")
	_check_eq(io.write_calls, 1, "planning performs no writes")
	_check_eq(_finals(dir), [GEN0] as Array[String], "planning writes no generation")

	var reopened := _opened(dir)
	_check(reopened.pending_changes().is_empty(), "reopen discards provisional plan")


func _test_seal_once_and_stale_token() -> void:
	var dir := _fresh_dir("seal_once")
	var controller := _opened(dir)
	var token := controller.get_seal_token()
	controller.apply_edits(CHOICES_A)
	_check(controller.seal(token), "seal commits")
	_check_month2_matches(controller, CHOICES_A, "after seal")
	_check_eq(controller.get_baseline().month, 2, "one month advanced")
	_check_eq(controller.get_baseline().generation, 1, "one generation advanced")
	_check_eq(controller.get_seal_token(), 1, "token advanced")
	_check(controller.pending_changes().is_empty(), "next plan starts clean from new baseline")
	_check_eq(controller.get_plan_values()["sample_a"], 20, "next plan carries values, not zeroed")

	_check(not controller.seal(token), "repeated tap with stale token rejected")
	_check(_any_contains(controller.get_errors(), "stale"), "stale token reported")
	_check_eq(controller.get_baseline().month, 2, "stale tap does not advance")
	_check_eq(_finals(dir), [GEN0, GEN1] as Array[String], "exactly one new generation file")

	var reopened := _opened(dir)
	_check_month2_matches(reopened, CHOICES_A, "after reopen")


func _test_reentrant_seal_is_busy() -> void:
	var dir := _fresh_dir("busy")
	var io := FaultIOScript.new()
	var controller := _opened(dir, io)
	var token := controller.get_seal_token()
	controller.apply_edits(CHOICES_A)
	var inner := []
	io.before_write = func() -> void:
		inner.append(controller.is_busy())
		inner.append(controller.seal(token))
		inner.append(controller.apply_edits({"sample_a": 1}))
		inner.append(controller.retry_save())
	_check(controller.seal(token), "outer seal commits")
	io.before_write = Callable()
	_check_eq(inner, [true, false, false, false], "reentrant seal/edit/retry rejected while busy")
	_check_eq(io.write_calls, 2, "one write for initial + one for the seal")
	_check_month2_matches(controller, CHOICES_A, "busy guard")
	_check_eq(_finals(dir), [GEN0, GEN1] as Array[String], "single generation from guarded seal")


# --- Write faults -------------------------------------------------------------

func _test_write_failure_retry_and_discard() -> void:
	var dir := _fresh_dir("write_failure")
	var io := FaultIOScript.new()
	var controller := _opened(dir, io)
	var before := controller.get_baseline()
	controller.apply_edits(CHOICES_A)
	io.fail_write = true
	_check(not controller.seal(controller.get_seal_token()), "seal fails when write fails")
	_check_eq(controller.get_phase(), ControllerScript.Phase.SAVE_FAILED, "save failed phase")
	_check(not controller.get_errors().is_empty(), "save failure visible")
	_check(controller.get_baseline().equals(before), "previous baseline still shown")
	_check_eq(controller.get_plan_values(), CHOICES_A, "plan kept after save failure")
	_check(not controller.can_seal() and not controller.seal(controller.get_seal_token()), "no new seal while save failed")
	_check(not controller.apply_edits({"sample_a": 1}), "plan locked while save failed")
	_check_eq(_finals(dir), [GEN0] as Array[String], "no generation written")
	_check(_temps(dir).is_empty(), "temp removed after failed write")

	_check(not controller.retry_save(), "retry while still failing")
	io.fail_write = false
	_check(controller.retry_save(), "retry after fault clears")
	_check_month2_matches(controller, CHOICES_A, "after retry")

	var dir2 := _fresh_dir("write_failure_discard")
	var io2 := FaultIOScript.new()
	var discard := _opened(dir2, io2)
	discard.apply_edits(CHOICES_A)
	io2.fail_write = true
	discard.seal(discard.get_seal_token())
	io2.fail_write = false
	_check(discard.discard_failed_save(), "discard definite failure")
	_check_eq(discard.get_phase(), ControllerScript.Phase.READY, "ready after discard")
	_check_eq(discard.get_plan_values(), CHOICES_A, "plan kept after discard")
	_check(discard.seal(discard.get_seal_token()), "seal again after discard")
	_check_month2_matches(discard, CHOICES_A, "after discard and reseal")


func _test_full_storage_leaves_temp() -> void:
	var dir := _fresh_dir("full_storage")
	var io := FaultIOScript.new()
	var controller := _opened(dir, io)
	controller.apply_edits(CHOICES_A)
	io.full_storage = true
	io.fail_remove = true
	_check(not controller.seal(controller.get_seal_token()), "seal fails on full storage")
	_check_eq(controller.get_phase(), ControllerScript.Phase.SAVE_FAILED, "full storage -> save failed")
	_check_eq(controller.get_baseline().month, 1, "month 1 still shown")
	_check_eq(_temps(dir).size(), 1, "partial temp left behind")
	_check_eq(_finals(dir), [GEN0] as Array[String], "partial write never promoted")

	var restarted := _opened(dir)
	_check_eq(restarted.get_phase(), ControllerScript.Phase.READY, "restart after full storage")
	_check_eq(restarted.get_baseline().month, 1, "restart recovers previous generation")
	_check(_any_contains(restarted.get_diagnostics(), "incomplete temporary"), "ignored temp reported")
	_check(restarted.pending_changes().is_empty(), "restart cleared transient plan")
	_check(_seal_with(restarted, CHOICES_A), "seal after restart")
	_check_month2_matches(restarted, CHOICES_A, "after full-storage restart")


func _test_readback_faults() -> void:
	for fault in ["silent_truncate", "corrupt_temp_readback"]:
		var dir := _fresh_dir("readback_" + fault)
		var io := FaultIOScript.new()
		var controller := _opened(dir, io)
		controller.apply_edits(CHOICES_A)
		# The initial generation written by open() already used one rename.
		var renames_before := io.rename_calls
		io.set(fault, true)
		_check(not controller.seal(controller.get_seal_token()), "%s: seal fails" % fault)
		_check_eq(controller.get_phase(), ControllerScript.Phase.SAVE_FAILED, "%s: save failed" % fault)
		_check(_any_contains(controller.get_errors(), "read-back"), "%s: read-back mismatch reported" % fault)
		_check_eq(io.rename_calls - renames_before, 0, "%s: never promoted" % fault)
		_check_eq(_finals(dir), [GEN0] as Array[String], "%s: no final written" % fault)
		_check(_temps(dir).is_empty(), "%s: temp removed" % fault)
		io.set(fault, false)
		_check(controller.retry_save(), "%s: retry succeeds" % fault)
		_check_month2_matches(controller, CHOICES_A, "%s: after retry" % fault)


func _test_promotion_faults() -> void:
	# Rename refused: definitely not promoted.
	var dir := _fresh_dir("promotion_refused")
	var io := FaultIOScript.new()
	var controller := _opened(dir, io)
	controller.apply_edits(CHOICES_A)
	io.fail_rename = true
	_check(not controller.seal(controller.get_seal_token()), "rename failure: seal fails")
	_check_eq(controller.get_phase(), ControllerScript.Phase.SAVE_FAILED, "rename failure: definite save failure")
	_check(_temps(dir).is_empty() and _finals(dir) == ([GEN0] as Array[String]), "rename failure: nothing promoted, temp removed")
	io.fail_rename = false
	_check(controller.retry_save(), "rename failure: retry")
	_check_month2_matches(controller, CHOICES_A, "rename failure retry")

	# Rename happened, then storage errors: uncertain until reconciled.
	dir = _fresh_dir("promotion_uncertain")
	io = FaultIOScript.new()
	controller = _opened(dir, io)
	controller.apply_edits(CHOICES_A)
	io.rename_then_fail = true
	_check(not controller.seal(controller.get_seal_token()), "uncertain promotion: seal not reported committed")
	_check_eq(controller.get_phase(), ControllerScript.Phase.RECONCILE_REQUIRED, "uncertain promotion: reconcile required")
	_check_eq(controller.get_baseline().month, 1, "uncertain promotion: next month not shown")
	_check(not controller.seal(controller.get_seal_token()), "uncertain promotion: seal blocked")
	_check(not controller.retry_save(), "uncertain promotion: blind retry blocked")
	_check(not controller.apply_edits({"sample_a": 1}), "uncertain promotion: plan locked")
	_check(not controller.reconcile(), "reconcile while storage unreadable")
	_check_eq(controller.get_phase(), ControllerScript.Phase.RECONCILE_REQUIRED, "still reconcile required")
	io.rename_then_fail = false
	io.fail_reads = false
	_check(controller.reconcile(), "reconcile finds promoted generation")
	_check_month2_matches(controller, CHOICES_A, "after reconcile")
	_check_eq(_finals(dir), [GEN0, GEN1] as Array[String], "reconcile wrote nothing new")

	# Promoted, but final re-read failed once.
	dir = _fresh_dir("promotion_readback")
	io = FaultIOScript.new()
	controller = _opened(dir, io)
	controller.apply_edits(CHOICES_A)
	io.fail_final_readback_once = true
	_check(not controller.seal(controller.get_seal_token()), "final readback failure: not exposed")
	_check_eq(controller.get_phase(), ControllerScript.Phase.RECONCILE_REQUIRED, "final readback failure: reconcile required")
	_check(controller.reconcile(), "final readback failure: reconcile")
	_check_month2_matches(controller, CHOICES_A, "final readback reconcile")

	# Storage vanished during promotion and nothing was promoted: reconcile -> retry same result.
	dir = _fresh_dir("promotion_absent")
	io = FaultIOScript.new()
	controller = _opened(dir, io)
	controller.apply_edits(CHOICES_A)
	io.die_before_rename = true
	_check(not controller.seal(controller.get_seal_token()), "storage lost: seal fails")
	_check_eq(controller.get_phase(), ControllerScript.Phase.RECONCILE_REQUIRED, "storage lost: uncertain")
	io.die_before_rename = false
	io.dead = false
	_check(not controller.reconcile(), "reconcile finds nothing saved")
	_check_eq(controller.get_phase(), ControllerScript.Phase.SAVE_FAILED, "absent -> safe retry allowed")
	_check(controller.retry_save(), "retry writes the same resolution")
	_check_month2_matches(controller, CHOICES_A, "absent reconcile retry")
	_check_eq(_finals(dir), [GEN0, GEN1] as Array[String], "one final after retry")

	# Process killed right after promotion: restart shows the saved result, no reroll.
	dir = _fresh_dir("promotion_crash")
	io = FaultIOScript.new()
	controller = _opened(dir, io)
	controller.apply_edits(CHOICES_A)
	io.die_after_rename = true
	_check(not controller.seal(controller.get_seal_token()), "crash after promotion: not exposed in dying process")
	var restarted := _opened(dir)
	_check_month2_matches(restarted, CHOICES_A, "restart after promotion crash")


## Regression: an invisible run directory must never be read as "not saved".
func _test_reconcile_while_storage_unavailable() -> void:
	for fault in ["die_before_rename", "die_after_rename"]:
		var dir := _fresh_dir("reconcile_dead_" + fault)
		var io := FaultIOScript.new()
		var controller := _opened(dir, io)
		controller.apply_edits(CHOICES_A)
		io.set(fault, true)
		_check(not controller.seal(controller.get_seal_token()), "%s: seal not exposed" % fault)
		_check_eq(controller.get_phase(), ControllerScript.Phase.RECONCILE_REQUIRED, "%s: reconcile required" % fault)
		for attempt in 2:
			_check(not controller.reconcile(), "%s: reconcile while dead (%d)" % [fault, attempt])
			_check_eq(controller.get_phase(), ControllerScript.Phase.RECONCILE_REQUIRED, "%s: still reconcile required while dead (%d)" % [fault, attempt])
			_check(_any_contains(controller.get_errors(), "not visible"), "%s: unavailable storage reported (%d)" % [fault, attempt])
			_check(not controller.retry_save() and not controller.seal(controller.get_seal_token()), "%s: no retry or seal while dead (%d)" % [fault, attempt])
		_check_eq(controller.get_baseline().month, 1, "%s: next month not shown while dead" % fault)

		io.set(fault, false)
		io.dead = false
		if fault == "die_before_rename":
			_check(not controller.reconcile(), "%s: revived reconcile finds nothing saved" % fault)
			_check_eq(controller.get_phase(), ControllerScript.Phase.SAVE_FAILED, "%s: absent -> safe retry" % fault)
			_check(controller.retry_save(), "%s: retry writes the same resolution" % fault)
		else:
			_check(controller.reconcile(), "%s: revived reconcile matches promoted file" % fault)
		_check_month2_matches(controller, CHOICES_A, "%s: exact saved outcome after revive" % fault)
		_check_eq(_finals(dir), [GEN0, GEN1] as Array[String], "%s: exactly one generation 1 file" % fault)
		_check_month2_matches(_opened(dir), CHOICES_A, "%s: reopen shows the same saved result" % fault)


func _test_crash_before_promotion_restart() -> void:
	var dir := _fresh_dir("crash_before_promotion")
	var io := FaultIOScript.new()
	var controller := _opened(dir, io)
	controller.apply_edits(CHOICES_A)
	io.die_after_temp_write = true
	controller.seal(controller.get_seal_token())
	_check_eq(controller.get_baseline().month, 1, "dying process never shows month 2")
	var restarted := _opened(dir)
	_check_eq(restarted.get_phase(), ControllerScript.Phase.READY, "restart ready")
	_check_eq(restarted.get_baseline().generation, 0, "restart at previous generation")
	_check(_any_contains(restarted.get_diagnostics(), "incomplete temporary"), "orphan temp reported")
	_check(restarted.pending_changes().is_empty(), "unsealed plan discarded on restart")
	_check(_seal_with(restarted, CHOICES_A), "seal after restart")
	_check_month2_matches(restarted, CHOICES_A, "restart continuation")


# --- Corrupt / unsupported / ambiguous storage --------------------------------

func _test_corrupt_latest() -> void:
	var dir := _fresh_dir("corrupt_latest")
	var controller := _opened(dir)
	_seal_with(controller, CHOICES_B)
	var gen1_path := dir + "/" + GEN1
	var good := _read_raw(gen1_path)
	var corrupt := good.substr(0, good.length() / 2)
	_write_raw(gen1_path, corrupt)

	var restarted := _opened(dir)
	_check_eq(restarted.get_phase(), ControllerScript.Phase.READY, "corrupt latest: ready")
	_check_eq(restarted.get_baseline().generation, 0, "corrupt latest: previous valid generation")
	_check(_any_contains(restarted.get_diagnostics(), GEN1), "corrupt latest: visible diagnostic")
	_check(_seal_with(restarted, CHOICES_A), "corrupt latest: seal again")
	_check_eq(_finals(dir), [GEN0, GEN1_R1, GEN1] as Array[String], "corrupt destination not overwritten; suffix used")
	_check_eq(_read_raw(gen1_path), corrupt, "corrupt file left untouched")
	var again := _opened(dir)
	_check_month2_matches(again, CHOICES_A, "corrupt latest: suffixed generation recovered")

	# Digest tampering (valid JSON, edited value) is also ignored.
	var dir2 := _fresh_dir("tampered_latest")
	var c2 := _opened(dir2)
	_seal_with(c2, CHOICES_A)
	var tampered := _read_raw(dir2 + "/" + GEN1).replace("\"sample_a\":\"20\"", "\"sample_a\":\"21\"")
	_write_raw(dir2 + "/" + GEN1, tampered)
	var r2 := _opened(dir2)
	_check_eq(r2.get_baseline().generation, 0, "tampered latest ignored")
	_check(_any_contains(r2.get_diagnostics(), "digest mismatch"), "tampering reported as digest mismatch")


func _test_unsupported_fails_closed() -> void:
	for key in ["envelope", "schema", "rng"]:
		var dir := _fresh_dir("unsupported_" + key)
		var controller := _opened(dir)
		_seal_with(controller, CHOICES_A)
		var payload: Dictionary = JSON.parse_string(_read_raw(dir + "/" + GEN1))
		_write_raw(dir + "/" + GEN2, _unsupported_text(key, payload))
		var files_before := _finals(dir)
		var reopened := _controller(dir)
		_check(not reopened.open(), "unsupported %s: open fails" % key)
		_check_eq(reopened.get_phase(), ControllerScript.Phase.FAILED_CLOSED, "unsupported %s: fails closed" % key)
		_check(_any_contains(reopened.get_errors(), "unsupported"), "unsupported %s: reported" % key)
		_check(reopened.get_baseline() == null and not reopened.can_seal(), "unsupported %s: nothing playable" % key)
		_check(not reopened.apply_edits({"sample_a": 1}), "unsupported %s: no editing" % key)
		_check_eq(_finals(dir), files_before, "unsupported %s: no files written" % key)


## A future-version file derived from a valid generation payload.
func _unsupported_text(kind: String, payload: Dictionary) -> String:
	if kind == "envelope":
		return JSON.stringify({"format": EnvelopeScript.FORMAT, "envelope_version": "2", "anything": "x"})
	if kind == "schema":
		payload["state"]["schema_version"] = "2"
	else:
		payload["state"]["rng"]["version"] = "2"
	return EnvelopeScript.seal_payload(payload)


func _test_invalid_or_incomplete_storage() -> void:
	var dir := _fresh_dir("all_invalid")
	_write_raw(dir + "/" + GEN0, "{garbage")
	var controller := _controller(dir)
	_check(not controller.open(), "all invalid: open fails")
	_check_eq(controller.get_phase(), ControllerScript.Phase.FAILED_CLOSED, "all invalid: fails closed")
	_check(_any_contains(controller.get_errors(), "refusing to start a new run"), "all invalid: no silent reset")
	_check_eq(_finals(dir), [GEN0] as Array[String], "all invalid: nothing written")

	dir = _fresh_dir("temp_only_later")
	_write_raw(dir + "/gen_00000000000000000003.1_1.tmp", "partial")
	controller = _controller(dir)
	_check(not controller.open(), "temp of later generation only: open fails")
	_check_eq(controller.get_phase(), ControllerScript.Phase.FAILED_CLOSED, "temp of later generation only: fails closed")
	_check(_finals(dir).is_empty(), "temp of later generation only: no new run")

	dir = _fresh_dir("unknown_only")
	_write_raw(dir + "/notes.txt", "not a generation")
	controller = _controller(dir)
	_check(not controller.open(), "unrecognised files only: open fails")
	_check_eq(controller.get_phase(), ControllerScript.Phase.FAILED_CLOSED, "unrecognised files only: fails closed")
	_check(_any_contains(controller.get_errors(), "unrecognised files"), "unrecognised files only: reported")
	_check(_any_contains(controller.get_diagnostics(), "notes.txt"), "unrecognised file named in diagnostics")
	_check(_finals(dir).is_empty() and _temps(dir).is_empty(), "unrecognised files only: no new run written")

	dir = _fresh_dir("temp_only_initial")
	_write_raw(dir + "/gen_00000000000000000000.1_1.tmp", "partial")
	controller = _controller(dir)
	_check(controller.open(), "interrupted initial creation: new run allowed")
	_check(_any_contains(controller.get_diagnostics(), "incomplete temporary"), "interrupted initial creation: reported")

	dir = _fresh_dir("unreadable")
	var io := FaultIOScript.new()
	_opened(dir, io)
	io.fail_reads = true
	controller = _controller(dir, io)
	_check(not controller.open(), "unreadable storage: open fails")
	_check(_any_contains(controller.get_errors(), "cannot read"), "unreadable storage: storage error reported")
	io.fail_reads = false
	io.fail_list = true
	controller = _controller(dir, io)
	_check(not controller.open() and _any_contains(controller.get_errors(), "cannot list"), "unlistable storage reported")


func _test_ambiguous_generations() -> void:
	var dir := _fresh_dir("ambiguous")
	var controller := _opened(dir)
	_seal_with(controller, CHOICES_A)
	var other := _pure_resolve(MonthStateScript.make_fixture(), CHOICES_B)
	var errors: Array[String] = []
	var other_text := EnvelopeScript.encode(other["state"], other["outcome"], errors)
	_check(not other_text.is_empty(), "alternative generation encodes")

	var store := StoreScript.new(dir)
	var conflict := store.write_generation(other["state"], other["outcome"])
	_check_eq(conflict.status, WriteResultScript.Status.CONFLICT, "store refuses a different result for a saved generation")
	_check_eq(_finals(dir), [GEN0, GEN1] as Array[String], "conflicting write created no file")
	var same := store.write_generation(controller.get_baseline(), controller.get_last_outcome())
	_check(same.is_committed() and _finals(dir).size() == 2, "rewriting identical generation is idempotent")

	_write_raw(dir + "/" + GEN1_R1, other_text)
	var reopened := _controller(dir)
	_check(not reopened.open(), "conflicting same generation: open fails")
	_check_eq(reopened.get_phase(), ControllerScript.Phase.FAILED_CLOSED, "conflicting same generation: fails closed")
	_check(_any_contains(reopened.get_errors(), "conflicting"), "conflict reported")

	var dup_dir := _fresh_dir("duplicate")
	var dup := _opened(dup_dir)
	_seal_with(dup, CHOICES_A)
	_write_raw(dup_dir + "/" + GEN1_R1, _read_raw(dup_dir + "/" + GEN1))
	var dup_reopened := _opened(dup_dir)
	_check_month2_matches(dup_reopened, CHOICES_A, "identical duplicate accepted")
	_check(_any_contains(dup_reopened.get_diagnostics(), "identical duplicate"), "duplicate reported")

	var mixed_dir := _fresh_dir("mixed_runs")
	_opened(mixed_dir)
	var foreign := MonthStateScript.make_fixture()
	foreign.run_id = "other-run-0002"
	var foreign_next := _pure_resolve(foreign, CHOICES_A)
	var foreign_text := EnvelopeScript.encode(foreign_next["state"], foreign_next["outcome"], errors)
	_write_raw(mixed_dir + "/" + GEN1, foreign_text)
	var mixed := _controller(mixed_dir)
	_check(not mixed.open() and _any_contains(mixed.get_errors(), "different runs"), "mixed runs fail closed")


func _test_malformed_outcome() -> void:
	var dir := _fresh_dir("malformed_outcome")
	var controller := _opened(dir)
	_seal_with(controller, CHOICES_A)
	var good_text := _read_raw(dir + "/" + GEN1)
	_check(EnvelopeScript.decode(good_text).is_valid(), "saved generation decodes")
	var gen0_text := _read_raw(dir + "/" + GEN0)

	for label in MUTATIONS:
		var payload: Dictionary = JSON.parse_string(good_text)
		_mutate(label, payload)
		var envelope := EnvelopeScript.decode(EnvelopeScript.seal_payload(payload))
		_check_eq(envelope.get_status(), EnvelopeScript.Status.CORRUPT, "decode rejects sealed file with " + label)

	var gen0_payload: Dictionary = JSON.parse_string(gen0_text)
	gen0_payload["outcome"] = (JSON.parse_string(good_text) as Dictionary)["outcome"]
	_check_eq(EnvelopeScript.decode(EnvelopeScript.seal_payload(gen0_payload)).get_status(), EnvelopeScript.Status.CORRUPT, "decode rejects outcome on generation 0")

	# Malformed sealed latest is ignored in favour of the previous generation.
	var bad: Dictionary = JSON.parse_string(good_text)
	bad["outcome"]["roll_sum"] = "999"
	_write_raw(dir + "/" + GEN1, EnvelopeScript.seal_payload(bad))
	var reopened := _opened(dir)
	_check_eq(reopened.get_baseline().generation, 0, "malformed outcome file ignored")
	_check(_any_contains(reopened.get_diagnostics(), "roll_sum"), "malformed outcome diagnosed")

	# The store refuses to write malformed outcomes at all.
	var store_dir := _fresh_dir("malformed_write")
	var store := StoreScript.new(store_dir)
	store.write_generation(MonthStateScript.make_fixture(), {})
	var next := _pure_resolve(MonthStateScript.make_fixture(), CHOICES_A)
	var good_outcome: Dictionary = next["outcome"]
	var bad_outcomes := []
	var o := good_outcome.duplicate(true)
	o["roll_sum"] = 999
	bad_outcomes.append(o)
	o = good_outcome.duplicate(true)
	o["roll_sum"] = 13.0
	bad_outcomes.append(o)
	o = good_outcome.duplicate(true)
	o.erase("changes")
	bad_outcomes.append(o)
	bad_outcomes.append({})
	for bad_outcome in bad_outcomes:
		var result := store.write_generation(next["state"], bad_outcome)
		_check(not result.is_committed() and not result.errors.is_empty(), "store rejects malformed outcome %s" % [bad_outcome.keys()])
	_check_eq(_files(store_dir, ""), [GEN0] as Array[String], "malformed outcomes wrote no files")
	_check(store.write_generation(next["state"], good_outcome).is_committed(), "valid outcome still writes")


const MUTATIONS := [
	"roll_sum mismatch", "roll out of range", "numeric roll_sum", "missing outcome key",
	"extra outcome key", "null outcome", "draws_used too small", "wrong to_month",
	"change order", "change to mismatch", "header month", "state month",
	"numeric state value", "fixture bounds",
]


## Applies one semantic corruption to a parsed generation payload (resealed by
## the caller so only content validation can catch it).
func _mutate(label: String, d: Dictionary) -> void:
	var outcome: Dictionary = d["outcome"]
	var values: Dictionary = d["state"]["fixture_values"]
	match label:
		"roll_sum mismatch":
			outcome["roll_sum"] = "999"
		"roll out of range":
			outcome["rolls"][0] = "7"
		"numeric roll_sum":
			outcome["roll_sum"] = 13
		"missing outcome key":
			outcome.erase("draws_used")
		"extra outcome key":
			outcome["note"] = "x"
		"null outcome":
			d["outcome"] = null
		"draws_used too small":
			outcome["draws_used"] = "0"
		"wrong to_month":
			outcome["to_month"] = "3"
		"change order":
			(outcome["changes"] as Array).reverse()
		"change to mismatch":
			outcome["changes"][0]["to"] = "21"
		"header month":
			d["month"] = "5"
		"state month":
			d["state"]["month"] = "3"
		"numeric state value":
			values["sample_a"] = 20
		"fixture bounds":
			values["sample_a"] = "500"


func _test_wide_integer_roundtrip() -> void:
	var dir := _fresh_dir("wide_integer")
	var initial := MonthStateScript.make_fixture()
	initial.fixture_values["sample_wide"] = INT64_MAX - 100
	var store := StoreScript.new(dir)
	_check(store.write_generation(initial, {}).is_committed(), "custom initial generation written")
	var controller := _opened(dir)
	_check_eq(controller.get_baseline().fixture_values["sample_wide"], INT64_MAX - 100, "wide value exact after load")
	_check(_seal_with(controller, _choices(10, 0, 0)), "seal with wide value")
	_check_eq(controller.get_baseline().fixture_values["sample_wide"], 9223372036854775717, "wide value exact after resolve")
	var text := _read_raw(dir + "/" + GEN1)
	_check(text.contains("\"sample_wide\":\"9223372036854775717\""), "wide state value stored as exact string")
	_check(text.contains("\"from\":\"9223372036854775707\""), "wide outcome value stored as exact string")
	var reopened := _opened(dir)
	_check_eq(reopened.get_baseline().fixture_values["sample_wide"], 9223372036854775717, "wide value exact after reopen")
	var change := {}
	for item in reopened.get_last_outcome()["changes"]:
		if item["id"] == "sample_wide":
			change = item
	_check_eq(change, {"id": "sample_wide", "from": INT64_MAX - 100, "to": 9223372036854775717}, "wide outcome change exact after reopen")
	_check(not _seal_with(reopened, _choices(100, 0, 0)), "overflowing month rejected")
	_check_eq(reopened.get_phase(), ControllerScript.Phase.READY, "overflow rejection keeps month playable")
	_check_eq(_finals(dir).size(), 2, "overflow rejection writes nothing")


# --- Restart continuation -------------------------------------------------------

func _test_restart_continuation_100_months() -> void:
	var dir := _fresh_dir("continuation")
	var pure: Array = [MonthStateScript.make_fixture()]
	for month in range(1, 101):
		pure.append(_pure_resolve(pure[month - 1], _choices_for_month(month))["state"])

	var controller := _opened(dir)
	var all_ok := true
	for month in range(1, 101):
		if month % 7 == 0:
			controller = _opened(dir)
		if controller.get_baseline().month != month or not _seal_with(controller, _choices_for_month(month)):
			all_ok = false
			printerr("continuation failed at month %d: " % month, controller.get_errors())
			break
	_check(all_ok, "100 months sealed through controller with restarts")
	var final_state := _opened(dir).get_baseline()
	_check_eq(final_state.month, 101, "continuation reached month 101")
	_check_eq(final_state.to_json_text().sha256_text(), REPLAY_100_SHA256, "restart continuation matches pinned golden digest")

	var finals := _finals(dir)
	_check_eq(finals.size(), 101, "every generation retained")
	var history_ok := true
	for generation in range(0, 101):
		var envelope := EnvelopeScript.decode(_read_raw(dir + "/" + StoreScript.final_name(generation)))
		if not envelope.is_valid() or not envelope.get_state().equals(pure[generation]):
			history_ok = false
			printerr("generation %d differs from uninterrupted replay" % generation)
	_check(history_ok, "every saved generation equals the uninterrupted replay")

	var newest := dir + "/" + StoreScript.final_name(100)
	_write_raw(newest, "corrupted")
	var fallback := _opened(dir)
	_check_eq(fallback.get_baseline().generation, 99, "previous generation available when newest is corrupt")
	_check(fallback.get_baseline().equals(pure[99]), "previous generation equals uninterrupted replay")
	_check(_seal_with(fallback, _choices_for_month(100)), "re-seal month 100 from previous generation")
	_check_eq(fallback.get_baseline().to_json_text().sha256_text(), REPLAY_100_SHA256, "re-sealed month matches pinned digest")
	_check(FileAccess.file_exists(dir + "/gen_00000000000000000100.r1.tgsave"), "re-seal used an unused suffixed name")
