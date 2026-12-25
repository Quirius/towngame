extends "res://ui/p7_main_ui.gd"
## P8 crises on the P7 political pages: the same selector, restart, Last
## month popup, political card and landscape layout, over P8 slots. Overview
## adds one compact crisis card: the crises committed for this month with
## their icons, exact severity and effect and an honest range of remaining
## months, the exact effects of the current plan from its forecast, and a
## broad world-pressure outlook (never a particular month's chance or draw).
## People shows sick adults and the crisis-adjusted output of each job. There
## are no crisis controls: the existing jobs, projects and overrides are the
## response. The P7 political settlements open unchanged in their own scene
## through the quiet Archive button; that scene's Back returns here. Since P9
## this selector is itself archived: Back to current settlements and Android
## Back on it change scene to the P9 selector.
const CrisisController := preload("res://app/p8_month_controller.gd")
const CrisisSlot := preload("res://domain/p8_state.gd")
const Crises := preload("res://domain/p8_crises.gd")
const CrisisFeedback := preload("res://ui/p8_feedback.gd")
const CrisisReplay := preload("res://app/p8_replay_diagnostic.gd")
const POLITICAL_ARCHIVE_SCENE := "res://ui/p7_main.tscn"
const CRISIS_CURRENT_SCENE := "res://ui/p9_main.tscn"
const CRISIS_DESCRIPTIONS := {
	"normal": "Endless, from March 1250. World pressure grows every month: drought, storms and epidemic become likelier and harsher over the years.",
	"compound": "March 1256, world pressure 72. Drought, storms and an epidemic at once: get through them, then hold three calm, fully supplied months.",
}

var _crisis_card: PanelContainer
var _crisis_icon
var _crisis_title: Label
var _crisis_list: VBoxContainer
var _crisis_effects: Label
var _crisis_outlook: Label
var _sick_row: Control
var _sick_value: Label
var _job_crisis: Dictionary = {}
var _crisis_replay_label: Label
var _crisis_replay_text := "Crisis replay: not run"
var _crisis_replay_result: Dictionary = {}


func _init() -> void:
	save_root = CrisisController.P8_ROOT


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
		get_tree().quit(0 if result.ok and seasonal.ok and political.ok and crises.ok else 1)
		return
	super._ready()


func _build_selector() -> Control:
	var list := _vbox(14, "ScenarioSelector")
	list.alignment = BoxContainer.ALIGNMENT_CENTER
	var heading := _hbox(12)
	heading.add_child(_icon("home", ThemeScript.ACCENT, 34))
	heading.add_child(_label("TownGame", "NumberLabel"))
	heading.add_child(_label("Crisis archive", "SectionLabel", "ArchiveHeading"))
	heading.add_child(_spacer())
	# Compact and quiet: the political settlements are an archive, not a third choice.
	heading.add_child(_button("Archive", "Choose_legacy", _open_legacy, "quiet", "next"))
	heading.add_child(_button("Back to current settlements", "BackToCurrent", _open_current, "normal", "home"))
	list.add_child(heading)
	list.add_child(_label("Each settlement saves separately and is never changed by going back. Choose one to start or continue from its last save.", "MutedLabel", "", true))
	for key in CrisisSlot.SETTLEMENTS:
		var normal: bool = key == "normal"
		list.add_child(_slot_card(key, CrisisSlot.SETTLEMENTS[key], "SANDBOX" if normal else "CHALLENGE", CRISIS_DESCRIPTIONS[key],
			_choose.bind(key), "primary" if normal else "normal", "home" if normal else "warn"))
	return list


func _build_overview() -> Control:
	var page := super._build_overview()
	_crisis_card = _card("", "CrisisCard")
	var body := _body(_crisis_card)
	var head := _hbox(10)
	_crisis_icon = _icon("check", ThemeScript.GAIN, 26, "CrisisIcon")
	head.add_child(_crisis_icon)
	_crisis_title = _label("", "SectionLabel", "CrisisTitle", true)
	head.add_child(_crisis_title)
	body.add_child(head)
	_crisis_list = _line_list("CrisisList")
	body.add_child(_crisis_list)
	_crisis_effects = _label("", "", "CrisisEffects", true)
	_crisis_outlook = _label("", "MutedLabel", "CrisisOutlook", true)
	body.add_child(_crisis_effects)
	body.add_child(_crisis_outlook)
	page.add_child(_crisis_card)
	page.move_child(_crisis_card, 1)
	return page


