extends "res://tests/p4_ui_test_base.gd"
## Mount the configured player scene, with only save location and viewport
## injected. Use the same paired touch and emulated mouse stream as P4.
const P5 := preload("res://app/p5_month_controller.gd")
## The retained P5 player scene (the default entry is P6 since that packet).
const P5_SCENE := "res://ui/p5_main.tscn"

var _current_calls := 0


func _run() -> void:
	_suite = "test_p5_ui_flow"
	_check(ResourceLoader.exists("res://ui/p4_main.tscn"), "P4 remains loadable")
	_check_eq(ProjectSettings.get_setting("application/run/main_scene"), "res://ui/p10_main.tscn", "player entry is P10; P5 retained")
	await _play_heating()
	await _play_construction()
	await _failure_and_restart()
	await _back_navigation()
	await _layout(BASE, 1.0, Vector4.ZERO)
	await _layout(DESKTOP_16_9, 1.0, Vector4.ZERO)
	await _layout(POCO, POCO_SCALE, Vector4(48, 20, 60, 24))
	await _layout(BASE, 1.0, Vector4(48, 20, 60, 24))
	_finish()


func _launch(dir: String, view: Vector2 = BASE, scale: float = 1.0, insets: Vector4 = Vector4.ZERO, io: StorageIO = null):
	var viewport := SubViewport.new()
	viewport.size = Vector2i(view)
	root.add_child(viewport)
	var scene: PackedScene = load(P5_SCENE)
	var ui = scene.instantiate()
	ui.setup(null, _on_quit_requested, scale, insets)
	ui.save_root = dir
	ui.storage_io = io
	ui.current_handler = _on_current
	viewport.add_child(ui)
	await _frames(4)
	_check(_visible(ui, "ScenarioSelector") and not _visible(ui, "SealButton"), "selector is the opening page")
	_check(ui.get_controller() == null, "selecting opens no save")
	_check_eq(_text(ui, "ArchiveHeading"), "Archived settlements", "selector is named as the archive")
	_check(_visible(ui, "BackToCurrent"), "archive offers a way back")
	return ui


func _on_current() -> void:
	_current_calls += 1


## Back to the current settlements: from the archive selector by button and by
## Android Back; inside a slot only through Scenarios and its unsaved confirmation.
func _back_navigation() -> void:
	var dir := _fresh_dir("p5_back")
	var ui = await _launch(dir)
	await _tap_node(ui, "BackToCurrent")
	_check_eq(_current_calls, 1, "back button leaves the archive")
	ui.go_back()
	_check_eq(_current_calls, 2, "Android Back on the archive selector leaves it")
	await _tap_node(ui, "Choose_heating")
	await _tap_node(ui, "NavPeople")
	var wood: int = _controller(ui).get_workforce_plan().jobs.wood
	await _type_value(ui, "wood", str(wood - 1 if wood > 0 else wood + 1))
	_check(not _controller(ui).pending_changes().is_empty(), "an unsaved plan exists")
	var files := _finals(dir + "/heating")
	ui.go_back()  # People -> Overview
	_check_eq(ui.current_tab(), 0, "Back leaves the tab first")
	ui.go_back()
	await _frames(3)  # let the newly visible confirmation settle its button layout
	_check(_visible(ui, "ConfirmOverlay") and not _visible(ui, "ScenarioSelector"), "unsaved plan is confirmed before leaving")
	_check_eq(_current_calls, 2, "no scene change from inside a slot")
	await _tap_node(ui, "ConfirmCancel")
	_check(_visible(ui, "SealButton"), "keep planning stays in the slot")
	await _tap_node(ui, "Scenarios")
	await _tap_node(ui, "ConfirmOk")
	_check(_visible(ui, "ScenarioSelector"), "confirmed leave shows the archive selector")
	_check_eq(_finals(dir + "/heating"), files, "navigation writes and deletes no save")
	_check_eq(_current_calls, 2, "still in the archive")
	ui.go_back()
	_check_eq(_current_calls, 3, "Back from the archive selector returns to current settlements")
	await _unmount(ui)


func _seal_exact(ui) -> void:
	var controller: P5 = ui.get_controller()
	var forecast := controller.get_forecast().get_record()
	var token := controller.get_seal_token()
	_check(await _seal_via_ui(ui), "Overview seal enabled")
	_check_eq(controller.get_seal_token(), token + 1, "one tap advances only once")
	_check_eq(controller.get_last_outcome().get("record"), forecast, "all forecast fields equal saved record")
	_check(_visible(ui, "MonthlyReport") and not _visible(ui, "ConfirmOverlay"), "non-blocking report")
	_check_has(_text(ui, "ReportText"), "Month %d saved" % forecast.opening.month, "report for sealed month")


