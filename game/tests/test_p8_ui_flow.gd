extends "res://tests/test_p7_ui_flow.gd"
## Mount the P8 player scene (since P9 the crisis archive) with only the save
## location, storage and viewport injected. Same paired touch and emulated
## mouse stream as the P4-P7 suites; the P6 popup, guard and scroll helpers
## and the P7 political card and report checks are reused unchanged.
const P8 := preload("res://app/p8_month_controller.gd")
const Crises := preload("res://domain/p8_crises.gd")
const CrisisFeedback := preload("res://ui/p8_feedback.gd")
const P8_SCENE := "res://ui/p8_main.tscn"
const COMPOUND_TITLE := "Crises this month: 3 at once"
const COMPOUND_LINES := [
	"Drought · Severe: food work 65% after the season. About 2–6 more months, this one included.",
	"New: Severe storms · Moderate: wood work 75%. About 2–6 more months, this one included.",
	"Epidemic · Severe: 20% of adults are sick and do no work; jobs keep their workers. About 2–5 more months, this one included.",
]
const UNCHANGED_EFFECTS := "This plan: food 2 instead of 4 (drought); wood 4 instead of 6 (storms); 5 of 24 adults sick (Food 1, Stone 3, Wood 1)."
const PREPARED_EFFECTS := "This plan: food 18 instead of 28 (drought); wood 7 instead of 10 (storms); 5 of 24 adults sick (Food 4, Wood 1)."
const COMPOUND_OUTLOOK := "World pressure 72, year 7 · Severe: new crises are frequent, harsher and often overlap. Scenario rule: no new crisis begins in this settlement."
const NORMAL_OUTLOOK := "World pressure 0, year 1 · Low: new crises are very unlikely."


func _run() -> void:
	_suite = "test_p8_ui_flow"
	_check_eq(ProjectSettings.get_setting("application/run/main_scene"), "res://ui/p10_main.tscn", "player entry is P10; P8 retained")
	for scene in [P7_SCENE, P6_SCENE, P5_SCENE, "res://ui/p4_main.tscn"]:
		_check(ResourceLoader.exists(scene), "earlier scene retained: " + scene)
	await _play_normal_p8()
	await _play_compound_overthrow()
	await _play_compound_recovery()
	await _faults_p8()
	await _debug_p8()
	await _archive_roundtrips_p8()
	await _layout_p8(BASE, 1.0, Vector4.ZERO)
	await _layout_p8(DESKTOP_16_9, 1.0, Vector4.ZERO)
	await _layout_p8(POCO, POCO_SCALE, Vector4(48, 20, 60, 24))
	await _layout_p8(BASE, 1.0, Vector4(48, 20, 60, 24))
	_finish()


func _launch(dir: String, view: Vector2 = BASE, scale: float = 1.0, insets: Vector4 = Vector4.ZERO, io: StorageIO = null):
	var viewport := SubViewport.new()
	viewport.size = Vector2i(view)
	root.add_child(viewport)
	var scene: PackedScene = load(P8_SCENE)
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


func _p8(ui) -> P8:
	return ui.get_controller() as P8


