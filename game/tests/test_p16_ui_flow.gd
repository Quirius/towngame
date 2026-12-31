extends "res://tests/test_p15_ui_flow.gd"
## Mount the configured P16 player scene with only the save location,
## storage, route handler and viewport injected; the same paired touch and
## emulated mouse stream as the P4-P15 suites. Checks the P16 menus (Normal,
## Legacy, one consolidated Challenges list with Timber Road first and the
## P15 Research challenge second, an Archive with P15 Normal first), the
## routes to P15 Normal and the P15 Research challenge (their own scene) and
## Back to P16, P16 Normal's region reveal (archetype, trait, signed chips,
## no reroll, Seal off until Begin, the same region after leaving and
## reopening), the compact Region card after Begin with the month's regional
## line, the Regional Market line on Economy, the Report's Region row, the
## Timber Road challenge played through the pages to completion, the Debug
## P16 replay card, and layout at 1280x590, 1600x900, POCO 2772x1280 with
## safe insets. Every displayed number is the controller's.
const P16 := preload("res://app/p16_month_controller.gd")
const P16Text := preload("res://ui/p16_feedback.gd")
const P16Geo := preload("res://domain/p16_geography.gd")
const P16Market := preload("res://domain/p13_market.gd")
const P16P3 := preload("res://domain/p3_rules.gd")
const P16_SCENE := "res://ui/p16_main.tscn"
const P16_CHALLENGE_IDS := ["geography", "research", "production", "trade", "harvest", "legacy", "scoring", "governance", "compound", "crisis", "winter",
	"heating", "construction"]
const P16_ARCHIVED := ["p15", "p14", "p13", "p12", "p11", "p10", "p9", "p8", "p7", "p6", "p5"]


func _run() -> void:
	_suite = "test_p16_ui_flow"
	_check_eq(ProjectSettings.get_setting("application/run/main_scene"), "res://ui/p18_main.tscn", "player entry is P18; P16 retained")
	_check(ResourceLoader.exists(P16_SCENE), "the P16 scene is retained")
	for scene in [P15_SCENE, P14_SCENE, P13_SCENE, P12_SCENE, P11_SCENE, P10_SCENE, P9_SCENE, P8_SCENE, P7_SCENE, P6_SCENE, P5_SCENE]:
		_check(ResourceLoader.exists(scene), "earlier scene retained: " + scene)
	await _menus_p16()
	await _routes_p16()
	await _normal_p16()
	await _geography_p16()
	await _layout_p16(BASE, 1.0, Vector4.ZERO)
	await _layout_p16(DESKTOP_16_9, 1.0, Vector4.ZERO)
	await _layout_p16(POCO, POCO_SCALE, Vector4(48, 20, 60, 24))
	_finish()


func _mounted_scene() -> String:
	return P16_SCENE


func _p16(ui) -> P16:
	return ui.get_controller() as P16


func _p16_files(dir: String) -> int:
	var count := 0
	for sub in ["normal", "geography", "profile", "records"]:
		if DirAccess.dir_exists_absolute(dir + "/" + sub):
			count += DirAccess.get_files_at(dir + "/" + sub).size()
	return count


