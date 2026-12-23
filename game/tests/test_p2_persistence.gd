extends SceneTree
## Headless P2 persistence + controller tests: P2 envelope, shared generation
## store/transaction with the P2 codec, P1 save isolation, fault injection,
## seal-once regressions, cold reopen and the golden 100-month replay.
##
##   godot --headless --path . --script res://tests/test_p2_persistence.gd
##
## Uses throwaway directories under user://p2_tests/ (recreated per test) and
## the test-only tests/fault_storage_io.gd. The real P1 directory
## user://towngame/active_run is only ever handed to a P2 controller with an IO
## that denies every operation, proving the refusal happens before any access.
## Exit code 0 when every check passes, 1 otherwise.

const StateScript := preload("res://domain/p2_month_state.gd")
const RulesScript := preload("res://domain/p2_rules.gd")
const WireScript := preload("res://domain/p2_wire.gd")
const PlanScript := preload("res://domain/p2_plan.gd")
const ResolverScript := preload("res://domain/p2_resolver.gd")
const EnvelopeScript := preload("res://persistence/p2_generation_envelope.gd")
const CodecScript := preload("res://persistence/p2_generation_codec.gd")
const P1EnvelopeScript := preload("res://persistence/generation_envelope.gd")
const P1MonthStateScript := preload("res://domain/month_state.gd")
const StoreScript := preload("res://persistence/generation_store.gd")
const WriteResultScript := preload("res://persistence/write_result.gd")
const ControllerScript := preload("res://app/p2_month_controller.gd")
const RunTransactionScript := preload("res://app/run_transaction.gd")
const P1ControllerScript := preload("res://app/month_controller.gd")
const P1ReplayScript := preload("res://app/replay_diagnostic.gd")
const ReplayScript := preload("res://app/p2_replay_diagnostic.gd")
const FaultIOScript := preload("res://tests/fault_storage_io.gd")

const TEST_ROOT := "user://p2_tests"
const GEN0 := "gen_00000000000000000000.tgsave"
const GEN1 := "gen_00000000000000000001.tgsave"
const GEN1_R1 := "gen_00000000000000000001.r1.tgsave"
const GEN2 := "gen_00000000000000000002.tgsave"

const CHOICES_A := {
	"claim_a_amount": 5, "claim_a_priority": "high", "claim_a_resource": "wood",
	"claim_b_amount": 3, "claim_b_priority": "normal", "claim_b_resource": "stone",
}
const CHOICES_B := {
	"claim_a_amount": 9, "claim_a_priority": "low", "claim_a_resource": "food", "claim_a_reserve": true,
}

var _checks := 0
var _failures := 0


## Records every path it is asked about; behaves like the real file system.
class RecordingIO extends "res://persistence/storage_io.gd":
	var paths: Array[String] = []

	func dir_exists(path: String) -> bool:
		paths.append(path)
		return super.dir_exists(path)

	func ensure_dir(path: String) -> Error:
		paths.append(path)
		return super.ensure_dir(path)

	func list_files(path: String) -> Dictionary:
		paths.append(path)
		return super.list_files(path)

	func file_exists(path: String) -> bool:
		paths.append(path)
		return super.file_exists(path)

	func write_new_file(path: String, text: String) -> Error:
		paths.append(path)
		return super.write_new_file(path, text)

	func read_text(path: String, max_bytes: int) -> Dictionary:
		paths.append(path)
		return super.read_text(path, max_bytes)

	func rename_no_replace(from: String, to: String) -> Error:
		paths.append(from)
		paths.append(to)
		return super.rename_no_replace(from, to)

	func remove_file(path: String) -> Error:
		paths.append(path)
		return super.remove_file(path)


## Records and refuses every operation without touching the file system.
class DenyIO extends "res://persistence/storage_io.gd":
	var paths: Array[String] = []

	func dir_exists(path: String) -> bool:
		paths.append(path)
		return false

	func ensure_dir(path: String) -> Error:
		paths.append(path)
		return ERR_UNAVAILABLE

	func list_files(path: String) -> Dictionary:
		paths.append(path)
		return {"error": ERR_UNAVAILABLE, "files": PackedStringArray()}

	func file_exists(path: String) -> bool:
		paths.append(path)
		return false

	func write_new_file(path: String, _text: String) -> Error:
		paths.append(path)
		return ERR_UNAVAILABLE

	func read_text(path: String, _max_bytes: int) -> Dictionary:
		paths.append(path)
		return {"error": ERR_UNAVAILABLE, "text": ""}

	func rename_no_replace(from: String, _to: String) -> Error:
		paths.append(from)
		return ERR_UNAVAILABLE

	func remove_file(path: String) -> Error:
		paths.append(path)
		return ERR_UNAVAILABLE


## Fault IO whose temp read-back corruption alters P2 text (the P1 fault
## rewrites "sample", which P2 files do not contain).
class P2FaultIO extends "res://tests/fault_storage_io.gd":
	var corrupt_p2_temp_readback := false

	func read_text(path: String, max_bytes: int) -> Dictionary:
		var result := super.read_text(path, max_bytes)
		if corrupt_p2_temp_readback and path.ends_with(".tmp") and result["error"] == OK:
			result["text"] = (result["text"] as String).replace("wood", "Wood")
		return result


