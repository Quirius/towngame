extends "res://tests/test_p12_ui_flow.gd"
## Mount the configured P13 player scene with only the save location,
## storage, route handler and viewport injected; the same paired touch and
## emulated mouse stream as the P4-P12 suites. Checks the P13 menus (Normal,
## Legacy, one consolidated Challenges list with the Trade challenge first,
## an Archive with P12 Normal first), the routes to P12 Normal and the P12
## Sick harvest (their own scene) and back, P13 Normal's Regional Market card
## (chips, compact rows, an order edited through the row editor, the exact
## forecast fill), the Market in the catalogue, the Seal with the order and
## the trade line of the Chronicle, the Trade challenge played through the
## market rows to completion, and layout at 1280x590, 1600x900, POCO
## 2772x1280 with safe insets. Every displayed number is the controller's.
const P13 := preload("res://app/p13_month_controller.gd")
const P13Text := preload("res://ui/p13_feedback.gd")
const P13SlotScript := preload("res://domain/p13_state.gd")
const P13_SCENE := "res://ui/p13_main.tscn"
const P13_CHALLENGE_IDS := ["trade", "harvest", "legacy", "scoring", "governance", "compound", "crisis", "winter", "heating", "construction"]
const P13_ARCHIVED := ["p12", "p11", "p10", "p9", "p8", "p7", "p6", "p5"]


func _run() -> void:
	_suite = "test_p13_ui_flow"
	_check_eq(ProjectSettings.get_setting("application/run/main_scene"), "res://ui/p20_main.tscn", "player entry is P20; P13 retained")
	_check(ResourceLoader.exists(P13_SCENE), "the P13 scene is retained")
	for scene in [P12_SCENE, P11_SCENE, P10_SCENE, P9_SCENE, P8_SCENE, P7_SCENE, P6_SCENE, P5_SCENE]:
		_check(ResourceLoader.exists(scene), "earlier scene retained: " + scene)
	await _menus_p13()
	await _routes_p13()
	await _normal_p13()
	await _trade_p13()
	await _layout_p13(BASE, 1.0, Vector4.ZERO)
	await _layout_p13(DESKTOP_16_9, 1.0, Vector4.ZERO)
	await _layout_p13(POCO, POCO_SCALE, Vector4(48, 20, 60, 24))
	_finish()


func _mounted_scene() -> String:
	return P13_SCENE


func _p13(ui) -> P13:
	return ui.get_controller() as P13


func _p13_files(dir: String) -> int:
	var count := 0
	for sub in ["normal", "trade", "profile", "records"]:
		if DirAccess.dir_exists_absolute(dir + "/" + sub):
			count += DirAccess.get_files_at(dir + "/" + sub).size()
	return count


func _menus_p13() -> void:
	var dir := _fresh_dir("p13_menus")
	var ui = await _launch_p11(dir)
	_check_eq(ui.current_view(), "home", "the top menu")
	_check_eq([_text(ui, "Home_normal"), _text(ui, "Home_legacy"), _text(ui, "Home_challenges"), _text(ui, "Home_archive")],
		["Normal", "Legacy", "Challenges", "Archive"], "four clear choices")
	_check_has(_text(ui, "HomeLegacy"), "Legacy: 0 LP", "a fresh P13 profile has 0 LP")
	await _tap_menu(ui, "Home_challenges")
	var titles := []
	for id in P13_CHALLENGE_IDS:
		_check(_node(ui, "Challenge_" + id) != null, "challenge listed: " + id)
		titles.append(_text(ui, "Challenge_" + id))
	_check_eq(titles, ["Trade", "Sick harvest", "Legacy challenge", "Score challenge", "Governance challenge", "Compound crisis", "Political crisis",
		"Hard winter", "Heating shortage", "Construction"], "one consolidated list, the P13 Trade challenge first")
	await _tap_menu(ui, "MenuBack")
	await _tap_menu(ui, "Home_archive")
	var archived := []
	for id in P13_ARCHIVED:
		_check(_node(ui, "Archive_" + id) != null, "archived Normal listed: " + id)
		archived.append(_text(ui, "Archive_" + id))
	_check_eq(archived[0], "Balanced Normal", "P12 Normal is the first archived settlement")
	await _tap_menu(ui, "MenuBack")
	await _tap_menu(ui, "Home_legacy")
	_check_eq([_text(ui, "LegacyBalance"), _text(ui, "LegacyPlay")], ["0 LP", "Start first settlement"], "the P13 profile starts fresh")
	_check_eq(_p13_files(dir), 0, "menus and the Legacy screen create no run and write nothing")
	await _unmount(ui)


## Mounts scene with a route entry whose Back returns to P13.
func _mount_routed_p13(scene_path: String, key: String, view: String, dir: String):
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
	LegacyRoute.offer(self, scene_path, key, P13_SCENE, view)
	viewport.add_child(ui)
	await _frames(4)
	return ui


