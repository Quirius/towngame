extends "res://tests/test_p6_ui_flow.gd"
## Mount the P7 player scene (since P8 the political archive) with only the
## save location, storage and viewport injected. Same paired touch and
## emulated mouse stream as the P4-P6 suites; the P6 popup, guard and scroll
## helpers are reused unchanged.
const P7 := preload("res://app/p7_month_controller.gd")
const Politics := preload("res://domain/p7_politics.gd")
const P7_SCENE := "res://ui/p7_main.tscn"


func _run() -> void:
	_suite = "test_p7_ui_flow"
	_check_eq(ProjectSettings.get_setting("application/run/main_scene"), "res://ui/p11_main.tscn", "player entry is P11; P7 retained")
	_check(ResourceLoader.exists(P7_SCENE), "P7 player scene retained")
	for scene in [P6_SCENE, P5_SCENE, "res://ui/p4_main.tscn"]:
		_check(ResourceLoader.exists(scene), "earlier scene retained: " + scene)
	await _play_normal_p7()
	await _play_crisis_overthrow()
	await _play_crisis_recovery()
	await _faults_p7()
	await _debug_p7()
	await _archive_roundtrips()
	await _layout_p7(BASE, 1.0, Vector4.ZERO)
	await _layout_p7(DESKTOP_16_9, 1.0, Vector4.ZERO)
	await _layout_p7(POCO, POCO_SCALE, Vector4(48, 20, 60, 24))
	await _layout_p7(BASE, 1.0, Vector4(48, 20, 60, 24))
	_finish()


func _launch(dir: String, view: Vector2 = BASE, scale: float = 1.0, insets: Vector4 = Vector4.ZERO, io: StorageIO = null):
	var viewport := SubViewport.new()
	viewport.size = Vector2i(view)
	root.add_child(viewport)
	var scene: PackedScene = load(P7_SCENE)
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


func _p7(ui) -> P7:
	return ui.get_controller() as P7


## Political card texts must be the exact projection of the current plan.
func _check_political_card(ui, label: String) -> Dictionary:
	ui.end_seal_debounce()  # the Seal hint is checked as shown when sealing is possible
	var controller := _p7(ui)
	var values := controller.get_political()
	var month := controller.get_political_forecast()
	_check(_visible(ui, "PoliticsCard"), label + ": political card on Overview")
	_check_eq(_text(ui, "PoliticsValues"), "Unrest %d  ·  Legitimacy %d" % [values.unrest, values.legitimacy], label + ": current values")
	_check_eq(_text(ui, "PoliticsState"), "Political state: " + Politics.state_label(values.unrest), label + ": descriptive state")
	if month.is_empty():
		return month
	_check_eq(_text(ui, "PoliticsForecast"), "After this Seal: Unrest %d → %d (%s), Legitimacy %d → %d (%s)." % [
		month.unrest_before, month.unrest_after, _delta_text(month.unrest_after - month.unrest_before),
		month.legitimacy_before, month.legitimacy_after, _delta_text(month.legitimacy_after - month.legitimacy_before)], label + ": exact projection")
	var risk := _node(ui, "PoliticsRisk") as Label
	var icon = _node(ui, "PoliticsIcon")
	if month.risk_bp == 0:
		_check_has(risk.text, "No overthrow risk", label + ": zero risk stated")
		_check_eq(risk.theme_type_variation, "MutedLabel", label + ": no alarming colour at zero")
		_check_eq(icon.kind, "people", label + ": calm icon at zero")
		_check(not _text(ui, "SealHint").contains("Overthrow risk"), label + ": no Seal warning at zero")
	else:
		_check_has(risk.text, "Overthrow risk %s" % Politics.percent_text(month.risk_bp), label + ": exact risk")
		_check_eq(risk.theme_type_variation, "WarnLabel", label + ": risk is a warning")
		_check_eq(icon.kind, "warn", label + ": warning icon")
		_check_has(_text(ui, "SealHint"), "Overthrow risk %s on this Seal." % Politics.percent_text(month.risk_bp), label + ": Seal warns before sealing")
	var card_text := "\n".join(PackedStringArray([_text(ui, "PoliticsForecast"), _text(ui, "PoliticsRisk"), _text(ui, "PoliticsReasons")])).to_lower()
	for word in ["roll", "rng", "seed", "draw", "stream", "random"]:
		_check(not card_text.contains(word), label + ": no random detail " + word)
	return month


