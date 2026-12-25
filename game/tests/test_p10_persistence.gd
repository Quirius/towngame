extends SceneTree
## Disposable P10 controller/persistence regressions. Run headless from game/.
## Every accessed save directory belongs to user://p10_tests/.

const ControllerScript := preload("res://app/p10_month_controller.gd")
const P9ControllerScript := preload("res://app/p9_month_controller.gd")
const CodecScript := preload("res://persistence/p10_generation_codec.gd")
const P9CodecScript := preload("res://persistence/p9_generation_codec.gd")
const RecordsCodec := preload("res://persistence/p10_records_codec.gd")
const EnvelopeScript := preload("res://persistence/generation_envelope.gd")
const StoreScript := preload("res://persistence/generation_store.gd")
const FaultIOScript := preload("res://tests/fault_storage_io.gd")
const RecordFaultIO := preload("res://tests/p10_record_fault_io.gd")
const RecordBook := preload("res://app/p10_record_book.gd")
const Chronicle := preload("res://domain/p10_chronicle.gd")
const Slot := preload("res://domain/p10_state.gd")
const Kind := preload("res://app/p10_run_kind.gd")
const Replay := preload("res://app/p10_replay_diagnostic.gd")
const PolicyReplay := preload("res://app/p9_replay_diagnostic.gd")
const P4Diagnostic := preload("res://app/p4_replay_diagnostic.gd")
const TEST_ROOT := "user://p10_tests"
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_test_slots_and_cold_reopen()
	_test_score_only_at_seal()
	_test_failed_write_and_reconcile()
	_test_codec_and_tampering()
	_test_foreign_files_and_refused_paths()
	_test_new_runs()
	_test_records_and_recovery()
	_test_challenge_isolation()
	_test_long_chronicle()
	_remove_tree(TEST_ROOT)
	print("test_p10_persistence: %d checks, %d failures" % [_checks, _failures])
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


func _opened(key: String, root: String, io: StorageIO = null) -> ControllerScript:
	var controller := ControllerScript.new(key, root, io)
	_check(controller.open(), "%s opens: %s" % [key, controller.get_errors()])
	return controller


func _finals(directory: String) -> int:
	var count := 0
	if DirAccess.dir_exists_absolute(directory):
		for file in DirAccess.get_files_at(directory):
			if file.ends_with(".tgsave"):
				count += 1
	return count


func _snapshot(directory: String) -> Dictionary:
	var texts: Dictionary = {}
	if DirAccess.dir_exists_absolute(directory):
		for file in DirAccess.get_files_at(directory):
			if file.ends_with(".tgsave"):
				texts[file] = FileAccess.get_file_as_string(directory + "/" + file)
	return texts


func _write(path: String, text: String) -> void:
	assert(path.begins_with(TEST_ROOT + "/"))
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	_check(file != null, "test fixture file opens")
	if file != null:
		file.store_string(text)
		file.close()


func _seal(controller: ControllerScript) -> bool:
	var sealed := controller.seal(controller.get_seal_token())
	_check(sealed, "seal %s" % [controller.get_errors()])
	return sealed


## In memory: route a slot through the P10 kind; schedule uses the P9 Normal
## choices and policy schedule. Returns {slot, outcome}.
func _memory_route(key: String, first: Dictionary, limit: int, schedule: bool) -> Dictionary:
	var kind := Replay.make_kind(key)
	var slot: Slot = kind.make_initial_state()
	var outcome := {}
	var errors: Array[String] = []
	for i in limit:
		if slot.is_finished():
			break
		var edits := first if i == 0 else {}
		if schedule:
			edits = P4Diagnostic.choices_for_month(slot.town.month, slot.town)
			edits.merge(PolicyReplay.normal_policy_edits(slot.town.month, slot))
		var plan: Variant = kind.open_plan(slot, errors)
		if not edits.is_empty() and not plan.apply_edits(edits, errors):
			_check(false, "route plan accepted %s" % [errors])
			break
		var step: Variant = kind.resolve(slot, plan.freeze())
		if not step.is_ok():
			_check(false, "route month resolves %s" % [step.get_errors()])
			break
		slot = step.get_state()
		outcome = step.get_outcome()
	return {"slot": slot, "outcome": outcome}


