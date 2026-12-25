extends "res://ui/p4_main_ui.gd"
## P6 seasonal settlements on the P4 landscape pages and plan controls, with
## the P5 selector, restart and report pattern. No slot is opened until
## selected. The open month's date, exact weather and effects are shown before
## planning; the future is shown only as a broad outlook. The earlier P5
## settlements open unchanged in their own scene, reached by the quiet Archive
## button (its Back button returns here). The last sealed month is read in the
## Last month popup, built on demand from the committed outcome only. Since P7
## this selector is itself archived: Back to current settlements and Android
## Back on it change scene to the P7 selector.
const Seasons := preload("res://app/p6_month_controller.gd")
const Climate := preload("res://domain/p6_climate.gd")
const Feedback := preload("res://ui/p5_feedback.gd")
const SeasonFeedback := preload("res://ui/p6_feedback.gd")
const SeasonReplay := preload("res://app/p6_replay_diagnostic.gd")
const Route := preload("res://ui/p11_route.gd")
const LEGACY_SCENE := "res://ui/p5_main.tscn"
const CURRENT_SCENE := "res://ui/p7_main.tscn"
const DESCRIPTIONS := {
	"normal": "Endless, from March 1250. Each month's weather is known before you plan.",
	"winter": "October 1250. A harsh winter is coming: keep food and heat met from December to February.",
}

var save_root := Seasons.ROOT
var storage_io: StorageIO
## Replaces the scene change to the earlier settlements (tests).
var legacy_handler: Callable = Callable()
## Replaces the scene change back to the current settlements (tests).
var current_handler: Callable = Callable()
## Replaces the scene change back to the P11 menu this settlement was opened
## from (tests): called with (scene, entry).
var route_handler: Callable = Callable()
## P11 route of the open settlement ({} when chosen on this selector).
var _route_back: Dictionary = {}
var _selector: Control
var _settlement: Control
var _scenario: Seasons
var _title: Label
var _objective: Label
var _last_button
var _report_overlay: PanelContainer
var _report_margin: MarginContainer
var _report_dialog: PanelContainer
var _report_date: Label
var _report_scroll: ScrollContainer
var _report_body: VBoxContainer
var _report_close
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
	_report_overlay = _build_report_modal()
	add_child(_report_overlay)
	_report_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	move_child(_report_overlay, _overlay.get_index())  # the confirmation dialog stays on top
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
	heading.add_child(_label("Seasonal archive", "SectionLabel", "ArchiveHeading"))
	heading.add_child(_spacer())
	# Compact and quiet: the earlier test settlements are an archive, not a third choice.
	heading.add_child(_button("Archive", "Choose_legacy", _open_legacy, "quiet", "next"))
	heading.add_child(_button("Back to current settlements", "BackToCurrent", _open_current, "normal", "home"))
	list.add_child(heading)
	list.add_child(_label("Each settlement saves separately and is never changed by going back. Choose one to start or continue from its last save.", "MutedLabel", "", true))
	for key in Seasons.Slot.TITLES:
		var normal: bool = key == "normal"
		list.add_child(_slot_card(key, Seasons.Slot.TITLES[key], "SANDBOX" if normal else "CHALLENGE", DESCRIPTIONS[key],
			_choose.bind(key), "primary" if normal else "normal", "home" if normal else "wood"))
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
	_last_button = _button("Last month", "LastMonth", _open_report, "normal", "check")
	row.add_child(_last_button)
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
	_forecast_heading = _label("", "SectionLabel", "ForecastHeading", true)
	page.add_child(_forecast_heading)
	page.move_child(_forecast_heading, 2)
	return page