## The crisis card must show exactly the committed crises, the exact effects
## of the current plan and the broad outlook, and nothing random.
func _check_crisis_card(ui, label: String) -> Array:
	var controller := _p8(ui)
	var views := controller.get_crisis_views()
	var outlook := controller.get_world_pressure()
	_check(_visible(ui, "CrisisCard"), label + ": crisis card on Overview")
	_check_eq(_text(ui, "CrisisTitle"), CrisisFeedback.title(views), label + ": crisis title")
	var expected := PackedStringArray()
	for view in views:
		expected.append(CrisisFeedback.crisis_line(view))
	_check_eq(ui.visible_lines("CrisisList"), expected, label + ": one row per crisis with severity, effect and range")
	if not controller.is_terminal():
		var effects := CrisisFeedback.effects_line(views, controller.get_crisis_effects())
		_check_eq(_visible(ui, "CrisisEffects"), not effects.is_empty(), label + ": effects shown only with crises")
		_check_eq(_text(ui, "CrisisEffects") if not effects.is_empty() else "", effects, label + ": exact effects of this plan")
		_check_eq(_text(ui, "CrisisOutlook"), CrisisFeedback.outlook_line(outlook), label + ": broad outlook")
	var parts := PackedStringArray([_text(ui, "CrisisTitle"), _text(ui, "CrisisEffects"), _text(ui, "CrisisOutlook")])
	parts.append_array(ui.visible_lines("CrisisList"))
	var text := "\n".join(parts).to_lower()
	for word in ["roll", "rng", "seed", "draw", "stream", "random", "chance", "duration"]:
		_check(not text.contains(word), label + ": no random detail " + word)
	_check(_node(ui, "ScenarioCard").get_index() < _node(ui, "CrisisCard").get_index() and _node(ui, "CrisisCard").get_index() < _node(ui, "PoliticsCard").get_index()
		and _node(ui, "PoliticsCard").get_index() < _node(ui, "SeasonCard").get_index(), label + ": compact cards in order")
	return views


## The popup's crisis cards must be the committed crisis record, separate from
## the crises the open month begins with.
func _check_crisis_report(ui) -> String:
	var controller := _p8(ui)
	var record := controller.get_last_crisis()
	var shown := await _open_report(ui)
	_check(_visible(ui, "ReportCrisesTitle"), "crisis heading in the popup")
	_check_eq(_node(ui, "ReportBody").get_child(0).name, &"ReportPolitics", "politics still heads the report")
	_check_eq(_node(ui, "ReportBody").get_child(1).name, &"ReportCrises", "the sealed month's crises follow")
	for row in CrisisFeedback.report_rows(controller.get_last_crisis_views(), controller.get_last_crisis_effects(), record.ended):
		_check_eq(_text(ui, "ReportCrisis_%s_text" % row.id), row.text, "report crisis row " + row.id)
	if controller.get_objective().status == "overthrown":
		_check(_node(ui, "ReportNextCrises") == null, "no next month after an overthrow")
	else:
		_check_eq(_node(ui, "ReportBody").get_child(2).name, &"ReportNextCrises", "the open month's crises are a separate card")
		for row in CrisisFeedback.next_rows(controller.get_crisis_views(), Climate.date_label(controller.get_climate())):
			_check_eq(_text(ui, "ReportNextCrisis_%s_text" % row.id), row.text, "report next crisis row " + row.id)
	var text := shown.to_lower()
	for word in ["roll", "rng", "seed", "draw", "stream", "random", "chance", "duration"]:
		_check(not text.contains(word), "no random detail in the report: " + word)
	await _close_report(ui)
	return shown


