extends "res://tests/test_p14_ui_flow.gd"
## Mount the configured P15 player scene with only the save location,
## storage, route handler and viewport injected; the same paired touch and
## emulated mouse stream as the P4-P14 suites. Checks the P15 menus (Normal,
## Legacy, one consolidated Challenges list with the Research challenge first
## and the P14 Production challenge second, an Archive with P14 Normal first),
## the routes to P14 Normal and the P14 Production challenge (their own scene)
## and Back to P15, P15 Normal's Research card, Scholar's Hall and treasury,
## the Research challenge played through the pages to completion (the
## discovery commissioned, paused and resumed on Projects, the signed negative
## Coin in the top bar, the treasury card and the report, the scholars
## reduced on People, the Granary upgrade planned on Projects), and layout at
## 1280x590, 1600x900, POCO 2772x1280 with safe insets. Every displayed number
## is the controller's.
const P15 := preload("res://app/p15_month_controller.gd")
const P15Text := preload("res://ui/p15_feedback.gd")
const P15_SCENE := "res://ui/p15_main.tscn"
const P15_CHALLENGE_IDS := ["research", "production", "trade", "harvest", "legacy", "scoring", "governance", "compound", "crisis", "winter", "heating",
	"construction"]
const P15_ARCHIVED := ["p14", "p13", "p12", "p11", "p10", "p9", "p8", "p7", "p6", "p5"]


func _run() -> void:
	_suite = "test_p15_ui_flow"
	_check_eq(ProjectSettings.get_setting("application/run/main_scene"), "res://ui/p20_main.tscn", "player entry is P20; P15 retained")
	for scene in [P14_SCENE, P13_SCENE, P12_SCENE, P11_SCENE, P10_SCENE, P9_SCENE, P8_SCENE, P7_SCENE, P6_SCENE, P5_SCENE]:
		_check(ResourceLoader.exists(scene), "earlier scene retained: " + scene)
	await _menus_p15()
	await _routes_p15()
	await _normal_p15()
	await _research_p15()
	await _layout_p15(BASE, 1.0, Vector4.ZERO)
	await _layout_p15(DESKTOP_16_9, 1.0, Vector4.ZERO)
	await _layout_p15(POCO, POCO_SCALE, Vector4(48, 20, 60, 24))
	_finish()


func _mounted_scene() -> String:
	return P15_SCENE


func _p15(ui) -> P15:
	return ui.get_controller() as P15


func _p15_files(dir: String) -> int:
	var count := 0
	for sub in ["normal", "research", "profile", "records"]:
		if DirAccess.dir_exists_absolute(dir + "/" + sub):
			count += DirAccess.get_files_at(dir + "/" + sub).size()
	return count


func _menus_p15() -> void:
	var dir := _fresh_dir("p15_menus")
	var ui = await _launch_p11(dir)
	_check_eq(ui.current_view(), "home", "the top menu")
	_check_eq([_text(ui, "Home_normal"), _text(ui, "Home_legacy"), _text(ui, "Home_challenges"), _text(ui, "Home_archive")],
		["Normal", "Legacy", "Challenges", "Archive"], "four clear choices")
	_check_has(_text(ui, "HomeLegacy"), "Legacy: 0 LP", "a fresh P15 profile has 0 LP")
	await _tap_menu(ui, "Home_challenges")
	var titles := []
	for id in P15_CHALLENGE_IDS:
		_check(_node(ui, "Challenge_" + id) != null, "challenge listed: " + id)
		titles.append(_text(ui, "Challenge_" + id))
	_check_eq(titles, ["Research", "Production", "Trade", "Sick harvest", "Legacy challenge", "Score challenge", "Governance challenge",
		"Compound crisis", "Political crisis", "Hard winter", "Heating shortage", "Construction"], "one consolidated list, Research first, the P14 Production second")
	await _tap_menu(ui, "MenuBack")
	await _tap_menu(ui, "Home_archive")
	var archived := []
	for id in P15_ARCHIVED:
		_check(_node(ui, "Archive_" + id) != null, "archived Normal listed: " + id)
		archived.append(_text(ui, "Archive_" + id))
	_check_eq(archived[0], "Production Normal", "P14 Normal is the first archived settlement")
	_check_eq(archived[1], "Market Normal", "then P13 Normal")
	await _tap_menu(ui, "MenuBack")
	await _tap_menu(ui, "Home_legacy")
	_check_eq([_text(ui, "LegacyBalance"), _text(ui, "LegacyPlay")], ["0 LP", "Start first settlement"], "the P15 profile starts fresh")
	_check_eq(_p15_files(dir), 0, "menus and the Legacy screen create no run and write nothing")
	await _unmount(ui)


