extends "res://tests/p3_ui_test_base.gd"
## Headless UI flow tests for ui/p3_main.tscn over a real P3MonthController.
##
##   godot --headless --path . --script res://tests/test_p3_ui_flow.gd
##
## Scope: project settings, default view (no debug data), navigation and Seal
## placement, number field and hard limits, slider + undo, Debug page, fixture
## requests and the household override, seal / stale seal / cold reopen / last
## month, save-failure recovery, P1/P2 isolation, replay diagnostic. Touch scroll
## behaviour has its own suite (tests/test_p3_ui_touch.gd). See p3_ui_test_base.gd
## for the input fidelity notes (taps are ScreenTouch + paired emulated mouse
## events pushed through a SubViewport). Initial fixture numbers below were derived
## by hand from P3Rules (month 1: food 60 -> 64, wood 30 -> 30, stone 24 -> 24,
## coin 40 -> 43, 3 newcomers, hard caps food 18 / wood 14 / stone 12).
## Exit code 0 when every check passes, 1 otherwise.

const StoreScript := preload("res://persistence/generation_store.gd")
const P2ControllerScript := preload("res://app/p2_month_controller.gd")
const MainUiScript := preload("res://ui/p3_main_ui.gd")
const ReplayDiagnosticScript := preload("res://app/p3_replay_diagnostic.gd")
const PINNED := "d5c118ee2278f8bc69d9bfc8744f67d5aab24e3bfd7cf3b04bbdbbe564a60a22"


func _run() -> void:
	_suite = "test_p3_ui_flow"
	_test_project_settings()
	await _test_default_view(BASE, 1.0)
	await _test_default_view(POCO, POCO_SCALE)
	await _test_default_view(DESKTOP_16_9, 1.0)
	await _test_navigation_and_seal_location()
	await _test_field_and_limits()
	await _test_slider_and_undo()
	await _test_debug_page()
	await _test_fixture_requests_and_override()
	await _test_seal_reopen_last_month()
	await _test_save_failure()
	await _test_reconcile_and_failed_closed()
	await _test_isolation_and_diagnostic()
	_finish()


# --- Tests ----------------------------------------------------------------------------

func _test_project_settings() -> void:
	# P10 is the default scene now; this suite mounts the retained P3 scene directly.
	_check_eq(ProjectSettings.get_setting("application/run/main_scene"), "res://ui/p21_main.tscn", "main scene is P21")
	_check(ResourceLoader.exists("res://ui/p12_main.tscn"), "P12 scene retained and loadable")
	_check(ResourceLoader.exists("res://ui/p11_main.tscn"), "P11 scene retained and loadable")
	_check(ResourceLoader.exists("res://ui/p3_main.tscn"), "P3 scene retained and loadable")
	_check_eq(ProjectSettings.get_setting("application/config/name"), "TownGame", "app title unchanged")
	_check_eq(ProjectSettings.get_setting("display/window/handheld/orientation"), 0, "landscape orientation (0)")
	_check_eq(ProjectSettings.get_setting("display/window/stretch/mode"), "canvas_items", "canvas_items stretch")
	_check_eq(ProjectSettings.get_setting("display/window/stretch/aspect"), "expand", "expand aspect")
	_check_eq(ProjectSettings.get_setting("display/window/size/viewport_width"), 1280, "base width")
	_check_eq(ProjectSettings.get_setting("display/window/size/viewport_height"), 590, "base height")
	_check_eq(ProjectSettings.get_setting("rendering/renderer/rendering_method"), "gl_compatibility", "compatibility renderer")
	_check(ResourceLoader.exists("res://ui/main.tscn") and ResourceLoader.exists("res://ui/p2_main.tscn"), "P1 and P2 scenes retained")
	_check(FileAccess.get_file_as_string("res://export_presets.cfg").contains("package/unique_name=\"com.towngame.game\""), "package identity unchanged")
	_check_eq(ControllerScript.DEFAULT_DIRECTORY, "user://towngame/p3_active_run", "P3 data path")
	_check(not ControllerScript.is_allowed_directory(StoreScript.DEFAULT_DIRECTORY), "P1 save directory refused")
	_check(not ControllerScript.is_allowed_directory(P2ControllerScript.DEFAULT_DIRECTORY), "P2 save directory refused")


