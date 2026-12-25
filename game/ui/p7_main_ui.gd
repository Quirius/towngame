extends "res://ui/p6_main_ui.gd"
## P7 political settlements on the P6 seasonal pages: the same selector,
## restart, Last month popup and landscape layout, over P7 slots. Overview
## adds one compact political card: current Unrest, Legitimacy and political
## state, and for the current plan the exact Unrest and Legitimacy after the
## Seal, the reasons and the exact overthrow risk. There are no Unrest
## controls; only the existing decisions change it. The single overthrow roll
## happens only at an actual Seal and is never shown. The P6 seasonal
## settlements open unchanged in their own scene through the quiet Archive
## button; that scene's Back returns here. Since P8 this selector is itself
## archived: Back to current settlements and Android Back on it change scene
## to the P8 selector.
const Political := preload("res://app/p7_month_controller.gd")
const PoliticalSlot := preload("res://domain/p7_state.gd")
const Politics := preload("res://domain/p7_politics.gd")
const PoliticalFeedback := preload("res://ui/p7_feedback.gd")
const PoliticalReplay := preload("res://app/p7_replay_diagnostic.gd")
const ARCHIVE_SCENE := "res://ui/p6_main.tscn"
const POLITICAL_CURRENT_SCENE := "res://ui/p8_main.tscn"
const POLITICAL_DESCRIPTIONS := {
	"normal": "Endless, from March 1250. Shortages raise Unrest; keep the town supplied and calm.",
	"crisis": "March 1250. Unrest 92, Legitimacy 25: calm the town for three safe, fully supplied months in a row.",
}

var _politics_card: PanelContainer
var _politics_icon
var _politics_state: Label
var _politics_values: Label
var _politics_forecast: Label
var _politics_risk: Label
var _politics_reasons: Label
var _political_replay_label: Label
var _political_replay_text := "Political replay: not run"
var _political_replay_result: Dictionary = {}


func _init() -> void:
	save_root = Political.P7_ROOT


func _ready() -> void:
	if OS.get_cmdline_user_args().has(COMMAND_ARG):
		# In-memory only: no controller, no storage access, no save side effect.
		var result := ReplayDiagnosticScript.run()
		print("towngame P4 replay diagnostic: ", JSON.stringify(diagnostic_summary(result)))
		var seasonal := SeasonReplay.run()
		print("towngame P6 seasonal replay diagnostic: ", JSON.stringify(SeasonReplay.summary(seasonal)))
		var political := PoliticalReplay.run()
		print("towngame P7 political replay diagnostic: ", JSON.stringify(PoliticalReplay.summary(political)))
		get_tree().quit(0 if result.ok and seasonal.ok and political.ok else 1)
		return
	super._ready()


func _build_selector() -> Control:
	var list := _vbox(14, "ScenarioSelector")
	list.alignment = BoxContainer.ALIGNMENT_CENTER
	var heading := _hbox(12)
	heading.add_child(_icon("home", ThemeScript.ACCENT, 34))
	heading.add_child(_label("TownGame", "NumberLabel"))
	heading.add_child(_label("Political archive", "SectionLabel", "ArchiveHeading"))
	heading.add_child(_spacer())
	# Compact and quiet: the seasonal settlements are an archive, not a third choice.
	heading.add_child(_button("Archive", "Choose_legacy", _open_legacy, "quiet", "next"))
	heading.add_child(_button("Back to current settlements", "BackToCurrent", _open_current, "normal", "home"))
	list.add_child(heading)
	list.add_child(_label("Each settlement saves separately and is never changed by going back. Choose one to start or continue from its last save.", "MutedLabel", "", true))
	for key in PoliticalSlot.SLOTS:
		var normal: bool = key == "normal"
		list.add_child(_slot_card(key, PoliticalSlot.SLOTS[key], "SANDBOX" if normal else "CHALLENGE", POLITICAL_DESCRIPTIONS[key],
			_choose.bind(key), "primary" if normal else "normal", "home" if normal else "people"))
	return list


func _build_overview() -> Control:
	var page := super._build_overview()
	_politics_card = _card("", "PoliticsCard")
	var body := _body(_politics_card)
	var head := _hbox(10)
	_politics_icon = _icon("people", ThemeScript.ACCENT, 26, "PoliticsIcon")
	head.add_child(_politics_icon)
	_politics_state = _label("", "SectionLabel", "PoliticsState", true)
	head.add_child(_politics_state)
	_politics_values = _label("", "ValueLabel", "PoliticsValues")
	head.add_child(_politics_values)
	body.add_child(head)
	_politics_forecast = _label("", "", "PoliticsForecast", true)
	_politics_risk = _label("", "MutedLabel", "PoliticsRisk", true)
	_politics_reasons = _label("", "MutedLabel", "PoliticsReasons", true)
	for label in [_politics_forecast, _politics_risk, _politics_reasons]:
		body.add_child(label)
	page.add_child(_politics_card)
	page.move_child(_politics_card, 1)
	return page


