extends "res://tests/test_p13_ui_flow.gd"
## Mount the configured P14 player scene with only the save location,
## storage, route handler and viewport injected; the same paired touch and
## emulated mouse stream as the P4-P13 suites. Checks the P14 menus (Normal,
## Legacy, one consolidated Challenges list with the Production challenge
## first and the P13 Trade challenge second, an Archive with P13 Normal
## first), the routes to P13 Normal and the P13 Trade challenge (their own
## scene) and back, P14 Normal's fifth resource counter, Planks market row,
## Sawmill and Planks card and the two new catalogue kinds, the Production
## challenge played through the pages to completion (the upgrade planned on
## Projects, the Plank export set in the Planks row), and layout at 1280x590,
## 1600x900, POCO 2772x1280 with safe insets (five resources in the top bar).
## Every displayed number is the controller's.
const P14 := preload("res://app/p14_month_controller.gd")
const P14Text := preload("res://ui/p14_feedback.gd")
const P14SlotScript := preload("res://domain/p14_state.gd")
const P14_SCENE := "res://ui/p14_main.tscn"
const P14_CHALLENGE_IDS := ["production", "trade", "harvest", "legacy", "scoring", "governance", "compound", "crisis", "winter", "heating", "construction"]
const P14_ARCHIVED := ["p13", "p12", "p11", "p10", "p9", "p8", "p7", "p6", "p5"]


func _run() -> void:
	_suite = "test_p14_ui_flow"
	_check_eq(ProjectSettings.get_setting("application/run/main_scene"), "res://ui/p18_main.tscn", "player entry is P18; P14 retained")
	for scene in [P13_SCENE, P12_SCENE, P11_SCENE, P10_SCENE, P9_SCENE, P8_SCENE, P7_SCENE, P6_SCENE, P5_SCENE]:
		_check(ResourceLoader.exists(scene), "earlier scene retained: " + scene)
	await _menus_p14()
	await _routes_p14()
	await _normal_p14()
	await _production_p14()
	await _layout_p14(BASE, 1.0, Vector4.ZERO)
	await _layout_p14(DESKTOP_16_9, 1.0, Vector4.ZERO)
	await _layout_p14(POCO, POCO_SCALE, Vector4(48, 20, 60, 24))
	_finish()


func _mounted_scene() -> String:
	return P14_SCENE


func _p14(ui) -> P14:
	return ui.get_controller() as P14


func _p14_files(dir: String) -> int:
	var count := 0
	for sub in ["normal", "production", "profile", "records"]:
		if DirAccess.dir_exists_absolute(dir + "/" + sub):
			count += DirAccess.get_files_at(dir + "/" + sub).size()
	return count


func _menus_p14() -> void:
	var dir := _fresh_dir("p14_menus")
	var ui = await _launch_p11(dir)
	_check_eq(ui.current_view(), "home", "the top menu")
	_check_eq([_text(ui, "Home_normal"), _text(ui, "Home_legacy"), _text(ui, "Home_challenges"), _text(ui, "Home_archive")],
		["Normal", "Legacy", "Challenges", "Archive"], "four clear choices")
	_check_has(_text(ui, "HomeLegacy"), "Legacy: 0 LP", "a fresh P14 profile has 0 LP")
	await _tap_menu(ui, "Home_challenges")
	var titles := []
	for id in P14_CHALLENGE_IDS:
		_check(_node(ui, "Challenge_" + id) != null, "challenge listed: " + id)
		titles.append(_text(ui, "Challenge_" + id))
	_check_eq(titles, ["Production", "Trade", "Sick harvest", "Legacy challenge", "Score challenge", "Governance challenge", "Compound crisis",
		"Political crisis", "Hard winter", "Heating shortage", "Construction"], "one consolidated list, Production first, the P13 Trade second")
	await _tap_menu(ui, "MenuBack")
	await _tap_menu(ui, "Home_archive")
	var archived := []
	for id in P14_ARCHIVED:
		_check(_node(ui, "Archive_" + id) != null, "archived Normal listed: " + id)
		archived.append(_text(ui, "Archive_" + id))
	_check_eq(archived[0], "Market Normal", "P13 Normal is the first archived settlement")
	await _tap_menu(ui, "MenuBack")
	await _tap_menu(ui, "Home_legacy")
	_check_eq([_text(ui, "LegacyBalance"), _text(ui, "LegacyPlay")], ["0 LP", "Start first settlement"], "the P14 profile starts fresh")
	_check_eq(_p14_files(dir), 0, "menus and the Legacy screen create no run and write nothing")
	await _unmount(ui)


