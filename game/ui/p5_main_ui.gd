extends "res://ui/p4_main_ui.gd"
## Reuse the landscape pages and all P4 plan controls. No slot is opened until
## selected. Leaving a settlement discards only confirmed, unsealed edits.
const Scenario := preload("res://app/p5_month_controller.gd")
const Feedback := preload("res://ui/p5_feedback.gd")
const DESCRIPTIONS := {
	"normal": "Build at your own pace. Manage jobs, homes and projects in an endless settlement.",
	"heating": "Restore food and heat for three months in a row and finish the stalled Farm.",
	"construction": "Finish the Farm and Quarry while meeting household needs every month.",
}

const CURRENT_SCENE := "res://ui/p6_main.tscn"
const Route := preload("res://ui/p11_route.gd")

var save_root := Scenario.ROOT
var storage_io: StorageIO
## Replaces the scene change back to the current settlements (tests).
var current_handler: Callable = Callable()
## Replaces the scene change back to the P11 menu this settlement was opened
## from (tests): called with (scene, entry).
var route_handler: Callable = Callable()
## P11 route of the open settlement ({} when chosen on this selector).
var _route_back: Dictionary = {}
var _selector: Control
var _settlement: Control
var _scenario: Scenario
var _title: Label
var _objective: Label
var _report: Label
var _report_card: Control
var _forecast_heading: Label
var _restart
var _switch


func _ready() -> void:
	if OS.get_cmdline_user_args().has(COMMAND_ARG):
		super._ready()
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
	_follow_route_entry()


## Opens the settlement a P11 menu asked for (once), so its Back returns there.
func _follow_route_entry() -> void:
	var entry := Route.take(self)
	if entry.is_empty() or not _selector.visible:
		return
	_choose(str(entry["key"]))
	if _scenario != null:
		_route_back = entry


## Leaving a settlement: its own selector, or straight back to the P11 menu
## it was opened from (navigation only; the settlement stays saved).
func _leave_settlement() -> void:
	var back := _route_back
	_route_back = {}
	_return_to_selector()
	if not back.is_empty():
		Route.go(self, route_handler, str(back["back"]), "", "", str(back["view"]))


func _build_selector() -> Control:
	var list := _vbox(14, "ScenarioSelector")
	list.alignment = BoxContainer.ALIGNMENT_CENTER
	var heading := _hbox(12)
	heading.add_child(_icon("home", ThemeScript.ACCENT, 34))
	heading.add_child(_label("TownGame", "NumberLabel"))
	heading.add_child(_label("Archived settlements", "SectionLabel", "ArchiveHeading"))
	heading.add_child(_spacer())
	heading.add_child(_button("Back to current settlements", "BackToCurrent", _open_current, "normal", "home"))
	list.add_child(heading)
	list.add_child(_label("Earlier test settlements. Each saves separately and is never changed by going back.", "MutedLabel", "", true))
	for key in Scenario.Slot.TITLES:
		var card := _card("", "Slot_" + key)
		var row := _hbox(18)
		var normal: bool = key == "normal"
		var button = _button(Scenario.Slot.TITLES[key], "Choose_" + key, _choose.bind(key),
			"primary" if normal else "normal", "home" if normal else ("wood" if key == "heating" else "build"))
		button.custom_minimum_size.x = _px(275)
		row.add_child(button)
		var info := _vbox(2)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_child(_label("SANDBOX" if normal else "CHALLENGE", "BadgeLabel"))
		info.add_child(_label(DESCRIPTIONS[key], "", "", true))
		row.add_child(info)
		_body(card).add_child(row)
		list.add_child(card)
	return list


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
	_report_card = _card("Last sealed month", "MonthlyReport", "check", ThemeScript.GAIN)
	_report = _label("", "", "ReportText", true)
	_body(_report_card).add_child(_report)
	page.add_child(_report_card)
	page.move_child(_report_card, 1)
	_forecast_heading = _label("", "SectionLabel", "ForecastHeading", true)
	page.add_child(_forecast_heading)
	page.move_child(_forecast_heading, 2)
	return page


func _build_nav() -> Control:
	var rail := super._build_nav()
	_switch = _button("Scenarios", "Scenarios", _ask_switch, "normal")
	rail.add_child(_switch)
	rail.move_child(_switch, 4)
	return rail


func _choose(key: String) -> void:
	if not _selector.visible:
		return
	_scenario = Scenario.new(key, save_root, storage_io)
	_controller = _scenario
	_scenario.open()
	_selector.hide()
	_settlement.show()
	_show_raw = false
	_seal_locked = false
	show_overview()