func _play_normal_p8() -> void:
	var dir := _fresh_dir("p8_normal")
	var ui = await _launch(dir)
	for key in ["normal", "compound", "legacy"]:
		_check(_visible(ui, "Choose_" + key), "selector offers " + key)
	_check(_node(ui, "Slot_legacy") == null and _node(ui, "Slot_crisis") == null and _visible(ui, "BackToCurrent"), "the archive is not a card; the crisis archive offers a way back")
	_check_eq(_text(ui, "Choose_compound"), "Compound crisis", "compound slot named")
	_check(_node(ui, "Choose_legacy").get("style") == "quiet" and _node(ui, "Choose_legacy").size.x < _node(ui, "Choose_compound").size.x, "Archive is quiet and compact")
	await _tap_node(ui, "Choose_legacy")
	_check_eq(_legacy_calls, 1, "the political archive opens through its own scene")
	ui.go_back()
	_check_eq([_current_calls, _quit_calls], [1, 0], "Back on the crisis archive returns to the current settlements")
	await _tap_node(ui, "Choose_normal")
	_check_eq(_controller(ui).get_directory(), dir + "/normal", "Normal slot path")
	_check_eq(_text(ui, "HeaderMonth"), "Mar 1250", "header date")
	_check_has(_text(ui, "Objective"), "World pressure grows every month", "Normal objective")
	var views := _check_crisis_card(ui, "Normal March")
	_check_eq([views.size(), _text(ui, "CrisisTitle"), _text(ui, "CrisisOutlook")], [0, "No crisis this month", NORMAL_OUTLOOK], "Normal opens calm")
	_check(not _visible(ui, "CrisisList") and not _visible(ui, "CrisisEffects"), "no crisis rows or effects without a crisis")
	var month := _check_political_card(ui, "Normal March")
	_check_eq([month.unrest_after, month.legitimacy_after, month.risk_bp], [4, 61, 0], "Normal March projection is P7's")
	# One Seal at a time: a second tap during the debounce does nothing.
	var token := _p8(ui).get_seal_token()
	ui.end_seal_debounce()
	await _frames(1)
	await _tap_node(ui, "SealButton")
	await _tap_node(ui, "SealButton")
	_check_eq(_p8(ui).get_seal_token(), token + 1, "a double tap seals exactly once")
	_check_eq(_p8(ui).get_political_draws(), 1, "the Seal drew the month's roll")
	_check(_p8(ui).get_event_draws() >= Crises.GENERATION_CALLS, "the Seal made the next month's crises once")
	var report := await _check_political_report(ui)
	_check_has(report, "Unrest 10 → 4", "Normal report politics")
	var crisis_report := await _check_crisis_report(ui)
	_check_has(crisis_report, "No crisis last month.", "calm month reported")
	_check_has(crisis_report, "No crisis at the start of April 1250.", "calm next month reported apart")
	_check_crisis_card(ui, "Normal April")
	await _check_modal_guards(ui)
	await _tap_node(ui, "Scenarios")
	await _unmount(ui)


func _play_compound_overthrow() -> void:
	var dir := _fresh_dir("p8_overthrow")
	var ui = await _launch(dir)
	await _tap_node(ui, "Choose_compound")
	_check_eq(_controller(ui).get_directory(), dir + "/compound", "compound slot path")
	_check_eq(_text(ui, "HeaderMonth"), "Mar 1256", "aged town opens in March 1256")
	_check_has(_text(ui, "Objective"), "0/3", "no safe month counted")
	_check_has(_text(ui, "Objective"), "Once no crisis is left", "the end condition is explained")
	_check(_disabled(ui, "LastMonth"), "opening has no invented report")
	_check_crisis_card(ui, "compound unchanged")
	_check_eq(_text(ui, "CrisisTitle"), COMPOUND_TITLE, "three crises at once")
	_check_eq(ui.visible_lines("CrisisList"), PackedStringArray(COMPOUND_LINES), "visible severity and approximate duration")
	_check_eq(_text(ui, "CrisisEffects"), UNCHANGED_EFFECTS, "unchanged plan effects")
	_check_eq(_text(ui, "CrisisOutlook"), COMPOUND_OUTLOOK, "aged pressure outlook, scenario rule labelled")
	var month := _check_political_card(ui, "compound unchanged")
	_check_eq([month.unrest_after, month.legitimacy_after, month.risk_bp], [95, 30, 775], "unchanged plan projection")
	_check_has(_text(ui, "PoliticsReasons"), "Food short by 14 of 17.", "food reason from the forecast")
	_check_has(_text(ui, "PoliticsReasons"), "Heating short by 2 of 6 wood.", "heating reason from the forecast")
	var record: Dictionary = _p8(ui).get_forecast().get_record()
	_check(await _seal_via_ui(ui), "the unchanged plan can be sealed")
	_check_eq(_p8(ui).get_last_outcome().record, record, "sealed exactly the forecast month")
	_check(not _p8(ui).is_terminal(), "March survives its 7.75 % risk")
	await _check_crisis_report(ui)
	_check_crisis_card(ui, "compound April")
	_check(await _seal_via_ui(ui), "April can be sealed")
	_ended_p7(ui, "overthrown")
	_check_has(_text(ui, "Objective"), "April 1256", "names the sealed month")
	_check(_visible(ui, "CrisisCard") and not _visible(ui, "CrisisEffects") and not _visible(ui, "CrisisOutlook"), "no forecast or outlook after the end")
	var shown := await _check_political_report(ui)
	_check_has(shown, "Unrest 95 → 100", "overthrow report politics")
	await _check_crisis_report(ui)
	await _check_modal_guards(ui)
	await _unmount(ui)
	ui = await _launch(dir)
	await _tap_node(ui, "Choose_compound")
	_ended_p7(ui, "overthrown")
	_check_eq(_p8(ui).get_political_draws(), 2, "reopening draws nothing")
	_check_eq(await _open_report(ui), shown, "terminal report survives reopen")
	await _close_report(ui)
	await _tap_and_answer(ui, "RestartScenario", true)
	_check_eq(_text(ui, "HeaderMonth"), "Mar 1256", "restart returns to March 1256")
	_check_eq(_text(ui, "PoliticsValues"), "Unrest 85  ·  Legitimacy 30", "restart restores the opening values")
	_check_eq(ui.visible_lines("CrisisList"), PackedStringArray(COMPOUND_LINES), "restart restores the fixed crises")
	_check(_disabled(ui, "LastMonth") and _node(ui, "ReportBody").get_child_count() == 0, "restart clears the attempt view")
	await _unmount(ui)