func _test_default_view(view: Vector2, ui_scale: float) -> void:
	var tag := "%dx%d@%s" % [int(view.x), int(view.y), str(ui_scale)]
	var dir := _fresh_dir("default_%d" % int(view.x))
	var ui = await _mount(dir, null, view, ui_scale)
	_check(not ui.is_narrow_layout() and not ui.is_compact_layout(), tag + ": wide, non-compact landscape layout")
	_check_eq(_text(ui, "HeaderMonth"), "1", tag + ": header month")
	_check_eq(_text(ui, "HeaderPeople"), "40", tag + ": header population")
	_check_eq([_text(ui, "HeaderRes_food"), _text(ui, "HeaderRes_wood"), _text(ui, "HeaderRes_stone"), _text(ui, "HeaderRes_coin")],
		["60", "30", "24", "40"], tag + ": four committed counters")
	_check(_text(ui, "HeaderSaved").contains("Saved"), tag + ": header labelled as saved stock")
	_check(_text(ui, "ProjectedBadge").contains("PROJECTED"), tag + ": forecast labelled projected")

	# Overview content (derived from the exact forecast).
	_check_eq(_text(ui, "SnapPeople"), "40 (24 adults)", tag + ": population snapshot")
	_check_eq(_text(ui, "SnapHomes"), "10 homes, room for 40", tag + ": housing snapshot")
	_check(_text(ui, "HousingStatus").contains("4 places spare") and _text(ui, "HousingStatus").contains("1 new home planned"), tag + ": housing status")
	var legend := _text(ui, "WorkLegend")
	_check(legend.contains("Food 8") and legend.contains("Wood 4") and legend.contains("Stone 2") and legend.contains("Building 3") and legend.contains("Idle 7"), tag + ": workforce split")
	_check_eq(_text(ui, "NeedValue_food"), "12, met", tag + ": food need met")
	_check_eq(_text(ui, "NeedValue_heating"), "4, met", tag + ": heating need met")
	_check_eq([_text(ui, "ProjAfter_food"), _text(ui, "Delta_food")], ["64", "+4"], tag + ": food projection")
	_check_eq([_text(ui, "ProjAfter_wood"), _text(ui, "Delta_wood")], ["30", "0"], tag + ": wood projection")
	_check_eq([_text(ui, "ProjAfter_stone"), _text(ui, "Delta_stone")], ["24", "0"], tag + ": stone projection")
	_check_eq([_text(ui, "ProjAfter_coin"), _text(ui, "Delta_coin")], ["43", "+3"], tag + ": coin projection")
	_check(_text(ui, "MigrationLabel").contains("3 newcomers"), tag + ": next-month migration")
	_check(_text(ui, "NextPopulation").contains("then 43"), tag + ": next population")
	_check(not _visible(ui, "WarningsCard"), tag + ": no warnings in the healthy start")
	_check(not _visible(ui, "LastMonthCard"), tag + ": no last month yet")
	_check(_visible(ui, "SealButton") and _text(ui, "SealButton") == "Seal Month 1", tag + ": Seal Month 1 on Overview")
	_check(not _visible(ui, "StatusBanner"), tag + ": no status banner when healthy")

	# Committed header never moves while planning.
	_check_eq(_plan(ui)["claim_a_amount"], 0, tag + ": fixture claim A amount is zero")
	_check_eq(_plan(ui)["claim_b_amount"], 0, tag + ": fixture claim B amount is zero")

	# No debug data in the default view: no visible label mentions technical data.
	var banned := ["sha", "hash", "MATCH", "token", "generation", "ledger", "fixture", "background_", "directory"]
	for node in _descendants(_node(ui, "OverviewPage")):
		if node is Label and (node as Label).is_visible_in_tree():
			for word in banned:
				_check(not (node as Label).text.to_lower().contains(word.to_lower()), "%s: no debug word '%s' in '%s'" % [tag, word, (node as Label).text])
	_check(not _visible(ui, "DebugPage") and not _visible(ui, "ClaimsBox") and not _visible(ui, "RawLabel"), tag + ": debug content hidden")
	_check(not _visible(ui, "ExtraDemandCard"), tag + ": no extra demand with zero claims")

	# Fixed chrome is fully on screen; type and touch targets are readable.
	for node_name in ["TopBar", "NavRail", "Scroll", "SealBar"]:
		_check(_on_screen((_node(ui, node_name) as Control).get_global_rect(), view), "%s: %s inside the viewport" % [tag, node_name])
	var header_number := _node(ui, "HeaderRes_food") as Label
	_check(header_number.get_theme_font_size("font_size") >= int(round(26 * ui_scale)), tag + ": strong numeric hierarchy in the header")
	for node_name in ["NavOverview", "NavPeople", "NavEconomy", "NavDebug", "SealButton"]:
		var control := _node(ui, node_name) as Control
		_check(control.size.y / ui_scale >= 44.0 and control.size.x / ui_scale >= 44.0, "%s: %s touch target >= 44 logical px" % [tag, node_name])
	_check_eq(_node(ui, "NavOverview").get("style"), "nav_active", tag + ": active tab affordance")
	_check_eq(_node(ui, "NavPeople").get("style"), "nav", tag + ": inactive tab style")
	_check_eq(_finals(dir), 1, tag + ": only the initial generation saved")
	await _unmount(ui)