## Writes slot (with the outcome that produced it) as the only generation of dir.
func _write_slot(dir: String, slot: Slot, outcome: Dictionary) -> void:
	var store := StoreScript.new(dir, null, CodecScript.new(slot.slot_key))
	var write := store.write_generation(slot, outcome)
	_check(write.is_committed(), "prepared generation written %s" % [write.errors])


func _test_slots_and_cold_reopen() -> void:
	var root := _fresh("slots")
	var normal := _opened("normal", root)
	_eq(normal.get_directory(), root + "/normal", "Normal slot path")
	_eq([normal.get_run().serial, normal.get_run().name, normal.get_score(), normal.get_chronicle().size()], [1, "normal_run_000001", 0, 0], "Normal opens run 1 at 0")
	_eq(_finals(root + "/normal"), 1, "the opening is generation 0")
	_check(not DirAccess.dir_exists_absolute(root + "/records"), "reading empty records writes nothing")
	for i in 3:
		_seal(normal)
	var rows := normal.get_chronicle()
	_eq(rows.size(), 3, "one row per Seal")
	_eq(normal.get_score(), rows[2].total, "the score is the last running total")
	_eq(rows[0].points + rows[1].points + rows[2].points, rows[2].total, "the total is the exact sum")
	var draws := normal.get_political_draws()
	var reopened := _opened("normal", root)
	_eq(_canon(reopened.get_chronicle()), _canon(rows), "the Chronicle survives a cold reopen exactly")
	_eq([reopened.get_score(), reopened.get_political_draws(), reopened.get_run().months], [normal.get_score(), draws, 3], "reopening rerolls and adds nothing")
	var challenge := _opened("scoring", root)
	_eq([challenge.get_directory(), challenge.get_scenario(), challenge.get_climate().index], [root + "/scoring", "governance", 1252 * 12 + 5], "Score challenge opens in June 1252")
	_eq(challenge.get_challenge(), {"min_survived": 3, "sealed": 0, "status": "active", "survived": 0, "target": 150, "total": 0, "window": 3}, "challenge goal")
	_eq(_opened("normal", root).get_score(), normal.get_score(), "slots are independent")


func _test_score_only_at_seal() -> void:
	var root := _fresh("seal_timing")
	var controller := _opened("scoring", root)
	_check(controller.set_policies({"taxation": "normal", "rationing": "full"}) and controller.set_assignment("food", 5), "prepared plan")
	var estimate := controller.get_score_estimate()
	_eq([estimate.points, controller.get_score()], [50, 0], "the plan shows +50 if it survives; nothing scores before the Seal")
	var reopened := _opened("scoring", root)
	_check(reopened.policy_changes().is_empty() and reopened.get_score() == 0 and reopened.get_chronicle().is_empty(), "an unsealed plan is discarded on reopen, no score")
	_check(reopened.set_policies({"taxation": "normal", "rationing": "full"}) and reopened.set_assignment("food", 5), "plan again")
	var token := reopened.get_seal_token()
	_seal(reopened)
	_check(not reopened.seal(token), "a stale token cannot seal or score twice")
	_eq([reopened.get_score(), reopened.get_last_row().points], [50, estimate.points], "the sealed points equal the estimate")
	_check(not reopened.get_score_estimate().is_empty(), "the next plan has its own estimate")
	for i in 2:
		_seal(reopened)
	_eq([reopened.get_run().status, reopened.get_score(), reopened.is_terminal(), reopened.can_seal()], ["complete", 152, true, false], "prepared challenge complete")
	_check(reopened.get_score_estimate().is_empty() and reopened.get_forecast() == null, "no estimate after the end")
	_eq(reopened.get_objective().status, "complete", "the objective reports the P10 status")