func _play_compound_recovery() -> void:
	var dir := _fresh_dir("p8_recovery")
	var ui = await _launch(dir)
	await _tap_node(ui, "Choose_compound")
	await _tap_node(ui, "NavPeople")
	_check(_visible(ui, "PoolRow_sick"), "sick adults are shown on People during the epidemic")
	await _type_value(ui, "stone", "0")
	await _type_value(ui, "food", "18")
	await _type_value(ui, "wood", "6")
	_check_eq(_controller(ui).get_workforce_plan().jobs, {"food": 18, "stone": 0, "wood": 6}, "reassigned by touch")
	_check_eq(_text(ui, "Pool_sick"), "5", "5 of 24 adults sick")
	_check_eq([_text(ui, "Output_food"), _text(ui, "Output_wood"), _text(ui, "Output_stone")], ["+18", "+7", "0"], "job outputs are the exact crisis-adjusted forecast")
	_check_eq([_text(ui, "CrisisJob_food"), _text(ui, "CrisisJob_wood")], ["4 of 18 sick · drought 65%", "1 of 6 sick · storms 75%"], "each job names its sick workers and crisis")
	_check(not _visible(ui, "CrisisJob_stone"), "no note without an effect")
	_check_eq(_p8(ui).get_workforce_plan().assigned_total, 24, "sickness keeps every assignment")
	await _tap_node(ui, "NavOverview")
	_check_crisis_card(ui, "prepared March")
	_check_eq(_text(ui, "CrisisEffects"), PREPARED_EFFECTS, "prepared plan effects")
	var first := _check_political_card(ui, "prepared March")
	_check_eq([first.unrest_after, first.risk_bp], [79, 0], "prepared plan brings Unrest below 80")
	var expected := [[79, 31, 0, 3], [73, 32, 0, 1], [67, 33, 0, 0], [61, 34, 1, 0], [55, 35, 2, 0], [49, 36, 3, 0]]
	for i in 6:
		await _seal_exact(ui)
		var values := _p8(ui).get_political()
		_check_eq([values.unrest, values.legitimacy, _p8(ui).get_objective().met, _p8(ui).get_crisis_count()], expected[i], "after Seal %d" % (i + 1))
		await _check_political_report(ui)
		var report := await _check_crisis_report(ui)
		match i:
			1:
				_check_has(report, "Ended after that month: Severe storms, Epidemic.", "storms and epidemic end after April")
			2:
				_check_has(report, "Ended after that month: Drought.", "the drought ends after May")
				_check_has(report, "No crisis at the start of June 1256.", "June begins calm")
		if i < 5:
			_check_has(_text(ui, "Objective"), "%d/3" % expected[i][2], "objective count after Seal %d" % (i + 1))
			_check_crisis_card(ui, "recovery month %d" % (i + 2))
			_check_political_card(ui, "recovery month %d" % (i + 2))
		if i == 2:
			_check_eq(_text(ui, "CrisisTitle"), "No crisis this month", "no crisis left in June")
			await _tap_node(ui, "NavPeople")
			_check(not _visible(ui, "PoolRow_sick"), "no sick row without an epidemic")
			await _tap_node(ui, "NavOverview")
			await _unmount(ui)
			ui = await _launch(dir)
			await _tap_node(ui, "Choose_compound")
			_check(not _disabled(ui, "LastMonth") and not _visible(ui, "ReportOverlay"), "report available, not forced, after a cold start")
			_check_crisis_card(ui, "after cold restart")
	_ended_p7(ui, "complete")
	_check_has(_text(ui, "Objective"), "Every crisis ended", "completion explains the condition")
	_check_eq(_text(ui, "HeaderMonth"), "Sep 1256", "completed at the opening of September")
	_check_eq(_p8(ui).get_political_draws(), 6, "one roll per Seal")
	await _tap_node(ui, "Scenarios")
	await _tap_node(ui, "Choose_normal")
	_check_eq([_p8(ui).get_political(), _p8(ui).get_crisis_count()], [{"legitimacy": 60, "unrest": 10}, 0], "Normal untouched by the challenge")
	await _unmount(ui)


