extends "res://ui/p9_main_ui.gd"
## P10 Chronicle and score on the P9 governing pages: the same selector,
## Last month popup, political, crisis and policy cards, Governance tab and
## landscape layout, over P10 slots, plus a Chronicle tab in the rail (after
## Governance) that stays available after a run ends.
##
## Overview adds a compact score card (the exact run score, the last sealed
## month's breakdown and the contingent estimate of the current plan: points
## only if the Seal survives) and, once a run has ended, an end-of-run card
## with the reason, final score, months, peaks, key events, the record state
## and an explicit New run. Restart on an active Normal run is an explicit,
## confirmed abandonment that earns no record; closing, Back and Scenarios
## never end a run. The Last month popup adds a Score card.
##
## Chronicle: the run summary, the important events, a compact chronological
## timeline of every sealed month (the latest TIMELINE_PAGE first shown; more
## on request) where a tap expands that month's saved summary in the report
## style, and, for Normal, the records of ended runs. Rows are rebuilt only
## when the saved Chronicle changes. The P9 governing settlements open
## unchanged in their own scene through the quiet Archive button; that
## scene's Back returns here.
const ChronicleController := preload("res://app/p10_month_controller.gd")
const ChronicleSlot := preload("res://domain/p10_state.gd")
const Chronicle := preload("res://domain/p10_chronicle.gd")
const ChronicleFeedback := preload("res://ui/p10_feedback.gd")
const ChronicleReplay := preload("res://app/p10_replay_diagnostic.gd")
const RecordBook := preload("res://app/p10_record_book.gd")
const GOVERNANCE_ARCHIVE_SCENE := "res://ui/p9_main.tscn"
const CHRONICLE_TAB := 6
const TIMELINE_PAGE := 48
const TIMELINE_ROW_HEIGHT := 48.0
const RECENT_RECORDS := 3
const CHRONICLE_DESCRIPTIONS := {
	"normal": "Endless scored run from March 1250. Every sealed month adds to your score; the run ends only when you are overthrown.",
	"scoring": "June 1252, the old lord's burdens. Score at least 150 points in three months. Practice only, never a Normal record.",
}
var _records_label: Label
var _score_card: PanelContainer
var _score_title: Label
var _score_line: Label
var _score_last: Label
var _end_card: PanelContainer
var _end_icon
var _end_title: Label
var _end_reason: Label
var _end_facts: Label
var _end_events: VBoxContainer
var _end_record: Label
var _new_run_button
var _retry_record_button
var _run_notice := ""
var _chronicle_page: Control
var _chronicle_title: Label
var _chronicle_score: Label
var _chronicle_facts: Label
var _highlight_list: VBoxContainer
var _timeline_heading: Label
var _timeline_folded: Label
var _timeline_earlier
var _timeline_rows: VBoxContainer
var _timeline_detail: VBoxContainer
var _timeline_buttons: Dictionary = {}
var _timeline_token := -1
var _timeline_from := -1
var _timeline_shown := TIMELINE_PAGE
var _expanded := -1
var _history_card: PanelContainer
var _history_label: Label
var _chronicle_replay_label: Label
var _chronicle_replay_text := "Chronicle replay: not run"
var _chronicle_replay_result: Dictionary = {}


func _init() -> void:
	save_root = ChronicleController.P10_ROOT


func _ready() -> void:
	if OS.get_cmdline_user_args().has(COMMAND_ARG):
		# In-memory only: no controller, no storage access, no save side effect.
		var result := ReplayDiagnosticScript.run()
		print("towngame P4 replay diagnostic: ", JSON.stringify(diagnostic_summary(result)))
		var seasonal := SeasonReplay.run()
		print("towngame P6 seasonal replay diagnostic: ", JSON.stringify(SeasonReplay.summary(seasonal)))
		var political := PoliticalReplay.run()
		print("towngame P7 political replay diagnostic: ", JSON.stringify(PoliticalReplay.summary(political)))
		var crises := CrisisReplay.run()
		print("towngame P8 crisis replay diagnostic: ", JSON.stringify(CrisisReplay.summary(crises)))
		var policies := PolicyReplay.run()
		print("towngame P9 policy replay diagnostic: ", JSON.stringify(PolicyReplay.summary(policies)))
		var chronicle := ChronicleReplay.run()
		print("towngame P10 chronicle replay diagnostic: ", JSON.stringify(ChronicleReplay.summary(chronicle)))
		get_tree().quit(0 if result.ok and seasonal.ok and political.ok and crises.ok and policies.ok and chronicle.ok else 1)
		return
	super._ready()