func _initialize() -> void:
	_test_new_run_and_reopen()
	_test_storage_isolation()
	_test_plan_forecast_and_override_controls()
	_test_seal_once_and_stale_token()
	_test_override_resets_after_seal_and_reopen()
	_test_reentrant_seal_is_busy()
	_test_write_failure_retry_and_discard()
	_test_readback_faults()
	_test_promotion_faults()
	_test_crash_before_promotion_restart()
	_test_corrupt_and_malformed()
	_test_unsupported_fails_closed()
	_test_conflicting_generations()
	_test_stock_limit_rejection()
	_test_restart_continuation_and_golden()
	_remove_tree(TEST_ROOT)
	print("test_p2_persistence: %d checks, %d failures" % [_checks, _failures])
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


func _controller(dir: String, io: StorageIO = null) -> ControllerScript:
	return ControllerScript.new(dir, io)


func _opened(dir: String, io: StorageIO = null) -> ControllerScript:
	var controller := _controller(dir, io)
	if not controller.open():
		printerr("open failed: ", controller.get_errors())
	return controller


func _outcome_text(outcome: Dictionary) -> String:
	if outcome.is_empty():
		return ""
	var errors: Array[String] = []
	return JSON.stringify(WireScript.to_wire(outcome, RulesScript.outcome_schema(), "outcome", errors), "", true)


## Pure (storage-free) resolution of one month from baseline with edits.
func _pure_resolve(baseline: StateScript, edits: Dictionary) -> Dictionary:
	var errors: Array[String] = []
	var plan := PlanScript.from_baseline(baseline, errors)
	plan.apply_edits(edits, errors)
	var resolution := ResolverScript.resolve(baseline, plan.freeze())
	return {"state": resolution.get_state(), "outcome": resolution.get_outcome()}


func _seal_with(controller: ControllerScript, edits: Dictionary) -> bool:
	controller.apply_edits(edits)
	return controller.seal(controller.get_seal_token())


func _check_month2_matches(controller: ControllerScript, edits: Dictionary, label: String) -> void:
	var expected := _pure_resolve(StateScript.make_fixture(), edits)
	_check_eq(controller.get_phase(), ControllerScript.Phase.READY, label + ": ready")
	var baseline := controller.get_baseline()
	_check(baseline != null and baseline.equals(expected["state"]), label + ": state equals uninterrupted resolution")
	_check_eq(_outcome_text(controller.get_last_outcome()), _outcome_text(expected["outcome"]), label + ": outcome equals uninterrupted resolution")


# --- New run / isolation ------------------------------------------------------

func _test_new_run_and_reopen() -> void:
	_check_eq(ControllerScript.Phase.keys(), RunTransactionScript.Phase.keys(), "P2 phases mirror RunTransaction")
	_check_eq(ControllerScript.Phase.values(), RunTransactionScript.Phase.values(), "P2 phase values mirror RunTransaction")
	_check_eq(P1ControllerScript.Phase.values(), RunTransactionScript.Phase.values(), "P1 phase values mirror RunTransaction")
	var dir := _fresh_dir("new_run")
	_remove_tree(dir)
	var controller := _controller(dir)
	_check(controller.open(), "open on missing directory creates new P2 run")
	_check_eq(controller.get_phase(), ControllerScript.Phase.READY, "new run ready")
	_check(controller.get_baseline().equals(StateScript.make_fixture()), "new run baseline is the P2 fixture")
	_check_eq(controller.get_seal_token(), 0, "initial seal token")
	_check(controller.get_last_outcome().is_empty(), "initial generation has no outcome")
	_check_eq(_finals(dir), [GEN0] as Array[String], "initial generation file written")
	_check(_temps(dir).is_empty(), "no temp left after initial write")
	var text := _read_raw(dir + "/" + GEN0)
	_check(text.contains("\"envelope_version\":\"2\"") and text.contains("\"run_kind\":\"p2_resources\""), "P2 file carries envelope version 2 and run kind")
	_check(EnvelopeScript.decode(text).is_valid(), "initial file decodes as P2")
	_check(P1EnvelopeScript.decode(text).is_unsupported(), "P1 decoder classifies a P2 file as unsupported")

	var reopened := _opened(dir)
	_check(reopened.get_baseline().equals(controller.get_baseline()), "reopen loads existing P2 run")
	_check_eq(_finals(dir), [GEN0] as Array[String], "reopen does not create a new run")


