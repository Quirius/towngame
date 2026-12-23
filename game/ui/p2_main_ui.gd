extends Control
## TownGame P2 main scene: Overview and "Manage resources" over P2MonthController.
## Desktop and phone share nodes, commands and state; only the layout adapts.
##
## Header     committed baseline only (month, generation, committed stock)
## Nav bar    fixed Overview / Manage resources buttons, never scrolled away
## Overview   status/errors/recovery, committed month, pending changes, the exact
##            FORECAST of the next month (nothing debited until Seal), and the
##            last SEALED outcome (saved result), shown as separate cards
## Manage     two sample competing claims (resource, amount, priority) and the
##            explicit per-month reserve override, Restore default protection,
##            Reset claims, Undo, Reset all
## Seal bar   fixed below the scroll area, visible on Overview only
##
## All numbers are a PROVISIONAL TEST FIXTURE (P2Rules), not the final economy.
## There is no workforce, politics, morale, population or project building here.
##
## Touch: same verified scheme as P1. Passive content (cards, containers, labels)
## uses PASS/IGNORE so a finger drag over it scrolls via TouchScrollContainer;
## buttons keep STOP and handle taps. A drag that starts on a button does not
## scroll and, because Godot's release-action buttons only fire when the finger
## is released on them, does not edit either. Choices are explicit values
## (idempotent), never "flip" toggles, so a repeated event cannot double-edit.
##
## Nodes are built once; refresh only updates text/state, so scrolling and a tap
## in progress are not disturbed. The UI never resolves a month: Seal goes through
## P2MonthController.seal() with the token that was on screen.
##
## Production uses the default store user://towngame/p2_active_run. Tests call
## setup() with their own controller (throwaway directory) before entering the tree.

const ControllerScript := preload("res://app/p2_month_controller.gd")
const ForecastScript := preload("res://domain/p2_forecast.gd")
const StateScript := preload("res://domain/p2_month_state.gd")
const RulesScript := preload("res://domain/p2_rules.gd")
const UiThemeScript := preload("res://ui/ui_theme.gd")
const ReplayDiagnosticScript := preload("res://app/p2_replay_diagnostic.gd")
const TouchScrollScript := preload("res://ui/touch_scroll_container.gd")

## Debug command line argument (after "--"): prints the P2 replay result and exits.
const COMMAND_ARG := "--towngame-replay-diagnostic"
## Finger travel (logical px, scaled) before a touch drag scrolls.
const SCROLL_DEADZONE := 12.0
## Pause after a successful commit so a physical double tap cannot seal the next month.
const SEAL_DEBOUNCE_SEC := 0.8
## Logical width (before UI scale) below which the single-column phone layout is used.
const NARROW_BREAKPOINT := 720.0
const RESOURCE_ORDER: Array[String] = ["food", "wood", "stone", "coin"]
const RESOURCE_NAMES := {"food": "Food", "wood": "Wood", "stone": "Stone", "coin": "Coin"}
const PRIORITY_NAMES := {"high": "High", "normal": "Normal", "low": "Low"}
const CLAIM_NAMES := {"claim_a": "Claim A", "claim_b": "Claim B"}
const NEED_NAMES := {"food": "Food", "heating": "Heating"}
const RESERVE_IDS: Array[String] = ["off", "on"]
const RESERVE_NAMES := {"off": "Default protection", "on": "Reserve first (override)"}

enum Page { OVERVIEW, MANAGEMENT }

var _controller: ControllerScript = null
var _quit_handler: Callable = Callable()
var _ui_scale: float = 0.0
var _show_self_check: bool = false
var _page: int = Page.OVERVIEW
var _displayed_token: int = -1
var _seal_locked: bool = false
var _notice: String = ""
var _confirm_action: Callable = Callable()
var _narrow: bool = false
var _self_check_text: String = ""

var _margin: MarginContainer
var _scroll: ScrollContainer
var _header_month: Label
var _header_values: Label
var _overview: VBoxContainer
var _management: VBoxContainer
var _status_label: Label
var _scroll_debug_label: Label  # debug builds only: last fling diagnostic
var _error_label: Label
var _diagnostics_label: Label
var _recovery_box: HFlowContainer
var _retry_button: Button
var _discard_button: Button
var _reconcile_button: Button
var _reopen_button: Button
var _committed_label: Label
var _pending_label: Label
var _forecast_note: Label
var _forecast_grid: GridContainer
var _ledger_labels: Dictionary = {}
var _forecast_households_label: Label
var _forecast_claims_label: Label
var _forecast_shortages_label: Label
var _outcome_label: Label
var _back_button: Button
var _manage_button: Button
var _seal_bar: VBoxContainer
var _seal_hint: Label
var _seal_button: Button
var _manage_notice: Label
var _locked_label: Label
var _claim_ui: Dictionary = {}
var _protection_label: Label
var _restore_button: Button
var _effect_label: Label
var _reset_claims_button: Button
var _undo_button: Button
var _reset_all_button: Button
var _overlay: PanelContainer
var _dialog: PanelContainer
var _confirm_label: Label
var _confirm_ok: Button
var _confirm_cancel: Button


