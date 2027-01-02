extends "res://tests/p4_ui_test_base.gd"
## Headless UI flow tests for ui/p4_main.tscn (retained scene) over a real
## P4MonthController.
##
##   godot --headless --path . --script res://tests/test_p4_ui_flow.gd
##
## Scope: project settings and isolation, default view (fixture start has no
## projects, no debug data in player pages), five-tab navigation and Seal placement,
## planning a project (action point reserved, not spent; no double reservation),
## exact forecast vs actual Seal, blocked commission (eligible at the opening but
## not payable at its turn), partial / stalled work, pause, planned cancel with
## Keep project and Undo, the per-month override with hardship, completion with
## next-month capacity, shared-workforce limits across People and Projects, cold
## reopen, save-failure recovery, long project list and the Debug page / replay
## diagnostic. Touch, scroll and layout are in tests/test_p4_ui_touch.gd. Taps are
## ScreenTouch + paired emulated mouse events pushed through a SubViewport (see
## p4_ui_test_base.gd).
##
## Hand-derived numbers (P4Rules on the fixture; production food 16, wood 8, stone 2,
## coin +3; needs food 12, heating 4 wood; housing 1 unit = wood 4, stone 2, 3 idle):
##   fixture, no changes:   food 64, wood 30, stone 24, coin 43, 3 newcomers
##   + Farm, 2 workers:     upfront coin 10 stone 2 wood 6 after housing, 2 work units
##                          (2 wood): wood 22, stone 22, coin 33
##   + Farm, 4 high:        wood 20, completes in month 2 (+6 food places in month 3)
##   "short" start (coin 10, stone 2, wood 6, wood job 0): Farm is eligible at the
##                          opening but blocked at its turn (2 wood left), Quarry
##                          needs 2 more coin
##   "W12" start (wood 12, wood job 0): high Farm with 4 workers pays upfront, then
##                          only 2 of 4 work units; normal/low Farm is blocked; with
##                          the override heating is short 2
## Exit code 0 when every check passes, 1 otherwise.

const P1StoreScript := preload("res://persistence/generation_store.gd")
const P2ControllerScript := preload("res://app/p2_month_controller.gd")
const P3ControllerScript := preload("res://app/p3_month_controller.gd")
const MainUiScript := preload("res://ui/p4_main_ui.gd")
const ReplayDiagnosticScript := preload("res://app/p4_replay_diagnostic.gd")

const SHORT_START := {"coin": 10, "food": 60, "stone": 2, "wood": 6}
const W12_START := {"coin": 40, "food": 60, "stone": 24, "wood": 12}
const NO_WOOD_JOB := {"food": 8, "stone": 2, "wood": 0}
const PLAYER_PAGES := ["OverviewPage", "PeoplePage", "ProjectsPage", "EconomyPage"]
const BANNED := ["sha256", "hash", "match", "token", "generation", "ledger", "fixture", "directory", "project_0",
	"commission", "_workers", "background_", "upfront", "json", "debug"]


func _run() -> void:
	_suite = "test_p4_ui_flow"
	_test_project_settings()
	await _test_default_view(BASE, 1.0)
	await _test_default_view(POCO, POCO_SCALE)
	await _test_default_view(DESKTOP_16_9, 1.0)
	await _test_navigation_and_seal_location()
	await _test_plan_project_and_seal()
	await _test_blocked_commission()
	await _test_partial_stalled_pause_cancel_restore()
	await _test_override_and_hardship()
	await _test_completion_and_capacity()
	await _test_shared_workforce_limits()
	await _test_save_failure()
	await _test_reconcile_and_failed_closed()
	await _test_long_project_list()
	await _test_debug_page()
	await _test_isolation_and_diagnostic()
	_finish()


# --- Helpers ----------------------------------------------------------------------------

func _closing(ui) -> Dictionary:
	return _controller(ui).get_forecast().get_closing_stocks()


func _header_stocks(ui) -> Array:
	var out := []
	for r in RESOURCES:
		out.append(_text(ui, "HeaderRes_" + r))
	return out


## Every visible label of the player pages is free of technical words.
func _check_player_text(ui, tag: String) -> void:
	for page in PLAYER_PAGES:
		for node in _descendants(_node(ui, page)):
			if node is Label and (node as Label).is_visible_in_tree():
				var text := (node as Label).text.to_lower()
				for word in BANNED:
					_check(not text.contains(word), "%s/%s: no technical word '%s' in '%s'" % [tag, page, word, (node as Label).text])
	for node_name in ["ReplayRun", "RawToggle", "RawLabel", "ScrollEnd", "ScrollTop", "SaveStatus", "ReplayStatus"]:
		_check(not _visible(ui, node_name), "%s: debug control %s hidden on player pages" % [tag, node_name])


# --- Tests ----------------------------------------------------------------------------

func _test_project_settings() -> void:
	_check_eq(ProjectSettings.get_setting("application/run/main_scene"), "res://ui/p21_main.tscn", "main scene is P21")
	_check(ResourceLoader.exists("res://ui/p12_main.tscn"), "P12 scene retained and loadable")
	_check(ResourceLoader.exists("res://ui/p11_main.tscn"), "P11 scene retained and loadable")
	_check_eq(ProjectSettings.get_setting("application/config/name"), "TownGame", "app title unchanged")
	_check_eq(ProjectSettings.get_setting("display/window/handheld/orientation"), 0, "landscape orientation (0)")
	_check_eq(ProjectSettings.get_setting("display/window/stretch/mode"), "canvas_items", "canvas_items stretch")
	_check_eq(ProjectSettings.get_setting("display/window/stretch/aspect"), "expand", "expand aspect")
	_check_eq(ProjectSettings.get_setting("display/window/size/viewport_width"), 1280, "base width")
	_check_eq(ProjectSettings.get_setting("display/window/size/viewport_height"), 590, "base height")
	for scene in ["res://ui/main.tscn", "res://ui/p2_main.tscn", "res://ui/p3_main.tscn"]:
		_check(ResourceLoader.exists(scene), "legacy scene retained: " + scene)
	_check(FileAccess.get_file_as_string("res://export_presets.cfg").contains("package/unique_name=\"com.towngame.game\""), "package identity unchanged")
	_check_eq(ControllerScript.DEFAULT_DIRECTORY, "user://towngame/p4_active_run", "P4 data path")
	for other in [P1StoreScript.DEFAULT_DIRECTORY, P2ControllerScript.DEFAULT_DIRECTORY, P3ControllerScript.DEFAULT_DIRECTORY]:
		_check(not ControllerScript.is_allowed_directory(other), "older save directory refused: " + other)