## The Last month popup: a full-screen scrim over the settlement, one dialog with
## a fixed heading and Close button around an inner touch scroller.
func _build_report_modal() -> PanelContainer:
	var overlay := PanelContainer.new()
	overlay.name = "ReportOverlay"
	overlay.theme_type_variation = "OverlayPanel"
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.visible = false
	_report_margin = MarginContainer.new()
	_report_margin.name = "ReportMargin"
	_report_margin.mouse_filter = Control.MOUSE_FILTER_PASS
	overlay.add_child(_report_margin)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_PASS
	_report_margin.add_child(center)
	_report_dialog = PanelContainer.new()
	_report_dialog.name = "ReportDialog"
	_report_dialog.theme_type_variation = "DialogPanel"
	center.add_child(_report_dialog)
	var box := _vbox(10)
	_report_dialog.add_child(box)
	var head := _hbox(10)
	head.add_child(_icon("check", ThemeScript.GAIN, 28))
	head.add_child(_label("Last month", "SectionLabel", "ReportHeading"))
	head.add_child(_spacer())
	_report_date = _label("", "NumberLabel", "ReportDate")
	head.add_child(_report_date)
	box.add_child(head)
	var touch_scroll := ScrollScript.new()
	touch_scroll.drag_deadzone = _px(SCROLL_DEADZONE)
	touch_scroll.name = "ReportScroll"
	touch_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	touch_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	touch_scroll.scroll_deadzone = int(_px(SCROLL_DEADZONE))
	_report_scroll = touch_scroll
	box.add_child(touch_scroll)
	_report_body = _vbox(10, "ReportBody")
	_report_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	touch_scroll.add_child(_report_body)
	var foot := _hbox(10)
	foot.alignment = BoxContainer.ALIGNMENT_END
	_report_close = _button("Close", "ReportClose", _close_report, "primary", "cross")
	_report_close.custom_minimum_size.x = _px(200)
	foot.add_child(_report_close)
	box.add_child(foot)
	return overlay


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


## Navigation only: opens, writes, migrates or deletes no save.
func _open_current() -> void:
	if not _selector.visible:
		return
	if current_handler.is_valid():
		current_handler.call()
	else:
		get_tree().change_scene_to_file(CURRENT_SCENE)


func _ask_switch() -> void:
	if _scenario == null or _scenario.is_busy() or _overlay.visible or _report_open():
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
	_close_report()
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
	if _report_open():
		_close_report()
	elif _selector.visible:
		_open_current()
	elif _overlay.visible or not _editing_key.is_empty() or _tab != Tab.OVERVIEW:
		super.go_back()
	else:
		_ask_switch()


func request_close() -> void:
	_close_report()
	super.request_close()


func get_season_replay_result() -> Dictionary:
	return _season_replay_result


func _report_open() -> bool:
	return _report_overlay != null and _report_overlay.visible


## Seal and navigation stay inert behind the popup, whatever the input source.
func _on_seal_pressed() -> void:
	if _report_open():
		return
	super._on_seal_pressed()


## While the popup is open, keys act only on it: Escape closes, arrows and paging
## scroll it, Enter and Space reach its focused Close button; everything else
## (Tab focus moves, keys for a control behind it) is swallowed.
func _input(event: InputEvent) -> void:
	if not _report_open() or not event is InputEventKey:
		super._input(event)
		return
	var key := event as InputEventKey
	var focused := get_viewport().gui_get_focus_owner()
	var inside := focused != null and _report_overlay.is_ancestor_of(focused)
	if key.pressed and key.keycode == KEY_ESCAPE:
		_close_report()
	elif key.pressed and inside and key.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		return
	elif key.pressed:
		var step := int(_px(60))
		match key.keycode:
			KEY_DOWN: _report_scroll.scroll_vertical += step
			KEY_UP: _report_scroll.scroll_vertical -= step
			KEY_PAGEDOWN: _report_scroll.scroll_vertical += int(_report_scroll.size.y)
			KEY_PAGEUP: _report_scroll.scroll_vertical -= int(_report_scroll.size.y)
			KEY_HOME: _report_scroll.scroll_vertical = 0
			KEY_END: _report_scroll.scroll_vertical = 100000000
		if not inside:
			_report_close.grab_focus()
	get_viewport().set_input_as_handled()


func _apply_layout() -> void:
	super._apply_layout()
	if _report_margin == null:
		return
	# The popup stays inside the safe area; its height is the whole safe height so
	# the heading and Close button are fixed and only the body scrolls.
	var logical := size / _ui_scale
	var pad := 12.0
	_report_margin.add_theme_constant_override("margin_left", int(_px(_insets.x + pad)))
	_report_margin.add_theme_constant_override("margin_top", int(_px(_insets.y + pad)))
	_report_margin.add_theme_constant_override("margin_right", int(_px(_insets.z + pad)))
	_report_margin.add_theme_constant_override("margin_bottom", int(_px(_insets.w + pad)))
	var width := minf(780.0, logical.x - _insets.x - _insets.z - 2.0 * pad)
	var height := logical.y - _insets.y - _insets.w - 2.0 * pad
	_report_dialog.custom_minimum_size = Vector2(_px(maxf(width, 0.0)), _px(maxf(height, 0.0)))


func _name_of_slot() -> String:
	return Seasons.Slot.TITLES[_scenario.get_scenario()]


