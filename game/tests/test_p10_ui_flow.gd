extends "res://tests/test_p9_ui_flow.gd"
## Mount the configured P10 player scene with only the save location, storage
## and viewport injected. Same paired touch and emulated mouse stream as the
## P4-P9 suites; the P6 popup, guard and scroll helpers, the P7 political
## card, the P8 crisis card and the P9 Governance checks are reused.
const P10 := preload("res://app/p10_month_controller.gd")
const ChronicleSlot := preload("res://domain/p10_state.gd")
const Chronicle := preload("res://domain/p10_chronicle.gd")
const ChronicleFeedback := preload("res://ui/p10_feedback.gd")
const ChronicleReplay := preload("res://app/p10_replay_diagnostic.gd")
const RecordFaultIO := preload("res://tests/p10_record_fault_io.gd")
const P10Codec := preload("res://persistence/p10_generation_codec.gd")
const P10PolicySchedule := preload("res://app/p9_replay_diagnostic.gd")
const P10Choices := preload("res://app/p4_replay_diagnostic.gd")
const P10_SCENE := "res://ui/p10_main.tscn"
const CHRONICLE_TAB := 6
const TIMELINE_PAGE := 48
const TECHNICAL := ["roll", "rng", "seed", "draw", "stream", "random", "generation", "sha256"]


func _run() -> void:
	_suite = "test_p10_ui_flow"
	_check_eq(ProjectSettings.get_setting("application/run/main_scene"), P10_SCENE, "player entry is P10")
	for scene in [P9_SCENE, P8_SCENE, P7_SCENE, P6_SCENE, P5_SCENE, "res://ui/p4_main.tscn"]:
		_check(ResourceLoader.exists(scene), "earlier scene retained: " + scene)
	await _play_normal_p10()
	await _play_challenge_p10()
	await _normal_defeat_p10()
	await _record_failure_p10()
	await _long_timeline_p10()
	await _debug_p10()
	await _archive_roundtrips_p10()
	await _layout_p10(BASE, 1.0, Vector4.ZERO)
	await _layout_p10(DESKTOP_16_9, 1.0, Vector4.ZERO)
	await _layout_p10(POCO, POCO_SCALE, Vector4(48, 20, 60, 24))
	await _layout_p10(BASE, 1.0, Vector4(48, 20, 60, 24))
	_finish()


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
	ui.current_handler = _on_current
	viewport.add_child(ui)
	await _frames(4)
	_check(_visible(ui, "ScenarioSelector") and not _visible(ui, "SealButton"), "selector is the opening page")
	_check(ui.get_controller() == null, "the selector opens no save")
	return ui


func _p10(ui) -> P10:
	return ui.get_controller() as P10


func _no_technical(text: String, label: String) -> void:
	var lower := text.to_lower()
	for word in TECHNICAL:
		_check(RegEx.create_from_string("\\b" + word + "\\b").search(lower) == null, "%s: no technical detail %s" % [label, word])
	_check(not lower.contains("{") and not lower.contains("}"), "%s: no raw data" % label)


## The score card shows exactly the saved score and the contingent estimate.
func _check_score_card(ui, label: String) -> void:
	var controller := _p10(ui)
	var run := controller.get_run()
	_check(_visible(ui, "ScoreCard"), label + ": score card on Overview")
	_check_has(_text(ui, "ScoreTitle"), ("Final score %s" if controller.is_terminal() else "Score %s") % ChronicleFeedback.number(run.total), label + ": exact score")
	var estimate := controller.get_score_estimate()
	_check_eq(_visible(ui, "ScoreLine"), not estimate.is_empty(), label + ": estimate only while planning")
	if not estimate.is_empty():
		_check_eq(_text(ui, "ScoreLine"), ChronicleFeedback.estimate_line(estimate), label + ": exact contingent estimate")
		_check_has(_text(ui, "ScoreLine"), "If this Seal survives", label + ": the estimate is contingent")
	_no_technical(_text(ui, "ScoreTitle") + "\n" + _text(ui, "ScoreLine") + "\n" + _text(ui, "ScoreLast"), label)
	_check(_node(ui, "ScenarioCard").get_index() < _node(ui, "ScoreCard").get_index() and _node(ui, "ScoreCard").get_index() < _node(ui, "CrisisCard").get_index(),
		label + ": score card right after the settlement card")