func _test_default_view(view: Vector2, ui_scale: float) -> void:
	var tag := "%dx%d@%s" % [int(view.x), int(view.y), str(ui_scale)]
	var dir := _fresh_dir("default_%d" % int(view.x))
	var ui = await _mount(dir, null, view, ui_scale)
	var baseline := _controller(ui).get_baseline()
	_check(baseline.projects.is_empty() and baseline.buildings["farm"] == 0 and baseline.buildings["quarry"] == 0 and baseline.next_project_seq == 1,
		tag + ": fixture start has no projects and no buildings")
	_check(not ui.is_narrow_layout() and not ui.is_compact_layout(), tag + ": wide, non-compact landscape layout")
	_check_eq(_text(ui, "HeaderMonth"), "1", tag + ": header month")
	_check_eq(_text(ui, "HeaderPeople"), "40", tag + ": header population")
	_check_eq(_header_stocks(ui), ["60", "30", "24", "40"], tag + ": four committed counters")
	_check(_text(ui, "HeaderSaved").contains("Saved"), tag + ": header labelled as saved stock")
	_check_eq([_text(ui, "HeaderAPCaption"), _text(ui, "HeaderAP")], ["Action point", "Free"], tag + ": action point chip")
	_check(_text(ui, "ProjectedBadge").contains("PROJECTED"), tag + ": forecast labelled projected")

	_check_eq(_text(ui, "SnapPeople"), "40 (24 adults)", tag + ": population snapshot")
	_check_eq(_text(ui, "SnapHomes"), "10 homes, room for 40", tag + ": housing snapshot")
	_check_has(_text(ui, "HousingStatus"), "4 places spare, 1 new home planned", tag + ": housing status")
	_check_eq(_text(ui, "WorkLegend"), "Food 8, Wood 4, Stone 2, Projects 0, Homes 3, Idle 7", tag + ": workforce split")
	_check_eq([_text(ui, "NeedValue_food"), _text(ui, "NeedValue_heating")], ["12, met", "4, met"], tag + ": needs met")
	_check_eq([_text(ui, "ProjAfter_food"), _text(ui, "Delta_food")], ["64", "+4"], tag + ": food projection")
	_check_eq([_text(ui, "ProjAfter_wood"), _text(ui, "Delta_wood")], ["30", "0"], tag + ": wood projection")
	_check_eq([_text(ui, "ProjAfter_stone"), _text(ui, "Delta_stone")], ["24", "0"], tag + ": stone projection")
	_check_eq([_text(ui, "ProjAfter_coin"), _text(ui, "Delta_coin")], ["43", "+3"], tag + ": coin projection")
	_check_has(_text(ui, "MigrationLabel"), "3 newcomers", tag + ": next-month migration")
	_check_has(_text(ui, "OvAP"), "Action point free", tag + ": overview action point")
	_check_eq(_text(ui, "OvProjects"), "No projects under way", tag + ": no projects yet")
	_check(_visible(ui, "OvCost_none") and not _visible(ui, "OvCost_chip_wood"), tag + ": no project costs")
	_check_eq(_lines(ui, "EventsList"), "", tag + ": no project events")
	_check(not _visible(ui, "WarningsCard"), tag + ": no warnings in the healthy start")
	_check(not _visible(ui, "LastMonthCard"), tag + ": no last month yet")
	_check(_visible(ui, "SealButton") and _text(ui, "SealButton") == "Seal Month 1", tag + ": Seal Month 1 on Overview")
	_check(not _visible(ui, "StatusBanner"), tag + ": no status banner when healthy")
	_check_player_text(ui, tag + "/overview")

	await _tap_node(ui, "NavProjects")
	_check_eq(_text(ui, "APStatus"), "1 free", tag + ": one free action point")
	_check(_visible(ui, "EmptyProjects") and not _visible(ui, "NewProjectCard"), tag + ": no projects, nothing planned")
	_check(not _disabled(ui, "Plan_farm") and not _disabled(ui, "Plan_quarry"), tag + ": both kinds can be planned")
	_check(not _visible(ui, "OptionReason_farm") and not _visible(ui, "OptionReason_quarry"), tag + ": no blocking reasons")
	_check_eq(_text(ui, "Building_farm"), "Farms: 0 built, +0 food job places", tag + ": no farms")
	_check_eq(_text(ui, "CapacityNote"), "Job places now: Food 30, Wood 40, Stone 30", tag + ": job places")
	_check_eq([_text(ui, "OptionUp_farm_coin"), _text(ui, "OptionUp_farm_stone"), _text(ui, "OptionUp_farm_wood")], ["10", "2", "6"], tag + ": farm upfront bundle")
	_check(not _visible(ui, "OptionUp_farm_chip_food"), tag + ": zero costs hidden")
	_check_eq(_text(ui, "OptionUnit_farm_wood"), "1", tag + ": farm cost per work unit")
	_check_eq(_text(ui, "OptionWork_farm"), "8 work units, up to 4 workers", tag + ": farm work and max workers")
	_check_eq(_text(ui, "OptionBonus_farm"), "+6 food job places when finished", tag + ": farm capacity reward")
	_check_eq([_text(ui, "OptionUp_quarry_coin"), _text(ui, "OptionUp_quarry_wood"), _text(ui, "OptionUnit_quarry_food"), _text(ui, "OptionUnit_quarry_wood")],
		["12", "4", "1", "1"], tag + ": quarry costs")
	_check_eq(_text(ui, "OptionWork_quarry"), "10 work units, up to 5 workers", tag + ": quarry work")
	_check_player_text(ui, tag + "/projects")
	for nav in ["NavPeople", "NavEconomy"]:
		await _tap_node(ui, nav)
		_check_player_text(ui, "%s/%s" % [tag, nav])

	for node_name in ["TopBar", "NavRail", "Scroll"]:
		_check(_on_screen((_node(ui, node_name) as Control).get_global_rect(), view), "%s: %s inside the viewport" % [tag, node_name])
	var header_number := _node(ui, "HeaderRes_food") as Label
	_check(header_number.get_theme_font_size("font_size") >= int(round(26 * ui_scale)), tag + ": strong numeric hierarchy in the header")
	for node_name in ["NavOverview", "NavPeople", "NavProjects", "NavEconomy", "NavDebug"]:
		var control := _node(ui, node_name) as Control
		_check(control.size.y / ui_scale >= 44.0 and control.size.x / ui_scale >= 44.0, "%s: %s touch target >= 44 logical px" % [tag, node_name])
	_check_eq(_finals(dir), 1, tag + ": only the initial generation saved")
	await _unmount(ui)