## Optional injection before the node enters the tree (tests). quit_handler
## replaces get_tree().quit(); ui_scale > 0 overrides screen-density detection;
## self_check shows the in-memory replay status line.
func setup(controller: ControllerScript, quit_handler: Callable = Callable(), ui_scale: float = 0.0, self_check: bool = false) -> void:
	_controller = controller
	_quit_handler = quit_handler
	_show_self_check = self_check
	if ui_scale > 0.0:
		_ui_scale = ui_scale


func _ready() -> void:
	if _controller == null and OS.get_cmdline_user_args().has(COMMAND_ARG):
		# In-memory only: no controller, no storage access, no save side effect.
		var result := ReplayDiagnosticScript.run()
		print("towngame P2 replay diagnostic: ", JSON.stringify(diagnostic_summary(result)))
		get_tree().quit(0 if result["ok"] else 1)
		return
	if _ui_scale <= 0.0:
		_ui_scale = _detect_scale()
	get_tree().set_auto_accept_quit(false)
	get_tree().set_quit_on_go_back(false)
	var built := UiThemeScript.build(_ui_scale)
	# Toggle buttons use hover_pressed on desktop; reuse the pressed look.
	built.set_stylebox("hover_pressed", "Button", built.get_stylebox("pressed", "Button"))
	built.set_color("font_hover_pressed_color", "Button", UiThemeScript.TEXT)
	theme = built
	_build()
	resized.connect(_apply_layout)
	if _controller == null:
		_controller = ControllerScript.new()
		_show_self_check = OS.is_debug_build()
	if _controller.get_phase() == ControllerScript.Phase.CLOSED:
		_controller.open()
	if _show_self_check:
		_self_check_text = format_self_check(ReplayDiagnosticScript.run())
	_apply_layout()
	_refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		request_close()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		go_back()


# --- Public commands (also used by window/back requests and tests) -------------

func show_overview() -> void:
	_page = Page.OVERVIEW
	if _scroll != null:
		(_scroll as TouchScrollContainer).stop_inertia("navigation")
	_refresh()
	if _scroll != null:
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


## Android back: closes the dialog, leaves Manage, or asks to close.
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
		return "P2 replay self-check: MATCH (%s)" % digest.left(8)
	return "P2 replay self-check: FAIL (%s, expected %s)" % [digest.left(8), expected.left(8)]


## JSON-safe digest result printed by the debug command line diagnostic.
static func diagnostic_summary(result: Dictionary) -> Dictionary:
	return {
		"run_kind": RulesScript.RUN_KIND, "ok": result["ok"], "months": result["months"],
		"sha256": result["sha256"], "expected": result["expected"], "errors": result["errors"],
		"status": format_self_check(result),
	}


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
## panels PASS, labels IGNORE; interactive controls keep their default STOP.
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


## Card with one text label; returns the label (card is its ancestor).
func _text_card(parent: Control, title: String, card_name: String, label_name: String) -> Label:
	var card := _card(title, card_name)
	var label := _label("", "", label_name)
	(card.get_child(0) as VBoxContainer).add_child(label)
	parent.add_child(card)
	return label