## The Chronicle tab: one row per shown month with its exact saved line.
func _check_timeline(ui, label: String) -> void:
	var controller := _p10(ui)
	var rows := controller.get_chronicle()
	_check(_visible(ui, "ChroniclePage") and not _visible(ui, "SealButton"), label + ": Chronicle page only")
	var from := maxi(0, rows.size() - TIMELINE_PAGE)
	for i in range(from, rows.size()):
		_check_eq(_text(ui, "TimelineRow_%d" % i), ChronicleFeedback.row_line(rows[i]), label + ": timeline row %d" % i)
	_check(_node(ui, "TimelineRow_%d" % rows.size()) == null, label + ": no invented month")
	_check_eq(_text(ui, "ChronicleScore"), ChronicleFeedback.number(controller.get_score()), label + ": Chronicle score")
	_no_technical(_text(ui, "ChronicleFacts") + "\n" + _lines(ui, "HighlightList"), label)


func _play_normal_p10() -> void:
	var dir := _fresh_dir("p10_normal")
	var ui = await _launch(dir)
	for key in ["normal", "scoring", "legacy"]:
		_check(_visible(ui, "Choose_" + key), "selector offers " + key)
	_check_eq(_text(ui, "Choose_scoring"), "Score challenge", "challenge slot named")
	_check(_node(ui, "BackToCurrent") == null and _node(ui, "Slot_legacy") == null, "the archive is not a card")
	_check_has(_text(ui, "RecordsSummary"), "No ended Normal run yet", "no records yet")
	await _tap_node(ui, "Choose_legacy")
	_check_eq(_legacy_calls, 1, "the governance archive opens through its own scene")
	ui.go_back()
	_check_eq(_quit_calls, 1, "Back on the current selector asks to close")
	await _tap_node(ui, "Choose_normal")
	_check_eq(_controller(ui).get_directory(), dir + "/normal", "Normal slot path")
	_check_eq(_text(ui, "HeaderMonth"), "Mar 1250", "header date")
	_check_has(_text(ui, "ScenarioTitle"), "Normal · run 1", "run named")
	_check_has(_text(ui, "Objective"), "Endless scored run", "Normal objective")
	_check_eq(_text(ui, "RestartScenario"), "Abandon run", "an active Normal run can only be abandoned")
	_check_score_card(ui, "Normal March")
	_check_crisis_card(ui, "Normal March")
	await _tap_node(ui, "NavChronicle")
	_check_eq(ui.current_tab(), CHRONICLE_TAB, "Chronicle tab")
	_check_eq(_text(ui, "TimelineHeading"), "No month sealed yet.", "an opening has no history")
	await _tap_node(ui, "NavOverview")
	var estimates := []
	for i in 3:
		estimates.append(_p10(ui).get_score_estimate().points)
		await _seal_exact(ui)
		_check_eq(_p10(ui).get_last_row().points, estimates[i], "Seal %d scores its estimate" % (i + 1))
		_check_score_card(ui, "Normal after Seal %d" % (i + 1))
		_check_has(_text(ui, "ScoreLast"), "Last month", "last month breakdown after Seal %d" % (i + 1))
	var shown := await _open_report(ui)
	_check_eq(_node(ui, "ReportBody").get_child(0).name, &"ReportScore", "the month's score heads the popup")
	_check_eq(_text(ui, "ReportScoreMonth_text"), ChronicleFeedback.detail_rows(_p10(ui).get_last_row())[0][3], "popup score row")
	_no_technical(shown, "popup")
	await _close_report(ui)
	await _tap_node(ui, "NavChronicle")
	_check_timeline(ui, "Normal Chronicle")
	await _tap_node(ui, "TimelineRow_1")
	_check(_visible(ui, "TimelineDetail"), "a tap expands the month")
	var rows: Array = ChronicleFeedback.detail_rows(_p10(ui).get_chronicle()[1])
	for row in rows:
		_check_eq(_text(ui, "TimelineDetail_%s_text" % row[0]), row[3], "expanded summary row " + row[0])
	_check_eq(_node(ui, "TimelineDetail").get_index(), _node(ui, "TimelineRow_1").get_index() + 1, "the summary opens under its month")
	var text := PackedStringArray()
	for control in _descendants(_node(ui, "TimelineDetail")):
		if control is Label:
			text.append((control as Label).text)
	_no_technical("\n".join(text), "expanded month")
	await _tap_node(ui, "TimelineRow_1")
	_check(not _visible(ui, "TimelineDetail"), "a second tap collapses it")
	# Leaving never ends a run.
	await _tap_node(ui, "Scenarios")
	_check(_visible(ui, "ScenarioSelector"), "Scenarios returns to the selector")
	await _tap_node(ui, "Choose_normal")
	_check_eq([_p10(ui).get_run().serial, _p10(ui).get_chronicle().size()], [1, 3], "Scenarios and reopening keep the run")
	await _tap_and_answer(ui, "RestartScenario", false)
	_check_eq(_p10(ui).get_run().serial, 1, "cancelling the abandonment keeps the run")
	await _tap_node(ui, "RestartScenario")
	_check_has(_text(ui, "ConfirmLabel"), "earns no record and no reward", "abandonment is explicit")
	_check_has(_text(ui, "ConfirmLabel"), "never abandons a run", "closing is not abandonment")
	_check_eq(_text(ui, "ConfirmOk"), "Abandon run", "the confirmation names abandonment")
	await _tap_node(ui, "ConfirmOk")
	_check_eq([_p10(ui).get_run().serial, _p10(ui).get_score(), _text(ui, "HeaderMonth")], [2, 0, "Mar 1250"], "abandoned: run 2 from March 1250")
	_check(_p10(ui).get_records().is_empty(), "an abandoned run earns no record")
	await _unmount(ui)


