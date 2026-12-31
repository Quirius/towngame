extends "res://tests/p18_layout_probe.gd"
## Native layout probe of the P19 scene (route and layout checks plus
## screenshots for visual review).
##
##   godot --path . --script res://tests/p19_layout_probe.gd -- --size=1280x590 --scale=1
##   godot --path . --script res://tests/p19_layout_probe.gd -- --size=1600x900 --scale=1
##   godot --path . --script res://tests/p19_layout_probe.gd -- --size=2772x1280 --scale=2.166 --insets=48,20,60,24
##   godot --path . --script res://tests/p19_layout_probe.gd -- --size=960x600 --scale=1.5 --cards-only=1
##
## Needs a window for PNGs (NOT --headless); under --headless it still makes
## every check. Mounts ui/p19_main.tscn in a SubViewport of the given pixel
## size and ui scale with a throwaway save root (user://p19_probe_run, never
## the player's saves), visits Home, Legacy (seven talents and the Ambition
## tiers), Challenges (the Ambition Trial first) and Archive (P18 Normal
## first), then opens P19 Normal and the Ambition Trial: the region reveal (no
## Ambition or card dialog before Begin, the Seal off), Begin, the Ambition
## dialog (inside the safe area; the four goals never clipped sideways; every
## Tier I choice, No Ambition and Inspect town reachable touch targets),
## Inspect town and Choose Ambition on Overview, the choice confirmation, then
## the P18 card dialog checks, every tab with the Ambition, Milestone, Town,
## Trial and Chronicle cards fitting, one Seal and the report's Ambition row.
## --cards-only=1 (the narrow run) checks only P19 Normal's reveal, Ambition
## dialog and card dialog. Writes one PNG per page to user://p19_probe/ and
## prints "p19 probe WxH: N checks, M failures".
const P19MainScene := preload("res://ui/p19_main.tscn")
const P19_RUN_DIR := "user://p19_probe_run"
const P19_OUT_DIR := "user://p19_probe"
const P19_FIRST_ENTRY := {"home": "Home_normal", "challenges": "Challenge_ambition_trial", "archive": "Archive_p18"}
const P19_GOALS := ["thriving", "local", "trade", "specialization"]