func _test_failed_write_and_reconcile() -> void:
	var root := _fresh("faults")
	var io := FaultIOScript.new()
	var controller := _opened("scoring", root, io)
	controller.set_policies({"taxation": "normal", "rationing": "full"})
	controller.set_assignment("food", 5)
	io.fail_write = true
	_check(not controller.seal(controller.get_seal_token()), "a failed write does not advance")
	_eq([controller.get_phase(), controller.get_score(), controller.get_chronicle().size()], [ControllerScript.Phase.SAVE_FAILED, 0, 0], "no score without a saved Seal")
	io.fail_write = false
	_check(controller.retry_save(), "retry saves the same month")
	_eq([controller.get_score(), controller.get_political_draws(), controller.get_last_politics().roll], [50, 1, 1783], "the retried month is the same month, not a reroll")
	io.rename_then_fail = true
	_check(not controller.seal(controller.get_seal_token()), "an uncertain promotion is not exposed")
	_eq([controller.get_phase(), controller.get_score()], [ControllerScript.Phase.RECONCILE_REQUIRED, 50], "the score waits for reconciliation")
	io.rename_then_fail = false
	io.fail_reads = false
	_check(controller.reconcile(), "reconcile finds the promoted month")
	_eq([controller.get_score(), controller.get_chronicle().size(), controller.get_political_draws()], [101, 2, 2], "exposed exactly once")
	var reopened := _opened("scoring", root)
	_eq([reopened.get_score(), reopened.get_chronicle().size()], [101, 2], "cold reopen after reconciliation")


## Encodes slot and returns its parsed file for tampering.
func _parsed(slot: Slot, outcome: Dictionary) -> Dictionary:
	var errors: Array[String] = []
	var text := CodecScript.new(slot.slot_key).encode(slot, outcome, errors)
	_check(not text.is_empty(), "encodes %s" % [errors])
	var json := JSON.new()
	json.parse(text)
	return json.data


func _decodes(key: String, d: Dictionary) -> Variant:
	return CodecScript.new(key).decode(EnvelopeScript.seal_payload(d))


func _tamper_file(name: String, x: Dictionary) -> void:
	match name:
		"points":
			x.chronicle[1].points = "43"
		"running total":
			x.chronicle[2].total = "131"
		"file total":
			x.total = "131"
		"status":
			x.status = "complete"
		"overthrow hidden":
			x.chronicle[2].survived = false
		"run number":
			x.run.serial = "0"
		"run start":
			x.run.started = "9"
		"removed month":
			x.chronicle.pop_front()
		"reordered":
			x.chronicle.reverse()
		"people":
			x.chronicle[0].population = "41"
		"generation":
			x.generation = "4"
		"nested politics":
			x.p9.political.unrest = "1"
		"nested file":
			x.p9.erase("politics")
		"folded":
			x.folded.months = "1"
		"extra key":
			x["bonus"] = "1"


