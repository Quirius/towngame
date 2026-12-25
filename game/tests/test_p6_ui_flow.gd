extends "res://tests/p4_ui_test_base.gd"
## Mount the configured P6 player scene with only the save location, storage
## and viewport injected. Same paired touch and emulated mouse stream as P4/P5.
const P6 := preload("res://app/p6_month_controller.gd")
const Climate := preload("res://domain/p6_climate.gd")
const RulesLabels := preload("res://domain/p4_rules.gd")
const P6_SCENE := "res://ui/p6_main.tscn"
const P5_SCENE := "res://ui/p5_main.tscn"

var _legacy_calls := 0
var _current_calls := 0


func _run() -> void:
	_suite = "test_p6_ui_flow"
	_check_eq(ProjectSettings.get_setting("application/run/main_scene"), "res://ui/p11_main.tscn", "player entry is P11; P6 retained")
	_check(ResourceLoader.exists(P6_SCENE), "P6 player scene retained")
	_check(ResourceLoader.exists("res://ui/p5_main.tscn"), "P5 player scene retained")
	await _play_normal()
	await _play_winter()
	await _faults()
	await _debug_replays()
	await _scene_roundtrip()
	await _layout(BASE, 1.0, Vector4.ZERO)
	await _layout(DESKTOP_16_9, 1.0, Vector4.ZERO)
	await _layout(POCO, POCO_SCALE, Vector4(48, 20, 60, 24))
	await _layout(BASE, 1.0, Vector4(48, 20, 60, 24))
	_finish()


func _on_legacy() -> void:
	_legacy_calls += 1


func _on_current() -> void:
	_current_calls += 1


func _launch(dir: String, view: Vector2 = BASE, scale: float = 1.0, insets: Vector4 = Vector4.ZERO, io: StorageIO = null):
	var viewport := SubViewport.new()
	viewport.size = Vector2i(view)
	root.add_child(viewport)
	var scene: PackedScene = load(P6_SCENE)
	var ui = scene.instantiate()
	ui.setup(null, _on_quit_requested, scale, insets)
	ui.save_root = dir
	ui.storage_io = io
	ui.legacy_handler = _on_legacy
	ui.current_handler = _on_current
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
	_check(not _visible(ui, "ReportOverlay") and not _visible(ui, "ConfirmOverlay"), "a seal never opens a popup")
	_check(not _disabled(ui, "LastMonth"), "Last month is enabled after a successful seal")
	_check(_node(ui, "MonthlyReport") == null and _node(ui, "ReportText") == null, "no inline report card")


## Opens the Last month popup by touch and returns its visible texts.
func _open_report(ui) -> String:
	await _tap_node(ui, "LastMonth")
	_check(_visible(ui, "ReportOverlay") and _visible(ui, "ReportDialog") and _visible(ui, "ReportClose"), "popup is visible")
	return _report_text(ui)


func _close_report(ui) -> void:
	await _tap_node(ui, "ReportClose")
	_check(not _visible(ui, "ReportOverlay"), "Close button closes the popup")


## Visible labels of the popup, top to bottom (what the player can read).
func _report_text(ui) -> String:
	var parts := PackedStringArray()
	var date := _node(ui, "ReportDate") as Label
	if date != null and date.is_visible_in_tree():
		parts.append(date.text)
	var body := _node(ui, "ReportBody")
	if body != null:
		for control in _descendants(body):
			if control is Label and control.is_visible_in_tree() and not (control as Label).text.is_empty():
				parts.append((control as Label).text)
	return "\n".join(parts)


func _delta_text(value: int) -> String:
	return "+%d" % value if value > 0 else str(value)