func _play_challenge_p10() -> void:
	var dir := _fresh_dir("p10_challenge")
	var ui = await _launch(dir)
	await _tap_node(ui, "Choose_scoring")
	_check_eq(_controller(ui).get_directory(), dir + "/scoring", "challenge slot path")
	_check_eq(_text(ui, "HeaderMonth"), "Jun 1252", "opens in June 1252")
	_check_has(_text(ui, "Objective"), "Score at least 150 points in 3 sealed months", "the score goal is explicit")
	_check_has(_text(ui, "Objective"), "never enters the Normal records", "practice only")
	_check_eq(_text(ui, "RestartScenario"), "Restart", "the challenge restarts")
	await _tap_node(ui, "NavGovernance")
	await _tap_node(ui, "Policy_taxation_normal")
	await _tap_node(ui, "Policy_rationing_full")
	await _tap_node(ui, "NavPeople")
	await _type_value(ui, "food", "5")
	await _tap_node(ui, "NavOverview")
	_check_has(_text(ui, "ScoreLine"), "If this Seal survives: +50 points.", "the prepared plan would score 50")
	var totals := [50, 101, 152]
	for i in 3:
		await _seal_exact(ui)
		_check_eq(_p10(ui).get_score(), totals[i], "score after Seal %d" % (i + 1))
		_check_score_card(ui, "challenge Seal %d" % (i + 1))
	_check(_p10(ui).is_terminal() and _visible(ui, "RunEndCard"), "the challenge ends with a result")
	_check_eq(_text(ui, "RunEndTitle"), "Challenge complete · 152 points", "result named")
	_check_has(_text(ui, "ScenarioTitle"), "Challenge complete!", "achievement")
	_check_has(_text(ui, "RunRecord"), "never a Normal record", "practice only after the end")
	_check_has(_text(ui, "RunEndFacts"), "3 months sealed, 3 survived", "months shown")
	_check(_visible(ui, "NavChronicle") and not _visible(ui, "NavGovernance"), "the Chronicle stays after the end")
	await _tap_node(ui, "NavChronicle")
	_check_timeline(ui, "completed challenge")
	await _tap_node(ui, "NavOverview")
	await _tap_and_answer(ui, "NewRun", true)
	_check_eq([_p10(ui).get_run().serial, _p10(ui).get_score(), _text(ui, "HeaderMonth")], [2, 0, "Jun 1252"], "a new attempt from June 1252")
	_check(not _visible(ui, "RunEndCard"), "the end card closes with the new attempt")
	for i in 2:
		await _seal_via_ui(ui)
	_check_eq([_p10(ui).get_run().status, _p10(ui).get_score()], ["overthrown", 20], "unchanged: overthrown, June's 20 points kept")
	_check_eq(_text(ui, "RunEndTitle"), "Overthrown · final score 20", "the defeat shows the kept score")
	_check_has(_text(ui, "RunEndReason"), "removed the Lord from power", "nonviolent ending")
	_check_has(_text(ui, "RunEndReason"), "every earlier point is kept", "earlier points kept")
	await _tap_node(ui, "Scenarios")
	_check_has(_text(ui, "RecordsSummary"), "No ended Normal run yet", "the challenge never enters the Normal records")
	await _unmount(ui)


