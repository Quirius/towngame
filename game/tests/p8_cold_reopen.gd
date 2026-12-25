extends "res://tests/p4_ui_test_base.gd"
## Run twice in different processes with the SAME new, disposable user data,
## after tests/p5_cold_reopen.gd, p6_cold_reopen.gd and p7_cold_reopen.gd. No
## path override on the P8 player scene (since P9 the crisis archive, loaded
## directly). Never touch an existing player run. The P4, P5, P6 and P7 saves
## must stay byte-identical.
const P8 := preload("res://app/p8_month_controller.gd")
const P7 := preload("res://app/p7_month_controller.gd")
const LEGACY := ["user://towngame/p4_active_run", "user://towngame/p5/normal", "user://towngame/p5/heating",
	"user://towngame/p5/construction", "user://towngame/p6/normal", "user://towngame/p6/winter",
	"user://towngame/p7/normal", "user://towngame/p7/crisis"]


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
	if create and DirAccess.dir_exists_absolute(P8.P8_ROOT):
		printerr("Expected no P8 saves in the disposable user directory.")
		quit(1)
		return
	if create and not DirAccess.dir_exists_absolute("user://towngame/p7/normal"):
		# Focused runs: make a genuine earlier P7 settlement in the disposable data.
		var earlier := P7.new("normal")
		_check(earlier.open() and earlier.seal(earlier.get_seal_token()), "create earlier P7 settlement")
	var history := _legacy_snapshot()
	_check(not history.is_empty(), "earlier saves present")
	print("legacy ", JSON.stringify(history, "", true).sha256_text())
	var viewport := SubViewport.new()
	viewport.size = Vector2i(BASE)
	root.add_child(viewport)
	var scene: PackedScene = load("res://ui/p8_main.tscn")
	var ui = scene.instantiate()
	viewport.add_child(ui)
	await _frames(3)
	for key in ["normal", "compound"]:
		await _tap_node(ui, "Choose_" + key)
		var controller: P8 = ui.get_controller()
		_check_eq(controller.get_directory(), P8.P8_ROOT + "/" + key, "real slot path")
		if create:
			_check(controller.get_last_outcome().is_empty(), "fresh opening, no old report")
			if key == "compound":
				await _tap_node(ui, "NavPeople")
				await _type_value(ui, "stone", "0")
				await _type_value(ui, "food", "18")
				await _type_value(ui, "wood", "6")
			for i in (1 if key == "normal" else 6):
				_check(await _seal_via_ui(ui), "seal visible")
		if key == "normal":
			_check_eq(_text(ui, "HeaderMonth"), "Apr 1250", "Normal reopened in April 1250")
			_check_eq(_text(ui, "PoliticsValues"), "Unrest 4  ·  Legitimacy 61", "Normal politics after one Seal")
			_check_eq(_text(ui, "CrisisTitle"), "No crisis this month", "Normal April is calm")
			_check(controller.can_seal(), "Normal continues")
		else:
			_check(controller.is_terminal() and not controller.can_seal(), "terminal challenge")
			_check_has(_text(ui, "ScenarioTitle"), "Challenge complete", "achievement")
			_check_eq(_text(ui, "HeaderMonth"), "Sep 1256", "completed in September 1256")
			_check_eq(_text(ui, "PoliticsValues"), "Unrest 49  ·  Legitimacy 36", "recovered politics")
			_check_eq([controller.get_political_draws(), controller.get_crisis_count()], [6, 0], "one persisted roll per Seal, no crisis left")
		_check(not _visible(ui, "ReportOverlay"), "no popup until asked")
		_check_eq(_node(ui, "ReportBody").get_child_count(), 0, "no stale report before asking")
		_check(not _disabled(ui, "LastMonth"), "saved report available after a cold start")
		await _tap_node(ui, "LastMonth")
		_check(_visible(ui, "ReportOverlay") and _visible(ui, "ReportClose"), "visible popup")
		var shown := _report_text(ui)
		_check_has(shown, "sealed", "popup names the sealed month")
		_check_has(shown, "Politics", "popup has the political outcome")
		_check_has(shown, "Crises", "popup has the crisis outcome")
		_check_has(shown, "This month begins with", "popup shows the open month's crises apart")
		print("Saved ", key, " ", shown.sha256_text())
		await _tap_node(ui, "ReportClose")
		_check(not _visible(ui, "ReportOverlay"), "popup closed")
		await _tap_node(ui, "Scenarios")
	_check_eq(_legacy_snapshot(), history, "all earlier generation bytes unchanged")
	await _unmount(ui)
	print("cold p8 ", mode[0], ": ", _checks, " checks, ", _failures, " failures")
	quit(0 if _failures == 0 else 1)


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
