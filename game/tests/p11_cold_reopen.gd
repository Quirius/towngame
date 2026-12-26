extends "res://tests/test_p6_ui_flow.gd"
## Run twice in different processes with the SAME new, disposable user data,
## after tests/p5_cold_reopen.gd ... p10_cold_reopen.gd. The configured
## player scene (P11) is mounted with no path override. Never touch an
## existing player run. The P4-P10 saves and records must stay byte-identical.
##
## create: the Legacy challenge is opened through the menus, its prepared
## plan sealed (overthrow, practice award), Preparedness bought for 5 LP on
## its Legacy screen and the next settlement started and sealed once; the
## real Normal run 1 is started and sealed once. Then a real scene-change
## round trip: Challenges -> an earlier challenge's own scene (opened
## directly) -> Android Back -> the P11 Challenges menu.
## reopen: the same runs, awards, purchase, talents, records and real 0 LP are
## read back, and the same round trip is repeated.
const P11 := preload("res://app/p11_month_controller.gd")
const P10 := preload("res://app/p10_month_controller.gd")
const P9StateScript := preload("res://domain/p9_state.gd")
const P11_SCENE := "res://ui/p11_main.tscn"
const LEGACY := ["user://towngame/p4_active_run", "user://towngame/p5/normal", "user://towngame/p5/heating",
	"user://towngame/p5/construction", "user://towngame/p6/normal", "user://towngame/p6/winter",
	"user://towngame/p7/normal", "user://towngame/p7/crisis", "user://towngame/p8/normal", "user://towngame/p8/compound",
	"user://towngame/p9/normal", "user://towngame/p9/governance", "user://towngame/p10/normal", "user://towngame/p10/scoring",
	"user://towngame/p10/records"]


func _run() -> void:
	_suite = "cold p11"
	var base := OS.get_environment("TOWNGAME_TEST_ROOT").replace("\\", "/").simplify_path()
	var actual := OS.get_user_data_dir().replace("\\", "/").simplify_path()
	var mode := OS.get_cmdline_user_args()
	if base.is_empty() or not base.get_file().begins_with("verify-") or not actual.begins_with(base + "/") \
			or mode.size() != 1 or mode[0] not in ["create", "reopen"]:
		printerr("Cold verification requires the isolated verification script.")
		quit(1)
		return
	var create := mode[0] == "create"
	if create and DirAccess.dir_exists_absolute(P11.P11_ROOT):
		printerr("Expected no P11 saves in the disposable user directory.")
		quit(1)
		return
	if create and not DirAccess.dir_exists_absolute("user://towngame/p10/scoring"):
		# Focused runs: make a genuine earlier P10 Score challenge in the disposable data.
		var earlier := P10.new("scoring")
		_check(earlier.open() and earlier.seal(earlier.get_seal_token()), "create earlier P10 Score challenge")
	var history := _legacy_snapshot()
	_check(not history.is_empty(), "earlier saves present")
	print("legacy ", JSON.stringify(history, "", true).sha256_text())
	var viewport := SubViewport.new()
	viewport.size = Vector2i(BASE)
	root.add_child(viewport)
	# Since P12 the P11 scene is retained and mounted directly.
	var ui = load(P11_SCENE).instantiate()
	viewport.add_child(ui)
	await _frames(3)
	_check_eq(ui.current_view(), "home", "the P11 menu opens")
	var food: int = P9StateScript.establish("normal").town.stocks["food"]
	# The Legacy challenge (practice profile).
	await _menu_tap(ui, "Home_challenges")
	await _menu_tap(ui, "Challenge_legacy")
	var challenge: P11 = ui.get_controller()
	_check_eq(challenge.get_directory(), P11.P11_ROOT + "/challenge", "real practice slot path")
	if create:
		_check(challenge.is_prepared_turn(), "the prepared turn")
		_check(await _seal_via_ui(ui), "seal the prepared plan")
		_check(challenge.is_terminal() and challenge.get_final_state() == "saved", "overthrown, practice award saved")
		await _tap_node(ui, "OpenLegacy")
		await _menu_tap(ui, "Buy_preparedness")
		await _tap_node(ui, "ConfirmOk")
		await _menu_tap(ui, "LegacyPlay")
		challenge = ui.get_controller()
		_check(await _seal_via_ui(ui), "seal the next settlement once")
	_check_eq([challenge.get_run().serial, challenge.get_run().months, challenge.get_talents().preparedness], [2, 1, 1], "practice run 2 with Preparedness 1")
	_check_eq(challenge.get_profile_view().awards.size(), 1, "exactly one practice award")
	_check_eq(challenge.get_profile_view().balance, challenge.get_records()[0].score / 100 - 5, "the award minus 5 LP")
	_check_eq(challenge.get_last_outcome().record.opening.stocks.food, food + 5, "run 2 opened with 5 more Food")
	print("Saved challenge ", _report(challenge).sha256_text())
	await _tap_node(ui, "Scenarios")
	_check_eq(ui.current_view(), "challenges", "Back returns to Challenges")
	await _menu_tap(ui, "MenuBack")
	# The real Normal run.
	await _menu_tap(ui, "Home_normal")
	var normal: P11 = ui.get_controller()
	_check_eq(normal.get_directory(), P11.P11_ROOT + "/normal", "real Normal slot path")
	if create:
		_check(await _seal_via_ui(ui), "seal Normal month 1")
	_check_eq([normal.get_run().serial, normal.get_run().months, normal.get_profile_view().balance, normal.get_records().size()], [1, 1, 0, 0],
		"Normal run 1: real Legacy 0 LP, no practice record")
	_check_eq(normal.get_baseline().month, 2, "Normal continues in its second month")
	print("Saved normal ", _report(normal).sha256_text())
	await _tap_node(ui, "Scenarios")
	await _unmount(ui)
	await _real_round_trip()
	_check_eq(_legacy_snapshot(), history, "all earlier generation bytes unchanged")
	print("cold p11 ", mode[0], ": ", _checks, " checks, ", _failures, " failures")
	quit(0 if _failures == 0 else 1)