## An ended Normal run, saved by an earlier session (the P9 schedule route).
func _ended_normal_dir(name: String) -> Dictionary:
	var dir := _fresh_dir(name)
	var kind := ChronicleReplay.make_kind("normal")
	var slot: Variant = kind.make_initial_state()
	var outcome := {}
	var errors: Array[String] = []
	for i in ChronicleReplay.SCHEDULE_LIMIT:
		if slot.is_finished():
			break
		var edits := P10Choices.choices_for_month(slot.town.month, slot.town)
		edits.merge(P10PolicySchedule.normal_policy_edits(slot.town.month, slot))
		var plan: Variant = kind.open_plan(slot, errors)
		plan.apply_edits(edits, errors)
		var step: Variant = kind.resolve(slot, plan.freeze())
		if not step.is_ok():
			break
		slot = step.get_state()
		outcome = step.get_outcome()
	_check_eq(slot.status, "overthrown", "prepared Normal run ended")
	var store := StoreScript.new(dir + "/normal", null, P10Codec.new("normal"))
	_check(store.write_generation(slot, outcome).is_committed(), "ended run saved")
	return {"dir": dir, "slot": slot}


func _normal_defeat_p10() -> void:
	var prepared := _ended_normal_dir("p10_defeat")
	var slot: Variant = prepared.slot
	var ui = await _launch(prepared.dir)
	await _tap_node(ui, "Choose_normal")
	_check(_p10(ui).is_terminal() and _visible(ui, "RunEndCard"), "the ended run opens on its result")
	_check_eq(_text(ui, "RunEndTitle"), "Overthrown · final score %s" % ChronicleFeedback.number(slot.total), "final score")
	_check_has(_text(ui, "RunRecord"), "Record saved: run 1", "the record was saved on open")
	_check_eq(_text(ui, "RestartScenario"), "New run", "an ended run offers a new run, not abandonment")
	_check_has(_text(ui, "RunEndFacts"), "%d months sealed, %d survived" % [slot.chronicle.size(), slot.chronicle.size() - 1], "months sealed and survived")
	_check_has(_text(ui, "RunEndFacts"), "Peak population", "peak population")
	_check(ui.visible_lines("RunEndEvents").size() > 0, "key events listed")
	await _tap_node(ui, "OpenChronicle")
	_check_eq(ui.current_tab(), CHRONICLE_TAB, "history after the end")
	_check_timeline(ui, "ended Normal")
	var hidden: int = slot.chronicle.size() - TIMELINE_PAGE
	if hidden > 0:
		_check(_visible(ui, "TimelineEarlier") and _node(ui, "TimelineRow_0") == null, "the earliest months wait behind Show earlier months")
		await _tap_node(ui, "TimelineEarlier")
		_check(_node(ui, "TimelineRow_0") != null and not _visible(ui, "TimelineEarlier"), "every month can be reached")
	var last: int = slot.chronicle.size() - 1
	await _tap_node(ui, "TimelineRow_%d" % last)
	_check_has(_text(ui, "TimelineDetail_score_text"), "removed the Lord from power", "the final month is the overthrow, scored 0")
	_check_has(_text(ui, "RecordsHistory"), "Run 1 · %s" % ChronicleFeedback.points(slot.total), "the record in the Chronicle")
	await _tap_node(ui, "NavOverview")
	await _tap_node(ui, "NewRun")
	_check_has(_text(ui, "ConfirmLabel"), "Run 1 ended with %s; its record is saved in the records." % ChronicleFeedback.points(slot.total), "terminal acknowledgement")
	await _tap_node(ui, "ConfirmOk")
	_check_eq([_p10(ui).get_run().serial, _text(ui, "HeaderMonth"), _p10(ui).get_records().size()], [2, "Mar 1250", 1], "run 2 starts; one record")
	await _tap_node(ui, "Scenarios")
	_check_has(_text(ui, "RecordsSummary"), "Best: Run 1 · %s" % ChronicleFeedback.points(slot.total), "the selector shows the record")
	await _unmount(ui)
	ui = await _launch(prepared.dir)
	_check_has(_text(ui, "RecordsSummary"), "Best: Run 1", "records survive a reopen")
	await _unmount(ui)


