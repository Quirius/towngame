extends "res://tests/p16_layout_probe.gd"
## Native layout probe of the P18 scene (route and layout checks plus
## screenshots for visual review).
##
##   godot --path . --script res://tests/p18_layout_probe.gd -- --size=1280x590 --scale=1
##   godot --path . --script res://tests/p18_layout_probe.gd -- --size=1600x900 --scale=1
##   godot --path . --script res://tests/p18_layout_probe.gd -- --size=2772x1280 --scale=2.166 --insets=48,20,60,24
##   godot --path . --script res://tests/p18_layout_probe.gd -- --size=960x600 --scale=1.5 --cards-only=1
##
## Needs a window for PNGs (NOT --headless); under --headless it still makes
## every check. Mounts ui/p18_main.tscn in a SubViewport of the given pixel
## size and ui scale with a throwaway save root (user://p18_probe_run, never
## the player's saves), visits Home, Legacy (seven talents, Buy as a touch
## target), Challenges (the Charter Year first) and Archive (P16 Normal
## first), then opens P18 Normal and the Charter Year: the region reveal (no
## card dialog before Begin, the Seal off), Begin, the card dialog (inside
## the safe area; the title and hand; each card's tier, name and effect and
## its Choose as a reachable touch target fully inside the card scroller,
## the hand never clipped sideways; Reroll, Inspect town and Last month in
## the footer), Inspect town and Choose card on Overview, the reroll and the
## claim confirmations, the claim result, every tab (Town included) with the
## Milestone, Town, Charter and Chronicle cards fitting, no Action point
## chip, one Seal and the report's Milestones row. --cards-only=1 (the narrow
## run) checks only the menus and the card dialog of P18 Normal. Writes one
## PNG per page to user://p18_probe/ and prints "p18 probe WxH: N checks, M
## failures".
const P18MainScene := preload("res://ui/p18_main.tscn")
const P18_RUN_DIR := "user://p18_probe_run"
const P18_OUT_DIR := "user://p18_probe"
const P18_FIRST_ENTRY := {"home": "Home_normal", "challenges": "Challenge_guild_charter", "archive": "Archive_p17"}
const P18_FACES := 3


