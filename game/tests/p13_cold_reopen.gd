extends "res://tests/test_p6_ui_flow.gd"
## Run twice in different processes with the SAME new, disposable user data,
## after tests/p5_cold_reopen.gd ... p12_cold_reopen.gd. The configured
## player scene (P13) is mounted with no path override. Never touch an
## existing player run. Every P4-P12 save, record and profile file must stay
## byte-identical.
##
## create: P13 Normal run 1 is opened through the menus, a Food import order
## is set and the month sealed once; the Trade challenge is opened, the
## documented route set (Food Import keep 0, Wood Export keep 100) and July
## sealed. Then a real scene-change round trip: Archive -> P12 Normal (opened
## directly in its own scene and save) -> Android Back -> the P13 Archive menu.
## reopen: the same runs, months, standing orders, momentum, Chronicle, the
## same forecast (no reroll) and 0 LP are read back, and the same round trip
## is repeated.
const P13 := preload("res://app/p13_month_controller.gd")
const P12 := preload("res://app/p12_month_controller.gd")
const P13_SCENE := "res://ui/p13_main.tscn"
const P12_SCENE := "res://ui/p12_main.tscn"
const LEGACY := ["user://towngame/p4_active_run", "user://towngame/p5/normal", "user://towngame/p5/heating",
	"user://towngame/p5/construction", "user://towngame/p6/normal", "user://towngame/p6/winter",
	"user://towngame/p7/normal", "user://towngame/p7/crisis", "user://towngame/p8/normal", "user://towngame/p8/compound",
	"user://towngame/p9/normal", "user://towngame/p9/governance", "user://towngame/p10/normal", "user://towngame/p10/scoring",
	"user://towngame/p10/records", "user://towngame/p11/normal", "user://towngame/p11/challenge", "user://towngame/p11/records",
	"user://towngame/p11/profile", "user://towngame/p11/challenge_records", "user://towngame/p11/challenge_profile",
	"user://towngame/p12/normal", "user://towngame/p12/harvest", "user://towngame/p12/records", "user://towngame/p12/profile"]


func _run() -> void:
	_suite = "cold p13"
	var base := OS.get_environment("TOWNGAME_TEST_ROOT").replace("\\", "/").simplify_path()
	var actual := OS.get_user_data_dir().replace("\\", "/").simplify_path()
	var mode := OS.get_cmdline_user_args()
	if base.is_empty() or not base.get_file().begins_with("verify-") or not actual.begins_with(base + "/") \
			or mode.size() != 1 or mode[0] not in ["create", "reopen"]:
		printerr("Cold verification requires the isolated verification script.")
		quit(1)
		return
	var create := mode[0] == "create"
	if create and DirAccess.dir_exists_absolute(P13.P13_ROOT):
		printerr("Expected no P13 saves in the disposable user directory.")
		quit(1)
		return
	if create and not DirAccess.dir_exists_absolute("user://towngame/p12/normal"):
		# Focused runs: make a genuine earlier P12 Normal settlement in the disposable data.
		var earlier := P12.new("normal")
		_check(earlier.open() and earlier.seal(earlier.get_seal_token()), "create earlier P12 Normal settlement")
	var history := _legacy_snapshot()
	_check(not history.is_empty(), "earlier saves present")
	print("legacy ", JSON.stringify(history, "", true).sha256_text())
	var viewport := SubViewport.new()
	viewport.size = Vector2i(BASE)
	root.add_child(viewport)
	var ui = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	viewport.add_child(ui)
	await _frames(3)
	_check_eq(ui.current_view(), "home", "the P13 menu opens")
	# P13 Normal.
	await _menu_tap(ui, "Home_normal")
	var normal: P13 = ui.get_controller()
	_check_eq(normal.get_directory(), P13.P13_ROOT + "/normal", "real P13 Normal slot path")
	if create:
		_check(normal.set_order_fields("food", {"side": "import", "reserve": 30, "limit": 10, "priority": "high"}), "set a Food import")
		_check(await _seal_via_ui(ui), "seal P13 Normal month 1")
	_check_eq([normal.get_run().serial, normal.get_run().months, normal.get_profile_view().balance, normal.get_records().size()], [1, 1, 0, 0],
		"P13 Normal run 1: one month, 0 LP, no record")
	_check_eq([normal.get_committed_orders()["food"]["side"], normal.get_committed_orders()["food"]["reserve"]], ["import", 30],
		"the standing Food import is committed")
	print("Saved normal ", _report(normal).sha256_text())
	await _tap_node(ui, "Scenarios")
	# The Trade challenge.
	await _menu_tap(ui, "Home_challenges")
	await _menu_tap(ui, "Challenge_trade")
	var trade: P13 = ui.get_controller()
	_check_eq(trade.get_directory(), P13.P13_ROOT + "/trade", "real challenge slot path")
	if create:
		_check(trade.set_order_fields("food", {"side": "import", "reserve": 0, "limit": 12}), "Food Import keep 0")
		_check(trade.set_order_fields("wood", {"side": "export", "reserve": 100, "limit": 12}), "Wood Export keep 100")
		_check(await _seal_via_ui(ui), "seal July 1253")
	var baseline: Variant = trade.get_baseline()
	_check_eq([trade.get_run().months, baseline.stocks["food"], baseline.stocks["wood"], trade.get_objective().get("sold", -1)], [1, 4, 114, 12],
		"July sealed: Food 4, Wood 114, 12 Wood sold")
	_check_eq(trade.get_market_view()["entries"]["food"]["filled"], 2, "the August forecast buys 2 Food (the standing order)")
	print("Saved trade ", _report(trade).sha256_text())
	await _tap_node(ui, "Scenarios")
	await _unmount(ui)
	await _real_round_trip()
	_check_eq(_legacy_snapshot(), history, "all earlier generation bytes unchanged")
	print("cold p13 ", mode[0], ": ", _checks, " checks, ", _failures, " failures")
	quit(0 if _failures == 0 else 1)