func _menu_tap(ui, node_name: String) -> void:
	var control := _node(ui, node_name) as Control
	var scroll := _node(ui, "MenuScroll") as ScrollContainer
	if control != null and scroll != null and scroll.is_ancestor_of(control):
		scroll.ensure_control_visible(control)
		await _frames(2)
	await _tap_node(ui, node_name)


func _report(controller: P11) -> String:
	return JSON.stringify(controller.get_run(), "", true) + JSON.stringify(controller.get_chronicle(), "", true) \
		+ JSON.stringify(controller.get_talents(), "", true) + JSON.stringify(controller.get_carry(), "", true) \
		+ JSON.stringify(controller.get_profile_view(), "", true) + JSON.stringify(controller.get_records(), "", true)


## Real SceneTree round trip through the player's menus into the earlier P10
## Score challenge and back (its save exists; opening it only reads).
func _real_round_trip() -> void:
	change_scene_to_file(P11_SCENE)
	await _frames(4)
	_check(current_scene != null and current_scene.scene_file_path == P11_SCENE, "P11 is the current scene")
	if current_scene == null:
		return
	await _tap_current("Home_challenges")
	await _frames(2)
	await _tap_current("Challenge_scoring")
	await _frames(4)
	_check(current_scene != null and current_scene.scene_file_path == "res://ui/p10_main.tscn", "Score challenge opens its own scene")
	if current_scene == null or current_scene.scene_file_path != "res://ui/p10_main.tscn":
		return
	var controller = current_scene.get_controller()
	_check(controller != null and controller.get_directory() == "user://towngame/p10/scoring", "the existing Score challenge save, directly")
	_check(not current_scene.find_child("ScenarioSelector", true, false).is_visible_in_tree(), "no nested selector")
	current_scene.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames(4)
	_check(current_scene != null and current_scene.scene_file_path == P11_SCENE, "Android Back really returns to P11")
	if current_scene != null and current_scene.scene_file_path == P11_SCENE:
		_check_eq(current_scene.current_view(), "challenges", "on the Challenges menu")
		current_scene.queue_free()
		await _frames(2)


func _legacy_snapshot() -> Dictionary:
	var snapshot := {}
	for directory in LEGACY:
		if DirAccess.dir_exists_absolute(directory):
			for file in DirAccess.get_files_at(directory):
				snapshot[directory + "/" + file] = FileAccess.get_sha256(directory + "/" + file)
	return snapshot