func _routes_p13() -> void:
	var dir := _fresh_dir("p13_routes")
	var ui = await _launch_p11(dir)
	var cases := [["Home_archive", "Archive_p12", P12_SCENE, "normal", "archive"], ["Home_challenges", "Challenge_harvest", P12_SCENE, "harvest", "challenges"],
		["Home_archive", "Archive_p11", P11_SCENE, "normal", "archive"], ["Home_challenges", "Challenge_legacy", P11_SCENE, "challenge", "challenges"]]
	for entry in cases:
		await _tap_menu(ui, entry[0])
		var before := _routes.size()
		await _tap_menu(ui, entry[1])
		_check_eq(_routes.size(), before + 1, entry[1] + " leaves for its own scene")
		if _routes.size() == before + 1:
			var route: Array = _routes.back()
			_check_eq([route[0], route[1].key, route[1].back, route[1].view], [entry[2], entry[3], P13_SCENE, entry[4]], entry[1] + " route")
		ui.go_back()
		await _frames(2)
	await _unmount(ui)
	# P12 Normal opens directly in its own scene, saves and rules; Back returns to P13.
	var save := _fresh_dir("p13_route_p12")
	var old = await _mount_routed_p13(P12_SCENE, "normal", "archive", save)
	var controller = old.get_controller()
	_check(controller != null and controller is P12 and not controller is P13, "P12 Normal opens directly under the P12 rules, without the Market")
	if controller != null:
		_check_eq(controller.get_directory(), save + "/normal", "its own unchanged save")
		_check(_node(old, "EcoMarketCard") == null, "the P12 scene has no Regional Market")
		_check(await _seal_via_ui(old), "the P12 settlement can be played")
		var before := _routes.size()
		await _tap_node(old, "Scenarios")
		_check_eq(_routes.size(), before + 1, "Back from P12 Normal returns to the P13 menu")
		if _routes.size() == before + 1:
			_check_eq([_routes.back()[0], _routes.back()[1].view], [P13_SCENE, "archive"], "to the Archive")
	await _unmount(old)


func _normal_p13() -> void:
	var dir := _fresh_dir("p13_normal")
	var ui = await _launch_p11(dir)
	await _tap_menu(ui, "Home_normal")
	var controller := _p13(ui)
	_check(controller != null and controller.get_p13_key() == "normal" and not controller.is_practice(), "P13 Normal opens")
	if controller == null:
		await _unmount(ui)
		return
	_check_eq(controller.get_directory(), dir + "/normal", "its own slot")
	_check_has(_text(ui, "ScenarioTitle"), "Normal · run 1", "the run is named")
	await _tap_node(ui, "NavEconomy")
	_check(_visible(ui, "EcoMarketCard"), "Economy shows the Regional Market")
	var view := controller.get_market_view()
	_check_eq(_text(ui, "MarketCapacityChipText"), P13Text.capacity_chip(view), "the capacity chip is the exact forecast")
	_check_eq(_text(ui, "MarketOrder_food"), "Food: Off", "orders start off")
	_check(not _visible(ui, "MarketSide_food_import"), "the row editor stays under Details")
	_check(not _visible(ui, "MarketLine"), "the long market sentence stays under Details")
	await _tap_node(ui, "Details_market_food")
	_check(_visible(ui, "MarketSide_food_import"), "Details opens the Food row editor")
	await _tap_node(ui, "MarketSide_food_import")
	await _tap_node(ui, "MarketMore_food_reserve")
	await _tap_node(ui, "MarketPrio_food_high")
	var orders := controller.get_orders()
	_check_eq([orders["food"]["side"], orders["food"]["reserve"], orders["food"]["priority"]], ["import", 25, "high"], "the order is edited through the row")
	_check(controller.get_pending_commission().is_empty(), "order edits use no action point")
	view = controller.get_market_view()
	_check_has(_text(ui, "MarketOrder_food"), "Import · keep 25 · up to 12 · High", "the compact order line")
	_check_eq(_text(ui, "MarketFill_food"), P13Text.fill_text(view["entries"]["food"]), "the exact forecast fill")
	_check_eq(_text(ui, "MarketDetail_food"), P13Text.detail_text(view["entries"]["food"], view["quotes"]["food"]), "the exact row sentence")
	await _tap_node(ui, "Details_market")
	_check_eq(_text(ui, "MarketLine"), P13Text.market_line(view), "the capacity and Coin sentence")
	await _tap_node(ui, "Details_market")
	await _tap_node(ui, "NavProjects")
	_check(_visible(ui, "Option_market"), "the catalogue lists the Market")
	_check_has(_text(ui, "OptionBonus_market"), "+8 trade capacity", "the Market's trade capacity is shown")
	var token := controller.get_seal_token()
	_check(await _seal_via_ui(ui), "seal March 1250 with the order")
	_check_eq(controller.get_seal_token(), token + 1, "sealed once")
	_check_eq(controller.get_committed_orders()["food"]["side"], "import", "the order stands for April")
	_check_eq(controller.get_orders()["food"]["reserve"], 25, "the next plan opens with the standing order")
	await _tap_node(ui, "NavChronicle")
	var rule := _node(ui, "ChronicleRule") as Label
	_check(rule != null and rule.text == P12Text.rule_line() + " " + P13Text.rule_line(), "the Chronicle explains the Market")
	await _unmount(ui)