func _faults_p8() -> void:
	var io := FaultIOScript.new()
	var ui = await _launch(_fresh_dir("p8_fault"), BASE, 1, Vector4.ZERO, io)
	await _tap_node(ui, "Choose_compound")
	await _tap_node(ui, "NavPeople")
	await _type_value(ui, "stone", "0")
	await _type_value(ui, "food", "18")
	await _type_value(ui, "wood", "6")
	await _tap_node(ui, "NavOverview")
	io.fail_write = true
	await _seal_via_ui(ui)
	_check_has(_text(ui, "BannerTitle"), "March 1256 could not be saved", "failure names the month")
	_check_eq(_text(ui, "PoliticsValues"), "Unrest 85  ·  Legitimacy 30", "failed seal shows no unsaved politics")
	_check_eq(ui.visible_lines("CrisisList"), PackedStringArray(COMPOUND_LINES), "failed seal shows no unsaved crises")
	_check_eq([_p8(ui).get_political_draws(), _p8(ui).get_event_draws()], [0, 0], "failed seal commits no draw")
	_check(_disabled(ui, "Scenarios"), "recovery controls own the pending result")
	io.fail_write = false
	await _tap_node(ui, "RetryButton")
	_check_eq(_text(ui, "PoliticsValues"), "Unrest 79  ·  Legitimacy 31", "retry commits the pending month once")
	_check_eq([_p8(ui).get_last_politics().roll, _p8(ui).get_political_draws()], [1783, 1], "the same roll, not a reroll")
	var events := _p8(ui).get_event_draws()
	_check(events >= Crises.GENERATION_CALLS and events < 2 * Crises.GENERATION_CALLS, "one generation, not two")
	io.rename_then_fail = true
	await _seal_via_ui(ui)
	_check_eq(_text(ui, "PoliticsValues"), "Unrest 79  ·  Legitimacy 31", "uncertain seal not shown early")
	io.rename_then_fail = false
	io.fail_reads = false
	await _tap_node(ui, "ReconcileButton")
	_check_eq(_text(ui, "PoliticsValues"), "Unrest 73  ·  Legitimacy 32", "promotion confirmed once")
	_check_eq([_p8(ui).get_political_draws(), _p8(ui).get_crisis_count()], [2, 1], "two Seals, two rolls; only the drought continues")
	await _unmount(ui)