## The popup shows the committed saved outcome, not the current forecast: every
## figure is read back from the record, summary and last climate.
func _check_report(ui) -> String:
	var controller: P6 = ui.get_controller()
	var record: Dictionary = controller.get_last_outcome().record
	var summary := controller.get_last_summary()
	var climate := controller.get_last_climate()
	var shown := await _open_report(ui)
	_check_eq(_text(ui, "ReportDate"), Climate.date_label(climate) + " sealed", "popup names the sealed date")
	_check_has(_text(ui, "ReportSeason"), "%s  ·  %s weather" % [Climate.season_label(climate.season_index),
		Climate.SEVERITY_LABELS[climate.severity].to_lower()], "popup names the sealed weather")
	for title in ["Weather", "Stores", "Households", "Labor", "Projects"]:
		_check(_visible(ui, "Report%sTitle" % title), "grouped heading " + title)
	var icons := {}
	for resource in RESOURCES:
		var ledger: Dictionary = record.ledger[resource]
		var delta: int = ledger.closing - ledger.opening
		_check_eq(_text(ui, "ReportStock_%s_range" % resource), "%d → %d" % [ledger.opening, ledger.closing], "before → after " + resource)
		_check_eq(_text(ui, "ReportStock_%s_delta" % resource), _delta_text(delta), "change " + resource)
		_check_eq(_text(ui, "ReportStock_%s_label" % resource), RulesLabels.RESOURCE_LABELS[resource], "label " + resource)
		var delta_label := _node(ui, "ReportStock_%s_delta" % resource) as Label
		_check_eq(delta_label.theme_type_variation, "GainLabel" if delta > 0 else ("LossLabel" if delta < 0 else "MutedLabel"), "gain, loss or neutral colour " + resource)
		var row := _node(ui, "ReportStock_" + resource)
		icons[row.get_child(0).kind] = true
		_check_eq(row.get_child(3).kind, "up" if delta > 0 else ("down" if delta < 0 else "flat"), "direction icon, not only colour " + resource)
	_check_eq(icons.size(), RESOURCES.size(), "a distinct icon per resource")
	for need in ["food", "heating"]:
		var entry: Dictionary = record.needs[need]
		_check_eq(_text(ui, "ReportNeed_%s_amount" % need), "%d of %d %s" % [entry.supplied, entry.required, entry.resource], "supply " + need)
		_check_eq(_text(ui, "ReportNeed_%s_status" % need), "Met" if entry.unmet == 0 else "Short by %d %s" % [entry.unmet, entry.resource], "satisfaction " + need)
		_check_eq(_node(ui, "ReportNeed_" + need).get_child(3).kind,"check" if entry.unmet == 0 else "warn", "status icon " + need)
	_check_eq(_text(ui, "Report_people_range"), "%d → %d" % [summary.population.total, summary.migration.population_next.total], "people change")
	_check_eq(_text(ui, "Report_home_range"), "%d → %d" % [record.housing.units_before, record.housing.units_after], "home change")
	for job in ["food", "wood", "stone"]:
		_check_eq(_text(ui, "ReportJob_%s_text" % job), "%s %d" % [RulesLabels.JOB_LABELS[job], summary.workforce.assigned[job]], "labor total " + job)
	_check_eq(_text(ui, "ReportJob_projects_text"), "Projects %d" % summary.workforce.project_workers, "project workers")
	_check_eq(_text(ui, "ReportJob_idle_text"), "Idle %d" % summary.workforce.idle, "idle workers")
	var projects: Array = summary.projects.duplicate()
	if not summary.commission.is_empty():
		projects.append(summary.commission)
	if projects.is_empty():
		_check_has(_text(ui, "ReportProject_none_text"), "No projects", "no projects stated")
	for project in projects:
		_check_has(_text(ui, "ReportProject_%s_text" % project.label), project.label, "project row " + project.label)
	for word in ["sha256", "project_0", "generation", "fixture", "replay", "ledger", "token", "season_index", "{", "}"]:
		_check(not shown.to_lower().contains(word), "no technical text in the popup: " + word)
	await _close_report(ui)
	_check_eq(_node(ui, "ReportBody").get_child_count(), 0, "closed popup keeps no stale content")
	return shown