func _flow(separation: float = 8.0) -> HFlowContainer:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", int(_px(separation)))
	flow.add_theme_constant_override("v_separation", int(_px(separation)))
	return flow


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
	_manage_button = _button("Manage resources", "ManageButton", show_management)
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
	_scroll_debug_label = _label("", "", "ScrollDebugLabel")
	_scroll_debug_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_scroll_debug_label.clip_text = false
	_scroll_debug_label.visible = false
	status_box.add_child(_scroll_debug_label)
	status_box.add_child(_error_label)
	status_box.add_child(_diagnostics_label)
	_recovery_box = _flow()
	_recovery_box.name = "RecoveryActions"
	_retry_button = _button("Retry saving", "RetryButton", _on_retry_pressed)
	_discard_button = _button("Discard unsaved result", "DiscardButton", _on_discard_pressed)
	_reconcile_button = _button("Check saved result", "ReconcileButton", _on_reconcile_pressed)
	_reopen_button = _button("Check storage again", "ReopenButton", _on_reopen_pressed)
	for button in [_retry_button, _discard_button, _reconcile_button, _reopen_button]:
		_recovery_box.add_child(button)
	status_box.add_child(_recovery_box)
	page.add_child(status)

	_committed_label = _text_card(page, "Committed month (saved)", "CommittedCard", "CommittedLabel")
	_pending_label = _text_card(page, "Pending changes (not saved)", "PendingCard", "PendingLabel")

	var forecast_head := _card("Forecast: next month (not sealed)", "ForecastHeadCard")
	_forecast_note = _label("", "MutedLabel", "ForecastNote")
	(forecast_head.get_child(0) as VBoxContainer).add_child(_forecast_note)
	page.add_child(forecast_head)
	_forecast_grid = GridContainer.new()
	_forecast_grid.name = "ForecastGrid"
	_forecast_grid.columns = 2
	_forecast_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_forecast_grid.add_theme_constant_override("h_separation", int(_px(10)))
	_forecast_grid.add_theme_constant_override("v_separation", int(_px(10)))
	for r in RESOURCE_ORDER:
		_ledger_labels[r] = _text_card(_forecast_grid, "Forecast " + _resource_name(r), "ForecastCard_" + r, "Ledger_" + r)
	page.add_child(_forecast_grid)
	_forecast_households_label = _text_card(page, "Forecast: households and housing", "ForecastHousingCard", "ForecastHousingLabel")
	_forecast_claims_label = _text_card(page, "Forecast: competing claims", "ForecastClaimsCard", "ForecastClaimsLabel")
	_forecast_shortages_label = _text_card(page, "Forecast: shortages", "ForecastShortagesCard", "ShortagesLabel")
	_outcome_label = _text_card(page, "Last sealed month (saved result, not a forecast)", "OutcomeCard", "OutcomeLabel")
	return page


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
	page.add_child(_label("Two sample competing claims on the shared stockpile: a provisional test fixture, not the final economy. Changes stay provisional until you seal the month on Overview.", "MutedLabel"))
	_manage_notice = _label("", "", "ManageNotice")
	_locked_label = _label("Editing is locked until the status on Overview is resolved.", "WarningLabel", "LockedLabel")
	page.add_child(_manage_notice)
	page.add_child(_locked_label)
	for claim in RulesScript.CLAIM_IDS:
		page.add_child(_build_claim_card(claim))

	var protection := _card("Household protection", "ProtectionCard")
	var protection_box := protection.get_child(0) as VBoxContainer
	_protection_label = _label("", "", "ProtectionLabel")
	protection_box.add_child(_protection_label)
	_restore_button = _button("Restore default protection", "RestoreProtectionButton", _on_restore_protection_pressed)
	protection_box.add_child(_restore_button)
	page.add_child(protection)

	_effect_label = _text_card(page, "Effect of this plan (forecast)", "EffectCard", "EffectLabel")

	var actions := _flow()
	actions.name = "PlanActions"
	_reset_claims_button = _button("Reset claims", "ResetClaimsButton", _on_reset_claims_pressed)
	_undo_button = _button("Undo", "UndoButton", _on_undo_pressed)
	_reset_all_button = _button("Reset all", "ResetAllButton", _on_reset_all_pressed)
	for button in [_reset_claims_button, _undo_button, _reset_all_button]:
		actions.add_child(button)
	page.add_child(actions)
	return page


