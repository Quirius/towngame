extends "res://ui/p4_main_ui.gd"
## P6 seasonal settlements on the P4 landscape pages and plan controls, with
## the P5 selector, restart and report pattern. No slot is opened until
## selected. The open month's date, exact weather and effects are shown before
## planning; the future is shown only as a broad outlook. The earlier P5
## settlements open unchanged in their own scene.
const Seasons := preload("res://app/p6_month_controller.gd")
const Climate := preload("res://domain/p6_climate.gd")
const Feedback := preload("res://ui/p5_feedback.gd")
const SeasonFeedback := preload("res://ui/p6_feedback.gd")
const SeasonReplay := preload("res://app/p6_replay_diagnostic.gd")
const LEGACY_SCENE := "res://ui/p5_main.tscn"
const DESCRIPTIONS := {
	"normal": "Endless, from March 1250. Each month's weather is known before you plan.",
	"winter": "October 1250. A harsh winter is coming: keep food and heat met from December to February.",
}

var save_root := Seasons.ROOT
var storage_io: StorageIO
## Replaces the scene change to the earlier settlements (tests).
var legacy_handler: Callable = Callable()
var _selector: Control
var _settlement: Control
var _scenario: Seasons
var _title: Label
var _objective: Label
var _report: Label
var _report_card: Control
var _forecast_heading: Label
var _season_card: Control
var _season_title: Label
var _season_effects: Label
var _season_outlook: Label
var _season_reserve: Label
var _season_replay_label: Label
var _season_replay_text := "Seasonal replay: not run"
var _season_replay_result: Dictionary = {}
var _restart
var _switch


func _ready() -> void:
	if OS.get_cmdline_user_args().has(COMMAND_ARG):
		# In-memory only: no controller, no storage access, no save side effect.
		var result := ReplayDiagnosticScript.run()
		print("towngame P4 replay diagnostic: ", JSON.stringify(diagnostic_summary(result)))
		var seasonal := SeasonReplay.run()
		print("towngame P6 seasonal replay diagnostic: ", JSON.stringify(SeasonReplay.summary(seasonal)))
		get_tree().quit(0 if result.ok and seasonal.ok else 1)
		return
	if _ui_scale <= 0.0:
		_ui_scale = 1.0
	get_tree().set_auto_accept_quit(false)
	get_tree().set_quit_on_go_back(false)
	theme = ThemeScript.build(_ui_scale)
	_build()
	_settlement = _margin.get_child(0)
	_selector = _build_selector()
	_margin.add_child(_selector)
	resized.connect(_apply_layout)
	_apply_layout()
	_return_to_selector()


func _build_selector() -> Control:
	var list := _vbox(14, "ScenarioSelector")
	list.alignment = BoxContainer.ALIGNMENT_CENTER
	var heading := _hbox(12)
	heading.add_child(_icon("home", ThemeScript.ACCENT, 34))
	heading.add_child(_label("TownGame", "NumberLabel"))
	heading.add_child(_label("Choose a settlement", "SectionLabel"))
	list.add_child(heading)
	list.add_child(_label("Each settlement saves separately. Choose one to start or continue from its last save.", "MutedLabel", "", true))
	for key in Seasons.Slot.TITLES:
		var normal: bool = key == "normal"
		list.add_child(_slot_card(key, Seasons.Slot.TITLES[key], "SANDBOX" if normal else "CHALLENGE", DESCRIPTIONS[key],
			_choose.bind(key), "primary" if normal else "normal", "home" if normal else "wood"))
	list.add_child(_slot_card("legacy", "Earlier settlements", "M1", "Opens the M1 Normal, Heating shortage and Construction saves unchanged. Reopen TownGame to return.",
		_open_legacy, "quiet", "next"))
	return list


func _slot_card(key: String, title: String, badge: String, text: String, handler: Callable, style: String, icon_kind: String) -> Control:
	var card := _card("", "Slot_" + key)
	var row := _hbox(18)
	var button = _button(title, "Choose_" + key, handler, style, icon_kind)
	button.custom_minimum_size.x = _px(275)
	row.add_child(button)
	var info := _vbox(2)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_child(_label(badge, "BadgeLabel"))
	info.add_child(_label(text, "", "", true))
	row.add_child(info)
	_body(card).add_child(row)
	return card