func _test_storage_isolation() -> void:
	_check(ControllerScript.DEFAULT_DIRECTORY != StoreScript.DEFAULT_DIRECTORY, "P2 default directory differs from P1")
	_check_eq(ControllerScript.new().get_directory(), "user://towngame/p2_active_run", "P2 default directory")
	_check(ControllerScript.is_allowed_directory(ControllerScript.DEFAULT_DIRECTORY), "P2 default directory allowed")
	for bad in [StoreScript.DEFAULT_DIRECTORY, StoreScript.DEFAULT_DIRECTORY + "/", StoreScript.DEFAULT_DIRECTORY + "/inner",
			"user://towngame", "user://TownGame/Active_Run", "user://towngame/./active_run", "user://", ""]:
		_check(not ControllerScript.is_allowed_directory(bad), "P2 refuses directory '%s'" % bad)

	var deny := DenyIO.new()
	var refused := ControllerScript.new(StoreScript.DEFAULT_DIRECTORY, deny)
	_check(not refused.open(), "P2 controller on the P1 directory does not open")
	_check_eq(refused.get_phase(), ControllerScript.Phase.FAILED_CLOSED, "P1 directory refusal fails closed")
	_check(_any_contains(refused.get_errors(), "P1 save location"), "P1 directory refusal reported")
	_check(deny.paths.is_empty(), "P1 directory refusal performs no storage access")
	_check(refused.get_baseline() == null and not refused.can_seal() and not refused.apply_edits({"claim_a_amount": 1}), "refused run is not playable")

	# A P1 run next to a P2 run: the P2 run only touches its own directory.
	var p1_dir := _fresh_dir("isolation_p1")
	var p1 := P1ControllerScript.new(StoreScript.new(p1_dir))
	p1.open()
	p1.apply_edits({"sample_a": 20})
	_check(p1.seal(p1.get_seal_token()), "P1 run sealed before P2 activity")
	var p1_names := _finals(p1_dir)
	var p1_texts: Array[String] = []
	for name in p1_names:
		p1_texts.append(_read_raw(p1_dir + "/" + name))

	var p2_dir := _fresh_dir("isolation_p2")
	var io := RecordingIO.new()
	var p2 := _opened(p2_dir, io)
	_check(_seal_with(p2, CHOICES_A), "P2 run seals")
	_opened(p2_dir, io)
	var outside: Array[String] = []
	for path in io.paths:
		if path != p2_dir and not path.begins_with(p2_dir + "/"):
			outside.append(path)
	_check(not io.paths.is_empty() and outside.is_empty(), "P2 startup/seal/reopen access only the P2 directory %s" % [outside])
	_check_eq(_finals(p1_dir), p1_names, "P1 files unchanged by P2")
	var same_texts := true
	for i in p1_names.size():
		same_texts = same_texts and _read_raw(p1_dir + "/" + p1_names[i]) == p1_texts[i]
	_check(same_texts, "P1 file contents unchanged by P2")
	var p1_again := P1ControllerScript.new(StoreScript.new(p1_dir))
	_check(p1_again.open() and p1_again.get_baseline().month == 2, "P1 run still reopens at its own month")

	# P1 file placed in a P2 directory: fail closed, never migrated or reset.
	var cross := _fresh_dir("p1_file_in_p2")
	_write_raw(cross + "/" + GEN0, p1_texts[0])
	var foreign := _controller(cross)
	_check(not foreign.open(), "P2 open fails on a P1 generation file")
	_check_eq(foreign.get_phase(), ControllerScript.Phase.FAILED_CLOSED, "P1 file in P2 directory fails closed")
	_check(_any_contains(foreign.get_errors(), "P1 generation file"), "P1 file reported, not migrated")
	_check_eq(_finals(cross), [GEN0] as Array[String], "no P2 run created over a P1 file")
	_check_eq(_read_raw(cross + "/" + GEN0), p1_texts[0], "P1 file left untouched")

	# P2 file placed in a P1 directory: P1 fails closed too.
	var cross_p1 := _fresh_dir("p2_file_in_p1")
	_write_raw(cross_p1 + "/" + GEN0, _read_raw(p2_dir + "/" + GEN0))
	var p1_foreign := P1ControllerScript.new(StoreScript.new(cross_p1))
	_check(not p1_foreign.open() and _any_contains(p1_foreign.get_errors(), "unsupported"), "P1 open fails closed on a P2 file")

	# Mixed P2 directory: valid P2 generations plus a P1 file.
	var mixed := _fresh_dir("mixed_kinds")
	_seal_with(_opened(mixed), CHOICES_A)
	_write_raw(mixed + "/" + GEN2, p1_texts[1])
	var mixed_controller := _controller(mixed)
	_check(not mixed_controller.open() and mixed_controller.get_phase() == ControllerScript.Phase.FAILED_CLOSED, "P1 file among P2 generations fails closed")


# --- Plan / seal --------------------------------------------------------------

