extends "res://tests/p4_ui_test_base.gd"
## Run twice in different processes with the SAME new, disposable user data,
## after tests/p5_cold_reopen.gd and tests/p6_cold_reopen.gd. No path override
## on the P7 player scene. Never touch an existing player run. The P4,
## P5 and P6 saves must stay byte-identical.
const P7 := preload("res://app/p7_month_controller.gd")
const P6 := preload("res://app/p6_month_controller.gd")
const LEGACY := ["user://towngame/p4_active_run", "user://towngame/p5/normal", "user://towngame/p5/heating",
	"user://towngame/p5/construction", "user://towngame/p6/normal", "user://towngame/p6/winter"]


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
	if create and DirAccess.dir_exists_absolute(P7.P7_ROOT):
		printerr("Expected no P7 saves in the disposable user directory.")
		quit(1)
		return
	if create and not DirAccess.dir_exists_absolute("user://towngame/p6/normal"):
		# Focused runs: make a genuine earlier P6 settlement in the disposable data.
		var earlier := P6.new("normal")
		_check(earlier.open() and earlier.seal(earlier.get_seal_token()), "create earlier P6 settlement")
	var history := _legacy_snapshot()
	_check(not history.is_empty(), "earlier saves present")
	print("legacy ", JSON.stringify(history, "", true).sha256_text())
	var viewport := SubViewport.new()
	viewport.size = Vector2i(BASE)
	root.add_child(viewport)
	# Since P8 the P7 selector is the political archive; load it directly.
	var scene: PackedScene = load("res://ui/p7_main.tscn")
	var ui = scene.instantiate()
	viewport.add_child(ui)
	await _frames(3)
	for key in ["normal", "crisis"]:
		await _tap_node(ui, "Choose_" + key)
		var controller: P7 = ui.get_controller()
		_check_eq(controller.get_directory(), P7.P7_ROOT + "/" + key, "real slot path")
		if create:
			_check(controller.get_last_outcome().is_empty(), "fresh opening, no old report")
			if key == "crisis":
				await _tap_node(ui, "NavPeople")
				await _type_value(ui, "stone", "0")
				await _type_value(ui, "food", "10")
				await _type_value(ui, "wood", "6")
			for i in (1 if key == "normal" else 5):
				_check(await _seal_via_ui(ui), "seal visible")
		if key == "normal":
			_check_eq(_text(ui, "HeaderMonth"), "Apr 1250", "Normal reopened in April 1250")
			_check_eq(_text(ui, "PoliticsValues"), "Unrest 4  ·  Legitimacy 61", "Normal politics after one Seal")
			_check(controller.can_seal(), "Normal continues")
		else:
			_check(controller.is_terminal() and not controller.can_seal(), "terminal challenge")
			_check_has(_text(ui, "ScenarioTitle"), "Challenge complete", "achievement")
			_check_eq(_text(ui, "HeaderMonth"), "Aug 1250", "completed in August 1250")
			_check_eq(_text(ui, "PoliticsValues"), "Unrest 62  ·  Legitimacy 30", "recovered politics")
			_check_eq(controller.get_political_draws(), 5, "one persisted roll per Seal")
		_check(not _visible(ui, "ReportOverlay"), "no popup until asked")
		_check_eq(_node(ui, "ReportBody").get_child_count(), 0, "no stale report before asking")
		_check(not _disabled(ui, "LastMonth"), "saved report available after a cold start")
		await _tap_node(ui, "LastMonth")
		_check(_visible(ui, "ReportOverlay") and _visible(ui, "ReportClose"), "visible popup")
		var shown := _report_text(ui)
		_check_has(shown, "sealed", "popup names the sealed month")
		_check_has(shown, "Politics", "popup has the political outcome")
		_check_has(shown, "Unrest", "popup names Unrest")
		print("Saved ", key, " ", shown.sha256_text())
		await _tap_node(ui, "ReportClose")
		_check(not _visible(ui, "ReportOverlay"), "popup closed")
		await _tap_node(ui, "Scenarios")
	_check_eq(_legacy_snapshot(), history, "all earlier generation bytes unchanged")
	await _unmount(ui)
	print("cold p7 ", mode[0], ": ", _checks, " checks, ", _failures, " failures")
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