func _debug_p8() -> void:
	var ui = await _launch(_fresh_dir("p8_debug"))
	await _tap_node(ui, "Choose_compound")
	await _tap_node(ui, "NavDebug")
	for run in ["CrisisReplayRun", "PoliticalReplayRun", "SeasonReplayRun", "ReplayRun"]:
		_check(_visible(ui, run), "replay on Debug: " + run)
	var status := _text(ui, "SaveStatus")
	_check_has(status, "world pressure: 72", "pressure on Debug")
	_check_has(status, "open month crises: drought severe 2-6, storms moderate 2-6, epidemic severe 2-5", "crisis ranges on Debug")
	_check(not status.contains("duration"), "no hidden duration even on Debug")
	await _tap_node(ui, "CrisisReplayRun")
	for i in 900:
		if not ui.get_crisis_replay_result().is_empty():
			break
		await _frames(1)
	await _frames(2)
	var crisis_status := _text(ui, "CrisisReplayStatus")
	_check(crisis_status.contains("SELF-MATCH (") or crisis_status.contains("MATCH ("), "crisis replay status: " + crisis_status)
	_check(ui.get_crisis_replay_result().get("ok", false), "crisis replay ok")
	_check_eq(_finals(_controller(ui).get_directory()), 1, "replays never write a save")
	_check_eq([_p8(ui).get_political_draws(), _p8(ui).get_event_draws()], [0, 0], "replays never touch the slot streams")
	await _tap_node(ui, "PoliticalReplayRun")
	for i in 600:
		if not ui.get_political_replay_result().is_empty():
			break
		await _frames(1)
	await _frames(2)
	_check_has(_text(ui, "PoliticalReplayStatus"), "MATCH (6dc7f959)", "P7 political pin still validated")
	for i in 600:
		if not ui.get_replay_result().is_empty():
			break
		await _frames(1)
	if OS.is_debug_build():
		_check_has(_text(ui, "ReplayStatus"), "MATCH (bba281d0)", "P4 reference pin still validated")
	await _tap_node(ui, "SeasonReplayRun")
	for i in 600:
		if not ui.get_season_replay_result().is_empty():
			break
		await _frames(1)
	await _frames(2)
	_check_has(_text(ui, "SeasonReplayStatus"), "MATCH (8c603b11)", "P6 seasonal pin still validated")
	await _tap_node(ui, "NavOverview")
	_check(not _visible(ui, "CrisisReplayRun"), "no replay controls on Overview")
	await _unmount(ui)


func _layout_p8(view: Vector2, scale: float, insets: Vector4) -> void:
	var ui = await _launch(_fresh_dir("p8_layout"), view, scale, insets)
	var safe := Rect2(insets.x * scale, insets.y * scale, view.x - (insets.x + insets.z) * scale, view.y - (insets.y + insets.w) * scale).grow(1)
	for button in ["Choose_normal", "Choose_compound", "Choose_legacy"]:
		_check(safe.encloses(_node(ui, button).get_global_rect()), "selector fits %s at %s" % [button, view])
	await _tap_node(ui, "Choose_compound")
	await _seal_exact(ui)
	for nav in ["NavProjects", "NavPeople", "NavEconomy", "NavDebug", "NavOverview"]:
		await _tap_node(ui, nav)
		_check_eq(_visible(ui, "SealButton"), nav == "NavOverview", "only Overview has seal")
		_check_eq(_visible(ui, "CrisisCard"), nav == "NavOverview", "crisis card only on Overview")
		if nav == "NavPeople":
			_check(_visible(ui, "PoolRow_sick") and _visible(ui, "CrisisJob_food"), "sickness and crisis notes on People at %s" % view)
		for fixed in ["TopBar", "Scroll", "NavRail", "Scenarios", "SealBar"]:
			if _visible(ui, fixed):
				_check(safe.encloses(_node(ui, fixed).get_global_rect()), "%s %s safe at %s" % [nav, fixed, view])
		_check(_node(ui, "Pages").get_combined_minimum_size().x <= _scroll(ui).size.x + 1, "no horizontal clipping " + nav)
	var card := _node(ui, "CrisisCard") as Control
	_check(card.get_combined_minimum_size().x <= _scroll(ui).size.x + 1, "crisis card fits at %s" % view)
	_check(card.size.y < _scroll(ui).size.y, "crisis card is compact at %s" % view)
	_check(safe.encloses(_node(ui, "LastMonth").get_global_rect()), "Last month button safe at %s" % view)
	await _check_modal_scroll(ui, view, scale, insets, view.y < 700.0)
	await _unmount(ui)