func _record_failure_p10() -> void:
	var prepared := _ended_normal_dir("p10_record_fault")
	var io := RecordFaultIO.new()
	io.fail_records = true
	var ui = await _launch(prepared.dir, BASE, 1.0, Vector4.ZERO, io)
	await _tap_node(ui, "Choose_normal")
	_check_has(_text(ui, "RunRecord"), "not saved yet", "an unsaved record is shown")
	_check(_visible(ui, "RetryRecord"), "the record can be saved again")
	await _tap_and_answer(ui, "NewRun", true)
	_check_eq(_p10(ui).get_run().serial, 1, "no new run while the record is not saved")
	_check_has(_text(ui, "RunRecord"), "retry before starting a new run", "the refusal is explained")
	io.fail_records = false
	await _tap_node(ui, "RetryRecord")
	_check_has(_text(ui, "RunRecord"), "Record saved: run 1", "saved on retry")
	_check(not _visible(ui, "RetryRecord"), "no retry once saved")
	await _tap_and_answer(ui, "NewRun", true)
	_check_eq([_p10(ui).get_run().serial, _p10(ui).get_records().size()], [2, 1], "then the new run starts, one record")
	await _unmount(ui)


## A Chronicle of more than 100 months: shown in pages, rebuilt only when it
## changes, and the page still scrolls with inertia.
func _long_timeline_p10() -> void:
	var dir := _fresh_dir("p10_long")
	var kind := ChronicleReplay.make_kind("normal")
	var slot: Variant = kind.make_initial_state()
	var outcome := {}
	var errors: Array[String] = []
	for i in 110:
		var plan: Variant = kind.open_plan(slot, errors)
		if i == 0:
			plan.apply_edits(ChronicleReplay.STEADY, errors)
		var step: Variant = kind.resolve(slot, plan.freeze())
		if not step.is_ok() or step.get_state().is_finished():
			break
		slot = step.get_state()
		outcome = step.get_outcome()
	_check_eq(slot.chronicle.size(), 110, "110 sealed months prepared")
	var store := StoreScript.new(dir + "/normal", null, P10Codec.new("normal"))
	_check(store.write_generation(slot, outcome).is_committed(), "long run saved")
	var ui = await _launch(dir)
	await _tap_node(ui, "Choose_normal")
	await _tap_node(ui, "NavChronicle")
	_check_timeline(ui, "110 months")
	_check(_node(ui, "TimelineRow_61") == null and _node(ui, "TimelineRow_62") != null, "the latest 48 months first")
	var kept := _node(ui, "TimelineRow_100")
	ui._refresh()
	await _frames(1)
	_check(_node(ui, "TimelineRow_100") == kept and is_instance_valid(kept), "rows are not rebuilt while nothing changes")
	await _tap_node(ui, "TimelineEarlier")
	await _tap_node(ui, "TimelineEarlier")
	_check(_node(ui, "TimelineRow_0") != null and not _visible(ui, "TimelineEarlier"), "all 110 months reachable")
	_check_eq(_text(ui, "TimelineRow_0"), ChronicleFeedback.row_line(slot.chronicle[0]), "the first month")
	_check(_node(ui, "Pages").get_combined_minimum_size().x <= _scroll(ui).size.x + 1, "no horizontal clipping with 110 months")
	_scroll(ui).scroll_vertical = 0
	await _frames(2)
	var point := _scroll(ui).get_global_rect().get_center()
	await _swipe(ui, point, Vector2(0, -18), 3, Vector2(0, -900))
	var after := _scroll(ui).scroll_vertical
	await _frames(7)
	_check(after > 0 and _scroll(ui).scroll_vertical > after, "the long timeline coasts after a swipe")
	_check_eq(ui.current_tab(), CHRONICLE_TAB, "a swipe over rows never taps one")
	_check(not _visible(ui, "TimelineDetail"), "no month expanded by the swipe")
	await _unmount(ui)