## The popup's political card must be the committed political record.
func _check_political_report(ui) -> String:
	var month := _p7(ui).get_last_politics()
	var shown := await _check_report(ui)
	await _open_report(ui)
	_check(_visible(ui, "ReportPoliticsTitle"), "political heading in the popup")
	_check_eq(_node(ui, "ReportBody").get_child(0).name, &"ReportPolitics", "politics heads the report")
	_check_eq(_text(ui, "ReportUnrest_text"), "Unrest %d → %d (%s)" % [month.unrest_before, month.unrest_after,
		_delta_text(month.unrest_after - month.unrest_before)], "report Unrest before → after")
	_check_eq(_text(ui, "ReportLegitimacy_text"), "Legitimacy %d → %d (%s)" % [month.legitimacy_before, month.legitimacy_after,
		_delta_text(month.legitimacy_after - month.legitimacy_before)], "report Legitimacy before → after")
	var result := _text(ui, "ReportOverthrow_text")
	if month.overthrown:
		_check_has(result, "removed the Lord from power", "overthrow result in words")
	elif month.risk_bp > 0:
		_check_has(result, "kept power despite an overthrow risk of " + Politics.percent_text(month.risk_bp), "survived risk in words")
	else:
		_check_has(result, "No overthrow risk", "safe month in words")
	var text := _report_text(ui)
	_check(RegEx.create_from_string("\\broll\\b").search(text.to_lower()) == null and not text.contains(str(month.roll)), "the roll itself is never shown")
	await _close_report(ui)
	return shown


func _ended_p7(ui, status: String) -> void:
	var controller := _p7(ui)
	_check(controller.is_terminal() and not controller.can_seal(), "ended " + status)
	_check_eq(controller.get_objective().status, status, "objective " + status)
	for control in ["NavPeople", "NavProjects", "NavEconomy", "SealButton", "ForecastHeading", "OverviewColumns", "PoliticsForecast", "PoliticsRisk"]:
		_check(not _visible(ui, control), "no next turn or plan controls " + control)
	for control in ["RestartScenario", "Scenarios", "LastMonth", "PoliticsCard"]:
		_check(_visible(ui, control), "end offers " + control)
	_check(not _disabled(ui, "LastMonth"), "an ended settlement can still view its report")
	_check(not _visible(ui, "ReportOverlay") and not _visible(ui, "ConfirmOverlay"), "no forced popup at the end")
	if status == "overthrown":
		_check_has(_text(ui, "ScenarioTitle"), "Overthrown", "overthrow named")
		_check_has(_text(ui, "Objective"), "removed the Lord from power", "nonviolent ending")
		_check_has(_text(ui, "Objective"), "Restart", "next steps offered")
	else:
		_check_has(_text(ui, "ScenarioTitle"), "Challenge complete", "achievement")
	var token: int = controller.get_seal_token()
	ui.show_tab(1)
	ui._on_seal_pressed()
	_check_eq(ui.current_tab(), 0, "ended settlement stays on Overview")
	_check_eq(controller.get_seal_token(), token, "terminal callback rejected")


func _play_normal_p7() -> void:
	var dir := _fresh_dir("p7_normal")
	var ui = await _launch(dir)
	for key in ["normal", "crisis", "legacy"]:
		_check(_visible(ui, "Choose_" + key), "selector offers " + key)
	_check(_node(ui, "Slot_legacy") == null and _node(ui, "Slot_winter") == null, "the archive is not a card")
	_check_eq(_text(ui, "Choose_crisis"), "Political crisis", "crisis slot named")
	_check(_node(ui, "Choose_legacy").get("style") == "quiet" and _node(ui, "Choose_legacy").size.x < _node(ui, "Choose_crisis").size.x, "Archive is quiet and compact")
	await _tap_node(ui, "Choose_legacy")
	_check_eq(_legacy_calls, 1, "the seasonal archive opens through its own scene")
	_check_eq(_text(ui, "ArchiveHeading"), "Political archive", "political archive is named")
	ui.go_back()
	_check_eq([_current_calls, _quit_calls], [1, 0], "Back on the political archive returns to the current settlements")
	await _tap_node(ui, "BackToCurrent")
	_check_eq(_current_calls, 2, "Back to current settlements returns to the current settlements")
	await _tap_node(ui, "Choose_normal")
	_check_eq(_controller(ui).get_directory(), dir + "/normal", "Normal slot path")
	_check_eq(_text(ui, "HeaderMonth"), "Mar 1250", "header date")
	_check_has(_text(ui, "Objective"), "Endless settlement", "Normal objective")
	var month := _check_political_card(ui, "Normal March")
	_check_eq([month.unrest_after, month.legitimacy_after, month.risk_bp], [4, 61, 0], "Normal March projection")
	_check(_node(ui, "ScenarioCard").get_index() < _node(ui, "PoliticsCard").get_index() and _node(ui, "PoliticsCard").get_index() < _node(ui, "SeasonCard").get_index(), "compact card between the scenario and the season")
	# One Seal at a time: a second tap during the debounce does nothing.
	var token := _p7(ui).get_seal_token()
	ui.end_seal_debounce()
	await _frames(1)
	await _tap_node(ui, "SealButton")
	await _tap_node(ui, "SealButton")
	_check_eq(_p7(ui).get_seal_token(), token + 1, "a double tap seals exactly once")
	_check_eq(_p7(ui).get_political_draws(), 1, "the Seal drew the month's roll")
	var report := await _check_political_report(ui)
	_check_has(report, "Unrest 10 → 4", "Normal report politics")
	_check_political_card(ui, "Normal April")
	await _check_modal_guards(ui)
	await _tap_node(ui, "Scenarios")
	await _unmount(ui)


