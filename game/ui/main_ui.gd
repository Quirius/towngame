extends Control
## TownGame P1 main scene: a conventional Overview and one management page over
## the shared MonthController. Desktop and phone use the same nodes, commands
## and state; only the layout adapts to the available width.
##
## Header      committed baseline only (month, generation, committed values)
## Nav bar     fixed Overview / Manage samples buttons, never scrolled away
## Overview    status/errors/recovery, known forecast, uncertain ids, net
##             pending changes, last outcome, the only Seal button
## Management  sample A/B/C edits, group resets, Undo, Reset All (undoable)
##
## Touch: everything passive inside the scroll area passes input up (PASS or
## IGNORE) so a finger drag anywhere on cards/labels scrolls the page via
## TouchScrollContainer; buttons and spin boxes keep STOP for taps.
##
## The UI never resolves a month itself: rendering only reads copies and the
## pure forecast; Seal goes through MonthController.seal() with the token that
## was on screen. There is no manual Save: sealing saves.
##
## Production entry uses the default app-private store (user://). Tests call
## setup() with their own controller (throwaway directory) before adding the
## scene to the tree.

const ControllerScript := preload("res://app/month_controller.gd")
const StoreScript := preload("res://persistence/generation_store.gd")
const RulesScript := preload("res://domain/fixture_rules.gd")
const UiThemeScript := preload("res://ui/ui_theme.gd")
const ReplayDiagnosticScript := preload("res://app/replay_diagnostic.gd")
const TouchScrollScript := preload("res://ui/touch_scroll_container.gd")

## Finger travel (logical px, scaled) before a touch drag scrolls.
const SCROLL_DEADZONE := 12.0

## Short deliberate pause after a successful commit so a physical double tap
## cannot seal the following month by accident.
const SEAL_DEBOUNCE_SEC := 0.8
## Logical width (before UI scale) below which the single-column phone layout is used.
const NARROW_BREAKPOINT := 720.0
const DISPLAY_NAMES := {
	"sample_a": "Sample A",
	"sample_b": "Sample B",
	"sample_c": "Sample C",
	"sample_roll_total": "Roll total",
	"sample_wide": "Wide counter",
}
const SUBPAGE_NAMES := {"alpha": "Alpha", "beta": "Beta"}

enum Page { OVERVIEW, MANAGEMENT }

var _controller: ControllerScript = null
var _quit_handler: Callable = Callable()
var _ui_scale: float = 0.0
var _page: int = Page.OVERVIEW
var _displayed_token: int = -1
var _seal_locked: bool = false
var _notice: String = ""
var _confirm_action: Callable = Callable()
var _narrow: bool = false
var _refreshing: bool = false
## P1 development aid, Android debug builds only: read-only in-memory replay
## result shown in the status text (no storage access, no control).
var _self_check_text: String = ""

var _margin: MarginContainer
var _scroll: ScrollContainer
var _header_month: Label
var _header_values: Label
var _overview: VBoxContainer
var _management: VBoxContainer
var _status_label: Label
var _error_label: Label
var _diagnostics_label: Label
var _recovery_box: HFlowContainer
var _retry_button: Button
var _discard_button: Button
var _reconcile_button: Button
var _reopen_button: Button
var _overview_grid: GridContainer
var _forecast_label: Label
var _uncertain_label: Label
var _pending_label: Label
var _outcome_label: Label
var _manage_button: Button
var _seal_bar: VBoxContainer
var _seal_hint: Label
var _seal_button: Button
var _back_button: Button
var _sample_rows: Dictionary = {}
var _reset_group_buttons: Dictionary = {}
var _undo_button: Button
var _reset_all_button: Button
var _overlay: PanelContainer
var _dialog: PanelContainer
var _confirm_label: Label
var _confirm_ok: Button
var _confirm_cancel: Button


## Optional injection before the node enters the tree (tests). quit_handler
## replaces get_tree().quit(); ui_scale > 0 overrides screen-density detection.
func setup(controller: ControllerScript, quit_handler: Callable = Callable(), ui_scale: float = 0.0) -> void:
	_controller = controller
	_quit_handler = quit_handler
	if ui_scale > 0.0:
		_ui_scale = ui_scale


