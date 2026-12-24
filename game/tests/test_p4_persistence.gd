extends SceneTree
## Headless P4 persistence + controller tests: P4 envelope, shared generation
## store/transaction with the P4 codec, P1/P2/P3 save isolation, the
## controller project API (commission, action point, staffing, priority,
## override, pause, cancel), fault injection, seal-once regressions, cold
## reopen and the 100-month continuation with restarts.
##
##   godot --headless --path . --script res://tests/test_p4_persistence.gd
##
## Uses throwaway directories under user://p4_tests/ (recreated per test) and
## the test-only tests/fault_storage_io.gd. The real P1, P2 and P3 directories
## are only ever handed to a P4 controller with an IO that denies every
## operation, proving the refusal happens before any access. Exit code 0 when
## every check passes, 1 otherwise.

const StateScript := preload("res://domain/p4_month_state.gd")
const RulesScript := preload("res://domain/p4_rules.gd")
const WireScript := preload("res://domain/p4_wire.gd")
const P2WireScript := preload("res://domain/p2_wire.gd")
const PlanScript := preload("res://domain/p4_plan.gd")
const ResolverScript := preload("res://domain/p4_resolver.gd")
const EnvelopeScript := preload("res://persistence/p4_generation_envelope.gd")
const CodecScript := preload("res://persistence/p4_generation_codec.gd")
const P1EnvelopeScript := preload("res://persistence/generation_envelope.gd")
const P2EnvelopeScript := preload("res://persistence/p2_generation_envelope.gd")
const P3EnvelopeScript := preload("res://persistence/p3_generation_envelope.gd")
const P1MonthStateScript := preload("res://domain/month_state.gd")
const P2StateScript := preload("res://domain/p2_month_state.gd")
const P3StateScript := preload("res://domain/p3_month_state.gd")
const StoreScript := preload("res://persistence/generation_store.gd")
const WriteResultScript := preload("res://persistence/write_result.gd")
const ControllerScript := preload("res://app/p4_month_controller.gd")
const RunTransactionScript := preload("res://app/run_transaction.gd")
const P1ControllerScript := preload("res://app/month_controller.gd")
const P2ControllerScript := preload("res://app/p2_month_controller.gd")
const P3ControllerScript := preload("res://app/p3_month_controller.gd")
const P1ReplayScript := preload("res://app/replay_diagnostic.gd")
const P2ReplayScript := preload("res://app/p2_replay_diagnostic.gd")
const P3ReplayScript := preload("res://app/p3_replay_diagnostic.gd")
const ReplayScript := preload("res://app/p4_replay_diagnostic.gd")
const FaultIOScript := preload("res://tests/fault_storage_io.gd")

const TEST_ROOT := "user://p4_tests"
const GEN0 := "gen_00000000000000000000.tgsave"
const GEN1 := "gen_00000000000000000001.tgsave"
const GEN1_R1 := "gen_00000000000000000001.r1.tgsave"
const GEN2 := "gen_00000000000000000002.tgsave"