func _menu_tap(ui, node_name: String) -> void:
	var control := _node(ui, node_name) as Control
	var scroll := _node(ui, "MenuScroll") as ScrollContainer
	if control != null and scroll != null and scroll.is_ancestor_of(control):
		scroll.ensure_control_visible(control)
		await _frames(2)
	await _tap_node(ui, node_name)


## Everything a reopen must reproduce, including the open month's forecast
## (quotes and fills: nothing is rerolled).
func _report(controller: P13) -> String:
	var baseline: Variant = controller.get_baseline()
	return JSON.stringify(controller.get_run(), "", true) + JSON.stringify(controller.get_chronicle(), "", true) \
		+ JSON.stringify(controller.get_talents(), "", true) + JSON.stringify(controller.get_profile_view(), "", true) \
		+ JSON.stringify(controller.get_records(), "", true) + JSON.stringify(controller.get_score_view(), "", true) \
		+ JSON.stringify(baseline.to_dict(), "", true) + JSON.stringify(controller.get_market_view(), "", true)


## Real SceneTree round trip: P13 Archive -> P12 Normal (its own scene and
## save, opened directly) -> Android Back -> P13 Archive.
func _real_round_trip() -> void:
	change_scene_to_file(P13_SCENE)
	await _frames(4)
	_check(current_scene != null and current_scene.scene_file_path == P13_SCENE, "P13 is the current scene")
	if current_scene == null:
		return
	await _tap_current("Home_archive")
	await _frames(2)
	await _tap_current("Archive_p12")
	await _frames(4)
	_check(current_scene != null and current_scene.scene_file_path == P12_SCENE, "P12 Normal opens its own scene")
	if current_scene == null or current_scene.scene_file_path != P12_SCENE:
		return
	var controller = current_scene.get_controller()
	_check(controller != null and controller.get_directory() == "user://towngame/p12/normal", "the existing P12 Normal save, directly")
	current_scene.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames(4)
	_check(current_scene != null and current_scene.scene_file_path == P13_SCENE, "Android Back really returns to P13")
	if current_scene != null and current_scene.scene_file_path == P13_SCENE:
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