## Everything the popup must not allow while open, then the three ways to close it.
func _check_modal_guards(ui) -> void:
	var controller: P6 = ui.get_controller()
	var token := controller.get_seal_token()
	var tab: int = ui.current_tab()
	var plan := controller.get_plan_values()
	var forecast := controller.get_forecast().get_record() if controller.get_forecast() != null else {}
	_scroll(ui).ensure_control_visible(_node(ui, "LastMonth") as Control)
	await _frames(2)
	var scroll_before := _scroll(ui).scroll_vertical
	await _open_report(ui)
	_check(_disabled(ui, "LastMonth"), "Last month button is inert behind its own popup")
	# Touch on the Seal bar and the navigation rail behind the scrim.
	for behind in ["SealButton", "NavProjects", "NavDebug", "Scenarios", "RestartScenario"]:
		var control := _node(ui, behind) as Control
		if control != null and control.is_visible_in_tree():
			await _tap(ui, control.get_global_rect().get_center())
	_check_eq(controller.get_seal_token(), token, "touch behind the popup cannot Seal")
	_check_eq(ui.current_tab(), tab, "touch behind the popup cannot navigate")
	_check(_visible(ui, "ReportOverlay") and not _visible(ui, "ConfirmOverlay"), "popup stays open, no dialog behind it")
	# Keyboard with the focus outside the popup, and direct calls.
	var seal := _node(ui, "SealButton")
	if seal != null and seal.is_visible_in_tree():
		seal.grab_focus()
		await _key(ui, KEY_ENTER)
		seal.grab_focus()
		await _key(ui, KEY_SPACE)
	await _key(ui, KEY_TAB)
	ui._on_seal_pressed()
	ui.show_tab(1)
	ui._ask_switch()
	_check_eq(controller.get_seal_token(), token, "keyboard and direct calls cannot Seal")
	_check_eq(ui.current_tab(), tab, "keyboard and direct calls cannot navigate")
	_check(_visible(ui, "ReportOverlay") and not _visible(ui, "ScenarioSelector"), "popup still open, settlement still shown")
	await _close_report(ui)
	# Android Back closes only the popup.
	await _open_report(ui)
	ui.go_back()
	_check(not _visible(ui, "ReportOverlay") and not _visible(ui, "ScenarioSelector"), "Back closes the popup and stays in the settlement")
	_check_eq(ui.current_tab(), tab, "Back keeps the page")
	# Keyboard Escape closes it too.
	await _open_report(ui)
	await _key(ui, KEY_ESCAPE)
	_check(not _visible(ui, "ReportOverlay"), "Escape closes the popup")
	# Reading changed nothing.
	_check_eq(controller.get_seal_token(), token, "reading the report does not seal")
	_check_eq(controller.get_plan_values(), plan, "reading the report keeps the plan")
	_check_eq(ui.current_tab(), tab, "reading the report keeps the page")
	_check_eq(_scroll(ui).scroll_vertical, scroll_before, "reading the report keeps the page scroll")
	if controller.get_forecast() != null:
		_check_eq(controller.get_forecast().get_record(), forecast, "the forecast is not re-resolved")


## Touch momentum inside the popup, a fixed Close button and safe margins.
func _check_modal_scroll(ui, view: Vector2, scale: float, insets: Vector4, must_scroll: bool) -> void:
	var safe := Rect2(insets.x * scale, insets.y * scale, view.x - (insets.x + insets.z) * scale, view.y - (insets.y + insets.w) * scale).grow(1)
	await _open_report(ui)
	var dialog := (_node(ui, "ReportDialog") as Control).get_global_rect()
	_check(safe.encloses(dialog), "popup inside the safe area at %s" % view)
	var close := _node(ui, "ReportClose") as Control
	var close_rect := close.get_global_rect()
	_check(safe.encloses(close_rect) and dialog.encloses(close_rect), "Close inside the popup and the safe area at %s" % view)
	_check(close_rect.size.y >= 44.0 * scale - 1.0, "Close is a full touch target")
	var scroll := _node(ui, "ReportScroll") as ScrollContainer
	var bar := scroll.get_v_scroll_bar()
	var room := maxi(0, int(bar.max_value - bar.page))
	_check(room > 0 or not must_scroll, "the report needs scrolling at %s" % view)
	_check(dialog.encloses(scroll.get_global_rect()) and scroll.get_global_rect().end.y <= close_rect.position.y + 1.0, "scroller sits above the fixed Close")
	if room > 0:
		var point := scroll.get_global_rect().get_center()
		var page := _scroll(ui).scroll_vertical
		await _swipe(ui, point, Vector2(0, -18 * scale), 3, Vector2(0, -900 * scale))
		var after := scroll.scroll_vertical
		await _frames(7)
		_check(after > 0 and scroll.scroll_vertical > after, "report swipe coasts at %s" % view)
		_check_eq(close.get_global_rect(), close_rect, "Close stays fixed while the report scrolls")
		_check(_visible(ui, "ReportClose") and safe.encloses(close.get_global_rect()), "Close reachable after scrolling")
		_check_eq(_scroll(ui).scroll_vertical, page, "page scroller untouched by the report")
		# Wheel on desktop reaches the same scroller.
		var before := scroll.scroll_vertical
		await _wheel_down(ui, point)
		_check(scroll.scroll_vertical >= before, "wheel scrolls the report")
	await _close_report(ui)