func _test_navigation_and_seal_location() -> void:
	var dir := _fresh_dir("navigation")
	var ui = await _mount(dir)
	_check_eq(ui.find_children("SealButton", "", true, false).size(), 1, "exactly one Seal control exists")
	var tabs := {"NavPeople": "PeoplePage", "NavEconomy": "EconomyPage", "NavDebug": "DebugPage", "NavOverview": "OverviewPage"}
	var pages := ["OverviewPage", "PeoplePage", "EconomyPage", "DebugPage"]
	for nav in tabs:
		await _tap_node(ui, nav)
		for page in pages:
			_check_eq(_visible(ui, page), page == tabs[nav], "%s shows only %s (%s)" % [nav, tabs[nav], page])
		_check_eq(_visible(ui, "SealButton"), nav == "NavOverview", "Seal visible only on Overview (%s)" % nav)
		_check_eq(_node(ui, nav).get("style"), "nav_active", nav + " marked active")
		_check_eq(_text(ui, "HeaderMonth"), "1", "header stays committed on " + nav)
	_check_eq(_node(ui, "NavDebug").get("style"), "quiet", "Debug is quiet when inactive")
	await _tap_node(ui, "NavPeople")
	ui.go_back()
	await _frames(2)
	_check_eq(ui.current_tab(), 0, "back from a tab returns to Overview")
	ui.go_back()
	await _frames(2)
	_check_eq(_quit_calls, 1, "back on a clean Overview closes (no unsealed work to warn about)")
	await _unmount(ui)


func _test_field_and_limits() -> void:
	var dir := _fresh_dir("field")
	var ui = await _mount(dir)
	await _tap_node(ui, "NavPeople")
	_check_eq([_text(ui, "Group_adults"), _text(ui, "Group_children"), _text(ui, "Group_elderly"), _text(ui, "GroupTotal")], ["24", "10", "6", "40"], "population groups")
	var legend := _text(ui, "PeopleWorkLegend")
	_check(legend.contains("14 working") and legend.contains("3 building homes") and legend.contains("7 idle"), "projected housing workers and idle")
	var caps := {"food": [30, 18], "wood": [40, 14], "stone": [30, 12]}
	for job in caps:
		var bar = _node(ui, "Bar_" + job)
		_check_eq([bar.capacity, bar.hard_cap], caps[job], "capacity and hard cap of " + job)
	_check_eq([_text(ui, "Output_food"), _text(ui, "Output_wood"), _text(ui, "Output_stone")], ["+16", "+8", "+2"], "expected job outputs")
	_check(not _visible(ui, "Edit_food"), "no text editor (keyboard) until a deliberate tap")

	# Exact numeric field.
	await _type_job(ui, "food", "12")
	_check_eq(_plan(ui)["assign_food"], 12, "typed 12 food workers")
	_check(not _visible(ui, "Edit_food") and _visible(ui, "Field_food"), "editor closes after Enter")
	_check_eq([_text(ui, "Field_food"), _text(ui, "Output_food")], ["12", "+24"], "field and output follow")
	_check(_text(ui, "ChangesLabel").contains("Food 8 to 12"), "proposed change listed")
	_check_eq(_text(ui, "HeaderRes_food"), "60", "header stays committed")
	var closing: Dictionary = _controller(ui).get_forecast().get_closing_stocks()
	_check_eq(closing["food"], 72, "forecast closing food after the change")
	await _tap_node(ui, "NavOverview")
	for r in RESOURCES:
		_check_eq(_text(ui, "ProjAfter_" + r), str(closing[r]), "overview projection of " + r + " equals the exact forecast")
	_check_eq(_text(ui, "SealHint"), "Plan for month 1: 1 unsealed change", "seal hint counts the change")
	await _tap_node(ui, "NavPeople")
	_check_eq(_plan(ui)["assign_food"], 12, "proposed change persists across tabs until Seal")
	await _tap_node(ui, "UndoButton")
	_check_eq(_plan(ui)["assign_food"], 8, "Undo reverts the typed value")
	_check(_node(ui, "UndoButton").get("disabled"), "Undo disabled when nothing to undo")

	# Hard limits are rejected, never clamped or transferred.
	await _type_job(ui, "wood", "15")
	_check_eq(_plan(ui)["assign_wood"], 4, "15 wood workers rejected (only 14 adults free)")
	_check(_visible(ui, "JobNote") and _text(ui, "JobNote").contains("Only 14 adults are free for Wood"), "limit explained")
	_check_eq(_plan(ui)["assign_food"], 8, "nothing moved from another job")
	await _type_job(ui, "wood", "14")
	_check_eq(_plan(ui)["assign_wood"], 14, "14 wood workers accepted")
	_check_eq([_node(ui, "Bar_food").hard_cap, _node(ui, "Bar_stone").hard_cap], [8, 2], "other jobs' hard caps shrink")
	_check(_node(ui, "Plus_food").get("disabled"), "Plus disabled at the hard cap")
	await _type_job(ui, "food", "9")
	_check_eq(_plan(ui)["assign_food"], 8, "9 food rejected without auto-transfer")
	_check_eq(_plan(ui)["assign_wood"], 14, "wood unchanged by the rejected food edit")
	await _type_job(ui, "stone", "31")
	_check(_text(ui, "JobNote").contains("Stone has only 30 places"), "capacity limit explained")
	for bad in ["-3", "abc", "", "1.5"]:
		await _type_job(ui, "stone", bad)
		_check_eq(_plan(ui)["assign_stone"], 2, "invalid entry '%s' rejected" % bad)
		_check(_text(ui, "JobNote").contains("whole number"), "invalid entry explained: '%s'" % bad)
	# Moving workers is two explicit edits.
	await _type_job(ui, "wood", "10")
	await _type_job(ui, "food", "12")
	_check_eq([_plan(ui)["assign_food"], _plan(ui)["assign_wood"]], [12, 10], "explicit move of workers between jobs")

	# Steppers and Escape (all 24 adults are assigned now: 12 + 10 + 2).
	_check(_node(ui, "Plus_stone").get("disabled"), "plus disabled when no adult is free")
	await _tap_node(ui, "Minus_stone")
	_check_eq(_plan(ui)["assign_stone"], 1, "minus removes exactly one")
	await _tap_node(ui, "Plus_stone")
	_check_eq(_plan(ui)["assign_stone"], 2, "plus adds exactly one")
	await _tap_node(ui, "Field_stone")
	var edit := _node(ui, "Edit_stone") as LineEdit
	edit.text = "9"
	await _key(ui, KEY_ESCAPE)
	_check(not _visible(ui, "Edit_stone") and _plan(ui)["assign_stone"] == 2, "Escape cancels the editor")
	await _tap_node(ui, "ResetButton")
	_check_eq([_plan(ui)["assign_food"], _plan(ui)["assign_wood"], _plan(ui)["assign_stone"]], [8, 4, 2], "Reset returns the jobs to the saved values")
	await _tap_node(ui, "UndoButton")
	_check_eq(_plan(ui)["assign_food"], 12, "Undo brings the reset back (one transaction)")
	await _unmount(ui)


