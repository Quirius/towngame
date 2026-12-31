extends "res://tests/p19_layout_probe.gd"
## Native layout probe of the P20 scene (route and layout checks plus
## screenshots for visual review).
##
##   godot --path . --script res://tests/p20_layout_probe.gd -- --size=1280x590 --scale=1
##   godot --path . --script res://tests/p20_layout_probe.gd -- --size=1600x900 --scale=1
##   godot --path . --script res://tests/p20_layout_probe.gd -- --size=2772x1280 --scale=2.166 --insets=48,20,60,24
##   godot --path . --script res://tests/p20_layout_probe.gd -- --size=960x600 --scale=1.5 --cards-only=1
##
## Needs a window for PNGs (NOT --headless); under --headless it still makes
## every check. Mounts ui/p20_main.tscn in a SubViewport of the given pixel
## size and ui scale with a throwaway save root (user://p20_probe_run, never
## the player's saves) holding two settled run records, so both achievements
## are open (as from a real profile, earned again from the records). Visits
## Home, Legacy (the achievements and Ambition tiers), Challenges (the
## Proving Ground first) and Archive (P19 Normal first), then opens P20
## Normal and the Proving Ground: the difficulty dialog first (inside the
## safe area; both levels never clipped sideways; both choices and Back to
## menu reachable touch targets; the region hidden and the Seal off), Hard
## through its confirmation, the region reveal, Begin, the P19 Ambition
## dialog checks, the P18 card dialog checks (the Proving Ground's Restart and
## suggested card), every tab with the difficulty, Ambition, Milestone,
## Town, Trial and Chronicle cards fitting, one Seal and the report's
## difficulty and Ambition rows. --cards-only=1 (the narrow run) checks only
## P20 Normal's difficulty, reveal, Ambition and card dialogs. Writes one PNG
## per page to user://p20_probe/ and prints "p20 probe WxH: N checks, M
## failures".
const P20MainScene := preload("res://ui/p20_main.tscn")
const P20Book := preload("res://app/p20_record_book.gd")
const P20D := preload("res://domain/p20_difficulty.gd")
const P20Score := preload("res://domain/p12_score.gd")
const P20_RUN_DIR := "user://p20_probe_run"
const P20_OUT_DIR := "user://p20_probe"
const P20_FIRST_ENTRY := {"home": "Home_normal", "challenges": "Challenge_difficulty_trial", "archive": "Archive_p19"}


