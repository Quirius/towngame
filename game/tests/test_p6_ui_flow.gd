extends "res://tests/p4_ui_test_base.gd"
## Mount the configured P6 player scene with only the save location, storage
## and viewport injected. Same paired touch and emulated mouse stream as P4/P5.
const P6 := preload("res://app/p6_month_controller.gd")
const Climate := preload("res://domain/p6_climate.gd")

var _legacy_calls := 0


func _run() -> void:
	_suite = "test_p6_ui_flow"
	_check_eq(ProjectSettings.get_setting("application/run/main_scene"), "res://ui/p6_main.tscn", "player entry is P6")
	_check(ResourceLoader.exists("res://ui/p5_main.tscn"), "P5 player scene retained")
	await _play_normal()
	await _play_winter()
	await _faults()
	await _debug_replays()
	await _layout(BASE, 1.0, Vector4.ZERO)
	await _layout(DESKTOP_16_9, 1.0, Vector4.ZERO)
	await _layout(POCO, POCO_SCALE, Vector4(48, 20, 60, 24))
	await _layout(BASE, 1.0, Vector4(48, 20, 60, 24))
	_finish()


func _on_legacy() -> void:
	_legacy_calls += 1


func _launch(dir: String, view: Vector2 = BASE, scale: float = 1.0, insets: Vector4 = Vector4.ZERO, io: StorageIO = null):
	var viewport := SubViewport.new()
	viewport.size = Vector2i(view)
	root.add_child(viewport)
	var scene: PackedScene = load(ProjectSettings.get_setting("application/run/main_scene"))
	var ui = scene.instantiate()
	ui.setup(null, _on_quit_requested, scale, insets)
	ui.save_root = dir
	ui.storage_io = io
	ui.legacy_handler = _on_legacy
	viewport.add_child(ui)
	await _frames(4)
	_check(_visible(ui, "ScenarioSelector") and not _visible(ui, "SealButton"), "selector is the opening page")
	_check(ui.get_controller() == null, "the selector opens no save")
	return ui


func _seal_exact(ui) -> void:
	var controller: P6 = ui.get_controller()
	var forecast := controller.get_forecast().get_record()
	var climate := controller.get_climate()
	var token := controller.get_seal_token()
	var date := Climate.date_label(climate)
	_check_has(_text(ui, "SealButton"), "Seal " + date, "seal button names the month")
	_check(await _seal_via_ui(ui), "Overview seal enabled")
	_check_eq(controller.get_seal_token(), token + 1, "one tap advances only once")
	_check_eq(controller.get_last_outcome().get("record"), forecast, "every forecast field equals the saved record")
	_check_eq(controller.get_last_climate(), climate, "sealed with the weather shown before planning")
	_check(_visible(ui, "MonthlyReport") and not _visible(ui, "ConfirmOverlay"), "non-blocking report")
	_check_has(_text(ui, "ReportText"), date + " sealed", "report names the sealed date")


func _ended(ui, success: bool) -> void:
	_check(ui.get_controller().is_terminal() and not ui.get_controller().can_seal(), "ended")
	for control in ["NavPeople", "NavProjects", "NavEconomy", "SealButton", "ForecastHeading", "OverviewColumns", "SeasonOutlook"]:
		_check(not _visible(ui, control), "no next turn or plan controls " + control)
	for control in ["RestartScenario", "Scenarios", "MonthlyReport", "SeasonCard"]:
		_check(_visible(ui, control), "end offers " + control)
	if success:
		_check_has(_text(ui, "ScenarioTitle"), "Challenge complete", "achievement")
		_check_has(_text(ui, "Objective"), "March 1251", "completed in March")
	else:
		_check_has(_text(ui, "Objective"), "Restart", "impossible attempt explained")
	var token: int = ui.get_controller().get_seal_token()
	ui.show_tab(1)
	ui._on_seal_pressed()
	_check_eq(ui.current_tab(), 0, "ended challenge stays on Overview")
	_check_eq(ui.get_controller().get_seal_token(), token, "terminal callback rejected")