func _test_navigation_and_seal_location() -> void:
	var dir := _fresh_dir("navigation")
	var ui = await _mount(dir)
	_check_eq(ui.find_children("SealButton", "", true, false).size(), 1, "exactly one Seal control exists")
	var tabs := {"NavPeople": "PeoplePage", "NavProjects": "ProjectsPage", "NavEconomy": "EconomyPage", "NavDebug": "DebugPage", "NavOverview": "OverviewPage"}
	var pages := ["OverviewPage", "PeoplePage", "ProjectsPage", "EconomyPage", "DebugPage"]
	for nav in tabs:
		await _tap_node(ui, nav)
		for page in pages:
			_check_eq(_visible(ui, page), page == tabs[nav], "%s shows only %s (%s)" % [nav, tabs[nav], page])
		_check_eq(_visible(ui, "SealButton"), nav == "NavOverview", "Seal visible only on Overview (%s)" % nav)
		_check_eq(_node(ui, nav).get("style"), "nav_active", nav + " marked active")
		_check_eq(_text(ui, "HeaderMonth"), "1", "header stays committed on " + nav)
	_check_eq(_node(ui, "NavDebug").get("style"), "quiet", "Debug is quiet when inactive")
	await _tap_node(ui, "OvManage")
	_check_eq(ui.current_tab(), 2, "Manage projects opens the Projects tab")
	await _tap_node(ui, "NavPeople")
	await _tap_node(ui, "PeopleOpenProjects")
	_check_eq(ui.current_tab(), 2, "People links to Projects")
	ui.go_back()
	await _frames(2)
	_check_eq(ui.current_tab(), 0, "back from a tab returns to Overview")
	ui.go_back()
	await _frames(2)
	_check_eq(_quit_calls, 1, "back on a clean Overview closes (no unsealed work to warn about)")
	await _unmount(ui)


## Planning reserves the action point; nothing is paid or created until Seal; the
## forecast shown is what Seal produces; Seal is once only; cold reopen keeps it.
func _test_plan_project_and_seal() -> void:
	var dir := _fresh_dir("plan_seal")
	var ui = await _mount(dir)
	await _tap_node(ui, "NavProjects")
	await _tap_node(ui, "Plan_farm")
	var pending: Dictionary = _controller(ui).get_pending_commission()
	_check_eq([pending.get("kind", ""), pending.get("workers", -1), pending.get("priority", "")], ["farm", 0, "normal"], "Plan Farm: one pending project, 0 workers, normal")
	_check_eq([_text(ui, "HeaderAP"), _text(ui, "APStatus")], ["Reserved", "Reserved"], "action point reserved in header and Projects")
	_check_has(_text(ui, "APNote"), "used when you seal and it starts", "reservation explained")
	_check(_visible(ui, "NewProjectCard") and _text(ui, "Title_new") == "New Farm" and _text(ui, "PlannedBadge").contains("NOT STARTED"), "planned project card, separate from committed projects")
	_check(_visible(ui, "EmptyProjects"), "still no committed project")
	_check_eq(_text(ui, "Plan_farm"), "Planned", "farm option marked planned")
	_check(_disabled(ui, "Plan_farm") and _disabled(ui, "Plan_quarry"), "no second plan while the action point is reserved")
	_check_has(_text(ui, "OptionReason_quarry"), "reserved for New Farm", "why quarry cannot be planned")
	var plan_before := _plan(ui)
	await _tap_node(ui, "Plan_quarry")
	await _tap_node(ui, "Plan_farm")
	_check_eq(_plan(ui), plan_before, "taps on disabled plan buttons change nothing (no double reservation)")
	_check_eq(_controller(ui).get_action_points()["reserved"], 1, "exactly one action point reserved")
	_check_eq(_header_stocks(ui), ["60", "30", "24", "40"], "nothing is paid while planning")
	_check_eq([_text(ui, "Upfront_new_coin"), _text(ui, "Upfront_new_stone"), _text(ui, "Upfront_new_wood")], ["10", "2", "6"], "upfront bundle paid at Seal")
	_check_eq(_text(ui, "StatusText_new"), "Starts at Seal: paused", "0 workers: starts but does no work")

	await _type_value(ui, "new", "2")
	_check_eq(_plan(ui)["commission_workers"], 2, "typed 2 workers for the new project")
	_check_eq(_text(ui, "ProgressText_new"), "0 of 8 units, 2 after Seal", "progress now and after Seal")
	_check_eq(_text(ui, "StatusText_new"), "Starts at Seal: working", "funded and working")
	_check_eq(_text(ui, "Work_new"), "2 work units funded at Seal.", "whole work units funded")
	_check_eq([_text(ui, "Paid_new_coin"), _text(ui, "Paid_new_stone"), _text(ui, "Paid_new_wood")], ["10", "2", "8"], "paid this month: upfront + work")
	_check_eq(_text(ui, "Remaining_new_wood"), "6", "still needed to finish")
	_check_eq(_text(ui, "Bonus_new"), "When finished: +6 food job places", "capacity reward")
	await _tap_node(ui, "Prio_new_high")
	_check_eq(_plan(ui)["commission_priority"], "high", "priority High")
	await _tap_node(ui, "Prio_new_normal")
	_check_eq(_plan(ui)["commission_priority"], "normal", "priority Normal again")

	await _tap_node(ui, "NavPeople")
	_check_eq([_text(ui, "Pool_jobs"), _text(ui, "Pool_projects"), _text(ui, "Pool_free")], ["14", "2", "8"], "shared adults: jobs, projects, free")
	_check_has(_lines(ui, "PeopleProjectsList"), "New Farm (planned): 2 workers", "planned project workers listed on People")
	_check_has(_text(ui, "PeopleWorkLegend"), "2 on projects", "projected project workers")

	await _tap_node(ui, "NavOverview")
	var closing := _closing(ui)
	_check_eq([closing["food"], closing["wood"], closing["stone"], closing["coin"]], [64, 22, 22, 33], "hand-derived forecast closing")
	for r in RESOURCES:
		_check_eq(_text(ui, "ProjAfter_" + r), str(closing[r]), "overview projection of %s equals the exact forecast" % r)
	_check_has(_text(ui, "OvAP"), "reserved for New Farm", "overview action point")
	_check_has(_lines(ui, "EventsList"), "Farm #1 starts this month; 10 coin, 2 stone, 6 wood paid up front (one action point).", "start event")
	_check_has(_text(ui, "SealHint"), "New Farm starts (uses the action point)", "seal hint names the start")
	_check_eq([_text(ui, "OvCost_coin"), _text(ui, "OvCost_stone"), _text(ui, "OvCost_wood")], ["10", "2", "8"], "project costs this month")
	_check_eq(_header_stocks(ui), ["60", "30", "24", "40"], "header stays committed")

	await _tap_node(ui, "NavEconomy")
	_check_eq([_text(ui, "Eco_wood_house"), _text(ui, "Eco_wood_homes"), _text(ui, "Eco_wood_projects"), _text(ui, "Eco_wood_net")], ["-4", "-4", "-8", "-8"], "wood flows: households, homes, projects")
	_check_eq([_text(ui, "Eco_wood_prod"), _text(ui, "Eco_coin_inflow"), _text(ui, "Eco_coin_projects")], ["+8", "+3", "-10"], "production and background unchanged")
	_check_eq([_text(ui, "CostUpfront_wood"), _text(ui, "CostWork_wood"), _text(ui, "CostUpfront_coin")], ["6", "2", "10"], "upfront and work costs apart")
	_check_has(_lines(ui, "CostList"), "Farm #1:", "per-project costs")
	_check(not _visible(ui, "EcoOverrideCard"), "no override card without an override")

	# Cancelling the plan returns the action point and the workers; Undo brings it back.
	await _tap_node(ui, "NavProjects")
	await _tap_node(ui, "Cancel_new")
	_check(_controller(ui).get_pending_commission().is_empty(), "plan cancelled")
	_check_eq([_text(ui, "HeaderAP"), _text(ui, "APStatus")], ["Free", "1 free"], "action point back")
	_check(not _visible(ui, "NewProjectCard"), "planned card gone")
	_check_eq(_controller(ui).get_workforce_plan()["unassigned"], 10, "its workers are free again")
	_check_eq(_controller(ui).pending_changes().size(), 0, "nothing left to seal from the plan")
	await _tap_node(ui, "ProjectsUndo")
	_check_eq([_controller(ui).get_pending_commission().get("kind", ""), _plan(ui)["commission_workers"]], ["farm", 2], "Undo restores the plan with its workers")

	# Seal: forecast == result, one project, the action point used once.
	await _tap_node(ui, "NavOverview")
	var old_token: int = _controller(ui).get_seal_token()
	var enabled: bool = await _tap_node(ui, "SealButton")
	_check(enabled, "Seal enabled")
	_check_eq(_text(ui, "HeaderMonth"), "2", "month 2 after Seal")
	for r in RESOURCES:
		_check_eq(_text(ui, "HeaderRes_" + r), str(closing[r]), "header equals the forecast of " + r)
	_check_has(_text(ui, "NoticeLabel"), "Month 1 sealed and saved. Farm #1 started; the action point was used.", "seal notice")
	_check_eq(_text(ui, "HeaderAP"), "Free", "a fresh action point in month 2")
	var b := _controller(ui).get_baseline()
	_check_eq([b.projects.size(), b.next_project_seq, b.projects[0]["progress"], b.projects[0]["workers"]], [1, 2, 2, 2], "one project, number used once, progress as forecast")
	_check(_visible(ui, "LastMonthCard") and _text(ui, "LastProjects").contains("Farm #1 started"), "last month names the start")
	var second: bool = await _tap_node(ui, "SealButton")
	_check(not second, "second tap disabled during the debounce")
	_check_eq(_controller(ui).seal(old_token), false, "stale token rejected")
	_check_eq([_text(ui, "HeaderMonth"), _finals(dir), _controller(ui).get_baseline().projects.size()], ["2", 2, 1], "no double seal, no double project")
	ui.end_seal_debounce()
	await _tap_node(ui, "NavProjects")
	_check(_visible(ui, "Project_" + P1) and _text(ui, "Title_" + P1) == "Farm #1", "committed project card")
	_check(not _visible(ui, "NewProjectCard") and not _visible(ui, "EmptyProjects"), "no planned project, one committed")
	var view: Dictionary = _controller(ui).get_projects()[0]["forecast"]
	_check_eq(_text(ui, "ProgressText_" + P1), "2 of 8 units, %d after Seal" % view["progress_after"], "month 2 progress now and after Seal")
	_check_eq(_text(ui, "Field_" + P1), "2", "workers persist")
	_check(_node(ui, "Prio_%s_normal" % P1).get("selected"), "priority persists")
	await _unmount(ui)

	var cold = await _mount(dir)
	_check_eq([_text(cold, "HeaderMonth"), _text(cold, "HeaderAP")], ["2", "Free"], "cold reopen: month 2, fresh action point")
	await _tap_node(cold, "NavProjects")
	_check(_visible(cold, "Project_" + P1) and _text(cold, "Field_" + P1) == "2", "cold reopen keeps the project and its workers")
	_check_eq(_finals(dir), 2, "reopen wrote nothing")
	await _unmount(cold)


