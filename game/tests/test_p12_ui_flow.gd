extends "res://tests/test_p11_ui_flow.gd"
## Mount the configured P12 player scene with only the save location,
## storage, route handler and viewport injected; the same paired touch and
## emulated mouse stream as the P4-P11 suites. Checks the P12 menus (Normal,
## Legacy, one flat Challenges list with the Sick harvest first, an Archive
## with P11 Legacy Normal first), the routes to the earlier scenes and back,
## P12 Normal (stores, taxes, score, five project kinds, Governance and
## Chronicle texts), the Sick harvest played through the Cover the sick card,
## and layout at 1280x590, 1600x900, POCO 2772x1280 with safe insets and
## 1280x590 with safe insets. Every displayed number is the controller's.
const P12 := preload("res://app/p12_month_controller.gd")
const P12Text := preload("res://ui/p12_feedback.gd")
const P12SlotScript := preload("res://domain/p12_state.gd")
const P12_SCENE := "res://ui/p12_main.tscn"
const P12_CHALLENGE_IDS := ["harvest", "legacy", "scoring", "governance", "compound", "crisis", "winter", "heating", "construction"]
const P12_ARCHIVED := ["p11", "p10", "p9", "p8", "p7", "p6", "p5"]


func _run() -> void:
	_suite = "test_p12_ui_flow"
	_check_eq(ProjectSettings.get_setting("application/run/main_scene"), "res://ui/p14_main.tscn", "player entry is P14; P12 retained")
	_check(ResourceLoader.exists(P12_SCENE), "P12 scene retained and loadable")
	for scene in [P11_SCENE, P10_SCENE, P9_SCENE, P8_SCENE, P7_SCENE, P6_SCENE, P5_SCENE]:
		_check(ResourceLoader.exists(scene), "earlier scene retained: " + scene)
	await _menus_p12()
	await _routes_p12()
	await _normal_p12()
	await _harvest_p12()
	await _layout_p12(BASE, 1.0, Vector4.ZERO)
	await _layout_p12(DESKTOP_16_9, 1.0, Vector4.ZERO)
	await _layout_p12(POCO, POCO_SCALE, Vector4(48, 20, 60, 24))
	await _layout_p12(BASE, 1.0, Vector4(48, 20, 60, 24))
	_finish()


func _mounted_scene() -> String:
	return P12_SCENE


func _p12(ui) -> P12:
	return ui.get_controller() as P12


func _p12_files(dir: String) -> int:
	var count := 0
	for sub in ["normal", "harvest", "profile", "records"]:
		if DirAccess.dir_exists_absolute(dir + "/" + sub):
			count += DirAccess.get_files_at(dir + "/" + sub).size()
	return count


func _menus_p12() -> void:
	var dir := _fresh_dir("p12_menus")
	var ui = await _launch_p11(dir)
	_check_eq(ui.current_view(), "home", "the top menu")
	_check_eq([_text(ui, "Home_normal"), _text(ui, "Home_legacy"), _text(ui, "Home_challenges"), _text(ui, "Home_archive")],
		["Normal", "Legacy", "Challenges", "Archive"], "four clear choices")
	_check_has(_text(ui, "HomeLegacy"), "Legacy: 0 LP", "a fresh P12 profile has 0 LP")
	await _tap_menu(ui, "Home_challenges")
	var titles := []
	for id in P12_CHALLENGE_IDS:
		_check(_node(ui, "Challenge_" + id) != null, "challenge listed: " + id)
		titles.append(_text(ui, "Challenge_" + id))
	_check_eq(titles, ["Sick harvest", "Legacy challenge", "Score challenge", "Governance challenge", "Compound crisis", "Political crisis",
		"Hard winter", "Heating shortage", "Construction"], "one flat list, the P12 challenge first")
	await _tap_menu(ui, "MenuBack")
	await _tap_menu(ui, "Home_archive")
	var archived := []
	for id in P12_ARCHIVED:
		_check(_node(ui, "Archive_" + id) != null, "archived Normal listed: " + id)
		archived.append(_text(ui, "Archive_" + id))
	_check_eq(archived[0], "Legacy Normal", "the P11 Legacy Normal is the first archived settlement")
	await _tap_menu(ui, "MenuBack")
	await _tap_menu(ui, "Home_legacy")
	_check_eq([_text(ui, "LegacyBalance"), _text(ui, "LegacyPlay")], ["0 LP", "Start first settlement"], "the P12 profile starts fresh")
	_check_eq(_p12_files(dir), 0, "menus and the Legacy screen create no run and write nothing")
	await _unmount(ui)


## Mounts scene with a route entry whose Back returns to P12.
func _mount_routed_p12(scene_path: String, key: String, view: String, dir: String):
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
	LegacyRoute.offer(self, scene_path, key, P12_SCENE, view)
	viewport.add_child(ui)
	await _frames(4)
	return ui


