extends "res://tests/test_p6_ui_flow.gd"
## Run twice in different processes with the SAME new, disposable user data,
## after tests/p5_cold_reopen.gd ... p13_cold_reopen.gd. The configured
## player scene (P14) is mounted with no path override. Never touch an
## existing player run. Every P4-P13 save, record and profile file must stay
## byte-identical.
##
## create: P14 Normal run 1 is opened through the menus, a milling reserve and
## a Plank order are set and the month sealed once; the Production challenge
## is opened, the Market upgrade planned with 3 workers and June sealed. Then
## a real scene-change round trip: Archive -> P13 Normal (opened directly in
## its own scene and save) -> Android Back -> the P14 Archive menu.
## reopen: the same runs, months, standing orders, Sawmill workers, reserve,
## Planks, the open upgrade, Chronicle, the same forecast (no reroll) and 0 LP
## are read back, and the same round trip is repeated.
const P14 := preload("res://app/p14_month_controller.gd")
const P13 := preload("res://app/p13_month_controller.gd")
const P14_SCENE := "res://ui/p14_main.tscn"
const P13_SCENE := "res://ui/p13_main.tscn"
const LEGACY := ["user://towngame/p4_active_run", "user://towngame/p5/normal", "user://towngame/p5/heating",
	"user://towngame/p5/construction", "user://towngame/p6/normal", "user://towngame/p6/winter",
	"user://towngame/p7/normal", "user://towngame/p7/crisis", "user://towngame/p8/normal", "user://towngame/p8/compound",
	"user://towngame/p9/normal", "user://towngame/p9/governance", "user://towngame/p10/normal", "user://towngame/p10/scoring",
	"user://towngame/p10/records", "user://towngame/p11/normal", "user://towngame/p11/challenge", "user://towngame/p11/records",
	"user://towngame/p11/profile", "user://towngame/p11/challenge_records", "user://towngame/p11/challenge_profile",
	"user://towngame/p12/normal", "user://towngame/p12/harvest", "user://towngame/p12/records", "user://towngame/p12/profile",
	"user://towngame/p13/normal", "user://towngame/p13/trade", "user://towngame/p13/records", "user://towngame/p13/profile"]


func _run() -> void:
	_suite = "cold p14"
	var base := OS.get_environment("TOWNGAME_TEST_ROOT").replace("\\", "/").simplify_path()
	var actual := OS.get_user_data_dir().replace("\\", "/").simplify_path()
	var mode := OS.get_cmdline_user_args()
	if base.is_empty() or not base.get_file().begins_with("verify-") or not actual.begins_with(base + "/") \
			or mode.size() != 1 or mode[0] not in ["create", "reopen"]:
		printerr("Cold verification requires the isolated verification script.")
		quit(1)
		return
	var create := mode[0] == "create"
	if create and DirAccess.dir_exists_absolute(P14.P14_ROOT):
		printerr("Expected no P14 saves in the disposable user directory.")
		quit(1)
		return
	if create and not DirAccess.dir_exists_absolute("user://towngame/p13/normal"):
		# Focused runs: make a genuine earlier P13 Normal settlement in the disposable data.
		var earlier := P13.new("normal")
		_check(earlier.open() and earlier.seal(earlier.get_seal_token()), "create earlier P13 Normal settlement")
	var history := _legacy_snapshot()
	_check(not history.is_empty(), "earlier saves present")
	print("legacy ", JSON.stringify(history, "", true).sha256_text())
	var viewport := SubViewport.new()
	viewport.size = Vector2i(BASE)
	root.add_child(viewport)
	var ui = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	viewport.add_child(ui)
	await _frames(3)
	_check_eq(ui.current_view(), "home", "the P14 menu opens")
	# P14 Normal.
	await _menu_tap(ui, "Home_normal")
	var normal: P14 = ui.get_controller()
	_check_eq(normal.get_directory(), P14.P14_ROOT + "/normal", "real P14 Normal slot path")
	if create:
		_check(normal.set_mill_reserve(30), "set the milling reserve")
		_check(normal.set_order_fields("planks", {"side": "import", "reserve": 4, "limit": 4, "priority": "low", "price": 18}), "set a Plank import")
		_check(await _seal_via_ui(ui), "seal P14 Normal month 1")
	_check_eq([normal.get_run().serial, normal.get_run().months, normal.get_profile_view().balance, normal.get_records().size()], [1, 1, 0, 0],
		"P14 Normal run 1: one month, 0 LP, no record")
	_check_eq([normal.get_committed_orders()["planks"]["side"], normal.get_works_view()["committed_reserve"]], ["import", 30],
		"the standing Plank import and the milling reserve are committed")
	print("Saved normal ", _report(normal).sha256_text())
	await _tap_node(ui, "Scenarios")
	# The Production challenge.
	await _menu_tap(ui, "Home_challenges")
	await _menu_tap(ui, "Challenge_production")
	var production: P14 = ui.get_controller()
	_check_eq(production.get_directory(), P14.P14_ROOT + "/production", "real challenge slot path")
	if create:
		_check(production.commission_project("market_upgrade", 3, "normal"), "plan the Market upgrade with 3 workers")
		_check(await _seal_via_ui(ui), "seal June 1254")
	var baseline: Variant = production.get_baseline()
	_check_eq([production.get_run().months, baseline.works["planks"], baseline.stocks["wood"], baseline.projects.size()], [1, 8, 44, 1],
		"June sealed: Planks 8, Wood 44, the upgrade open")
	_check_eq(production.get_works_view()["mill"]["made"], 8, "the July forecast mills 8 (the standing Sawmill workers)")
	print("Saved production ", _report(production).sha256_text())
	await _tap_node(ui, "Scenarios")
	await _unmount(ui)
	await _real_round_trip()
	_check_eq(_legacy_snapshot(), history, "all earlier generation bytes unchanged")
	print("cold p14 ", mode[0], ": ", _checks, " checks, ", _failures, " failures")
	quit(0 if _failures == 0 else 1)