## Eligible at the opening, blocked at its turn: shortage shown, nothing charged, no
## project, the action point not used, and the rest of the plan still seals.
func _test_blocked_commission() -> void:
	var dir := _fresh_dir("blocked")
	_write_initial(dir, _custom_state(SHORT_START, NO_WOOD_JOB))
	var ui = await _mount(dir)
	await _tap_node(ui, "NavProjects")
	_check(not _disabled(ui, "Plan_farm"), "farm eligible: the opening stock holds its upfront bundle")
	_check(_disabled(ui, "Plan_quarry"), "quarry not eligible")
	_check_has(_text(ui, "OptionReason_quarry"), "2 coin more needed up front. This month's production does not count.", "quarry shortage explained")
	await _tap_node(ui, "Plan_farm")
	await _tap_node(ui, "Plus_new")
	await _tap_node(ui, "Plus_new")
	_check_eq(_plan(ui)["commission_workers"], 2, "two taps = two workers")
	_check_eq(_text(ui, "StatusText_new"), "Cannot start", "blocked status")
	_check_eq(_text(ui, "Work_new"), "Not enough wood at its turn: needs 6 wood up front, only 2 wood left. Nothing is charged and the action point is kept.", "unmet bundle with quantities")
	_check_eq(_text(ui, "ProgressText_new"), "0 of 8 units", "no progress when blocked")
	_check(_visible(ui, "Paid_new_none"), "nothing paid when blocked")
	_check_has(_text(ui, "APNote"), "would not be used", "action point would be kept")

	await _tap_node(ui, "NavPeople")
	await _tap_node(ui, "Plus_food")
	_check_eq(_plan(ui)["assign_food"], 9, "another choice in the same plan")
	await _tap_node(ui, "NavOverview")
	var warnings := _lines(ui, "WarningsList")
	_check_has(warnings, "New Farm cannot start this month: it needs 6 wood up front but only 2 wood are left at its turn.", "blocked warning")
	_check_has(warnings, "New Farm: its 2 planned workers stay unused this month.", "unused workers warned")
	_check_has(_text(ui, "OvAP"), "cannot start", "overview: action point kept")
	_check_has(_text(ui, "SealHint"), "New Farm cannot start (action point kept)", "seal hint")
	_check_eq([_text(ui, "ProjAfter_coin"), _text(ui, "ProjAfter_wood"), _text(ui, "ProjAfter_stone")], ["13", "2", "4"], "nothing charged in the forecast")
	_check(_controller(ui).can_seal(), "the plan can still be sealed")
	var enabled: bool = await _seal_via_ui(ui)
	_check(enabled, "Seal enabled with a blocked commission")
	var b := _controller(ui).get_baseline()
	_check_eq([b.month, b.projects.size(), b.next_project_seq, b.assignments["food"]], [2, 0, 1, 9], "no project, no number used, other choices sealed")
	_check_eq([b.stocks["coin"], b.stocks["wood"], b.stocks["stone"]], [13, 2, 4], "no charge")
	_check_has(_text(ui, "NoticeLabel"), "New Farm could not start (not enough wood): nothing was charged and the action point was not used.", "blocked outcome notice")
	_check_has(_text(ui, "LastProjects"), "could not start", "last month names the blocked plan")
	_check_eq(_text(ui, "HeaderAP"), "Free", "action point free in month 2")
	await _tap_node(ui, "NavProjects")
	_check(_disabled(ui, "Plan_farm") and _text(ui, "OptionReason_farm").contains("4 wood more needed"), "month 2: farm not eligible from 2 wood")
	_check_eq(_finals(dir), 2, "one generation for the sealed month")
	await _unmount(ui)