func _test_plan_forecast_and_override_controls() -> void:
	var dir := _fresh_dir("plan_forecast")
	var io := FaultIOScript.new()
	var controller := _opened(dir, io)
	var before := controller.get_baseline().to_json_text()
	_check(controller.set_claim("claim_a", "wood", 5, "normal"), "set_claim")
	_check(controller.set_override("claim_a", true), "set_override")
	_check(controller.has_override(), "override visible")
	_check_eq(controller.pending_changes(), [
		{"id": "claim_a_amount", "from": 0, "to": 5},
		{"id": "claim_a_reserve", "from": false, "to": true},
	], "pending changes are the net planned edits")
	var forecast := controller.get_forecast()
	_check(forecast.is_ok(), "controller forecast ok")
	_check(controller.get_forecast().equals(forecast), "repeated controller forecast identical")
	_check_eq(controller.get_baseline().to_json_text(), before, "planning leaves baseline unchanged")
	var copy := controller.get_baseline()
	copy.stocks["wood"] = 0
	_check_eq(controller.get_baseline().to_json_text(), before, "returned baseline is a copy")
	_check(not controller.set_claim("claim_a", "iron", 5, "normal") and not controller.get_errors().is_empty(), "invalid claim rejected with error")
	_check(not controller.set_claim("claim_z", "wood", 5, "normal"), "unknown claim rejected")
	_check(not controller.apply_edits({"wood": 100}), "stocks are not editable")
	_check(controller.restore_default_protection() and not controller.has_override(), "default protection restored")
	_check(controller.undo() and controller.has_override(), "undo restores the override")
	_check(not controller.reset_subpage("nope"), "unknown subpage rejected")
	_check(controller.reset_all() and controller.pending_changes().is_empty(), "reset all clears pending")
	_check_eq(io.write_calls, 1, "planning performs no writes")
	_check_eq(_finals(dir), [GEN0] as Array[String], "planning writes no generation")

	controller.apply_edits(CHOICES_A)
	var planned := controller.get_forecast()
	_check(controller.seal(controller.get_seal_token()), "seal after forecast")
	_check_eq(RulesScript.allocation_text(controller.get_last_outcome()["allocation"]), RulesScript.allocation_text(planned.get_allocation()), "sealed allocation equals forecast")
	_check_eq(controller.get_baseline().stocks["wood"], planned.get_closing_stocks()["wood"], "sealed wood equals forecast")

	controller.set_claim("claim_b", "coin", 2, "low")
	var reopened := _opened(dir)
	_check(reopened.pending_changes().is_empty(), "reopen discards provisional plan")


func _test_seal_once_and_stale_token() -> void:
	var dir := _fresh_dir("seal_once")
	var controller := _opened(dir)
	var token := controller.get_seal_token()
	controller.apply_edits(CHOICES_A)
	_check(controller.seal(token), "seal commits")
	_check_month2_matches(controller, CHOICES_A, "after seal")
	_check_eq([controller.get_baseline().month, controller.get_baseline().generation, controller.get_seal_token()], [2, 1, 1], "one month advanced")
	_check(controller.pending_changes().is_empty(), "next plan starts clean")
	_check_eq(controller.get_plan_values()["claim_a_amount"], 5, "claims carried into next plan")

	_check(not controller.seal(token), "repeated tap with stale token rejected")
	_check(_any_contains(controller.get_errors(), "stale"), "stale token reported")
	_check(not controller.seal(token), "second stale tap rejected")
	_check_eq(controller.get_baseline().month, 2, "stale taps do not advance")
	_check_eq(_finals(dir), [GEN0, GEN1] as Array[String], "exactly one new generation file")
	var wood: int = controller.get_baseline().stocks["wood"]
	_check_eq(_opened(dir).get_baseline().stocks["wood"], wood, "no double debit after double seal")
	_check_month2_matches(_opened(dir), CHOICES_A, "cold reopen")


func _test_override_resets_after_seal_and_reopen() -> void:
	var dir := _fresh_dir("override_reset")
	var controller := _opened(dir)
	controller.set_override("claim_a", true)
	var restarted := _opened(dir)
	_check(not restarted.has_override(), "unsealed override discarded on reopen")
	_check(_seal_with(restarted, CHOICES_B), "seal with override")
	_check_eq(restarted.get_last_outcome()["allocation"]["override_claims"], ["claim_a"], "override applied in the sealed month")
	_check(not restarted.has_override(), "override reset after sealing")
	_check(restarted.pending_changes().is_empty(), "next month has no inherited override")
	var cold := _opened(dir)
	_check(not cold.has_override(), "override not inherited after cold reopen")
	_check_eq(cold.get_plan_values()["claim_a_resource"], "food", "claim settings persisted across reopen")
	_check_month2_matches(cold, CHOICES_B, "override month after reopen")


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
		inner.append(controller.apply_edits({"claim_a_amount": 1}))
		inner.append(controller.set_override("claim_a", true))
		inner.append(controller.reset_all())
		inner.append(controller.retry_save())
		inner.append(controller.reconcile())
	_check(controller.seal(token), "outer seal commits")
	io.before_write = Callable()
	_check_eq(inner, [true, false, false, false, false, false, false], "reentrant commands rejected while busy")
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
	_check(controller.get_baseline().equals(before), "previous baseline still shown")
	_check(not controller.can_seal() and not controller.seal(controller.get_seal_token()), "no new seal while save failed")
	_check(not controller.apply_edits({"claim_a_amount": 1}), "plan locked while save failed")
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
	io2.full_storage = true
	io2.fail_remove = true
	discard.seal(discard.get_seal_token())
	_check_eq(_temps(dir2).size(), 1, "full storage leaves a partial temp")
	io2.full_storage = false
	io2.fail_remove = false
	_check(discard.discard_failed_save(), "discard definite failure")
	_check(discard.seal(discard.get_seal_token()), "seal again after discard")
	_check_month2_matches(discard, CHOICES_A, "after discard and reseal")
	var restarted := _opened(dir2)
	_check(_any_contains(restarted.get_diagnostics(), "incomplete temporary"), "partial temp ignored with diagnostic")
	_check_month2_matches(restarted, CHOICES_A, "restart after full storage")