func _mount_routed_p14(scene_path: String, key: String, view: String, dir: String):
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
	LegacyRoute.offer(self, scene_path, key, P14_SCENE, view)
	viewport.add_child(ui)
	await _frames(4)
	return ui


func _routes_p14() -> void:
	var dir := _fresh_dir("p14_routes")
	var ui = await _launch_p11(dir)
	var cases := [["Home_archive", "Archive_p13", P13_SCENE, "normal", "archive"], ["Home_challenges", "Challenge_trade", P13_SCENE, "trade", "challenges"],
		["Home_archive", "Archive_p12", P12_SCENE, "normal", "archive"], ["Home_challenges", "Challenge_harvest", P12_SCENE, "harvest", "challenges"]]
	for entry in cases:
		await _tap_menu(ui, entry[0])
		var before := _routes.size()
		await _tap_menu(ui, entry[1])
		_check_eq(_routes.size(), before + 1, entry[1] + " leaves for its own scene")
		if _routes.size() == before + 1:
			var route: Array = _routes.back()
			_check_eq([route[0], route[1].key, route[1].back, route[1].view], [entry[2], entry[3], P14_SCENE, entry[4]], entry[1] + " route")
		ui.go_back()
		await _frames(2)
	await _unmount(ui)
	# P13 Normal opens directly in its own scene, saves and rules; Back returns to P14.
	var save := _fresh_dir("p14_route_p13")
	var old = await _mount_routed_p14(P13_SCENE, "normal", "archive", save)
	var controller = old.get_controller()
	_check(controller != null and controller is P13 and not controller is P14, "P13 Normal opens directly under the P13 rules, without the Sawmill")
	if controller != null:
		_check_eq(controller.get_directory(), save + "/normal", "its own unchanged save")
		_check(_node(old, "EcoWorksCard") == null and _node(old, "HeaderRes_planks") == null, "the P13 scene has no Sawmill or Planks")
		_check(await _seal_via_ui(old), "the P13 settlement can be played")
		var before := _routes.size()
		await _tap_node(old, "Scenarios")
		_check_eq(_routes.size(), before + 1, "Back from P13 Normal returns to the P14 menu")
		if _routes.size() == before + 1:
			_check_eq([_routes.back()[0], _routes.back()[1].view], [P14_SCENE, "archive"], "to the Archive")
	await _unmount(old)