func _test_partial_stalled_pause_cancel_restore() -> void:
	var dir := _fresh_dir("partial")
	_write_initial(dir, _custom_state(W12_START, NO_WOOD_JOB))
	var ui = await _mount(dir)
	await _tap_node(ui, "NavProjects")
	await _tap_node(ui, "Plan_farm")
	await _type_value(ui, "new", "4")
	await _tap_node(ui, "Prio_new_high")
	_check_eq([_plan(ui)["commission_workers"], _plan(ui)["commission_priority"]], [4, "high"], "high farm with 4 workers")
	_check_eq(_text(ui, "StatusText_new"), "Starts at Seal: short of materials", "partly funded")
	_check_eq(_text(ui, "Work_new"), "Only 2 of 4 work units can be paid: not enough wood.", "unfunded work explained")
	_check_eq(_text(ui, "ProgressText_new"), "0 of 8 units, 2 after Seal", "only funded units count")
	await _tap_node(ui, "Prio_new_low")
	_check_eq(_text(ui, "StatusText_new"), "Cannot start", "low priority: homes take the wood first, so it is blocked")
	await _tap_node(ui, "Prio_new_high")
	_check_eq(_text(ui, "StatusText_new"), "Starts at Seal: short of materials", "high again")
	await _tap_node(ui, "NavOverview")
	_check_has(_lines(ui, "WarningsList"), "Farm #1: only 2 of 4 work units can be paid for; not enough wood.", "partial warning")
	_check_eq(_text(ui, "ProjAfter_wood"), "0", "wood used up")
	await _seal_via_ui(ui)
	var b := _controller(ui).get_baseline()
	_check_eq([b.month, b.projects[0]["progress"], b.projects[0]["workers"], b.projects[0]["priority"], b.stocks["wood"], b.stocks["coin"]],
		[2, 2, 4, "high", 0, 33], "sealed partly funded farm")

	# Month 2: no wood at all, so the farm's workers wait (stalled) and stay reserved.
	await _tap_node(ui, "NavProjects")
	_check_eq(_text(ui, "StatusText_" + P1), "Waiting for materials", "stalled status")
	_check_eq(_text(ui, "Work_" + P1), "4 workers wait: not enough wood for any work this month.", "stalled explained")
	_check_eq(_text(ui, "ProgressText_" + P1), "2 of 8 units", "no progress while stalled")
	await _tap_node(ui, "NavOverview")
	_check_has(_lines(ui, "WarningsList"), "Farm #1: 4 workers wait; not enough wood for any work this month.", "stalled warning")
	_check_has(_lines(ui, "WarningsList"), "Heating: households are short 4 of 4 wood", "hardship visible")

	# Pause keeps progress and frees the workers in this plan.
	await _tap_node(ui, "NavProjects")
	var free_before: int = _controller(ui).get_workforce_plan()["unassigned"]
	await _tap_node(ui, "Pause_" + P1)
	_check_eq(_plan(ui)[P1 + "_workers"], 0, "Pause sets 0 workers")
	_check_eq(_controller(ui).get_workforce_plan()["unassigned"], free_before + 4, "paused workers become free")
	_check_eq([_text(ui, "StatusText_" + P1), _text(ui, "ProgressText_" + P1)], ["Paused", "2 of 8 units"], "paused, progress kept")
	_check(_disabled(ui, "Pause_" + P1), "Pause disabled at 0 workers")

	# Planned cancel: asks first, reversible until Seal.
	await _tap_and_answer(ui, "Cancel_" + P1, false)
	_check_eq(_plan(ui)[P1 + "_cancel"], false, "Keep planning leaves the project")
	await _tap_node(ui, "Cancel_" + P1)
	_check_has(_text(ui, "ConfirmLabel"), "progress (2 of 8 units) will be lost and materials already spent are not returned", "cancel consequences")
	await _tap_node(ui, "ConfirmOk")
	_check_eq(_plan(ui)[P1 + "_cancel"], true, "cancellation planned")
	_check_eq([_text(ui, "StatusText_" + P1), _text(ui, "ProgressText_" + P1)], ["Cancel planned", "2 of 8 units, lost at Seal"], "planned cancel labelled")
	_check(_visible(ui, "Restore_" + P1) and not _visible(ui, "Cancel_" + P1), "Keep project offered instead of cancel")
	_check(_node(ui, "Bar_" + P1).get("disabled") and _disabled(ui, "Prio_%s_high" % P1), "a project to cancel cannot be staffed or re-prioritised")
	_check_eq(_controller(ui).get_baseline().projects.size(), 1, "nothing is cancelled before Seal")
	await _tap_node(ui, "NavOverview")
	_check_has(_lines(ui, "EventsList"), "Farm #1 is cancelled: 2 of 8 work units are discarded; materials already spent are not returned.", "cancel event")
	await _tap_node(ui, "NavPeople")
	_check_has(_lines(ui, "PeopleProjectsList"), "Farm #1: cancel planned, workers freed", "People shows the planned cancel")
	await _tap_node(ui, "NavProjects")
	await _tap_node(ui, "Restore_" + P1)
	_check_eq([_plan(ui)[P1 + "_cancel"], _plan(ui)[P1 + "_workers"]], [false, 0], "Keep project withdraws the cancel, still paused")
	_check_has(_text(ui, "Note_" + P1), "Kept. It is paused", "restore explained")
	await _tap_node(ui, "ProjectsUndo")
	_check_eq(_plan(ui)[P1 + "_cancel"], true, "Undo brings the planned cancel back")
	await _tap_node(ui, "ProjectsUndo")
	_check_eq([_plan(ui)[P1 + "_cancel"], _plan(ui)[P1 + "_workers"]], [false, 0], "Undo again: paused, not cancelled")

	await _seal_via_ui(ui)
	var paused: Dictionary = _controller(ui).get_baseline().projects[0]
	_check_eq([_controller(ui).get_baseline().month, paused["progress"], paused["workers"]], [3, 2, 0], "paused project sealed with its progress")
	await _unmount(ui)

	var cold = await _mount(dir)
	await _tap_node(cold, "NavProjects")
	_check_eq([_text(cold, "StatusText_" + P1), _text(cold, "ProgressText_" + P1), _text(cold, "Field_" + P1)], ["Paused", "2 of 8 units", "0"], "cold reopen keeps the pause and progress")
	var wood_before: int = _controller(cold).get_baseline().stocks["wood"]
	await _tap_and_answer(cold, "Cancel_" + P1, true)
	await _seal_via_ui(cold)
	var after := _controller(cold).get_baseline()
	_check_eq([after.month, after.projects.size(), after.next_project_seq, after.buildings["farm"]], [4, 0, 2, 0], "cancelled at Seal: removed, number kept, no building")
	_check(after.stocks["wood"] >= wood_before, "no refund and nothing more paid")
	_check_has(_text(cold, "NoticeLabel"), "Farm #1 was cancelled.", "cancel outcome notice")
	await _tap_node(cold, "NavProjects")
	_check(_visible(cold, "EmptyProjects") and _node(cold, "Project_" + P1) == null, "card removed after the real cancellation")
	await _unmount(cold)