func _debug_p10() -> void:
	var ui = await _launch(_fresh_dir("p10_debug"))
	await _tap_node(ui, "Choose_scoring")
	await _tap_node(ui, "NavDebug")
	for run in ["ChronicleReplayRun", "PolicyReplayRun", "CrisisReplayRun", "PoliticalReplayRun", "SeasonReplayRun", "ReplayRun"]:
		_check(_visible(ui, run), "replay on Debug: " + run)
	_check_has(_text(ui, "SaveStatus"), "p10 run: ", "run on Debug")
	_check_has(_text(ui, "SaveStatus"), "score estimate: ", "estimate on Debug")
	await _tap_node(ui, "ChronicleReplayRun")
	for i in 3000:
		if not ui.get_chronicle_replay_result().is_empty():
			break
		await _frames(1)
	await _frames(2)
	var status := _text(ui, "ChronicleReplayStatus")
	var pinned := not ChronicleReplay.PINNED_SHA256.is_empty()
	_check(status.contains("MATCH (" if pinned else "SELF-MATCH (") and not status.contains("FAIL"), "chronicle replay status: " + status)
	_check(ui.get_chronicle_replay_result().get("complete", false), "chronicle replay complete")
	_check_eq(_finals(_controller(ui).get_directory()), 1, "replays never write a save")
	await _tap_node(ui, "PolicyReplayRun")
	for i in 1500:
		if not ui.get_policy_replay_result().is_empty():
			break
		await _frames(1)
	await _frames(2)
	_check_has(_text(ui, "PolicyReplayStatus"), "MATCH (94650074)", "P9 policy pin still validated")
	await _tap_node(ui, "NavOverview")
	_check(not _visible(ui, "ChronicleReplayRun"), "no replay controls on Overview")
	await _unmount(ui)