func _build_overview() -> Control:
	var page := super._build_overview()
	var card := _card("", "ScenarioCard")
	var row := _hbox(12)
	var info := _vbox(3)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title = _label("", "SectionLabel", "ScenarioTitle", true)
	_objective = _label("", "", "Objective", true)
	info.add_child(_title)
	info.add_child(_objective)
	row.add_child(info)
	_restart = _button("Restart", "RestartScenario", _ask_restart, "quiet")
	row.add_child(_restart)
	_body(card).add_child(row)
	page.add_child(card)
	page.move_child(card, 0)
	_season_card = _card("", "SeasonCard")
	var season := _body(_season_card)
	_season_title = _label("", "SectionLabel", "SeasonTitle", true)
	_season_effects = _label("", "", "SeasonEffects", true)
	_season_outlook = _label("", "MutedLabel", "SeasonOutlook", true)
	_season_reserve = _label("", "WarnLabel", "ReserveWarning", true)
	for label in [_season_title, _season_effects, _season_reserve, _season_outlook]:
		season.add_child(label)
	page.add_child(_season_card)
	page.move_child(_season_card, 1)
	_report_card = _card("Last sealed month", "MonthlyReport", "check", ThemeScript.GAIN)
	_report = _label("", "", "ReportText", true)
	_body(_report_card).add_child(_report)
	page.add_child(_report_card)
	page.move_child(_report_card, 2)
	_forecast_heading = _label("", "SectionLabel", "ForecastHeading", true)
	page.add_child(_forecast_heading)
	page.move_child(_forecast_heading, 3)
	return page


func _build_nav() -> Control:
	var rail := super._build_nav()
	_switch = _button("Scenarios", "Scenarios", _ask_switch, "normal")
	rail.add_child(_switch)
	rail.move_child(_switch, 4)
	return rail


func _build_debug() -> Control:
	var page := super._build_debug()
	var card := _card("Seasonal replay", "SeasonReplayCard")
	var body := _body(card)
	var row := _hbox(10)
	row.add_child(_button("Run seasonal replay", "SeasonReplayRun", _on_season_replay_pressed, "normal"))
	_season_replay_label = _label(_season_replay_text, "DebugLabel", "SeasonReplayStatus", true)
	_season_replay_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_season_replay_label)
	body.add_child(row)
	body.add_child(_label("In-memory %d-month P6 Normal replay, run twice; it never opens a save." % SeasonReplay.MONTHS, "DebugLabel", "SeasonReplayNote", true))
	page.add_child(card)
	page.move_child(card, 1)
	return page


func _choose(key: String) -> void:
	if not _selector.visible:
		return
	_scenario = Seasons.new(key, save_root, storage_io)
	_controller = _scenario
	_scenario.open()
	_selector.hide()
	_settlement.show()
	_show_raw = false
	_seal_locked = false
	show_overview()


func _open_legacy() -> void:
	if not _selector.visible:
		return
	if legacy_handler.is_valid():
		legacy_handler.call()
	else:
		get_tree().change_scene_to_file(LEGACY_SCENE)


func _ask_switch() -> void:
	if _scenario == null or _scenario.is_busy() or _overlay.visible:
		return
	_end_edit(true)
	if _scenario.get_phase() in [ControllerScript.Phase.SAVE_FAILED, ControllerScript.Phase.RECONCILE_REQUIRED]:
		return
	if _scenario.pending_changes().is_empty():
		_return_to_selector()
	else:
		_ask("Leave %s? Unsealed plans will be discarded. Your last saved month stays intact." % _name_of_slot(),
			"Discard and leave", _return_to_selector)


func _return_to_selector() -> void:
	(_scroll as ScrollScript).stop_inertia("navigation")
	set_process(false)
	_settlement.hide()
	_selector.show()
	_controller = null
	_scenario = null
	_tab = Tab.OVERVIEW


func go_back() -> void:
	if _selector == null:
		return
	if _selector.visible:
		_quit()
	elif _overlay.visible or not _editing_key.is_empty() or _tab != Tab.OVERVIEW:
		super.go_back()
	else:
		_ask_switch()


func get_season_replay_result() -> Dictionary:
	return _season_replay_result


func _name_of_slot() -> String:
	return Seasons.Slot.TITLES[_scenario.get_scenario()]