func _mount_routed_p15(scene_path: String, key: String, view: String, dir: String):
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
	LegacyRoute.offer(self, scene_path, key, P15_SCENE, view)
	viewport.add_child(ui)
	await _frames(4)
	return ui


func _routes_p15() -> void:
	var dir := _fresh_dir("p15_routes")
	var ui = await _launch_p11(dir)
	var cases := [["Home_archive", "Archive_p14", P14_SCENE, "normal", "archive"], ["Home_challenges", "Challenge_production", P14_SCENE, "production", "challenges"],
		["Home_archive", "Archive_p13", P13_SCENE, "normal", "archive"], ["Home_challenges", "Challenge_trade", P13_SCENE, "trade", "challenges"]]
	for entry in cases:
		await _tap_menu(ui, entry[0])
		var before := _routes.size()
		await _tap_menu(ui, entry[1])
		_check_eq(_routes.size(), before + 1, entry[1] + " leaves for its own scene")
		if _routes.size() == before + 1:
			var route: Array = _routes.back()
			_check_eq([route[0], route[1].key, route[1].back, route[1].view], [entry[2], entry[3], P15_SCENE, entry[4]], entry[1] + " route")
		ui.go_back()
		await _frames(2)
	_check_eq(_p15_files(dir), 0, "leaving for an earlier scene writes nothing here")
	await _unmount(ui)
	# P14 Normal and the P14 Production challenge open directly in the P14 scene, saves and rules; Back returns to P15.
	for entry in [["normal", "archive", "p15_route_p14"], ["production", "challenges", "p15_route_production"]]:
		var save := _fresh_dir(entry[2])
		var old = await _mount_routed_p15(P14_SCENE, entry[0], entry[1], save)
		var controller = old.get_controller()
		_check(controller != null and controller is P14 and not controller is P15, "P14 %s opens directly under the P14 rules, without research" % entry[0])
		if controller != null:
			_check_eq(controller.get_directory(), save + "/" + entry[0], "its own unchanged save")
			_check(_node(old, "ResearchCard") == null and _node(old, "TreasuryCard") == null and _node(old, "ScholarCard") == null,
				"the P14 scene has no research or treasury card")
			_check(await _seal_via_ui(old), "the P14 settlement can be played")
			var before := _routes.size()
			await _tap_node(old, "Scenarios")
			_check_eq(_routes.size(), before + 1, "Back from P14 %s returns to the P15 menu" % entry[0])
			if _routes.size() == before + 1:
				_check_eq([_routes.back()[0], _routes.back()[1].view], [P15_SCENE, entry[1]], "to the " + entry[1])
		await _unmount(old)


func _normal_p15() -> void:
	var dir := _fresh_dir("p15_normal")
	var ui = await _launch_p11(dir)
	await _tap_menu(ui, "Home_normal")
	var controller := _p15(ui)
	_check(controller != null and controller.get_p15_key() == "normal" and not controller.is_practice(), "P15 Normal opens")
	if controller == null:
		await _unmount(ui)
		return
	_check_eq(controller.get_directory(), dir + "/normal", "its own slot")
	for r in ["food", "wood", "stone", "coin", "planks"]:
		_check(_visible(ui, "HeaderCounter_" + r), r + " stays in the five-counter top bar")
	var coin := _node(ui, "HeaderRes_coin") as Label
	_check(coin != null and not coin.has_theme_color_override("font_color"), "a positive treasury is not red")
	await _tap_node(ui, "NavPeople")
	_check(not _visible(ui, "ScholarCard"), "no Scholars card without a Hall")
	await _tap_node(ui, "NavEconomy")
	_check(_visible(ui, "TreasuryCard"), "Economy shows the treasury")
	_check_eq(_text(ui, "TreasuryLine"), P15Text.treasury_line(controller.get_treasury_view()), "the exact treasury line")
	await _tap_node(ui, "NavProjects")
	_check(_visible(ui, "ResearchCard"), "Projects shows the Research card")
	_check_eq(_text(ui, "ResearchLine"), "No Scholar's Hall yet: build one below to train scholars.", "why nothing is studied")
	for id in ["irrigation", "granaries", "infirmary"]:
		_check(_disabled(ui, "DiscoveryAction_" + id), id + " cannot be commissioned without a Hall")
		_check(_visible(ui, "DiscoveryReason_" + id), id + " says why")
	for kind in ["scholars_hall", "irrigation_works", "granary_upgrade", "infirmary"]:
		_check(_visible(ui, "Option_" + kind), "the catalogue lists " + kind)
	_check_has(_text(ui, "OptionReason_granary_upgrade"), "Improved granaries", "the upgrade names its discovery")
	await _tap_node(ui, "Plan_scholars_hall")
	_check_eq(controller.get_pending_commission().get("kind", ""), "scholars_hall", "the Hall is planned from the catalogue")
	_check_eq(_text(ui, "Plan_scholars_hall"), "Planned", "the catalogue shows it planned")
	_check(not controller.commission_research("granaries"), "no discovery in the month of a construction (one action point)")
	_check(await _seal_via_ui(ui), "seal March 1250")
	_check_eq(controller.get_projects().size(), 1, "the Scholar's Hall is under way")
	_check_eq(controller.get_baseline().buildings["scholars_hall"], 0, "not finished yet: no scholar places")
	await _tap_node(ui, "NavChronicle")
	var rule := _node(ui, "ChronicleRule") as Label
	_check(rule != null and rule.text.ends_with(P15Text.rule_line()), "the Chronicle explains research and the treasury")
	await _unmount(ui)