## The P18 card checks write their screenshots here too.
func _p18_shot(viewport: SubViewport, label: String, tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var image := viewport.get_texture().get_image()
	if image == null:
		return
	var path := "%s/%s_%s.png" % [P19_OUT_DIR, tag, label]
	image.save_png(path)
	_shots.append(ProjectSettings.globalize_path(path))


## A control of the Ambition dialog scrolled into view: inside the safe
## area, fully inside the goal scroller when it is in it, a touch target.
func _ambition_target(ui: Node, safe: Rect2, ui_scale: float, label: String, target: String) -> void:
	var control := _node(ui, target)
	_check(control != null and control.is_visible_in_tree(), "%s: %s is shown" % [label, target])
	if control == null:
		return
	var scroll := _node(ui, "AmbitionScroll") as ScrollContainer
	if scroll != null and scroll.is_ancestor_of(control):
		scroll.ensure_control_visible(control)
		await _frames(2)
		_check(scroll.get_global_rect().grow(1).encloses(control.get_global_rect()), "%s: %s fully inside the goal scroller" % [label, target])
	var rect := control.get_global_rect()
	_check(safe.encloses(rect) and rect.size.y >= 44.0 * ui_scale - 1.0, "%s: %s is a reachable touch target (%s)" % [label, target, rect])


## The Ambition dialog after Begin: geometry, goals, controls, confirmation.
func _ambition_parts(ui: Node, viewport: SubViewport, safe: Rect2, ui_scale: float, slot: String, tag: String) -> void:
	var controller = ui.get_controller()
	_check(_shown(ui, "AmbitionOverlay") and not _shown(ui, "CardOverlay"), "%s: Begin opens the Ambition dialog, not the cards" % slot)
	if not _shown(ui, "AmbitionOverlay"):
		return
	var dialog := _node(ui, "AmbitionDialog")
	_check(dialog != null and safe.encloses(dialog.get_global_rect()), "%s: the Ambition dialog inside the safe area (%s vs %s)" % [slot, dialog.get_global_rect() if dialog != null else Rect2(), safe])
	var scroll := _node(ui, "AmbitionScroll") as ScrollContainer
	var grid := _node(ui, "AmbitionGrid")
	_check(scroll != null and grid != null and grid.get_combined_minimum_size().x <= scroll.size.x + 1,
		"%s: the goals are never clipped sideways (%s in %s)" % [slot, grid.get_combined_minimum_size() if grid != null else Vector2.ZERO, scroll.size if scroll != null else Vector2.ZERO])
	_check(scroll != null and scroll.size.y >= 44.0 * ui_scale and scroll.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED,
		"%s: the goals scroll vertically when they do not fit" % slot)
	for part in ["AmbitionHeading", "AmbitionModalKicker", "AmbitionIntro", "AmbitionRegion", "AmbitionNote"]:
		_check(_shown(ui, part) and not str(_node(ui, part).get("text")).is_empty(), "%s: %s shown" % [slot, part])
	for goal in P19_GOALS:
		for part in ["AmbitionName_%s", "AmbitionHint_%s", "AmbitionTier_%s_1"]:
			_check(_shown(ui, part % goal) and not str(_node(ui, part % goal).get("text")).is_empty(), "%s: %s shown" % [slot, part % goal])
		var face := _node(ui, "AmbitionFace_" + goal)
		_check(face != null and scroll != null and face.get_combined_minimum_size().x <= scroll.size.x + 1, "%s: %s fits the scroller width" % [slot, goal])
		await _ambition_target(ui, safe, ui_scale, slot, "AmbitionChoose_%s_1" % goal)
		_check(not bool(_node(ui, "AmbitionChoose_%s_1" % goal).get("disabled")), "%s: %s Tier I can be chosen" % [slot, goal])
		_p18_shot(viewport, "%s_ambition_%s" % [slot, goal], tag)
	for target in ["AmbitionDecline", "AmbitionInspect"]:
		await _ambition_target(ui, safe, ui_scale, slot, target)
	_check(_shown(ui, "AmbitionSuggested_thriving") == (slot == "trial"), "%s: the suggested goal is marked only in the Trial" % slot)
	_check(bool(_node(ui, "SealButton").get("disabled")), "%s: the Seal is off while the Ambition is open" % slot)
	# Inspect town, then Choose Ambition on Overview.
	await _press(ui, "AmbitionInspect")
	_check(not _shown(ui, "AmbitionOverlay"), "%s: Inspect town hides the dialog" % slot)
	var page := _node(ui, "Scroll") as ScrollContainer
	if page != null:
		await _target(ui, page, safe, ui_scale, slot, "AmbitionOpen")
	_check(_fits_page(ui, "AmbitionCard"), "%s: the Ambition card fits while it is open" % slot)
	_p18_shot(viewport, "%s_ambition_inspect" % slot, tag)
	await _press(ui, "AmbitionOpen")
	_check(_shown(ui, "AmbitionOverlay"), "%s: Choose Ambition reopens the dialog" % slot)
	# The confirmation, then the decision.
	await _ambition_target(ui, safe, ui_scale, slot, "AmbitionChoose_thriving_1")
	await _press(ui, "AmbitionChoose_thriving_1")
	_check(_shown(ui, "ConfirmOverlay") and _shown(ui, "ConfirmLabel"), "%s: the choice asks for confirmation" % slot)
	_check(_shown(ui, "ConfirmOk") and safe.encloses(_node(ui, "ConfirmOk").get_global_rect()), "%s: the choice confirmation is reachable" % slot)
	_p18_shot(viewport, "%s_ambition_confirm" % slot, tag)
	await _press(ui, "ConfirmOk")
	var view: Dictionary = controller.get_ambition_view()
	_check(view.get("status", "") == "chosen" and view.get("family", "") == "thriving", "%s: Thriving population I chosen" % slot)


func _run() -> void:
	var parts := _arg("--size", "1280x590").split("x")
	var view := Vector2(float(parts[0]), float(parts[1]))
	var ui_scale := float(_arg("--scale", "1.0"))
	var inset_parts := _arg("--insets", "0,0,0,0").split(",")
	var insets := Vector4(float(inset_parts[0]), float(inset_parts[1]), float(inset_parts[2]), float(inset_parts[3]))
	var cards_only := _arg("--cards-only", "0") == "1"
	var tag := "%dx%d" % [int(view.x), int(view.y)]
	DirAccess.make_dir_recursive_absolute(P19_RUN_DIR)
	DirAccess.make_dir_recursive_absolute(P19_OUT_DIR)
	_clear(P19_RUN_DIR)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(view)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var ui = P19MainScene.instantiate()
	ui.setup(null, Callable(), ui_scale, insets)
	ui.save_root = P19_RUN_DIR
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
				_check(_shown(ui, "AmbitionTiersCard"), "legacy: the Ambition tiers shown")
				for goal in P19_GOALS:
					_check(_shown(ui, "AmbitionUnlock_" + goal), "legacy: %s tier status shown" % goal)
			else:
				await _target(ui, scroll, safe, ui_scale, menu + " menu", str(P19_FIRST_ENTRY[menu]))
		_p18_shot(viewport, "menu_" + menu, tag)
		if menu != "home":
			await _press(ui, "MenuBack")
	for slot in (["normal"] if cards_only else ["normal", "trial"]):
		if slot == "normal":
			await _press(ui, "Home_normal")
		else:
			await _press(ui, "Home_challenges")
			await _press(ui, "Challenge_ambition_trial")
		var controller = ui.get_controller()
		_check(controller != null, "%s opens" % slot)
		if controller == null:
			continue
		# The region reveal first: no Ambition or card dialog, no Seal.
		await _press(ui, "NavOverview")
		var page := _node(ui, "Scroll") as ScrollContainer
		_check(controller.is_region_reveal_pending() and _shown(ui, "RegionCard") and _fits_page(ui, "RegionCard"), "%s: the region reveal first and it fits" % slot)
		_check(not _shown(ui, "AmbitionOverlay") and not _shown(ui, "CardOverlay"), "%s: no dialog before Begin" % slot)
		_check(bool(_node(ui, "SealButton").get("disabled")), "%s: the Seal waits for Begin" % slot)
		if page != null:
			await _target(ui, page, safe, ui_scale, slot, "RegionBegin")
		if not cards_only:
			_fits(ui, safe, "%s region reveal" % slot)
		_p18_shot(viewport, "%s_region_reveal" % slot, tag)
		await _press(ui, "RegionBegin")
		_check(not controller.is_region_reveal_pending(), "%s: Begin ends the reveal" % slot)
		await _ambition_parts(ui, viewport, safe, ui_scale, slot, tag)
		if slot == "normal":
			await _card_parts(ui, viewport, safe, ui_scale, slot, tag, not cards_only)
		else:
			# The Trial's card dialog: Restart challenge, the suggested card.
			_check(_shown(ui, "CardOverlay"), "trial: the card dialog follows the Ambition")
			await _card_target(ui, safe, ui_scale, slot, "CardRestart")
			var hint: Dictionary = controller.get_trial_card_hint()
			var faces: Array = controller.get_offer_view().get("cards", [])
			var choice := 0
			for i in faces.size():
				if faces[i]["id"] == str(hint.get("card", "")):
					choice = i
			if not str(hint.get("card", "")).is_empty():
				_check(_shown(ui, "CardGuide") and str(_node(ui, "CardGuide").get("text")).contains(str(hint["label"])), "trial: the card dialog names the suggested card")
			_p18_shot(viewport, "trial_cards", tag)
			await _card_target(ui, safe, ui_scale, slot, "CardChoose_%d" % choice)
			await _press(ui, "CardChoose_%d" % choice)
			await _press(ui, "ConfirmOk")
			_check(not _shown(ui, "CardOverlay"), "trial: the card is claimed")
		if cards_only:
			break
		for tab in TABS:
			await _press(ui, tab)
			_fits(ui, safe, "%s %s" % [slot, tab])
			var button := _node(ui, tab)
			_check(button != null and button.get_global_rect().size.y >= 46.0 * ui_scale - 1.0, "%s %s keeps its touch target" % [slot, tab])
			_p18_shot(viewport, "%s_%s" % [slot, tab.trim_prefix("Nav").to_lower()], tag)
		var cards := ["StoreCard", "EcoMarketCard", "RegionCard", "MilestoneCard", "AmbitionCard", "TownCard", "ChronicleCards", "ChronicleAmbition", "P18ReplayCard", "P19ReplayCard"]
		if slot == "trial":
			cards.append("TrialCard")
		for card in cards:
			_check(_fits_page(ui, card), "%s %s fits" % [slot, card])
		await _press(ui, "NavOverview")
		_check(_shown(ui, "AmbitionCard") and _shown(ui, "AmbitionProgress"), "%s: the Ambition progress on Overview" % slot)
		if slot == "trial":
			_check(_shown(ui, "TrialCard") and _shown(ui, "TrialProgress"), "trial: the goal on Overview")
			await _target(ui, page, safe, ui_scale, slot, "TrialRestart")
			await _target(ui, page, safe, ui_scale, slot, "TrialSuggestedPlan")
			await _press(ui, "TrialSuggestedPlan")
		var prior_months: int = controller.get_run()["months"]
		ui.end_seal_debounce()
		await _press(ui, "SealButton")
		_check(int(controller.get_run()["months"]) == prior_months + 1, "%s: one month sealed after the Ambition and the card" % slot)
		_fits(ui, safe, "%s after a Seal" % slot)
		_p18_shot(viewport, "%s_sealed" % slot, tag)
		if _shown(ui, "CardOverlay"):
			await _press(ui, "CardReport")
		elif _shown(ui, "LastMonth"):
			await _press(ui, "LastMonth")
		var row := _node(ui, "ReportAmbitionRow_text")
		_check(_shown(ui, "ReportOverlay") and row != null and row.is_visible_in_tree(), "%s: the report's Ambition row" % slot)
		var close := _node(ui, "ReportClose")
		_check(close != null and safe.encloses(close.get_global_rect()), "%s: the report closes from inside the safe area" % slot)
		_p18_shot(viewport, "%s_report" % slot, tag)
		await _press(ui, "ReportClose")
		if _shown(ui, "CardOverlay"):
			await _press(ui, "CardInspect")
		await _press(ui, "Scenarios")
		if slot == "trial":
			await _press(ui, "MenuBack")
	print("p19 probe %s: %d checks, %d failures" % [tag, _checks, _failures])
	for path in _shots:
		print("p19 probe png ", path)
	_clear(P19_RUN_DIR)
	quit(0 if _failures == 0 else 1)
