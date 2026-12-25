extends "res://tests/p4_ui_test_base.gd"
## Run twice in different processes with the SAME new, disposable user data,
## after tests/p5_cold_reopen.gd ... p9_cold_reopen.gd. No path override on
## the configured player scene. Never touch an existing player run. The P4-P9
## saves must stay byte-identical.
##
## create: an ended Normal run (the P9 schedule route, prepared in memory and
## saved through the real P10 codec and store) is opened through the scene,
## its record is saved and run 2 is started and sealed once; the Score
## challenge is completed through the scene (prepared route).
## reopen: the same run, Chronicle, score, report and record are read back.
const P10 := preload("res://app/p10_month_controller.gd")
const P9 := preload("res://app/p9_month_controller.gd")
const P10Codec := preload("res://persistence/p10_generation_codec.gd")
const Replay := preload("res://app/p10_replay_diagnostic.gd")
const PolicySchedule := preload("res://app/p9_replay_diagnostic.gd")
const Choices := preload("res://app/p4_replay_diagnostic.gd")
const LEGACY := ["user://towngame/p4_active_run", "user://towngame/p5/normal", "user://towngame/p5/heating",
	"user://towngame/p5/construction", "user://towngame/p6/normal", "user://towngame/p6/winter",
	"user://towngame/p7/normal", "user://towngame/p7/crisis", "user://towngame/p8/normal", "user://towngame/p8/compound",
	"user://towngame/p9/normal", "user://towngame/p9/governance"]


func _run() -> void:
	var base := OS.get_environment("TOWNGAME_TEST_ROOT").replace("\\", "/").simplify_path()
	var actual := OS.get_user_data_dir().replace("\\", "/").simplify_path()
	var mode := OS.get_cmdline_user_args()
	if base.is_empty() or not base.get_file().begins_with("verify-") or not actual.begins_with(base + "/") \
			or mode.size() != 1 or mode[0] not in ["create", "reopen"]:
		printerr("Cold verification requires the isolated verification script.")
		quit(1)
		return
	var create := mode[0] == "create"
	if create and DirAccess.dir_exists_absolute(P10.P10_ROOT):
		printerr("Expected no P10 saves in the disposable user directory.")
		quit(1)
		return
	if create and not DirAccess.dir_exists_absolute("user://towngame/p9/normal"):
		# Focused runs: make a genuine earlier P9 settlement in the disposable data.
		var earlier := P9.new("normal")
		_check(earlier.open() and earlier.seal(earlier.get_seal_token()), "create earlier P9 settlement")
	var history := _legacy_snapshot()
	_check(not history.is_empty(), "earlier saves present")
	print("legacy ", JSON.stringify(history, "", true).sha256_text())
	var ended_total := -1
	if create:
		ended_total = _prepare_ended_normal()
	var viewport := SubViewport.new()
	viewport.size = Vector2i(BASE)
	root.add_child(viewport)
	var scene: PackedScene = load(ProjectSettings.get_setting("application/run/main_scene"))
	var ui = scene.instantiate()
	viewport.add_child(ui)
	await _frames(3)
	_check_has(_text(ui, "RecordsSummary"), "No ended Normal run yet" if create else "Best: Run 1", "records on the selector")
	for key in ["normal", "scoring"]:
		await _tap_node(ui, "Choose_" + key)
		var controller: P10 = ui.get_controller()
		_check_eq(controller.get_directory(), P10.P10_ROOT + "/" + key, "real slot path")
		if create and key == "normal":
			_check(controller.is_terminal() and controller.get_record_state() == "saved", "the ended run is recorded on open")
			_check_eq(controller.get_score(), ended_total, "its final score")
			await _tap_node(ui, "NewRun")
			await _tap_node(ui, "ConfirmOk")
			_check_eq(controller.get_run().serial, 2, "run 2 started")
			await _tap_node(ui, "NavGovernance")
			await _tap_node(ui, "Policy_taxation_high")
			_check(await _seal_via_ui(ui), "seal visible")
		elif create:
			await _tap_node(ui, "NavGovernance")
			await _tap_node(ui, "Policy_taxation_normal")
			await _tap_node(ui, "Policy_rationing_full")
			await _tap_node(ui, "NavPeople")
			await _type_value(ui, "food", "5")
			for i in 3:
				_check(await _seal_via_ui(ui), "seal visible")
		if key == "normal":
			_check_eq([controller.get_run().serial, controller.get_run().name, controller.get_chronicle().size()], [2, "normal_run_000002", 1], "Normal run 2 after one Seal")
			_check_eq(controller.get_records().size(), 1, "one record")
			_check_eq(controller.get_records()[0].id, "normal_run_000001", "the record keeps the first run's id")
			_check_eq(_text(ui, "HeaderMonth"), "Apr 1250", "Normal reopened in April 1250")
			_check_eq(controller.get_score(), controller.get_last_row().total, "the score is the saved total")
			_check(controller.can_seal(), "Normal continues")
		else:
			_check(controller.is_terminal() and not controller.can_seal(), "terminal challenge")
			_check_eq([controller.get_run().status, controller.get_score(), _text(ui, "HeaderMonth")], ["complete", 152, "Sep 1252"], "completed with 152 points")
			_check_has(_text(ui, "RunEndTitle"), "Challenge complete", "result")
			_check(controller.get_records().is_empty(), "the challenge has no records")
		_check(not _visible(ui, "ReportOverlay"), "no popup until asked")
		_check(not _disabled(ui, "LastMonth"), "saved report available after a cold start")
		await _tap_node(ui, "LastMonth")
		var shown := _report_text(ui)
		_check_has(shown, "Score", "popup has the month's score")
		_check_has(shown, "Politics", "popup has the political outcome")
		_check_has(shown, "Policies", "popup has the policy outcome")
		await _tap_node(ui, "ReportClose")
		await _tap_node(ui, "NavChronicle")
		_check(_visible(ui, "ChroniclePage") and _node(ui, "TimelineRow_0") != null, "the Chronicle after a cold start")
		var saved := shown + JSON.stringify(controller.get_chronicle(), "", true) + JSON.stringify(controller.get_run(), "", true) \
			+ JSON.stringify(controller.get_records(), "", true)
		print("Saved ", key, " ", saved.sha256_text())
		await _tap_node(ui, "NavOverview")
		await _tap_node(ui, "Scenarios")
	_check_has(_text(ui, "RecordsSummary"), "Best: Run 1", "the selector lists the record")
	_check_eq(_legacy_snapshot(), history, "all earlier generation bytes unchanged")
	await _unmount(ui)
	print("cold p10 ", mode[0], ": ", _checks, " checks, ", _failures, " failures")
	quit(0 if _failures == 0 else 1)