func _menus_p16() -> void:
	var dir := _fresh_dir("p16_menus")
	var ui = await _launch_p11(dir)
	_check_eq(ui.current_view(), "home", "the top menu")
	_check_eq([_text(ui, "Home_normal"), _text(ui, "Home_legacy"), _text(ui, "Home_challenges"), _text(ui, "Home_archive")],
		["Normal", "Legacy", "Challenges", "Archive"], "four clear choices")
	_check_has(_text(ui, "HomeLegacy"), "Legacy: 0 LP", "a fresh P16 profile has 0 LP")
	await _tap_menu(ui, "Home_challenges")
	var titles := []
	for id in P16_CHALLENGE_IDS:
		_check(_node(ui, "Challenge_" + id) != null, "challenge listed: " + id)
		titles.append(_text(ui, "Challenge_" + id))
	_check_eq(titles, ["Timber Road", "Research", "Production", "Trade", "Sick harvest", "Legacy challenge", "Score challenge", "Governance challenge",
		"Compound crisis", "Political crisis", "Hard winter", "Heating shortage", "Construction"], "one consolidated list, Timber Road first, the P15 Research second")
	await _tap_menu(ui, "MenuBack")
	await _tap_menu(ui, "Home_archive")
	var archived := []
	for id in P16_ARCHIVED:
		_check(_node(ui, "Archive_" + id) != null, "archived Normal listed: " + id)
		archived.append(_text(ui, "Archive_" + id))
	_check_eq(archived[0], "Research Normal", "P15 Normal is the first archived settlement")
	_check_eq(archived[1], "Production Normal", "then P14 Normal")
	await _tap_menu(ui, "MenuBack")
	await _tap_menu(ui, "Home_legacy")
	_check_eq([_text(ui, "LegacyBalance"), _text(ui, "LegacyPlay")], ["0 LP", "Start first settlement"], "the P16 profile starts fresh")
	_check_eq(_p16_files(dir), 0, "menus and the Legacy screen create no run, no region and write nothing")
	await _unmount(ui)


func _mount_routed_p16(scene_path: String, key: String, view: String, dir: String):
	var viewport := SubViewport.new()
	viewport.size = Vector2i(BASE)
	root.add_child(viewport)
	var ui = load(scene_path).instantiate()
	ui.setup(null, _on_quit_requested, 1.0, Vector4.ZERO)
	ui.save_root = dir
	ui.current_handler = _on_current
	if "legacy_handler" in ui:
		ui.legacy_handler = _on_legacy
	ui.route_handler = _on_route
	LegacyRoute.offer(self, scene_path, key, P16_SCENE, view)
	viewport.add_child(ui)
	await _frames(4)
	return ui


func _routes_p16() -> void:
	var dir := _fresh_dir("p16_routes")
	var ui = await _launch_p11(dir)
	var cases := [["Home_archive", "Archive_p15", P15_SCENE, "normal", "archive"], ["Home_challenges", "Challenge_research", P15_SCENE, "research", "challenges"],
		["Home_archive", "Archive_p14", P14_SCENE, "normal", "archive"], ["Home_challenges", "Challenge_production", P14_SCENE, "production", "challenges"]]
	for entry in cases:
		await _tap_menu(ui, entry[0])
		var before := _routes.size()
		await _tap_menu(ui, entry[1])
		_check_eq(_routes.size(), before + 1, entry[1] + " leaves for its own scene")
		if _routes.size() == before + 1:
			var route: Array = _routes.back()
			_check_eq([route[0], route[1].key, route[1].back, route[1].view], [entry[2], entry[3], P16_SCENE, entry[4]], entry[1] + " route")
		ui.go_back()
		await _frames(2)
	_check_eq(_p16_files(dir), 0, "leaving for an earlier scene writes nothing here")
	await _unmount(ui)
	# P15 Normal and the P15 Research challenge open directly in the P15 scene, saves and rules; Back returns to P16.
	for entry in [["normal", "archive", "p16_route_p15"], ["research", "challenges", "p16_route_research"]]:
		var save := _fresh_dir(entry[2])
		var old = await _mount_routed_p16(P15_SCENE, entry[0], entry[1], save)
		var controller = old.get_controller()
		_check(controller != null and controller is P15 and not controller is P16, "P15 %s opens directly under the P15 rules, without a region" % entry[0])
		if controller != null:
			_check_eq(controller.get_directory(), save + "/" + entry[0], "its own unchanged save")
			_check(_node(old, "RegionCard") == null and _node(old, "MarketRegion") == null, "the P15 scene has no region card")
			_check(await _seal_via_ui(old), "the P15 settlement can be played")
			var before := _routes.size()
			await _tap_node(old, "Scenarios")
			_check_eq(_routes.size(), before + 1, "Back from P15 %s returns to the P16 menu" % entry[0])
			if _routes.size() == before + 1:
				_check_eq([_routes.back()[0], _routes.back()[1].view], [P16_SCENE, entry[1]], "to the " + entry[1])
		await _unmount(old)