func _normal_p14() -> void:
	var dir := _fresh_dir("p14_normal")
	var ui = await _launch_p11(dir)
	await _tap_menu(ui, "Home_normal")
	var controller := _p14(ui)
	_check(controller != null and controller.get_p14_key() == "normal" and not controller.is_practice(), "P14 Normal opens")
	if controller == null:
		await _unmount(ui)
		return
	_check_eq(controller.get_directory(), dir + "/normal", "its own slot")
	_check(_visible(ui, "HeaderCounter_planks"), "Planks are the fifth resource in the top bar")
	_check_eq(_text(ui, "HeaderRes_planks"), "0", "no Planks at the start")
	await _tap_node(ui, "NavPeople")
	_check(not _visible(ui, "MillCard"), "no Sawmill card without a Sawmill")
	await _tap_node(ui, "NavEconomy")
	_check(_visible(ui, "EcoMarketCard") and _visible(ui, "EcoWorksCard"), "Economy shows the market and the Sawmill and Planks card")
	_check_eq(_text(ui, "MarketOrder_planks"), "Planks: Off", "the Plank order starts off")
	_check_eq(_text(ui, "WorksShort"), "No Sawmill yet: build one on Projects.", "why nothing is milled")
	_check(not _visible(ui, "WorksLine"), "the long sentence stays under Details")
	await _tap_node(ui, "Details_market_planks")
	_check(_visible(ui, "MarketSide_planks_export"), "Details opens the Planks row editor")
	await _tap_node(ui, "MarketSide_planks_export")
	var orders := controller.get_orders()
	_check_eq(orders["planks"]["side"], "export", "the Plank order is edited through the row")
	_check(controller.get_pending_commission().is_empty(), "order edits use no action point")
	var view := controller.get_market_view()
	_check_eq(_text(ui, "MarketFill_planks"), P14Text.fill_text(view["entries"]["planks"]), "the exact Plank forecast fill")
	await _tap_node(ui, "MarketSide_planks_off")
	await _tap_node(ui, "Details_market_planks")
	await _tap_node(ui, "NavProjects")
	_check(_visible(ui, "Option_sawmill") and _visible(ui, "Option_market_upgrade"), "the catalogue lists the Sawmill and the Market upgrade")
	_check_has(_text(ui, "OptionBonus_sawmill"), "+4 Sawmill places", "the Sawmill's places")
	_check_has(_text(ui, "OptionPlanks_market_upgrade"), "8 planks up front", "the upgrade's Plank cost")
	_check_has(_text(ui, "OptionReason_market_upgrade"), "finished Market", "why the upgrade cannot be planned")
	_check_has(_text(ui, "UpgradeLine"), "Markets 0 · upgraded 0 · queued 0 · can upgrade 0", "the upgrade counts")
	_check(await _seal_via_ui(ui), "seal March 1250")
	await _tap_node(ui, "NavChronicle")
	var rule := _node(ui, "ChronicleRule") as Label
	_check(rule != null and rule.text.ends_with(P14Text.rule_line()), "the Chronicle explains production")
	await _unmount(ui)


func _production_p14() -> void:
	var dir := _fresh_dir("p14_production")
	var ui = await _launch_p11(dir)
	await _tap_menu(ui, "Home_challenges")
	await _tap_menu(ui, "Challenge_production")
	var controller := _p14(ui)
	_check(controller != null and controller.is_practice() and controller.get_p14_key() == "production", "the Production challenge opens in this scene")
	if controller == null:
		await _unmount(ui)
		return
	_check_has(_text(ui, "ScenarioTitle"), "Production · run 1  ·  PRACTICE", "practice is explicit")
	_check_eq(_text(ui, "HeaderRes_planks"), "10", "10 Planks at the start")
	await _tap_node(ui, "NavPeople")
	_check(_visible(ui, "MillCard"), "People shows the Sawmill")
	_check_eq(_text(ui, "MillWorkers"), P14Text.mill_row(controller.get_works_view()), "the exact Sawmill row")
	await _tap_node(ui, "NavProjects")
	await _tap_node(ui, "Plan_market_upgrade")
	_check_eq(controller.get_pending_commission().get("kind", ""), "market_upgrade", "the upgrade is planned from the catalogue")
	for i in 3:
		await _tap_node(ui, "Plus_new")
	_check_eq(controller.get_pending_commission().get("workers", -1), 3, "three workers on the new upgrade")
	_check(await _seal_via_ui(ui), "June sealed")
	_check_eq([controller.get_baseline().works["planks"], controller.get_baseline().stocks["wood"]], [8, 44], "June: Planks 8, Wood 44")
	await _tap_node(ui, "NavEconomy")
	await _tap_node(ui, "Details_market_planks")
	await _tap_node(ui, "MarketSide_planks_export")
	await _tap_node(ui, "MarketLess_planks_reserve")
	var orders := controller.get_orders()
	_check_eq([orders["planks"]["side"], orders["planks"]["reserve"]], ["export", 5], "Planks Export keep 5 through the row")
	_check_eq(controller.get_market_view()["entries"]["planks"]["filled"], 8, "July sells 8 Planks")
	_check(await _seal_via_ui(ui), "July sealed")
	_check(await _seal_via_ui(ui), "August sealed")
	_check(controller.is_terminal() and _visible(ui, "RunEndCard"), "the challenge has ended")
	_check_eq(controller.get_run()["status"], "complete", "complete: upgrade finished, 15 Planks sold")
	_check_has(_text(ui, "RunEndTitle"), "Production · Challenge complete", "the result")
	_check_eq(_text(ui, "RunRecord"), "Practice only: no record and no Legacy Points.", "no LP")
	_check_eq([DirAccess.dir_exists_absolute(dir + "/records"), DirAccess.dir_exists_absolute(dir + "/profile")], [false, false], "practice writes no record or profile")
	await _unmount(ui)