func _build_selector() -> Control:
	var list := _vbox(12, "ScenarioSelector")
	list.alignment = BoxContainer.ALIGNMENT_CENTER
	var heading := _hbox(12)
	heading.add_child(_icon("home", ThemeScript.ACCENT, 34))
	heading.add_child(_label("TownGame", "NumberLabel"))
	heading.add_child(_label("Choose a settlement", "SectionLabel"))
	heading.add_child(_spacer())
	# Compact and quiet: the governing settlements are an archive, not a third choice.
	heading.add_child(_button("Archive", "Choose_legacy", _open_legacy, "quiet", "next"))
	list.add_child(heading)
	list.add_child(_label("Each settlement saves separately. Choose one to start or continue from its last save; leaving never ends a run.", "MutedLabel", "", true))
	for key in ChronicleSlot.P10_SLOTS:
		var normal: bool = key == "normal"
		list.add_child(_slot_card(key, ChronicleSlot.P10_SLOTS[key], "SCORED RUN" if normal else "SCORE CHALLENGE", CHRONICLE_DESCRIPTIONS[key],
			_choose.bind(key), "primary" if normal else "normal", "home" if normal else "check"))
	var records := _card("Normal run records", "RecordsCard", "check")
	_records_label = _label("", "MutedLabel", "RecordsSummary", true)
	_body(records).add_child(_records_label)
	list.add_child(records)
	return list


func _build() -> void:
	super._build()
	_chronicle_page = _build_chronicle()
	_scroll.get_child(0).add_child(_chronicle_page)
	_pages.append(_chronicle_page)
	_make_passive(_chronicle_page)


## Chronicle sits after Governance, before Scenarios and the quiet Debug.
func _build_nav() -> Control:
	var rail := super._build_nav()
	var button = _button("Chronicle", "NavChronicle", show_tab.bind(CHRONICLE_TAB), "nav", "check")
	button.left_aligned = true
	button.font_size = ThemeScript.FS_BODY
	rail.add_child(button)
	rail.move_child(button, 5)
	_nav_buttons.append(button)
	return rail


func _build_chronicle() -> Control:
	var page := _vbox(10, "ChroniclePage")
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var summary := _card("", "ChronicleSummary")
	var body := _body(summary)
	var head := _hbox(10)
	head.add_child(_icon("check", ThemeScript.ACCENT, 26))
	_chronicle_title = _label("", "SectionLabel", "ChronicleTitle", true)
	head.add_child(_chronicle_title)
	_chronicle_score = _label("", "NumberLabel", "ChronicleScore")
	head.add_child(_chronicle_score)
	body.add_child(head)
	_chronicle_facts = _label("", "", "ChronicleFacts", true)
	body.add_child(_chronicle_facts)
	body.add_child(_label(ChronicleFeedback.rule_line(), "MutedLabel", "ChronicleRule", true))
	page.add_child(summary)
	var highlights := _card("Important events", "ChronicleHighlights", "warn", ThemeScript.WARN)
	_highlight_list = _line_list("HighlightList")
	_body(highlights).add_child(_highlight_list)
	page.add_child(highlights)
	var timeline := _card("Month by month", "ChronicleTimeline", "next")
	var tbody := _body(timeline)
	_timeline_heading = _label("", "MutedLabel", "TimelineHeading", true)
	tbody.add_child(_timeline_heading)
	_timeline_folded = _label("", "MutedLabel", "TimelineFolded", true)
	tbody.add_child(_timeline_folded)
	_timeline_earlier = _button("Show earlier months", "TimelineEarlier", _on_timeline_earlier, "quiet", "up")
	_timeline_earlier.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	tbody.add_child(_timeline_earlier)
	_timeline_rows = _vbox(4, "TimelineRows")
	tbody.add_child(_timeline_rows)
	_timeline_detail = _vbox(6, "TimelineDetail")
	_timeline_detail.visible = false
	_timeline_rows.add_child(_timeline_detail)
	page.add_child(timeline)
	_history_card = _card("Normal run records", "ChronicleRecords", "check")
	_history_label = _label("", "", "RecordsHistory", true)
	_body(_history_card).add_child(_history_label)
	page.add_child(_history_card)
	return page