func _test_readback_faults() -> void:
	for fault in ["silent_truncate", "corrupt_p2_temp_readback"]:
		var dir := _fresh_dir("readback_" + fault)
		var io := P2FaultIO.new()
		var controller := _opened(dir, io)
		controller.apply_edits(CHOICES_A)
		var renames_before := io.rename_calls
		io.set(fault, true)
		_check(not controller.seal(controller.get_seal_token()), "%s: seal fails" % fault)
		_check_eq(controller.get_phase(), ControllerScript.Phase.SAVE_FAILED, "%s: save failed" % fault)
		_check(_any_contains(controller.get_errors(), "read-back"), "%s: read-back mismatch reported" % fault)
		_check_eq(io.rename_calls - renames_before, 0, "%s: never promoted" % fault)
		_check_eq(_finals(dir), [GEN0] as Array[String], "%s: no final written" % fault)
		io.set(fault, false)
		_check(controller.retry_save(), "%s: retry succeeds" % fault)
		_check_month2_matches(controller, CHOICES_A, "%s: after retry" % fault)


func _test_promotion_faults() -> void:
	var dir := _fresh_dir("promotion_uncertain")
	var io := FaultIOScript.new()
	var controller := _opened(dir, io)
	controller.apply_edits(CHOICES_A)
	io.rename_then_fail = true
	_check(not controller.seal(controller.get_seal_token()), "uncertain promotion: not reported committed")
	_check_eq(controller.get_phase(), ControllerScript.Phase.RECONCILE_REQUIRED, "uncertain promotion: reconcile required")
	_check_eq(controller.get_baseline().month, 1, "uncertain promotion: next month not shown")
	_check(not controller.seal(controller.get_seal_token()) and not controller.retry_save(), "uncertain promotion: seal and blind retry blocked")
	_check(not controller.reconcile(), "reconcile while storage unreadable")
	io.rename_then_fail = false
	io.fail_reads = false
	_check(controller.reconcile(), "reconcile finds promoted generation")
	_check_month2_matches(controller, CHOICES_A, "after reconcile")
	_check_eq(_finals(dir), [GEN0, GEN1] as Array[String], "reconcile wrote nothing new")

	dir = _fresh_dir("promotion_absent")
	io = FaultIOScript.new()
	controller = _opened(dir, io)
	controller.apply_edits(CHOICES_A)
	io.die_before_rename = true
	_check(not controller.seal(controller.get_seal_token()), "storage lost: seal fails")
	_check_eq(controller.get_phase(), ControllerScript.Phase.RECONCILE_REQUIRED, "storage lost: uncertain")
	_check(not controller.reconcile() and _any_contains(controller.get_errors(), "not visible"), "dead storage is never read as not saved")
	io.die_before_rename = false
	io.dead = false
	_check(not controller.reconcile(), "revived reconcile finds nothing saved")
	_check_eq(controller.get_phase(), ControllerScript.Phase.SAVE_FAILED, "absent -> safe retry allowed")
	_check(controller.retry_save(), "retry writes the same resolution")
	_check_month2_matches(controller, CHOICES_A, "absent reconcile retry")
	_check_eq(_finals(dir), [GEN0, GEN1] as Array[String], "one final after retry")

	dir = _fresh_dir("promotion_crash")
	io = FaultIOScript.new()
	controller = _opened(dir, io)
	controller.apply_edits(CHOICES_B)
	io.die_after_rename = true
	_check(not controller.seal(controller.get_seal_token()), "crash after promotion: not exposed in dying process")
	var restarted := _opened(dir)
	_check_month2_matches(restarted, CHOICES_B, "restart after promotion crash shows the saved result (no reroll)")
	_check(not restarted.has_override(), "restart after crash starts with default protection")


func _test_crash_before_promotion_restart() -> void:
	var dir := _fresh_dir("crash_before_promotion")
	var io := FaultIOScript.new()
	var controller := _opened(dir, io)
	controller.apply_edits(CHOICES_A)
	io.die_after_temp_write = true
	controller.seal(controller.get_seal_token())
	_check_eq(controller.get_baseline().month, 1, "dying process never shows month 2")
	var restarted := _opened(dir)
	_check_eq(restarted.get_baseline().generation, 0, "restart at previous generation")
	_check(_any_contains(restarted.get_diagnostics(), "incomplete temporary"), "orphan temp reported")
	_check(restarted.pending_changes().is_empty(), "unsealed plan discarded on restart")
	_check(_seal_with(restarted, CHOICES_A), "seal after restart")
	_check_month2_matches(restarted, CHOICES_A, "restart continuation")


# --- Corrupt / unsupported / ambiguous storage --------------------------------