func _ask_restart() -> void:
	if _scenario == null or _scenario.get_phase() != ControllerScript.Phase.READY or _overlay.visible or _report_open():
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
	if _scenario == null or _report_open() or (_scenario.is_terminal() and tab not in [Tab.OVERVIEW, Tab.DEBUG]):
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


## The report lives only in the popup: no inline card. The button is enabled once
## a month has been committed (also after a cold reopen and at a terminal end).
func _render_last_month() -> void:
	_last_card.hide()
	_last_button.disabled = _scenario.get_last_outcome().is_empty() or _report_open()


## Opens the popup on the previous committed outcome. Read only: nothing is
## rerolled, resolved or saved, and the page and plan stay as they are.
func _open_report() -> void:
	if _scenario == null or _report_open() or _overlay.visible or not _editing_key.is_empty():
		return
	var model := SeasonFeedback.report_view(_scenario.get_last_outcome(), _scenario.get_last_summary(), _scenario.get_last_climate())
	_clear_report()
	if model.is_empty():
		_report_date.text = ""
		_report_body.add_child(_label("No report available yet.", "MutedLabel", "ReportEmpty", true))
	else:
		_report_date.text = model.date + " sealed"
		_fill_report(model)
	_make_passive(_report_body)
	(_scroll as ScrollScript).stop_inertia("report")
	_report_overlay.visible = true
	_report_scroll.scroll_vertical = 0
	_last_button.disabled = true
	_report_close.grab_focus()


func _close_report() -> void:
	if _report_overlay == null or not _report_overlay.visible:
		return
	(_report_scroll as ScrollScript).stop_inertia("close")
	_report_overlay.visible = false
	_clear_report()
	var focused := get_viewport().gui_get_focus_owner()
	if focused != null and _report_overlay.is_ancestor_of(focused):
		focused.release_focus()
	if _scenario != null:
		_last_button.disabled = _scenario.get_last_outcome().is_empty()


func _clear_report() -> void:
	_report_scroll.scroll_vertical = 0
	for child in _report_body.get_children():
		_report_body.remove_child(child)
		child.queue_free()


