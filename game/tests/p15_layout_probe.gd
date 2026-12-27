extends "res://tests/p14_layout_probe.gd"
## Native layout probe of the P15 scene (route and layout checks plus
## screenshots for visual review).
##
##   godot --path . --script res://tests/p15_layout_probe.gd -- --size=1280x590 --scale=1
##   godot --path . --script res://tests/p15_layout_probe.gd -- --size=1600x900 --scale=1
##   godot --path . --script res://tests/p15_layout_probe.gd -- --size=2772x1280 --scale=2.166 --insets=48,20,60,24
##
## Needs a window for PNGs (NOT --headless); under --headless it still makes
## every check. Mounts ui/p15_main.tscn in a SubViewport of the given pixel
## size and ui scale with a throwaway save root (user://p15_probe_run, never
## the player's saves), visits Home, Challenges, Archive, opens P15 Normal and
## the Research challenge, walks every tab, checks the five resource counters
## in the top bar, the Research card on Projects (discovery actions), the
## Scholars card on People (-/+), the Treasury card on Economy (opened), the
## same after a Seal into debt (the Research challenge), and that the status
## bar, rail, Menu, Seal bar and page fit the safe area without horizontal
## clipping. Writes one PNG per page to user://p15_probe/ and prints "p15
## probe WxH: N checks, M failures".
const P15MainScene := preload("res://ui/p15_main.tscn")
const P15_RUN_DIR := "user://p15_probe_run"
const P15_OUT_DIR := "user://p15_probe"


