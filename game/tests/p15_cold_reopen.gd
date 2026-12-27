extends "res://tests/test_p6_ui_flow.gd"
## Run twice in different processes with the SAME new, disposable user data,
## after tests/p5_cold_reopen.gd ... p14_cold_reopen.gd. The configured
## player scene (P15) is mounted with no path override. Never touch an
## existing player run. Every P4-P14 save, record and profile file must stay
## byte-identical.
##
## create: P15 Normal run 1 is opened through the menus, a Scholar's Hall
## planned with 2 builders and the month sealed once; the Research challenge
## is opened, Improved granaries commissioned and June sealed into debt (-2
## Coin). Then a real scene-change round trip: Archive -> P14 Normal (opened
## directly in its own scene and save) -> Android Back -> the P15 Archive menu.
## reopen: the same runs, months, the open Hall, the scholars, focus, paid
## progress, the signed treasury and its debt months, Chronicle, the same
## forecast (no reroll) and 0 LP are read back, and the same round trip is
## repeated.
const P15 := preload("res://app/p15_month_controller.gd")
const P14 := preload("res://app/p14_month_controller.gd")
const P15_SCENE := "res://ui/p15_main.tscn"
const P14_SCENE := "res://ui/p14_main.tscn"
const LEGACY := ["user://towngame/p4_active_run", "user://towngame/p5/normal", "user://towngame/p5/heating",
	"user://towngame/p5/construction", "user://towngame/p6/normal", "user://towngame/p6/winter",
	"user://towngame/p7/normal", "user://towngame/p7/crisis", "user://towngame/p8/normal", "user://towngame/p8/compound",
	"user://towngame/p9/normal", "user://towngame/p9/governance", "user://towngame/p10/normal", "user://towngame/p10/scoring",
	"user://towngame/p10/records", "user://towngame/p11/normal", "user://towngame/p11/challenge", "user://towngame/p11/records",
	"user://towngame/p11/profile", "user://towngame/p11/challenge_records", "user://towngame/p11/challenge_profile",
	"user://towngame/p12/normal", "user://towngame/p12/harvest", "user://towngame/p12/records", "user://towngame/p12/profile",
	"user://towngame/p13/normal", "user://towngame/p13/trade", "user://towngame/p13/records", "user://towngame/p13/profile",
	"user://towngame/p14/normal", "user://towngame/p14/production", "user://towngame/p14/records", "user://towngame/p14/profile"]