## Saves an ended Normal run (in memory: the P9 replay's choices and policy
## schedule until the overthrow) as the slot's only generation; its total.
func _prepare_ended_normal() -> int:
	var kind := Replay.make_kind("normal")
	var slot: Variant = kind.make_initial_state()
	var outcome := {}
	var errors: Array[String] = []
	for i in Replay.SCHEDULE_LIMIT:
		if slot.is_finished():
			break
		var edits := Choices.choices_for_month(slot.town.month, slot.town)
		edits.merge(PolicySchedule.normal_policy_edits(slot.town.month, slot))
		var plan: Variant = kind.open_plan(slot, errors)
		plan.apply_edits(edits, errors)
		var step: Variant = kind.resolve(slot, plan.freeze())
		if not step.is_ok():
			break
		slot = step.get_state()
		outcome = step.get_outcome()
	_check_eq(slot.status, "overthrown", "prepared Normal run ended")
	var store := StoreScript.new(P10.P10_ROOT + "/normal", null, P10Codec.new("normal"))
	_check(store.write_generation(slot, outcome).is_committed(), "ended run saved")
	return slot.total


## Visible labels of the popup, top to bottom (what the player reads).
func _report_text(ui) -> String:
	var parts := PackedStringArray()
	parts.append(_text(ui, "ReportDate"))
	for control in _descendants(_node(ui, "ReportBody")):
		if control is Label and control.is_visible_in_tree() and not (control as Label).text.is_empty():
			parts.append((control as Label).text)
	return "\n".join(parts)


func _legacy_snapshot() -> Dictionary:
	var snapshot := {}
	for directory in LEGACY:
		if DirAccess.dir_exists_absolute(directory):
			for file in DirAccess.get_files_at(directory):
				snapshot[directory + "/" + file] = FileAccess.get_sha256(directory + "/" + file)
	return snapshot