func _routes_p12() -> void:
	var dir := _fresh_dir("p12_routes")
	var ui = await _launch_p11(dir)
	var cases := [["Home_archive", "Archive_p11", P11_SCENE, "normal", "archive"], ["Home_challenges", "Challenge_legacy", P11_SCENE, "challenge", "challenges"],
		["Home_challenges", "Challenge_scoring", P10_SCENE, "scoring", "challenges"], ["Home_archive", "Archive_p10", P10_SCENE, "normal", "archive"]]
	for entry in cases:
		await _tap_menu(ui, entry[0])
		var before := _routes.size()
		await _tap_menu(ui, entry[1])
		_check_eq(_routes.size(), before + 1, entry[1] + " leaves for its own scene")
		if _routes.size() == before + 1:
			var route: Array = _routes.back()
			_check_eq([route[0], route[1].key, route[1].back, route[1].view], [entry[2], entry[3], P12_SCENE, entry[4]], entry[1] + " route")
		ui.go_back()
		await _frames(2)
	await _unmount(ui)
	# P11 Legacy Normal opens directly in its own scene, saves and rules; Back returns to P12.
	var save := _fresh_dir("p12_route_p11")
	var old = await _mount_routed_p12(P11_SCENE, "normal", "archive", save)
	var controller = old.get_controller()
	_check(controller != null and not controller is P12, "the P11 settlement opens directly under its own rules")
	if controller != null:
		_check_eq(controller.get_directory(), save + "/normal", "its own unchanged save")
		_check(await _seal_via_ui(old), "the P11 settlement can be played")
		var before := _routes.size()
		await _tap_node(old, "Scenarios")
		_check_eq(_routes.size(), before + 1, "Back from P11 Legacy Normal returns to the P12 menu")
		if _routes.size() == before + 1:
			_check_eq([_routes.back()[0], _routes.back()[1].view], [P12_SCENE, "archive"], "to the Archive")
	await _unmount(old)
	# Without a key the P11 scene still shows its own menu (unchanged behaviour).
	var plain = await _mount_routed_p12(P11_SCENE, "", "challenges", _fresh_dir("p12_route_plain"))
	_check(plain.get_controller() == null and plain.current_view() == "challenges", "a key-less entry only shows the menu")
	await _unmount(plain)


func _normal_p12() -> void:
	var dir := _fresh_dir("p12_normal")
	var ui = await _launch_p11(dir)
	await _tap_menu(ui, "Home_normal")
	var controller := _p12(ui)
	_check(controller != null and controller.get_p12_key() == "normal" and not controller.is_practice(), "P12 Normal opens")
	if controller == null:
		await _unmount(ui)
		return
	_check_eq(controller.get_directory(), dir + "/normal", "its own slot")
	_check_has(_text(ui, "ScenarioTitle"), "Normal · run 1", "the run is named")
	_check(_visible(ui, "StoreCard"), "the Stores card is on Overview")
	var storage := controller.get_storage()
	for r in ["food", "stone", "wood"]:
		_check_eq(_text(ui, "StoreChip_%sText" % r), P12Text.storage_chip(r, storage[r]), "%s store chip is the exact forecast" % r)
	_check_eq(_text(ui, "StoreTaxChipText"), "Taxes +%d Coin" % int(controller.get_tax_view()["income"]), "the tax chip is exact")
	_check(not _visible(ui, "StoreLine"), "the long store text stays under Details")
	await _tap_node(ui, "Details_store")
	_check_eq(_text(ui, "StoreLine"), P12Text.storage_line(storage), "Details shows the exact store sentence")
	await _tap_node(ui, "Details_store")
	_check(_visible(ui, "ScoreCard") and _text(ui, "ScoreTitle").contains("Score 0"), "the score card")
	await _tap_node(ui, "NavProjects")
	for kind in ["farm", "logging_camp", "quarry", "granary", "stockyard"]:
		_check(_visible(ui, "Option_" + kind), "catalogue lists " + kind)
	_check_has(_text(ui, "OptionBonus_granary"), "+150 food storage", "the Granary's storage is shown")
	_check_has(_text(ui, "OptionWork_farm"), "Number 1 of its kind", "the tier is shown")
	await _tap_node(ui, "Plan_logging_camp")
	_check_eq(controller.get_pending_commission().get("kind", ""), "logging_camp", "a logging camp is planned through the catalogue")
	_check(_visible(ui, "NewProjectCard") and _text(ui, "Title_new") == "New Logging camp", "the planned card")
	await _tap_node(ui, "NavEconomy")
	_check(_visible(ui, "EcoStoreCard"), "Economy shows the stores")
	_check_has(_text(ui, "EcoStore_food"), "Food %d of 150" % int(controller.get_storage()["food"]["closing"]), "exact food after the Seal")
	_check_eq(_text(ui, "EcoTax"), P12Text.tax_line(controller.get_tax_view()), "exact tax breakdown")
	await _tap_node(ui, "NavGovernance")
	var tax_view: Dictionary = controller.get_policy_views()[0]
	_check_has(str(tax_view["options"][3]["effect"]), "lasting unrest +10", "High's persistent burden is stated")
	var token := controller.get_seal_token()
	_check(await _seal_via_ui(ui), "seal March 1250")
	_check_eq(controller.get_seal_token(), token + 1, "sealed once")
	_check_eq(controller.get_baseline().projects.size(), 1, "the logging camp started")
	await _tap_node(ui, "NavChronicle")
	var rule := _node(ui, "ChronicleRule") as Label
	_check(rule != null and rule.text == P12Text.rule_line(), "the Chronicle explains the P12 score")
	await _unmount(ui)