func _run() -> void:
	_suite = "cold p15"
	var base := OS.get_environment("TOWNGAME_TEST_ROOT").replace("\\", "/").simplify_path()
	var actual := OS.get_user_data_dir().replace("\\", "/").simplify_path()
	var mode := OS.get_cmdline_user_args()
	if base.is_empty() or not base.get_file().begins_with("verify-") or not actual.begins_with(base + "/") \
			or mode.size() != 1 or mode[0] not in ["create", "reopen"]:
		printerr("Cold verification requires the isolated verification script.")
		quit(1)
		return
	var create := mode[0] == "create"
	if create and DirAccess.dir_exists_absolute(P15.P15_ROOT):
		printerr("Expected no P15 saves in the disposable user directory.")
		quit(1)
		return
	if create and not DirAccess.dir_exists_absolute("user://towngame/p14/normal"):
		# Focused runs: make a genuine earlier P14 Normal settlement in the disposable data.
		var earlier := P14.new("normal")
		_check(earlier.open() and earlier.seal(earlier.get_seal_token()), "create earlier P14 Normal settlement")
	var history := _legacy_snapshot()
	_check(not history.is_empty(), "earlier saves present")
	print("legacy ", JSON.stringify(history, "", true).sha256_text())
	var viewport := SubViewport.new()
	viewport.size = Vector2i(BASE)
	root.add_child(viewport)
	var ui = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	viewport.add_child(ui)
	await _frames(3)
	_check_eq(ui.current_view(), "home", "the P15 menu opens")
	# P15 Normal.
	await _menu_tap(ui, "Home_normal")
	var normal: P15 = ui.get_controller()
	_check_eq(normal.get_directory(), P15.P15_ROOT + "/normal", "real P15 Normal slot path")
	if create:
		_check(normal.commission_project("scholars_hall", 2, "normal"), "plan a Scholar's Hall with 2 builders")
		_check(await _seal_via_ui(ui), "seal P15 Normal month 1")
	_check_eq([normal.get_run().serial, normal.get_run().months, normal.get_profile_view().balance, normal.get_records().size()], [1, 1, 0, 0],
		"P15 Normal run 1: one month, 0 LP, no record")
	_check_eq(normal.get_projects().size(), 1, "the Scholar's Hall is open")
	print("Saved normal ", _report(normal).sha256_text())
	await _tap_node(ui, "Scenarios")
	# The Research challenge.
	await _menu_tap(ui, "Home_challenges")
	await _menu_tap(ui, "Challenge_research")
	var research: P15 = ui.get_controller()
	_check_eq(research.get_directory(), P15.P15_ROOT + "/research", "real challenge slot path")
	if create:
		_check(research.commission_research("granaries"), "commission Improved granaries")
		_check(await _seal_via_ui(ui), "seal June 1255")
	var baseline: Variant = research.get_baseline()
	_check_eq([research.get_run().months, baseline.stocks["coin"], research.get_treasury_view()["debt_months"]], [1, -2, 1],
		"June sealed: Coin -2, one indebted month")
	var view := research.get_research_view()
	_check_eq([view["committed_focus"], view["focus"], view["work"]["points"], view["work"]["cost"]], ["granaries", "granaries", 4, 8],
		"the July forecast resumes Improved granaries: 4 research for 8 Coin")
	print("Saved research ", _report(research).sha256_text())
	await _tap_node(ui, "Scenarios")
	await _unmount(ui)
	await _real_round_trip()
	_check_eq(_legacy_snapshot(), history, "all earlier generation bytes unchanged")
	print("cold p15 ", mode[0], ": ", _checks, " checks, ", _failures, " failures")
	quit(0 if _failures == 0 else 1)


func _menu_tap(ui, node_name: String) -> void:
	var control := _node(ui, node_name) as Control
	var scroll := _node(ui, "MenuScroll") as ScrollContainer
	if control != null and scroll != null and scroll.is_ancestor_of(control):
		scroll.ensure_control_visible(control)
		await _frames(2)
	await _tap_node(ui, node_name)


## Everything a reopen must reproduce, including the open month's forecast
## (quotes, research and the treasury: nothing is rerolled).
func _report(controller: P15) -> String:
	var baseline: Variant = controller.get_baseline()
	return JSON.stringify(controller.get_run(), "", true) + JSON.stringify(controller.get_chronicle(), "", true) \
		+ JSON.stringify(controller.get_talents(), "", true) + JSON.stringify(controller.get_profile_view(), "", true) \
		+ JSON.stringify(controller.get_records(), "", true) + JSON.stringify(controller.get_score_view(), "", true) \
		+ JSON.stringify(baseline.to_dict(), "", true) + JSON.stringify(controller.get_market_view(), "", true) \
		+ JSON.stringify(controller.get_research_view(), "", true) + JSON.stringify(controller.get_treasury_view(), "", true)


## Real SceneTree round trip: P15 Archive -> P14 Normal (its own scene and
## save, opened directly) -> Android Back -> P15 Archive.
func _real_round_trip() -> void:
	change_scene_to_file(P15_SCENE)
	await _frames(4)
	_check(current_scene != null and current_scene.scene_file_path == P15_SCENE, "P15 is the current scene")
	if current_scene == null:
		return
	await _tap_current("Home_archive")
	await _frames(2)
	await _tap_current("Archive_p14")
	await _frames(4)
	_check(current_scene != null and current_scene.scene_file_path == P14_SCENE, "P14 Normal opens its own scene")
	if current_scene == null or current_scene.scene_file_path != P14_SCENE:
		return
	var controller = current_scene.get_controller()
	_check(controller != null and controller is P14 and not controller is P15 and controller.get_directory() == "user://towngame/p14/normal",
		"the existing P14 Normal save, directly, under the P14 rules")
	current_scene.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames(4)
	_check(current_scene != null and current_scene.scene_file_path == P15_SCENE, "Android Back really returns to P15")
	if current_scene != null and current_scene.scene_file_path == P15_SCENE:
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