func _build_overview() -> Control:
	var page := super._build_overview()
	_score_card = _card("", "ScoreCard")
	var body := _body(_score_card)
	var head := _hbox(10)
	head.add_child(_icon("check", ThemeScript.ACCENT, 26))
	_score_title = _label("", "SectionLabel", "ScoreTitle", true)
	head.add_child(_score_title)
	body.add_child(head)
	_score_line = _label("", "", "ScoreLine", true)
	body.add_child(_score_line)
	_score_last = _label("", "MutedLabel", "ScoreLast", true)
	body.add_child(_score_last)
	page.add_child(_score_card)
	page.move_child(_score_card, page.get_node("ScenarioCard").get_index() + 1)
	_end_card = _card("", "RunEndCard")
	var end := _body(_end_card)
	var end_head := _hbox(10)
	_end_icon = _icon("flat", ThemeScript.ACCENT, 26, "RunEndIcon")
	end_head.add_child(_end_icon)
	_end_title = _label("", "SectionLabel", "RunEndTitle", true)
	end_head.add_child(_end_title)
	end.add_child(end_head)
	_end_reason = _label("", "", "RunEndReason", true)
	end.add_child(_end_reason)
	_end_facts = _label("", "MutedLabel", "RunEndFacts", true)
	end.add_child(_end_facts)
	_end_events = _line_list("RunEndEvents")
	end.add_child(_end_events)
	_end_record = _label("", "ValueLabel", "RunRecord", true)
	end.add_child(_end_record)
	var actions := _flow("RunEndActions")
	_new_run_button = _button("New run", "NewRun", _ask_new_run, "primary", "next")
	actions.add_child(_new_run_button)
	_retry_record_button = _button("Save record again", "RetryRecord", _on_retry_record, "normal", "check")
	actions.add_child(_retry_record_button)
	actions.add_child(_button("Open Chronicle", "OpenChronicle", show_tab.bind(CHRONICLE_TAB), "quiet", "check"))
	end.add_child(actions)
	page.add_child(_end_card)
	page.move_child(_end_card, page.get_node("ScenarioCard").get_index() + 1)
	return page


func _build_debug() -> Control:
	var page := super._build_debug()
	var card := _card("Chronicle replay", "ChronicleReplayCard")
	var body := _body(card)
	var row := _hbox(10)
	row.add_child(_button("Run chronicle replay", "ChronicleReplayRun", _on_chronicle_replay_pressed, "normal"))
	_chronicle_replay_label = _label(_chronicle_replay_text, "DebugLabel", "ChronicleReplayStatus", true)
	_chronicle_replay_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_chronicle_replay_label)
	body.add_child(row)
	body.add_child(_label("In-memory P10 replay of three Score challenge routes, a %d-month steady Normal run and the P9 Normal schedule, run twice; it never opens a save." % ChronicleReplay.STEADY_MONTHS,
		"DebugLabel", "ChronicleReplayNote", true))
	page.add_child(card)
	page.move_child(card, 5)
	return page


func _choose(key: String) -> void:
	if not _selector.visible:
		return
	_scenario = ChronicleController.new(key, save_root, storage_io)
	_controller = _scenario
	_scenario.open()
	_selector.hide()
	_settlement.show()
	_show_raw = false
	_seal_locked = false
	_policy_notice_text = ""
	_run_notice = ""
	_reset_timeline()
	show_overview()


func _reset_timeline() -> void:
	_timeline_token = -1
	_timeline_shown = TIMELINE_PAGE
	_expanded = -1


## The archive is the P9 governing selector scene (which keeps its own P8 archive).
func _open_legacy() -> void:
	if not _selector.visible:
		return
	if legacy_handler.is_valid():
		legacy_handler.call()
	else:
		get_tree().change_scene_to_file(GOVERNANCE_ARCHIVE_SCENE)