func _test_override_and_hardship() -> void:
	var dir := _fresh_dir("override")
	_write_initial(dir, _custom_state(W12_START, NO_WOOD_JOB))
	var ui = await _mount(dir)
	await _tap_node(ui, "NavProjects")
	await _tap_node(ui, "Plan_farm")
	await _type_value(ui, "new", "4")
	await _tap_node(ui, "Prio_new_high")
	await _tap_node(ui, "Override_new")
	_check(_visible(ui, "ConfirmOverlay") and _text(ui, "ConfirmLabel").contains("people may go short"), "override asks and warns about hardship")
	_check_eq(_plan(ui)["commission_reserve"], false, "nothing changed before confirming")
	await _tap_node(ui, "ConfirmCancel")
	_check_eq(_plan(ui)["commission_reserve"], false, "Keep planning keeps households first")
	await _tap_and_answer(ui, "Override_new", true)
	_check_eq(_plan(ui)["commission_reserve"], true, "override on")
	_check_eq(_text(ui, "Override_new"), "Ahead of households: ON", "override state on the button")
	_check(_visible(ui, "OverrideNote_new") and _visible(ui, "OverrideCard"), "override consequence on the card and the page")
	_check_has(_text(ui, "OverrideLabel"), "New Farm ahead of households", "override card names the project")
	await _tap_node(ui, "NavOverview")
	var warnings := _lines(ui, "WarningsList")
	_check(warnings.begins_with("New Farm ahead of households this month"), "override warning leads")
	_check_has(warnings, "Heating: households are short 2 of 4 wood this month. 2 of it goes to projects put ahead of households this month.", "diverted hardship quantified")
	_check_eq(_text(ui, "NeedValue_heating"), "4, short 2", "heating hardship on Overview")
	_check_has(_text(ui, "SealHint"), "Override ON", "seal hint repeats the override")
	await _tap_node(ui, "NavEconomy")
	_check(_visible(ui, "EcoOverrideCard"), "Economy shows the override")
	_check_has(_lines(ui, "EcoOverrideList"), "Heating: 2 wood goes to projects first; households are short 2.", "Economy quantifies the diversion")
	_check_has(_text(ui, "EcoNeed_heating"), "short 2", "Economy shows heating unmet")
	await _tap_node(ui, "NavProjects")
	await _tap_node(ui, "RestoreProtection")
	_check(not _controller(ui).has_override() and not _visible(ui, "OverrideCard"), "households first again")
	await _tap_and_answer(ui, "Override_new", true)
	await _seal_via_ui(ui)
	_check_has(_text(ui, "NoticeLabel"), "Overrides were reset.", "notice: override reset")
	_check(not _controller(ui).has_override(), "override does not carry over")
	_check_eq(_controller(ui).get_baseline().projects[0]["progress"], 4, "override funded all 4 work units")
	await _tap_node(ui, "NavProjects")
	await _tap_and_answer(ui, "Override_" + P1, true)
	_check_eq(_plan(ui)[P1 + "_reserve"], true, "override on a committed project")
	_check_eq(_text(ui, "Override_" + P1), "Ahead of households: ON", "committed override state")
	await _tap_node(ui, "Override_" + P1)
	_check(not _visible(ui, "ConfirmOverlay") and _plan(ui)[P1 + "_reserve"] == false, "turning it off needs no confirmation")
	await _unmount(ui)


func _test_completion_and_capacity() -> void:
	var dir := _fresh_dir("completion")
	var ui = await _mount(dir)
	await _tap_node(ui, "NavProjects")
	await _tap_node(ui, "Plan_farm")
	await _type_value(ui, "new", "5")
	_check_has(_text(ui, "Note_new"), "At most 4 workers can work on New Farm.", "max workers explained")
	_check_eq(_plan(ui)["commission_workers"], 0, "rejected, not clamped")
	await _type_value(ui, "new", "4")
	await _tap_node(ui, "Prio_new_high")
	await _seal_via_ui(ui)
	_check_eq(_controller(ui).get_baseline().projects[0]["progress"], 4, "month 1: 4 of 8 units")

	await _tap_node(ui, "NavProjects")
	_check_eq(_text(ui, "StatusText_" + P1), "Finishes this month", "completion forecast")
	_check_eq(_text(ui, "Work_" + P1), "Finishes this month. 4 workers free again next month.", "released workers")
	_check_eq(_text(ui, "Bonus_" + P1), "+6 food job places from next month (they start empty)", "bonus next month, no retroactive production")
	_check_has(_text(ui, "CapacityNote"), "Next month: Food 36", "next-month places")
	_check_eq(_text(ui, "Building_farm"), "Farms: 0 built, +0 food job places", "not built before Seal")
	await _type_value(ui, P1, "5")
	_check_has(_text(ui, "Note_" + P1), "At most 4 workers can work on Farm #1.", "committed max workers explained")
	await _tap_node(ui, "NavOverview")
	_check_has(_lines(ui, "EventsList"), "Farm #1 is finished: 6 more food job places from next month.", "completion event")
	_check_has(_text(ui, "NextWorkers"), "4 project workers free again next month", "released workers next month")
	_check_has(_text(ui, "NextCapacity"), "Food job places 30 to 36 next month", "capacity next month")
	var food_production: int = _controller(ui).get_overview()["stocks"]["food"]["production"]
	_check_eq(food_production, 16, "this month's food production uses this month's places only")
	await _seal_via_ui(ui)
	_check_has(_text(ui, "NoticeLabel"), "Farm #1 finished: +6 food job places.", "completion notice")
	var b := _controller(ui).get_baseline()
	_check_eq([b.month, b.projects.size(), b.buildings["farm"], b.assignments["food"]], [3, 0, 1, 8], "built; new places start unstaffed")
	await _tap_node(ui, "NavProjects")
	_check_eq(_text(ui, "Building_farm"), "Farms: 1 built, +6 food job places", "building count and bonus")
	_check(_visible(ui, "EmptyProjects"), "finished project leaves the list")
	await _tap_node(ui, "NavPeople")
	_check_eq(_text(ui, "Places_food"), "of 36 places (+6 built)", "job places include the farm")
	_check_eq([_node(ui, "Bar_food").capacity, _node(ui, "Bar_food").value], [36, 8], "slider spans the new places, workers unchanged")
	await _unmount(ui)
	var cold = await _mount(dir)
	await _tap_node(cold, "NavProjects")
	_check_eq(_text(cold, "Building_farm"), "Farms: 1 built, +6 food job places", "building persists after cold reopen")
	await _unmount(cold)