func _trade_p13() -> void:
	var dir := _fresh_dir("p13_trade")
	var ui = await _launch_p11(dir)
	await _tap_menu(ui, "Home_challenges")
	await _tap_menu(ui, "Challenge_trade")
	var controller := _p13(ui)
	_check(controller != null and controller.is_practice() and controller.get_p13_key() == "trade", "the Trade challenge opens in this scene")
	if controller == null:
		await _unmount(ui)
		return
	_check_has(_text(ui, "ScenarioTitle"), "Trade · run 1  ·  PRACTICE", "practice is explicit")
	_check(not _visible(ui, "LegacyCard"), "no Legacy card in practice")
	# The documented route: Food Import keep 0, Wood Export keep 100, limits 12.
	await _tap_node(ui, "NavEconomy")
	await _tap_node(ui, "Details_market_food")
	await _tap_node(ui, "MarketSide_food_import")
	for i in 4:
		await _tap_node(ui, "MarketLess_food_reserve")
	await _tap_node(ui, "Details_market_food")
	await _tap_node(ui, "Details_market_wood")
	await _tap_node(ui, "MarketSide_wood_export")
	for i in 16:
		await _tap_node(ui, "MarketMore_wood_reserve")
	var orders := controller.get_orders()
	_check_eq([orders["food"]["side"], orders["food"]["reserve"], orders["wood"]["side"], orders["wood"]["reserve"]], ["import", 0, "export", 100],
		"the route's orders are set through the rows")
	var view := controller.get_market_view()
	_check_eq([view["entries"]["food"]["filled"], view["entries"]["wood"]["filled"]], [0, 12], "July: no Food needed yet, 12 Wood sold")
	_check(await _seal_via_ui(ui), "July sealed")
	view = controller.get_market_view()
	_check_eq([view["entries"]["food"]["filled"], view["entries"]["wood"]["filled"]], [2, 10], "August: 2 Food bought, 10 Wood sold")
	_check(await _seal_via_ui(ui), "August sealed")
	_check(controller.is_terminal() and _visible(ui, "RunEndCard"), "the challenge has ended")
	_check_eq(controller.get_run()["status"], "complete", "complete with 22 Wood sold")
	_check_has(_text(ui, "RunEndTitle"), "Trade · Challenge complete", "the result")
	_check_eq(_text(ui, "RunRecord"), "Practice only: no record and no Legacy Points.", "no LP")
	_check_eq([DirAccess.dir_exists_absolute(dir + "/records"), DirAccess.dir_exists_absolute(dir + "/profile")], [false, false], "practice writes no record or profile")
	await _unmount(ui)


func _layout_p13(view: Vector2, scale: float, insets: Vector4) -> void:
	var dir := _fresh_dir("p13_layout")
	var ui = await _launch_p11(dir, view, scale, insets)
	var safe := Rect2(insets.x * scale, insets.y * scale, view.x - (insets.x + insets.z) * scale, view.y - (insets.y + insets.w) * scale).grow(1)
	for control in ["Home_normal", "Home_legacy", "Home_challenges", "Home_archive"]:
		_check(safe.encloses(_node(ui, control).get_global_rect()), "top menu fits %s at %s" % [control, view])
	await _tap_menu(ui, "Home_challenges")
	var menu := _node(ui, "MenuScroll") as ScrollContainer
	for id in P13_CHALLENGE_IDS:
		var button := _node(ui, "Challenge_" + id) as Control
		menu.ensure_control_visible(button)
		await _frames(2)
		_check(safe.encloses(button.get_global_rect()) and button.get_global_rect().size.y >= 44.0 * scale - 1.0, "challenge %s reachable at %s" % [id, view])
	await _tap_menu(ui, "Challenge_trade")
	for nav in ["NavPeople", "NavProjects", "NavEconomy", "NavGovernance", "NavChronicle", "NavDebug", "NavOverview"]:
		await _tap_node(ui, nav)
		for fixed in ["TopBar", "Scroll", "NavRail", "Scenarios", "SealBar"]:
			if _visible(ui, fixed):
				_check(safe.encloses(_node(ui, fixed).get_global_rect()), "%s %s safe at %s" % [nav, fixed, view])
		_check(_node(ui, "Pages").get_combined_minimum_size().x <= _scroll(ui).size.x + 1, "no horizontal clipping %s at %s" % [nav, view])
	for card in ["StoreCard", "EcoStoreCard", "EcoMarketCard"]:
		var node := _node(ui, card) as Control
		_check(node != null and node.get_combined_minimum_size().x <= _scroll(ui).size.x + 1, "%s fits at %s" % [card, view])
	await _tap_node(ui, "NavEconomy")
	await _tap_node(ui, "Details_market_wood")
	for target in ["MarketSide_wood_export", "MarketMore_wood_reserve", "MarketLess_wood_limit", "MarketPrio_wood_low"]:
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