func _play_crisis_overthrow() -> void:
	var dir := _fresh_dir("p7_overthrow")
	var ui = await _launch(dir)
	await _tap_node(ui, "Choose_crisis")
	_check_eq(_controller(ui).get_directory(), dir + "/crisis", "crisis slot path")
	_check_has(_text(ui, "Objective"), "0/3", "no safe month counted")
	_check_has(_text(ui, "Objective"), "chance of overthrow", "danger explained before planning")
	_check(_disabled(ui, "LastMonth"), "opening has no invented report")
	var month := _check_political_card(ui, "crisis unchanged")
	_check_eq([month.unrest_after, month.legitimacy_after, month.risk_bp], [100, 25, 4063], "unchanged plan projection")
	_check_eq(_text(ui, "PoliticsState"), "Political state: Volatile", "crisis is volatile")
	_check_has(_text(ui, "PoliticsReasons"), "Food short by 10 of 15.", "food reason from the forecast")
	_check_has(_text(ui, "PoliticsReasons"), "Heating short by 3 of 5 wood.", "heating reason from the forecast")
	var record: Dictionary = _p7(ui).get_forecast().get_record()
	_check(await _seal_via_ui(ui), "the unchanged plan can be sealed")
	_check_eq(_p7(ui).get_last_outcome().record, record, "sealed exactly the forecast month")
	_ended_p7(ui, "overthrown")
	_check_has(_text(ui, "Objective"), "March 1250", "names the sealed month")
	var shown := await _check_political_report(ui)
	_check_has(shown, "Unrest 92 → 100", "overthrow report politics")
	await _check_modal_guards(ui)
	await _unmount(ui)
	ui = await _launch(dir)
	await _tap_node(ui, "Choose_crisis")
	_ended_p7(ui, "overthrown")
	_check_eq(_p7(ui).get_political_draws(), 1, "reopening draws nothing")
	_check_eq(await _open_report(ui), shown, "terminal report survives reopen")
	await _close_report(ui)
	await _tap_and_answer(ui, "RestartScenario", true)
	_check_eq(_text(ui, "HeaderMonth"), "Mar 1250", "restart returns to March 1250")
	_check_eq(_text(ui, "PoliticsValues"), "Unrest 92  ·  Legitimacy 25", "restart restores the opening values")
	_check(_disabled(ui, "LastMonth") and _node(ui, "ReportBody").get_child_count() == 0, "restart clears the attempt view")
	await _unmount(ui)