## This is the current selector: Back on it asks to close.
func go_back() -> void:
	if _selector != null and _selector.visible and not _report_open():
		_quit()
		return
	super.go_back()


func _return_to_selector() -> void:
	super._return_to_selector()
	_render_records()


## Concise Normal records on the selector, read only (nothing is written).
func _render_records() -> void:
	if _records_label == null:
		return
	var book := RecordBook.new(ChronicleController.records_directory(save_root), storage_io)
	if book.reload():
		_set_text(_records_label, ChronicleFeedback.records_text(book.get_records(), RECENT_RECORDS))
	else:
		_set_text(_records_label, "The Normal run records cannot be read right now.")


func get_chronicle_replay_result() -> Dictionary:
	return _chronicle_replay_result


func _chronicle() -> ChronicleController:
	return _scenario as ChronicleController


func _name_of_slot() -> String:
	return ChronicleSlot.P10_SLOTS[_chronicle().get_slot_key()]


func show_tab(tab: int) -> void:
	if tab != CHRONICLE_TAB:
		super.show_tab(tab)
		return
	# Available at an end too: the history of an ended run stays readable.
	if _scenario == null or _report_open() or _overlay == null or _overlay.visible:
		return
	_end_edit(true)
	_tab = tab
	_notice = ""
	_alloc_notice.clear()
	_policy_notice_text = ""
	var touch_scroll := _scroll as ScrollScript
	touch_scroll.stop_inertia("navigation")
	_refresh()
	touch_scroll.scroll_vertical = 0
	set_process(false)


func layout_report() -> Dictionary:
	if _tab != CHRONICLE_TAB:
		return super.layout_report()
	return {
		"size": size / _ui_scale, "scale": _ui_scale, "compact": _compact, "tiny": _tiny, "narrow": _narrow,
		"insets": _insets, "tab": "Chronicle",
	}


## Eight rail entries (seven tabs and Scenarios): every entry stays at least
## 46 logical px tall inside the safe area at a 590 logical px landscape
## height with insets.
func _apply_layout() -> void:
	super._apply_layout()
	if _nav_rail == null or _switch == null:
		return
	var height := 46.0 if _compact or _tiny else 48.0
	_nav_rail.add_theme_constant_override("separation", int(_px(2.0 if _tiny else (3.0 if _compact else 4.0))))
	for button in _nav_buttons:
		button.custom_minimum_size = Vector2(_px(height), _px(height))
	_switch.custom_minimum_size = Vector2(_px(height), _px(height))


func _refresh() -> void:
	if _scenario == null:
		return
	super._refresh()
	_nav_buttons[CHRONICLE_TAB].visible = true
	if _tab == CHRONICLE_TAB:
		_render_chronicle()


# --- Runs ------------------------------------------------------------------------

func _ask_restart() -> void:
	if _scenario == null or _scenario.get_phase() != ControllerScript.Phase.READY or _overlay.visible or _report_open():
		return
	var controller := _chronicle()
	var token := controller.get_seal_token()
	var run := controller.get_run()
	if controller.is_terminal():
		_ask_new_run()
	elif controller.get_slot_key() == "normal":
		_ask("Abandon Normal run %d? An abandoned run earns no record and no reward, and its %s are not kept. A new run starts in March 1250. Closing the game, Back or choosing another settlement never abandons a run." % [
			run.serial, ChronicleFeedback.points(run.total)], "Abandon run", _new_run.bind(controller, token, true))
	else:
		_ask("Restart the Score challenge from June 1252? This attempt's %s are discarded. The challenge is practice only and never enters the Normal records." % ChronicleFeedback.points(run.total),
			"Restart challenge", _new_run.bind(controller, token, false))