func _p15_shot(viewport: SubViewport, label: String, tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var image := viewport.get_texture().get_image()
	if image == null:
		return
	var path := "%s/%s_%s.png" % [P15_OUT_DIR, tag, label]
	image.save_png(path)
	_shots.append(ProjectSettings.globalize_path(path))


## The Research card on Projects, the Scholars on People and the Treasury on Economy.
func _research_parts(ui: Node, viewport: SubViewport, safe: Rect2, ui_scale: float, slot: String, tag: String) -> void:
	await _press(ui, "NavProjects")
	var scroll := _node(ui, "Scroll") as ScrollContainer
	if scroll == null:
		_check(false, "%s: the page scrolls" % slot)
		return
	var card := _node(ui, "ResearchCard")
	_check(card != null and card.is_visible_in_tree() and card.get_combined_minimum_size().x <= scroll.size.x + 1, "%s: the Research card fits" % slot)
	for id in ["irrigation", "granaries", "infirmary"]:
		var action := _node(ui, "DiscoveryAction_" + id)
		if action != null and action.is_visible_in_tree():
			await _target(ui, scroll, safe, ui_scale, slot, "DiscoveryAction_" + id)
	for kind in ["scholars_hall", "irrigation_works", "granary_upgrade", "infirmary"]:
		await _target(ui, scroll, safe, ui_scale, slot, "Plan_" + kind)
	_fits(ui, safe, "%s Research card" % slot)
	_p15_shot(viewport, "%s_research" % slot, tag)
	await _press(ui, "NavEconomy")
	var treasury := _node(ui, "TreasuryCard")
	_check(treasury != null and treasury.is_visible_in_tree() and treasury.get_combined_minimum_size().x <= scroll.size.x + 1, "%s: the Treasury card fits" % slot)
	await _press(ui, "Details_treasury")
	_fits(ui, safe, "%s treasury open" % slot)
	_p15_shot(viewport, "%s_treasury_open" % slot, tag)
	await _press(ui, "Details_treasury")
	if slot == "research":
		await _press(ui, "NavPeople")
		var scholars := _node(ui, "ScholarCard")
		_check(scholars != null and scholars.is_visible_in_tree() and scholars.get_combined_minimum_size().x <= scroll.size.x + 1, "research: the Scholars card fits")
		for target in ["ScholarLess", "ScholarMore"]:
			await _target(ui, scroll, safe, ui_scale, slot, target)
		_p15_shot(viewport, "%s_people_scholars" % slot, tag)


func _run() -> void:
	var parts := _arg("--size", "1280x590").split("x")
	var view := Vector2(float(parts[0]), float(parts[1]))
	var ui_scale := float(_arg("--scale", "1.0"))
	var inset_parts := _arg("--insets", "0,0,0,0").split(",")
	var insets := Vector4(float(inset_parts[0]), float(inset_parts[1]), float(inset_parts[2]), float(inset_parts[3]))
	var tag := "%dx%d" % [int(view.x), int(view.y)]
	DirAccess.make_dir_recursive_absolute(P15_RUN_DIR)
	DirAccess.make_dir_recursive_absolute(P15_OUT_DIR)
	_clear(P15_RUN_DIR)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(view)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var ui = P15MainScene.instantiate()
	ui.setup(null, Callable(), ui_scale, insets)
	ui.save_root = P15_RUN_DIR
	ui.route_handler = func(_scene: String, _entry: Dictionary) -> void: pass
	viewport.add_child(ui)
	await _frames(4)
	var safe := Rect2(insets.x * ui_scale, insets.y * ui_scale, view.x - (insets.x + insets.z) * ui_scale, view.y - (insets.y + insets.w) * ui_scale).grow(1)
	for menu in ["home", "challenges", "archive"]:
		if menu != "home":
			await _press(ui, "Home_" + menu)
		var pages := _node(ui, "MenuPages")
		var scroll := _node(ui, "MenuScroll")
		_check(pages != null and scroll != null and pages.get_combined_minimum_size().x <= scroll.size.x + 1, "%s menu: no horizontal clipping" % menu)
		for control in ["MenuTitle", "MenuBack"]:
			var node := _node(ui, control)
			if node != null and node.is_visible_in_tree():
				_check(safe.encloses(node.get_global_rect()), "%s menu: %s inside the safe area" % [menu, control])
		_p15_shot(viewport, "menu_" + menu, tag)
		if menu != "home":
			await _press(ui, "MenuBack")
	for slot in ["normal", "research"]:
		if slot == "normal":
			await _press(ui, "Home_normal")
		else:
			await _press(ui, "Home_challenges")
			await _press(ui, "Challenge_research")
		_check(ui.get_controller() != null, "%s opens" % slot)
		if ui.get_controller() == null:
			continue
		for tab in TABS:
			await _press(ui, tab)
			_fits(ui, safe, "%s %s" % [slot, tab])
			var button := _node(ui, tab)
			_check(button != null and button.get_global_rect().size.y >= 46.0 * ui_scale - 1.0, "%s %s keeps its touch target" % [slot, tab])
			_p15_shot(viewport, "%s_%s" % [slot, tab.trim_prefix("Nav").to_lower()], tag)
		for card in ["StoreCard", "EcoStoreCard", "EcoMarketCard", "EcoWorksCard", "CatalogueCard", "TreasuryCard", "ResearchCard"]:
			var node := _node(ui, card)
			var scroll := _node(ui, "Scroll") as ScrollContainer
			_check(node != null and scroll != null and node.get_combined_minimum_size().x <= scroll.size.x + 1, "%s %s fits" % [slot, card])
		if slot == "research":
			# Into debt: the signed Coin in the top bar and the treasury card.
			await _press(ui, "NavProjects")
			await _press(ui, "DiscoveryAction_granaries")
		await _research_parts(ui, viewport, safe, ui_scale, slot, tag)
		await _press(ui, "NavOverview")
		ui.end_seal_debounce()
		await _press(ui, "SealButton")
		_fits(ui, safe, "%s after a Seal" % slot)
		_p15_shot(viewport, "%s_sealed" % slot, tag)
		if slot == "research":
			_check(int(ui.get_controller().get_baseline().stocks["coin"]) < 0, "research: the probe month closes in debt")
			await _research_parts(ui, viewport, safe, ui_scale, slot + "_debt", tag)
		await _press(ui, "Scenarios")
		if slot == "research":
			await _press(ui, "MenuBack")
	print("p15 probe %s: %d checks, %d failures" % [tag, _checks, _failures])
	for path in _shots:
		print("p15 probe png ", path)
	_clear(P15_RUN_DIR)
	quit(0 if _failures == 0 else 1)
