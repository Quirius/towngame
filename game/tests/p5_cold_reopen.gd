extends "res://tests/p4_ui_test_base.gd"
## Run twice in different processes with the SAME new, disposable user data.
## No path override on the player scene. Never touch an existing player run.
const P5 := preload("res://app/p5_month_controller.gd")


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
	if create and DirAccess.dir_exists_absolute("user://towngame"):
		printerr("Expected an empty disposable user directory.")
		quit(1)
		return
	if create:
		var old := ControllerScript.new()
		_check(old.open() and old.commission_project("farm", 4) and old.seal(old.get_seal_token()), "create previous P4 run")
	var history := _legacy_snapshot()
	_check_eq(history.size(), 2, "P4 has exactly two original generations")
	var viewport := SubViewport.new()
	viewport.size = Vector2i(BASE)
	root.add_child(viewport)
	# The retained P5 player scene; the default entry is P6 since that packet.
	var scene: PackedScene = load("res://ui/p5_main.tscn")
	var ui = scene.instantiate()
	viewport.add_child(ui)
	await _frames(3)
	for key in ["normal", "heating", "construction"]:
		await _tap_node(ui, "Choose_" + key)
		var controller: P5 = ui.get_controller()
		_check_eq(controller.get_directory(), P5.ROOT + "/" + key, "real slot path")
		if create:
			_check(controller.get_last_outcome().is_empty(), "fresh opening, no old report")
			if key == "normal":
				await _tap_node(ui, "NavProjects")
				await _tap_node(ui, "Plan_farm")
				await _type_value(ui, "new", "4")
			else:
				await _tap_node(ui, "NavPeople")
				if key == "construction":
					await _type_value(ui, "stone", "0")
				await _type_value(ui, "wood", "8" if key == "heating" else "7")
			var count := 1 if key == "normal" else (3 if key == "heating" else 2)
			for i in count:
				_check(await _seal_via_ui(ui), "seal visible")
		if key == "normal":
			_check_eq(controller.get_baseline().projects[0].progress, 4, "normal 4/8 preserved")
			_check(controller.can_seal(), "normal continues")
		else:
			_check(controller.is_terminal() and not controller.can_seal(), "terminal challenge")
			_check_has(_text(ui, "ScenarioTitle"), "Challenge complete", "achievement")
		_check(_visible(ui, "MonthlyReport"), "saved report available")
		print("Saved ", key, " ", _text(ui, "ReportText").sha256_text())
		await _tap_node(ui, "Scenarios")
	_check_eq(_legacy_snapshot(), history, "all P4 generation bytes unchanged")
	await _unmount(ui)
	print("cold ", mode[0], ": ", _checks, " checks, ", _failures, " failures")
	quit(0 if _failures == 0 else 1)


func _legacy_snapshot() -> Dictionary:
	var snapshot := {}
	for file in DirAccess.get_files_at(ControllerScript.DEFAULT_DIRECTORY):
		snapshot[file] = FileAccess.get_sha256(ControllerScript.DEFAULT_DIRECTORY + "/" + file)
	return snapshot