func _test_codec_and_tampering() -> void:
	var route := _memory_route("scoring", Replay.UNDERFED, 3, false)
	var slot: Slot = route.slot
	var d := _parsed(slot, route.outcome)
	var back: Variant = _decodes("scoring", d)
	_check(back.is_valid(), "a sealed slot round-trips %s" % [back.get_errors()])
	if back.is_valid():
		_eq([back.get_state().total, back.get_state().status, back.get_state().chronicle.size()], [130, "failed", 3], "decoded run")
	for name in ["points", "running total", "file total", "status", "overthrow hidden", "run number", "run start", "removed month",
			"reordered", "people", "generation", "nested politics", "nested file", "folded", "extra key"]:
		var tampered := d.duplicate(true)
		_tamper_file(name, tampered)
		var result: Variant = _decodes("scoring", tampered)
		_check(not result.is_valid() and not result.is_unsupported(), "tampered %s rejected" % name)
	var unsealed := d.duplicate(true)
	unsealed.total = "131"
	_check(not CodecScript.new("scoring").decode(JSON.stringify(unsealed, "", true)).is_valid(), "a wrong checksum is rejected")
	_check(not _decodes("normal", d).is_valid(), "a Score challenge file is not a Normal file")
	var version := d.duplicate(true)
	version.envelope_version = "11"
	_check(_decodes("scoring", version).is_unsupported(), "another version is unsupported, never migrated")
	var kind := d.duplicate(true)
	kind.run_kind = "p9_policies"
	_check(_decodes("scoring", kind).is_unsupported(), "another kind is unsupported")
	var opening := Slot.begin("normal")
	var start: Variant = _decodes("normal", _parsed(opening, {}))
	_check(start.is_valid() and start.get_state().chronicle.is_empty(), "an opening round-trips")
	var wrong := _parsed(opening, {})
	wrong.total = "5"
	_check(not _decodes("normal", wrong).is_valid(), "an opening with score is rejected")
	var lost := _memory_route("scoring", {}, 3, false)
	var ended: Variant = _decodes("scoring", _parsed(lost.slot, lost.outcome))
	_check(ended.is_valid() and ended.get_state().status == "overthrown" and ended.get_state().total == 20, "an overthrown run keeps its earlier points")
	# A tampered newest file is ignored; the store loads the last valid one.
	var root := _fresh("tampered")
	var controller := _opened("scoring", root)
	controller.set_policies({"taxation": "normal", "rationing": "full"})
	controller.set_assignment("food", 5)
	_seal(controller)
	var files := _snapshot(root + "/scoring")
	var names: Array = files.keys()
	names.sort()
	var json := JSON.new()
	json.parse(files[names.back()])
	var forged: Dictionary = json.data
	forged.generation = "2"
	forged.chronicle[0].points = "99"
	_write(root + "/scoring/" + StoreScript.final_name(2), EnvelopeScript.seal_payload(forged))
	var reopened := _opened("scoring", root)
	_eq([reopened.get_score(), reopened.get_seal_token()], [50, 1], "a forged later file is ignored")
	_check(_canon(reopened.get_diagnostics()).contains("ignored corrupt generation file"), "the forged file is reported")


func _test_foreign_files_and_refused_paths() -> void:
	var root := _fresh("foreign")
	var p9 := P9ControllerScript.new("normal", root + "/p9")
	_check(p9.open(), "a P9 slot in the test root")
	DirAccess.make_dir_recursive_absolute(root + "/p10/normal")
	for file in DirAccess.get_files_at(root + "/p9/normal"):
		DirAccess.copy_absolute(root + "/p9/normal/" + file, root + "/p10/normal/" + file)
	var controller := ControllerScript.new("normal", root + "/p10")
	_check(not controller.open() and controller.get_phase() == ControllerScript.Phase.FAILED_CLOSED, "a P9 file in a P10 slot fails closed, never migrated")
	var p10 := _opened("scoring", root + "/p10b")
	var p9_in := root + "/p9b/governance"
	DirAccess.make_dir_recursive_absolute(p9_in)
	for file in DirAccess.get_files_at(root + "/p10b/scoring"):
		DirAccess.copy_absolute(root + "/p10b/scoring/" + file, p9_in + "/" + file)
	var reader := P9ControllerScript.new("governance", root + "/p9b")
	_check(not reader.open() and reader.get_phase() == P9ControllerScript.Phase.FAILED_CLOSED, "a P10 file in a P9 slot fails closed")
	_check(p10.get_run().serial == 1, "the P10 slot itself is untouched")
	for bad in [["normal", "user://towngame/p9"], ["normal", "user://towngame/p8"], ["normal", "user://towngame"], ["scoring", "user://towngame/p9/x"],
			["normal", "user://towngame/p4_active_run"], ["records", root + "/p10c"], ["governance", root + "/p10c"], ["normal", "res://p10"]]:
		var refused := ControllerScript.new(bad[0], bad[1])
		_check(not refused.open() and refused.get_phase() == ControllerScript.Phase.FAILED_CLOSED, "refused %s in %s" % bad)
	_check(not DirAccess.dir_exists_absolute(root + "/p10c"), "refused slots touch no storage")
	DirAccess.make_dir_recursive_absolute(root + "/p10d/records")
	var records_io := RecordFaultIO.new()
	records_io.fail_list = true
	var blind := ControllerScript.new("normal", root + "/p10d", records_io)
	_check(not blind.open() and blind.get_phase() == ControllerScript.Phase.FAILED_CLOSED, "Normal fails closed when its records cannot be read")


