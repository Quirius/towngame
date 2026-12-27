extends "res://tests/test_p6_ui_flow.gd"
## Run twice in different processes with the SAME new, disposable user data,
## after tests/p5_cold_reopen.gd ... p11_cold_reopen.gd. The configured
## player scene (P12) is mounted with no path override. Never touch an
## existing player run. Every P4-P11 save, record and profile file must stay
## byte-identical.
##
## create: P12 Normal run 1 is opened through the menus and sealed once; the
## Sick harvest is opened, its sick food workers covered and its first month
## sealed. Then a real scene-change round trip: Archive -> P11 Legacy Normal
## (opened directly in its own scene and save) -> Android Back -> the P12
## Archive menu.
## reopen: the same runs, months, Chronicle, cover-free next plans and 0 LP
## are read back, and the same round trip is repeated.
const P12 := preload("res://app/p12_month_controller.gd")
const P11 := preload("res://app/p11_month_controller.gd")
const P12_SCENE := "res://ui/p12_main.tscn"
const P11_SCENE := "res://ui/p11_main.tscn"
const LEGACY := ["user://towngame/p4_active_run", "user://towngame/p5/normal", "user://towngame/p5/heating",
	"user://towngame/p5/construction", "user://towngame/p6/normal", "user://towngame/p6/winter",
	"user://towngame/p7/normal", "user://towngame/p7/crisis", "user://towngame/p8/normal", "user://towngame/p8/compound",
	"user://towngame/p9/normal", "user://towngame/p9/governance", "user://towngame/p10/normal", "user://towngame/p10/scoring",
	"user://towngame/p10/records", "user://towngame/p11/normal", "user://towngame/p11/challenge", "user://towngame/p11/records",
	"user://towngame/p11/profile", "user://towngame/p11/challenge_records", "user://towngame/p11/challenge_profile"]


func _run() -> void:
	_suite = "cold p12"
	var base := OS.get_environment("TOWNGAME_TEST_ROOT").replace("\\", "/").simplify_path()
	var actual := OS.get_user_data_dir().replace("\\", "/").simplify_path()
	var mode := OS.get_cmdline_user_args()
	if base.is_empty() or not base.get_file().begins_with("verify-") or not actual.begins_with(base + "/") \
			or mode.size() != 1 or mode[0] not in ["create", "reopen"]:
		printerr("Cold verification requires the isolated verification script.")
		quit(1)
		return
	var create := mode[0] == "create"
	if create and DirAccess.dir_exists_absolute(P12.P12_ROOT):
		printerr("Expected no P12 saves in the disposable user directory.")
		quit(1)
		return
	if create and not DirAccess.dir_exists_absolute("user://towngame/p11/normal"):
		# Focused runs: make a genuine earlier P11 Normal settlement in the disposable data.
		var earlier := P11.new("normal")
		_check(earlier.open() and earlier.seal(earlier.get_seal_token()), "create earlier P11 Normal settlement")
	var history := _legacy_snapshot()
	_check(not history.is_empty(), "earlier saves present")
	print("legacy ", JSON.stringify(history, "", true).sha256_text())
	var viewport := SubViewport.new()
	viewport.size = Vector2i(BASE)
	root.add_child(viewport)
	# The player entry is P13 since 0.13.0; the P12 scene is mounted explicitly.
	var ui = load(P12_SCENE).instantiate()
	viewport.add_child(ui)
	await _frames(3)
	_check_eq(ui.current_view(), "home", "the P12 menu opens")
	# P12 Normal.
	await _menu_tap(ui, "Home_normal")
	var normal: P12 = ui.get_controller()
	_check_eq(normal.get_directory(), P12.P12_ROOT + "/normal", "real P12 Normal slot path")
	if create:
		_check(await _seal_via_ui(ui), "seal P12 Normal month 1")
	_check_eq([normal.get_run().serial, normal.get_run().months, normal.get_profile_view().balance, normal.get_records().size()], [1, 1, 0, 0],
		"P12 Normal run 1: one month, 0 LP, no record")
	_check_eq(normal.get_plan_values().get("cover_food", -1), 0, "cover never persists into the next plan")
	print("Saved normal ", _report(normal).sha256_text())
	await _tap_node(ui, "Scenarios")
	# The Sick harvest.
	await _menu_tap(ui, "Home_challenges")
	await _menu_tap(ui, "Challenge_harvest")
	var harvest: P12 = ui.get_controller()
	_check_eq(harvest.get_directory(), P12.P12_ROOT + "/harvest", "real challenge slot path")
	if create:
		_check(harvest.cover_all_sick(), "cover the sick")
		_check(await _seal_via_ui(ui), "seal October 1253")
	_check_eq([harvest.get_run().months, harvest.get_baseline().stocks["food"], harvest.get_plan_values().get("cover_food", -1)], [1, 48, 0],
		"October sealed with the sick covered: 48 Food, cover back to 0")
	print("Saved harvest ", _report(harvest).sha256_text())
	await _tap_node(ui, "Scenarios")
	await _unmount(ui)
	await _real_round_trip()
	_check_eq(_legacy_snapshot(), history, "all earlier generation bytes unchanged")
	print("cold p12 ", mode[0], ": ", _checks, " checks, ", _failures, " failures")
	quit(0 if _failures == 0 else 1)


func _menu_tap(ui, node_name: String) -> void:
	var control := _node(ui, node_name) as Control
	var scroll := _node(ui, "MenuScroll") as ScrollContainer
	if control != null and scroll != null and scroll.is_ancestor_of(control):
		scroll.ensure_control_visible(control)
		await _frames(2)
	await _tap_node(ui, node_name)


func _report(controller: P12) -> String:
	return JSON.stringify(controller.get_run(), "", true) + JSON.stringify(controller.get_chronicle(), "", true) \
		+ JSON.stringify(controller.get_talents(), "", true) + JSON.stringify(controller.get_profile_view(), "", true) \
		+ JSON.stringify(controller.get_records(), "", true) + JSON.stringify(controller.get_score_view(), "", true) \
		+ JSON.stringify(controller.get_baseline().to_dict(), "", true)


## Real SceneTree round trip: P12 Archive -> P11 Legacy Normal (its own
## scene and save, opened directly) -> Android Back -> P12 Archive.
func _real_round_trip() -> void:
	change_scene_to_file(P12_SCENE)
	await _frames(4)
	_check(current_scene != null and current_scene.scene_file_path == P12_SCENE, "P12 is the current scene")
	if current_scene == null:
		return
	await _tap_current("Home_archive")
	await _frames(2)
	await _tap_current("Archive_p11")
	await _frames(4)
	_check(current_scene != null and current_scene.scene_file_path == P11_SCENE, "P11 Legacy Normal opens its own scene")
	if current_scene == null or current_scene.scene_file_path != P11_SCENE:
		return
	var controller = current_scene.get_controller()
	_check(controller != null and controller.get_directory() == "user://towngame/p11/normal", "the existing P11 Normal save, directly")
	current_scene.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames(4)
	_check(current_scene != null and current_scene.scene_file_path == P12_SCENE, "Android Back really returns to P12")
	if current_scene != null and current_scene.scene_file_path == P12_SCENE:
		_check_eq(current_scene.current_view(), "archive", "on the Archive menu")
		current_scene.queue_free()
		await _frames(2)


func _legacy_snapshot() -> Dictionary:
	var snapshot := {}
	for directory in LEGACY:
		if DirAccess.dir_exists_absolute(directory):
			for file in DirAccess.get_files_at(directory):
				snapshot[directory + "/" + file] = FileAccess.get_sha256(directory + "/" + file)
	return snapshot