func _test_slider_and_undo() -> void:
	var dir := _fresh_dir("slider")
	var ui = await _mount(dir)
	await _tap_node(ui, "NavPeople")
	var viewport: SubViewport = ui.get_parent()
	var bar = _node(ui, "Bar_food")
	var rect: Rect2 = bar.get_global_rect()
	var y := rect.get_center().y
	var start := Vector2(rect.position.x + bar.x_of(8), y)

	# Drag preview changes only the row; commit happens on release.
	var step := Vector2(30, 0)
	await _swipe(ui, start, step, 3, Vector2.ZERO, false)
	var finger := start + step * 3.0
	var previewed: int = bar.value_at(finger.x - rect.position.x)
	_check(bar.is_dragging() and bar.gesture_lock() == "h", "horizontal drag locks the slider")
	_check_eq(bar.value, previewed, "bar follows the finger")
	_check_eq(_text(ui, "Field_food"), str(previewed), "field previews the dragged value")
	_check_eq(_plan(ui)["assign_food"], 8, "nothing is committed while dragging")
	_check(not _controller(ui).can_undo(), "no undo entry while dragging")
	_push_touch(viewport, finger, false)
	_push_button(viewport, finger, false, true)
	await _frames(2)
	_check_eq(_plan(ui)["assign_food"], previewed, "release commits the previewed value")
	await _tap_node(ui, "UndoButton")
	_check_eq(_plan(ui)["assign_food"], 8, "one gesture, one undo")
	_check(not _controller(ui).can_undo(), "no further undo entries")

	# Dragging far past the end stops exactly at the hard cap (18), not at capacity.
	await _swipe(ui, start, Vector2(90, 0), 8)
	_check_eq(_plan(ui)["assign_food"], 18, "slider drag stops at the hard cap")
	_check_eq(_text(ui, "Output_food"), "+36", "output follows the committed value")
	await _tap_node(ui, "UndoButton")
	_check_eq(_plan(ui)["assign_food"], 8, "undo of the slider gesture")

	# Dragging left to the end gives 0 and a tap on the bar sets the tapped value once.
	await _swipe(ui, start, Vector2(-90, 0), 8)
	_check_eq(_plan(ui)["assign_food"], 0, "drag to the left edge gives 0")
	await _tap_node(ui, "UndoButton")
	await _tap(ui, Vector2(rect.position.x + bar.x_of(10), y))
	_check_eq(_plan(ui)["assign_food"], 10, "tap on the bar sets the value under the finger once")
	_check_eq(_controller(ui).pending_changes().size(), 1, "single pending change")

	# Desktop mouse: press-drag-release with a real (non-emulated) mouse.
	_push_motion(viewport, Vector2(rect.position.x + bar.x_of(10), y), Vector2.ZERO, false, false)
	_push_button(viewport, Vector2(rect.position.x + bar.x_of(10), y), true, false)
	_push_motion(viewport, Vector2(rect.position.x + bar.x_of(14), y), Vector2(40, 0), true, false)
	_push_button(viewport, Vector2(rect.position.x + bar.x_of(14), y), false, false)
	await _frames(2)
	_check_eq(_plan(ui)["assign_food"], 14, "real mouse drag sets 14")

	# Keyboard on the focused bar.
	bar.grab_focus()
	await _key(ui, KEY_LEFT)
	_check_eq(_plan(ui)["assign_food"], 13, "arrow key moves one worker")
	await _key(ui, KEY_END)
	_check_eq(_plan(ui)["assign_food"], 18, "End goes to the hard cap")
	await _key(ui, KEY_RIGHT)
	_check_eq(_plan(ui)["assign_food"], 18, "arrow key cannot pass the hard cap")
	await _unmount(ui)