func _normal_p16() -> void:
	var dir := _fresh_dir("p16_normal")
	var ui = await _launch_p11(dir)
	await _tap_menu(ui, "Home_normal")
	var controller := _p16(ui)
	_check(controller != null and controller.get_p16_key() == "normal" and not controller.is_practice(), "P16 Normal opens")
	if controller == null:
		await _unmount(ui)
		return
	_check_eq(controller.get_directory(), dir + "/normal", "its own slot")
	_check(_p16_files(dir) > 0, "the opening generation, region included, is written before the reveal is shown")
	var view := controller.get_region_view()
	var region := P16Geo.region_for_run(int(controller.get_run()["serial"]))
	_check(view["pending"] and view["archetype"] == region["archetype"] and view["trait"] == region["trait"], "the run's region is revealed")
	await _tap_node(ui, "NavOverview")
	_check(_visible(ui, "RegionCard"), "the reveal card on Overview")
	_check_eq(_text(ui, "RegionTitle"), P16Text.title(view), "archetype and trait")
	_check(_visible(ui, "RegionBlurb") and _visible(ui, "RegionPros") and _visible(ui, "RegionCons"), "the land, its advantages and drawbacks")
	_check_eq(_text(ui, "RegionPros"), P16Text.pros_line(view), "the exact advantages")
	_check_eq(_text(ui, "RegionCons"), P16Text.cons_line(view), "the exact drawbacks")
	var rows: Array = []
	rows.append_array(view["pros"])
	rows.append_array(view["cons"])
	for i in rows.size():
		_check(_visible(ui, "RegionChip_%d" % i) and _text(ui, "RegionChip_%dText" % i) == P16Text.chip_text(rows[i]), "chip %d shows %s" % [i, rows[i]["text"]])
	_check_has(_text(ui, "RegionNote"), "no reroll", "fixed for the run, no reroll")
	_check(_node(ui, "RegionReroll") == null, "there is no reroll button")
	_check(_visible(ui, "RegionBegin") and not _disabled(ui, "RegionBegin"), "Begin is offered")
	_check(_disabled(ui, "SealButton"), "no Seal before Begin")
	_check_has(_text(ui, "SealHint"), "press Begin", "the Seal says why")
	# Leaving and reopening before Begin shows the same region again.
	await _unmount(ui)
	ui = await _launch_p11(dir)
	await _tap_menu(ui, "Home_normal")
	controller = _p16(ui)
	_check(controller != null and controller.is_region_reveal_pending(), "the reveal is pending after a reopen")
	if controller == null:
		await _unmount(ui)
		return
	_check_eq(JSON.stringify(controller.get_region_view(), "", true), JSON.stringify(view, "", true), "the same region after leaving (no reroll)")
	await _tap_node(ui, "NavOverview")
	await _tap_node(ui, "RegionBegin")
	_check(not controller.is_region_reveal_pending(), "Begin ends the reveal")
	_check(not _visible(ui, "RegionBegin") and not _visible(ui, "RegionPros"), "the card shrinks to the title and chips")
	_check(_visible(ui, "RegionCard") and _visible(ui, "RegionChip_0"), "the region stays in view")
	var month := P16Text.month_line(controller.get_geography_forecast())
	_check_eq(_text(ui, "RegionMonth"), month, "the month's regional line from the exact forecast")
	_check(not _disabled(ui, "SealButton"), "the Seal is available after Begin")
	await _tap_node(ui, "NavEconomy")
	var g := controller.get_geography_forecast()
	_check_eq(_text(ui, "MarketRegion"), P16Text.market_line(g), "the Market card names the regional capacity and availability")
	_check(await _seal_via_ui(ui), "seal March 1250")
	_check_eq(controller.get_run()["months"], 1, "one month sealed")
	_check(not _disabled(ui, "LastMonth"), "the report of March is available")
	await _tap_node(ui, "LastMonth")
	_check_eq(_text(ui, "ReportRegion_text"), P16Text.month_line(controller.get_last_geography()), "the report's Region row")
	await _tap_node(ui, "ReportClose")
	await _tap_node(ui, "NavChronicle")
	var rule := _node(ui, "ChronicleRule") as Label
	_check(rule != null and rule.text.ends_with(P16Text.rule_line()), "the Chronicle explains the region")
	await _tap_node(ui, "NavDebug")
	_check(_visible(ui, "P16ReplayCard") and _visible(ui, "P16ReplayRun"), "Debug offers the P16 replay")
	_check_eq(_text(ui, "P16ReplayStatus"), "P16 geography replay: not run", "not run until asked")
	await _unmount(ui)