func _build_claim_card(claim: String) -> Control:
	var card := _card(_claim_name(claim) + " (sample)", "ClaimCard_" + claim)
	var box := card.get_child(0) as VBoxContainer
	var ui := {}
	var info := _label("", "", "ClaimInfo_" + claim)
	box.add_child(info)
	ui["info"] = info

	box.add_child(_label("Resource", "MutedLabel"))
	ui["res"] = _choice_row(box, "Res_" + claim, RESOURCE_ORDER, RESOURCE_NAMES, claim, _on_resource_pressed)
	box.add_child(_label("Priority", "MutedLabel"))
	var priorities: Array[String] = []
	priorities.assign(RulesScript.PRIORITIES)
	ui["prio"] = _choice_row(box, "Prio_" + claim, priorities, PRIORITY_NAMES, claim, _on_priority_pressed)

	box.add_child(_label("Amount per month", "MutedLabel"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(_px(6)))
	var steps := {}
	for step in [-10, -1]:
		steps[step] = _button("%d" % step, "Minus%d_%s" % [-step, claim], _on_amount_pressed.bind(claim, step))
		(steps[step] as Button).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(steps[step])
	var amount := _label("", "", "Amount_" + claim)
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	amount.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(amount)
	for step in [1, 10]:
		steps[step] = _button("+%d" % step, "Plus%d_%s" % [step, claim], _on_amount_pressed.bind(claim, step))
		(steps[step] as Button).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(steps[step])
	box.add_child(row)
	ui["amount"] = amount
	ui["steps"] = steps

	box.add_child(_label("Household protection this month", "MutedLabel"))
	ui["reserve"] = _choice_row(box, "Reserve_" + claim, RESERVE_IDS, RESERVE_NAMES, claim, _on_reserve_pressed)
	var note := _label("", "WarningLabel", "ReserveNote_" + claim)
	box.add_child(note)
	ui["note"] = note
	_claim_ui[claim] = ui
	return card


## Row of mutually exclusive toggle buttons; every press sets one explicit value
## (handler gets the id last), so repeating a press changes nothing.
func _choice_row(parent: VBoxContainer, prefix: String, ids: Array[String], names: Dictionary, claim: String, handler: Callable) -> Dictionary:
	var flow := _flow(6.0)
	var group := ButtonGroup.new()
	var buttons := {}
	for id in ids:
		var button := Button.new()
		button.name = "%s_%s" % [prefix, id]
		button.text = names[id]
		button.toggle_mode = true
		button.button_group = group
		button.custom_minimum_size = Vector2(_px(UiThemeScript.TOUCH_TARGET), _px(UiThemeScript.TOUCH_TARGET))
		button.pressed.connect(handler.bind(claim, id))
		flow.add_child(button)
		buttons[id] = button
	parent.add_child(flow)
	return buttons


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
	var buttons := _flow()
	_confirm_cancel = _button("Keep planning", "ConfirmCancel", _on_confirm_cancel)
	_confirm_ok = _button("Confirm", "ConfirmOk", _on_confirm_ok)
	buttons.add_child(_confirm_cancel)
	buttons.add_child(_confirm_ok)
	box.add_child(buttons)
	return overlay


func _apply_layout() -> void:
	if _forecast_grid == null:
		return
	_narrow = size.x / _ui_scale < NARROW_BREAKPOINT
	_forecast_grid.columns = 1 if _narrow else 2
	var margin := int(_px(8.0 if _narrow else 20.0))
	for side in ["left", "right", "top", "bottom"]:
		_margin.add_theme_constant_override("margin_" + side, margin)
	_dialog.custom_minimum_size.x = maxf(0.0, minf(size.x - 2.0 * margin - _px(16), _px(560)))


# --- Rendering (reads only; updates existing nodes) ---------------------------------

func _set_text(label: Label, text: String) -> void:
	if label.text != text:
		label.text = text


func _refresh() -> void:
	if _controller == null or _header_month == null:
		return
	var phase: int = _controller.get_phase()
	var planning: bool = phase == ControllerScript.Phase.READY
	var busy: bool = _controller.is_busy()
	var baseline: StateScript = _controller.get_baseline()
	_displayed_token = _controller.get_seal_token()

	var allocation: Dictionary = {}
	var forecast_problem := ""
	if planning:
		var forecast: ForecastScript = _controller.get_forecast()
		if forecast != null and forecast.is_ok():
			allocation = forecast.get_allocation()
		else:
			forecast_problem = "invalid plan"
			if forecast != null:
				var problems: Array[String] = forecast.get_errors()
				if not problems.is_empty():
					forecast_problem = problems[0]

	if baseline != null:
		_set_text(_header_month, "Committed month %d   ·   Generation %d" % [baseline.month, baseline.generation])
		_set_text(_header_values, "Saved stock: " + _stock_text(baseline.stocks, "  ·  "))
	else:
		_set_text(_header_month, "No month loaded")
		_set_text(_header_values, "Committed values are shown once saved data loads.")

	_set_text(_status_label, _status_text(phase, baseline))
	if _show_self_check and _scroll_debug_label != null and _scroll != null:
		_scroll_debug_label.visible = true
		_scroll_debug_label.text = (_scroll as TouchScrollContainer).debug_line()
	var errors := _controller.get_errors()
	_set_text(_error_label, "\n".join(errors))
	_error_label.visible = not errors.is_empty()
	var diagnostics := _controller.get_diagnostics()
	_set_text(_diagnostics_label, "Storage notes:\n" + "\n".join(diagnostics) if not diagnostics.is_empty() else "")
	_diagnostics_label.visible = not diagnostics.is_empty()
	_retry_button.visible = phase == ControllerScript.Phase.SAVE_FAILED
	_discard_button.visible = phase == ControllerScript.Phase.SAVE_FAILED
	_reconcile_button.visible = phase == ControllerScript.Phase.RECONCILE_REQUIRED
	_reopen_button.visible = phase == ControllerScript.Phase.CLOSED or phase == ControllerScript.Phase.FAILED_CLOSED
	for button in [_retry_button, _discard_button, _reconcile_button, _reopen_button]:
		(button as Button).disabled = busy
	_recovery_box.visible = _retry_button.visible or _reconcile_button.visible or _reopen_button.visible

	_set_text(_committed_label, _committed_text(baseline))
	var changes := _controller.pending_changes()
	_set_text(_pending_label, _changes_text(changes) if not changes.is_empty() else "No changes from the committed month.")
	_render_forecast(planning, baseline, allocation, forecast_problem)
	_set_text(_outcome_label, _outcome_text(_controller.get_last_outcome()))

	var override_names := _override_names()
	_seal_button.disabled = not planning or busy or _seal_locked
	if not planning:
		_set_text(_seal_hint, "Sealing is unavailable until the status above is resolved.")
	elif _seal_locked:
		_set_text(_seal_hint, "Saved. Sealing is available again in a moment.")
	else:
		var hint := "Seal month %d with %d pending change(s). Sealing saves automatically." % [baseline.month, changes.size()]
		if not override_names.is_empty():
			hint += "\nOverride on: %s paid before household needs this month only." % ", ".join(override_names)
		_set_text(_seal_hint, hint)
	_seal_bar.visible = _page == Page.OVERVIEW
	_back_button.disabled = _page == Page.OVERVIEW
	_manage_button.disabled = _page == Page.MANAGEMENT or busy

	_render_management(planning, busy, baseline, allocation, override_names)
	_overview.visible = _page == Page.OVERVIEW
	_management.visible = _page == Page.MANAGEMENT


func _render_forecast(planning: bool, baseline: StateScript, allocation: Dictionary, problem: String) -> void:
	if allocation.is_empty():
		var why := "Available while planning." if problem.is_empty() else "This plan cannot be resolved: " + problem
		if not planning:
			why = "Unavailable until the status above is resolved."
		_set_text(_forecast_note, why)
		for r in RESOURCE_ORDER:
			_set_text(_ledger_labels[r], "-")
		_set_text(_forecast_households_label, "-")
		_set_text(_forecast_claims_label, "-")
		_set_text(_forecast_shortages_label, "-")
		return
	_set_text(_forecast_note, "Preview of month %d -> %d from the plan below. Exact, nothing is debited until you seal. Net flow already includes ordinary household production and use." % [baseline.month, baseline.month + 1])
	for r in RESOURCE_ORDER:
		_set_text(_ledger_labels[r], _ledger_text(allocation["ledger"][r]))
	_set_text(_forecast_households_label, _needs_text(allocation) + "\n" + _housing_text(allocation))
	_set_text(_forecast_claims_label, _claims_text(allocation))
	_set_text(_forecast_shortages_label, _shortages_text(allocation))


func _render_management(planning: bool, busy: bool, baseline: StateScript, allocation: Dictionary, override_names: Array[String]) -> void:
	var values: Dictionary = _controller.get_plan_values()
	var editable: bool = planning and not busy
	_set_text(_manage_notice, _notice)
	_manage_notice.visible = not _notice.is_empty()
	_locked_label.visible = not planning
	var claims_changed := false
	for change in _controller.pending_changes():
		if RulesScript.subpage_of(change["id"]) == RulesScript.SUBPAGE_CLAIMS:
			claims_changed = true
	for claim in RulesScript.CLAIM_IDS:
		var ui: Dictionary = _claim_ui[claim]
		var committed: Dictionary = {"amount": 0, "priority": "normal", "resource": "coin"}
		if baseline != null:
			committed = baseline.claims[claim]
		var resource: String = values.get(claim + "_resource", committed["resource"])
		var priority: String = values.get(claim + "_priority", committed["priority"])
		var amount: int = values.get(claim + "_amount", committed["amount"])
		var reserved: bool = values.get(claim + "_reserve", false)
		_set_text(ui["info"], "Committed: %s %d, %s priority.\nPlan: %s %d, %s priority, %s." % [
			_resource_name(committed["resource"]), committed["amount"], _priority_name(committed["priority"]).to_lower(),
			_resource_name(resource), amount, _priority_name(priority).to_lower(),
			"RESERVE OVERRIDE ON" if reserved else "default protection"])
		_sync_choice(ui["res"], resource, editable)
		_sync_choice(ui["prio"], priority, editable)
		_sync_choice(ui["reserve"], "on" if reserved else "off", editable)
		_set_text(ui["amount"], str(amount))
		var steps: Dictionary = ui["steps"]
		for step in steps:
			var delta: int = step
			(steps[step] as Button).disabled = not editable or (delta < 0 and amount <= 0) or (delta > 0 and amount >= RulesScript.CLAIM_AMOUNT_MAX)
		_set_text(ui["note"], "OVERRIDE ON: %s is paid before household food and heating. Households may go short. This month only; resets to default protection after Seal." % _claim_name(claim) if reserved else "Default: household food and heating needs are paid before this claim.")
		var note_variation := "WarningLabel" if reserved else "MutedLabel"
		if (ui["note"] as Label).theme_type_variation != note_variation:
			(ui["note"] as Label).theme_type_variation = note_variation
	if override_names.is_empty():
		_set_text(_protection_label, "Default protection is in force: household food and heating needs are paid before both claims.")
	else:
		_set_text(_protection_label, "OVERRIDE ACTIVE this month for %s. Restore default protection (or Undo) reverses it; Seal resets it automatically." % ", ".join(override_names))
	_restore_button.disabled = not editable or override_names.is_empty()
	_reset_claims_button.disabled = not editable or not claims_changed
	_undo_button.disabled = not editable or not _controller.can_undo()
	_reset_all_button.disabled = not editable or _controller.pending_changes().is_empty()
	if allocation.is_empty():
		_set_text(_effect_label, "-")
	else:
		var closing: Dictionary = {}
		for r in RESOURCE_ORDER:
			closing[r] = allocation["ledger"][r]["closing"]
		_set_text(_effect_label, "Closing stock: %s\n%s" % [_stock_text(closing, "  ·  "), _shortages_text(allocation)])


func _sync_choice(buttons: Dictionary, selected: String, editable: bool) -> void:
	for id in buttons:
		var button := buttons[id] as Button
		button.set_pressed_no_signal(id == selected)
		button.disabled = not editable


# --- Text ---------------------------------------------------------------------------

func _resource_name(id: String) -> String:
	return RESOURCE_NAMES.get(id, id.capitalize())


func _priority_name(id: String) -> String:
	return PRIORITY_NAMES.get(id, id.capitalize())


func _claim_name(id: String) -> String:
	return CLAIM_NAMES.get(id, id.capitalize())


func _signed(value: int) -> String:
	return "%+d" % value


func _debit(value: int) -> String:
	return "-%d" % value if value > 0 else "0"


func _stock_text(stocks: Dictionary, separator: String) -> String:
	var parts: Array[String] = []
	for id in RESOURCE_ORDER:
		parts.append("%s %d" % [_resource_name(id), stocks[id]])
	return separator.join(parts)


func _override_names() -> Array[String]:
	var names: Array[String] = []
	var values: Dictionary = _controller.get_plan_values()
	for claim in RulesScript.CLAIM_IDS:
		if values.get(claim + "_reserve", false):
			names.append(_claim_name(claim))
	return names


func _committed_text(baseline: StateScript) -> String:
	if baseline == null:
		return "Committed values are shown once saved data loads."
	var unhoused: int = maxi(0, baseline.households - baseline.housing_units)
	var lines: Array[String] = []
	for id in RESOURCE_ORDER:
		lines.append("%s %d" % [_resource_name(id), baseline.stocks[id]])
	lines.append("Households %d" % baseline.households)
	lines.append("Housing capacity %d units (%d households unhoused)" % [baseline.housing_units, unhoused])
	return "\n".join(lines)


func _ledger_text(entry: Dictionary) -> String:
	var routine := "Applied routine %s" % _signed(entry["routine_applied"])
	if entry["routine_shortfall"] > 0:
		routine += ", shortfall %d (stock emptied, no debt)" % entry["routine_shortfall"]
	var lines: Array[String] = [
		"Opening %d" % entry["opening"],
		"Net flow %s (ordinary household activity already included)" % _signed(entry["routine_flow"]),
		routine,
		"Household top-up %s" % _debit(entry["household_topup"]),
		"Competing claims %s" % _debit(entry["claims_paid"]),
		"Housing materials %s" % _debit(entry["housing_paid"]),
		"Closing %d" % entry["closing"],
	]
	return "\n".join(lines)


func _needs_text(allocation: Dictionary) -> String:
	var lines: Array[String] = []
	for need in RulesScript.NEED_IDS:
		var e: Dictionary = allocation["needs"][need]
		var line := "%s need: %d %s required from the stockpile, %d supplied, %d unmet" % [
			NEED_NAMES[need], e["required"], e["resource"], e["supplied"], e["unmet"]]
		if e["diverted_by_override"] > 0:
			line += " (%d diverted by this month's override)" % e["diverted_by_override"]
		lines.append(line)
	return "\n".join(lines)


func _housing_text(allocation: Dictionary) -> String:
	var h: Dictionary = allocation["housing"]
	var lines: Array[String] = [
		"Housing: %d households, capacity %d -> %d (%s units)" % [h["households"], h["units_before"], h["units_after"], _signed(h["built"])],
		"Built %d of %d desired; labor needed %d, used %d, available %d worker-equivalents" % [h["built"], h["desired"], h["labor_needed"], h["labor_used"], h["labor_available"]],
		"Households without housing after: %d" % h["unhoused_after"],
	]
	var materials: Array[String] = []
	for r in RESOURCE_ORDER:
		var m: Dictionary = h["materials"][r]
		if m["needed"] > 0:
			materials.append("%s %d of %d" % [_resource_name(r), m["paid"], m["needed"]])
	if not materials.is_empty():
		lines.append("Materials paid: " + ", ".join(materials))
	if not (h["limited_by"] as Array).is_empty():
		lines.append("Limited by: " + ", ".join(PackedStringArray(h["limited_by"])))
	return "\n".join(lines)


func _claims_text(allocation: Dictionary) -> String:
	var lines: Array[String] = []
	for claim in RulesScript.CLAIM_IDS:
		var e: Dictionary = allocation["claims"][claim]
		lines.append("%s (%s, %s priority, %s): requested %d, paid %d, short %d" % [
			_claim_name(claim), _resource_name(e["resource"]), _priority_name(e["priority"]).to_lower(),
			"reserved first" if e["reserved"] else "default order", e["requested"], e["paid"], e["short"]])
	return "\n".join(lines)


func _shortages_text(allocation: Dictionary) -> String:
	var lines := RulesScript.describe_shortages(allocation)
	return "\n".join(lines) if not lines.is_empty() else "No shortages."


func _change_text(change: Dictionary) -> String:
	var id: String = change["id"]
	var spec := RulesScript.choice_spec(id)
	var claim := _claim_name(spec[0])
	var from: Variant = change["from"]
	var to: Variant = change["to"]
	match spec[1]:
		"resource":
			return "%s resource: %s -> %s" % [claim, _resource_name(from), _resource_name(to)]
		"priority":
			return "%s priority: %s -> %s" % [claim, _priority_name(from), _priority_name(to)]
		"reserve":
			return "%s reserve override (this month only): %s -> %s" % [claim, "on" if from else "off", "ON" if to else "off"]
	return "%s %s: %d -> %d" % [claim, spec[1], from, to]


func _changes_text(changes: Array) -> String:
	var lines: Array[String] = []
	for change in changes:
		lines.append(_change_text(change))
	return "\n".join(lines)


func _outcome_text(outcome: Dictionary) -> String:
	if outcome.is_empty():
		return "No month sealed yet in this run."
	var allocation: Dictionary = outcome["allocation"]
	var lines: Array[String] = ["SEALED month %d -> %d (saved generation %d)" % [outcome["from_month"], outcome["to_month"], outcome["generation"]]]
	for r in RESOURCE_ORDER:
		var e: Dictionary = allocation["ledger"][r]
		var line := "%s: opening %d, routine %s, top-up %s, claims %s, housing %s, closing %d" % [
			_resource_name(r), e["opening"], _signed(e["routine_applied"]), _debit(e["household_topup"]),
			_debit(e["claims_paid"]), _debit(e["housing_paid"]), e["closing"]]
		if e["routine_shortfall"] > 0:
			line += " (routine shortfall %d)" % e["routine_shortfall"]
		lines.append(line)
	lines.append(_needs_text(allocation))
	lines.append(_claims_text(allocation))
	lines.append(_housing_text(allocation))
	lines.append(_shortages_text(allocation))
	return "\n".join(lines)


func _status_text(phase: int, baseline: StateScript) -> String:
	var month: int = baseline.month if baseline != null else 0
	var text := ""
	if phase == ControllerScript.Phase.READY:
		text = "Planning month %d. Changes and the forecast are provisional until sealed." % month
	elif phase == ControllerScript.Phase.SAVE_FAILED:
		text = "The sealed month could not be saved. Month %d is still the last saved month. Retry saving the same result, or discard it and keep planning." % month
	elif phase == ControllerScript.Phase.RECONCILE_REQUIRED:
		text = "Saving may not have completed. Check the saved result before continuing; the month will not be resolved twice."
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
	var phase: int = _controller.get_phase()
	var baseline: StateScript = _controller.get_baseline()
	if phase == ControllerScript.Phase.READY:
		var count := _controller.pending_changes().size()
		if count > 0:
			return "Month %d has %d unsealed change(s). Closing discards them (an override is never kept); the last sealed month stays saved." % [baseline.month, count]
	elif phase == ControllerScript.Phase.SAVE_FAILED:
		return "The sealed month is not saved. Closing discards that result; month %d stays as last saved." % baseline.month
	elif phase == ControllerScript.Phase.RECONCILE_REQUIRED:
		return "Saving was not confirmed. On next start the latest valid saved month is loaded; an unconfirmed result may be lost."
	return ""


# --- Handlers (commands go through the controller) -----------------------------------

func _apply_edit(edits: Dictionary) -> void:
	_notice = "" if _controller.apply_edits(edits) else "Change not applied."
	_refresh()


func _on_resource_pressed(claim: String, resource: String) -> void:
	_apply_edit({claim + "_resource": resource})


func _on_priority_pressed(claim: String, priority: String) -> void:
	_apply_edit({claim + "_priority": priority})


func _on_reserve_pressed(claim: String, choice: String) -> void:
	_apply_edit({claim + "_reserve": choice == "on"})


func _on_amount_pressed(claim: String, delta: int) -> void:
	var current: int = _controller.get_plan_values().get(claim + "_amount", 0)
	_apply_edit({claim + "_amount": clampi(current + delta, 0, RulesScript.CLAIM_AMOUNT_MAX)})


func _on_restore_protection_pressed() -> void:
	if _controller.restore_default_protection():
		_notice = "Default household protection restored. Undo brings the override back."
	_refresh()


func _on_reset_claims_pressed() -> void:
	if _controller.reset_subpage(RulesScript.SUBPAGE_CLAIMS):
		_notice = "Claims reset to the committed settings. Undo restores them."
	_refresh()


func _on_undo_pressed() -> void:
	_notice = "Last change undone." if _controller.undo() else ""
	_refresh()


func _on_reset_all_pressed() -> void:
	if _controller.reset_all():
		_notice = "All plan changes reset (default protection too). Undo restores them."
	_refresh()


func _on_seal_pressed() -> void:
	if _seal_locked or _controller.is_busy() or not _controller.can_seal():
		return
	var token := _displayed_token
	var month: int = _controller.get_baseline().month
	var had_override := _controller.has_override()
	_seal_locked = true
	_seal_button.disabled = true
	if _controller.seal(token):
		_notice = "Month %d sealed and saved. Now planning month %d." % [month, month + 1]
		if had_override:
			_notice += " The override was reset to default protection."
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
	# Ignore stale input after a successful retry has hidden the button.
	if _controller.is_busy() or _controller.get_phase() != ControllerScript.Phase.SAVE_FAILED:
		return
	if _controller.retry_save():
		_notice = "Saved. Now planning month %d." % _controller.get_baseline().month
		_start_seal_debounce()
	else:
		_notice = "Saving failed again."
	_refresh()


func _on_discard_pressed() -> void:
	if _controller.is_busy() or _controller.get_phase() != ControllerScript.Phase.SAVE_FAILED:
		return
	_ask("Discard the unsaved sealed result? Month %d stays as last saved and your plan is kept." % _controller.get_baseline().month,
		"Discard result", _discard_failed_save)


func _discard_failed_save() -> void:
	if _controller.is_busy() or _controller.get_phase() != ControllerScript.Phase.SAVE_FAILED:
		return
	if _controller.discard_failed_save():
		_notice = "Unsaved result discarded. Your plan is unchanged."
	_refresh()


func _on_reconcile_pressed() -> void:
	if _controller.is_busy() or _controller.get_phase() != ControllerScript.Phase.RECONCILE_REQUIRED:
		return
	if _controller.reconcile():
		_notice = "Saved result confirmed. Now planning month %d." % _controller.get_baseline().month
		_start_seal_debounce()
	else:
		_notice = ""
	_refresh()


func _on_reopen_pressed() -> void:
	if _controller.is_busy() or _controller.get_phase() not in [ControllerScript.Phase.CLOSED, ControllerScript.Phase.FAILED_CLOSED]:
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