func _build_people() -> Control:
	var page := super._build_people()
	var workers := page.find_child("WorkersCard", true, false) as Control
	if workers != null:
		_sick_row = _hbox(10, "PoolRow_sick")
		_sick_row.add_child(_icon("epidemic", ThemeScript.WARN, 24))
		var caption := _label("Sick this month", "MutedLabel")
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_sick_row.add_child(caption)
		_sick_value = _label("0", "NumberLabel", "Pool_sick")
		_sick_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_sick_row.add_child(_sick_value)
		# After the title and the jobs, projects and free rows.
		var box := _body(workers)
		box.add_child(_sick_row)
		box.move_child(_sick_row, 4)
	for job in JOB_ORDER:
		var limit: Label = _alloc_ui[job]["limit"]
		var note := _label("", "WarnLabel", "CrisisJob_" + job, true)
		limit.get_parent().add_child(note)
		_job_crisis[job] = note
	return page


func _build_debug() -> Control:
	var page := super._build_debug()
	var card := _card("Crisis replay", "CrisisReplayCard")
	var body := _body(card)
	var row := _hbox(10)
	row.add_child(_button("Run crisis replay", "CrisisReplayRun", _on_crisis_replay_pressed, "normal"))
	_crisis_replay_label = _label(_crisis_replay_text, "DebugLabel", "CrisisReplayStatus", true)
	_crisis_replay_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_crisis_replay_label)
	body.add_child(row)
	body.add_child(_label("In-memory P8 replay of both Compound crisis routes and up to %d Normal months, run twice; it never opens a save." % CrisisReplay.NORMAL_MONTHS, "DebugLabel", "CrisisReplayNote", true))
	page.add_child(card)
	page.move_child(card, 3)
	return page


func _choose(key: String) -> void:
	if not _selector.visible:
		return
	_scenario = CrisisController.new(key, save_root, storage_io)
	_controller = _scenario
	_scenario.open()
	_selector.hide()
	_settlement.show()
	_show_raw = false
	_seal_locked = false
	show_overview()


## The archive is the P7 political selector scene (which keeps its own P6 archive).
func _open_legacy() -> void:
	if not _selector.visible:
		return
	if legacy_handler.is_valid():
		legacy_handler.call()
	else:
		get_tree().change_scene_to_file(POLITICAL_ARCHIVE_SCENE)


## Navigation only: opens, writes, migrates or deletes no save.
func _open_current() -> void:
	if not _selector.visible:
		return
	if current_handler.is_valid():
		current_handler.call()
	else:
		get_tree().change_scene_to_file(CRISIS_CURRENT_SCENE)


func get_crisis_replay_result() -> Dictionary:
	return _crisis_replay_result


func _crisis() -> CrisisController:
	return _scenario as CrisisController


func _name_of_slot() -> String:
	return CrisisSlot.SETTLEMENTS[_scenario.get_scenario()]


func _render_overview(ov: Dictionary, baseline: StateScript, planning: bool, projects: Array[Dictionary], ap: Dictionary, pending: Dictionary) -> void:
	super._render_overview(ov, baseline, planning, projects, ap, pending)
	_render_crises()
	_render_crisis_objective(baseline)
	var view := _scenario.get_climate()
	if _forecast_heading.visible and not view.is_empty():
		_forecast_heading.text = "Upcoming forecast  ·  %s (exact for this month's weather and crises)" % Climate.date_label(view)


func _render_crises() -> void:
	var views := _crisis().get_crisis_views()
	var outlook := _crisis().get_world_pressure()
	_crisis_card.visible = not outlook.is_empty()
	if outlook.is_empty():
		return
	var ended := _scenario.is_terminal()
	_set_text(_crisis_title, CrisisFeedback.title(views))
	if views.is_empty():
		_crisis_icon.set_icon("check", ThemeScript.MUTED if ended else ThemeScript.GAIN)
	else:
		_crisis_icon.set_icon(views[0].icon, ThemeScript.MUTED if ended else ThemeScript.WARN)
	var rows := []
	for view in views:
		rows.append([CrisisFeedback.crisis_line(view), view.icon, ThemeScript.WARN])
	_set_rows(_crisis_list, rows, "")
	_crisis_list.visible = not rows.is_empty()
	var effects := "" if ended else CrisisFeedback.effects_line(views, _crisis().get_crisis_effects())
	_crisis_effects.visible = not effects.is_empty()
	_set_text(_crisis_effects, effects)
	_crisis_outlook.visible = not ended
	_set_text(_crisis_outlook, CrisisFeedback.outlook_line(outlook))


func _render_crisis_objective(baseline: StateScript) -> void:
	var view := _scenario.get_climate()
	if baseline == null or view.is_empty():
		return
	var objective := _scenario.get_objective()
	match objective.status:
		"overthrown":
			return  # The P7 ending text stands.
		"complete":
			_objective.text = "Every crisis ended, then Unrest stayed below %d with food, heating and homes fully met for %d sealed months in a row. It is now %s." % [
				Politics.SAFE_BELOW, PoliticalSlot.SAFE_MONTHS, Climate.date_label(view)]
		_:
			if _scenario.get_scenario() == "compound":
				_objective.text = "Get through the crises with jobs and projects. Once no crisis is left, seal %d months in a row with Unrest below %d and food, heating and homes fully met: %d/%d.\nA month with a crisis, a shortage or Unrest of %d or more restarts the count; at %d or more every Seal carries a chance of overthrow." % [
					PoliticalSlot.SAFE_MONTHS, Politics.SAFE_BELOW, objective.met, PoliticalSlot.SAFE_MONTHS, Politics.SAFE_BELOW, Politics.SAFE_BELOW]
			else:
				_objective.text = "Endless settlement. World pressure grows every month, so crises come more often and harder over the years. Shortages raise Unrest; at %d or more every Seal carries a chance of overthrow." % Politics.SAFE_BELOW