func _harvest_p12() -> void:
	var dir := _fresh_dir("p12_harvest")
	var ui = await _launch_p11(dir)
	await _tap_menu(ui, "Home_challenges")
	await _tap_menu(ui, "Challenge_harvest")
	var controller := _p12(ui)
	_check(controller != null and controller.is_practice() and controller.get_p12_key() == "harvest", "the Sick harvest opens in this scene")
	if controller == null:
		await _unmount(ui)
		return
	_check_has(_text(ui, "ScenarioTitle"), "Sick harvest · run 1  ·  PRACTICE", "practice is explicit")
	_check(not _visible(ui, "LegacyCard"), "no Legacy card in practice")
	for month in 3:
		await _tap_node(ui, "NavPeople")
		_check(_visible(ui, "CoverCard"), "month %d: the Cover the sick card" % (month + 1))
		_check_has(_text(ui, "CoverText_food"), "Food: 4 of 12 sick", "month %d: the sick food workers" % (month + 1))
		await _tap_node(ui, "CoverAll")
		_check_eq(controller.get_cover_view()["applied"], 4, "month %d: four covered from the healthy free adults" % (month + 1))
		_check_has(_text(ui, "CoverText_food"), "cover 4", "month %d: the card shows the cover" % (month + 1))
		_check(await _seal_via_ui(ui), "month %d sealed" % (month + 1))
	_check(controller.is_terminal() and _visible(ui, "RunEndCard"), "the challenge has ended")
	_check_eq(controller.get_run()["status"], "complete", "complete with 60 Food")
	_check_has(_text(ui, "RunEndTitle"), "Sick harvest · Challenge complete", "the result")
	_check_eq(_text(ui, "RunRecord"), "Practice only: no record and no Legacy Points.", "no LP")
	_check_eq(_text(ui, "NewRun"), "Try again", "try again")
	_check_eq([DirAccess.dir_exists_absolute(dir + "/records"), DirAccess.dir_exists_absolute(dir + "/profile")], [false, false], "practice writes no record or profile")
	await _unmount(ui)


func _layout_p12(view: Vector2, scale: float, insets: Vector4) -> void:
	var dir := _fresh_dir("p12_layout")
	var ui = await _launch_p11(dir, view, scale, insets)
	var safe := Rect2(insets.x * scale, insets.y * scale, view.x - (insets.x + insets.z) * scale, view.y - (insets.y + insets.w) * scale).grow(1)
	for control in ["Home_normal", "Home_legacy", "Home_challenges", "Home_archive"]:
		_check(safe.encloses(_node(ui, control).get_global_rect()), "top menu fits %s at %s" % [control, view])
	await _tap_menu(ui, "Home_challenges")
	var menu := _node(ui, "MenuScroll") as ScrollContainer
	for id in P12_CHALLENGE_IDS:
		var button := _node(ui, "Challenge_" + id) as Control
		menu.ensure_control_visible(button)
		await _frames(2)
		_check(safe.encloses(button.get_global_rect()) and button.get_global_rect().size.y >= 44.0 * scale - 1.0, "challenge %s reachable at %s" % [id, view])
	await _tap_menu(ui, "Challenge_harvest")
	for nav in ["NavPeople", "NavProjects", "NavEconomy", "NavGovernance", "NavChronicle", "NavDebug", "NavOverview"]:
		await _tap_node(ui, nav)
		for fixed in ["TopBar", "Scroll", "NavRail", "Scenarios", "SealBar"]:
			if _visible(ui, fixed):
				_check(safe.encloses(_node(ui, fixed).get_global_rect()), "%s %s safe at %s" % [nav, fixed, view])
		_check(_node(ui, "Pages").get_combined_minimum_size().x <= _scroll(ui).size.x + 1, "no horizontal clipping %s at %s" % [nav, view])
	for card in ["StoreCard", "CoverCard", "EcoStoreCard"]:
		var node := _node(ui, card) as Control
		_check(node != null and node.get_combined_minimum_size().x <= _scroll(ui).size.x + 1, "%s fits at %s" % [card, view])
	for nav in LEDGER_TABS + ["Scenarios"]:
		var rect := (_node(ui, nav) as Control).get_global_rect()
		_check(rect.size.y >= 58.0 * scale - 1.0 and safe.encloses(rect), "%s keeps the 58 px touch target at %s" % [nav, view])
	await _tap_node(ui, "NavPeople")
	var more := _node(ui, "CoverMore_food") as Control
	_check(more != null and more.get_global_rect().size.y >= 44.0 * scale - 1.0, "cover steps are full touch targets at %s" % view)
	await _unmount(ui)