func _ready() -> void:
	if _controller == null and OS.get_cmdline_user_args().has(ReplayDiagnosticScript.COMMAND_ARG):
		var result := ReplayDiagnosticScript.run()
		print("towngame replay diagnostic: ", JSON.stringify(result))
		get_tree().quit(0 if result["ok"] else 1)
		return
	if _ui_scale <= 0.0:
		_ui_scale = _detect_scale()
	get_tree().set_auto_accept_quit(false)
	get_tree().set_quit_on_go_back(false)
	theme = UiThemeScript.build(_ui_scale)
	_build()
	resized.connect(_apply_layout)
	if _controller == null:
		_controller = ControllerScript.new(StoreScript.new())
	if _controller.get_phase() == ControllerScript.Phase.CLOSED:
		_controller.open()
	if OS.has_feature("mobile") and OS.is_debug_build():
		_self_check_text = format_self_check(ReplayDiagnosticScript.run())
	_apply_layout()
	_refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		request_close()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		go_back()


# --- Public commands (also used by window/back requests) ----------------------

func show_overview() -> void:
	_page = Page.OVERVIEW
	_refresh()
	if _scroll != null:
		(_scroll as TouchScrollContainer).stop_inertia()
		_scroll.scroll_vertical = 0


func show_management() -> void:
	if _controller == null or _controller.is_busy():
		return
	_page = Page.MANAGEMENT
	_notice = ""
	_refresh()
	if _scroll != null:
		(_scroll as TouchScrollContainer).stop_inertia()
		_scroll.scroll_vertical = 0


## Android back: closes the dialog, leaves the management page, or asks to close.
func go_back() -> void:
	if _overlay == null:
		return
	if _overlay.visible:
		_on_confirm_cancel()
	elif _page == Page.MANAGEMENT:
		show_overview()
	else:
		request_close()


## Window close / final back: warns before discarding unsealed work.
func request_close() -> void:
	if _overlay == null or (_controller != null and _controller.is_busy()):
		return
	var warning := _close_warning()
	if warning.is_empty():
		_quit()
	else:
		_ask(warning, "Discard and close", _quit)


## One status line for the replay self-check (first 8 digest characters).
static func format_self_check(result: Dictionary) -> String:
	var digest: String = result["sha256"]
	var expected: String = result["expected"]
	if result["ok"]:
		return "Debug replay self-check: MATCH (%s)" % digest.left(8)
	return "Debug replay self-check: FAIL (%s, expected %s)" % [digest.left(8), expected.left(8)]


func get_controller() -> ControllerScript:
	return _controller


func end_seal_debounce() -> void:
	_seal_locked = false
	_refresh()


func is_seal_locked() -> bool:
	return _seal_locked


func is_narrow_layout() -> bool:
	return _narrow


# --- Building -------------------------------------------------------------------

func _detect_scale() -> float:
	if OS.has_feature("mobile"):
		return clampf(DisplayServer.screen_get_dpi() / 160.0, 1.0, 4.0)
	return clampf(DisplayServer.screen_get_scale(), 1.0, 3.0)


func _px(value: float) -> float:
	return value * _ui_scale


func _build() -> void:
	var background := Panel.new()
	background.name = "Background"
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_margin = MarginContainer.new()
	_margin.name = "Margin"
	add_child(_margin)
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", int(_px(10)))
	_margin.add_child(column)

	column.add_child(_build_header())
	column.add_child(_build_nav_bar())
	var touch_scroll := TouchScrollScript.new()
	touch_scroll.drag_deadzone = _px(SCROLL_DEADZONE)
	_scroll = touch_scroll
	_scroll.name = "Scroll"
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.scroll_deadzone = int(_px(SCROLL_DEADZONE))
	column.add_child(_scroll)
	var pages := VBoxContainer.new()
	pages.name = "Pages"
	pages.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(pages)
	_overview = _build_overview()
	pages.add_child(_overview)
	_management = _build_management()
	pages.add_child(_management)
	_make_passive(pages)
	_seal_bar = _build_seal_bar()
	column.add_child(_seal_bar)

	_overlay = _build_overlay()
	add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## Lets input on passive content reach the scroll container: containers and