func _menu_tap(ui, node_name: String) -> void:
	var control := _node(ui, node_name) as Control
	var scroll := _node(ui, "MenuScroll") as ScrollContainer
	if control != null and scroll != null and scroll.is_ancestor_of(control):
		scroll.ensure_control_visible(control)
		await _frames(2)
	await _tap_node(ui, node_name)


## Everything a reopen must reproduce, including the open month's forecast
## (quotes, milling and fills: nothing is rerolled).
func _report(controller: P14) -> String:
	var baseline: Variant = controller.get_baseline()
	return JSON.stringify(controller.get_run(), "", true) + JSON.stringify(controller.get_chronicle(), "", true) \
		+ JSON.stringify(controller.get_talents(), "", true) + JSON.stringify(controller.get_profile_view(), "", true) \
		+ JSON.stringify(controller.get_records(), "", true) + JSON.stringify(controller.get_score_view(), "", true) \
		+ JSON.stringify(baseline.to_dict(), "", true) + JSON.stringify(controller.get_market_view(), "", true) \
		+ JSON.stringify(controller.get_works_view(), "", true)


## Real SceneTree round trip: P14 Archive -> P13 Normal (its own scene and
## save, opened directly) -> Android Back -> P14 Archive.
func _real_round_trip() -> void:
	change_scene_to_file(P14_SCENE)
	await _frames(4)
	_check(current_scene != null and current_scene.scene_file_path == P14_SCENE, "P14 is the current scene")
	if current_scene == null:
		return
	await _tap_current("Home_archive")
	await _frames(2)
	await _tap_current("Archive_p13")
	await _frames(4)
	_check(current_scene != null and current_scene.scene_file_path == P13_SCENE, "P13 Normal opens its own scene")
	if current_scene == null or current_scene.scene_file_path != P13_SCENE:
		return
	var controller = current_scene.get_controller()
	_check(controller != null and controller.get_directory() == "user://towngame/p13/normal", "the existing P13 Normal save, directly")
	current_scene.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames(4)
	_check(current_scene != null and current_scene.scene_file_path == P14_SCENE, "Android Back really returns to P14")
	if current_scene != null and current_scene.scene_file_path == P14_SCENE:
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