func _fill_report(model: Dictionary) -> void:
	# Weather
	var card := _report_card("Weather", "ReportWeather", "wood")
	var season := _label("%s  ·  %s weather" % [model.season, model.severity.to_lower()], "", "ReportSeason", true)
	_body(card).add_child(season)
	_report_row(_body(card), "ReportFoodWork", "food", ThemeScript.GAIN, "Food work %d%% of a usual month" % model.food_pct)
	_report_row(_body(card), "ReportHeatNeed", "wood", ThemeScript.WARN,
		"No heating needed" if model.heating_pct == 0 else "Heating need %d%% of usual" % model.heating_pct)
	# Stores: before → after and the change, one row per resource.
	card = _report_card("Stores", "ReportStores", "coin")
	var head := _hbox(8)
	var resource_head := _label("Resource", "MutedLabel")
	resource_head.custom_minimum_size.x = _px(182)  # icon 24 + gap 8 + name 150
	head.add_child(resource_head)
	var range_head := _label("Before → after", "MutedLabel")
	range_head.custom_minimum_size.x = _px(150)
	head.add_child(range_head)
	head.add_child(_label("Change", "MutedLabel"))
	_body(card).add_child(head)
	for stock in model.stocks:
		var row := _hbox(8, "ReportStock_" + stock.id)
		row.add_child(_icon(stock.id, ThemeScript.ACCENT, 24))
		var title := _label(stock.label, "", "ReportStock_%s_label" % stock.id)
		title.custom_minimum_size.x = _px(150)
		row.add_child(title)
		var span := _label("%d → %d" % [stock.opening, stock.closing], "NumberLabel", "ReportStock_%s_range" % stock.id)
		span.custom_minimum_size.x = _px(150)
		row.add_child(span)
		row.add_child(_icon(_delta_icon(stock.delta), _delta_color(stock.delta), 22))
		row.add_child(_label(_signed(stock.delta), _delta_variation(stock.delta), "ReportStock_%s_delta" % stock.id))
		_body(card).add_child(row)
	# Households: supply against need, then people and homes.
	card = _report_card("Households", "ReportHouseholds", "people")
	for need in model.needs:
		var row := _hbox(8, "ReportNeed_" + need.id)
		row.add_child(_icon(need.resource, ThemeScript.ACCENT, 24))
		var title := _label("%s supply" % need.label, "", "ReportNeed_%s_label" % need.id)
		title.custom_minimum_size.x = _px(190)
		row.add_child(title)
		var amount := _label("%d of %d %s" % [need.supplied, need.required, need.resource], "NumberLabel", "ReportNeed_%s_amount" % need.id)
		amount.custom_minimum_size.x = _px(190)
		row.add_child(amount)
		var met: bool = need.unmet == 0
		row.add_child(_icon("check" if met else "warn", ThemeScript.GAIN if met else ThemeScript.LOSS, 22))
		row.add_child(_label("Met" if met else "Short by %d %s" % [need.unmet, need.resource],
			"GainLabel" if met else "LossLabel", "ReportNeed_%s_status" % need.id, true))
		_body(card).add_child(row)
	for entry in [["people", "People", model.people], ["home", "Homes", model.homes]]:
		var change: int = entry[2].after - entry[2].before
		var row := _hbox(8, "Report_" + entry[0])
		row.add_child(_icon(entry[0], ThemeScript.ACCENT, 24))
		var title := _label(entry[1], "", "Report_%s_label" % entry[0])
		title.custom_minimum_size.x = _px(190)
		row.add_child(title)
		var span := _label("%d → %d" % [entry[2].before, entry[2].after], "NumberLabel", "Report_%s_range" % entry[0])
		span.custom_minimum_size.x = _px(190)
		row.add_child(span)
		row.add_child(_icon(_delta_icon(change), _delta_color(change), 22))
		row.add_child(_label(_signed(change), _delta_variation(change), "Report_%s_delta" % entry[0]))
		_body(card).add_child(row)
	# Labor: totals, then only what changed.
	card = _report_card("Labor", "ReportLabor", "build")
	var totals := _flow("ReportJobs")
	for job in model.jobs:
		totals.add_child(_report_chip(job.id, "%s %d" % [job.label, job.count], "ReportJob_" + job.id))
	totals.add_child(_report_chip("build", "Projects %d" % model.project_workers, "ReportJob_projects"))
	totals.add_child(_report_chip("home", "Housing %d" % model.housing_workers, "ReportJob_housing"))
	totals.add_child(_report_chip("pause", "Idle %d" % model.idle, "ReportJob_idle"))
	_body(card).add_child(totals)
	_body(card).add_child(_label("Changed assignments", "MutedLabel", "ReportChangesHeading"))
	if model.changes.is_empty():
		_report_row(_body(card), "ReportChange_none", "flat", ThemeScript.MUTED, "No assignments changed.")
	for change in model.changes:
		var delta: int = change.after - change.before
		_report_row(_body(card), "ReportChange_" + change.label, _delta_icon(delta), _delta_color(delta),
			"%s %d → %d" % [change.label, change.before, change.after])
	if model.released > 0:
		_report_row(_body(card), "ReportReleased", "next", ThemeScript.WARN, "Finished projects released %d workers." % model.released)
	for cut in model.reductions:
		_report_row(_body(card), "ReportReduced_" + cut.label, "down", ThemeScript.WARN,
			"%s %d → %d after migration" % [cut.label, cut.before, cut.after])
	# Projects.
	card = _report_card("Projects", "ReportProjects", "build")
	if model.projects.is_empty():
		_report_row(_body(card), "ReportProject_none", "flat", ThemeScript.MUTED, "No projects this month.")
	var tones := {"gain": ThemeScript.GAIN, "warn": ThemeScript.WARN, "loss": ThemeScript.LOSS, "muted": ThemeScript.MUTED}
	for project in model.projects:
		_report_row(_body(card), "ReportProject_" + project.label, project.icon, tones[project.tone],
			"%s: %s" % [project.label, project.text])


func _report_card(title: String, node_name: String, icon_kind: String) -> PanelContainer:
	var card := _card(title, node_name, icon_kind)
	_report_body.add_child(card)
	return card


## Icon + text row; the text wraps and never needs colour to be understood.
func _report_row(parent: Control, node_name: String, icon_kind: String, color: Color, text: String) -> Label:
	var row := _hbox(8, node_name)
	row.add_child(_icon(icon_kind, color, 22))
	var label := _label(text, "", node_name + "_text", true)
	row.add_child(label)
	parent.add_child(row)
	return label


func _report_chip(icon_kind: String, text: String, node_name: String) -> Control:
	var chip := _hbox(6, node_name)
	chip.add_child(_icon(icon_kind, ThemeScript.ACCENT, 22))
	chip.add_child(_label(text, "", node_name + "_text"))
	return chip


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
