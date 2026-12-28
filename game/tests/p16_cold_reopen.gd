extends "res://tests/test_p6_ui_flow.gd"
## Run twice in different processes with the SAME new, disposable user data,
## after tests/p5_cold_reopen.gd ... p15_cold_reopen.gd. The P16 player scene
## is mounted with no path override. Never touch an existing player run.
## Every P4-P15 save, record and profile file must stay byte-identical.
##
## create: P16 Normal run 1 is opened through the menus; its opening
## generation (the region included) is on disk while the reveal is shown, no
## Seal is possible before Begin (not even with the current token), and
## leaving to the menu and reopening shows the same region. The reveal is
## left PENDING (Begin is not pressed). The Timber Road challenge is opened,
## its fixed region (Wooded uplands · Dense forest) begun, the June plan
## (Food 9, Stone 8, Wood 8, Wood and Stone exports) set and June sealed:
## Food 18, Stone 9, Wood 20 made, exactly as forecast. Then a real
## scene-change round trip: Archive -> P15 Normal (its own scene and save)
## -> Android Back -> the P16 Archive menu.
## reopen: P16 Normal is still run 1 with no month, the SAME region and the
## reveal pending again (no reroll by a cold reopen); Begin then enables the
## Seal (nothing is sealed). Timber Road is still June sealed with the same
## regional output and no pending reveal. The same forecasts (no reroll) and
## 0 LP are read back, and the same round trip is repeated.
const P16 := preload("res://app/p16_month_controller.gd")
const P15 := preload("res://app/p15_month_controller.gd")
const Geo := preload("res://domain/p16_geography.gd")
const P16Market := preload("res://domain/p13_market.gd")
const P16P3 := preload("res://domain/p3_rules.gd")
const P16_SCENE := "res://ui/p16_main.tscn"
const P15_SCENE := "res://ui/p15_main.tscn"
const LEGACY := ["user://towngame/p4_active_run", "user://towngame/p5/normal", "user://towngame/p5/heating",
	"user://towngame/p5/construction", "user://towngame/p6/normal", "user://towngame/p6/winter",
	"user://towngame/p7/normal", "user://towngame/p7/crisis", "user://towngame/p8/normal", "user://towngame/p8/compound",
	"user://towngame/p9/normal", "user://towngame/p9/governance", "user://towngame/p10/normal", "user://towngame/p10/scoring",
	"user://towngame/p10/records", "user://towngame/p11/normal", "user://towngame/p11/challenge", "user://towngame/p11/records",
	"user://towngame/p11/profile", "user://towngame/p11/challenge_records", "user://towngame/p11/challenge_profile",
	"user://towngame/p12/normal", "user://towngame/p12/harvest", "user://towngame/p12/records", "user://towngame/p12/profile",
	"user://towngame/p13/normal", "user://towngame/p13/trade", "user://towngame/p13/records", "user://towngame/p13/profile",
	"user://towngame/p14/normal", "user://towngame/p14/production", "user://towngame/p14/records", "user://towngame/p14/profile",
	"user://towngame/p15/normal", "user://towngame/p15/research", "user://towngame/p15/records", "user://towngame/p15/profile"]
const TIMBER_ROAD := "uplands:dense_forest"