func _play_normal() -> void:
	var dir := _fresh_dir("p6_normal")
	var ui = await _launch(dir)
	for key in ["normal", "winter", "legacy"]:
		_check(_visible(ui, "Choose_" + key), "selector offers " + key)
	await _tap_node(ui, "Choose_legacy")
	_check_eq(_legacy_calls, 1, "earlier settlements open through their own scene")
	await _tap_node(ui, "Choose_normal")
	_check_eq(_controller(ui).get_directory(), dir + "/normal", "Normal slot path")
	_check_eq(_text(ui, "HeaderMonth"), "Mar 1250", "header date")
	for field in ["March 1250", "Spring 1250", "Normal weather"]:
		_check_has(_text(ui, "SeasonTitle"), field, "season title " + field)
	_check_has(_text(ui, "SeasonEffects"), "Food work 100%: 8 food workers make 16 food (16 in a usual month)", "exact food effect")
	_check_has(_text(ui, "SeasonEffects"), "Heating needs 4 wood (100% of the usual 4)", "exact heating effect")
	_check_has(_text(ui, "SeasonOutlook"), "Summer 1250 outlook:", "broad next-season outlook")
	_check_has(_text(ui, "SeasonOutlook"), "revealed when it begins", "outlook semantics explained")
	_check(not _visible(ui, "ReserveWarning"), "no reserve warning in spring")
	_check_has(_text(ui, "ForecastHeading"), "March 1250", "forecast heading names the month")
	_check_eq(_controller(ui).get_forecast().get_closing_stocks(), {"food": 64, "wood": 30, "stone": 24, "coin": 43}, "Normal March unchanged")
	await _seal_exact(ui)
	var report := _text(ui, "ReportText")
	for field in ["March 1250 sealed", "Spring 1250, normal weather", "Food +4", "Heating 4/4", "People 40"]:
		_check_has(report, field, "Normal report " + field)
	_check_eq(_text(ui, "HeaderMonth"), "Apr 1250", "header advances to April")
	_check_has(_text(ui, "ForecastHeading"), "April 1250", "forecast is the next month, apart from the report")
	for i in 2:
		await _seal_exact(ui)
	_check_eq(_text(ui, "HeaderMonth"), "Jun 1250", "June")
	_check_has(_text(ui, "SeasonEffects"), "No heating is needed this month.", "summer heating zero")
	_check_eq(_controller(ui).get_forecast().get_record().needs.heating.required, 0, "summer forecast needs no wood")
	await _tap_node(ui, "Scenarios")
	await _unmount(ui)