func _ask_restart() -> void:
	if _scenario == null or _scenario.get_phase() != ControllerScript.Phase.READY or _overlay.visible:
		return
	_ask("Restart %s from its original settlement? All progress and unsealed plans in this settlement will be lost. Other settlements stay saved." % _name_of_slot(),
		"Restart " + _name_of_slot(), _restart_slot.bind(_scenario, _scenario.get_seal_token()))


func _restart_slot(selected: Seasons, token: int) -> void:
	if _scenario != selected:
		return
	_scenario.restart_confirmed(token)
	_seal_locked = false
	show_overview()


func _on_discard_pressed() -> void:
	if _scenario.restarting() and _scenario.get_phase() == ControllerScript.Phase.SAVE_FAILED:
		_ask("Keep the previous settlement and discard this unsaved restart?", "Keep settlement", _discard_failed_save)
	else:
		super._on_discard_pressed()


func _render_banner(phase: int, busy: bool, baseline: StateScript) -> void:
	super._render_banner(phase, busy, baseline)
	_switch.disabled = busy or phase in [ControllerScript.Phase.SAVE_FAILED, ControllerScript.Phase.RECONCILE_REQUIRED]
	_restart.disabled = busy or phase != ControllerScript.Phase.READY
	if _scenario.restarting() and phase in [ControllerScript.Phase.SAVE_FAILED, ControllerScript.Phase.RECONCILE_REQUIRED]:
		_banner_title.text = "Restart not confirmed"
		_banner_text.text = "Check the save before continuing." if phase == ControllerScript.Phase.RECONCILE_REQUIRED else "Retry the restart or discard it to keep your settlement."
	elif phase == ControllerScript.Phase.SAVE_FAILED and baseline != null:
		_banner_title.text = "%s could not be saved" % Climate.date_label(_scenario.get_climate())


func _render_header(baseline: StateScript, ap: Dictionary) -> void:
	super._render_header(baseline, ap)
	var view: Dictionary = _scenario.get_climate() if _scenario != null else {}
	if not view.is_empty():
		_set_text(_header_month, Climate.short_date(view))
		_set_text(_header_captions[0], Climate.SEASON_LABELS[view.season])


func _can_edit() -> bool:
	return super._can_edit() and not _scenario.is_terminal()


func show_tab(tab: int) -> void:
	if _scenario == null or (_scenario.is_terminal() and tab not in [Tab.OVERVIEW, Tab.DEBUG]):
		return
	super.show_tab(tab)


func _refresh() -> void:
	if _scenario == null:
		return
	super._refresh()
	var ended := _scenario.is_terminal()
	_seal_bar.visible = not ended and _tab == Tab.OVERVIEW
	for tab in [Tab.PEOPLE, Tab.PROJECTS, Tab.ECONOMY]:
		_nav_buttons[tab].visible = not ended
	_header_row.get_node("APChip").visible = not ended


## Winter shortages end the attempt only in the challenge winter.
func _in_challenge_winter() -> bool:
	var view := _scenario.get_climate()
	return _scenario.get_scenario() == "winter" and not view.is_empty() and view.season_index == Seasons.Slot.WINTER_SEASON


func _render_seal(planning: bool, busy: bool, baseline: StateScript, ov: Dictionary, pending: Dictionary) -> void:
	super._render_seal(planning, busy, baseline, ov, pending)
	var view := _scenario.get_climate()
	if baseline == null or view.is_empty():
		return
	var date := Climate.date_label(view)
	_set_button_text(_seal_button, "Seal " + date)
	_set_text(_seal_hint, _seal_hint.text.replace("Plan for month %d" % baseline.month, "Plan for " + date))
	if not planning or not ov.has("needs") or _scenario.is_terminal():
		return
	var missing := PackedStringArray()
	for need in RulesScript.NEED_IDS:
		if ov.needs[need].unmet > 0:
			missing.append("%d %s" % [ov.needs[need].unmet, ov.needs[need].resource])
	if missing.is_empty():
		return
	var action := "Review People or Projects."
	if _in_challenge_winter():
		action = "Sealing ends this attempt."
	elif _scenario.get_scenario() == "winter":
		action = "Before December this does not end the attempt."
	_set_text(_seal_hint, "Households short of %s. %s" % [" and ".join(missing), action])