## panels PASS, labels IGNORE; interactive controls (and their internals) keep
## their default STOP so taps are handled by the control itself.
func _make_passive(node: Node) -> void:
	if node is BaseButton or node is Range or node is LineEdit:
		return
	if node is Label:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	elif node is Control:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_PASS
	for child in node.get_children():
		_make_passive(child)


func _label(text: String, variation: String = "", node_name: String = "") -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not variation.is_empty():
		label.theme_type_variation = variation
	if not node_name.is_empty():
		label.name = node_name
	return label


func _button(text: String, node_name: String, handler: Callable, variation: String = "") -> Button:
	var button := Button.new()
	button.text = text
	button.name = node_name
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.custom_minimum_size = Vector2(_px(UiThemeScript.TOUCH_TARGET), _px(UiThemeScript.TOUCH_TARGET))
	if not variation.is_empty():
		button.theme_type_variation = variation
	button.pressed.connect(handler)
	return button


## Card = PanelContainer with a VBoxContainer child (get_child(0)).
func _card(title: String, node_name: String = "") -> PanelContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not node_name.is_empty():
		panel.name = node_name
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", int(_px(6)))
	panel.add_child(box)
	if not title.is_empty():
		box.add_child(_label(title, "SectionLabel"))
	return panel


func _build_header() -> Control:
	var panel := PanelContainer.new()
	panel.name = "Header"
	panel.theme_type_variation = "HeaderPanel"
	var box := VBoxContainer.new()
	panel.add_child(box)
	box.add_child(_label("TownGame", "TitleLabel"))
	_header_month = _label("", "", "HeaderMonth")
	_header_values = _label("", "MutedLabel", "HeaderValues")
	box.add_child(_header_month)
	box.add_child(_header_values)
	return panel


## Fixed navigation between header and scroll area; the current page's button
## is disabled so the other one is always the obvious target.
func _build_nav_bar() -> Control:
	var bar := HBoxContainer.new()
	bar.name = "NavBar"
	bar.add_theme_constant_override("separation", int(_px(8)))
	_back_button = _button("Overview", "BackButton", show_overview)
	_manage_button = _button("Manage samples", "ManageButton", show_management)
	_back_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_manage_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(_back_button)
	bar.add_child(_manage_button)
	return bar


func _build_overview() -> VBoxContainer:
	var page := VBoxContainer.new()
	page.name = "OverviewPage"
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", int(_px(10)))

	var status := _card("Status", "StatusCard")
	var status_box := status.get_child(0) as VBoxContainer
	_status_label = _label("", "", "StatusLabel")
	_error_label = _label("", "ErrorLabel", "ErrorLabel")
	_diagnostics_label = _label("", "WarningLabel", "DiagnosticsLabel")
	status_box.add_child(_status_label)
	status_box.add_child(_error_label)
	status_box.add_child(_diagnostics_label)
	_recovery_box = HFlowContainer.new()
	_recovery_box.name = "RecoveryActions"
	_recovery_box.add_theme_constant_override("h_separation", int(_px(8)))
	_recovery_box.add_theme_constant_override("v_separation", int(_px(8)))
	_retry_button = _button("Retry saving", "RetryButton", _on_retry_pressed)
	_discard_button = _button("Discard unsaved result", "DiscardButton", _on_discard_pressed)
	_reconcile_button = _button("Check saved result", "ReconcileButton", _on_reconcile_pressed)
	_reopen_button = _button("Check storage again", "ReopenButton", _on_reopen_pressed)
	for button in [_retry_button, _discard_button, _reconcile_button, _reopen_button]:
		_recovery_box.add_child(button)
	status_box.add_child(_recovery_box)
	page.add_child(status)

	_overview_grid = GridContainer.new()
	_overview_grid.name = "OverviewGrid"
	_overview_grid.columns = 2
	_overview_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_overview_grid.add_theme_constant_override("h_separation", int(_px(10)))
	_overview_grid.add_theme_constant_override("v_separation", int(_px(10)))
	_forecast_label = _add_section("Forecast (known effects)", "ForecastLabel")
	_uncertain_label = _add_section("Not forecast (uncertain)", "UncertainLabel")
	_pending_label = _add_section("Pending changes", "PendingLabel")
	_outcome_label = _add_section("Last sealed month", "OutcomeLabel")
	page.add_child(_overview_grid)
	return page