func _test_new_runs() -> void:
	var root := _fresh("runs")
	var normal := _opened("normal", root)
	_seal(normal)
	var token := normal.get_seal_token()
	_check(not normal.start_new_run(token) and not normal.restart_confirmed(token), "an active run is never left without abandonment")
	_check(normal.get_errors()[0].contains("abandoned"), "the refusal names abandonment")
	_eq([normal.get_run().serial, normal.get_chronicle().size()], [1, 1], "the run continues")
	_check(normal.start_new_run(token, true), "explicit abandonment starts the next run")
	_eq([normal.get_run().serial, normal.get_run().started, normal.get_seal_token(), normal.get_score(), normal.get_chronicle().size()],
		[2, token + 1, token + 1, 0, 0], "run 2 opens fresh in the next generation")
	_check(not DirAccess.dir_exists_absolute(root + "/records"), "abandonment writes no record")
	_check(normal.get_records().is_empty(), "and earns no record")
	var reopened := _opened("normal", root)
	_eq([reopened.get_run().serial, reopened.get_run().name], [2, "normal_run_000002"], "the new run survives a cold reopen")
	var io := FaultIOScript.new()
	var failing := _opened("normal", root, io)
	io.fail_write = true
	_check(not failing.start_new_run(failing.get_seal_token(), true) and failing.restarting(), "a failed new-run write is pending")
	_check(failing.discard_failed_save() and failing.get_run().serial == 2, "discarding keeps the current run")
	var challenge := _opened("scoring", root)
	_seal(challenge)
	_check(challenge.start_new_run(challenge.get_seal_token()), "the challenge restarts freely")
	_eq([challenge.get_run().serial, challenge.get_score()], [2, 0], "a fresh attempt")


func _test_records_and_recovery() -> void:
	# Not named "records": the fault IO only faults paths with "/records/".
	var root := _fresh("ledger")
	var route := _memory_route("normal", {}, 96, true)
	var ended: Slot = route.slot
	_eq(ended.status, "overthrown", "the scheduled Normal run ends in an overthrow")
	if ended.status != "overthrown":
		return
	_write_slot(root + "/normal", ended, route.outcome)
	var io := RecordFaultIO.new()
	io.fail_records = true
	var controller := _opened("normal", root, io)
	_check(controller.is_terminal() and controller.get_record_state() == "pending", "an ended run whose record cannot be saved stays pending")
	_check(not controller.start_new_run(controller.get_seal_token()), "no new run while the record is not saved")
	_check(controller.get_errors()[0].contains("not saved"), "the refusal names the record")
	_eq(controller.get_run().serial, 1, "the ended run stays open")
	io.fail_records = false
	io.records_rename_error = true
	_check(controller.retry_record(), "a promoted record whose rename reported an error verifies once")
	io.records_rename_error = false
	_eq(controller.get_records().size(), 1, "exactly one record")
	var record: Dictionary = controller.get_records()[0]
	_eq([record.id, record.serial, record.score, record.reason, record.months, record.survived],
		["normal_run_000001", 1, ended.total, "overthrown", ended.chronicle.size(), ended.chronicle.size() - 1], "the record is the final run summary")
	_check(controller.retry_record() and controller.retry_record(), "saving again is idempotent")
	var again := _opened("normal", root)
	_eq([again.get_records().size(), again.get_record_state()], [1, "saved"], "reopening reconciles without a duplicate")
	_check(again.start_new_run(again.get_seal_token()), "acknowledging the end starts run 2")
	_eq([again.get_run().serial, again.get_records().size(), again.get_records()[0].id], [2, 1, "normal_run_000001"], "the record outlives the restart")
	var cold := _opened("normal", root)
	_eq([cold.get_run().serial, cold.get_records().size(), cold.get_best_record().score], [2, 1, ended.total], "records persist across cold reopen")
	var book := RecordBook.new(root + "/records")
	_check(book.reload(), "records readable")
	_eq(book.append(record), RecordBook.Append.ALREADY, "the same run is never recorded twice")
	var forged := record.duplicate()
	forged.score += 1
	forged.best_points = mini(forged.best_points, forged.score)
	_eq(book.append(forged), RecordBook.Append.CONFLICT, "a different record for the same run is refused")
	_eq(book.get_records().size(), 1, "still one record")
	# A lost slot continues the run numbers of the records.
	_remove_tree(root + "/normal")
	var fresh := _opened("normal", root)
	_eq([fresh.get_run().serial, fresh.get_run().name], [2, "normal_run_000002"], "a new slot never reuses a recorded run number")
	# Tampered and unsupported record files.
	var files := _snapshot(root + "/records")
	var json := JSON.new()
	json.parse(files.values()[0])
	var d: Dictionary = json.data
	for change in [["score", "1"], ["id", "normal_run_000009"], ["reason", "abandoned"]]:
		var bad := d.duplicate(true)
		bad.records[0][change[0]] = change[1]
		_check(not RecordsCodec.new().decode(EnvelopeScript.seal_payload(bad)).is_valid(), "tampered record %s rejected" % change[0])
	var doubled := d.duplicate(true)
	doubled.records.append(doubled.records[0].duplicate(true))
	doubled.generation = "2"
	_check(not RecordsCodec.new().decode(EnvelopeScript.seal_payload(doubled)).is_valid(), "a duplicated record is rejected")
	var newer := d.duplicate(true)
	newer.envelope_version = "11"
	_check(RecordsCodec.new().decode(EnvelopeScript.seal_payload(newer)).is_unsupported(), "another records version is unsupported")