func _play_winter() -> void:
	var dir := _fresh_dir("p6_winter")
	var ui = await _launch(dir)
	await _tap_node(ui, "Choose_normal")
	await _seal_exact(ui)
	var normal := _text(ui, "ReportText")
	await _tap_node(ui, "Scenarios")
	await _tap_node(ui, "Choose_winter")
	_check_eq(_text(ui, "HeaderMonth"), "Oct 1250", "challenge opens in October")
	_check_has(_text(ui, "SeasonOutlook"), "Winter 1250–51 outlook: Harsh", "harsh winter announced")
	_check_has(_text(ui, "Objective"), "0/3", "no winter month counted")
	_check_has(_text(ui, "Objective"), "Shortages before December do not end", "pre-winter rule explained")
	_check(_visible(ui, "ReserveWarning"), "autumn reserve check")
	_check(not _visible(ui, "MonthlyReport"), "opening has no invented report")
	# Unchanged: October and November are fine, December misses heating.
	await _seal_exact(ui)
	await _seal_exact(ui)
	_check_eq(_text(ui, "HeaderMonth"), "Dec 1250", "December")
	_check_has(_lines(ui, "WarningsList"), "Heating short by 10 wood", "quantified winter shortage")
	_check_has(_text(ui, "SealHint"), "Sealing ends this attempt", "pre-seal consequence")
	_check_has(_text(ui, "Objective"), "Sealing this shortage ends the attempt", "objective warns")
	await _seal_exact(ui)
	_ended(ui, false)
	_check_has(_text(ui, "Objective"), "December 1250", "names the failed month")
	await _tap_and_answer(ui, "RestartScenario", true)
	_check_eq(_text(ui, "HeaderMonth"), "Oct 1250", "restart returns to October")
	_check(not _visible(ui, "MonthlyReport"), "restart clears the attempt view")
	# Documented path: in October free the quarry workers for food and wood.
	await _tap_node(ui, "NavPeople")
	await _type_value(ui, "stone", "0")
	await _type_value(ui, "food", "10")
	await _type_value(ui, "wood", "6")
	_check_eq(_controller(ui).get_workforce_plan().jobs, {"food": 10, "stone": 0, "wood": 6}, "reassigned by touch")
	await _tap_node(ui, "NavOverview")
	_check_has(_text(ui, "SeasonEffects"), "10 food workers make 30 food", "autumn harvest")
	var expected := [["October 1250", 0], ["November 1250", 0], ["December 1250", 1], ["January 1251", 2]]
	for i in 4:
		await _seal_exact(ui)
		_check_has(_text(ui, "ReportText"), expected[i][0] + " sealed", "report " + expected[i][0])
		_check_has(_text(ui, "Objective"), "%d/3" % expected[i][1], "objective after " + expected[i][0])
		if i == 0:
			_check_has(_text(ui, "ReportText"), "Reassigned", "labor change reported")
		if i == 1:
			_check_has(_text(ui, "ReportText"), "severe weather", "severe November in the report")
			_check_has(_text(ui, "ReserveWarning"), "Stores after this Seal: Food 32, Wood 14.", "exact December reserve check")
		if i == 2:
			var text := _text(ui, "ReportText")
			await _unmount(ui)
			ui = await _launch(dir)
			await _tap_node(ui, "Choose_winter")
			_check_eq(_text(ui, "ReportText"), text, "report after cold scene restart")
	await _seal_exact(ui)
	_ended(ui, true)
	_check_eq(_text(ui, "HeaderMonth"), "Mar 1251", "header shows March 1251")
	var won := _text(ui, "ReportText")
	await _unmount(ui)
	ui = await _launch(dir)
	await _tap_node(ui, "Choose_winter")
	_ended(ui, true)
	_check_eq(_text(ui, "ReportText"), won, "terminal report survives reopen")
	await _tap_and_answer(ui, "RestartScenario", false)
	_ended(ui, true)
	await _tap_node(ui, "Scenarios")
	await _tap_node(ui, "Choose_normal")
	_check_eq(_text(ui, "ReportText"), normal, "Normal untouched by the challenge")
	await _unmount(ui)


func _faults() -> void:
	var io := FaultIOScript.new()
	var ui = await _launch(_fresh_dir("p6_fault"), BASE, 1, Vector4.ZERO, io)
	await _tap_node(ui, "Choose_winter")
	await _tap_node(ui, "NavPeople")
	await _type_value(ui, "stone", "0")
	await _type_value(ui, "food", "10")
	await _type_value(ui, "wood", "6")
	await _tap_and_answer(ui, "Scenarios", false)
	await _seal_via_ui(ui)
	await _seal_via_ui(ui)
	io.fail_write = true
	await _seal_via_ui(ui)
	_check_has(_text(ui, "Objective"), "0/3", "failed December seal not counted")
	_check_has(_text(ui, "BannerTitle"), "December 1250 could not be saved", "failure names the month")
	_check(_disabled(ui, "Scenarios"), "recovery controls own the pending result")
	io.fail_write = false
	await _tap_node(ui, "RetryButton")
	_check_has(_text(ui, "Objective"), "1/3", "retry counts once")
	io.rename_then_fail = true
	await _seal_via_ui(ui)
	_check_has(_text(ui, "Objective"), "1/3", "uncertain seal not counted early")
	io.rename_then_fail = false
	io.fail_reads = false
	await _tap_node(ui, "ReconcileButton")
	_check_has(_text(ui, "Objective"), "2/3", "promotion confirmed once")
	io.fail_write = true
	await _tap_and_answer(ui, "RestartScenario", true)
	_check_has(_text(ui, "BannerTitle"), "Restart", "restart fault explained")
	io.fail_write = false
	await _tap_node(ui, "RetryButton")
	_check_eq(_text(ui, "HeaderMonth"), "Oct 1250", "restart retry opens October")
	await _unmount(ui)