func _ended(ui, success: bool) -> void:
	_check(ui.get_controller().is_terminal() and not ui.get_controller().can_seal(), "ended")
	for control in ["NavPeople", "NavProjects", "NavEconomy", "SealButton", "ForecastHeading", "OverviewColumns", "SeasonOutlook", "MonthlyReport"]:
		_check(not _visible(ui, control), "no next turn or plan controls " + control)
	for control in ["RestartScenario", "Scenarios", "LastMonth", "SeasonCard"]:
		_check(_visible(ui, control), "end offers " + control)
	_check(not _disabled(ui, "LastMonth"), "a terminal challenge can still view its report")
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
	_check(_node(ui, "Slot_legacy") == null, "the archive is not a third card")
	_check_eq(_text(ui, "Choose_legacy"), "Archive", "quiet Archive button")
	_check(_node(ui, "Choose_legacy").get("style") == "quiet", "Archive is quiet")
	_check(_node(ui, "Choose_legacy").size.x < _node(ui, "Choose_winter").size.x, "Archive is compact")
	await _tap_node(ui, "Choose_legacy")
	_check_eq(_legacy_calls, 1, "earlier settlements open through their own scene")
	# Since P7 this selector is archived and leads back to the current settlements.
	_check_eq(_text(ui, "ArchiveHeading"), "Seasonal archive", "P6 selector is named as an archive")
	await _tap_node(ui, "BackToCurrent")
	ui.go_back()
	_check_eq(_current_calls, 2, "button and Android Back return to the current settlements")
	_check_eq(_quit_calls, 0, "Back on the archived selector never quits")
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
	_check(_disabled(ui, "LastMonth") and not _visible(ui, "ReportOverlay"), "no report before the first seal")
	_check(_node(ui, "ScenarioCard").is_ancestor_of(_node(ui, "LastMonth")), "Last month lives in the existing scenario card")
	ui._open_report()
	_check_has(_report_text(ui), "No report available yet.", "an empty report says so")
	ui.go_back()
	_check(not _visible(ui, "ReportOverlay"), "empty popup closed by Back")
	await _seal_exact(ui)
	var report := await _check_report(ui)
	for field in ["March 1250 sealed", "Spring 1250", "normal weather", "Food", "+4", "Heating supply", "Met", "People", "40 →"]:
		_check_has(report, field, "Normal report " + field)
	_check_eq(_text(ui, "HeaderMonth"), "Apr 1250", "header advances to April")
	_check_has(_text(ui, "ForecastHeading"), "April 1250", "forecast is the next month, apart from the report")
	await _check_modal_guards(ui)
	_check_eq(await _open_report(ui), report, "reopened popup is the same report")
	await _close_report(ui)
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
	var normal := await _open_report(ui)
	await _close_report(ui)
	await _tap_node(ui, "Scenarios")
	await _tap_node(ui, "Choose_winter")
	_check(_disabled(ui, "LastMonth") and _node(ui, "ReportBody").get_child_count() == 0, "another slot shows no stale report")
	_check_eq(_text(ui, "HeaderMonth"), "Oct 1250", "challenge opens in October")
	_check_has(_text(ui, "SeasonOutlook"), "Winter 1250–51 outlook: Harsh", "harsh winter announced")
	_check_has(_text(ui, "Objective"), "0/3", "no winter month counted")
	_check_has(_text(ui, "Objective"), "Shortages before December do not end", "pre-winter rule explained")
	_check(_visible(ui, "ReserveWarning"), "autumn reserve check")
	_check(_disabled(ui, "LastMonth"), "opening has no invented report")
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
	var failed := await _check_report(ui)
	_check_has(failed, "December 1250 sealed", "failed month report")
	_check_has(failed, "Short by", "the shortage is stated in words")
	await _tap_and_answer(ui, "RestartScenario", true)
	_check_eq(_text(ui, "HeaderMonth"), "Oct 1250", "restart returns to October")
	_check(_disabled(ui, "LastMonth") and not _visible(ui, "ReportOverlay"), "restart clears the attempt view")
	_check_eq(_node(ui, "ReportBody").get_child_count(), 0, "no stale report after restart")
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
		var shown := await _check_report(ui)
		_check_has(shown, expected[i][0] + " sealed", "report " + expected[i][0])
		_check_has(_text(ui, "Objective"), "%d/3" % expected[i][1], "objective after " + expected[i][0])
		# The popup is the sealed month; the forecast beside it is the next one.
		_check(Climate.date_label(_controller(ui).get_last_climate()) != Climate.date_label(_controller(ui).get_climate()), "the popup is the sealed month, not the open one")
		_check_has(_text(ui, "ForecastHeading"), Climate.date_label(_controller(ui).get_climate()), "the forecast is the open month")
		if i == 0:
			await _open_report(ui)
			_check(_node(ui, "ReportChange_none") == null and _node(ui, "ReportChange_*") != null, "changed assignments are listed")
			_check_has(_report_text(ui), "→", "assignments show before and after")
			await _close_report(ui)
		if i == 1:
			_check_has(shown, "severe weather", "severe November in the report")
			_check_has(_text(ui, "ReserveWarning"), "Stores after this Seal: Food 32, Wood 14.", "exact December reserve check")
		if i == 2:
			await _unmount(ui)
			ui = await _launch(dir)
			await _tap_node(ui, "Choose_winter")
			_check(_node(ui, "ReportBody").get_child_count() == 0 and not _visible(ui, "ReportOverlay"), "nothing shown until asked after a cold start")
			_check(not _disabled(ui, "LastMonth"), "Last month is enabled after a cold reopen")
			_check_eq(await _open_report(ui), shown, "report after cold scene restart")
			await _close_report(ui)
	await _seal_exact(ui)
	_ended(ui, true)
	_check_eq(_text(ui, "HeaderMonth"), "Mar 1251", "header shows March 1251")
	var won := await _check_report(ui)
	_check_has(won, "February 1251 sealed", "the last sealed month")
	await _check_modal_guards(ui)
	await _unmount(ui)
	ui = await _launch(dir)
	await _tap_node(ui, "Choose_winter")
	_ended(ui, true)
	_check_eq(await _open_report(ui), won, "terminal report survives reopen")
	await _close_report(ui)
	await _tap_and_answer(ui, "RestartScenario", false)
	_ended(ui, true)
	await _tap_node(ui, "Scenarios")
	await _tap_node(ui, "Choose_normal")
	_check_eq(await _open_report(ui), normal, "Normal untouched by the challenge")
	await _close_report(ui)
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
	await _tap_node(ui, "NavOverview")
	_check(_node(ui, "MonthlyReport") == null, "no inline report card at %s" % view)
	_check(safe.encloses(_node(ui, "LastMonth").get_global_rect()), "Last month button safe at %s" % view)
	# Page momentum on the overview itself.
	await _frames(3)
	if view.y < 700.0:
		_check(_max_scroll(ui) > 0, "the overview scrolls at %s" % view)
	if _max_scroll(ui) > 0:
		_scroll(ui).scroll_vertical = 0
		await _frames(2)
		var start := _scroll(ui).scroll_vertical
		var point := _scroll(ui).get_global_rect().get_center()
		_check(_scroll(ui).get_global_rect().has_point(point), "page swipe starts inside visible scroller")
		await _swipe(ui, point, Vector2(0, -18 * scale), 3, Vector2(0, -900 * scale))
		var after := _scroll(ui).scroll_vertical
		await _frames(7)
		_check(after > start and _scroll(ui).scroll_vertical > after, "page swipe coasts at %s: %d -> %d -> %d / %d" % [view, start, after, _scroll(ui).scroll_vertical, _max_scroll(ui)])
	# The popup: safe margins, scroll momentum, fixed Close.
	await _check_modal_scroll(ui, view, scale, insets, view.y < 700.0)
	await _tap_node(ui, "NavProjects")
	_check_eq(_scroll(ui).scroll_vertical, 0, "navigation stops momentum")
	await _unmount(ui)