func _run() -> void:
	_suite = "cold p16"
	var base := OS.get_environment("TOWNGAME_TEST_ROOT").replace("\\", "/").simplify_path()
	var actual := OS.get_user_data_dir().replace("\\", "/").simplify_path()
	var mode := OS.get_cmdline_user_args()
	if base.is_empty() or not base.get_file().begins_with("verify-") or not actual.begins_with(base + "/") \
			or mode.size() != 1 or mode[0] not in ["create", "reopen"]:
		printerr("Cold verification requires the isolated verification script.")
		quit(1)
		return
	var create := mode[0] == "create"
	if create and DirAccess.dir_exists_absolute(P16.P16_ROOT):
		printerr("Expected no P16 saves in the disposable user directory.")
		quit(1)
		return
	if create and not DirAccess.dir_exists_absolute("user://towngame/p15/normal"):
		# Focused runs: make a genuine earlier P15 Normal settlement in the disposable data.
		var earlier := P15.new("normal")
		_check(earlier.open() and earlier.seal(earlier.get_seal_token()), "create earlier P15 Normal settlement")
	var history := _legacy_snapshot()
	_check(not history.is_empty(), "earlier saves present")
	print("legacy ", JSON.stringify(history, "", true).sha256_text())
	var viewport := SubViewport.new()
	viewport.size = Vector2i(BASE)
	root.add_child(viewport)
	var ui = load(P16_SCENE).instantiate()
	viewport.add_child(ui)
	await _frames(3)
	_check_eq(ui.current_view(), "home", "the P16 menu opens")
	# P16 Normal: the pending reveal.
	await _menu_tap(ui, "Home_normal")
	var normal: P16 = ui.get_controller()
	_check(normal != null, "P16 Normal opens")
	if normal == null:
		quit(1)
		return
	_check_eq(normal.get_directory(), P16.P16_ROOT + "/normal", "real P16 Normal slot path")
	_check_eq([normal.get_run().serial, normal.get_run().months, normal.get_profile_view().balance, normal.get_records().size()], [1, 0, 0, 0],
		"P16 Normal run 1: no month yet, 0 LP, no record")
	var region := normal.get_region_view()
	var key := Geo.region_key(region)
	_check_eq(key, Geo.region_key(Geo.region_for_run(1)), "run 1's region from the stable seed derivation")
	_check(Geo.valid_region(Geo.region(str(region["archetype"]), str(region["trait"]))), "a known archetype and a compatible trait")
	_check(region["pending"] and normal.is_region_reveal_pending(), "the reveal is pending before the first month")
	_check(DirAccess.get_files_at(P16.P16_ROOT + "/normal").size() > 0, "the region is saved with the opening generation")
	_check(not normal.can_seal() and not normal.seal(normal.get_seal_token()), "no Seal while the reveal is pending, even with the current token")
	_check_eq(normal.get_run().months, 0, "still no month")
	await _tap_node(ui, "NavOverview")
	_check(_visible(ui, "RegionCard") and _visible(ui, "RegionBegin") and _node(ui, "RegionReroll") == null, "the reveal: Begin, no reroll")
	_check(_disabled(ui, "SealButton"), "the Seal waits for Begin")
	print("region normal ", key)
	if create:
		# Backing out to the menu and reopening never rerolls.
		await _tap_node(ui, "Scenarios")
		await _menu_tap(ui, "Home_normal")
		normal = ui.get_controller()
		_check_eq(JSON.stringify(normal.get_region_view(), "", true), JSON.stringify(region, "", true), "the same region after leaving to the menu")
	print("Saved normal ", _report(normal).sha256_text())
	if not create:
		# Begin is a view acknowledgement only: it enables the Seal and saves nothing.
		await _tap_node(ui, "NavOverview")
		await _tap_node(ui, "RegionBegin")
		_check(not normal.is_region_reveal_pending() and not _disabled(ui, "SealButton"), "Begin enables the Seal")
		_check_eq([normal.get_run().months, Geo.region_key(normal.get_region_view())], [0, key], "Begin seals nothing and keeps the region")
	await _tap_node(ui, "Scenarios")
	# The Timber Road challenge.
	await _menu_tap(ui, "Home_challenges")
	await _menu_tap(ui, "Challenge_geography")
	var road: P16 = ui.get_controller()
	_check(road != null and road.is_practice() and road.get_p16_key() == "geography", "Timber Road opens in the P16 scene")
	if road == null:
		quit(1)
		return
	_check_eq(road.get_directory(), P16.P16_ROOT + "/geography", "real challenge slot path")
	_check_eq(Geo.region_key(road.get_region_view()), TIMBER_ROAD, "the fixed challenge region")
	print("region geography ", Geo.region_key(road.get_region_view()))
	if create:
		_check(road.is_region_reveal_pending(), "the challenge region is revealed first")
		await _tap_node(ui, "NavOverview")
		await _tap_node(ui, "RegionBegin")
		_check(road.apply_edits({P16P3.ASSIGN_PREFIX + "food": 9, P16P3.ASSIGN_PREFIX + "stone": 8, P16P3.ASSIGN_PREFIX + "wood": 8,
			P16Market.choice_id("wood", "side"): "export", P16Market.choice_id("stone", "side"): "export"}), "the Timber Road June plan")
		var g := road.get_geography_forecast()
		_check_eq([g["production"]["food"]["made"], g["production"]["stone"]["made"], g["production"]["wood"]["made"]], [18, 9, 20],
			"the June forecast: Food 18, Stone 9, Wood 20")
		_check(await _seal_via_ui(ui), "seal June 1256")
	var last := road.get_last_geography()
	_check(not last.is_empty(), "the sealed June geography")
	if not last.is_empty():
		_check_eq([last["production"]["food"]["made"], last["production"]["stone"]["made"], last["production"]["wood"]["made"]], [18, 9, 20],
			"sealed June equals its forecast: Food 18, Stone 9, Wood 20")
	_check_eq([road.get_run().months, road.is_region_reveal_pending(), road.get_profile_view().balance], [1, false, 0],
		"June sealed, no reveal after a sealed month, 0 LP")
	print("Saved geography ", _report(road).sha256_text())
	await _tap_node(ui, "Scenarios")
	await _unmount(ui)
	await _real_round_trip()
	_check_eq(_legacy_snapshot(), history, "all earlier generation bytes unchanged")
	print("cold p16 ", mode[0], ": ", _checks, " checks, ", _failures, " failures")
	quit(0 if _failures == 0 else 1)