func _test_challenge_isolation() -> void:
	var root := _fresh("isolation")
	var challenge := _opened("scoring", root)
	_seal(challenge)
	_seal(challenge)
	_eq([challenge.get_run().status, challenge.get_score(), challenge.get_record_state()], ["overthrown", 20, "none"], "the overthrown challenge keeps its 20 points")
	_check(challenge.get_records().is_empty() and not DirAccess.dir_exists_absolute(root + "/records"), "the challenge never touches the records")
	_check(challenge.start_new_run(challenge.get_seal_token()), "a defeated challenge restarts without a record")
	var normal := _opened("normal", root)
	_check(normal.get_records().is_empty(), "Normal records stay empty")
	# Earlier packets' saves are never touched by P10.
	var p9 := P9ControllerScript.new("normal", root + "/p9")
	_check(p9.open() and p9.seal(p9.get_seal_token()), "a P9 settlement beside the P10 root")
	var before := _snapshot(root + "/p9/normal")
	_opened("normal", root + "/p10")
	_opened("scoring", root + "/p10")
	_eq(_snapshot(root + "/p9/normal"), before, "P9 saves unchanged")


## A Chronicle of more than 100 months, saved, reopened and extended.
func _test_long_chronicle() -> void:
	var root := _fresh("long")
	var route := _memory_route("normal", Replay.STEADY, 110, false)
	var slot: Slot = route.slot
	_eq([slot.status, slot.chronicle.size()], ["active", 110], "110 sealed Normal months")
	if slot.chronicle.size() != 110:
		return
	_write_slot(root + "/normal", slot, route.outcome)
	var controller := _opened("normal", root)
	_eq([controller.get_chronicle().size(), controller.get_score(), controller.get_run().months], [110, slot.total, 110], "a long Chronicle reopens exactly")
	_check(Chronicle.validate(controller.get_chronicle(), controller.get_folded(), slot.opening_facts()).is_empty(), "and validates")
	var estimate := controller.get_score_estimate()
	_seal(controller)
	_eq(controller.get_chronicle().size(), 111, "and keeps growing")
	if controller.get_last_row().survived:
		_eq(controller.get_last_row().points, estimate.points, "the 111th month scores its estimate")
	_eq(_opened("normal", root).get_score(), controller.get_score(), "the extended Chronicle survives a cold reopen")