func _layout_p14(view: Vector2, scale: float, insets: Vector4) -> void:
	var dir := _fresh_dir("p14_layout")
	var ui = await _launch_p11(dir, view, scale, insets)
	var safe := Rect2(insets.x * scale, insets.y * scale, view.x - (insets.x + insets.z) * scale, view.y - (insets.y + insets.w) * scale).grow(1)
	for control in ["Home_normal", "Home_legacy", "Home_challenges", "Home_archive"]:
		_check(safe.encloses(_node(ui, control).get_global_rect()), "top menu fits %s at %s" % [control, view])
	await _tap_menu(ui, "Home_challenges")
	var menu := _node(ui, "MenuScroll") as ScrollContainer
	for id in P14_CHALLENGE_IDS:
		var button := _node(ui, "Challenge_" + id) as Control
		menu.ensure_control_visible(button)
		await _frames(2)
		_check(safe.encloses(button.get_global_rect()) and button.get_global_rect().size.y >= 44.0 * scale - 1.0, "challenge %s reachable at %s" % [id, view])
	await _tap_menu(ui, "Challenge_production")
	for r in ["food", "wood", "stone", "coin", "planks"]:
		var counter := _node(ui, "HeaderCounter_" + r) as Control
		_check(counter != null and counter.is_visible_in_tree() and safe.encloses(counter.get_global_rect()), "resource %s in the top bar at %s" % [r, view])
	var bar := _node(ui, "TopBar") as Control
	_check(bar != null and bar.get_combined_minimum_size().x <= bar.size.x + 1, "five resources fit the top bar at %s" % view)
	for nav in ["NavPeople", "NavProjects", "NavEconomy", "NavGovernance", "NavChronicle", "NavDebug", "NavOverview"]:
		await _tap_node(ui, nav)
		for fixed in ["TopBar", "Scroll", "NavRail", "Scenarios", "SealBar"]:
			if _visible(ui, fixed):
				_check(safe.encloses(_node(ui, fixed).get_global_rect()), "%s %s safe at %s" % [nav, fixed, view])
		_check(_node(ui, "Pages").get_combined_minimum_size().x <= _scroll(ui).size.x + 1, "no horizontal clipping %s at %s" % [nav, view])
	for card in ["StoreCard", "EcoStoreCard", "EcoMarketCard", "EcoWorksCard", "MillCard"]:
		var node := _node(ui, card) as Control
		_check(node != null and node.get_combined_minimum_size().x <= _scroll(ui).size.x + 1, "%s fits at %s" % [card, view])
	await _tap_node(ui, "NavEconomy")
	await _tap_node(ui, "Details_market_planks")
	for target in ["MarketSide_planks_export", "MarketLess_planks_reserve", "WorksReserveLess", "WorksReserveMore"]:
		var control := _node(ui, target) as Control
		if control != null:
			_scroll(ui).ensure_control_visible(control)
			await _frames(2)
		_check(control != null and control.get_global_rect().size.y >= 44.0 * scale - 1.0 and safe.encloses(control.get_global_rect()),
			"%s is a reachable touch target at %s" % [target, view])
	await _tap_node(ui, "NavPeople")
	for target in ["MillLess", "MillMore"]:
		var control := _node(ui, target) as Control
		if control != null:
			_scroll(ui).ensure_control_visible(control)
			await _frames(2)
		_check(control != null and control.get_global_rect().size.y >= 44.0 * scale - 1.0 and safe.encloses(control.get_global_rect()),
			"%s is a reachable touch target at %s" % [target, view])
	for nav in LEDGER_TABS + ["Scenarios"]:
		var rect := (_node(ui, nav) as Control).get_global_rect()
		_check(rect.size.y >= 58.0 * scale - 1.0 and safe.encloses(rect), "%s keeps the 58 px touch target at %s" % [nav, view])
	await _unmount(ui)