func _test_debug_page() -> void:
	var dir := _fresh_dir("debug")
	var ui = await _mount(dir)
	await _tap_node(ui, "NavDebug")
	_check(_visible(ui, "DebugPage") and not _visible(ui, "SealButton"), "Debug page visible, no Seal")
	await _frames(8)  # debug builds run the diagnostic when Debug opens first
	await _tap_node(ui, "ReplayRun")  # explicit run (the only way in release builds)
	for i in 60:
		if not ui.get_replay_result().is_empty() and _text(ui, "ReplayStatus").contains("MATCH"):
			break
		await _frames(1)
	_check(ui.get_replay_result().get("ok", false), "replay diagnostic ok")
	_check_eq(ui.get_replay_result().get("sha256", ""), PINNED, "replay digest pinned")
	_check_eq(_text(ui, "ReplayStatus"), "P3 replay diagnostic: MATCH (d5c118ee)", "visible MATCH status")
	var save := _text(ui, "SaveStatus")
	_check(save.contains("phase: ready") and save.contains("generation 0") and save.contains("directory:"), "technical save status shown")
	_check(not _visible(ui, "RawLabel"), "raw ledgers hidden until requested")
	await _tap_node(ui, "RawToggle")
	_check(_visible(ui, "RawLabel") and _text(ui, "RawLabel").contains("forecast ledger") and _text(ui, "RawLabel").contains("household_topup"), "raw ledgers shown on request")
	_check(not _visible(ui, "ClaimsBox") and not _visible(ui, "Claim_claim_a"), "fixture claim controls hidden until enabled")
	_check(_text(ui, "ScrollInfo").contains("scroll") and _text(ui, "ScrollInfo").contains("safe insets"), "scroll diagnostics")
	await _tap_node(ui, "ScrollEnd")
	_check(_scroll(ui).scroll_vertical == _max_scroll(ui) and _max_scroll(ui) > 0, "scroll-to-end test control")
	await _tap_node(ui, "ScrollTop")
	_check_eq(_scroll(ui).scroll_vertical, 0, "scroll-to-top test control")
	await _tap_node(ui, "NavOverview")
	_check(not _visible(ui, "RawLabel") and not _visible(ui, "ReplayStatus"), "debug data stays off the main pages")
	await _unmount(ui)