func _ended(ui, success: bool) -> void:
	_check(ui.get_controller().is_terminal() and not ui.get_controller().can_seal(), "ended")
	for control in ["NavPeople", "NavProjects", "NavEconomy", "SealButton", "ForecastHeading", "OverviewColumns"]:
		_check(not _visible(ui, control), "no next turn or plan controls " + control)
	for control in ["RestartScenario", "Scenarios", "MonthlyReport"]:
		_check(_visible(ui, control), "end offers " + control)
	if success:
		_check_has(_text(ui, "ScenarioTitle"), "Challenge complete", "achievement")
	else:
		_check_has(_text(ui, "Objective"), "Restart", "impossible attempt explained")
	var token: int = ui.get_controller().get_seal_token()
	ui.show_tab(2)
	ui._on_seal_pressed()
	_check_eq(ui.current_tab(), 0, "ended challenge stays on overview")
	_check_eq(ui.get_controller().get_seal_token(), token, "terminal callback rejected")


func _play_heating() -> void:
	var dir := _fresh_dir("p5_heating")
	var ui = await _launch(dir)
	await _tap_node(ui, "Choose_normal")
	_check_eq(_controller(ui).get_baseline().to_opening(), StateScript.make_fixture().to_opening(), "P4 starting values")
	_check_eq(_controller(ui).get_forecast().get_closing_stocks(), {"food":64, "wood":30, "stone":24, "coin":43}, "Normal unchanged")
	await _seal_exact(ui)
	var normal := _text(ui, "ReportText")
	for field in ["Food +4", "Heating 4/4", "People 40", "Homes 10", "Labor", "idle 7"]:
		_check_has(normal, field, "Normal report " + field)
	await _tap_node(ui, "Scenarios")
	await _tap_node(ui, "Choose_heating")
	var warnings := _lines(ui, "WarningsList")
	for field in ["Heating short by 4 wood", "Farm #1 stalled", "Short 4 wood", "People", "Projects"]:
		_check_has(warnings, field, "heating warning " + field)
	_check_eq(_controller(ui).get_forecast().get_record().needs.heating.unmet, 4, "actual heating shortage")
	_check_eq(_controller(ui).get_projects()[0].forecast.status, "stalled", "real stalled Farm")
	_check(not _visible(ui, "MonthlyReport"), "opening has no invented report")
	await _seal_exact(ui)
	_check_has(_text(ui, "ReportText"), "Heating 0/4", "shortage outcome")
	_check_has(_text(ui, "ReportText"), "stalled", "stall recorded")
	await _tap_node(ui, "NavPeople")
	await _type_value(ui, "wood", "8")
	await _tap_node(ui, "NavOverview")
	_check_has(_text(ui, "Objective"), "0/3", "forecast alone does not count")
	_check_has(_text(ui, "ReportText"), "Heating 0/4", "new plan does not alter report")
	for i in 3:
		await _seal_exact(ui)
		if i == 0:
			_check_has(_text(ui, "ReportText"), "Reassigned", "labor change")
			_check_has(_text(ui, "Objective"), "1/3", "one month recovered")
			var report := _text(ui, "ReportText")
			await _unmount(ui)
			ui = await _launch(dir)
			await _tap_node(ui, "Choose_heating")
			_check_eq(_text(ui, "ReportText"), report, "report after cold scene restart")
	_ended(ui, true)
	var won := _text(ui, "ReportText")
	await _unmount(ui)
	ui = await _launch(dir)
	await _tap_node(ui, "Choose_heating")
	_ended(ui, true)
	_check_eq(_text(ui, "ReportText"), won, "terminal report survives reopen")
	await _tap_and_answer(ui, "RestartScenario", false)
	_ended(ui, true)
	await _tap_and_answer(ui, "RestartScenario", true)
	_check(_visible(ui, "SealButton") and not _visible(ui, "MonthlyReport"), "restart wipes attempt view")
	_check_has(_text(ui, "Objective"), "0/3", "fresh streak")
	await _tap_node(ui, "Scenarios")
	await _tap_node(ui, "Choose_normal")
	_check_eq(_text(ui, "ReportText"), normal, "Normal preserved after challenge restart")
	await _unmount(ui)


