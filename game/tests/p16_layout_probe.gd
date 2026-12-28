extends "res://tests/p15_layout_probe.gd"
## Native layout probe of the P16 scene (route and layout checks plus
## screenshots for visual review).
##
##   godot --path . --script res://tests/p16_layout_probe.gd -- --size=1280x590 --scale=1
##   godot --path . --script res://tests/p16_layout_probe.gd -- --size=1600x900 --scale=1
##   godot --path . --script res://tests/p16_layout_probe.gd -- --size=2772x1280 --scale=2.166 --insets=48,20,60,24
##
## Needs a window for PNGs (NOT --headless); under --headless it still makes
## every check. Mounts ui/p16_main.tscn in a SubViewport of the given pixel
## size and ui scale with a throwaway save root (user://p16_probe_run, never
## the player's saves), visits Home, Challenges (Timber Road first) and
## Archive (P15 Normal first), opens P16 Normal and the Timber Road
## challenge, checks the region reveal on Overview (title, every visible
## chip, the advantages and drawbacks, Begin as a reachable touch target,
## the Seal off and no reroll), presses Begin, checks the compact Region card
## and its Details, the Regional Market line on Economy, walks every tab,
## checks the P15 Research, Treasury and Scholars parts, seals one month and
## checks the Report's Region row, and that the status bar, rail, Menu, Seal
## bar and page fit the safe area without horizontal clipping. Writes one PNG
## per page to user://p16_probe/ and prints "p16 probe WxH: N checks, M
## failures".
const P16MainScene := preload("res://ui/p16_main.tscn")
const P16Market := preload("res://domain/p13_market.gd")
const P16P3 := preload("res://domain/p3_rules.gd")
const P16_RUN_DIR := "user://p16_probe_run"
const P16_OUT_DIR := "user://p16_probe"
const P16_REGION_CHIPS := 10
const P16_FIRST_ENTRY := {"home": "Home_normal", "challenges": "Challenge_geography", "archive": "Archive_p15"}