func _research_p15() -> void:
	var dir := _fresh_dir("p15_research")
	var ui = await _launch_p11(dir)
	await _tap_menu(ui, "Home_challenges")
	await _tap_menu(ui, "Challenge_research")
	var controller := _p15(ui)
	_check(controller != null and controller.is_practice() and controller.get_p15_key() == "research", "the Research challenge opens in this scene")
	if controller == null:
		await _unmount(ui)
		return
	_check_has(_text(ui, "ScenarioTitle"), "Research · run 1  ·  PRACTICE", "practice is explicit")
	_check_eq(_text(ui, "HeaderRes_coin"), "10", "10 Coin at the start")
	await _tap_node(ui, "NavPeople")
	_check(_visible(ui, "ScholarCard"), "People shows the Scholars")
	_check_eq(_text(ui, "ScholarWorkers"), P15Text.scholars_row(controller.get_research_view()), "the exact Scholars row")
	_check(_disabled(ui, "ScholarMore"), "all six places are filled")
	# June: commission Improved granaries on Projects.
	await _tap_node(ui, "NavProjects")
	_check_eq(_text(ui, "DiscoveryAction_granaries"), "Commission", "Improved granaries can be commissioned")
	_check(_disabled(ui, "DiscoveryAction_infirmary"), "the Infirmary needs 12 Coin up front")
	await _tap_node(ui, "DiscoveryAction_granaries")
	var view := controller.get_research_view()
	_check_eq([view["commission"], view["focus"]], ["granaries", "granaries"], "the discovery is commissioned and the focus")
	_check_eq([view["work"]["points"], view["work"]["cost"]], [6, 12], "the forecast: 6 research for 12 Coin")
	_check(not controller.commission_project("granary", 0, "normal"), "the action point is shared with Projects")
	_check_eq(controller.get_research_view()["commission"], "granaries", "the discovery stays planned")
	await _tap_node(ui, "NavEconomy")
	var treasury := controller.get_treasury_view()
	_check_eq([treasury["treasury"]["closing"], treasury["treasury"]["pressure"]], [-2, 5], "the forecast closes at -2 with +5 pressure")
	_check_eq(_text(ui, "TreasuryLine"), P15Text.treasury_line(treasury), "the exact forecast treasury line")
	_check(await _seal_via_ui(ui), "June sealed")
	_check_eq(controller.get_baseline().stocks["coin"], -2, "June closes at -2 Coin")
	_check_has(_text(ui, "HeaderRes_coin"), "-2", "the top bar keeps the sign")
	var coin := _node(ui, "HeaderRes_coin") as Label
	_check(coin != null and coin.has_theme_color_override("font_color"), "a negative treasury is red")
	_check(not _disabled(ui, "LastMonth"), "the report of June is available")
	await _tap_node(ui, "LastMonth")
	_check_has(_text(ui, "ReportTreasury_text"), "Treasury: Coin 10 → -2. In debt 1 month: +5 unrest pressure.", "the report shows the debt")
	_check_has(_text(ui, "ReportResearch_text"), "Improved granaries commissioned (8 Coin up front); 6 research on Improved granaries (12 Coin), 6 of 10",
		"the report shows the research")
	await _tap_node(ui, "ReportClose")
	# July: pause and resume through the row, then seal unchanged.
	await _tap_node(ui, "NavProjects")
	_check_eq(_text(ui, "DiscoveryAction_granaries"), "Pause", "the funded focus can be paused")
	await _tap_node(ui, "DiscoveryAction_granaries")
	_check_eq(controller.get_research_view()["focus"], "none", "paused")
	_check_eq(_text(ui, "DiscoveryAction_granaries"), "Resume", "and resumed")
	await _tap_node(ui, "DiscoveryAction_granaries")
	view = controller.get_research_view()
	_check_eq([view["focus"], view["commission"], view["work"]["points"], view["work"]["cost"]], ["granaries", "none", 4, 8],
		"resuming is free: 4 research for 8 Coin")
	_check(controller.get_pending_commission().is_empty(), "resuming plans no construction")
	_check(await _seal_via_ui(ui), "July sealed")
	_check_eq(controller.get_baseline().stocks["coin"], -2, "July closes at -2 Coin")
	# August: unlocked but blocked by the debt.
	await _tap_node(ui, "NavProjects")
	_check(not _visible(ui, "DiscoveryAction_granaries"), "Improved granaries is discovered")
	_check_has(_text(ui, "OptionReason_granary_upgrade"), "in debt", "the upgrade is blocked by the debt")
	_check(_disabled(ui, "Plan_granary_upgrade"), "and cannot be planned")
	_check(await _seal_via_ui(ui), "August sealed")
	_check_eq(controller.get_baseline().stocks["coin"], 6, "August closes at 6 Coin, out of debt")
	var plain := _node(ui, "HeaderRes_coin") as Label
	_check(plain != null and not plain.has_theme_color_override("font_color"), "the treasury is no longer red")
	# September: 2 scholars, the Granary upgrade with 4 builders.
	await _tap_node(ui, "NavPeople")
	for i in 4:
		await _tap_node(ui, "ScholarLess")
	_check_eq(controller.get_research_view()["planned"], 2, "scholars 6 -> 2 on People")
	await _tap_node(ui, "NavProjects")
	await _tap_node(ui, "Plan_granary_upgrade")
	_check_eq(controller.get_pending_commission().get("kind", ""), "granary_upgrade", "the upgrade is planned from the catalogue")
	for i in 4:
		await _tap_node(ui, "Plus_new")
	_check_eq(controller.get_pending_commission().get("workers", -1), 4, "four builders on the upgrade")
	_check(await _seal_via_ui(ui), "September sealed")
	_check(controller.is_terminal() and _visible(ui, "RunEndCard"), "the challenge has ended")
	_check_eq(controller.get_run()["status"], "complete", "complete: discovered, upgraded, Coin 8")
	_check_eq(controller.get_baseline().stocks["coin"], 8, "September closes at 8 Coin")
	_check_has(_text(ui, "RunEndTitle"), "Research · Challenge complete", "the result")
	_check_eq(_text(ui, "RunRecord"), "Practice only: no record and no Legacy Points.", "no LP")
	_check_eq([DirAccess.dir_exists_absolute(dir + "/records"), DirAccess.dir_exists_absolute(dir + "/profile")], [false, false], "practice writes no record or profile")
	var rows: Array = controller.get_chronicle()
	var closings := []
	for row in rows:
		closings.append(int(row["treasury"]["closing"]))
	_check_eq(closings, [-2, -2, 6, 8], "the Chronicle keeps every signed closing")
	await _unmount(ui)