func _add_section(title: String, label_name: String) -> Label:
	var card := _card(title, label_name.trim_suffix("Label") + "Card")
	var label := _label("", "", label_name)
	(card.get_child(0) as VBoxContainer).add_child(label)
	_overview_grid.add_child(card)
	return label


func _build_seal_bar() -> VBoxContainer:
	var bar := VBoxContainer.new()
	bar.name = "SealBar"
	_seal_hint = _label("", "MutedLabel", "SealHint")
	_seal_button = _button("Seal month", "SealButton", _on_seal_pressed, "PrimaryButton")
	_seal_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(_seal_hint)
	bar.add_child(_seal_button)
	return bar


func _build_management() -> VBoxContainer:
	var page := VBoxContainer.new()
	page.name = "ManagementPage"
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", int(_px(10)))
	page.add_child(_label("Changes stay provisional until you seal the month on the Overview.", "MutedLabel"))

	for subpage in RulesScript.subpage_ids():
		var display: String = SUBPAGE_NAMES.get(subpage, subpage.capitalize())
		var card := _card("Group " + display, "Group_" + subpage)
		var box := card.get_child(0) as VBoxContainer
		for id in RulesScript.ids_on_subpage(subpage):
			box.add_child(_build_sample_row(id))
		var reset := _button("Reset group " + display, "ResetGroup_" + subpage, _on_reset_group_pressed.bind(subpage))
		_reset_group_buttons[subpage] = reset
		box.add_child(reset)
		page.add_child(card)

	var actions := HFlowContainer.new()
	actions.name = "PlanActions"
	actions.add_theme_constant_override("h_separation", int(_px(8)))
	actions.add_theme_constant_override("v_separation", int(_px(8)))
	_undo_button = _button("Undo", "UndoButton", _on_undo_pressed)
	_reset_all_button = _button("Reset all", "ResetAllButton", _on_reset_all_pressed)
	actions.add_child(_undo_button)
	actions.add_child(_reset_all_button)
	page.add_child(actions)
	return page


func _build_sample_row(id: String) -> Control:
	var spec: Array = RulesScript.EDITABLE[id]
	var row := VBoxContainer.new()
	row.name = "Row_" + id
	var info := _label("", "", "Info_" + id)
	row.add_child(info)
	var controls := HBoxContainer.new()
	controls.add_theme_constant_override("separation", int(_px(8)))
	var minus := _button("-", "Minus_" + id, _on_step_pressed.bind(id, -1))
	var spin := SpinBox.new()
	spin.name = "Spin_" + id
	spin.min_value = spec[1]
	spin.max_value = spec[2]
	spin.step = 1
	spin.rounded = true
	spin.allow_greater = false
	spin.allow_lesser = false
	spin.alignment = HORIZONTAL_ALIGNMENT_CENTER
	spin.select_all_on_focus = true
	spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spin.custom_minimum_size = Vector2(_px(96), _px(UiThemeScript.TOUCH_TARGET))
	spin.value_changed.connect(_on_spin_changed.bind(id))
	var plus := _button("+", "Plus_" + id, _on_step_pressed.bind(id, 1))
	controls.add_child(minus)
	controls.add_child(spin)
	controls.add_child(plus)
	row.add_child(controls)
	_sample_rows[id] = {"info": info, "spin": spin, "minus": minus, "plus": plus}
	return row


func _build_overlay() -> PanelContainer:
	var overlay := PanelContainer.new()
	overlay.name = "ConfirmOverlay"
	overlay.theme_type_variation = "OverlayPanel"
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.visible = false
	var center := CenterContainer.new()
	overlay.add_child(center)
	_dialog = PanelContainer.new()
	_dialog.name = "ConfirmDialog"
	_dialog.theme_type_variation = "DialogPanel"
	center.add_child(_dialog)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", int(_px(12)))
	_dialog.add_child(box)
	_confirm_label = _label("", "", "ConfirmLabel")
	box.add_child(_confirm_label)
	var buttons := HFlowContainer.new()
	buttons.add_theme_constant_override("h_separation", int(_px(8)))
	buttons.add_theme_constant_override("v_separation", int(_px(8)))
	_confirm_cancel = _button("Keep planning", "ConfirmCancel", _on_confirm_cancel)
	_confirm_ok = _button("Confirm", "ConfirmOk", _on_confirm_ok)
	buttons.add_child(_confirm_cancel)
	buttons.add_child(_confirm_ok)
	box.add_child(buttons)
	return overlay