func _ask_switch() -> void:
	if _scenario == null or _scenario.is_busy() or _overlay.visible:
		return
	_end_edit(true)
	if _scenario.get_phase() in [ControllerScript.Phase.SAVE_FAILED, ControllerScript.Phase.RECONCILE_REQUIRED]:
		return
	if _scenario.pending_changes().is_empty():
		_leave_settlement()
	else:
		_ask("Leave %s? Unsealed plans will be discarded. Your last saved month stays intact." % _name_of_slot(),
			"Discard and leave", _leave_settlement)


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
		_open_current()
	elif _overlay.visible or not _editing_key.is_empty() or _tab != Tab.OVERVIEW:
		super.go_back()
	else:
		_ask_switch()


## Leaves the archive for the current settlements by a real scene change. Only
## reachable from the selector, so no slot is open and nothing is saved or discarded
## (inside a slot, Scenarios and its unsaved-plan confirmation come first).
func _open_current() -> void:
	if _selector == null or not _selector.visible:
		return
	if current_handler.is_valid():
		current_handler.call()
	else:
		get_tree().change_scene_to_file(CURRENT_SCENE)


func _name_of_slot() -> String:
	return Scenario.Slot.TITLES[_scenario.get_scenario()]


func _ask_restart() -> void:
	if _scenario == null or _scenario.get_phase() != ControllerScript.Phase.READY or _overlay.visible:
		return
	_ask("Restart %s from its original settlement? All progress and unsealed plans in this settlement will be lost. Other settlements stay saved." % _name_of_slot(),
		"Restart " + _name_of_slot(), _restart_slot.bind(_scenario, _scenario.get_seal_token()))


func _restart_slot(selected: Scenario, token: int) -> void:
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
	if ended:
		_header_month.text = str(_scenario.get_last_outcome().from_month)


func _render_seal(planning: bool, busy: bool, baseline: StateScript, ov: Dictionary, pending: Dictionary) -> void:
	super._render_seal(planning, busy, baseline, ov, pending)
	if not planning or not ov.has("needs") or _scenario.is_terminal():
		return
	var targets: Dictionary = _scenario.get_objective().targets
	for project in ov.projects:
		if targets.has(project.id) and project.status == RulesScript.STATUS_CANCELLED:
			_seal_hint.text = "Cancelling %s ends this attempt. Review Projects." % project.label
			return
	var missing := PackedStringArray()
	for need in RulesScript.NEED_IDS:
		if ov.needs[need].unmet > 0:
			missing.append("%d %s" % [ov.needs[need].unmet, ov.needs[need].resource])
	if not missing.is_empty():
		var action := "Review People or Projects."
		if _scenario.get_scenario() == "construction":
			action = "Sealing ends this attempt."
		_seal_hint.text = "Households short of %s. %s" % [" and ".join(missing), action]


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
	if baseline == null:
		return
	_forecast_heading.text = "Upcoming forecast  ·  Month %d" % baseline.month
	var key := _scenario.get_scenario()
	if key == "normal":
		_objective.text = "Endless sandbox. Plan on People and Projects, then seal your month here."
		return
	var objective := _scenario.get_objective()
	var details := PackedStringArray()
	for target in Scenario.Slot.start(key).town.projects:
		var label := RulesScript.project_label(target.kind, target.id)
		var status: String = objective.targets[target.id]
		for project in baseline.projects:
			if project.id == target.id:
				var spec: Dictionary = baseline.fixture_inputs.project_kinds[project.kind]
				status = "%d/%d" % [project.progress, spec.work_units]
		details.append(("Finish " if objective.targets[target.id] == "open" else "") + label + " " + status)
	if key == "heating":
		details.append("Food and heat met %d/3 months in a row" % objective.streak)
	else:
		details.append("Meet household needs every month")
	var goal := "   ·   ".join(details)
	match objective.status:
		"complete":
			_title.text += "  ·  Challenge complete!"
			goal = "You finished the original projects and kept every household supplied." if key == "construction" else "Farm #1 finished. Households had food and heat for three months in a row."
		"hardship":
			goal = "Households suffered hardship. This attempt can no longer succeed. Restart to try again."
		"cancelled":
			goal = "An original project was cancelled. A replacement cannot count. Restart to try again."
		_:
			for project in ov.get("projects", []):
				if objective.targets.has(project.id) and project.status == RulesScript.STATUS_CANCELLED:
					goal += "\nSealing this cancellation ends the attempt. Choose Keep project on Projects to continue."
			if ov.has("migration") and ov.migration.hardship:
				goal += "\nSealing with hardship ends this attempt." if key == "construction" else "\nA food or heating shortage resets the streak."
	_objective.text = goal


func _render_last_month() -> void:
	_last_card.hide()
	var last := _scenario.get_last_outcome()
	_report_card.visible = not last.is_empty()
	_report.text = Feedback.report(last, _scenario.get_last_summary()) if not last.is_empty() else ""


func _warning_rows(ov: Dictionary) -> Array:
	return Feedback.warnings(ov)