func _test_fixture_requests_and_override() -> void:
	var dir := _fresh_dir("claims")
	var ui = await _mount(dir)
	await _tap_node(ui, "NavDebug")
	await _tap_node(ui, "ClaimsToggle")
	_check(_visible(ui, "ClaimsBox") and _visible(ui, "Claim_claim_a"), "fixture controls shown after enabling in Debug")
	_check_eq([_text(ui, "ClaimAmount_claim_a"), _text(ui, "ClaimAmount_claim_b")], ["0", "0"], "claim amounts start at zero")
	for i in 3:
		await _tap_node(ui, "ClaimPlus10_claim_a")
	_check_eq(_plan(ui)["claim_a_amount"], 30, "three taps = three +10 steps")
	_check_eq(_plan(ui)["claim_a_reserve"], false, "editing a request never enables the override")

	# Real effect appears outside Debug: extra demand in Economy, warning in Overview.
	await _tap_node(ui, "NavEconomy")
	_check(_visible(ui, "ExtraDemandCard") and _text(ui, "ExtraDemandLabel").contains("Wood: 30 taken by requests"), "Economy shows the extra demand")
	_check_eq(_text(ui, "Eco_wood_used"), "-34", "wood use includes requests (30) and homes (4)")
	await _tap_node(ui, "NavOverview")
	_check(_visible(ui, "WarningsCard") and _text(ui, "WarningsLabel").contains("Debug requests take 30 Wood"), "Overview warns about the extra demand")
	_check_eq(_text(ui, "Delta_wood"), "-30", "projected wood falls by the request")
	_check(not _text(ui, "WarningsLabel").contains("override"), "no override warning without the override")

	# Deliberate override: needs confirmation.
	await _tap_node(ui, "NavDebug")
	await _tap_node(ui, "ClaimOverride_claim_a")
	_check(_visible(ui, "ConfirmOverlay") and _text(ui, "ConfirmLabel").contains("people may go short"), "override asks for confirmation and warns about hardship")
	_check_eq(_plan(ui)["claim_a_reserve"], false, "nothing changed before confirmation")
	await _tap_node(ui, "ConfirmCancel")
	_check(not _visible(ui, "ConfirmOverlay") and _plan(ui)["claim_a_reserve"] == false, "cancel keeps default protection")
	await _tap_node(ui, "ClaimOverride_claim_a")
	await _tap_node(ui, "ConfirmOk")
	_check_eq(_plan(ui)["claim_a_reserve"], true, "confirmed override is on")
	await _tap_node(ui, "ClaimPlus10_claim_a")
	_check_eq(_plan(ui)["claim_a_amount"], 40, "request raised to 40")
	await _tap_node(ui, "NavOverview")
	_check(_text(ui, "WarningsLabel").contains("Household override is ON"), "override warning leads the warnings")
	_check(_text(ui, "NeedValue_heating").contains("short 4"), "heating hardship is visible")
	_check(_text(ui, "WarningsLabel").contains("Heating: households are short 4 of 4"), "rules warning about the shortage")
	_check(_text(ui, "SealHint").contains("override"), "seal hint repeats the override")
	await _tap_node(ui, "NavEconomy")
	_check(_text(ui, "EcoNeed_heating").contains("short 4"), "Economy shows heating unmet")
	_check(_text(ui, "ExtraDemandLabel").contains("override is ON"), "Economy repeats the override")

	# Per-month reset: Seal clears the override but keeps the standing request.
	await _tap_node(ui, "NavOverview")
	await _tap_node(ui, "SealButton")
	_check_eq(_text(ui, "HeaderMonth"), "2", "month sealed with the override")
	_check(_text(ui, "NoticeLabel").contains("override was reset"), "notice says the override was reset")
	_check_eq(_plan(ui)["claim_a_reserve"], false, "override resets per month")
	_check_eq(_controller(ui).has_override(), false, "controller reports no override")
	_check_eq(_plan(ui)["claim_a_amount"], 40, "standing request persists")
	await _unmount(ui)


func _test_seal_reopen_last_month() -> void:
	var dir := _fresh_dir("seal")
	var ui = await _mount(dir)
	await _tap_node(ui, "NavPeople")
	await _type_job(ui, "food", "12")
	var forecast: Dictionary = _controller(ui).get_forecast().get_closing_stocks()
	var old_token: int = _controller(ui).get_seal_token()
	await _tap_node(ui, "NavOverview")
	var enabled: bool = await _tap_node(ui, "SealButton")
	_check(enabled, "Seal enabled before sealing")
	_check_eq(_text(ui, "HeaderMonth"), "2", "month 2 after Seal")
	_check_eq(_text(ui, "HeaderPeople"), "43", "newcomers joined")
	for r in RESOURCES:
		_check_eq(_text(ui, "HeaderRes_" + r), str(forecast[r]), "header equals the forecast of " + r)
	_check(_visible(ui, "LastMonthCard") and _text(ui, "LastTitle").contains("Month 1"), "last month outcome shown")
	_check_eq(_text(ui, "Last_food"), "+12", "last month food net")
	_check(_text(ui, "LastMigration").contains("3 newcomers arrived"), "last month migration")
	_check(_text(ui, "NoticeLabel").contains("Month 1 sealed"), "seal confirmation")
	_check_eq(_text(ui, "SealButton"), "Seal Month 2", "next seal is month 2")
	var second: bool = await _tap_node(ui, "SealButton")
	_check(not second, "second tap is disabled during the debounce")
	_check_eq(_text(ui, "HeaderMonth"), "2", "double tap did not seal twice")
	_check_eq(_controller(ui).seal(old_token), false, "stale token rejected")
	_check_eq(_finals(dir), 2, "exactly one new generation")
	ui.end_seal_debounce()
	await _frames(1)
	_check_eq(_plan(ui)["assign_food"], 12, "assignments persist into the next month")
	_check_eq(_text(ui, "SealHint"), "Plan for month 2: no changes", "fresh plan for month 2")
	await _tap_node(ui, "NavPeople")
	_check_eq([_node(ui, "Bar_food").capacity, _node(ui, "Bar_food").hard_cap], [30, 21], "month 2 hard cap uses the 27 adults")
	_check_eq(_text(ui, "Group_adults"), "27", "adults after migration")
	await _unmount(ui)

	var cold = await _mount(dir)
	_check_eq(_text(cold, "HeaderMonth"), "2", "cold reopen shows month 2")
	_check(_visible(cold, "LastMonthCard") and _text(cold, "LastTitle").contains("Month 1"), "cold reopen keeps the last month outcome")
	_check_eq(_plan(cold)["assign_food"], 12, "cold reopen keeps assignments")
	_check_eq(_finals(dir), 2, "reopen wrote nothing")
	await _unmount(cold)