## Jobs, committed projects and the planned project share the adults; limits show the
## real constraint and nothing is moved automatically.
func _test_shared_workforce_limits() -> void:
	var dir := _fresh_dir("workforce")
	var ui = await _mount(dir)
	await _tap_node(ui, "NavProjects")
	await _tap_node(ui, "Plan_farm")
	await _type_value(ui, "new", "2")
	await _tap_node(ui, "NavPeople")
	_check_eq(_text(ui, "Limit_food"), "up to 16 now", "job limit counts project workers")
	_check_eq(_node(ui, "Bar_wood").hard_cap, 12, "wood hard cap = 4 + 8 free")
	await _type_value(ui, "wood", "13")
	_check_has(_text(ui, "JobNote"), "Only 12 adults are free for Wood: 12 of 24 are on other jobs and projects.", "shared limit explained")
	_check_eq([_plan(ui)["assign_wood"], _plan(ui)["commission_workers"]], [4, 2], "rejected, nothing moved from the project")
	await _type_value(ui, "wood", "12")
	_check_eq([_text(ui, "Pool_jobs"), _text(ui, "Pool_projects"), _text(ui, "Pool_free")], ["22", "2", "0"], "all adults assigned")
	_check(_disabled(ui, "Plus_food"), "no free adult for food")
	await _tap_node(ui, "NavProjects")
	_check_eq(_node(ui, "Bar_new").hard_cap, 2, "project hard cap = its workers + 0 free")
	_check(_disabled(ui, "Plus_new"), "project + disabled without free adults")
	await _type_value(ui, "new", "3")
	_check_has(_text(ui, "Note_new"), "Only 2 adults are free for New Farm: 22 of 24 are on other jobs and projects.", "project limit explained")
	_check_eq([_plan(ui)["assign_wood"], _plan(ui)["commission_workers"]], [12, 2], "no automatic transfer from jobs")
	for bad in ["-1", "abc", "", "2.5"]:
		await _type_value(ui, "new", bad)
		_check_eq(_plan(ui)["commission_workers"], 2, "invalid entry '%s' rejected" % bad)
		_check_has(_text(ui, "Note_new"), "whole number", "invalid entry explained: '%s'" % bad)
	await _tap_node(ui, "NavPeople")
	await _tap_node(ui, "ResetButton")
	_check_eq([_plan(ui)["assign_wood"], _text(ui, "Pool_free")], [4, "8"], "Reset returns the jobs only")
	_check_eq(_plan(ui)["commission_workers"], 2, "the planned project keeps its workers")
	await _unmount(ui)


func _test_save_failure() -> void:
	var dir := _fresh_dir("save_failure")
	var io := FaultIOScript.new()
	var ui = await _mount(dir, io)
	await _tap_node(ui, "NavProjects")
	await _tap_node(ui, "Plan_farm")
	await _tap_node(ui, "Plus_new")
	await _tap_node(ui, "NavOverview")
	io.fail_write = true
	await _tap_node(ui, "SealButton")
	_check_eq(_text(ui, "HeaderMonth"), "1", "failed save keeps month 1 committed")
	_check(_visible(ui, "StatusBanner") and _text(ui, "BannerTitle").contains("could not be saved"), "save failure explained")
	_check(_visible(ui, "RetryButton") and _visible(ui, "DiscardButton"), "retry and discard offered")
	var seal_enabled: bool = await _tap_node(ui, "SealButton")
	_check(not seal_enabled, "Seal disabled after a failed save")
	await _tap_node(ui, "NavProjects")
	_check(_disabled(ui, "Plus_new") and _disabled(ui, "Cancel_new") and _disabled(ui, "Prio_new_high"), "project controls locked while the save failed")
	_check_eq(_finals(dir), 1, "failed save wrote no generation")
	await _tap_node(ui, "NavOverview")
	await _tap_node(ui, "RetryButton")
	_check(_visible(ui, "RetryButton") and _text(ui, "HeaderMonth") == "1", "retry while storage still fails")
	io.fail_write = false
	await _tap_node(ui, "RetryButton")
	_check_eq(_text(ui, "HeaderMonth"), "2", "retry exposes the saved month")
	var b := _controller(ui).get_baseline()
	_check_eq([b.projects.size(), b.next_project_seq, _finals(dir)], [1, 2, 2], "exactly one project and one generation after retry")
	await _unmount(ui)

	var dir2 := _fresh_dir("discard")
	var io2 := FaultIOScript.new()
	var ui2 = await _mount(dir2, io2)
	await _tap_node(ui2, "NavProjects")
	await _tap_node(ui2, "Plan_quarry")
	await _tap_node(ui2, "NavOverview")
	io2.fail_write = true
	await _tap_node(ui2, "SealButton")
	await _tap_and_answer(ui2, "DiscardButton", true)
	_check(not _visible(ui2, "StatusBanner") and _text(ui2, "HeaderMonth") == "1", "discard returns to planning month 1")
	_check_eq([_controller(ui2).get_pending_commission().get("kind", ""), _text(ui2, "HeaderAP")], ["quarry", "Reserved"], "plan and reservation kept after discard")
	io2.fail_write = false
	await _seal_via_ui(ui2)
	_check_eq([_text(ui2, "HeaderMonth"), _controller(ui2).get_baseline().projects.size()], ["2", 1], "sealing works again, one project")
	await _unmount(ui2)


