extends SceneTree
## Headless P3 persistence + controller tests: P3 envelope, shared generation
## store/transaction with the P3 codec, P1/P2 save isolation, fault
## injection, seal-once regressions, cold reopen, the UI overview model and
## the golden 100-month replay.
##
##   godot --headless --path . --script res://tests/test_p3_persistence.gd
##
## Uses throwaway directories under user://p3_tests/ (recreated per test) and
## the test-only tests/fault_storage_io.gd. The real P1 and P2 directories
## (user://towngame/active_run, user://towngame/p2_active_run) are only ever
## handed to a P3 controller with an IO that denies every operation, proving
## the refusal happens before any access. Exit code 0 when every check
## passes, 1 otherwise.

const StateScript := preload("res://domain/p3_month_state.gd")
const RulesScript := preload("res://domain/p3_rules.gd")
const WireScript := preload("res://domain/p2_wire.gd")
const PlanScript := preload("res://domain/p3_plan.gd")
const ResolverScript := preload("res://domain/p3_resolver.gd")
const EnvelopeScript := preload("res://persistence/p3_generation_envelope.gd")
const CodecScript := preload("res://persistence/p3_generation_codec.gd")
const P1EnvelopeScript := preload("res://persistence/generation_envelope.gd")
const P2EnvelopeScript := preload("res://persistence/p2_generation_envelope.gd")
const P2CodecScript := preload("res://persistence/p2_generation_codec.gd")
const P1MonthStateScript := preload("res://domain/month_state.gd")
const P2StateScript := preload("res://domain/p2_month_state.gd")
const StoreScript := preload("res://persistence/generation_store.gd")
const WriteResultScript := preload("res://persistence/write_result.gd")
const ControllerScript := preload("res://app/p3_month_controller.gd")
const RunTransactionScript := preload("res://app/run_transaction.gd")
const P1ControllerScript := preload("res://app/month_controller.gd")
const P2ControllerScript := preload("res://app/p2_month_controller.gd")
const P1ReplayScript := preload("res://app/replay_diagnostic.gd")
const P2ReplayScript := preload("res://app/p2_replay_diagnostic.gd")
const ReplayScript := preload("res://app/p3_replay_diagnostic.gd")
const FaultIOScript := preload("res://tests/fault_storage_io.gd")

const TEST_ROOT := "user://p3_tests"
const GEN0 := "gen_00000000000000000000.tgsave"
const GEN1 := "gen_00000000000000000001.tgsave"
const GEN1_R1 := "gen_00000000000000000001.r1.tgsave"
const GEN2 := "gen_00000000000000000002.tgsave"