func _render_overview(ov: Dictionary, baseline: StateScript, planning: bool, projects: Array[Dictionary], ap: Dictionary, pending: Dictionary) -> void:
	super._render_overview(ov, baseline, planning, projects, ap, pending)
	var ended := _scenario.is_terminal()
	var forecast := not ended and baseline != null
	_pages[Tab.OVERVIEW].get_node("OverviewColumns").visible = forecast
	_forecast_heading.visible = forecast
	_warn_card.visible = forecast and _warn_card.visible
	_notice_panel.visible = false
	_title.text = _name_of_slot()
	_objective.text = ""
	var view := _scenario.get_climate()
	_render_season(view, ov, baseline, ended)
	if baseline == null or view.is_empty():
		return
	_forecast_heading.text = "Upcoming forecast  ·  %s (exact for this month's weather)" % Climate.date_label(view)
	if _scenario.get_scenario() == "normal":
		_objective.text = "Endless settlement. Plan on People and Projects, then seal the month here. Seasons change food yields and heating."
		return
	var objective := _scenario.get_objective()
	var goal := "Keep households fully fed and heated through December, January and February: %d/%d winter months met." % [
		objective.met, Seasons.Slot.WINTER_MONTHS]
	match objective.status:
		"complete":
			_title.text += "  ·  Challenge complete!"
			goal = "Your settlement came through the hard winter with food and heating fully met. It is now %s." % Climate.date_label(view)
		"failed":
			var lost := _scenario.get_last_climate()
			goal = "Households went short in %s. This attempt can no longer succeed. Restart to try again." % (
				Climate.date_label(lost) if not lost.is_empty() else "winter")
		_:
			if not _in_challenge_winter():
				goal += "\nShortages before December do not end the attempt, but hard months can make people leave."
			elif ov.has("needs") and (ov.needs.food.unmet > 0 or ov.needs.heating.unmet > 0):
				goal += "\nSealing this shortage ends the attempt."
	_objective.text = goal


func _render_season(view: Dictionary, ov: Dictionary, baseline: StateScript, ended: bool) -> void:
	_season_card.visible = not view.is_empty()
	if view.is_empty():
		return
	_set_text(_season_title, SeasonFeedback.heading(view))
	if not ended and ov.has("workforce") and baseline != null:
		_set_text(_season_effects, SeasonFeedback.effects(view, ov, baseline.fixture_inputs))
	else:
		_set_text(_season_effects, SeasonFeedback.rates(view))
	var reserve := "" if ended else SeasonFeedback.reserve(view, ov)
	_season_reserve.visible = not reserve.is_empty()
	_set_text(_season_reserve, reserve)
	_season_outlook.visible = not ended
	_set_text(_season_outlook, SeasonFeedback.outlook(view))


func _render_last_month() -> void:
	_last_card.hide()
	var last := _scenario.get_last_outcome()
	var baseline := _scenario.get_baseline()
	_report_card.visible = not last.is_empty()
	_report.text = "" if last.is_empty() or baseline == null else SeasonFeedback.report(
		last, _scenario.get_last_summary(), _scenario.get_last_climate(), baseline.fixture_inputs)


func _warning_rows(ov: Dictionary) -> Array:
	return Feedback.warnings(ov)


func _render_debug(baseline: StateScript) -> void:
	super._render_debug(baseline)
	_set_text(_season_replay_label, _season_replay_text)
	var lines := PackedStringArray([_save_label.text])
	lines.append("slot %s, slot token %d, objective %s" % [_scenario.get_scenario(), _scenario.get_seal_token(), JSON.stringify(_scenario.get_objective(), "", true)])
	lines.append("calendar: " + JSON.stringify(_scenario.get_calendar(), "", true))
	lines.append("open month climate: " + JSON.stringify(_scenario.get_climate(), "", true))
	var last := _scenario.get_last_climate()
	if not last.is_empty():
		lines.append("last sealed climate: " + JSON.stringify(last, "", true))
	_set_text(_save_label, "\n".join(lines))


func _on_season_replay_pressed() -> void:
	_season_replay_text = "Seasonal replay: running"
	_refresh()
	await get_tree().process_frame
	_season_replay_result = SeasonReplay.run()
	_season_replay_text = SeasonReplay.format_status(_season_replay_result)
	_refresh()