func _apply_layout() -> void:
	if _overview_grid == null:
		return
	_narrow = size.x / _ui_scale < NARROW_BREAKPOINT
	_overview_grid.columns = 1 if _narrow else 2
	var margin := int(_px(8.0 if _narrow else 20.0))
	for side in ["left", "right", "top", "bottom"]:
		_margin.add_theme_constant_override("margin_" + side, margin)
	_dialog.custom_minimum_size.x = maxf(0.0, minf(size.x - 2.0 * margin - _px(16), _px(560)))
	for id in _sample_rows:
		var spin: SpinBox = _sample_rows[id]["spin"]
		spin.custom_minimum_size.x = _px(96.0 if _narrow else 160.0)


# --- Rendering (reads only) ---------------------------------------------------

func _refresh() -> void:
	if _controller == null or _header_month == null:
		return
	_refreshing = true
	var phase := _controller.get_phase()
	var planning := phase == ControllerScript.Phase.READY
	var busy := _controller.is_busy()
	var baseline := _controller.get_baseline()
	_displayed_token = _controller.get_seal_token()

	if baseline != null:
		_header_month.text = "Month %d   ·   Generation %d" % [baseline.month, baseline.generation]
		_header_values.text = "Committed: " + _values_text(baseline.fixture_values, RulesScript.required_ids(), "  ·  ")
	else:
		_header_month.text = "No month loaded"
		_header_values.text = "Committed values are shown once saved data loads."

	_status_label.text = _status_text(phase, baseline)
	var errors := _controller.get_errors()
	_error_label.text = "\n".join(errors)
	_error_label.visible = not errors.is_empty()
	var diagnostics := _controller.get_diagnostics()
	_diagnostics_label.text = "Storage notes:\n" + "\n".join(diagnostics) if not diagnostics.is_empty() else ""
	_diagnostics_label.visible = not diagnostics.is_empty()
	_retry_button.visible = phase == ControllerScript.Phase.SAVE_FAILED
	_discard_button.visible = phase == ControllerScript.Phase.SAVE_FAILED
	_reconcile_button.visible = phase == ControllerScript.Phase.RECONCILE_REQUIRED
	_reopen_button.visible = phase == ControllerScript.Phase.CLOSED or phase == ControllerScript.Phase.FAILED_CLOSED
	for button in [_retry_button, _discard_button, _reconcile_button, _reopen_button]:
		(button as Button).disabled = busy
	_recovery_box.visible = _retry_button.visible or _reconcile_button.visible or _reopen_button.visible

	_render_forecast(planning)
	var changes := _controller.pending_changes()
	_pending_label.text = _changes_text(changes) if not changes.is_empty() else "No changes from the committed month."
	_outcome_label.text = _outcome_text(_controller.get_last_outcome())

	_seal_button.disabled = not planning or busy or _seal_locked
	if not planning:
		_seal_hint.text = "Sealing is unavailable until the status above is resolved."
	elif _seal_locked:
		_seal_hint.text = "Saved. Sealing is available again in a moment."
	else:
		_seal_hint.text = "Seal month %d with %d pending change(s). Sealing saves automatically." % [baseline.month, changes.size()]
	_seal_bar.visible = _page == Page.OVERVIEW
	_back_button.disabled = _page == Page.OVERVIEW
	_manage_button.disabled = _page == Page.MANAGEMENT or busy

	_render_management(planning, busy, baseline, changes)
	_overview.visible = _page == Page.OVERVIEW
	_management.visible = _page == Page.MANAGEMENT
	_refreshing = false