func _play_crisis_recovery() -> void:
	var dir := _fresh_dir("p7_recovery")
	var ui = await _launch(dir)
	await _tap_node(ui, "Choose_crisis")
	await _tap_node(ui, "NavPeople")
	await _type_value(ui, "stone", "0")
	await _type_value(ui, "food", "10")
	await _type_value(ui, "wood", "6")
	_check_eq(_controller(ui).get_workforce_plan().jobs, {"food": 10, "stone": 0, "wood": 6}, "reassigned by touch")
	await _tap_node(ui, "NavOverview")
	var first := _check_political_card(ui, "prepared March")
	_check_eq([first.unrest_after, first.risk_bp], [86, 140], "prepared plan still carries a chance")
	var expected := [[86, 26, 0], [80, 27, 0], [74, 28, 1], [68, 29, 2], [62, 30, 3]]
	for i in 5:
		await _seal_exact(ui)
		var values := _p7(ui).get_political()
		_check_eq([values.unrest, values.legitimacy, _p7(ui).get_objective().met], expected[i], "after Seal %d" % (i + 1))
		if i < 4:
			_check_has(_text(ui, "Objective"), "%d/3" % expected[i][2], "objective count after Seal %d" % (i + 1))
			_check_political_card(ui, "recovery month %d" % (i + 2))
		await _check_political_report(ui)
		if i == 1:
			_check_eq(_p7(ui).get_political_forecast().risk_bp, 0, "Unrest 74 next: zero risk")
			await _unmount(ui)
			ui = await _launch(dir)
			await _tap_node(ui, "Choose_crisis")
			_check(not _disabled(ui, "LastMonth") and not _visible(ui, "ReportOverlay"), "report available, not forced, after a cold start")
			_check_political_card(ui, "after cold restart")
	_ended_p7(ui, "complete")
	_check_eq(_text(ui, "HeaderMonth"), "Aug 1250", "completed at the opening of August")
	_check_eq(_p7(ui).get_political_draws(), 5, "one roll per Seal")
	await _tap_node(ui, "Scenarios")
	await _tap_node(ui, "Choose_normal")
	_check_eq(_p7(ui).get_political(), {"legitimacy": 60, "unrest": 10}, "Normal untouched by the challenge")
	await _unmount(ui)


func _faults_p7() -> void:
	var io := FaultIOScript.new()
	var ui = await _launch(_fresh_dir("p7_fault"), BASE, 1, Vector4.ZERO, io)
	await _tap_node(ui, "Choose_crisis")
	await _tap_node(ui, "NavPeople")
	await _type_value(ui, "stone", "0")
	await _type_value(ui, "food", "10")
	await _type_value(ui, "wood", "6")
	await _tap_node(ui, "NavOverview")
	io.fail_write = true
	await _seal_via_ui(ui)
	_check_has(_text(ui, "BannerTitle"), "March 1250 could not be saved", "failure names the month")
	_check_eq(_text(ui, "PoliticsValues"), "Unrest 92  ·  Legitimacy 25", "failed seal shows no unsaved politics")
	_check_eq(_p7(ui).get_political_draws(), 0, "failed seal commits no roll")
	_check(_disabled(ui, "Scenarios"), "recovery controls own the pending result")
	io.fail_write = false
	await _tap_node(ui, "RetryButton")
	_check_eq(_text(ui, "PoliticsValues"), "Unrest 86  ·  Legitimacy 26", "retry commits the pending month once")
	_check_eq([_p7(ui).get_last_politics().roll, _p7(ui).get_political_draws()], [1783, 1], "the same roll, not a reroll")
	io.rename_then_fail = true
	await _seal_via_ui(ui)
	_check_eq(_text(ui, "PoliticsValues"), "Unrest 86  ·  Legitimacy 26", "uncertain seal not shown early")
	io.rename_then_fail = false
	io.fail_reads = false
	await _tap_node(ui, "ReconcileButton")
	_check_eq(_text(ui, "PoliticsValues"), "Unrest 80  ·  Legitimacy 27", "promotion confirmed once")
	_check_eq(_p7(ui).get_political_draws(), 2, "two Seals, two rolls")
	await _unmount(ui)


func _debug_p7() -> void:
	var ui = await _launch(_fresh_dir("p7_debug"))
	await _tap_node(ui, "Choose_crisis")
	await _tap_node(ui, "NavDebug")
	_check(_visible(ui, "PoliticalReplayRun") and _visible(ui, "SeasonReplayRun") and _visible(ui, "ReplayRun"), "all replays on Debug only")
	_check_has(_text(ui, "SaveStatus"), "political values:", "political values on Debug")
	_check(not _text(ui, "SaveStatus").contains("last sealed political month"), "no roll shown before the first Seal")
	await _tap_node(ui, "PoliticalReplayRun")
	for i in 600:
		if not ui.get_political_replay_result().is_empty():
			break
		await _frames(1)
	await _frames(2)
	var status := _text(ui, "PoliticalReplayStatus")
	_check(status.contains("SELF-MATCH (") or status.contains("MATCH ("), "political replay status: " + status)
	_check(ui.get_political_replay_result().get("ok", false), "political replay ok")
	_check_eq(_finals(_controller(ui).get_directory()), 1, "replays never write a save")
	_check_eq(_p7(ui).get_political_draws(), 0, "replays never touch the slot stream")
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
	_check(not _visible(ui, "PoliticalReplayRun"), "no replay controls on Overview")
	await _unmount(ui)