func _geography_p16() -> void:
	var dir := _fresh_dir("p16_geography")
	var ui = await _launch_p11(dir)
	await _tap_menu(ui, "Home_challenges")
	await _tap_menu(ui, "Challenge_geography")
	var controller := _p16(ui)
	_check(controller != null and controller.is_practice() and controller.get_p16_key() == "geography", "Timber Road opens in this scene")
	if controller == null:
		await _unmount(ui)
		return
	_check_has(_text(ui, "ScenarioTitle"), "Timber Road · run 1  ·  PRACTICE", "practice is explicit")
	_check_eq(_text(ui, "HeaderRes_coin"), "4", "4 Coin at the start")
	_check_eq(_text(ui, "RegionTitle"), "Wooded uplands · Dense forest", "the fixed region")
	_check_has(_text(ui, "RegionNote"), "Practice only", "the challenge region is fixed")
	await _tap_node(ui, "RegionBegin")
	# June: Food 9, Stone 8, Wood 8, Wood and Stone exports.
	_check(controller.apply_edits({P16P3.ASSIGN_PREFIX + "food": 9, P16P3.ASSIGN_PREFIX + "stone": 8, P16P3.ASSIGN_PREFIX + "wood": 8,
		P16Market.choice_id("wood", "side"): "export", P16Market.choice_id("stone", "side"): "export"}), "the Timber Road plan")
	var g := controller.get_geography_forecast()
	_check_eq([g["production"]["food"]["made"], g["production"]["stone"]["made"], g["production"]["wood"]["made"]], [18, 9, 20],
		"the forecast: Food 22 -> 18, Stone 8 -> 9, Wood 16 -> 20")
	await _tap_node(ui, "NavOverview")
	_check_has(_text(ui, "RegionMonth"), "food -4", "the regional line names the lost Food")
	await _tap_node(ui, "NavEconomy")
	_check_has(_text(ui, "MarketRegion"), "capacity 16 (-20% of 20)", "the regional capacity on the Market card")
	for month in ["June", "July", "August"]:
		_check(await _seal_via_ui(ui), month + " sealed")
	_check(controller.is_terminal() and _visible(ui, "RunEndCard"), "the challenge has ended")
	_check_eq(controller.get_run()["status"], "complete", "complete: fed, 48 exported, 37 Coin")
	_check_eq([controller.get_objective()["exported"], controller.get_baseline().stocks["coin"]], [48, 37], "48 Wood and Stone sold, 37 Coin")
	_check_has(_text(ui, "RunEndTitle"), "Challenge complete", "the result")
	_check_eq(_text(ui, "RunRecord"), "Practice only: no record and no Legacy Points.", "no LP")
	_check_eq([DirAccess.dir_exists_absolute(dir + "/records"), DirAccess.dir_exists_absolute(dir + "/profile")], [false, false], "practice writes no record or profile")
	await _unmount(ui)