func _test_corrupt_and_malformed() -> void:
	var dir := _fresh_dir("corrupt_latest")
	var controller := _opened(dir)
	_seal_with(controller, CHOICES_B)
	var good := _read_raw(dir + "/" + GEN1)
	var corrupt := good.substr(0, good.length() / 2)
	_write_raw(dir + "/" + GEN1, corrupt)
	var restarted := _opened(dir)
	_check_eq(restarted.get_baseline().generation, 0, "corrupt latest: previous validated generation")
	_check(_any_contains(restarted.get_diagnostics(), GEN1), "corrupt latest: visible diagnostic")
	_check(_seal_with(restarted, CHOICES_A), "corrupt latest: seal again")
	_check_eq(_finals(dir), [GEN0, GEN1_R1, GEN1] as Array[String], "corrupt file never overwritten; suffix used")
	_check_eq(_read_raw(dir + "/" + GEN1), corrupt, "corrupt file left untouched")

	var all_bad := _fresh_dir("all_invalid")
	_write_raw(all_bad + "/" + GEN0, "{garbage")
	var refused := _controller(all_bad)
	_check(not refused.open() and refused.get_phase() == ControllerScript.Phase.FAILED_CLOSED, "malformed only save fails closed")
	_check(_any_contains(refused.get_errors(), "refusing to start a new run"), "malformed save: no silent reset")
	_check_eq(_finals(all_bad), [GEN0] as Array[String], "malformed save: nothing written")
	_check_eq(_read_raw(all_bad + "/" + GEN0), "{garbage", "malformed save left as is")

	var unknown := _fresh_dir("unknown_only")
	_write_raw(unknown + "/notes.txt", "not a generation")
	var unknown_controller := _controller(unknown)
	_check(not unknown_controller.open() and _any_contains(unknown_controller.get_errors(), "unrecognised files"), "unrecognised files only: fails closed")

	var tampered_dir := _fresh_dir("tampered_latest")
	_seal_with(_opened(tampered_dir), CHOICES_A)
	var tampered := _read_raw(tampered_dir + "/" + GEN1).replace("\"claim_a\":{\"amount\":\"5\"", "\"claim_a\":{\"amount\":\"6\"")
	_check(tampered != _read_raw(tampered_dir + "/" + GEN1), "tamper target found")
	_write_raw(tampered_dir + "/" + GEN1, tampered)
	var tampered_controller := _opened(tampered_dir)
	_check_eq(tampered_controller.get_baseline().generation, 0, "tampered latest ignored")
	_check(_any_contains(tampered_controller.get_diagnostics(), "digest mismatch"), "tampering reported as digest mismatch")

	var mutation_dir := _fresh_dir("malformed_outcome")
	_seal_with(_opened(mutation_dir), CHOICES_A)
	var good_text := _read_raw(mutation_dir + "/" + GEN1)
	_check(EnvelopeScript.decode(good_text).is_valid(), "saved P2 generation decodes")
	for label in MUTATIONS:
		var payload: Dictionary = JSON.parse_string(good_text)
		_mutate(label, payload)
		var envelope := EnvelopeScript.decode(EnvelopeScript.seal_payload(payload))
		_check_eq(envelope.get_status(), EnvelopeScript.Status.CORRUPT, "decode rejects sealed file with " + label)
	var gen0_payload: Dictionary = JSON.parse_string(_read_raw(mutation_dir + "/" + GEN0))
	gen0_payload["outcome"] = (JSON.parse_string(good_text) as Dictionary)["outcome"]
	_check_eq(EnvelopeScript.decode(EnvelopeScript.seal_payload(gen0_payload)).get_status(), EnvelopeScript.Status.CORRUPT, "decode rejects outcome on generation 0")

	var bad: Dictionary = JSON.parse_string(good_text)
	bad["outcome"]["allocation"]["ledger"]["wood"]["closing"] = "999"
	_write_raw(mutation_dir + "/" + GEN1, EnvelopeScript.seal_payload(bad))
	var reopened := _opened(mutation_dir)
	_check_eq(reopened.get_baseline().generation, 0, "inconsistent ledger file ignored")
	_check(_any_contains(reopened.get_diagnostics(), "outcome"), "inconsistent ledger diagnosed")

	var store_dir := _fresh_dir("malformed_write")
	var store := StoreScript.new(store_dir, null, CodecScript.new())
	_check(store.write_generation(StateScript.make_fixture(), {}).is_committed(), "P2 codec writes initial generation")
	var next := _pure_resolve(StateScript.make_fixture(), CHOICES_A)
	var good_outcome: Dictionary = next["outcome"]
	var bad_outcomes := []
	var o := good_outcome.duplicate(true)
	o["allocation"]["claims"]["claim_a"]["paid"] = 0
	bad_outcomes.append(o)
	o = good_outcome.duplicate(true)
	o["draws_used"] = 1
	bad_outcomes.append(o)
	o = good_outcome.duplicate(true)
	o["allocation"]["ledger"]["wood"]["closing"] = 1.0
	bad_outcomes.append(o)
	o = good_outcome.duplicate(true)
	o.erase("allocation")
	bad_outcomes.append(o)
	bad_outcomes.append({})
	for bad_outcome in bad_outcomes:
		var result := store.write_generation(next["state"], bad_outcome)
		_check(not result.is_committed() and not result.errors.is_empty(), "store rejects malformed P2 outcome %s" % [bad_outcome.keys()])
	var p1_state_write := store.write_generation(P1MonthStateScript.make_fixture(), {})
	_check(not p1_state_write.is_committed(), "P2 store refuses a P1 state")
	_check_eq(_files(store_dir, ""), [GEN0] as Array[String], "malformed outcomes wrote no files")
	_check(store.write_generation(next["state"], good_outcome).is_committed(), "valid outcome still writes")