## Acknowledges an ended run and starts the next one.
func _ask_new_run() -> void:
	if _scenario == null or not _scenario.is_terminal() or _scenario.get_phase() != ControllerScript.Phase.READY or _overlay.visible or _report_open():
		return
	var controller := _chronicle()
	var run := controller.get_run()
	var text := "Start a new Score challenge attempt from June 1252?"
	if controller.get_slot_key() == "normal":
		var kept := "is saved in the records" if controller.get_record_state() == "saved" else "will be saved first"
		text = "Start a new Normal run from March 1250? Run %d ended with %s; its record %s." % [run.serial, ChronicleFeedback.points(run.total), kept]
	_ask(text, "Start new run", _new_run.bind(controller, controller.get_seal_token(), false))


func _new_run(selected: ChronicleController, token: int, abandon: bool) -> void:
	if _scenario != selected:
		return
	_run_notice = ""
	if not selected.start_new_run(token, abandon) and selected.get_phase() == ControllerScript.Phase.READY:
		_run_notice = "\n".join(PackedStringArray(selected.get_errors()))
	_seal_locked = false
	_reset_timeline()
	show_overview()


func _on_retry_record() -> void:
	if _scenario == null or _overlay.visible or _report_open():
		return
	_run_notice = "" if _chronicle().retry_record() else "\n".join(PackedStringArray(_chronicle().get_record_errors()))
	_refresh()


# --- Overview ----------------------------------------------------------------------

func _render_overview(ov: Dictionary, baseline: StateScript, planning: bool, projects: Array[Dictionary], ap: Dictionary, pending: Dictionary) -> void:
	super._render_overview(ov, baseline, planning, projects, ap, pending)
	_render_score_card()
	_render_run_end()
	_render_chronicle_objective(baseline)


func _render_score_card() -> void:
	var controller := _chronicle()
	var run := controller.get_run()
	_score_card.visible = not run.is_empty()
	if run.is_empty():
		return
	var ended := controller.is_terminal()
	_set_text(_score_title, ("Final score %s" if ended else "Score %s") % ChronicleFeedback.number(run.total)
		+ "  ·  %s run %d" % [_name_of_slot(), run.serial])
	var estimate := controller.get_score_estimate()
	var line := ChronicleFeedback.estimate_line(estimate) if not ended else ""
	_set_text(_score_line, line)
	_score_line.visible = not line.is_empty()
	var last := controller.get_last_row()
	var text := ""
	if not last.is_empty():
		text = "Last month (%s): %s" % [ChronicleFeedback.date(last.index), "+%s. %s" % [ChronicleFeedback.points(last.points), ChronicleFeedback.breakdown_line(last)]
			if last.survived else "0 points: the Seal ended in an overthrow."]
	_set_text(_score_last, text)
	_score_last.visible = not text.is_empty()


func _render_run_end() -> void:
	var controller := _chronicle()
	var ended := controller.is_terminal()
	_end_card.visible = ended
	_set_button_text(_restart, "New run" if ended else ("Abandon run" if controller.get_slot_key() == "normal" else "Restart"))
	if not ended:
		return
	var run := controller.get_run()
	var summary := controller.get_run_summary()
	var key := controller.get_slot_key()
	var status: String = run.status
	_end_icon.set_icon("cross" if status in ["overthrown", "failed"] else "check",
		ThemeScript.LOSS if status in ["overthrown", "failed"] else ThemeScript.GAIN)
	_set_text(_end_title, ChronicleFeedback.end_title(key, status, run.total))
	_set_text(_end_reason, ChronicleFeedback.end_reason(key, status, controller.get_last_row()))
	_set_text(_end_facts, "\n".join(ChronicleFeedback.summary_lines(summary)))
	var events := []
	for entry in ChronicleFeedback.highlights(controller.get_chronicle(), 3):
		events.append([entry[0], entry[1], _tone(entry[2])])
	_set_rows(_end_events, events, "")
	_end_events.visible = not events.is_empty()
	var record := ""
	var state := controller.get_record_state()
	if key == "normal":
		record = "Record saved: run %d with %s." % [run.serial, ChronicleFeedback.points(run.total)] if state == "saved" \
			else "The record of this run is not saved yet. Save it again before starting a new run."
	else:
		record = "Practice attempt: the Score challenge is never a Normal record."
	if not _run_notice.is_empty():
		record += "\n" + _run_notice
	_set_text(_end_record, record)
	_set_variation(_end_record, "WarnLabel" if state == "pending" or not _run_notice.is_empty() else "ValueLabel")
	_retry_record_button.visible = key == "normal" and state == "pending"
	_new_run_button.disabled = not _can_start_run()