func _debug_replays() -> void:
	var ui = await _launch(_fresh_dir("p6_debug"))
	await _tap_node(ui, "Choose_normal")
	await _tap_node(ui, "NavDebug")
	_check(_visible(ui, "SeasonReplayRun") and _visible(ui, "ReplayRun"), "both replays on Debug only")
	_check_has(_text(ui, "SaveStatus"), "calendar:", "technical calendar on Debug")
	await _tap_node(ui, "SeasonReplayRun")
	for i in 600:
		if not ui.get_season_replay_result().is_empty():
			break
		await _frames(1)
	await _frames(2)
	_check_has(_text(ui, "SeasonReplayStatus"), "MATCH (", "seasonal replay status")
	_check(ui.get_season_replay_result().get("ok", false), "seasonal replay ok")
	_check_eq(_finals(_controller(ui).get_directory()), 1, "replays never write a save")
	for i in 600:
		if not ui.get_replay_result().is_empty():
			break
		await _frames(1)
	if OS.is_debug_build():
		_check_has(_text(ui, "ReplayStatus"), "MATCH (bba281d0)", "P4 reference pin still validated")
	await _tap_node(ui, "NavOverview")
	_check(not _visible(ui, "SeasonReplayRun"), "no replay controls on Overview")
	await _unmount(ui)


func _layout(view: Vector2, scale: float, insets: Vector4) -> void:
	var ui = await _launch(_fresh_dir("p6_layout"), view, scale, insets)
	var safe := Rect2(insets.x * scale, insets.y * scale, view.x - (insets.x + insets.z) * scale, view.y - (insets.y + insets.w) * scale).grow(1)
	for button in ["Choose_normal", "Choose_winter", "Choose_legacy"]:
		_check(safe.encloses(_node(ui, button).get_global_rect()), "selector fits %s at %s" % [button, view])
	await _tap_node(ui, "Choose_winter")
	await _seal_exact(ui)
	for nav in ["NavProjects", "NavPeople", "NavEconomy", "NavDebug", "NavOverview"]:
		await _tap_node(ui, nav)
		_check_eq(_visible(ui, "SealButton"), nav == "NavOverview", "only Overview has seal")
		_check_eq(_visible(ui, "SeasonReplayRun"), nav == "NavDebug", "debug stays separate")
		for fixed in ["TopBar", "Scroll", "NavRail", "Scenarios", "SealBar"]:
			if _visible(ui, fixed):
				_check(safe.encloses(_node(ui, fixed).get_global_rect()), "%s %s safe at %s" % [nav, fixed, view])
		_check(_node(ui, "Pages").get_combined_minimum_size().x <= _scroll(ui).size.x + 1, "no horizontal clipping " + nav)
		if nav != "NavDebug":
			for control in _descendants(_node(ui, "Pages")):
				if control is Label and control.is_visible_in_tree():
					for word in ["sha256", "project_0", "generation", "fixture", "replay diagnostic", "seasonal replay", "ledger", "token", "season_index"]:
						_check(not control.text.to_lower().contains(word), "no debug leakage " + word)
	var report := _node(ui, "ReportText") as Control
	_scroll(ui).ensure_control_visible(report)
	await _frames(3)
	var point := _visible_point(ui, report)
	_check(_scroll(ui).get_global_rect().has_point(point), "report is visible before swipe")
	var start := _scroll(ui).scroll_vertical
	await _swipe(ui, point, Vector2(0, -18 * scale), 3, Vector2(0, -900 * scale))
	var after := _scroll(ui).scroll_vertical
	await _frames(7)
	_check(after > start and _scroll(ui).scroll_vertical > after, "report swipe coasts")
	await _tap_node(ui, "NavProjects")
	_check_eq(_scroll(ui).scroll_vertical, 0, "navigation stops momentum")
	await _unmount(ui)