## Real SceneTree round trip: P6 selector -> Archive -> archived selector -> Back
## (button and Android Back) -> P6 selector, through actual scene changes. Opens no
## slot, so no save is read or written.
func _scene_roundtrip() -> void:
	for how in ["button", "android"]:
		change_scene_to_file(P6_SCENE)
		await _frames(4)
		var current := current_scene
		_check(current != null and current.scene_file_path == P6_SCENE, "P6 is the current scene (%s)" % how)
		_check(_visible(current, "ScenarioSelector") and _visible(current, "Choose_legacy"), "P6 selector offers the Archive")
		await _tap_current("Choose_legacy")
		await _frames(4)
		_check(current_scene != null and current_scene.scene_file_path == P5_SCENE, "Archive really changes to the P5 scene (%s)" % how)
		if current_scene == null or current_scene.scene_file_path != P5_SCENE:
			break
		_check(_visible(current_scene, "ScenarioSelector") and not _visible(current_scene, "SealButton"), "archive opens on its selector")
		_check_eq(_text(current_scene, "ArchiveHeading"), "Archived settlements", "archive is named")
		for key in ["normal", "heating", "construction"]:
			_check(_visible(current_scene, "Choose_" + key), "P5 slot still offered: " + key)
		_check(current_scene.get_controller() == null, "no archived slot is opened by navigating")
		if how == "button":
			await _tap_current("BackToCurrent")
		else:
			current_scene.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
		await _frames(4)
		_check(current_scene != null and current_scene.scene_file_path == P6_SCENE, "Back really returns to the P6 scene (%s)" % how)
		if current_scene != null and current_scene.scene_file_path == P6_SCENE:
			_check(_visible(current_scene, "ScenarioSelector") and _visible(current_scene, "Choose_winter"), "P6 selector is back")
			_check(current_scene.get_controller() == null, "returning opens no slot")
	if current_scene != null:
		current_scene.queue_free()
		await _frames(2)


## Finger tap on a control of the real root window (no SubViewport).
func _tap_current(node_name: String) -> void:
	var control := current_scene.find_child(node_name, true, false) as Control
	_check(control != null and control.is_visible_in_tree(), "%s is visible before a tap" % node_name)
	if control == null:
		return
	var point := root.get_final_transform() * control.get_global_rect().get_center()
	var touch := InputEventScreenTouch.new()
	touch.position = point
	touch.pressed = true
	root.push_input(touch)
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	motion.device = InputEvent.DEVICE_ID_EMULATION
	root.push_input(motion)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.button_mask = MOUSE_BUTTON_MASK_LEFT
	press.position = point
	press.global_position = point
	press.device = InputEvent.DEVICE_ID_EMULATION
	root.push_input(press)
	var lift := touch.duplicate() as InputEventScreenTouch
	lift.pressed = false
	root.push_input(lift)
	var release := press.duplicate() as InputEventMouseButton
	release.pressed = false
	release.button_mask = 0
	root.push_input(release)
	await _frames(2)