func _render_forecast(planning: bool) -> void:
	var forecast = _controller.get_forecast() if planning else null
	if forecast == null:
		_forecast_label.text = "Available while planning."
		_uncertain_label.text = "-"
		return
	if not forecast.is_ok():
		var problems: Array[String] = forecast.get_errors()
		_forecast_label.text = "This plan cannot be resolved: " + (problems[0] if not problems.is_empty() else "invalid plan")
		_uncertain_label.text = "-"
		return
	var known: Dictionary = forecast.get_known_values()
	_forecast_label.text = _values_text(known, RulesScript.required_ids(), "\n")
	var names: Array[String] = []
	for id in forecast.get_uncertain_ids():
		names.append(_display_name(id))
	_uncertain_label.text = "\n".join(names) + "\nDepends on this month's hidden roll; known only after sealing."


func _render_management(planning: bool, busy: bool, baseline, changes: Array[Dictionary]) -> void:
	var plan_values := _controller.get_plan_values()
	var changed_ids: Array[String] = []
	for change in changes:
		changed_ids.append(change["id"])
	for id in _sample_rows:
		var row: Dictionary = _sample_rows[id]
		var spec: Array = RulesScript.EDITABLE[id]
		var committed: int = baseline.fixture_values[id] if baseline != null else 0
		var planned: int = plan_values.get(id, committed)
		(row["info"] as Label).text = "%s: committed %d, plan %d (allowed %d to %d)" % [_display_name(id), committed, planned, spec[1], spec[2]]
		var spin: SpinBox = row["spin"]
		spin.value = planned
		spin.editable = planning and not busy
		(row["minus"] as Button).disabled = not planning or busy or planned <= spec[1]
		(row["plus"] as Button).disabled = not planning or busy or planned >= spec[2]
	for subpage in _reset_group_buttons:
		var any_changed := false
		for id in RulesScript.ids_on_subpage(subpage):
			any_changed = any_changed or changed_ids.has(id)
		(_reset_group_buttons[subpage] as Button).disabled = not planning or busy or not any_changed
	_undo_button.disabled = not planning or busy or not _controller.can_undo()
	_reset_all_button.disabled = not planning or busy or changes.is_empty()


func _status_text(phase: int, baseline) -> String:
	var month: int = baseline.month if baseline != null else 0
	var text := ""
	if phase == ControllerScript.Phase.READY:
		text = "Planning month %d. Changes are provisional until sealed." % month
	elif phase == ControllerScript.Phase.SAVE_FAILED:
		text = "The sealed month could not be saved. Month %d is still the last saved month. Retry saving the same result, or discard it and keep planning." % month
	elif phase == ControllerScript.Phase.RECONCILE_REQUIRED:
		text = "Saving may not have completed. Check the saved result before continuing; the month will not be re-rolled."
	elif phase == ControllerScript.Phase.FAILED_CLOSED:
		text = "Saved data cannot be loaded safely. Nothing was reset or overwritten. Fix storage, then check again."
	else:
		text = "No month is open yet. Check storage again to continue."
	if not _notice.is_empty():
		text += "\n" + _notice
	if not _self_check_text.is_empty():
		text += "\n" + _self_check_text
	return text


func _close_warning() -> String:
	if _controller == null:
		return ""
	var phase := _controller.get_phase()
	var baseline := _controller.get_baseline()
	if phase == ControllerScript.Phase.READY:
		var count := _controller.pending_changes().size()
		if count > 0:
			return "Month %d has %d unsealed change(s). Closing discards them; the last sealed month stays saved." % [baseline.month, count]
	elif phase == ControllerScript.Phase.SAVE_FAILED:
		return "The sealed month is not saved. Closing discards that result; month %d stays as last saved." % baseline.month
	elif phase == ControllerScript.Phase.RECONCILE_REQUIRED:
		return "Saving was not confirmed. On next start the latest valid saved month is loaded; an unconfirmed result may be lost."
	return ""


func _display_name(id: String) -> String:
	return DISPLAY_NAMES.get(id, id.capitalize())


func _values_text(values: Dictionary, order: Array[String], separator: String) -> String:
	var parts: Array[String] = []
	for id in order:
		if values.has(id):
			parts.append("%s %d" % [_display_name(id), values[id]])
	return separator.join(parts)


func _changes_text(changes: Array) -> String:
	var lines: Array[String] = []
	for change in changes:
		var from: int = change["from"]
		var to: int = change["to"]
		lines.append("%s: %d -> %d" % [_display_name(change["id"]), from, to])
	return "\n".join(lines)