const CHOICES_A := {
	"assign_food": 10, "assign_stone": 3, "assign_wood": 5,
	"claim_a_amount": 5, "claim_a_priority": "high", "claim_a_resource": "wood",
	"claim_b_amount": 3, "claim_b_priority": "normal", "claim_b_resource": "stone",
}
const CHOICES_B := {
	"assign_food": 6,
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


## Fault IO whose temp read-back corruption alters P3 text.
class P3FaultIO extends "res://tests/fault_storage_io.gd":
	var corrupt_p3_temp_readback := false

	func read_text(path: String, max_bytes: int) -> Dictionary:
		var result := super.read_text(path, max_bytes)
		if corrupt_p3_temp_readback and path.ends_with(".tmp") and result["error"] == OK:
			result["text"] = (result["text"] as String).replace("wood", "Wood")
		return result


func _initialize() -> void:
	_test_new_run_and_reopen()
	_test_storage_isolation()
	_test_plan_forecast_and_controls()
	_test_overview_model()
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
	print("test_p3_persistence: %d checks, %d failures" % [_checks, _failures])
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
	if not plan.apply_edits(edits, errors):
		printerr("pure edits rejected: ", errors)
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


func _snapshot(dir: String) -> Dictionary:
	var texts := {}
	for name in _finals(dir):
		texts[name] = _read_raw(dir + "/" + name)
	return texts


# --- New run / isolation ------------------------------------------------------

func _test_new_run_and_reopen() -> void:
	_check_eq(ControllerScript.Phase.keys(), RunTransactionScript.Phase.keys(), "P3 phases mirror RunTransaction")
	_check_eq(ControllerScript.Phase.values(), RunTransactionScript.Phase.values(), "P3 phase values mirror RunTransaction")
	var dir := _fresh_dir("new_run")
	_remove_tree(dir)
	var controller := _controller(dir)
	_check(controller.open(), "open on missing directory creates new P3 run")
	_check_eq(controller.get_phase(), ControllerScript.Phase.READY, "new run ready")
	_check(controller.get_baseline().equals(StateScript.make_fixture()), "new run baseline is the P3 fixture")
	_check_eq(controller.get_seal_token(), 0, "initial seal token")
	_check(controller.get_last_outcome().is_empty() and controller.get_last_summary().is_empty(), "initial generation has no outcome")
	_check_eq(_finals(dir), [GEN0] as Array[String], "initial generation file written")
	_check(_temps(dir).is_empty(), "no temp left after initial write")
	var text := _read_raw(dir + "/" + GEN0)
	_check(text.contains("\"envelope_version\":\"3\"") and text.contains("\"run_kind\":\"p3_workforce\""), "P3 file carries envelope version 3 and run kind")
	_check(EnvelopeScript.decode(text).is_valid(), "initial file decodes as P3")
	_check(P1EnvelopeScript.decode(text).is_unsupported(), "P1 decoder classifies a P3 file as unsupported")
	_check(P2EnvelopeScript.decode(text).is_unsupported(), "P2 decoder classifies a P3 file as unsupported")
	_check_eq(CodecScript.new().get_run_kind(), "p3_workforce", "codec run kind")

	var reopened := _opened(dir)
	_check(reopened.get_baseline().equals(controller.get_baseline()), "reopen loads existing P3 run")
	_check_eq(_finals(dir), [GEN0] as Array[String], "reopen does not create a new run")


func _test_storage_isolation() -> void:
	_check_eq(ControllerScript.new().get_directory(), "user://towngame/p3_active_run", "P3 default directory")
	_check(ControllerScript.DEFAULT_DIRECTORY != StoreScript.DEFAULT_DIRECTORY and ControllerScript.DEFAULT_DIRECTORY != P2ControllerScript.DEFAULT_DIRECTORY, "P3 directory differs from P1 and P2")
	_check(ControllerScript.is_allowed_directory(ControllerScript.DEFAULT_DIRECTORY), "P3 default directory allowed")
	_check(ControllerScript.is_allowed_directory(TEST_ROOT + "/x"), "test directory allowed")
	for bad in [StoreScript.DEFAULT_DIRECTORY, StoreScript.DEFAULT_DIRECTORY + "/", StoreScript.DEFAULT_DIRECTORY + "/inner",
			P2ControllerScript.DEFAULT_DIRECTORY, P2ControllerScript.DEFAULT_DIRECTORY + "/inner", "user://TownGame/P2_Active_Run",
			"user://towngame/./p2_active_run", "user://towngame", "user://TownGame/Active_Run", "user://", ""]:
		_check(not ControllerScript.is_allowed_directory(bad), "P3 refuses directory '%s'" % bad)

	for taken in [StoreScript.DEFAULT_DIRECTORY, P2ControllerScript.DEFAULT_DIRECTORY]:
		var deny := DenyIO.new()
		var refused := ControllerScript.new(taken, deny)
		_check(not refused.open(), "P3 controller on %s does not open" % taken)
		_check_eq(refused.get_phase(), ControllerScript.Phase.FAILED_CLOSED, "refusal of %s fails closed" % taken)
		_check(_any_contains(refused.get_errors(), "P1 or P2 save location"), "refusal of %s reported" % taken)
		_check(deny.paths.is_empty(), "refusal of %s performs no storage access" % taken)
		_check(refused.get_baseline() == null and not refused.can_seal() and not refused.set_assignment("food", 1), "refused run is not playable")
		_check_eq(refused.get_overview()["seal"]["status"], "unavailable", "refused run overview says unavailable")

	# P1 and P2 runs next to a P3 run: the P3 run only touches its own directory.
	var p1_dir := _fresh_dir("isolation_p1")
	var p1 := P1ControllerScript.new(StoreScript.new(p1_dir))
	p1.open()
	p1.apply_edits({"sample_a": 20})
	_check(p1.seal(p1.get_seal_token()), "P1 run sealed before P3 activity")
	var p2_dir := _fresh_dir("isolation_p2")
	var p2 := P2ControllerScript.new(p2_dir)
	p2.open()
	p2.set_claim("claim_a", "wood", 3, "normal")
	_check(p2.seal(p2.get_seal_token()), "P2 run sealed before P3 activity")
	var p1_files := _snapshot(p1_dir)
	var p2_files := _snapshot(p2_dir)

	var p3_dir := _fresh_dir("isolation_p3")
	var io := RecordingIO.new()
	var p3 := _opened(p3_dir, io)
	_check(_seal_with(p3, CHOICES_A), "P3 run seals")
	_opened(p3_dir, io)
	var outside: Array[String] = []
	for path in io.paths:
		if path != p3_dir and not path.begins_with(p3_dir + "/"):
			outside.append(path)
	_check(not io.paths.is_empty() and outside.is_empty(), "P3 startup/seal/reopen access only the P3 directory %s" % [outside])
	_check_eq(_snapshot(p1_dir), p1_files, "P1 files byte-identical after P3 activity")
	_check_eq(_snapshot(p2_dir), p2_files, "P2 files byte-identical after P3 activity")
	var p1_again := P1ControllerScript.new(StoreScript.new(p1_dir))
	_check(p1_again.open() and p1_again.get_baseline().month == 2, "P1 run still reopens at its own month")
	var p2_again := P2ControllerScript.new(p2_dir)
	_check(p2_again.open() and p2_again.get_baseline().month == 2, "P2 run still reopens at its own month")

	# Older files placed in a P3 directory: fail closed, never migrated or reset.
	for kind in ["P1", "P2"]:
		var source: Dictionary = p1_files if kind == "P1" else p2_files
		var cross := _fresh_dir(kind.to_lower() + "_file_in_p3")
		_write_raw(cross + "/" + GEN0, source[GEN0])
		var foreign := _controller(cross)
		_check(not foreign.open(), "P3 open fails on a %s generation file" % kind)
		_check_eq(foreign.get_phase(), ControllerScript.Phase.FAILED_CLOSED, "%s file in P3 directory fails closed" % kind)
		_check(_any_contains(foreign.get_errors(), "%s generation file" % kind), "%s file reported, not migrated" % kind)
		_check_eq(_snapshot(cross), {GEN0: source[GEN0]}, "%s file left untouched and nothing created" % kind)

	# A P3 file placed in P1 or P2 directories: those runs fail closed too.
	var p3_gen0 := _read_raw(p3_dir + "/" + GEN0)
	var cross_p1 := _fresh_dir("p3_file_in_p1")
	_write_raw(cross_p1 + "/" + GEN0, p3_gen0)
	var p1_foreign := P1ControllerScript.new(StoreScript.new(cross_p1))
	_check(not p1_foreign.open() and _any_contains(p1_foreign.get_errors(), "unsupported"), "P1 open fails closed on a P3 file")
	var cross_p2 := _fresh_dir("p3_file_in_p2")
	_write_raw(cross_p2 + "/" + GEN0, p3_gen0)
	var p2_foreign := P2ControllerScript.new(cross_p2)
	_check(not p2_foreign.open() and _any_contains(p2_foreign.get_errors(), "unsupported"), "P2 open fails closed on a P3 file")
	_check_eq(_snapshot(cross_p2), {GEN0: p3_gen0}, "P2 run wrote nothing over the P3 file")

	# Mixed P3 directory: valid P3 generations plus a P2 file.
	var mixed := _fresh_dir("mixed_kinds")
	_seal_with(_opened(mixed), CHOICES_A)
	_write_raw(mixed + "/" + GEN2, p2_files[GEN1])
	var mixed_controller := _controller(mixed)
	_check(not mixed_controller.open() and mixed_controller.get_phase() == ControllerScript.Phase.FAILED_CLOSED, "P2 file among P3 generations fails closed")


# --- Plan / seal --------------------------------------------------------------

func _test_plan_forecast_and_controls() -> void:
	var dir := _fresh_dir("plan_forecast")
	var io := FaultIOScript.new()
	var controller := _opened(dir, io)
	var before := controller.get_baseline().to_json_text()
	_check(controller.set_assignment("food", 12), "set_assignment")
	_check(controller.set_assignments({"food": 10, "wood": 8}), "set_assignments as one transaction")
	_check(not controller.set_assignment("food", 19) and _any_contains(controller.get_errors(), "adults available"), "overassignment rejected with a reason")
	_check(not controller.set_assignment("iron", 1), "unknown job rejected")
	_check(not controller.set_assignments({}), "empty assignment command rejected")
	_check(controller.set_claim("claim_a", "wood", 5, "normal") and controller.set_override("claim_a", true), "claim and override")
	_check_eq(controller.pending_changes(), [
		{"id": "assign_food", "from": 8, "to": 10},
		{"id": "assign_wood", "from": 4, "to": 8},
		{"id": "claim_a_amount", "from": 0, "to": 5},
		{"id": "claim_a_reserve", "from": false, "to": true},
	], "pending changes are the net planned edits")
	var forecast := controller.get_forecast()
	_check(forecast.is_ok() and controller.get_forecast().equals(forecast), "controller forecast ok and repeatable")
	_check_eq(controller.get_baseline().to_json_text(), before, "planning leaves baseline unchanged")
	var copy := controller.get_baseline()
	copy.population["adults"] = 0
	_check_eq(controller.get_baseline().to_json_text(), before, "returned baseline is a copy")
	_check(not controller.apply_edits({"adults": 100}), "population is not editable")
	_check(controller.restore_default_protection() and not controller.has_override(), "default protection restored")
	_check(controller.undo() and controller.has_override(), "undo restores the override")
	_check(controller.reset_subpage("workforce") and controller.get_plan_values()["assign_food"] == 8, "reset workforce subpage")
	_check(not controller.reset_subpage("nope"), "unknown subpage rejected")
	_check(controller.reset_all() and controller.pending_changes().is_empty(), "reset all clears pending")
	_check(controller.can_undo(), "reset all is undoable")
	_check_eq(io.write_calls, 1, "planning performs no writes")
	_check_eq(_finals(dir), [GEN0] as Array[String], "planning writes no generation")

	controller.apply_edits(CHOICES_A)
	var planned := controller.get_forecast()
	_check(controller.seal(controller.get_seal_token()), "seal after forecast")
	_check_eq(RulesScript.record_text(controller.get_last_outcome()["record"]), RulesScript.record_text(planned.get_record()), "sealed record equals forecast")
	_check_eq(controller.get_baseline().stocks["wood"], planned.get_closing_stocks()["wood"], "sealed wood equals forecast")
	_check_eq(JSON.stringify(controller.get_baseline().population, "", true), JSON.stringify(planned.get_next_population(), "", true), "sealed population equals forecast")
	_check_eq(controller.get_plan_values()["assign_food"], 10, "assignments carried into the next plan")

	controller.set_assignment("food", 2)
	var reopened := _opened(dir)
	_check(reopened.pending_changes().is_empty(), "reopen discards provisional plan")
	_check_eq(reopened.get_plan_values()["assign_food"], 10, "reopen restores committed assignments")


func _test_overview_model() -> void:
	var dir := _fresh_dir("overview")
	var io := FaultIOScript.new()
	var controller := _opened(dir, io)
	var overview := controller.get_overview()
	_check_eq(WireScript.sorted_keys(overview), ["forecast_errors", "housing", "migration", "month", "needs", "next_month", "overrides", "population", "seal", "stocks", "warnings", "workforce"], "overview sections")
	_check_eq(JSON.stringify(overview["seal"], "", true), JSON.stringify({"status": "ready", "can_seal": true, "token": 0}, "", true), "overview seal status ready")
	_check_eq([overview["month"], overview["population"]["total"], overview["workforce"]["idle"], overview["housing"]["pressure"]], [1, 40, 7, "spare"], "overview values")
	_check(controller.get_forecast().get_summary()["population"] == overview["population"], "overview uses the forecast summary")

	_check(not controller.set_assignment("food", 30), "invalid plan rejected; forecast stays valid")
	_check((controller.get_overview()["forecast_errors"] as Array).is_empty(), "no forecast errors for a valid plan")

	controller.apply_edits(CHOICES_A)
	io.fail_write = true
	controller.seal(controller.get_seal_token())
	_check_eq(controller.get_overview()["seal"]["status"], "save_failed", "overview reports a failed save")
	_check(not controller.get_overview()["seal"]["can_seal"], "seal disabled after failed save")
	io.fail_write = false
	_check(controller.retry_save(), "retry after overview check")
	var last := controller.get_last_summary()
	_check_eq([last["month"], last["workforce"]["assigned_total"]], [1, 18], "last sealed month summary")
	_check_eq(controller.get_overview()["month"], 2, "overview moves to the next month")

	io.rename_then_fail = true
	_seal_with(controller, {})
	_check_eq(controller.get_overview()["seal"]["status"], "check_required", "overview reports an uncertain save")
	io.rename_then_fail = false
	io.fail_reads = false
	_check(controller.reconcile(), "reconcile after overview check")


func _test_seal_once_and_stale_token() -> void:
	var dir := _fresh_dir("seal_once")
	var controller := _opened(dir)
	var token := controller.get_seal_token()
	controller.apply_edits(CHOICES_A)
	_check(controller.seal(token), "seal commits")
	_check_month2_matches(controller, CHOICES_A, "after seal")
	_check_eq([controller.get_baseline().month, controller.get_baseline().generation, controller.get_seal_token()], [2, 1, 1], "one month advanced")
	_check(controller.pending_changes().is_empty(), "next plan starts clean")

	_check(not controller.seal(token), "repeated tap with stale token rejected")
	_check(_any_contains(controller.get_errors(), "stale"), "stale token reported")
	_check(not controller.seal(token), "second stale tap rejected")
	_check_eq(controller.get_baseline().month, 2, "stale taps do not advance")
	_check_eq(_finals(dir), [GEN0, GEN1] as Array[String], "exactly one new generation file")
	var reopened := _opened(dir)
	_check(reopened.get_baseline().equals(controller.get_baseline()), "no double debit or double migration after double seal")
	_check_month2_matches(reopened, CHOICES_A, "cold reopen")


func _test_override_resets_after_seal_and_reopen() -> void:
	var dir := _fresh_dir("override_reset")
	var controller := _opened(dir)
	controller.set_override("claim_a", true)
	var restarted := _opened(dir)
	_check(not restarted.has_override(), "unsealed override discarded on reopen")
	_check(_seal_with(restarted, CHOICES_B), "seal with override")
	_check_eq(restarted.get_last_outcome()["record"]["override_claims"], ["claim_a"], "override applied in the sealed month")
	_check(not restarted.has_override() and restarted.pending_changes().is_empty(), "override reset after sealing")
	var cold := _opened(dir)
	_check(not cold.has_override(), "override not inherited after cold reopen")
	_check_eq([cold.get_plan_values()["claim_a_resource"], cold.get_plan_values()["assign_food"]], ["food", 6], "claims and assignments persisted across reopen")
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
		inner.append(controller.set_assignment("food", 1))
		inner.append(controller.set_override("claim_a", true))
		inner.append(controller.reset_all())
		inner.append(controller.undo())
		inner.append(controller.retry_save())
		inner.append(controller.reconcile())
	_check(controller.seal(token), "outer seal commits")
	io.before_write = Callable()
	_check_eq(inner, [true, false, false, false, false, false, false, false], "reentrant commands rejected while busy")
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
	_check(not controller.set_assignment("food", 1), "plan locked while save failed")
	_check_eq(_finals(dir), [GEN0] as Array[String], "no generation written")
	_check(_temps(dir).is_empty(), "temp removed after failed write")
	_check(not controller.retry_save(), "retry while still failing")
	io.fail_write = false
	_check(controller.retry_save(), "retry after fault clears")
	_check_month2_matches(controller, CHOICES_A, "after retry (same resolution, exactly once)")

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
	_check_eq(discard.get_plan_values()["assign_food"], 10, "plan kept after discard")
	_check(discard.seal(discard.get_seal_token()), "seal again after discard")
	_check_month2_matches(discard, CHOICES_A, "after discard and reseal")
	var restarted := _opened(dir2)
	_check(_any_contains(restarted.get_diagnostics(), "incomplete temporary"), "partial temp ignored with diagnostic")
	_check_month2_matches(restarted, CHOICES_A, "restart after full storage")


func _test_readback_faults() -> void:
	for fault in ["silent_truncate", "corrupt_p3_temp_readback"]:
		var dir := _fresh_dir("readback_" + fault)
		var io := P3FaultIO.new()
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
	_check_eq(_snapshot(all_bad), {GEN0: "{garbage"}, "malformed save left as is, nothing written")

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
	_check(EnvelopeScript.decode(good_text).is_valid(), "saved P3 generation decodes")
	for label in MUTATIONS:
		var payload: Dictionary = JSON.parse_string(good_text)
		_mutate(label, payload)
		var envelope := EnvelopeScript.decode(EnvelopeScript.seal_payload(payload))
		_check_eq(envelope.get_status(), EnvelopeScript.Status.CORRUPT, "decode rejects sealed file with " + label)
	var gen0_payload: Dictionary = JSON.parse_string(_read_raw(mutation_dir + "/" + GEN0))
	gen0_payload["outcome"] = (JSON.parse_string(good_text) as Dictionary)["outcome"]
	_check_eq(EnvelopeScript.decode(EnvelopeScript.seal_payload(gen0_payload)).get_status(), EnvelopeScript.Status.CORRUPT, "decode rejects outcome on generation 0")

	var bad: Dictionary = JSON.parse_string(good_text)
	bad["outcome"]["record"]["migration"]["immigrants"] = "0"
	_write_raw(mutation_dir + "/" + GEN1, EnvelopeScript.seal_payload(bad))
	var reopened := _opened(mutation_dir)
	_check_eq(reopened.get_baseline().generation, 0, "inconsistent migration file ignored")
	_check(_any_contains(reopened.get_diagnostics(), "outcome"), "inconsistent record diagnosed")

	var store_dir := _fresh_dir("malformed_write")
	var store := StoreScript.new(store_dir, null, CodecScript.new())
	_check(store.write_generation(StateScript.make_fixture(), {}).is_committed(), "P3 codec writes initial generation")
	var next := _pure_resolve(StateScript.make_fixture(), CHOICES_A)
	var good_outcome: Dictionary = next["outcome"]
	var bad_outcomes := []
	var o := good_outcome.duplicate(true)
	o["record"]["workforce"]["idle"] = 0
	bad_outcomes.append(o)
	o = good_outcome.duplicate(true)
	o["draws_used"] = 1
	bad_outcomes.append(o)
	o = good_outcome.duplicate(true)
	o["record"]["ledger"]["wood"]["closing"] = 1.0
	bad_outcomes.append(o)
	o = good_outcome.duplicate(true)
	o["record"]["migration"]["hardship"] = 0
	bad_outcomes.append(o)
	o = good_outcome.duplicate(true)
	o.erase("record")
	bad_outcomes.append(o)
	bad_outcomes.append({})
	for bad_outcome in bad_outcomes:
		var result := store.write_generation(next["state"], bad_outcome)
		_check(not result.is_committed() and not result.errors.is_empty(), "store rejects malformed P3 outcome %s" % [bad_outcome.keys()])
	_check(not store.write_generation(P1MonthStateScript.make_fixture(), {}).is_committed(), "P3 store refuses a P1 state")
	_check(not store.write_generation(P2StateScript.make_fixture(), {}).is_committed(), "P3 store refuses a P2 state")
	var overassigned := StateScript.make_fixture()
	overassigned.population["adults"] = 5
	_check(not store.write_generation(overassigned, {}).is_committed(), "P3 store refuses an over-assigned state")
	_check_eq(_files(store_dir, ""), [GEN0] as Array[String], "malformed writes wrote no files")
	_check(store.write_generation(next["state"], good_outcome).is_committed(), "valid outcome still writes")


const MUTATIONS := [
	"closing mismatch", "production tampered", "stock and closing together", "draws used", "numeric from_month",
	"extra outcome key", "missing outcome key", "null outcome", "extra record key", "order tampered",
	"override flipped", "limited_by unsorted", "bool as text", "header month", "state month",
	"housing tampered", "population tampered", "assignments tampered", "streak tampered", "inputs tampered",
	"claims tampered", "immigrants tampered", "reduction tampered", "workforce over capacity",
	"unknown resource in ledger", "emigrants by group tampered", "housing workers tampered",
]


## Applies one semantic corruption to a parsed P3 generation payload (resealed
## by the caller so only content validation can catch it).
func _mutate(label: String, d: Dictionary) -> void:
	var outcome: Dictionary = d["outcome"]
	var record: Dictionary = outcome["record"]
	match label:
		"closing mismatch":
			record["ledger"]["wood"]["closing"] = "999"
		"production tampered":
			record["ledger"]["food"]["production"] = "99"
		"stock and closing together":
			record["ledger"]["wood"]["closing"] = "999"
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
		"extra record key":
			record["morale"] = "0"
		"order tampered":
			(record["allocation_order"] as Array).reverse()
		"override flipped":
			record["claims"]["claim_a"]["reserved"] = true
		"limited_by unsorted":
			record["housing"]["limited_by"] = ["workers", "wood"]
		"bool as text":
			record["migration"]["needs_met"] = "true"
		"header month":
			d["month"] = "5"
		"state month":
			d["state"]["month"] = "3"
		"housing tampered":
			d["state"]["housing_units"] = "12"
		"population tampered":
			d["state"]["population"]["adults"] = "30"
		"assignments tampered":
			d["state"]["assignments"]["food"] = "9"
		"streak tampered":
			d["state"]["hardship_streak"] = "1"
		"inputs tampered":
			d["state"]["fixture_inputs"]["background_flow"]["coin"] = "4"
		"claims tampered":
			d["state"]["claims"]["claim_a"]["amount"] = "6"
		"immigrants tampered":
			record["migration"]["immigrants"] = "0"
		"reduction tampered":
			record["next_workforce"]["reduced"]["food"] = "1"
		"workforce over capacity":
			record["workforce"]["assigned"]["food"] = "31"
		"unknown resource in ledger":
			record["ledger"]["iron"] = record["ledger"]["wood"].duplicate()
		"emigrants by group tampered":
			record["migration"]["emigrants_by_group"]["children"] = "1"
		"housing workers tampered":
			record["workforce"]["housing_workers"] = "0"


func _test_unsupported_fails_closed() -> void:
	for kind in ["envelope", "envelope run kind", "state schema", "state run kind", "rng"]:
		var dir := _fresh_dir("unsupported_" + kind.replace(" ", "_"))
		_seal_with(_opened(dir), CHOICES_A)
		var payload: Dictionary = JSON.parse_string(_read_raw(dir + "/" + GEN1))
		_write_raw(dir + "/" + GEN2, _unsupported_text(kind, payload))
		var files_before := _snapshot(dir)
		var reopened := _controller(dir)
		_check(not reopened.open(), "unsupported %s: open fails" % kind)
		_check_eq(reopened.get_phase(), ControllerScript.Phase.FAILED_CLOSED, "unsupported %s: fails closed" % kind)
		_check(_any_contains(reopened.get_errors(), "unsupported"), "unsupported %s: reported" % kind)
		_check(reopened.get_baseline() == null and not reopened.can_seal(), "unsupported %s: nothing playable" % kind)
		_check_eq(_snapshot(dir), files_before, "unsupported %s: no files written or changed" % kind)


func _unsupported_text(kind: String, payload: Dictionary) -> String:
	match kind:
		"envelope":
			return JSON.stringify({"format": EnvelopeScript.FORMAT, "envelope_version": "4", "anything": "x"})
		"envelope run kind":
			payload["run_kind"] = "p4_projects"
		"state schema":
			payload["state"]["schema_version"] = "2"
		"state run kind":
			payload["state"]["run_kind"] = "p2_resources"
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
	foreign.run_id = "p3-other-run-0002"
	var foreign_next := _pure_resolve(foreign, CHOICES_A)
	_write_raw(mixed_dir + "/" + GEN1, EnvelopeScript.encode(foreign_next["state"], foreign_next["outcome"], errors))
	var mixed := _controller(mixed_dir)
	_check(not mixed.open() and _any_contains(mixed.get_errors(), "different runs"), "mixed P3 runs fail closed")


func _test_stock_limit_rejection() -> void:
	var dir := _fresh_dir("stock_limit")
	var initial := StateScript.make_fixture()
	initial.stocks["food"] = RulesScript.STOCK_MAX - 1
	var store := StoreScript.new(dir, null, CodecScript.new())
	_check(store.write_generation(initial, {}).is_committed(), "custom initial P3 generation written")
	var controller := _opened(dir)
	_check_eq(controller.get_baseline().stocks["food"], RulesScript.STOCK_MAX - 1, "large stock exact after load")
	_check(not controller.get_forecast().is_ok(), "forecast reports the stock limit")
	_check(not (controller.get_overview()["forecast_errors"] as Array).is_empty(), "overview carries the forecast error")
	_check(not _seal_with(controller, CHOICES_A), "month exceeding the stock limit is not sealed")
	_check(_any_contains(controller.get_errors(), "stock limit"), "stock limit reported")
	_check_eq(controller.get_phase(), ControllerScript.Phase.READY, "rejection keeps the month open")
	_check_eq(_finals(dir).size(), 1, "rejection writes nothing")
	_check(controller.set_assignment("food", 0) and controller.get_forecast().is_ok(), "the player can fix the plan and forecast again")


# --- Restart continuation / golden replay -------------------------------------

func _test_restart_continuation_and_golden() -> void:
	var dir := _fresh_dir("continuation")
	var pure: Array = [StateScript.make_fixture()]
	for month in range(1, 101):
		var previous: StateScript = pure[month - 1]
		pure.append(_pure_resolve(previous, ReplayScript.choices_for_month(month, previous))["state"])

	var controller := _opened(dir)
	var all_ok := true
	for month in range(1, 101):
		if month % 7 == 0:
			controller = _opened(dir)
		var baseline := controller.get_baseline()
		if baseline == null or baseline.month != month or not _seal_with(controller, ReplayScript.choices_for_month(month, baseline)):
			all_ok = false
			printerr("P3 continuation failed at month %d: " % month, controller.get_errors())
			break
	_check(all_ok, "100 P3 months sealed through the controller with restarts")
	var final_state := _opened(dir).get_baseline()
	_check_eq(final_state.month, 101, "continuation reached month 101")
	_check(final_state.equals(pure[100]), "restart continuation equals uninterrupted replay")

	var history_ok := true
	for generation in range(0, 101):
		var envelope := EnvelopeScript.decode(_read_raw(dir + "/" + StoreScript.final_name(generation)))
		if not envelope.is_valid() or not envelope.get_state().equals(pure[generation]):
			history_ok = false
			printerr("P3 generation %d differs from uninterrupted replay" % generation)
	_check_eq(_finals(dir).size(), 101, "every generation retained")
	_check(history_ok, "every saved generation equals the uninterrupted replay")

	var diagnostic := ReplayScript.run()
	var digest: String = diagnostic["sha256"]
	_check_eq(diagnostic["months"], 100, "diagnostic replays 100 months")
	_check(diagnostic["errors"].is_empty(), "diagnostic replay reports no errors")
	_check_eq(final_state.to_json_text().sha256_text(), digest, "controller continuation digest equals diagnostic replay")
	print("P3 golden 100-month digest: " + digest)
	if ReplayScript.PINNED_SHA256.is_empty():
		_check(false, "P3 golden digest pin pending: confirm %s with python -I tests/reference/p3_replay_reference.py, then set P3ReplayDiagnostic.PINNED_SHA256" % digest)
	else:
		_check(diagnostic["ok"], "P3 golden replay matches the pinned digest")

	var newest := dir + "/" + StoreScript.final_name(100)
	_write_raw(newest, "corrupted")
	var fallback := _opened(dir)
	_check_eq(fallback.get_baseline().generation, 99, "previous generation available when newest is corrupt")
	_check(_seal_with(fallback, ReplayScript.choices_for_month(100, fallback.get_baseline())), "re-seal month 100 from previous generation")
	_check_eq(fallback.get_baseline().to_json_text().sha256_text(), digest, "re-sealed month reproduces the digest (no reroll)")
	_check(FileAccess.file_exists(dir + "/gen_00000000000000000100.r1.tgsave"), "re-seal used an unused suffixed name")

	_check(P1ReplayScript.run()["ok"], "P1 golden replay still matches alongside P3")
	_check(P2ReplayScript.run()["ok"], "P2 golden replay still matches alongside P3")