func _p16_shot(viewport: SubViewport, label: String, tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var image := viewport.get_texture().get_image()
	if image == null:
		return
	var path := "%s/%s_%s.png" % [P16_OUT_DIR, tag, label]
	image.save_png(path)
	_shots.append(ProjectSettings.globalize_path(path))


func _fits_page(ui: Node, name: String) -> bool:
	var node := _node(ui, name)
	var scroll := _node(ui, "Scroll") as ScrollContainer
	return node != null and scroll != null and node.get_combined_minimum_size().x <= scroll.size.x + 1


## The reveal on Overview, Begin, then the compact card and its Details.
func _region_parts(ui: Node, viewport: SubViewport, safe: Rect2, ui_scale: float, slot: String, tag: String) -> void:
	await _press(ui, "NavOverview")
	var scroll := _node(ui, "Scroll") as ScrollContainer
	if scroll == null:
		_check(false, "%s: the page scrolls" % slot)
		return
	var card := _node(ui, "RegionCard")
	_check(card != null and card.is_visible_in_tree() and _fits_page(ui, "RegionCard"), "%s: the region reveal fits" % slot)
	_check(ui.get_controller().is_region_reveal_pending(), "%s: the region is revealed before the first month" % slot)
	for part in ["RegionTitle", "RegionPros", "RegionCons", "RegionNote"]:
		var node := _node(ui, part)
		_check(node != null and node.is_visible_in_tree(), "%s: %s shown on the reveal" % [slot, part])
	_check(_node(ui, "RegionReroll") == null, "%s: no reroll" % slot)
	var shown := 0
	for i in P16_REGION_CHIPS:
		var chip := _node(ui, "RegionChip_%d" % i)
		if chip != null and chip.is_visible_in_tree():
			shown += 1
			_check(chip.get_combined_minimum_size().x <= scroll.size.x + 1, "%s: region chip %d fits" % [slot, i])
	_check(shown >= 2, "%s: at least one advantage and one drawback chip" % slot)
	var seal := _node(ui, "SealButton")
	_check(seal != null and bool(seal.get("disabled")), "%s: the Seal waits for Begin" % slot)
	await _target(ui, scroll, safe, ui_scale, slot, "RegionBegin")
	_fits(ui, safe, "%s region reveal" % slot)
	_p16_shot(viewport, "%s_region_reveal" % slot, tag)
	await _press(ui, "RegionBegin")
	_check(not ui.get_controller().is_region_reveal_pending(), "%s: Begin ends the reveal" % slot)
	var begin := _node(ui, "RegionBegin")
	_check(card != null and card.is_visible_in_tree() and (begin == null or not begin.is_visible_in_tree()), "%s: the compact Region card stays" % slot)
	await _target(ui, scroll, safe, ui_scale, slot, "Details_region")
	await _press(ui, "Details_region")
	var detail := _node(ui, "RegionDetail")
	_check(detail != null and detail.is_visible_in_tree() and _fits_page(ui, "RegionCard"), "%s: the region Details fit" % slot)
	_fits(ui, safe, "%s region details" % slot)
	_p16_shot(viewport, "%s_region_details" % slot, tag)
	await _press(ui, "Details_region")
	_p16_shot(viewport, "%s_region_compact" % slot, tag)


func _run() -> void:
	var parts := _arg("--size", "1280x590").split("x")
	var view := Vector2(float(parts[0]), float(parts[1]))
	var ui_scale := float(_arg("--scale", "1.0"))
	var inset_parts := _arg("--insets", "0,0,0,0").split(",")
	var insets := Vector4(float(inset_parts[0]), float(inset_parts[1]), float(inset_parts[2]), float(inset_parts[3]))
	var tag := "%dx%d" % [int(view.x), int(view.y)]
	DirAccess.make_dir_recursive_absolute(P16_RUN_DIR)
	DirAccess.make_dir_recursive_absolute(P16_OUT_DIR)
	_clear(P16_RUN_DIR)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(view)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var ui = P16MainScene.instantiate()
	ui.setup(null, Callable(), ui_scale, insets)
	ui.save_root = P16_RUN_DIR
	ui.route_handler = func(_scene: String, _entry: Dictionary) -> void: pass
	viewport.add_child(ui)
	await _frames(4)
	var safe := Rect2(insets.x * ui_scale, insets.y * ui_scale, view.x - (insets.x + insets.z) * ui_scale, view.y - (insets.y + insets.w) * ui_scale).grow(1)
	for menu in ["home", "challenges", "archive"]:
		if menu != "home":
			await _press(ui, "Home_" + menu)
		var pages := _node(ui, "MenuPages")
		var scroll := _node(ui, "MenuScroll") as ScrollContainer
		_check(pages != null and scroll != null and pages.get_combined_minimum_size().x <= scroll.size.x + 1, "%s menu: no horizontal clipping" % menu)
		for control in ["MenuTitle", "MenuBack"]:
			var node := _node(ui, control)
			if node != null and node.is_visible_in_tree():
				_check(safe.encloses(node.get_global_rect()), "%s menu: %s inside the safe area" % [menu, control])
		if scroll != null:
			await _target(ui, scroll, safe, ui_scale, menu + " menu", str(P16_FIRST_ENTRY[menu]))
		_p16_shot(viewport, "menu_" + menu, tag)
		if menu != "home":
			await _press(ui, "MenuBack")
	for slot in ["normal", "geography"]:
		if slot == "normal":
			await _press(ui, "Home_normal")
		else:
			await _press(ui, "Home_challenges")
			await _press(ui, "Challenge_geography")
		_check(ui.get_controller() != null, "%s opens" % slot)
		if ui.get_controller() == null:
			continue
		await _region_parts(ui, viewport, safe, ui_scale, slot, tag)
		for tab in TABS:
			await _press(ui, tab)
			_fits(ui, safe, "%s %s" % [slot, tab])
			var button := _node(ui, tab)
			_check(button != null and button.get_global_rect().size.y >= 46.0 * ui_scale - 1.0, "%s %s keeps its touch target" % [slot, tab])
			_p16_shot(viewport, "%s_%s" % [slot, tab.trim_prefix("Nav").to_lower()], tag)
		for card in ["StoreCard", "EcoStoreCard", "EcoMarketCard", "EcoWorksCard", "CatalogueCard", "TreasuryCard", "ResearchCard", "RegionCard", "P16ReplayCard"]:
			_check(_fits_page(ui, card), "%s %s fits" % [slot, card])
		await _press(ui, "NavEconomy")
		var market := _node(ui, "MarketRegion")
		_check(market != null and market.is_visible_in_tree() and _fits_page(ui, "EcoMarketCard"), "%s: the Regional Market line is shown and fits" % slot)
		_p16_shot(viewport, "%s_market_region" % slot, tag)
		await _research_parts(ui, viewport, safe, ui_scale, slot, tag)
		if slot == "geography":
			# The documented Timber Road June plan, so the month closes fed and the run stays open.
			_check(ui.get_controller().apply_edits({P16P3.ASSIGN_PREFIX + "food": 9, P16P3.ASSIGN_PREFIX + "stone": 8, P16P3.ASSIGN_PREFIX + "wood": 8,
				P16Market.choice_id("wood", "side"): "export", P16Market.choice_id("stone", "side"): "export"}), "geography: the Timber Road June plan")
		await _press(ui, "NavOverview")
		ui.end_seal_debounce()
		await _press(ui, "SealButton")
		_check(int(ui.get_controller().get_run()["months"]) == 1, "%s: one month sealed after Begin" % slot)
		_fits(ui, safe, "%s after a Seal" % slot)
		_p16_shot(viewport, "%s_sealed" % slot, tag)
		var last := _node(ui, "LastMonth")
		if last != null and last.is_visible_in_tree():
			await _press(ui, "LastMonth")
			var row := _node(ui, "ReportRegion_text")
			_check(row != null and row.is_visible_in_tree(), "%s: the report's Region row" % slot)
			_p16_shot(viewport, "%s_report" % slot, tag)
			await _press(ui, "ReportClose")
		else:
			_check(false, "%s: the report of the sealed month is offered" % slot)
		await _press(ui, "Scenarios")
		if slot == "geography":
			await _press(ui, "MenuBack")
	print("p16 probe %s: %d checks, %d failures" % [tag, _checks, _failures])
	for path in _shots:
		print("p16 probe png ", path)
	_clear(P16_RUN_DIR)
	quit(0 if _failures == 0 else 1)