func _test_save_failure() -> void:
	var dir := _fresh_dir("save_failure")
	var io := FaultIOScript.new()
	var ui = await _mount(dir, io)
	await _tap_node(ui, "NavPeople")
	await _tap_node(ui, "Plus_food")
	await _tap_node(ui, "NavOverview")
	io.fail_write = true
	await _tap_node(ui, "SealButton")
	_check_eq(_text(ui, "HeaderMonth"), "1", "failed save keeps month 1 committed")
	_check(_visible(ui, "StatusBanner") and _text(ui, "BannerTitle").contains("could not be saved"), "save failure explained")
	_check(_visible(ui, "RetryButton") and _visible(ui, "DiscardButton"), "retry and discard offered")
	_check(not _visible(ui, "ReconcileButton") and not _visible(ui, "ReopenButton"), "no unsafe actions offered")
	_check(not _text(ui, "BannerText").contains("Error") and not _text(ui, "BannerText").contains("ERR"), "no technical error text in the banner")
	var seal_enabled: bool = await _tap_node(ui, "SealButton")
	_check(not seal_enabled, "Seal disabled after a failed save")
	_check_eq(_finals(dir), 1, "failed save wrote no generation")
	await _tap_node(ui, "NavPeople")
	_check(_visible(ui, "StatusBanner"), "banner visible on other tabs too")
	_check(_node(ui, "Plus_food").get("disabled") and _node(ui, "Field_food").get("disabled"), "allocation locked while save failed")
	_check_eq(_plan(ui)["assign_food"], 9, "plan kept while locked")
	await _tap_node(ui, "NavDebug")
	_check(_text(ui, "SaveStatus").contains("phase: save failed") and _text(ui, "SaveStatus").contains("error:"), "technical details only in Debug")
	await _tap_node(ui, "NavOverview")
	ui.request_close()
	_check(_text(ui, "ConfirmLabel").contains("not saved"), "close warns about the unsaved sealed month")
	await _tap_node(ui, "ConfirmCancel")
	_check(not _visible(ui, "ConfirmOverlay"), "close warning dismissed")
	await _tap_node(ui, "RetryButton")
	_check(_visible(ui, "RetryButton") and _text(ui, "HeaderMonth") == "1", "retry while storage still fails keeps retry visible")
	io.fail_write = false
	await _tap_node(ui, "RetryButton")
	_check_eq(_text(ui, "HeaderMonth"), "2", "retry exposes the saved month")
	_check(not _visible(ui, "StatusBanner"), "banner gone after success")
	_check_eq(_controller(ui).get_baseline().assignments["food"], 9, "retry saved the planned jobs")
	_check_eq(_finals(dir), 2, "exactly one generation after retry")
	await _unmount(ui)

	var dir2 := _fresh_dir("discard")
	var io2 := FaultIOScript.new()
	var ui2 = await _mount(dir2, io2)
	await _tap_node(ui2, "NavPeople")
	await _tap_node(ui2, "Plus_wood")
	await _tap_node(ui2, "NavOverview")
	io2.fail_write = true
	await _tap_node(ui2, "SealButton")
	await _tap_node(ui2, "DiscardButton")
	_check(_visible(ui2, "ConfirmOverlay"), "discard asks for confirmation")
	await _tap_node(ui2, "ConfirmOk")
	_check(not _visible(ui2, "StatusBanner") and _text(ui2, "HeaderMonth") == "1", "discard returns to planning month 1")
	_check_eq(_plan(ui2)["assign_wood"], 5, "plan kept after discard")
	io2.fail_write = false
	ui2.end_seal_debounce()
	await _tap_node(ui2, "SealButton")
	_check_eq(_text(ui2, "HeaderMonth"), "2", "sealing works again after discard")
	await _unmount(ui2)