## Real SceneTree round trips through actual scene changes: P8 -> Archive (P7)
## -> Back (button and Android Back) -> P8, and P8 -> P7 -> P6 -> P5 -> P6 ->
## P7 -> P8. No slot is opened, so no save is read or written.
func _archive_roundtrips_p8() -> void:
	for how in ["button", "android"]:
		change_scene_to_file(P8_SCENE)
		await _frames(4)
		_check(current_scene != null and current_scene.scene_file_path == P8_SCENE, "P8 is the current scene (%s)" % how)
		if current_scene == null:
			return
		_check(_visible(current_scene, "Choose_compound") and _visible(current_scene, "Choose_legacy"), "P8 selector offers the Archive")
		await _tap_current("Choose_legacy")
		await _frames(4)
		_check(current_scene != null and current_scene.scene_file_path == P7_SCENE, "Archive really changes to the P7 scene (%s)" % how)
		if current_scene == null or current_scene.scene_file_path != P7_SCENE:
			break
		_check_eq(_text(current_scene, "ArchiveHeading"), "Political archive", "political archive is named")
		for key in ["normal", "crisis"]:
			_check(_visible(current_scene, "Choose_" + key), "P7 slot still offered: " + key)
		_check(current_scene.get_controller() == null, "no archived slot is opened by navigating")
		if how == "button":
			await _tap_current("BackToCurrent")
		else:
			current_scene.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
		await _frames(4)
		_check(current_scene != null and current_scene.scene_file_path == P8_SCENE, "Back really returns to P8 (%s)" % how)
	# Three levels: P8 -> P7 -> P6 -> P5, then back the same way.
	change_scene_to_file(P8_SCENE)
	await _frames(4)
	for target in [P7_SCENE, P6_SCENE, P5_SCENE]:
		await _tap_current("Choose_legacy")
		await _frames(4)
		_check(current_scene != null and current_scene.scene_file_path == target, "Archive reaches " + target)
		if current_scene == null or current_scene.scene_file_path != target:
			break
	if current_scene != null and current_scene.scene_file_path == P5_SCENE:
		_check_eq(_text(current_scene, "ArchiveHeading"), "Archived settlements", "P5 archive unchanged")
		await _tap_current("BackToCurrent")
		await _frames(4)
		_check(current_scene != null and current_scene.scene_file_path == P6_SCENE, "P5 Back returns to the P6 archive")
		if current_scene != null and current_scene.scene_file_path == P6_SCENE:
			current_scene.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
			await _frames(4)
			_check(current_scene != null and current_scene.scene_file_path == P7_SCENE, "P6 Back returns to the P7 archive")
			if current_scene != null and current_scene.scene_file_path == P7_SCENE:
				await _tap_current("BackToCurrent")
				await _frames(4)
				_check(current_scene != null and current_scene.scene_file_path == P8_SCENE, "P7 Back returns to P8")
	if current_scene != null:
		current_scene.queue_free()
		await _frames(2)