## The season card credits the season only with its own effect.
func _render_season(view: Dictionary, ov: Dictionary, baseline: StateScript, ended: bool) -> void:
	super._render_season(view, ov, baseline, ended)
	if not view.is_empty() and not ended and ov.has("workforce") and baseline != null:
		_set_text(_season_effects, CrisisFeedback.season_effects(view, ov, baseline.fixture_inputs))


func _render_people(ov: Dictionary, baseline: StateScript, planning: bool, wf: Dictionary, projects: Array[Dictionary], pending: Dictionary) -> void:
	super._render_people(ov, baseline, planning, wf, projects, pending)
	if baseline == null or _scenario == null:
		return
	var views := _crisis().get_crisis_views()
	var effects := _crisis().get_crisis_effects()
	var sick: int = effects.get("absent", 0)
	if _sick_row != null:
		_sick_row.visible = Crises.has_kind(views, "epidemic")
		_set_text(_sick_value, str(sick))
	for job in JOB_ORDER:
		var note := CrisisFeedback.job_note(job, views, effects)
		_set_text(_job_crisis[job], note)
		_job_crisis[job].visible = not note.is_empty()


## A job's output is the exact crisis-adjusted output of that value (also
## while a slider is previewed); other keys keep the P4 display.
func _show_alloc_value(key: String, value: int, baseline: StateScript) -> void:
	super._show_alloc_value(key, value, baseline)
	var ui: Dictionary = _alloc_ui[key]
	if not ui.has("output") or _scenario == null or _crisis() == null:
		return
	var output := _crisis().preview_job_output(key, value)
	if output < 0:
		return
	_set_text(ui["output"], _signed(output))
	_set_variation(ui["output"], _delta_variation(output))
	ui["output_icon"].set_icon(_delta_icon(output), _delta_color(output))


## The political outcome heads the popup, then the crises of the sealed month
## and, separately, the crises the open month begins with.
func _fill_report(model: Dictionary) -> void:
	super._fill_report(model)
	var record := _crisis().get_last_crisis()
	if record.is_empty():
		return
	var card := _report_card("Crises", "ReportCrises", "warn")
	_report_body.move_child(card, 1)
	var effects := _crisis().get_last_crisis_effects()
	for row in CrisisFeedback.report_rows(_crisis().get_last_crisis_views(), effects, record.ended):
		var tone := ThemeScript.MUTED if row.id in ["none", "ended"] else ThemeScript.WARN
		_report_row(_body(card), "ReportCrisis_%s" % row.id, row.icon, tone, row.text)
	if _scenario.is_terminal() and _scenario.get_objective().status == "overthrown":
		return
	var next := _report_card("This month begins with", "ReportNextCrises", "next")
	_report_body.move_child(next, 2)
	var view := _scenario.get_climate()
	var date := Climate.date_label(view) if not view.is_empty() else "this month"
	for row in CrisisFeedback.next_rows(_crisis().get_crisis_views(), date):
		_report_row(_body(next), "ReportNextCrisis_%s" % row.id, row.icon, ThemeScript.MUTED if row.id == "none" else ThemeScript.WARN, row.text)


func _render_debug(baseline: StateScript) -> void:
	super._render_debug(baseline)
	_set_text(_crisis_replay_label, _crisis_replay_text)
	var lines := PackedStringArray([_save_label.text])
	var outlook := _crisis().get_world_pressure()
	lines.append("world pressure: %d (%s)" % [outlook.get("pressure", -1), outlook.get("label", "-")])
	var views := _crisis().get_crisis_views()
	var shown := PackedStringArray()
	for view in views:
		shown.append("%s %s %d-%d" % [view.kind, view.severity, view.low, view.high])
	lines.append("open month crises: " + (", ".join(shown) if not shown.is_empty() else "none"))
	lines.append("month modifiers: " + JSON.stringify(_crisis().get_month_modifiers(), "", true))
	lines.append("event values drawn this attempt: %d" % _crisis().get_event_draws())
	_set_text(_save_label, "\n".join(lines))


func _on_crisis_replay_pressed() -> void:
	_crisis_replay_text = "Crisis replay: running"
	_refresh()
	await get_tree().process_frame
	_crisis_replay_result = CrisisReplay.run()
	_crisis_replay_text = CrisisReplay.format_status(_crisis_replay_result)
	_refresh()