func _layout_p16(view: Vector2, scale: float, insets: Vector4) -> void:
	var dir := _fresh_dir("p16_layout")
	var ui = await _launch_p11(dir, view, scale, insets)
	var safe := Rect2(insets.x * scale, insets.y * scale, view.x - (insets.x + insets.z) * scale, view.y - (insets.y + insets.w) * scale).grow(1)
	for control in ["Home_normal", "Home_legacy", "Home_challenges", "Home_archive"]:
		_check(safe.encloses(_node(ui, control).get_global_rect()), "top menu fits %s at %s" % [control, view])
	await _tap_menu(ui, "Home_challenges")
	var menu := _node(ui, "MenuScroll") as ScrollContainer
	for id in P16_CHALLENGE_IDS:
		var button := _node(ui, "Challenge_" + id) as Control
		menu.ensure_control_visible(button)
		await _frames(2)
		_check(safe.encloses(button.get_global_rect()) and button.get_global_rect().size.y >= 44.0 * scale - 1.0, "challenge %s reachable at %s" % [id, view])
	await _tap_menu(ui, "MenuBack")
	await _tap_menu(ui, "Home_normal")
	await _tap_node(ui, "NavOverview")
	var card := _node(ui, "RegionCard") as Control
	_check(card != null and card.is_visible_in_tree() and card.get_combined_minimum_size().x <= _scroll(ui).size.x + 1, "the reveal fits at %s" % view)
	var begin := _node(ui, "RegionBegin") as Control
	if begin != null:
		_scroll(ui).ensure_control_visible(begin)
		await _frames(2)
	_check(begin != null and begin.get_global_rect().size.y >= 44.0 * scale - 1.0 and safe.encloses(begin.get_global_rect()), "Begin is a reachable touch target at %s" % view)
	for i in 4:
		var chip := _node(ui, "RegionChip_%d" % i) as Control
		_check(chip != null and (not chip.visible or chip.get_combined_minimum_size().x <= _scroll(ui).size.x + 1), "region chip %d fits at %s" % [i, view])
	await _tap_node(ui, "RegionBegin")
	for r in ["food", "wood", "stone", "coin", "planks"]:
		var counter := _node(ui, "HeaderCounter_" + r) as Control
		_check(counter != null and counter.is_visible_in_tree() and safe.encloses(counter.get_global_rect()), "resource %s in the top bar at %s" % [r, view])
	for nav in ["NavPeople", "NavProjects", "NavEconomy", "NavGovernance", "NavChronicle", "NavDebug", "NavOverview"]:
		await _tap_node(ui, nav)
		for fixed in ["TopBar", "Scroll", "NavRail", "Scenarios", "SealBar"]:
			if _visible(ui, fixed):
				_check(safe.encloses(_node(ui, fixed).get_global_rect()), "%s %s safe at %s" % [nav, fixed, view])
		_check(_node(ui, "Pages").get_combined_minimum_size().x <= _scroll(ui).size.x + 1, "no horizontal clipping %s at %s" % [nav, view])
	for name in ["RegionCard", "EcoMarketCard", "ResearchCard", "TreasuryCard", "P16ReplayCard"]:
		var node := _node(ui, name) as Control
		_check(node != null and node.get_combined_minimum_size().x <= _scroll(ui).size.x + 1, "%s fits at %s" % [name, view])
	var details := _node(ui, "Details_region") as Control
	_check(details != null and details.get_global_rect().size.y >= 44.0 * scale - 1.0, "the region Details button is a touch target at %s" % view)
	for nav in LEDGER_TABS + ["Scenarios"]:
		var rect := (_node(ui, nav) as Control).get_global_rect()
		_check(rect.size.y >= 58.0 * scale - 1.0 and safe.encloses(rect), "%s keeps the 58 px touch target at %s" % [nav, view])
	await _unmount(ui)