func _build_debug() -> Control:
	var page := super._build_debug()
	var card := _card("Political replay", "PoliticalReplayCard")
	var body := _body(card)
	var row := _hbox(10)
	row.add_child(_button("Run political replay", "PoliticalReplayRun", _on_political_replay_pressed, "normal"))
	_political_replay_label = _label(_political_replay_text, "DebugLabel", "PoliticalReplayStatus", true)
	_political_replay_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_political_replay_label)
	body.add_child(row)
	body.add_child(_label("In-memory P7 replay of both Political crisis routes and up to %d Normal months, run twice; it never opens a save." % PoliticalReplay.NORMAL_MONTHS, "DebugLabel", "PoliticalReplayNote", true))
	page.add_child(card)
	page.move_child(card, 2)
	return page


func _choose(key: String) -> void:
	if not _selector.visible:
		return
	_scenario = Political.new(key, save_root, storage_io)
	_controller = _scenario
	_scenario.open()
	_selector.hide()
	_settlement.show()
	_show_raw = false
	_seal_locked = false
	show_overview()


## The archive is the P6 seasonal selector scene (which keeps its own P5 archive).
func _open_legacy() -> void:
	if not _selector.visible:
		return
	if legacy_handler.is_valid():
		legacy_handler.call()
	else:
		get_tree().change_scene_to_file(ARCHIVE_SCENE)


## Navigation only: opens, writes, migrates or deletes no save.
func _open_current() -> void:
	if not _selector.visible:
		return
	if current_handler.is_valid():
		current_handler.call()
	else:
		get_tree().change_scene_to_file(POLITICAL_CURRENT_SCENE)


## Since P8 this selector is an archive: Back on it returns to the current settlements.
func go_back() -> void:
	if _selector != null and _selector.visible and not _report_open():
		_open_current()
		return
	super.go_back()


func get_political_replay_result() -> Dictionary:
	return _political_replay_result


func _political() -> Political:
	return _scenario as Political


func _name_of_slot() -> String:
	return PoliticalSlot.SLOTS[_scenario.get_scenario()]


func _render_seal(planning: bool, busy: bool, baseline: StateScript, ov: Dictionary, pending: Dictionary) -> void:
	super._render_seal(planning, busy, baseline, ov, pending)
	if not planning or busy or _seal_locked or baseline == null or _scenario.is_terminal():
		return
	var warning := PoliticalFeedback.seal_warning(_political().get_political_forecast())
	if not warning.is_empty():
		_set_text(_seal_hint, _seal_hint.text + "  " + warning)


func _render_overview(ov: Dictionary, baseline: StateScript, planning: bool, projects: Array[Dictionary], ap: Dictionary, pending: Dictionary) -> void:
	super._render_overview(ov, baseline, planning, projects, ap, pending)
	_render_politics()
	_render_political_objective(baseline)


func _render_politics() -> void:
	var values := _political().get_political()
	_politics_card.visible = not values.is_empty()
	if values.is_empty():
		return
	_set_text(_politics_state, PoliticalFeedback.state_line(values))
	_set_text(_politics_values, PoliticalFeedback.values_line(values))
	var month := _political().get_political_forecast()
	for label in [_politics_forecast, _politics_risk, _politics_reasons]:
		label.visible = not month.is_empty()
	if month.is_empty():
		_politics_icon.set_icon("people", ThemeScript.MUTED if _scenario.is_terminal() else ThemeScript.ACCENT)
		return
	var risky: bool = month.risk_bp > 0
	_politics_icon.set_icon("warn" if risky else "people", ThemeScript.WARN if risky else ThemeScript.ACCENT)
	_set_text(_politics_forecast, "After this Seal: " + PoliticalFeedback.change_line(month) + ".")
	_set_text(_politics_risk, PoliticalFeedback.risk_line(month))
	_set_variation(_politics_risk, "WarnLabel" if risky else "MutedLabel")
	var reasons := PoliticalFeedback.pressure_reasons(month)
	reasons.append_array(PoliticalFeedback.legitimacy_reasons(month))
	_set_text(_politics_reasons, "\n".join(reasons))