func _menu_tap(ui, node_name: String) -> void:
	var control := _node(ui, node_name) as Control
	var scroll := _node(ui, "MenuScroll") as ScrollContainer
	if control != null and scroll != null and scroll.is_ancestor_of(control):
		scroll.ensure_control_visible(control)
		await _frames(2)
	await _tap_node(ui, node_name)


## Everything a reopen must reproduce, including the open month's forecast
## (quotes, research, the treasury and the regional block: nothing is
## rerolled) and the region view (with its pending flag).
func _report(controller: P16) -> String:
	var baseline: Variant = controller.get_baseline()
	return JSON.stringify(controller.get_run(), "", true) + JSON.stringify(controller.get_chronicle(), "", true) \
		+ JSON.stringify(controller.get_talents(), "", true) + JSON.stringify(controller.get_profile_view(), "", true) \
		+ JSON.stringify(controller.get_records(), "", true) + JSON.stringify(controller.get_score_view(), "", true) \
		+ JSON.stringify(baseline.to_dict(), "", true) + JSON.stringify(controller.get_market_view(), "", true) \
		+ JSON.stringify(controller.get_research_view(), "", true) + JSON.stringify(controller.get_treasury_view(), "", true) \
		+ JSON.stringify(controller.get_region_view(), "", true) + JSON.stringify(controller.get_geography_forecast(), "", true) \
		+ JSON.stringify(controller.get_last_geography(), "", true)


## Real SceneTree round trip: P16 Archive -> P15 Normal (its own scene and
## save) -> Android Back -> P16 Archive.
func _real_round_trip() -> void:
	change_scene_to_file(P16_SCENE)
	await _frames(4)
	_check(current_scene != null and current_scene.scene_file_path == P16_SCENE, "P16 is the current scene")
	if current_scene == null:
		return
	await _tap_current("Home_archive")
	await _frames(2)
	await _tap_current("Archive_p15")
	await _frames(4)
	_check(current_scene != null and current_scene.scene_file_path == P15_SCENE, "P15 Normal opens its own scene")
	if current_scene == null or current_scene.scene_file_path != P15_SCENE:
		return
	var controller = current_scene.get_controller()
	_check(controller != null and controller is P15 and not controller is P16 and controller.get_directory() == "user://towngame/p15/normal",
		"the existing P15 Normal save, directly, under the P15 rules")
	current_scene.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames(4)
	_check(current_scene != null and current_scene.scene_file_path == P16_SCENE, "Android Back really returns to P16")
	if current_scene != null and current_scene.scene_file_path == P16_SCENE:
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