const MUTATIONS := [
	"closing mismatch", "claim paid", "stock and closing together", "draws used", "numeric from_month",
	"extra outcome key", "missing outcome key", "null outcome", "extra allocation key", "order tampered",
	"override flipped", "limited_by unsorted", "bool as text", "header month", "state month",
	"housing tampered", "households tampered", "inputs tampered", "claims tampered", "unknown resource in ledger",
]


## Applies one semantic corruption to a parsed P2 generation payload (resealed
## by the caller so only content validation can catch it).
func _mutate(label: String, d: Dictionary) -> void:
	var outcome: Dictionary = d["outcome"]
	var allocation: Dictionary = outcome["allocation"]
	match label:
		"closing mismatch":
			allocation["ledger"]["wood"]["closing"] = "999"
		"claim paid":
			allocation["claims"]["claim_a"]["paid"] = "0"
		"stock and closing together":
			allocation["ledger"]["wood"]["closing"] = "999"
			d["state"]["stocks"]["wood"] = "999"
		"draws used":
			outcome["draws_used"] = "1"
		"numeric from_month":
			outcome["from_month"] = 1
		"extra outcome key":
			outcome["note"] = "x"
		"missing outcome key":
			outcome.erase("draws_used")
		"null outcome":
			d["outcome"] = null
		"extra allocation key":
			allocation["morale"] = "0"
		"order tampered":
			(allocation["allocation_order"] as Array).reverse()
		"override flipped":
			allocation["claims"]["claim_a"]["reserved"] = true
		"limited_by unsorted":
			allocation["housing"]["limited_by"] = ["wood", "labor"]
		"bool as text":
			allocation["claims"]["claim_a"]["reserved"] = "false"
		"header month":
			d["month"] = "5"
		"state month":
			d["state"]["month"] = "3"
		"housing tampered":
			d["state"]["housing_units"] = "10"
		"households tampered":
			d["state"]["households"] = "13"
		"inputs tampered":
			d["state"]["fixture_inputs"]["routine_flow"]["wood"] = "5"
		"claims tampered":
			d["state"]["claims"]["claim_a"]["amount"] = "6"
		"unknown resource in ledger":
			allocation["ledger"]["iron"] = allocation["ledger"]["wood"].duplicate()


func _test_unsupported_fails_closed() -> void:
	for kind in ["envelope", "envelope run kind", "state schema", "state run kind", "rng"]:
		var dir := _fresh_dir("unsupported_" + kind.replace(" ", "_"))
		_seal_with(_opened(dir), CHOICES_A)
		var payload: Dictionary = JSON.parse_string(_read_raw(dir + "/" + GEN1))
		_write_raw(dir + "/" + GEN2, _unsupported_text(kind, payload))
		var files_before := _finals(dir)
		var reopened := _controller(dir)
		_check(not reopened.open(), "unsupported %s: open fails" % kind)
		_check_eq(reopened.get_phase(), ControllerScript.Phase.FAILED_CLOSED, "unsupported %s: fails closed" % kind)
		_check(_any_contains(reopened.get_errors(), "unsupported"), "unsupported %s: reported" % kind)
		_check(reopened.get_baseline() == null and not reopened.can_seal(), "unsupported %s: nothing playable" % kind)
		_check_eq(_finals(dir), files_before, "unsupported %s: no files written" % kind)


func _unsupported_text(kind: String, payload: Dictionary) -> String:
	match kind:
		"envelope":
			return JSON.stringify({"format": EnvelopeScript.FORMAT, "envelope_version": "3", "anything": "x"})
		"envelope run kind":
			payload["run_kind"] = "p3_town"
		"state schema":
			payload["state"]["schema_version"] = "2"
		"state run kind":
			payload["state"]["run_kind"] = "p1_fixture"
		"rng":
			payload["state"]["rng"]["version"] = "2"
	payload["generation"] = "2"
	payload["month"] = "3"
	return EnvelopeScript.seal_payload(payload)