## The P18 and P19 checks write their screenshots here too.
func _p18_shot(viewport: SubViewport, label: String, tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var image := viewport.get_texture().get_image()
	if image == null:
		return
	var path := "%s/%s_%s.png" % [P20_OUT_DIR, tag, label]
	image.save_png(path)
	_shots.append(ProjectSettings.globalize_path(path))


## A settled record (tests/test_p20_controller.gd).
func _p20_record(serial: int, base: int, ambition: String, tier: int) -> Dictionary:
	var start := 1250 * 12 + 2
	return {"ambition": ambition, "ambition_complete": ambition != "none", "ambition_month": 3 if ambition != "none" else 0, "ambition_tier": tier,
		"base_score": base, "best_index": start, "best_points": mini(base, 50), "completed": 0, "crises": 0, "difficulty": "normal", "end_index": start + 9,
		"final_generation": 21, "final_population": 50, "id": "normal_run_%06d" % serial, "months": 10, "peak_development": 0, "peak_population": 60,
		"policy_changes": 0, "reason": "overthrown", "rules": P20Score.RULES_ID, "score": base, "serial": serial,
		"shortage_months": 0, "slot": "normal", "start_index": start, "started_generation": 0, "survived": 9}


## A control of the difficulty dialog scrolled into view: inside the safe
## area, fully inside the level scroller when it is in it, a touch target.
func _difficulty_target(ui: Node, safe: Rect2, ui_scale: float, label: String, target: String) -> void:
	var control := _node(ui, target)
	_check(control != null and control.is_visible_in_tree(), "%s: %s is shown" % [label, target])
	if control == null:
		return
	var scroll := _node(ui, "DifficultyScroll") as ScrollContainer
	if scroll != null and scroll.is_ancestor_of(control):
		scroll.ensure_control_visible(control)
		await _frames(2)
		_check(scroll.get_global_rect().grow(1).encloses(control.get_global_rect()), "%s: %s fully inside the level scroller" % [label, target])
	var rect := control.get_global_rect()
	_check(safe.encloses(rect) and rect.size.y >= 44.0 * ui_scale - 1.0, "%s: %s is a reachable touch target (%s)" % [label, target, rect])


## The difficulty dialog on entering: geometry, levels, controls, Hard.
func _difficulty_parts(ui: Node, viewport: SubViewport, safe: Rect2, ui_scale: float, slot: String, tag: String) -> void:
	var controller = ui.get_controller()
	_check(_shown(ui, "DifficultyOverlay") and not _shown(ui, "AmbitionOverlay") and not _shown(ui, "CardOverlay"), "%s: the difficulty dialog first" % slot)
	if not _shown(ui, "DifficultyOverlay"):
		return
	var dialog := _node(ui, "DifficultyDialog")
	_check(dialog != null and safe.encloses(dialog.get_global_rect()), "%s: the difficulty dialog inside the safe area (%s vs %s)" % [slot, dialog.get_global_rect() if dialog != null else Rect2(), safe])
	var scroll := _node(ui, "DifficultyScroll") as ScrollContainer
	var grid := _node(ui, "DifficultyGrid")
	_check(scroll != null and grid != null and grid.get_combined_minimum_size().x <= scroll.size.x + 1,
		"%s: the levels are never clipped sideways (%s in %s)" % [slot, grid.get_combined_minimum_size() if grid != null else Vector2.ZERO, scroll.size if scroll != null else Vector2.ZERO])
	_check(scroll != null and scroll.size.y >= 44.0 * ui_scale and scroll.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED,
		"%s: the levels scroll vertically when they do not fit" % slot)
	for part in ["DifficultyHeading", "DifficultyModalKicker", "DifficultyIntro", "DifficultyNote"]:
		_check(_shown(ui, part) and not str(_node(ui, part).get("text")).is_empty(), "%s: %s shown" % [slot, part])
	for level in P20D.LEVELS:
		for part in ["DifficultyName_%s", "DifficultySummary_%s", "DifficultyFacts_%s"]:
			_check(_shown(ui, part % level) and not str(_node(ui, part % level).get("text")).is_empty(), "%s: %s shown" % [slot, part % level])
		var face := _node(ui, "DifficultyFace_" + level)
		_check(face != null and scroll != null and face.get_combined_minimum_size().x <= scroll.size.x + 1, "%s: %s fits the scroller width" % [slot, level])
		await _difficulty_target(ui, safe, ui_scale, slot, "DifficultyChoose_" + level)
		_p18_shot(viewport, "%s_difficulty_%s" % [slot, level], tag)
	await _difficulty_target(ui, safe, ui_scale, slot, "DifficultyLeave")
	_check(_shown(ui, "DifficultySuggested_hard") == (slot == "trial"), "%s: Hard is marked suggested only in the Proving Ground" % slot)
	_check(not _shown(ui, "RegionCard"), "%s: the region stays hidden before the difficulty" % slot)
	_check(bool(_node(ui, "SealButton").get("disabled")), "%s: the Seal is off while the difficulty is open" % slot)
	await _press(ui, "DifficultyChoose_hard")
	_check(_shown(ui, "ConfirmOverlay") and _shown(ui, "ConfirmLabel"), "%s: the choice asks for confirmation" % slot)
	_check(_shown(ui, "ConfirmOk") and safe.encloses(_node(ui, "ConfirmOk").get_global_rect()), "%s: the choice confirmation is reachable" % slot)
	_p18_shot(viewport, "%s_difficulty_confirm" % slot, tag)
	await _press(ui, "ConfirmOk")
	var view: Dictionary = controller.get_difficulty_view()
	_check(view.get("level", "") == "hard" and not bool(view.get("pending", true)), "%s: Hard chosen" % slot)
	_check(not _shown(ui, "DifficultyOverlay"), "%s: the dialog closes" % slot)


func _run() -> void:
	var parts := _arg("--size", "1280x590").split("x")
	var view := Vector2(float(parts[0]), float(parts[1]))
	var ui_scale := float(_arg("--scale", "1.0"))
	var inset_parts := _arg("--insets", "0,0,0,0").split(",")
	var insets := Vector4(float(inset_parts[0]), float(inset_parts[1]), float(inset_parts[2]), float(inset_parts[3]))
	var cards_only := _arg("--cards-only", "0") == "1"
	var tag := "%dx%d" % [int(view.x), int(view.y)]
	DirAccess.make_dir_recursive_absolute(P20_RUN_DIR)
	DirAccess.make_dir_recursive_absolute(P20_OUT_DIR)
	_clear(P20_RUN_DIR)
	var book := P20Book.new(P20_RUN_DIR + "/records")
	_check(book.append(_p20_record(1, 500, "none", 0)) == P20Book.Append.ADDED and book.append(_p20_record(2, 200, "thriving", 1)) == P20Book.Append.ADDED,
		"two settled runs open both achievements")
	var viewport := SubViewport.new()
	viewport.size = Vector2i(view)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var ui = P20MainScene.instantiate()
	ui.setup(null, Callable(), ui_scale, insets)
	ui.save_root = P20_RUN_DIR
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
				_check(_shown(ui, "LegacyAchievementsCard"), "legacy: the achievements shown")
				for gate in P20D.GATES:
					_check(_shown(ui, "Achievement_" + gate) and str(_node(ui, "Achievement_" + gate).get("text")).contains("unlocked by run"), "legacy: %s unlocked" % gate)
				_check(_shown(ui, "AmbitionTiersCard"), "legacy: the Ambition tiers once the Ambitions are open")
				await _target(ui, scroll, safe, ui_scale, "legacy menu", "Buy_fortune")
			else:
				await _target(ui, scroll, safe, ui_scale, menu + " menu", str(P20_FIRST_ENTRY[menu]))
		_p18_shot(viewport, "menu_" + menu, tag)
		if menu != "home":
			await _press(ui, "MenuBack")
	for slot in (["normal"] if cards_only else ["normal", "trial"]):
		if slot == "normal":
			await _press(ui, "Home_normal")
		else:
			await _press(ui, "Home_challenges")
			await _press(ui, "Challenge_difficulty_trial")
		var controller = ui.get_controller()
		_check(controller != null, "%s opens" % slot)
		if controller == null:
			continue
		await _difficulty_parts(ui, viewport, safe, ui_scale, slot, tag)
		# Then the region reveal: no Ambition or card dialog before Begin.
		await _press(ui, "NavOverview")
		var page := _node(ui, "Scroll") as ScrollContainer
		_check(controller.is_region_reveal_pending() and _shown(ui, "RegionCard") and _fits_page(ui, "RegionCard"), "%s: then the region reveal, and it fits" % slot)
		_check(_shown(ui, "DifficultyResult"), "%s: the decision on the region card" % slot)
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
			# The Proving Ground's card dialog: Restart challenge, the suggested card.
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
		var cards := ["ScoreCard", "StoreCard", "EcoMarketCard", "RegionCard", "MilestoneCard", "AmbitionCard", "TownCard", "ChronicleDifficulty", "ChronicleCards",
			"ChronicleAmbition", "P18ReplayCard", "P19ReplayCard", "P20ReplayCard"]
		if slot == "trial":
			cards.append("TrialCard")
		for card in cards:
			_check(_fits_page(ui, card), "%s %s fits" % [slot, card])
		await _press(ui, "NavOverview")
		_check(_shown(ui, "DifficultyChip") and str(_node(ui, "DifficultyChipText").get("text")).contains("Hard"), "%s: Hard on Overview" % slot)
		if page != null:
			_check(_node(ui, "DifficultyChip").get_global_rect().end.x <= page.get_global_rect().end.x + 1, "%s: the Hard chip inside the page" % slot)
		if slot == "trial":
			_check(_shown(ui, "TrialCard") and _shown(ui, "TrialProgress") and _shown(ui, "TrialObjectives"), "trial: the goal and objectives on Overview")
			await _target(ui, page, safe, ui_scale, slot, "TrialRestart")
			await _target(ui, page, safe, ui_scale, slot, "TrialSuggestedPlan")
			await _press(ui, "TrialSuggestedPlan")
		var prior_months: int = controller.get_run()["months"]
		ui.end_seal_debounce()
		await _press(ui, "SealButton")
		_check(int(controller.get_run()["months"]) == prior_months + 1, "%s: one Hard month sealed" % slot)
		_fits(ui, safe, "%s after a Seal" % slot)
		_p18_shot(viewport, "%s_sealed" % slot, tag)
		if _shown(ui, "CardOverlay"):
			await _press(ui, "CardReport")
		elif _shown(ui, "LastMonth"):
			await _press(ui, "LastMonth")
		for row_name in ["ReportDifficultyRow_text", "ReportAmbitionRow_text"]:
			var row := _node(ui, row_name)
			_check(_shown(ui, "ReportOverlay") and row != null and row.is_visible_in_tree(), "%s: the report's %s" % [slot, row_name])
		var close := _node(ui, "ReportClose")
		_check(close != null and safe.encloses(close.get_global_rect()), "%s: the report closes from inside the safe area" % slot)
		_p18_shot(viewport, "%s_report" % slot, tag)
		await _press(ui, "ReportClose")
		if _shown(ui, "CardOverlay"):
			await _press(ui, "CardInspect")
		await _press(ui, "Scenarios")
		if slot == "trial":
			await _press(ui, "MenuBack")
	print("p20 probe %s: %d checks, %d failures" % [tag, _checks, _failures])
	for path in _shots:
		print("p20 probe png ", path)
	_clear(P20_RUN_DIR)
	quit(0 if _failures == 0 else 1)