func _outcome_text(outcome: Dictionary) -> String:
	if outcome.is_empty():
		return "No month sealed yet in this run."
	var rolls: Array[String] = []
	for roll in outcome["rolls"]:
		rolls.append(str(roll))
	var lines: Array[String] = [
		"Month %d -> %d" % [outcome["from_month"], outcome["to_month"]],
		"Rolls: " + (", ".join(rolls) if not rolls.is_empty() else "none") + " (sum %d)" % outcome["roll_sum"],
	]
	var changes: Array = outcome["changes"]
	if not changes.is_empty():
		lines.append(_changes_text(changes))
	return "\n".join(lines)


# --- Handlers (commands go through the controller) ----------------------------

func _on_spin_changed(value: float, id: String) -> void:
	if _refreshing:
		return
	_apply_edit({id: int(value)})


func _on_step_pressed(id: String, delta: int) -> void:
	var current: int = _controller.get_plan_values().get(id, 0)
	_apply_edit({id: current + delta})


func _apply_edit(edits: Dictionary) -> void:
	_notice = "" if _controller.apply_edits(edits) else "Change not applied."
	_refresh()


func _on_reset_group_pressed(subpage: String) -> void:
	if _controller.reset_subpage(subpage):
		_notice = "Group %s reset to committed values. Undo restores it." % SUBPAGE_NAMES.get(subpage, subpage)
	_refresh()


func _on_undo_pressed() -> void:
	_notice = "Last change undone." if _controller.undo() else ""
	_refresh()


func _on_reset_all_pressed() -> void:
	if _controller.reset_all():
		_notice = "All plan changes reset. Undo restores them."
	_refresh()


func _on_seal_pressed() -> void:
	if _seal_locked or _controller.is_busy() or not _controller.can_seal():
		return
	var token := _displayed_token
	var month := _controller.get_baseline().month
	_seal_locked = true
	_seal_button.disabled = true
	if _controller.seal(token):
		_notice = "Month %d sealed and saved. Now planning month %d." % [month, month + 1]
		_start_seal_debounce()
	else:
		_seal_locked = false
		_notice = "Month %d was not advanced." % month
	_refresh()


func _start_seal_debounce() -> void:
	_seal_locked = true
	if is_inside_tree():
		get_tree().create_timer(SEAL_DEBOUNCE_SEC).timeout.connect(end_seal_debounce)


func _on_retry_pressed() -> void:
	if _controller.is_busy():
		return
	if _controller.retry_save():
		_notice = "Saved. Now planning month %d." % _controller.get_baseline().month
		_start_seal_debounce()
	else:
		_notice = "Saving failed again."
	_refresh()


func _on_discard_pressed() -> void:
	_ask("Discard the unsaved sealed result? Month %d stays as last saved and your plan is kept." % _controller.get_baseline().month,
		"Discard result", _discard_failed_save)


func _discard_failed_save() -> void:
	if _controller.discard_failed_save():
		_notice = "Unsaved result discarded. Your plan is unchanged."
	_refresh()


func _on_reconcile_pressed() -> void:
	if _controller.is_busy():
		return
	if _controller.reconcile():
		_notice = "Saved result confirmed. Now planning month %d." % _controller.get_baseline().month
		_start_seal_debounce()
	else:
		_notice = ""
	_refresh()


func _on_reopen_pressed() -> void:
	if _controller.is_busy():
		return
	_controller.open()
	_page = Page.OVERVIEW
	_notice = ""
	_refresh()


func _ask(message: String, ok_text: String, action: Callable) -> void:
	_confirm_label.text = message
	_confirm_ok.text = ok_text
	_confirm_action = action
	_overlay.visible = true
	if is_inside_tree():
		_confirm_cancel.grab_focus()


func _on_confirm_ok() -> void:
	var action := _confirm_action
	_confirm_action = Callable()
	_overlay.visible = false
	if action.is_valid():
		action.call()


func _on_confirm_cancel() -> void:
	_confirm_action = Callable()
	_overlay.visible = false


func _quit() -> void:
	if _quit_handler.is_valid():
		_quit_handler.call()
	else:
		get_tree().quit()