func _test_reconcile_and_failed_closed() -> void:
	var dir := _fresh_dir("reconcile")
	var io := FaultIOScript.new()
	var ui = await _mount(dir, io)
	io.rename_then_fail = true
	await _tap_node(ui, "SealButton")
	_check_eq(_text(ui, "HeaderMonth"), "1", "uncertain save does not show the next month")
	_check(_visible(ui, "ReconcileButton"), "reconcile offered")
	_check(not _visible(ui, "RetryButton") and not _visible(ui, "DiscardButton"), "retry/discard hidden while uncertain")
	_check(_text(ui, "BannerText").contains("resolved twice"), "uncertain state explained")
	var uncertain: bool = await _tap_node(ui, "SealButton")
	_check(not uncertain, "Seal disabled while uncertain")
	await _tap_node(ui, "ReconcileButton")
	_check(_visible(ui, "ReconcileButton") and _text(ui, "HeaderMonth") == "1", "still uncertain while storage is unreadable")
	io.rename_then_fail = false
	io.fail_reads = false
	await _tap_node(ui, "ReconcileButton")
	_check_eq(_text(ui, "HeaderMonth"), "2", "reconciled month shown")
	_check_eq(_finals(dir), 2, "no duplicate generation")
	await _unmount(ui)

	var closed_dir := _fresh_dir("failed_closed")
	var file := FileAccess.open(closed_dir + "/notes.txt", FileAccess.WRITE)
	file.store_string("not a generation")
	file.close()
	var closed = await _mount(closed_dir)
	_check_eq(_text(closed, "HeaderMonth"), "-", "no month in the header when storage is unsafe")
	_check(_visible(closed, "StatusBanner") and _text(closed, "BannerTitle").contains("cannot be loaded safely"), "fail-closed explained")
	_check(_visible(closed, "ReopenButton"), "check storage offered")
	var closed_seal: bool = await _tap_node(closed, "SealButton")
	_check(not closed_seal, "Seal unavailable")
	_check_eq(_finals(closed_dir), 0, "no silent new run")
	await _tap_node(closed, "ReopenButton")
	_check_eq(_finals(closed_dir), 0, "still no new run while the unknown file remains")
	DirAccess.remove_absolute(closed_dir + "/notes.txt")
	await _tap_node(closed, "ReopenButton")
	_check_eq(_text(closed, "HeaderMonth"), "1", "run created only once storage is truly empty")
	_check(not _visible(closed, "ReopenButton"), "check storage hidden when healthy")
	await _unmount(closed)


func _test_isolation_and_diagnostic() -> void:
	var p1_before := DirAccess.dir_exists_absolute(StoreScript.DEFAULT_DIRECTORY)
	var p2_before := DirAccess.dir_exists_absolute(P2ControllerScript.DEFAULT_DIRECTORY)
	for forbidden in [StoreScript.DEFAULT_DIRECTORY, P2ControllerScript.DEFAULT_DIRECTORY, "user://towngame", "user://"]:
		var viewport := SubViewport.new()
		viewport.size = Vector2i(BASE)
		root.add_child(viewport)
		var controller := ControllerScript.new(forbidden)
		var ui = MainScene.instantiate()
		ui.setup(controller, _on_quit_requested, 1.0, Vector4.ZERO)
		viewport.add_child(ui)
		await _frames(3)
		_check(_visible(ui, "StatusBanner") and _text(ui, "BannerTitle").contains("cannot be loaded"), "P3 UI refuses " + forbidden)
		await _unmount(ui)
	_check_eq(DirAccess.dir_exists_absolute(StoreScript.DEFAULT_DIRECTORY), p1_before, "P1 save directory untouched")
	_check_eq(DirAccess.dir_exists_absolute(P2ControllerScript.DEFAULT_DIRECTORY), p2_before, "P2 save directory untouched")

	var result := ReplayDiagnosticScript.run()
	_check(result["ok"], "P3 replay diagnostic passes")
	_check_eq(result["sha256"], PINNED, "gold replay pin")
	_check_eq(MainUiScript.format_self_check(result), "P3 replay diagnostic: MATCH (d5c118ee)", "status line")
	var failed := result.duplicate()
	failed["ok"] = false
	failed["sha256"] = "0123456789abcdef"
	_check_eq(MainUiScript.format_self_check(failed), "P3 replay diagnostic: FAIL (01234567, expected d5c118ee)", "failed status line")
	var printed := JSON.stringify(MainUiScript.diagnostic_summary(result))
	_check(printed.contains(PINNED) and printed.contains("p3_workforce"), "CLI output prints the digest and run kind")
	_check_eq(MainUiScript.COMMAND_ARG, "--towngame-replay-diagnostic", "CLI argument")
