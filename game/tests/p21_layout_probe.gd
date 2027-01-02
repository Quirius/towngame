extends "res://tests/p20_layout_probe.gd"
## Native layout probe of the P21 scene (route and layout checks plus
## screenshots for visual review).
##
##   godot --path . --script res://tests/p21_layout_probe.gd -- --size=1280x590 --scale=1
##   godot --path . --script res://tests/p21_layout_probe.gd -- --size=1600x900 --scale=1
##   godot --path . --script res://tests/p21_layout_probe.gd -- --size=2772x1280 --scale=2.166 --insets=48,20,60,24
##   godot --path . --script res://tests/p21_layout_probe.gd -- --size=960x600 --scale=1.5
##
## Needs a window for PNGs (NOT --headless); under --headless it still makes
## every check. Mounts ui/p21_main.tscn in a SubViewport of the given pixel
## size and ui scale with a throwaway save root (user://p21_probe_run, never
## the player's saves). Visits Home, Legacy, Challenges (Holy Patronage first)
## and Archive (P20 Normal first); opens P21 Normal (the reveal, Begin, the
## card dialog checks, no Church card); then Holy Patronage: the prepared
## card dialog (inside the safe area, Restart challenge and the suggested
## card), the route's cards up to the Church with its face (tier, institution,
## trade-off), the Church and practice cards on Overview fitting with their
## controls as touch targets, the suggested subsidy, one Seal and the
## report's Church rows, every tab fitting. Every fit check (the inherited
## status bar, rail, Menu, Seal bar, page and no horizontal clipping) also
## checks the rail's seven tabs: each shown whole at once inside the safe
## area and inside the compact rail scroller when there is one, each at
## least a 46 px tall touch target (44 px wide), never found by scrolling.
## A clipped page prints the chain of controls that sets its width. The
## 960x600 run is the full probe, not cards only. Writes one PNG per page to
## user://p21_probe/ and prints "p21 probe WxH: N checks, M failures".
const P21MainScene := preload("res://ui/p21_main.tscn")
const P21F := preload("res://app/p21_patronage_fixture.gd")
const P21_RUN_DIR := "user://p21_probe_run"
const P21_OUT_DIR := "user://p21_probe"
const P21_FIRST_ENTRY := {"home": "Home_normal", "challenges": "Challenge_holy_patronage", "archive": "Archive_p20"}

var _p21_scale := 1.0


func _fits(ui: Node, safe: Rect2, label: String) -> void:
	super._fits(ui, safe, label)
	_p21_tabs_reachable(ui, safe, label)
	var pages := _node(ui, "Pages")
	var scroll := _node(ui, "Scroll") as ScrollContainer
	if pages != null and scroll != null and scroll.is_visible_in_tree() and pages.get_combined_minimum_size().x > scroll.size.x + 1:
		printerr("  %s: page %.0f px in %.0f px, set by %s" % [label, pages.get_combined_minimum_size().x, scroll.size.x, _p21_widest_chain(pages)])


## The seven tabs as shown, without scrolling the rail: each visible (an
## ended run hides some by design), whole inside the safe area and the rail
## scroller, a touch target.
func _p21_tabs_reachable(ui: Node, safe: Rect2, label: String) -> void:
	var controller = ui.get_controller()
	var ended: bool = controller != null and controller.is_terminal()
	var rail := _node(ui, "CompactNavScroll") as ScrollContainer
	for tab in TABS:
		var button := _node(ui, tab)
		if button == null or not button.is_visible_in_tree():
			_check(ended and tab in ["NavPeople", "NavProjects", "NavEconomy", "NavGovernance"], "%s: %s shown" % [label, tab])
			continue
		var rect := button.get_global_rect()
		if rail != null and rail.is_ancestor_of(button):
			_check(rail.get_global_rect().grow(1).encloses(rect), "%s: %s whole in the compact rail without scrolling (%s in %s)" % [label, tab, rect, rail.get_global_rect()])
		_check(safe.encloses(rect) and rect.size.y >= 46.0 * _p21_scale - 1.0 and rect.size.x >= 44.0 * _p21_scale - 1.0,
			"%s: %s is a reachable tab touch target (%s)" % [label, tab, rect])