func _layout_p15(view: Vector2, scale: float, insets: Vector4) -> void:
	var dir := _fresh_dir("p15_layout")
	var ui = await _launch_p11(dir, view, scale, insets)
	var safe := Rect2(insets.x * scale, insets.y * scale, view.x - (insets.x + insets.z) * scale, view.y - (insets.y + insets.w) * scale).grow(1)
	for control in ["Home_normal", "Home_legacy", "Home_challenges", "Home_archive"]:
		_check(safe.encloses(_node(ui, control).get_global_rect()), "top menu fits %s at %s" % [control, view])
	await _tap_menu(ui, "Home_challenges")
	var menu := _node(ui, "MenuScroll") as ScrollContainer
	for id in P15_CHALLENGE_IDS:
		var button := _node(ui, "Challenge_" + id) as Control
		menu.ensure_control_visible(button)
		await _frames(2)
		_check(safe.encloses(button.get_global_rect()) and button.get_global_rect().size.y >= 44.0 * scale - 1.0, "challenge %s reachable at %s" % [id, view])
	await _tap_menu(ui, "Challenge_research")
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
	for card in ["ScholarCard", "ResearchCard", "TreasuryCard", "StoreCard", "EcoMarketCard"]:
		var node := _node(ui, card) as Control
		_check(node != null and node.get_combined_minimum_size().x <= _scroll(ui).size.x + 1, "%s fits at %s" % [card, view])
	await _tap_node(ui, "NavProjects")
	for target in ["DiscoveryAction_irrigation", "DiscoveryAction_granaries", "DiscoveryAction_infirmary", "Plan_granary_upgrade"]:
		var control := _node(ui, target) as Control
		if control != null:
			_scroll(ui).ensure_control_visible(control)
			await _frames(2)
		_check(control != null and control.get_global_rect().size.y >= 44.0 * scale - 1.0 and safe.encloses(control.get_global_rect()),
			"%s is a reachable touch target at %s" % [target, view])
	await _tap_node(ui, "NavPeople")
	for target in ["ScholarLess", "ScholarMore"]:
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