## Month 1: jobs 18, high farm with 2 workers (eligible: coin 40, stone 24,
## wood 30 at the opening).
const CHOICES_A := {
	"assign_food": 10, "assign_stone": 3, "assign_wood": 5,
	"commission_kind": "farm", "commission_priority": "high", "commission_workers": 2,
}
## Month 1: overridden normal quarry with 3 workers.
const CHOICES_B := {
	"assign_food": 6,
	"commission_kind": "quarry", "commission_workers": 3, "commission_reserve": true,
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


## Fault IO whose temp read-back corruption alters P4 text.
class P4FaultIO extends "res://tests/fault_storage_io.gd":
	var corrupt_p4_temp_readback := false

	func read_text(path: String, max_bytes: int) -> Dictionary:
		var result := super.read_text(path, max_bytes)
		if corrupt_p4_temp_readback and path.ends_with(".tmp") and result["error"] == OK:
			result["text"] = (result["text"] as String).replace("wood", "Wood")
		return result


func _initialize() -> void:
	_test_new_run_and_reopen()
	_test_storage_isolation()
	_test_first_month_accounting()
	_test_controller_project_api()
	_test_overview_model()
	_test_seal_once_and_stale_token()
	_test_override_and_commission_reset_after_seal()
	_test_pause_cancel_and_reopen()
	_test_reentrant_seal_is_busy()
	_test_write_failure_retry_and_discard()
	_test_readback_faults()
	_test_promotion_faults()
	_test_crash_before_promotion_restart()
	_test_corrupt_and_malformed()
	_test_unsupported_fails_closed()
	_test_conflicting_generations()
	_test_stock_limit_rejection()
	_test_restart_continuation_and_digest()
	_remove_tree(TEST_ROOT)
	print("test_p4_persistence: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


# --- Harness ------------------------------------------------------------------

func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + label)


func _check_eq(actual: Variant, expected: Variant, label: String) -> void:
	_checks += 1
	if typeof(actual) != typeof(expected) or actual != expected:
		_failures += 1
		printerr("FAIL: %s\n  expected: %s\n  actual:   %s" % [label, expected, actual])


func _canon(value: Variant) -> String:
	return JSON.stringify(value, "", true)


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
	return WireScript.canonical_text(outcome, RulesScript.outcome_schema())


## Pure (storage-free) resolution of one month from baseline with edits.
func _pure_resolve(baseline: StateScript, edits: Dictionary) -> Dictionary:
	var errors: Array[String] = []
	var plan := PlanScript.from_baseline(baseline, errors)
	if not plan.apply_edits(edits, errors):
		printerr("pure edits rejected: ", errors)
	var resolution := ResolverScript.resolve(baseline, plan.freeze())
	return {"state": resolution.get_state(), "outcome": resolution.get_outcome()}


func _seal_with(controller: ControllerScript, edits: Dictionary) -> bool:
	if not edits.is_empty() and not controller.apply_edits(edits):
		printerr("edits rejected: ", controller.get_errors())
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
	_check_eq(ControllerScript.Phase.keys(), RunTransactionScript.Phase.keys(), "P4 phases mirror RunTransaction")
	_check_eq(ControllerScript.Phase.values(), RunTransactionScript.Phase.values(), "P4 phase values mirror RunTransaction")
	var dir := _fresh_dir("new_run")
	_remove_tree(dir)
	var controller := _controller(dir)
	_check(controller.open(), "open on missing directory creates new P4 run")
	_check_eq(controller.get_phase(), ControllerScript.Phase.READY, "new run ready")
	_check(controller.get_baseline().equals(StateScript.make_fixture()), "new run baseline is the P4 fixture")
	_check_eq([controller.get_seal_token(), controller.get_baseline().projects.size()], [0, 0], "initial token, no projects")
	_check_eq(_canon(controller.get_action_points()), _canon({"per_month": 1, "reserved": 0, "available": 1, "spent_at_seal": 0}), "current action point available")
	_check(controller.get_last_outcome().is_empty() and controller.get_last_summary().is_empty(), "initial generation has no outcome")
	_check_eq(_finals(dir), [GEN0] as Array[String], "initial generation file written")
	_check(_temps(dir).is_empty(), "no temp left after initial write")
	var text := _read_raw(dir + "/" + GEN0)
	_check(text.contains("\"envelope_version\":\"4\"") and text.contains("\"run_kind\":\"p4_projects\""), "P4 file carries envelope version 4 and run kind")
	_check(EnvelopeScript.decode(text).is_valid(), "initial file decodes as P4")
	_check(P1EnvelopeScript.decode(text).is_unsupported(), "P1 decoder classifies a P4 file as unsupported")
	_check(P2EnvelopeScript.decode(text).is_unsupported(), "P2 decoder classifies a P4 file as unsupported")
	_check(P3EnvelopeScript.decode(text).is_unsupported(), "P3 decoder classifies a P4 file as unsupported")
	_check_eq(CodecScript.new().get_run_kind(), "p4_projects", "codec run kind")
	var reopened := _opened(dir)
	_check(reopened.get_baseline().equals(controller.get_baseline()), "reopen loads existing P4 run")
	_check_eq(_finals(dir), [GEN0] as Array[String], "reopen does not create a new run")


func _test_storage_isolation() -> void:
	_check_eq(ControllerScript.new().get_directory(), "user://towngame/p4_active_run", "P4 default directory")
	for other in [StoreScript.DEFAULT_DIRECTORY, P2ControllerScript.DEFAULT_DIRECTORY, P3ControllerScript.DEFAULT_DIRECTORY]:
		_check(ControllerScript.DEFAULT_DIRECTORY != other, "P4 directory differs from %s" % other)
	_check(ControllerScript.is_allowed_directory(ControllerScript.DEFAULT_DIRECTORY), "P4 default directory allowed")
	_check(ControllerScript.is_allowed_directory(TEST_ROOT + "/x"), "test directory allowed")
	for bad in [StoreScript.DEFAULT_DIRECTORY, P2ControllerScript.DEFAULT_DIRECTORY, P3ControllerScript.DEFAULT_DIRECTORY,
			P3ControllerScript.DEFAULT_DIRECTORY + "/inner", "user://TownGame/P3_Active_Run", "user://towngame/./p3_active_run",
			"user://towngame", "user://", ""]:
		_check(not ControllerScript.is_allowed_directory(bad), "P4 refuses directory '%s'" % bad)

	for taken in [StoreScript.DEFAULT_DIRECTORY, P2ControllerScript.DEFAULT_DIRECTORY, P3ControllerScript.DEFAULT_DIRECTORY]:
		var deny := DenyIO.new()
		var refused := ControllerScript.new(taken, deny)
		_check(not refused.open(), "P4 controller on %s does not open" % taken)
		_check_eq(refused.get_phase(), ControllerScript.Phase.FAILED_CLOSED, "refusal of %s fails closed" % taken)
		_check(_any_contains(refused.get_errors(), "P1, P2 or P3 save location"), "refusal of %s reported" % taken)
		_check(deny.paths.is_empty(), "refusal of %s performs no storage access" % taken)
		_check(refused.get_baseline() == null and not refused.can_seal() and not refused.commission_project("farm"), "refused run is not playable")
		_check_eq(refused.get_overview()["seal"]["status"], "unavailable", "refused run overview says unavailable")

	# P1, P2 and P3 runs next to a P4 run: the P4 run only touches its own directory.
	var p1_dir := _fresh_dir("isolation_p1")
	var p1 := P1ControllerScript.new(StoreScript.new(p1_dir))
	p1.open()
	p1.apply_edits({"sample_a": 20})
	_check(p1.seal(p1.get_seal_token()), "P1 run sealed before P4 activity")
	var p2_dir := _fresh_dir("isolation_p2")
	var p2 := P2ControllerScript.new(p2_dir)
	p2.open()
	p2.set_claim("claim_a", "wood", 3, "normal")
	_check(p2.seal(p2.get_seal_token()), "P2 run sealed before P4 activity")
	var p3_dir := _fresh_dir("isolation_p3")
	var p3 := P3ControllerScript.new(p3_dir)
	p3.open()
	p3.set_assignment("food", 10)
	_check(p3.seal(p3.get_seal_token()), "P3 run sealed before P4 activity")
	var p1_files := _snapshot(p1_dir)
	var p2_files := _snapshot(p2_dir)
	var p3_files := _snapshot(p3_dir)

	var p4_dir := _fresh_dir("isolation_p4")
	var io := RecordingIO.new()
	var p4 := _opened(p4_dir, io)
	_check(_seal_with(p4, CHOICES_A), "P4 run seals")
	_opened(p4_dir, io)
	var outside: Array[String] = []
	for path in io.paths:
		if path != p4_dir and not path.begins_with(p4_dir + "/"):
			outside.append(path)
	_check(not io.paths.is_empty() and outside.is_empty(), "P4 startup/seal/reopen access only the P4 directory %s" % [outside])
	_check_eq(_snapshot(p1_dir), p1_files, "P1 files byte-identical after P4 activity")
	_check_eq(_snapshot(p2_dir), p2_files, "P2 files byte-identical after P4 activity")
	_check_eq(_snapshot(p3_dir), p3_files, "P3 files byte-identical after P4 activity")
	_check(P1ControllerScript.new(StoreScript.new(p1_dir)).open(), "P1 run still reopens")
	var p3_again := P3ControllerScript.new(p3_dir)
	_check(p3_again.open() and p3_again.get_baseline().month == 2, "P3 run still reopens at its own month")
	var p2_again := P2ControllerScript.new(p2_dir)
	_check(p2_again.open() and p2_again.get_baseline().month == 2, "P2 run still reopens at its own month")

	# Older files placed in a P4 directory: fail closed, never migrated or reset.
	for kind in ["P1", "P2", "P3"]:
		var source: Dictionary = p1_files if kind == "P1" else (p2_files if kind == "P2" else p3_files)
		var cross := _fresh_dir(kind.to_lower() + "_file_in_p4")
		_write_raw(cross + "/" + GEN0, source[GEN0])
		var foreign := _controller(cross)
		_check(not foreign.open(), "P4 open fails on a %s generation file" % kind)
		_check_eq(foreign.get_phase(), ControllerScript.Phase.FAILED_CLOSED, "%s file in P4 directory fails closed" % kind)
		_check(_any_contains(foreign.get_errors(), "%s generation file" % kind), "%s file reported, not migrated" % kind)
		_check_eq(_snapshot(cross), {GEN0: source[GEN0]}, "%s file left untouched and nothing created" % kind)

	# A P4 file placed in a P3 directory: the P3 run fails closed too.
	var p4_gen0 := _read_raw(p4_dir + "/" + GEN0)
	var cross_p3 := _fresh_dir("p4_file_in_p3")
	_write_raw(cross_p3 + "/" + GEN0, p4_gen0)
	var p3_foreign := P3ControllerScript.new(cross_p3)
	_check(not p3_foreign.open() and _any_contains(p3_foreign.get_errors(), "unsupported"), "P3 open fails closed on a P4 file")
	_check_eq(_snapshot(cross_p3), {GEN0: p4_gen0}, "P3 run wrote nothing over the P4 file")
	var cross_p2 := _fresh_dir("p4_file_in_p2")
	_write_raw(cross_p2 + "/" + GEN0, p4_gen0)
	_check(not P2ControllerScript.new(cross_p2).open(), "P2 open fails closed on a P4 file")

	var mixed := _fresh_dir("mixed_kinds")
	_seal_with(_opened(mixed), CHOICES_A)
	_write_raw(mixed + "/" + GEN2, p3_files[GEN1])
	var mixed_controller := _controller(mixed)
	_check(not mixed_controller.open() and mixed_controller.get_phase() == ControllerScript.Phase.FAILED_CLOSED, "P3 file among P4 generations fails closed")


# --- Plan / seal --------------------------------------------------------------

func _test_first_month_accounting() -> void:
	var dir := _fresh_dir("first_month")
	var controller := _opened(dir)
	_check(_seal_with(controller, CHOICES_A), "first month sealed")
	var b := controller.get_baseline()
	# Production food 20, stone 3, wood 10; coin +3. Needs food 12, heating 4.
	# High farm: coin 10, stone 2, wood 6 up front + 2 units (2 wood).
	# Housing 1 unit (wood 4, stone 2) with 3 of the 4 free workers.
	_check_eq(_canon(b.stocks), _canon({"coin": 33, "food": 68, "stone": 23, "wood": 24}), "first month stocks")
	_check_eq(_canon(b.projects), _canon([{"commissioned_month": 1, "id": "project_000001", "kind": "farm", "priority": "high", "progress": 2, "workers": 2}]), "first month project")
	_check_eq([b.housing_units, b.population["adults"], b.next_project_seq, b.month], [11, 27, 2, 2], "first month housing, immigration, project number")
	var last := controller.get_last_summary()
	_check_eq([last["month"], last["action_points"]["spent"], last["commission"]["label"]], [1, 1, "Farm #1"], "last sealed month summary")


func _test_controller_project_api() -> void:
	var dir := _fresh_dir("project_api")
	var io := FaultIOScript.new()
	var controller := _opened(dir, io)
	var before := controller.get_baseline().to_json_text()
	var options := controller.get_commission_options()
	_check_eq([options.size(), options[0]["kind"], options[0]["eligible"], options[1]["kind"], options[1]["eligible"]], [2, "farm", true, "quarry", true], "both kinds available at the start")
	_check_eq(_canon(options[0]["upfront_cost"]), _canon({"coin": 10, "food": 0, "stone": 2, "wood": 6}), "catalogue shows the upfront bundle")
	_check(controller.commission_project("farm", 2, "high"), "commission farm")
	_check_eq(_canon(controller.get_pending_commission()), _canon({"kind": "farm", "label": "New Farm", "id": "project_000001", "workers": 2, "priority": "high", "reserve": false}), "pending commission")
	_check_eq(_canon(controller.get_action_points()), _canon({"per_month": 1, "reserved": 1, "available": 0, "spent_at_seal": 1}), "action point reserved; the forecast funds it")
	_check(not controller.commission_project("quarry") and _any_contains(controller.get_errors(), "no action point left"), "second commission refused")
	_check_eq(controller.get_pending_commission()["kind"], "farm", "refused command changes nothing")
	_check(controller.set_commission_workers(4) and controller.set_commission_priority("low") and controller.set_commission_override(true), "adjust the pending commission")
	_check(not controller.set_commission_workers(5) and _any_contains(controller.get_errors(), "at most 4"), "farm max workers enforced")
	_check(controller.cancel_commission(), "cancel the pending proposal")
	_check_eq(_canon(controller.get_action_points()), _canon({"per_month": 1, "reserved": 0, "available": 1, "spent_at_seal": 0}), "action point restored")
	_check(not controller.cancel_commission() and _any_contains(controller.get_errors(), "no new project"), "nothing left to cancel")
	_check(controller.pending_changes().is_empty() and not controller.has_override(), "cancelling restores the baseline values")
	_check(controller.undo() and controller.get_pending_commission()["workers"] == 4, "undo brings the proposal back")
	_check(controller.reset_subpage("commission") and controller.get_pending_commission().is_empty() and not controller.has_override(), "reset commission subpage")
	_check(not controller.set_assignment("food", 30) and _any_contains(controller.get_errors(), "adults available"), "shared workforce enforced through the controller")
	var wf := controller.get_workforce_plan()
	_check_eq([wf["adults"], wf["assigned_total"], wf["unassigned"], wf["commission_workers"]], [24, 14, 10, 0], "workforce plan")
	_check_eq(io.write_calls, 1, "planning performs no writes")
	_check_eq(controller.get_baseline().to_json_text(), before, "planning leaves baseline unchanged")

	_check(controller.commission_project("farm", 2, "normal") and controller.seal(controller.get_seal_token()), "seal a commission")
	var projects := controller.get_projects()
	_check_eq(projects.size(), 1, "one committed project")
	var p: Dictionary = projects[0]
	_check_eq([p["id"], p["label"], p["progress"], p["work_units"], p["remaining_units"], p["max_workers"]], ["project_000001", "Farm #1", 2, 8, 6, 4], "committed project view")
	_check_eq(_canon(p["committed"]), _canon({"workers": 2, "priority": "normal"}), "committed settings")
	_check_eq(_canon(p["planned"]), _canon({"workers": 2, "priority": "normal", "reserve": false, "cancel": false, "paused": false}), "planned settings start at the committed ones")
	_check_eq(p["forecast"]["status"], "progressed", "forecast status for the project")
	_check(controller.get_pending_commission().is_empty() and controller.get_action_points()["available"] == 1, "next month: no commission, one action point")
	_check(controller.set_project_workers("project_000001", 4) and controller.set_project_priority("project_000001", "high") and controller.set_project_override("project_000001", true), "free project actions")
	p = controller.get_projects()[0]
	_check_eq(_canon(p["planned"]), _canon({"workers": 4, "priority": "high", "reserve": true, "cancel": false, "paused": false}), "planned settings differ from committed")
	_check_eq(_canon(p["committed"]), _canon({"workers": 2, "priority": "normal"}), "committed settings unchanged by planning")
	_check(controller.get_action_points()["available"] == 1, "free actions do not use the action point")
	_check(controller.pause_project("project_000001") and controller.get_projects()[0]["planned"]["paused"], "pause")
	_check(controller.cancel_project("project_000001"), "cancel committed project")
	p = controller.get_projects()[0]
	_check(p["planned"]["cancel"] and p["planned"]["workers"] == 0 and not p["planned"]["reserve"] and p["forecast"]["status"] == "cancelled", "planned cancellation visible")
	_check(controller.restore_project("project_000001") and controller.get_projects()[0]["planned"]["paused"], "withdraw the cancellation (paused)")
	_check(not controller.set_project_workers("project_000009", 1), "unknown project rejected")
	_check(not controller.set_project_workers("project_000001", 5) and _any_contains(controller.get_errors(), "at most 4"), "max workers through the controller")
	_check(controller.restore_default_protection() and not controller.has_override(), "restore default protection")
	_check_eq(_canon(controller.get_buildings()), _canon({"buildings": {"farm": 0, "quarry": 0}, "capacity": {"food": 30, "stone": 30, "wood": 40}, "base_capacity": {"food": 30, "stone": 30, "wood": 40}}), "buildings view")
	_check(controller.reset_all() and controller.pending_changes().is_empty(), "reset all")


func _test_overview_model() -> void:
	var dir := _fresh_dir("overview")
	var io := FaultIOScript.new()
	var controller := _opened(dir, io)
	controller.commission_project("quarry", 1)
	var overview := controller.get_overview()
	_check_eq(P2WireScript.sorted_keys(overview), ["action_points", "buildings", "capacity", "commission", "events", "forecast_errors", "housing", "migration",
		"month", "needs", "next_month", "overrides", "pending_commission", "population", "projects", "seal", "stocks", "unassigned", "warnings", "workforce"], "overview sections")
	_check_eq(_canon(overview["seal"]), _canon({"status": "ready", "can_seal": true, "token": 0}), "overview seal status ready")
	_check_eq([overview["month"], overview["unassigned"], overview["pending_commission"]["kind"], overview["commission"]["status"]], [1, 9, "quarry", "progressed"], "overview values")
	_check((overview["forecast_errors"] as Array).is_empty(), "no forecast errors for a valid plan")
	io.fail_write = true
	controller.seal(controller.get_seal_token())
	_check_eq(controller.get_overview()["seal"]["status"], "save_failed", "overview reports a failed save")
	io.fail_write = false
	_check(controller.retry_save(), "retry after overview check")
	_check_eq([controller.get_overview()["month"], controller.get_baseline().projects.size()], [2, 1], "overview moves to the next month with the project")


func _test_seal_once_and_stale_token() -> void:
	var dir := _fresh_dir("seal_once")
	var controller := _opened(dir)
	var token := controller.get_seal_token()
	controller.apply_edits(CHOICES_A)
	_check(controller.seal(token), "seal commits")
	_check_month2_matches(controller, CHOICES_A, "after seal")
	_check(not controller.seal(token) and _any_contains(controller.get_errors(), "stale"), "repeated tap with stale token rejected")
	_check_eq([controller.get_baseline().month, controller.get_baseline().projects.size(), controller.get_baseline().next_project_seq], [2, 1, 2], "one month, one project, one action point")
	_check_eq(_finals(dir), [GEN0, GEN1] as Array[String], "exactly one new generation file")
	var reopened := _opened(dir)
	_check(reopened.get_baseline().equals(controller.get_baseline()), "no double charge or double project after double seal")
	_check_month2_matches(reopened, CHOICES_A, "cold reopen")


func _test_override_and_commission_reset_after_seal() -> void:
	var dir := _fresh_dir("override_reset")
	var controller := _opened(dir)
	controller.commission_project("farm", 1)
	var restarted := _opened(dir)
	_check(restarted.get_pending_commission().is_empty() and restarted.get_action_points()["reserved"] == 0, "unsealed proposal discarded on reopen")
	_check(_seal_with(restarted, CHOICES_B), "seal an overridden commission")
	_check_eq(restarted.get_last_outcome()["record"]["override_projects"], ["commission"], "override applied in the sealed month")
	_check(not restarted.has_override() and restarted.pending_changes().is_empty() and restarted.get_pending_commission().is_empty(), "override and proposal reset after sealing")
	var cold := _opened(dir)
	_check(not cold.has_override(), "override not inherited after cold reopen")
	_check_eq([cold.get_plan_values()["project_000001_workers"], cold.get_plan_values()["assign_food"]], [3, 6], "project workers and assignments persisted across reopen")
	_check_month2_matches(cold, CHOICES_B, "override month after reopen")


func _test_pause_cancel_and_reopen() -> void:
	var dir := _fresh_dir("pause_cancel")
	var controller := _opened(dir)
	_check(_seal_with(controller, CHOICES_A), "month 1: commission")
	_check(controller.pause_project("project_000001") and controller.seal(controller.get_seal_token()), "month 2: pause")
	var reopened := _opened(dir)
	var paused: Dictionary = reopened.get_baseline().projects[0]
	_check_eq([paused["progress"], paused["workers"], reopened.get_projects()[0]["planned"]["paused"]], [2, 0, true], "paused project kept its progress across reopen")
	_check(reopened.cancel_project("project_000001") and reopened.seal(reopened.get_seal_token()), "month 3: cancel")
	var after := _opened(dir)
	_check_eq([after.get_baseline().projects.size(), after.get_baseline().next_project_seq, after.get_baseline().buildings["farm"]], [0, 2, 0], "cancelled: removed, number kept, no building")
	_check(after.commission_project("quarry", 1) and after.get_pending_commission()["id"] == "project_000002", "new project gets a fresh number after cancel and reopen")
	_check(after.seal(after.get_seal_token()) and _opened(dir).get_baseline().projects[0]["id"] == "project_000002", "fresh number sealed")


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
		inner.append(controller.commission_project("quarry"))
		inner.append(controller.cancel_commission())
		inner.append(controller.set_project_workers("project_000001", 1))
		inner.append(controller.reset_all())
		inner.append(controller.undo())
		inner.append(controller.retry_save())
		inner.append(controller.reconcile())
	_check(controller.seal(token), "outer seal commits")
	io.before_write = Callable()
	_check_eq(inner, [true, false, false, false, false, false, false, false, false, false], "reentrant commands rejected while busy")
	_check_eq(io.write_calls, 2, "one write for initial + one for the seal")
	_check_month2_matches(controller, CHOICES_A, "busy guard")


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
	_check(controller.get_baseline().equals(before), "previous baseline still shown (nothing charged, no project)")
	_check(not controller.can_seal() and not controller.commission_project("quarry"), "plan locked while save failed")
	_check_eq(_finals(dir), [GEN0] as Array[String], "no generation written")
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
	_check_eq(discard.get_pending_commission()["kind"], "farm", "plan (with its proposal) kept after discard")
	_check(discard.seal(discard.get_seal_token()), "seal again after discard")
	_check_month2_matches(discard, CHOICES_A, "after discard and reseal")
	var restarted := _opened(dir2)
	_check(_any_contains(restarted.get_diagnostics(), "incomplete temporary"), "partial temp ignored with diagnostic")
	_check_month2_matches(restarted, CHOICES_A, "restart after full storage")


func _test_readback_faults() -> void:
	for fault in ["silent_truncate", "corrupt_p4_temp_readback"]:
		var dir := _fresh_dir("readback_" + fault)
		var io := P4FaultIO.new()
		var controller := _opened(dir, io)
		controller.apply_edits(CHOICES_A)
		var renames_before := io.rename_calls
		io.set(fault, true)
		_check(not controller.seal(controller.get_seal_token()), "%s: seal fails" % fault)
		_check_eq(controller.get_phase(), ControllerScript.Phase.SAVE_FAILED, "%s: save failed" % fault)
		_check(_any_contains(controller.get_errors(), "read-back"), "%s: read-back mismatch reported" % fault)
		_check_eq(io.rename_calls - renames_before, 0, "%s: never promoted" % fault)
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
	_check_eq([controller.get_baseline().month, controller.get_baseline().projects.size()], [1, 0], "uncertain promotion: next month not shown")
	_check(not controller.seal(controller.get_seal_token()) and not controller.retry_save(), "uncertain promotion: seal and blind retry blocked")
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
	_check(not controller.reconcile() and _any_contains(controller.get_errors(), "not visible"), "dead storage is never read as not saved")
	io.die_before_rename = false
	io.dead = false
	_check(not controller.reconcile() and controller.get_phase() == ControllerScript.Phase.SAVE_FAILED, "absent -> safe retry allowed")
	_check(controller.retry_save(), "retry writes the same resolution")
	_check_month2_matches(controller, CHOICES_A, "absent reconcile retry")

	dir = _fresh_dir("promotion_crash")
	io = FaultIOScript.new()
	controller = _opened(dir, io)
	controller.apply_edits(CHOICES_B)
	io.die_after_rename = true
	_check(not controller.seal(controller.get_seal_token()), "crash after promotion: not exposed in dying process")
	var restarted := _opened(dir)
	_check_month2_matches(restarted, CHOICES_B, "restart after promotion crash shows the saved result (no reroll)")
	_check(not restarted.has_override() and restarted.get_pending_commission().is_empty(), "restart after crash starts with no override or proposal")


func _test_crash_before_promotion_restart() -> void:
	var dir := _fresh_dir("crash_before_promotion")
	var io := FaultIOScript.new()
	var controller := _opened(dir, io)
	controller.apply_edits(CHOICES_A)
	io.die_after_temp_write = true
	controller.seal(controller.get_seal_token())
	var restarted := _opened(dir)
	_check_eq([restarted.get_baseline().generation, restarted.get_baseline().projects.size()], [0, 0], "restart at previous generation, no project")
	_check(_any_contains(restarted.get_diagnostics(), "incomplete temporary"), "orphan temp reported")
	_check(restarted.pending_changes().is_empty() and restarted.get_action_points()["available"] == 1, "unsealed plan discarded; action point available")
	_check(_seal_with(restarted, CHOICES_A), "seal after restart")
	_check_month2_matches(restarted, CHOICES_A, "restart continuation")


# --- Corrupt / unsupported / ambiguous storage --------------------------------

const MUTATIONS := [
	"closing mismatch", "production tampered", "upfront tampered", "stock and closing together", "draws used",
	"numeric from_month", "extra outcome key", "missing outcome key", "null outcome", "extra record key",
	"order tampered", "commission status", "commission paid", "action point spent", "plan tampered",
	"override flipped", "opening tampered", "opening month", "projects after tampered", "state project progress",
	"state project workers", "state project removed", "state next number", "state buildings", "project id renamed",
	"header month", "state month", "population tampered", "assignments tampered", "streak tampered",
	"inputs tampered", "bool as text", "limited_by unsorted", "unknown resource in ledger",
]


## Applies one semantic corruption to a parsed P4 generation payload (resealed
## by the caller so only content validation can catch it).
func _mutate(label: String, d: Dictionary) -> void:
	var outcome: Dictionary = d["outcome"]
	var record: Dictionary = outcome["record"]
	match label:
		"closing mismatch":
			record["ledger"]["wood"]["closing"] = "999"
		"production tampered":
			record["ledger"]["food"]["production"] = "99"
		"upfront tampered":
			record["ledger"]["wood"]["project_upfront_paid"] = "5"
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
		"commission status":
			record["commission"]["status"] = "blocked"
		"commission paid":
			record["commission"]["upfront"]["wood"]["paid"] = "0"
		"action point spent":
			record["action_points"]["spent"] = "0"
		"plan tampered":
			record["plan"]["commission"]["workers"] = "3"
		"override flipped":
			record["plan"]["commission"]["reserve"] = true
		"opening tampered":
			record["opening"]["stocks"]["wood"] = "31"
		"opening month":
			record["opening"]["month"] = "2"
		"projects after tampered":
			record["projects_after"][0]["progress"] = "3"
		"state project progress":
			d["state"]["projects"][0]["progress"] = "3"
		"state project workers":
			d["state"]["projects"][0]["workers"] = "1"
		"state project removed":
			d["state"]["projects"] = []
		"state next number":
			d["state"]["next_project_seq"] = "1"
		"state buildings":
			d["state"]["buildings"]["farm"] = "1"
		"project id renamed":
			d["state"]["projects"][0]["id"] = "project_000002"
		"header month":
			d["month"] = "5"
		"state month":
			d["state"]["month"] = "3"
		"population tampered":
			d["state"]["population"]["adults"] = "30"
		"assignments tampered":
			d["state"]["assignments"]["food"] = "9"
		"streak tampered":
			d["state"]["hardship_streak"] = "1"
		"inputs tampered":
			d["state"]["fixture_inputs"]["project_kinds"]["farm"]["work_units"] = "9"
		"bool as text":
			record["commission"]["new"] = "true"
		"limited_by unsorted":
			record["housing"]["limited_by"] = ["workers", "wood"]
		"unknown resource in ledger":
			record["ledger"]["iron"] = record["ledger"]["wood"].duplicate()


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

	var tampered_dir := _fresh_dir("tampered_latest")
	_seal_with(_opened(tampered_dir), CHOICES_A)
	var tampered := _read_raw(tampered_dir + "/" + GEN1).replace("\"progress\":\"2\"", "\"progress\":\"7\"")
	_check(tampered != _read_raw(tampered_dir + "/" + GEN1), "tamper target found")
	_write_raw(tampered_dir + "/" + GEN1, tampered)
	var tampered_controller := _opened(tampered_dir)
	_check_eq(tampered_controller.get_baseline().generation, 0, "tampered latest ignored")
	_check(_any_contains(tampered_controller.get_diagnostics(), "digest mismatch"), "tampering reported as digest mismatch")

	var mutation_dir := _fresh_dir("malformed_outcome")
	_seal_with(_opened(mutation_dir), CHOICES_A)
	var good_text := _read_raw(mutation_dir + "/" + GEN1)
	_check(EnvelopeScript.decode(good_text).is_valid(), "saved P4 generation decodes")
	for label in MUTATIONS:
		var payload: Dictionary = JSON.parse_string(good_text)
		_mutate(label, payload)
		var envelope := EnvelopeScript.decode(EnvelopeScript.seal_payload(payload))
		_check_eq(envelope.get_status(), EnvelopeScript.Status.CORRUPT, "decode rejects sealed file with " + label)
	var gen0_payload: Dictionary = JSON.parse_string(_read_raw(mutation_dir + "/" + GEN0))
	gen0_payload["outcome"] = (JSON.parse_string(good_text) as Dictionary)["outcome"]
	_check_eq(EnvelopeScript.decode(EnvelopeScript.seal_payload(gen0_payload)).get_status(), EnvelopeScript.Status.CORRUPT, "decode rejects outcome on generation 0")

	var bad: Dictionary = JSON.parse_string(good_text)
	bad["outcome"]["record"]["commission"]["work_done"] = "1"
	_write_raw(mutation_dir + "/" + GEN1, EnvelopeScript.seal_payload(bad))
	var reopened := _opened(mutation_dir)
	_check_eq(reopened.get_baseline().generation, 0, "inconsistent project record ignored")
	_check(_any_contains(reopened.get_diagnostics(), "outcome"), "inconsistent record diagnosed")

	var store_dir := _fresh_dir("malformed_write")
	var store := StoreScript.new(store_dir, null, CodecScript.new())
	_check(store.write_generation(StateScript.make_fixture(), {}).is_committed(), "P4 codec writes initial generation")
	var next := _pure_resolve(StateScript.make_fixture(), CHOICES_A)
	var good_outcome: Dictionary = next["outcome"]
	var bad_outcomes := []
	var o := good_outcome.duplicate(true)
	o["record"]["commission"]["progress_after"] = 3
	bad_outcomes.append(o)
	o = good_outcome.duplicate(true)
	o["draws_used"] = 1
	bad_outcomes.append(o)
	o = good_outcome.duplicate(true)
	o["record"]["ledger"]["wood"]["closing"] = 24.0
	bad_outcomes.append(o)
	o = good_outcome.duplicate(true)
	o["record"]["projects_after"] = []
	bad_outcomes.append(o)
	o = good_outcome.duplicate(true)
	o.erase("record")
	bad_outcomes.append(o)
	bad_outcomes.append({})
	for bad_outcome in bad_outcomes:
		var result := store.write_generation(next["state"], bad_outcome)
		_check(not result.is_committed() and not result.errors.is_empty(), "store rejects malformed P4 outcome %s" % [bad_outcome.keys()])
	_check(not store.write_generation(P1MonthStateScript.make_fixture(), {}).is_committed(), "P4 store refuses a P1 state")
	_check(not store.write_generation(P2StateScript.make_fixture(), {}).is_committed(), "P4 store refuses a P2 state")
	_check(not store.write_generation(P3StateScript.make_fixture(), {}).is_committed(), "P4 store refuses a P3 state")
	var overassigned := StateScript.make_fixture()
	overassigned.population["adults"] = 5
	_check(not store.write_generation(overassigned, {}).is_committed(), "P4 store refuses an over-assigned state")
	_check_eq(_files(store_dir, ""), [GEN0] as Array[String], "malformed writes wrote no files")
	_check(store.write_generation(next["state"], good_outcome).is_committed(), "valid outcome still writes")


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
			return JSON.stringify({"format": EnvelopeScript.FORMAT, "envelope_version": "5", "anything": "x"})
		"envelope run kind":
			payload["run_kind"] = "p5_future"
		"state schema":
			payload["state"]["schema_version"] = "2"
		"state run kind":
			payload["state"]["run_kind"] = "p3_workforce"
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


func _test_stock_limit_rejection() -> void:
	var dir := _fresh_dir("stock_limit")
	var initial := StateScript.make_fixture()
	initial.stocks["food"] = RulesScript.STOCK_MAX - 1
	var store := StoreScript.new(dir, null, CodecScript.new())
	_check(store.write_generation(initial, {}).is_committed(), "custom initial P4 generation written")
	var controller := _opened(dir)
	_check_eq(controller.get_baseline().stocks["food"], RulesScript.STOCK_MAX - 1, "large stock exact after load")
	_check(not controller.get_forecast().is_ok() and not (controller.get_overview()["forecast_errors"] as Array).is_empty(), "forecast reports the stock limit")
	_check(not _seal_with(controller, CHOICES_A) and _any_contains(controller.get_errors(), "stock limit"), "month exceeding the stock limit is not sealed")
	_check_eq([controller.get_phase(), _finals(dir).size()], [ControllerScript.Phase.READY, 1], "rejection keeps the month open and writes nothing")
	_check(controller.set_assignment("food", 0) and controller.get_forecast().is_ok(), "the player can fix the plan and forecast again")


# --- Restart continuation / digest --------------------------------------------

func _test_restart_continuation_and_digest() -> void:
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
			printerr("P4 continuation failed at month %d: " % month, controller.get_errors())
			break
	_check(all_ok, "100 P4 months sealed through the controller with restarts")
	var final_state := _opened(dir).get_baseline()
	_check_eq(final_state.month, 101, "continuation reached month 101")
	_check(final_state.equals(pure[100]), "restart continuation equals uninterrupted replay")

	var history_ok := true
	for generation in range(0, 101):
		var envelope := EnvelopeScript.decode(_read_raw(dir + "/" + StoreScript.final_name(generation)))
		if not envelope.is_valid() or not envelope.get_state().equals(pure[generation]):
			history_ok = false
			printerr("P4 generation %d differs from uninterrupted replay: %s" % [generation, envelope.get_errors()])
	_check_eq(_finals(dir).size(), 101, "every generation retained")
	_check(history_ok, "every saved generation equals the uninterrupted replay")

	var diagnostic := ReplayScript.run()
	var digest: String = diagnostic["sha256"]
	_check(diagnostic["complete"] and diagnostic["errors"].is_empty(), "diagnostic replays 100 months")
	_check_eq(final_state.to_json_text().sha256_text(), digest, "controller continuation digest equals diagnostic replay")
	print("P4 100-month digest (controller continuation): " + digest)
	if not ReplayScript.PINNED_SHA256.is_empty():
		_check(diagnostic["ok"], "P4 replay matches the pinned digest")

	var newest := dir + "/" + StoreScript.final_name(100)
	_write_raw(newest, "corrupted")
	var fallback := _opened(dir)
	_check_eq(fallback.get_baseline().generation, 99, "previous generation available when newest is corrupt")
	_check(_seal_with(fallback, ReplayScript.choices_for_month(100, fallback.get_baseline())), "re-seal month 100 from previous generation")
	_check_eq(fallback.get_baseline().to_json_text().sha256_text(), digest, "re-sealed month reproduces the digest (no reroll)")
	_check(FileAccess.file_exists(dir + "/gen_00000000000000000100.r1.tgsave"), "re-seal used an unused suffixed name")

	_check(P1ReplayScript.run()["ok"], "P1 golden replay still matches alongside P4")
	_check(P2ReplayScript.run()["ok"], "P2 golden replay still matches alongside P4")
	_check(P3ReplayScript.run()["ok"], "P3 golden replay still matches alongside P4")