func _layout_p7(view: Vector2, scale: float, insets: Vector4) -> void:
	var ui = await _launch(_fresh_dir("p7_layout"), view, scale, insets)
	var safe := Rect2(insets.x * scale, insets.y * scale, view.x - (insets.x + insets.z) * scale, view.y - (insets.y + insets.w) * scale).grow(1)
	for button in ["Choose_normal", "Choose_crisis", "Choose_legacy"]:
		_check(safe.encloses(_node(ui, button).get_global_rect()), "selector fits %s at %s" % [button, view])
	await _tap_node(ui, "Choose_normal")
	await _seal_exact(ui)
	for nav in ["NavProjects", "NavPeople", "NavEconomy", "NavDebug", "NavOverview"]:
		await _tap_node(ui, nav)
		_check_eq(_visible(ui, "SealButton"), nav == "NavOverview", "only Overview has seal")
		_check_eq(_visible(ui, "PoliticsCard"), nav == "NavOverview", "political card only on Overview")
		for fixed in ["TopBar", "Scroll", "NavRail", "Scenarios", "SealBar"]:
			if _visible(ui, fixed):
				_check(safe.encloses(_node(ui, fixed).get_global_rect()), "%s %s safe at %s" % [nav, fixed, view])
		_check(_node(ui, "Pages").get_combined_minimum_size().x <= _scroll(ui).size.x + 1, "no horizontal clipping " + nav)
	var card := _node(ui, "PoliticsCard") as Control
	_check(card.get_combined_minimum_size().x <= _scroll(ui).size.x + 1, "political card fits at %s" % view)
	_check(card.size.y < _scroll(ui).size.y, "political card is compact at %s" % view)
	_check(safe.encloses(_node(ui, "LastMonth").get_global_rect()), "Last month button safe at %s" % view)
	await _check_modal_scroll(ui, view, scale, insets, view.y < 700.0)
	await _unmount(ui)


## Real SceneTree round trips through actual scene changes: P7 -> Archive (P6)
## -> Back (button and Android Back) -> P7, and P7 -> P6 -> P5 -> P6 -> P7.
## No slot is opened, so no save is read or written.
func _archive_roundtrips() -> void:
	for how in ["button", "android"]:
		change_scene_to_file(P7_SCENE)
		await _frames(4)
		_check(current_scene != null and current_scene.scene_file_path == P7_SCENE, "P7 is the current scene (%s)" % how)
		if current_scene == null:
			return
		_check(_visible(current_scene, "Choose_crisis") and _visible(current_scene, "Choose_legacy"), "P7 selector offers the Archive")
		await _tap_current("Choose_legacy")
		await _frames(4)
		_check(current_scene != null and current_scene.scene_file_path == P6_SCENE, "Archive really changes to the P6 scene (%s)" % how)
		if current_scene == null or current_scene.scene_file_path != P6_SCENE:
			break
		_check_eq(_text(current_scene, "ArchiveHeading"), "Seasonal archive", "seasonal archive is named")
		for key in ["normal", "winter"]:
			_check(_visible(current_scene, "Choose_" + key), "P6 slot still offered: " + key)
		_check(current_scene.get_controller() == null, "no archived slot is opened by navigating")
		if how == "button":
			await _tap_current("BackToCurrent")
		else:
			current_scene.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
		await _frames(4)
		_check(current_scene != null and current_scene.scene_file_path == P7_SCENE, "Back really returns to P7 (%s)" % how)
	# Two levels: P7 -> P6 -> P5 -> P6 -> P7.
	change_scene_to_file(P7_SCENE)
	await _frames(4)
	await _tap_current("Choose_legacy")
	await _frames(4)
	await _tap_current("Choose_legacy")
	await _frames(4)
	_check(current_scene != null and current_scene.scene_file_path == P5_SCENE, "the P6 archive keeps its own P5 archive")
	if current_scene != null and current_scene.scene_file_path == P5_SCENE:
		_check_eq(_text(current_scene, "ArchiveHeading"), "Archived settlements", "P5 archive unchanged")
		await _tap_current("BackToCurrent")
		await _frames(4)
		_check(current_scene != null and current_scene.scene_file_path == P6_SCENE, "P5 Back returns to the P6 archive")
		if current_scene != null and current_scene.scene_file_path == P6_SCENE:
			current_scene.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
			await _frames(4)
			_check(current_scene != null and current_scene.scene_file_path == P7_SCENE, "P6 Back returns to P7")
	if current_scene != null:
		current_scene.queue_free()
		await _frames(2)