func _test_reconcile_and_failed_closed() -> void:
	var dir := _fresh_dir("reconcile")
	var io := FaultIOScript.new()
	var ui = await _mount(dir, io)
	io.rename_then_fail = true
	await _tap_node(ui, "SealButton")
	_check(_visible(ui, "ReconcileButton") and _text(ui, "HeaderMonth") == "1", "uncertain save: reconcile offered, month not shown")
	var uncertain: bool = await _tap_node(ui, "SealButton")
	_check(not uncertain, "Seal disabled while uncertain")
	io.rename_then_fail = false
	io.fail_reads = false
	await _tap_node(ui, "ReconcileButton")
	_check_eq([_text(ui, "HeaderMonth"), _finals(dir)], ["2", 2], "reconciled month shown, no duplicate generation")
	await _unmount(ui)

	var closed_dir := _fresh_dir("failed_closed")
	var file := FileAccess.open(closed_dir + "/notes.txt", FileAccess.WRITE)
	file.store_string("not a generation")
	file.close()
	var closed = await _mount(closed_dir)
	_check_eq([_text(closed, "HeaderMonth"), _text(closed, "HeaderAP")], ["-", "-"], "no month and no action point when storage is unsafe")
	_check(_visible(closed, "StatusBanner") and _text(closed, "BannerTitle").contains("cannot be loaded safely"), "fail-closed explained")
	await _tap_node(closed, "NavProjects")
	_check(not _visible(closed, "NewProjectCard"), "nothing to plan while closed")
	_check(_disabled(closed, "Plan_farm") and _disabled(closed, "Plan_quarry"), "planning disabled while closed")
	await _tap_node(closed, "NavOverview")
	DirAccess.remove_absolute(closed_dir + "/notes.txt")
	await _tap_node(closed, "ReopenButton")
	_check_eq(_text(closed, "HeaderMonth"), "1", "run created only once storage is truly empty")
	await _unmount(closed)


func _test_long_project_list() -> void:
	var dir := _dir_with_projects("long_list", 12)
	var ui = await _mount(dir)
	_check_eq(_text(ui, "HeaderMonth"), "13", "twelve sealed months")
	_check_has(_lines(ui, "EventsList"), "12 projects paused, progress kept", "paused projects folded into one overview row")
	_check(_lines(ui, "EventsList").split("\n").size() <= 2, "no flood of event lines")
	await _tap_node(ui, "NavProjects")
	_check_eq(_text(ui, "OngoingTitle"), "Projects under way (12)", "count of projects")
	_check_eq(_node(ui, "ProjectList").get_child_count(), 12, "one card per project")
	_check_eq(_text(ui, "Title_project_000012"), "Quarry #12", "last card")
	_check(_max_scroll(ui) > 0, "the long list scrolls")
	await _tap_node(ui, "Plus_project_000012")
	_check_eq(_plan(ui)["project_000012_workers"], 1, "a tap on the last card edits once")
	await _tap_node(ui, "Prio_project_000011_high")
	_check_eq(_plan(ui)["project_000011_priority"], "high", "priority on a lower card")
	await _tap_node(ui, "NavPeople")
	_check_has(_lines(ui, "PeopleProjectsList"), "11 projects paused, 0 workers", "paused projects summarised on People")
	await _tap_node(ui, "NavProjects")
	_check_eq(_scroll(ui).scroll_vertical, 0, "navigation resets the scroll")
	_check_eq(_plan(ui)["project_000012_workers"], 1, "plan kept across navigation")
	await _unmount(ui)


func _test_debug_page() -> void:
	var dir := _fresh_dir("debug")
	var ui = await _mount(dir)
	await _tap_node(ui, "NavDebug")
	_check(_visible(ui, "DebugPage") and not _visible(ui, "SealButton"), "Debug page visible, no Seal")
	await _frames(8)
	await _tap_node(ui, "ReplayRun")
	for i in 120:
		if not ui.get_replay_result().is_empty() and _text(ui, "ReplayStatus").contains("MATCH"):
			break
		await _frames(1)
	var pinned: String = ReplayDiagnosticScript.PINNED_SHA256
	_check(not pinned.is_empty(), "P4 replay digest is pinned")
	_check(ui.get_replay_result().get("ok", false), "replay diagnostic ok")
	_check_eq(ui.get_replay_result().get("sha256", ""), pinned, "replay digest equals the pin")
	_check_eq(_text(ui, "ReplayStatus"), "P4 replay diagnostic: MATCH (%s)" % pinned.left(8), "visible MATCH status")
	var save := _text(ui, "SaveStatus")
	for fragment in ["phase: ready", "generation 0", "p4_projects", "next project number 1", "directory: " + dir]:
		_check_has(save, fragment, "technical save status: " + fragment)
	_check(not _visible(ui, "RawLabel"), "raw trace hidden until requested")
	await _tap_node(ui, "RawToggle")
	_check(_visible(ui, "RawLabel") and _text(ui, "RawLabel").contains("forecast record") and _text(ui, "RawLabel").contains("allocation_order"), "raw trace on request")
	await _tap_node(ui, "ScrollEnd")
	_check(_scroll(ui).scroll_vertical == _max_scroll(ui) and _max_scroll(ui) > 0, "scroll-to-end diagnostic control")
	await _tap_node(ui, "NavOverview")
	_check(not _visible(ui, "RawLabel") and not _visible(ui, "ReplayStatus"), "debug data stays off the main pages")
	await _unmount(ui)


func _test_isolation_and_diagnostic() -> void:
	var before := {}
	for other in [P1StoreScript.DEFAULT_DIRECTORY, P2ControllerScript.DEFAULT_DIRECTORY, P3ControllerScript.DEFAULT_DIRECTORY]:
		before[other] = DirAccess.dir_exists_absolute(other)
	for forbidden in [P1StoreScript.DEFAULT_DIRECTORY, P2ControllerScript.DEFAULT_DIRECTORY, P3ControllerScript.DEFAULT_DIRECTORY, "user://towngame", "user://"]:
		var ui = await _mount(forbidden)
		_check(_visible(ui, "StatusBanner") and _text(ui, "BannerTitle").contains("cannot be loaded"), "P4 UI refuses " + forbidden)
		await _unmount(ui)
	for other in before:
		_check_eq(DirAccess.dir_exists_absolute(other), before[other], "older save directory untouched: " + other)

	var result := ReplayDiagnosticScript.run()
	var pinned: String = ReplayDiagnosticScript.PINNED_SHA256
	_check(result["ok"] and result["complete"], "P4 replay diagnostic passes")
	_check_eq(MainUiScript.format_self_check(result), "P4 replay diagnostic: MATCH (%s)" % pinned.left(8), "status line")
	var failed := result.duplicate()
	failed["ok"] = false
	failed["sha256"] = "0123456789abcdef"
	_check_eq(MainUiScript.format_self_check(failed), "P4 replay diagnostic: FAIL (01234567, expected %s)" % pinned.left(8), "failed status line")
	var pending := failed.duplicate()
	pending["expected"] = ""
	_check_eq(MainUiScript.format_self_check(pending), "P4 replay diagnostic: PENDING (01234567, no pinned digest)", "unpinned status never claims a match")
	var incomplete := failed.duplicate()
	incomplete["complete"] = false
	incomplete["months"] = 7
	_check_eq(MainUiScript.format_self_check(incomplete), "P4 replay diagnostic: FAIL (stopped after 7 months)", "incomplete status")
	var printed := JSON.stringify(MainUiScript.diagnostic_summary(result))
	_check(printed.contains(pinned) and printed.contains("p4_projects") and printed.contains("MATCH"), "CLI output prints the digest, run kind and status")
	_check_eq(MainUiScript.COMMAND_ARG, "--towngame-replay-diagnostic", "CLI argument unchanged")