func _can_start_run() -> bool:
	return _scenario != null and _scenario.get_phase() == ControllerScript.Phase.READY and not _scenario.is_busy()


func _render_chronicle_objective(baseline: StateScript) -> void:
	var controller := _chronicle()
	var run := controller.get_run()
	if baseline == null or run.is_empty():
		return
	var key := controller.get_slot_key()
	var status: String = run.status
	_title.text = "%s · run %d" % [_name_of_slot(), run.serial]
	if status != "active":
		_title.text += "  ·  " + ChronicleFeedback.STATUS_LABELS[status] + ("!" if status == "complete" else "")
		_objective.text = ChronicleFeedback.end_reason(key, status, controller.get_last_row())
		if status == "overthrown":
			_objective.text += " Read the Chronicle, then start a new run."
		return
	if key == "scoring":
		_objective.text = ChronicleFeedback.challenge_line(controller.get_challenge())
	else:
		_objective.text = "Endless scored run. Every sealed month you survive adds to the score; an overthrow ends the run and is recorded. Shortages and resented policies raise Unrest; at %d or more every Seal carries a chance of overthrow." % Politics.SAFE_BELOW


## The month's score heads the popup; the Chronicle keeps every earlier one.
func _fill_report(model: Dictionary) -> void:
	super._fill_report(model)
	var last := _chronicle().get_last_row()
	if last.is_empty():
		return
	var card := _report_card("Score", "ReportScore", "check")
	_report_body.move_child(card, 0)
	var rows: Array = ChronicleFeedback.detail_rows(last)
	var first: Array = rows[0]
	_report_row(_body(card), "ReportScoreMonth", first[1], _tone(first[2]), first[3])
	_report_row(_body(card), "ReportScoreRun", "next", ThemeScript.MUTED, "Run score %s after %d month%s." % [
		ChronicleFeedback.number(last.total), _chronicle().get_run().months, "" if _chronicle().get_run().months == 1 else "s"])


# --- Chronicle ---------------------------------------------------------------------

func _render_chronicle() -> void:
	var controller := _chronicle()
	var run := controller.get_run()
	if run.is_empty():
		return
	var rows := controller.get_chronicle()
	var folded := controller.get_folded()
	var summary := controller.get_run_summary()
	_set_text(_chronicle_title, "%s · run %d · %s" % [_name_of_slot(), run.serial, ChronicleFeedback.STATUS_LABELS[run.status]])
	_set_text(_chronicle_score, ChronicleFeedback.number(run.total))
	_set_text(_chronicle_facts, "\n".join(ChronicleFeedback.summary_lines(summary)))
	var highlights := []
	for entry in ChronicleFeedback.highlights(rows, 8):
		highlights.append([entry[0], entry[1], _tone(entry[2])])
	if highlights.is_empty():
		highlights.append(["Nothing notable yet: quiet, fully supplied months.", "check", ThemeScript.MUTED])
	_set_rows(_highlight_list, highlights, "")
	var token := controller.get_seal_token()
	var from := maxi(0, rows.size() - _timeline_shown)
	if token != _timeline_token or from != _timeline_from:
		_rebuild_timeline(rows, from)
		_timeline_token = token
		_timeline_from = from
	_set_text(_timeline_heading, "No month sealed yet." if rows.is_empty() else "%d month%s in order, oldest first; tap a month for its summary." % [
		rows.size() - from, "" if rows.size() - from == 1 else "s"] + ("" if from == 0 else " %d earlier month%s hidden." % [from, "" if from == 1 else "s"]))
	_timeline_earlier.visible = from > 0
	var hidden: int = folded.months
	_timeline_folded.visible = hidden > 0
	_set_text(_timeline_folded, "" if hidden == 0 else "The first %d months are summarised: %s, peak %d people, %d crises, %d buildings finished." % [
		hidden, ChronicleFeedback.points(folded.points), folded.peak_population, folded.crises, folded.completed])
	_render_detail(rows)
	var normal := controller.get_slot_key() == "normal"
	_history_card.visible = normal
	if normal:
		var records := controller.get_records()
		var lines := PackedStringArray()
		for i in range(records.size() - 1, -1, -1):
			lines.append(ChronicleFeedback.record_line(records[i]))
		_set_text(_history_label, "\n".join(lines) if not lines.is_empty() else ChronicleFeedback.records_text([], 0))