func _play_construction() -> void:
	var dir := _fresh_dir("p5_construction")
	var ui = await _launch(dir)
	await _tap_node(ui, "Choose_construction")
	for name in ["Farm #1", "Quarry #2"]:
		_check_has(_lines(ui, "WarningsList"), name + " stalled", "unfunded " + name)
	_check_eq(_controller(ui).get_workforce_plan().unassigned, 0, "labor fully allocated")
	await _seal_exact(ui)
	await _tap_node(ui, "NavPeople")
	await _type_value(ui, "stone", "0")
	await _type_value(ui, "wood", "7")
	await _seal_exact(ui)
	_check_has(_text(ui, "ReportText"), "4/8", "Farm progress")
	_check_has(_text(ui, "ReportText"), "5/10", "Quarry progress")
	await _seal_exact(ui)
	_ended(ui, true)
	_check_has(_text(ui, "ReportText"), "released 9", "worker release")
	await _unmount(ui)
	ui = await _launch(dir)
	await _tap_node(ui, "Choose_construction")
	_ended(ui, true)
	await _tap_and_answer(ui, "RestartScenario", true)
	await _tap_node(ui, "NavPeople")
	await _type_value(ui, "wood", "0")
	await _tap_node(ui, "NavOverview")
	_check_has(_text(ui, "Objective"), "hardship ends", "pre-seal hardship warning")
	await _seal_exact(ui)
	_ended(ui, false)
	_check_has(_text(ui, "Objective"), "hardship", "unwinnable after hardship")
	await _tap_and_answer(ui, "RestartScenario", true)
	await _tap_node(ui, "NavProjects")
	await _tap_and_answer(ui, "Cancel_" + P2, true)
	await _tap_node(ui, "NavOverview")
	_check_has(_text(ui, "Objective"), "cancellation ends", "pre-seal cancellation warning")
	await _seal_exact(ui)
	_ended(ui, false)
	_check_has(_text(ui, "Objective"), "cancelled", "unwinnable after cancellation")
	await _unmount(ui)


func _failure_and_restart() -> void:
	var io := FaultIOScript.new()
	var ui = await _launch(_fresh_dir("p5_fault"), BASE, 1, Vector4.ZERO, io)
	await _tap_node(ui, "Choose_heating")
	await _tap_node(ui, "NavPeople")
	await _type_value(ui, "wood", "8")
	await _tap_and_answer(ui, "Scenarios", false)
	io.fail_write = true
	await _seal_via_ui(ui)
	_check_has(_text(ui, "Objective"), "0/3", "failed seal not counted")
	_check(not _visible(ui, "MonthlyReport") and _disabled(ui, "Scenarios"), "recovery controls own pending result")
	io.fail_write = false
	await _tap_node(ui, "RetryButton")
	_check_has(_text(ui, "Objective"), "1/3", "retry once")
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
	_check_has(_text(ui, "Objective"), "0/3", "restart retry resets streak")
	await _unmount(ui)


func _layout(view: Vector2, scale: float, insets: Vector4) -> void:
	var ui = await _launch(_fresh_dir("p5_layout"), view, scale, insets)
	var safe := Rect2(insets.x * scale, insets.y * scale, view.x - (insets.x + insets.z) * scale, view.y - (insets.y + insets.w) * scale).grow(1)
	for button in ["Choose_normal", "Choose_heating", "Choose_construction", "BackToCurrent"]:
		_check(safe.encloses(_node(ui, button).get_global_rect()), "selector fits " + button)
	await _tap_node(ui, "Choose_heating")
	await _seal_exact(ui)
	for nav in ["NavProjects", "NavPeople", "NavEconomy", "NavDebug", "NavOverview"]:
		await _tap_node(ui, nav)
		_check_eq(_visible(ui, "SealButton"), nav == "NavOverview", "only Overview has seal")
		_check_eq(_visible(ui, "ReplayRun"), nav == "NavDebug", "debug stays separate")
		for fixed in ["TopBar", "Scroll", "NavRail", "Scenarios", "SealBar"]:
			if _visible(ui, fixed):
				_check(safe.encloses(_node(ui, fixed).get_global_rect()), "%s %s safe at %s" % [nav, fixed, view])
		_check(_node(ui, "Pages").get_combined_minimum_size().x <= _scroll(ui).size.x + 1, "no horizontal clipping " + nav)
		if nav != "NavDebug":
			for control in _descendants(_node(ui, "Pages")):
				if control is Label and control.is_visible_in_tree():
					for word in ["sha256", "project_0", "generation", "fixture", "replay diagnostic", "ledger", "token"]:
						_check(not control.text.to_lower().contains(word), "no debug leakage " + word)
	var point := _visible_point(ui, _node(ui, "ReportText"))
	await _swipe(ui, point, Vector2(0, -18 * scale), 3, Vector2(0, -900 * scale))
	var after := _scroll(ui).scroll_vertical
	await _frames(7)
	_check(after > 0 and _scroll(ui).scroll_vertical > after, "report swipe coasts")
	await _tap_node(ui, "NavProjects")
	_check_eq(_scroll(ui).scroll_vertical, 0, "navigation stops momentum")
	await _unmount(ui)