func _render_political_objective(baseline: StateScript) -> void:
	var view := _scenario.get_climate()
	_title.text = _name_of_slot()
	_objective.text = ""
	if baseline == null or view.is_empty():
		return
	var objective := _scenario.get_objective()
	match objective.status:
		"overthrown":
			_title.text += "  ·  Overthrown"
			var lost := _scenario.get_last_climate()
			_objective.text = "After %s the townsfolk removed the Lord from power. This settlement has ended: read Last month, Restart, or choose another settlement." % (
				Climate.date_label(lost) if not lost.is_empty() else "the last Seal")
		"complete":
			_title.text += "  ·  Challenge complete!"
			_objective.text = "Unrest stayed below %d with food, heating and homes fully met for %d sealed months in a row. It is now %s." % [
				Politics.SAFE_BELOW, PoliticalSlot.SAFE_MONTHS, Climate.date_label(view)]
		_:
			if _scenario.get_scenario() == "crisis":
				_objective.text = "Bring Unrest below %d and keep food, heating and homes fully met for %d sealed months in a row: %d/%d.\nWhile Unrest is %d or more every Seal carries a chance of overthrow; a short or unsafe month restarts the count." % [
					Politics.SAFE_BELOW, PoliticalSlot.SAFE_MONTHS, objective.met, PoliticalSlot.SAFE_MONTHS, Politics.SAFE_BELOW]
			else:
				_objective.text = "Endless settlement. Plan on People and Projects, then seal the month here. Shortages raise Unrest; at %d or more every Seal carries a chance of overthrow." % Politics.SAFE_BELOW


## The political outcome of the sealed month heads the popup.
func _fill_report(model: Dictionary) -> void:
	super._fill_report(model)
	var month := _political().get_last_politics()
	if month.is_empty():
		return
	var card := _report_card("Politics", "ReportPolitics", "people")
	_report_body.move_child(card, 0)
	var body := _body(card)
	var unrest: int = month.unrest_after - month.unrest_before
	var legitimacy: int = month.legitimacy_after - month.legitimacy_before
	# Rising Unrest is a loss, rising Legitimacy a gain; the arrow always shows the direction.
	_report_row(body, "ReportUnrest", _delta_icon(unrest), _delta_color(-unrest),
		"Unrest %d → %d (%s)" % [month.unrest_before, month.unrest_after, _signed(unrest)])
	_report_row(body, "ReportLegitimacy", _delta_icon(legitimacy), _delta_color(legitimacy),
		"Legitimacy %d → %d (%s)" % [month.legitimacy_before, month.legitimacy_after, _signed(legitimacy)])
	_report_row(body, "ReportPoliticalState", "people", ThemeScript.ACCENT,
		PoliticalFeedback.state_line({"unrest": month.unrest_after, "legitimacy": month.legitimacy_after}))
	var i := 0
	for reason in PoliticalFeedback.pressure_reasons(month):
		_report_row(body, "ReportPressure_%d" % i, "check" if month.fully_supplied else "warn",
			ThemeScript.GAIN if month.fully_supplied else ThemeScript.WARN, reason)
		i += 1
	i = 0
	for reason in PoliticalFeedback.legitimacy_reasons(month):
		_report_row(body, "ReportLegitimacyReason_%d" % i, "flat", ThemeScript.MUTED, reason)
		i += 1
	var tone := ThemeScript.LOSS if month.overthrown else (ThemeScript.WARN if month.risk_bp > 0 else ThemeScript.GAIN)
	_report_row(body, "ReportOverthrow", "cross" if month.overthrown else ("warn" if month.risk_bp > 0 else "check"), tone,
		PoliticalFeedback.result_line(month))


func _render_debug(baseline: StateScript) -> void:
	super._render_debug(baseline)
	_set_text(_political_replay_label, _political_replay_text)
	var lines := PackedStringArray([_save_label.text])
	lines.append("political values: " + JSON.stringify(_political().get_political(), "", true))
	lines.append("political rolls drawn this attempt: %d" % _political().get_political_draws())
	var last := _political().get_last_politics()
	if not last.is_empty():
		lines.append("last sealed political month: " + JSON.stringify(last, "", true))
	_set_text(_save_label, "\n".join(lines))


func _on_political_replay_pressed() -> void:
	_political_replay_text = "Political replay: running"
	_refresh()
	await get_tree().process_frame
	_political_replay_result = PoliticalReplay.run()
	_political_replay_text = PoliticalReplay.format_status(_political_replay_result)
	_refresh()