## One tap button per shown month; rebuilt only when the saved Chronicle or
## the shown range changes, never while the player only reads or plans.
func _rebuild_timeline(rows: Array, from: int) -> void:
	_timeline_detail.visible = false
	if _timeline_detail.get_parent() != null:
		_timeline_detail.get_parent().remove_child(_timeline_detail)
	for child in _timeline_rows.get_children():
		_timeline_rows.remove_child(child)
		child.queue_free()
	_timeline_buttons.clear()
	for i in range(from, rows.size()):
		var month: Dictionary = rows[i]
		var important := Chronicle.is_important(month)
		var button = _button(ChronicleFeedback.row_line(month), "TimelineRow_%d" % i, _on_timeline_row.bind(i),
			"normal" if important else "quiet", ChronicleFeedback.row_icon(month))
		button.left_aligned = true
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(0, _px(TIMELINE_ROW_HEIGHT))
		_timeline_rows.add_child(button)
		_timeline_buttons[i] = button
	_timeline_rows.add_child(_timeline_detail)
	if _expanded >= rows.size() or _expanded < from:
		_expanded = -1


func _render_detail(rows: Array) -> void:
	for index in _timeline_buttons:
		_timeline_buttons[index].selected = index == _expanded
	_timeline_detail.visible = _expanded >= 0
	for child in _timeline_detail.get_children():
		_timeline_detail.remove_child(child)
		child.queue_free()
	if _expanded < 0 or not _timeline_buttons.has(_expanded):
		return
	var month: Dictionary = rows[_expanded]
	_timeline_rows.move_child(_timeline_detail, (_timeline_buttons[_expanded] as Control).get_index() + 1)
	var heading := _label("%s sealed" % ChronicleFeedback.date(month.index), "SectionLabel", "TimelineDetailDate")
	_timeline_detail.add_child(heading)
	for row in ChronicleFeedback.detail_rows(month):
		_report_row(_timeline_detail, "TimelineDetail_" + row[0], row[1], _tone(row[2]), row[3])
	_make_passive(_timeline_detail)


func _tone(name: String) -> Color:
	match name:
		"gain":
			return ThemeScript.GAIN
		"warn":
			return ThemeScript.WARN
		"loss":
			return ThemeScript.LOSS
	return ThemeScript.MUTED


func _on_timeline_row(index: int) -> void:
	if _scenario == null or _overlay.visible or _report_open() or _tab != CHRONICLE_TAB:
		return
	_expanded = -1 if _expanded == index else index
	_render_detail(_chronicle().get_chronicle())


func _on_timeline_earlier() -> void:
	if _scenario == null or _overlay.visible or _report_open():
		return
	_timeline_shown += TIMELINE_PAGE
	_refresh()


# --- Debug -------------------------------------------------------------------------

func _render_debug(baseline: StateScript) -> void:
	super._render_debug(baseline)
	_set_text(_chronicle_replay_label, _chronicle_replay_text)
	var controller := _chronicle()
	var lines := PackedStringArray([_save_label.text])
	lines.append("p10 run: " + JSON.stringify(controller.get_run(), "", true))
	lines.append("chronicle months kept: %d, folded: %d, record: %s" % [controller.get_chronicle().size(), controller.get_folded().months,
		controller.get_record_state()])
	lines.append("score estimate: " + JSON.stringify(controller.get_score_estimate(), "", true))
	_set_text(_save_label, "\n".join(lines))


func _on_chronicle_replay_pressed() -> void:
	_chronicle_replay_text = "Chronicle replay: running"
	_refresh()
	await get_tree().process_frame
	_chronicle_replay_result = ChronicleReplay.run()
	_chronicle_replay_text = ChronicleReplay.format_status(_chronicle_replay_result)
	_refresh()