## Real SceneTree round trips: P10 -> Archive (P9) -> Back (button and
## Android Back) -> P10. No slot is opened, so no save is read or written.
func _archive_roundtrips_p10() -> void:
	for how in ["button", "android"]:
		change_scene_to_file(P10_SCENE)
		await _frames(4)
		_check(current_scene != null and current_scene.scene_file_path == P10_SCENE, "P10 is the current scene (%s)" % how)
		if current_scene == null:
			return
		await _tap_current("Choose_legacy")
		await _frames(4)
		_check(current_scene != null and current_scene.scene_file_path == P9_SCENE, "Archive really changes to the P9 scene (%s)" % how)
		if current_scene == null or current_scene.scene_file_path != P9_SCENE:
			break
		_check_eq(_text(current_scene, "ArchiveHeading"), "Governance archive", "governance archive is named")
		for key in ["normal", "governance"]:
			_check(_visible(current_scene, "Choose_" + key), "P9 slot still offered: " + key)
		_check(current_scene.get_controller() == null, "no archived slot is opened by navigating")
		if how == "button":
			await _tap_current("BackToCurrent")
		else:
			current_scene.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
		await _frames(4)
		_check(current_scene != null and current_scene.scene_file_path == P10_SCENE, "Back really returns to P10 (%s)" % how)
	if current_scene != null:
		current_scene.queue_free()
		await _frames(2)


func _layout_p10(view: Vector2, scale: float, insets: Vector4) -> void:
	var ui = await _launch(_fresh_dir("p10_layout"), view, scale, insets)
	var safe := Rect2(insets.x * scale, insets.y * scale, view.x - (insets.x + insets.z) * scale, view.y - (insets.y + insets.w) * scale).grow(1)
	for control in ["Choose_normal", "Choose_scoring", "Choose_legacy", "RecordsCard"]:
		_check(safe.encloses(_node(ui, control).get_global_rect()), "selector fits %s at %s" % [control, view])
	await _tap_node(ui, "Choose_scoring")
	await _seal_exact(ui)
	for nav in ["NavChronicle", "NavGovernance", "NavProjects", "NavPeople", "NavEconomy", "NavDebug", "NavOverview"]:
		await _tap_node(ui, nav)
		_check_eq(_visible(ui, "SealButton"), nav == "NavOverview", "only Overview has seal")
		_check_eq(_visible(ui, "ChroniclePage"), nav == "NavChronicle", "Chronicle page only on its tab")
		_check_eq(_visible(ui, "ScoreCard"), nav == "NavOverview", "score card only on Overview")
		for fixed in ["TopBar", "Scroll", "NavRail", "NavChronicle", "NavGovernance", "Scenarios", "NavDebug", "SealBar"]:
			if _visible(ui, fixed):
				_check(safe.encloses(_node(ui, fixed).get_global_rect()), "%s %s safe at %s" % [nav, fixed, view])
		_check(_node(ui, "Pages").get_combined_minimum_size().x <= _scroll(ui).size.x + 1, "no horizontal clipping " + nav)
	for nav in ["NavOverview", "NavPeople", "NavProjects", "NavEconomy", "NavGovernance", "NavChronicle", "Scenarios", "NavDebug"]:
		var rect := (_node(ui, nav) as Control).get_global_rect()
		_check(rect.size.y >= 44.0 * scale - 1.0, "%s is a full touch target at %s" % [nav, view])
	await _tap_node(ui, "NavChronicle")
	var row := _node(ui, "TimelineRow_0") as Control
	_check(row != null and row.get_global_rect().size.y >= 44.0 * scale - 1.0, "a timeline month is a full touch target at %s" % view)
	await _tap_node(ui, "TimelineRow_0")
	_check(_visible(ui, "TimelineDetail"), "a month expands by touch at %s" % view)
	await _tap_node(ui, "NavOverview")
	var card := _node(ui, "ScoreCard") as Control
	_check(card.get_combined_minimum_size().x <= _scroll(ui).size.x + 1, "score card fits at %s" % view)
	_check(card.size.y < _scroll(ui).size.y, "score card is compact at %s" % view)
	await _check_modal_scroll(ui, view, scale, insets, view.y < 700.0)
	await _unmount(ui)