func _p18_shot(viewport: SubViewport, label: String, tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var image := viewport.get_texture().get_image()
	if image == null:
		return
	var path := "%s/%s_%s.png" % [P18_OUT_DIR, tag, label]
	image.save_png(path)
	_shots.append(ProjectSettings.globalize_path(path))


func _shown(ui: Node, name: String) -> bool:
	var node := _node(ui, name)
	return node != null and node.is_visible_in_tree()


## A control of the card dialog scrolled into view: inside the safe area,
## fully inside the card scroller when it is in it, a touch target.
func _card_target(ui: Node, safe: Rect2, ui_scale: float, label: String, target: String) -> void:
	var control := _node(ui, target)
	_check(control != null and control.is_visible_in_tree(), "%s: %s is shown" % [label, target])
	if control == null:
		return
	var scroll := _node(ui, "CardScroll") as ScrollContainer
	if scroll != null and scroll.is_ancestor_of(control):
		scroll.ensure_control_visible(control)
		await _frames(2)
		_check(scroll.get_global_rect().grow(1).encloses(control.get_global_rect()), "%s: %s fully inside the card scroller" % [label, target])
	var rect := control.get_global_rect()
	_check(safe.encloses(rect) and rect.size.y >= 44.0 * ui_scale - 1.0, "%s: %s is a reachable touch target (%s)" % [label, target, rect])


## The card dialog after Begin: geometry, faces, controls, confirmations.
func _card_parts(ui: Node, viewport: SubViewport, safe: Rect2, ui_scale: float, slot: String, tag: String, claim: bool) -> void:
	var controller = ui.get_controller()
	_check(_shown(ui, "CardOverlay"), "%s: Begin opens the card dialog" % slot)
	if not _shown(ui, "CardOverlay"):
		return
	var dialog := _node(ui, "CardDialog")
	_check(dialog != null and safe.encloses(dialog.get_global_rect()), "%s: the card dialog inside the safe area (%s vs %s)" % [slot, dialog.get_global_rect() if dialog != null else Rect2(), safe])
	var scroll := _node(ui, "CardScroll") as ScrollContainer
	var hand := _node(ui, "CardHand")
	_check(scroll != null and hand != null and hand.get_combined_minimum_size().x <= scroll.size.x + 1,
		"%s: the hand is never clipped sideways (%s in %s)" % [slot, hand.get_combined_minimum_size() if hand != null else Vector2.ZERO, scroll.size if scroll != null else Vector2.ZERO])
	_check(scroll != null and scroll.size.y >= 44.0 * ui_scale and scroll.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED,
		"%s: the cards scroll vertically when they do not fit" % slot)
	for part in ["CardTitle", "CardKicker", "CardOdds", "CardRerollNote"]:
		_check(_shown(ui, part) and not str(_node(ui, part).get("text")).is_empty(), "%s: %s shown" % [slot, part])
	var view: Dictionary = controller.get_offer_view()
	for i in P18_FACES:
		for part in ["CardTier_%d", "CardName_%d", "CardType_%d", "CardText_%d"]:
			_check(_shown(ui, part % i) and not str(_node(ui, part % i).get("text")).is_empty(), "%s: %s shown" % [slot, part % i])
		var name := _node(ui, "CardName_%d" % i)
		_check(name != null and str(name.get("text")) == str(view["cards"][i]["label"]), "%s: card %d title is the offer's" % [slot, i])
		var face := _node(ui, "CardFace_%d" % i)
		_check(face != null and scroll != null and face.get_combined_minimum_size().x <= scroll.size.x + 1, "%s: card %d fits the scroller width" % [slot, i])
		await _card_target(ui, safe, ui_scale, slot, "CardChoose_%d" % i)
		_check(not bool(_node(ui, "CardChoose_%d" % i).get("disabled")), "%s: card %d can be chosen" % [slot, i])
		_p18_shot(viewport, "%s_cards_%d" % [slot, i], tag)
	for target in ["CardReroll", "CardInspect", "CardReport"]:
		await _card_target(ui, safe, ui_scale, slot, target)
	# Guild Charter only: Restart challenge and the route line on the card dialog.
	_check(_shown(ui, "CardRestart") == (slot == "charter"), "%s: Restart challenge on the card dialog only in practice" % slot)
	if slot == "charter":
		await _card_target(ui, safe, ui_scale, slot, "CardRestart")
		_check(_shown(ui, "CardGuide") and str(_node(ui, "CardGuide").get("text")).contains("Granary"), "charter: the card dialog names the route card")
	_check(bool(_node(ui, "SealButton").get("disabled")), "%s: the Seal is off while the card waits" % slot)
	_check(not _shown(ui, "APChip") and _shown(ui, "CardsChip") and safe.encloses(_node(ui, "CardsChip").get_global_rect()), "%s: the Cards chip, no Action point" % slot)
	# Inspect town, then Choose card on Overview.
	await _press(ui, "CardInspect")
	_check(not _shown(ui, "CardOverlay"), "%s: Inspect town hides the dialog" % slot)
	var page := _node(ui, "Scroll") as ScrollContainer
	if page != null:
		await _target(ui, page, safe, ui_scale, slot, "CardOpen")
	_check(_shown(ui, "MilestoneWaiting"), "%s: the waiting line says why the Seal is off" % slot)
	if claim:
		_fits(ui, safe, "%s inspect town" % slot)
	_p18_shot(viewport, "%s_inspect" % slot, tag)
	await _press(ui, "CardOpen")
	_check(_shown(ui, "CardOverlay"), "%s: Choose card reopens the dialog" % slot)
	# The reroll confirmation.
	if slot == "normal" and bool(view.get("can_reroll", false)):
		await _press(ui, "CardReroll")
		_check(_shown(ui, "ConfirmOverlay"), "%s: a reroll asks first" % slot)
		_check(_shown(ui, "ConfirmOk") and safe.encloses(_node(ui, "ConfirmOk").get_global_rect()), "%s: the reroll confirmation is reachable" % slot)
		_p18_shot(viewport, "%s_reroll_confirm" % slot, tag)
		await _press(ui, "ConfirmOk")
		_check(int(controller.get_offer_view().get("hand", 0)) == 1, "%s: the rerolled hand is shown" % slot)
		_p18_shot(viewport, "%s_cards_rerolled" % slot, tag)
	if not claim:
		return
	# The claim confirmation and the result.
	var prior_claimed: int = controller.get_cards_view()["history"].size()
	var choice := 0
	if slot == "charter":
		var faces: Array = controller.get_offer_view()["cards"]
		for i in faces.size():
			if faces[i]["id"] == "granary":
				choice = i
				_check(bool(faces[i]["locks_identity"]) and str(_node(ui,"CardType_%d"%i).get("text")).contains("Locks"), "locking card shows warning")
	var target := "CardChoose_%d" % choice
	await _card_target(ui, safe, ui_scale, slot, target)
	await _press(ui, target)
	_check(_shown(ui, "ConfirmOverlay") and _shown(ui, "ConfirmLabel"), "%s: a claim asks for confirmation" % slot)
	_check(_shown(ui, "ConfirmOk") and safe.encloses(_node(ui, "ConfirmOk").get_global_rect()), "%s: the claim confirmation is reachable" % slot)
	_p18_shot(viewport, "%s_claim_confirm" % slot, tag)
	await _press(ui, "ConfirmOk")
	_check(not _shown(ui, "CardOverlay") and (controller.get_cards_view()["history"] as Array).size() == prior_claimed+1, "%s: the card is claimed" % slot)
	await _press(ui, "NavOverview")
	_check(_shown(ui, "MilestoneResult") and _fits_page(ui, "MilestoneCard"), "%s: the claim result on the Milestone card" % slot)
	_fits(ui, safe, "%s claimed" % slot)
	_p18_shot(viewport, "%s_claimed" % slot, tag)


func _run() -> void:
	var parts := _arg("--size", "1280x590").split("x")
	var view := Vector2(float(parts[0]), float(parts[1]))
	var ui_scale := float(_arg("--scale", "1.0"))
	var inset_parts := _arg("--insets", "0,0,0,0").split(",")
	var insets := Vector4(float(inset_parts[0]), float(inset_parts[1]), float(inset_parts[2]), float(inset_parts[3]))
	var cards_only := _arg("--cards-only", "0") == "1"
	var tag := "%dx%d" % [int(view.x), int(view.y)]
	DirAccess.make_dir_recursive_absolute(P18_RUN_DIR)
	DirAccess.make_dir_recursive_absolute(P18_OUT_DIR)
	_clear(P18_RUN_DIR)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(view)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var ui = P18MainScene.instantiate()
	ui.setup(null, Callable(), ui_scale, insets)
	ui.save_root = P18_RUN_DIR
	ui.route_handler = func(_scene: String, _entry: Dictionary) -> void: pass
	viewport.add_child(ui)
	await _frames(4)
	var safe := Rect2(insets.x * ui_scale, insets.y * ui_scale, view.x - (insets.x + insets.z) * ui_scale, view.y - (insets.y + insets.w) * ui_scale).grow(1)
	for menu in ([] if cards_only else ["home", "legacy", "challenges", "archive"]):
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
			if menu == "legacy":
				for talent in ["food", "pace", "rerolls", "fortune"]:
					_check(_shown(ui, "Talent_" + talent), "legacy: talent %s shown" % talent)
				await _target(ui, scroll, safe, ui_scale, "legacy menu", "Buy_fortune")
			else:
				await _target(ui, scroll, safe, ui_scale, menu + " menu", str(P18_FIRST_ENTRY[menu]))
		_p18_shot(viewport, "menu_" + menu, tag)
		if menu != "home":
			await _press(ui, "MenuBack")
	for slot in (["normal"] if cards_only else ["normal", "charter"]):
		if slot == "normal":
			await _press(ui, "Home_normal")
		else:
			await _press(ui, "Home_challenges")
			await _press(ui, "Challenge_guild_charter")
		var controller = ui.get_controller()
		_check(controller != null, "%s opens" % slot)
		if controller == null:
			continue
		# The region reveal first: no card dialog, no Seal.
		await _press(ui, "NavOverview")
		var page := _node(ui, "Scroll") as ScrollContainer
		if slot == "normal":
			_check(controller.is_region_reveal_pending() and _shown(ui, "RegionCard") and _fits_page(ui, "RegionCard"), "%s: the region reveal first and it fits" % slot)
			_check(not _shown(ui, "CardOverlay"), "%s: no card dialog before Begin" % slot)
			_check(bool(_node(ui, "SealButton").get("disabled")), "%s: the Seal waits for Begin" % slot)
			if page != null:
				await _target(ui, page, safe, ui_scale, slot, "RegionBegin")
			if not cards_only:
				_fits(ui, safe, "%s region reveal" % slot)
			_p18_shot(viewport, "%s_region_reveal" % slot, tag)
			await _press(ui, "RegionBegin")
			_check(not controller.is_region_reveal_pending(), "%s: Begin ends the reveal" % slot)
		else:
			_check(not controller.is_region_reveal_pending() and _shown(ui,"CardOverlay"),"Guild prepared offer shown directly")
			_check(int(controller.get_charter_view()["open_month"]) == 26,"Guild verified checkpoint")
		await _card_parts(ui, viewport, safe, ui_scale, slot, tag, not cards_only)
		if cards_only:
			break
		for tab in TABS:
			await _press(ui, tab)
			_fits(ui, safe, "%s %s" % [slot, tab])
			var button := _node(ui, tab)
			_check(button != null and button.get_global_rect().size.y >= 46.0 * ui_scale - 1.0, "%s %s keeps its touch target" % [slot, tab])
			_check(not _shown(ui, "APChip"), "%s %s: no Action point chip" % [slot, tab])
			_p18_shot(viewport, "%s_%s" % [slot, tab.trim_prefix("Nav").to_lower()], tag)
		var cards := ["StoreCard", "EcoStoreCard", "EcoMarketCard", "TreasuryCard", "RegionCard", "MilestoneCard", "TownCard", "ChronicleCards", "P18ReplayCard"]
		if slot == "charter":
			cards.append("CharterCard")
		for card in cards:
			_check(_fits_page(ui, card), "%s %s fits" % [slot, card])
		await _press(ui, "NavProjects")
		_check(_shown(ui, "TownCard") and not _shown(ui, "CatalogueCard") and not _shown(ui, "ResearchCard"), "%s: the Town page, no catalogue or research" % slot)
		for kind in ["farm", "logging_camp", "quarry", "granary", "stockyard", "market", "sawmill"]:
			var value := _node(ui, "TownBuilding_" + kind) as Label
			_check(value != null and value.is_visible_in_tree(), "%s: %s building label shown" % [slot, kind])
			if value != null:
				var width := value.get_theme_font("font").get_string_size(value.text, HORIZONTAL_ALIGNMENT_LEFT, -1, value.get_theme_font_size("font_size")).x
				_check(value.size.x + 1.0 >= width and value.get_line_count() == 1, "%s: %s building label fits without wrapping" % [slot, kind])
		await _press(ui, "NavOverview")
		_check(not _shown(ui, "ProjectsSummaryCard"), "%s: no Projects summary" % slot)
		if slot == "charter":
			_check(_shown(ui, "CharterCard") and _shown(ui, "CharterProgress"), "charter: the goal on Overview")
			_check(_shown(ui,"SpecializationBadge") and str(_node(ui,"SpecializationBadge").get("text")).contains("Tier 1"), "recognized identity badge visible")
			await _target(ui, page, safe, ui_scale, slot, "GuildRestart")
			_check(_shown(ui, "CharterGuide") and str(_node(ui, "CharterGuide").get("text")).contains("Field boundaries at 136"), "charter: the route on Overview")
			await _target(ui, page, safe, ui_scale, slot, "GuildSuggestedPlan")
			await _press(ui,"GuildSuggestedPlan")
		var prior_months: int = controller.get_run()["months"]
		ui.end_seal_debounce()
		await _press(ui, "SealButton")
		_check(int(controller.get_run()["months"]) == prior_months+1, "%s: one month sealed after the claim" % slot)
		_fits(ui, safe, "%s after a Seal" % slot)
		_p18_shot(viewport, "%s_sealed" % slot, tag)
		if _shown(ui, "CardOverlay"):
			# A milestone reached by this Seal: its report from the dialog.
			await _press(ui, "CardReport")
		elif _shown(ui, "LastMonth"):
			await _press(ui, "LastMonth")
		var row := _node(ui, "ReportMilestones_text")
		if row == null:
			row = _node(ui, "ReportMilestones")
		_check(_shown(ui, "ReportOverlay") and row != null and row.is_visible_in_tree(), "%s: the report's Milestones row" % slot)
		var close := _node(ui, "ReportClose")
		_check(close != null and safe.encloses(close.get_global_rect()), "%s: the report closes from inside the safe area" % slot)
		_p18_shot(viewport, "%s_report" % slot, tag)
		await _press(ui, "ReportClose")
		if _shown(ui, "CardOverlay"):
			await _press(ui, "CardInspect")
		await _press(ui, "Scenarios")
		if slot == "charter":
			await _press(ui, "MenuBack")
	print("p18 probe %s: %d checks, %d failures" % [tag, _checks, _failures])
	for path in _shots:
		print("p18 probe png ", path)
	_clear(P18_RUN_DIR)
	quit(0 if _failures == 0 else 1)