## Down the widest visible child: name, class and minimum width per level.
func _p21_widest_chain(node: Control) -> String:
	var parts := PackedStringArray()
	var at := node
	for depth in 40:
		parts.append("%s(%s %.0f)" % [at.name, at.get_class(), at.get_combined_minimum_size().x])
		var widest: Control = null
		for child in at.get_children():
			var control := child as Control
			if control != null and control.visible and (widest == null or control.get_combined_minimum_size().x > widest.get_combined_minimum_size().x):
				widest = control
		if widest == null:
			break
		at = widest
	return " > ".join(parts)


func _p18_shot(viewport: SubViewport, label: String, tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var image := viewport.get_texture().get_image()
	if image == null:
		return
	var path := "%s/%s_%s.png" % [P21_OUT_DIR, tag, label]
	image.save_png(path)
	_shots.append(ProjectSettings.globalize_path(path))


func _run() -> void:
	var parts := _arg("--size", "1280x590").split("x")
	var view := Vector2(float(parts[0]), float(parts[1]))
	var ui_scale := float(_arg("--scale", "1.0"))
	_p21_scale = ui_scale
	var inset_parts := _arg("--insets", "0,0,0,0").split(",")
	var insets := Vector4(float(inset_parts[0]), float(inset_parts[1]), float(inset_parts[2]), float(inset_parts[3]))
	var tag := "%dx%d" % [int(view.x), int(view.y)]
	DirAccess.make_dir_recursive_absolute(P21_RUN_DIR)
	DirAccess.make_dir_recursive_absolute(P21_OUT_DIR)
	_clear(P21_RUN_DIR)
	_check(P21F.has_route(), "the Holy Patronage route is chosen")
	var viewport := SubViewport.new()
	viewport.size = Vector2i(view)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var ui = P21MainScene.instantiate()
	ui.setup(null, Callable(), ui_scale, insets)
	ui.save_root = P21_RUN_DIR
	ui.route_handler = func(_scene: String, _entry: Dictionary) -> void: pass
	viewport.add_child(ui)
	await _frames(4)
	var safe := Rect2(insets.x * ui_scale, insets.y * ui_scale, view.x - (insets.x + insets.z) * ui_scale, view.y - (insets.y + insets.w) * ui_scale).grow(1)
	for menu in ["home", "legacy", "challenges", "archive"]:
		if menu != "home":
			await _press(ui, "Home_" + menu)
		var pages := _node(ui, "MenuPages")
		var scroll := _node(ui, "MenuScroll") as ScrollContainer
		_check(pages != null and scroll != null and pages.get_combined_minimum_size().x <= scroll.size.x + 1, "%s menu: no horizontal clipping" % menu)
		if scroll != null:
			if menu == "legacy":
				_check(_shown(ui, "LegacyAchievementsCard"), "legacy: the achievements shown")
				await _target(ui, scroll, safe, ui_scale, "legacy menu", "Buy_fortune")
			else:
				await _target(ui, scroll, safe, ui_scale, menu + " menu", str(P21_FIRST_ENTRY[menu]))
		_p18_shot(viewport, "menu_" + menu, tag)
		if menu != "home":
			await _press(ui, "MenuBack")
	# P21 Normal: the region, the card dialog, no Church before a founding.
	await _press(ui, "Home_normal")
	var normal = ui.get_controller()
	_check(normal != null and normal.is_region_reveal_pending() and _shown(ui, "RegionCard"), "normal: the region reveal first")
	await _press(ui, "NavOverview")
	var page := _node(ui, "Scroll") as ScrollContainer
	if page != null:
		await _target(ui, page, safe, ui_scale, "normal", "RegionBegin")
	await _press(ui, "RegionBegin")
	await _card_parts(ui, viewport, safe, ui_scale, "normal", tag, true)
	if _shown(ui, "CardOverlay"):
		await _press(ui, "CardInspect")
	_check(not _shown(ui, "ChurchCard") and not _shown(ui, "PatronageCard"), "normal: no Church or practice card before a founding")
	await _press(ui, "Scenarios")
	# Holy Patronage.
	await _press(ui, "Home_challenges")
	await _press(ui, "Challenge_holy_patronage")
	var pat = ui.get_controller()
	_check(pat != null and pat.has_method("get_patronage_view"), "patronage opens")
	if pat != null and pat.has_method("get_patronage_view") and P21F.has_route():
		_check(_shown(ui, "CardOverlay"), "patronage: the prepared milestone opens the card dialog")
		var dialog := _node(ui, "CardDialog")
		_check(dialog != null and safe.encloses(dialog.get_global_rect()), "patronage: the card dialog inside the safe area")
		await _card_target(ui, safe, ui_scale, "patronage", "CardRestart")
		_check(_shown(ui, "CardGuide"), "patronage: the dialog names the suggested card")
		_p18_shot(viewport, "patronage_cards", tag)
		var guard := 0
		while not pat.has_church() and pat.has_pending_offer() and guard < P21F.ROUTE_INDEX_MAX:
			guard += 1
			var card := str(pat.get_patronage_view()["next"].get("card", ""))
			var faces: Array = pat.get_offer_view().get("cards", [])
			var at := -1
			for i in faces.size():
				if faces[i]["id"] == card:
					at = i
			if at < 0:
				_check(false, "patronage: the route card %s is in the hand" % card)
				break
			if card == "church":
				_check(str(_node(ui, "CardTier_%d" % at).get("text")).contains("institution") and str(_node(ui, "CardText_%d" % at).get("text")).contains("Trade-off"),
					"patronage: the Church face names its tier, type and trade-off")
				_p18_shot(viewport, "patronage_church_face", tag)
			await _card_target(ui, safe, ui_scale, "patronage", "CardChoose_%d" % at)
			await _press(ui, "CardChoose_%d" % at)
			_check(_shown(ui, "ConfirmOk") and safe.encloses(_node(ui, "ConfirmOk").get_global_rect()), "patronage: the claim confirmation is reachable")
			await _press(ui, "ConfirmOk")
		_check(pat.has_church(), "patronage: the Church is founded")
		if _shown(ui, "CardOverlay"):
			await _press(ui, "CardInspect")
		await _press(ui, "NavOverview")
		for card_name in ["ChurchCard", "PatronageCard"]:
			_check(_fits_page(ui, card_name), "patronage: %s fits" % card_name)
		if page != null:
			for target in ["PatronageRestart", "PatronageSuggestedPlan", "PatronageSubsidy", "ChurchSubsidyLess", "ChurchSubsidyMore", "ChurchSubsidySet"]:
				await _target(ui, page, safe, ui_scale, "patronage", target)
		_p18_shot(viewport, "patronage_overview", tag)
		if not bool(_node(ui, "PatronageSubsidy").get("disabled")):
			await _press(ui, "PatronageSubsidy")
		await _press(ui, "PatronageSuggestedPlan")
		var prior: int = pat.get_run()["months"]
		ui.end_seal_debounce()
		await _press(ui, "SealButton")
		_check(int(pat.get_run()["months"]) == prior + 1, "patronage: one Church month sealed")
		_fits(ui, safe, "patronage after a Seal")
		if _shown(ui, "CardOverlay"):
			await _press(ui, "CardReport")
		elif _shown(ui, "LastMonth"):
			await _press(ui, "LastMonth")
		var row := _node(ui, "ReportChurchRow_church_coin_text")
		_check(_shown(ui, "ReportOverlay") and row != null and row.is_visible_in_tree(), "patronage: the report's Church ledger row")
		var close := _node(ui, "ReportClose")
		_check(close != null and safe.encloses(close.get_global_rect()), "patronage: the report closes from inside the safe area")
		_p18_shot(viewport, "patronage_report", tag)
		await _press(ui, "ReportClose")
		if _shown(ui, "CardOverlay"):
			await _press(ui, "CardInspect")
		for tab in TABS:
			await _press(ui, tab)
			_fits(ui, safe, "patronage %s" % tab)
			_p18_shot(viewport, "patronage_%s" % tab.trim_prefix("Nav").to_lower(), tag)
			if tab == "NavDebug":
				var debug_scroll := _node(ui, "Scroll") as ScrollContainer
				for target in ["P21ReplayRun", "P17ReplayRun"]:
					var replay_button := _node(ui, target)
					_check(replay_button != null and replay_button.is_visible_in_tree() and not bool(replay_button.get("disabled")), target + " exists and is enabled")
					if replay_button == null or debug_scroll == null:
						continue
					debug_scroll.ensure_control_visible(replay_button)
					await _frames(3)
					var rect := replay_button.get_global_rect()
					_check(safe.encloses(rect) and debug_scroll.get_global_rect().grow(1).encloses(rect) and rect.size.y >= 44.0 * ui_scale - 1.0, target + " fits and is a reachable touch target")
					_p18_shot(viewport, target.to_lower(), tag)
	print("p21 probe %s: %d checks, %d failures" % [tag, _checks, _failures])
	for path in _shots:
		print("p21 probe png ", path)
	_clear(P21_RUN_DIR)
	quit(0 if _failures == 0 else 1)