func _test_conflicting_generations() -> void:
	var dir := _fresh_dir("ambiguous")
	var controller := _opened(dir)
	_seal_with(controller, CHOICES_A)
	var other := _pure_resolve(StateScript.make_fixture(), CHOICES_B)
	var store := StoreScript.new(dir, null, CodecScript.new())
	var conflict := store.write_generation(other["state"], other["outcome"])
	_check_eq(conflict.status, WriteResultScript.Status.CONFLICT, "store refuses a different result for a saved generation")
	_check_eq(_finals(dir), [GEN0, GEN1] as Array[String], "conflicting write created no file")
	var same := store.write_generation(controller.get_baseline(), controller.get_last_outcome())
	_check(same.is_committed() and _finals(dir).size() == 2, "rewriting identical generation is idempotent")
	var errors: Array[String] = []
	_write_raw(dir + "/" + GEN1_R1, EnvelopeScript.encode(other["state"], other["outcome"], errors))
	var reopened := _controller(dir)
	_check(not reopened.open() and _any_contains(reopened.get_errors(), "conflicting"), "conflicting same generation fails closed")

	var mixed_dir := _fresh_dir("mixed_runs")
	_opened(mixed_dir)
	var foreign := StateScript.make_fixture()
	foreign.run_id = "p2-other-run-0002"
	var foreign_next := _pure_resolve(foreign, CHOICES_A)
	_write_raw(mixed_dir + "/" + GEN1, EnvelopeScript.encode(foreign_next["state"], foreign_next["outcome"], errors))
	var mixed := _controller(mixed_dir)
	_check(not mixed.open() and _any_contains(mixed.get_errors(), "different runs"), "mixed P2 runs fail closed")


func _test_stock_limit_rejection() -> void:
	var dir := _fresh_dir("stock_limit")
	var initial := StateScript.make_fixture()
	initial.stocks["coin"] = RulesScript.STOCK_MAX - 1
	var store := StoreScript.new(dir, null, CodecScript.new())
	_check(store.write_generation(initial, {}).is_committed(), "custom initial P2 generation written")
	var controller := _opened(dir)
	_check_eq(controller.get_baseline().stocks["coin"], RulesScript.STOCK_MAX - 1, "large stock exact after load")
	_check(not controller.get_forecast().is_ok(), "forecast reports the stock limit")
	_check(not _seal_with(controller, CHOICES_A), "month exceeding the stock limit is not sealed")
	_check(_any_contains(controller.get_errors(), "stock limit"), "stock limit reported")
	_check_eq(controller.get_phase(), ControllerScript.Phase.READY, "rejection keeps the month open")
	_check_eq(_finals(dir).size(), 1, "rejection writes nothing")


# --- Restart continuation / golden replay -------------------------------------

func _test_restart_continuation_and_golden() -> void:
	var dir := _fresh_dir("continuation")
	var pure: Array = [StateScript.make_fixture()]
	for month in range(1, 101):
		pure.append(_pure_resolve(pure[month - 1], ReplayScript.choices_for_month(month))["state"])

	var controller := _opened(dir)
	var all_ok := true
	for month in range(1, 101):
		if month % 7 == 0:
			controller = _opened(dir)
		if controller.get_baseline().month != month or not _seal_with(controller, ReplayScript.choices_for_month(month)):
			all_ok = false
			printerr("P2 continuation failed at month %d: " % month, controller.get_errors())
			break
	_check(all_ok, "100 P2 months sealed through the controller with restarts")
	var final_state := _opened(dir).get_baseline()
	_check_eq(final_state.month, 101, "continuation reached month 101")
	_check(final_state.equals(pure[100]), "restart continuation equals uninterrupted replay")

	var history_ok := true
	for generation in range(0, 101):
		var envelope := EnvelopeScript.decode(_read_raw(dir + "/" + StoreScript.final_name(generation)))
		if not envelope.is_valid() or not envelope.get_state().equals(pure[generation]):
			history_ok = false
			printerr("P2 generation %d differs from uninterrupted replay" % generation)
	_check_eq(_finals(dir).size(), 101, "every generation retained")
	_check(history_ok, "every saved generation equals the uninterrupted replay")

	var diagnostic := ReplayScript.run()
	var digest: String = diagnostic["sha256"]
	_check_eq(diagnostic["months"], 100, "diagnostic replays 100 months")
	_check_eq(final_state.to_json_text().sha256_text(), digest, "controller continuation digest equals diagnostic replay")
	print("P2 golden 100-month digest: " + digest)
	if ReplayScript.PINNED_SHA256.is_empty():
		_check(false, "P2 golden digest pin pending: confirm %s with tests/reference/p2_replay_reference.py, then set P2ReplayDiagnostic.PINNED_SHA256" % digest)
	else:
		_check(diagnostic["ok"], "P2 golden replay matches the pinned digest")

	var newest := dir + "/" + StoreScript.final_name(100)
	_write_raw(newest, "corrupted")
	var fallback := _opened(dir)
	_check_eq(fallback.get_baseline().generation, 99, "previous generation available when newest is corrupt")
	_check(_seal_with(fallback, ReplayScript.choices_for_month(100)), "re-seal month 100 from previous generation")
	_check_eq(fallback.get_baseline().to_json_text().sha256_text(), digest, "re-sealed month reproduces the digest")
	_check(FileAccess.file_exists(dir + "/gen_00000000000000000100.r1.tgsave"), "re-seal used an unused suffixed name")

	var p1_replay := P1ReplayScript.run()
	_check(p1_replay["ok"], "P1 golden replay still matches alongside P2")
