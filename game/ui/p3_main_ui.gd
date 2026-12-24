extends Control
## TownGame P3 main scene: provisional landscape GAME UI over P3MonthController.
## Android text/UI only: no 3D, no final artwork, no new mechanics (no morale).
##
## Layout (logical 1280x590 base; project stretch = canvas_items / expand):
##   TopBar     fixed: Month, People, four COMMITTED (saved) stock counters
##   NavRail    fixed: Overview / People / Economy / (quiet) Debug, active tab marked
##   Content    status banner (only when something needs attention) + one page in a
##              TouchScrollContainer + the Seal bar (Overview only)
## Pages
##   Overview   settlement snapshot, PROJECTED end-of-month change (never mixed with the
##              committed header), next-month migration, warnings, last sealed month.
##              The ONLY place with Seal Month and the save retry/reconcile/discard actions.
##   People     population groups, projected housing workers / idle, one allocation
##              control per job (capacity bar + exact numeric field + -/+), undo/reset.
##   Economy    per-resource production / inflow / household top-up / use / net / closing,
##              basic needs met or unmet, extra demand from debug fixture requests.
##   Debug      replay diagnostic, technical save status, raw ledgers, fixture request
##              controls (hidden until enabled here), scroll diagnostics. Nothing from
##              this page appears elsewhere except the real gameplay effect of fixture
##              requests (extra demand in Economy, warnings in Overview).
##
## Allocation edits. A job slider drag previews only its own row (value, places,
## output) and commits ONE controller edit on release, so one gesture is one undo.
## Typed values above the hard limit (job places, or adults left after the other jobs)
## are rejected with a message, never clamped and never moved from another job.
## The plan lives in the controller, so proposed changes survive tab switches until
## Seal; Undo reverts the last committed gesture, Reset returns the jobs to the saved
## values.
##
## Touch scheme (see p3_tap_button.gd / p3_alloc_bar.gd): all interactive controls
## are MOUSE_FILTER_PASS controls that handle ScreenTouch/ScreenDrag themselves and
## never accept them, so a swipe that starts on a button or slider scrolls the page
## (accepted TouchScrollContainer, unchanged) and edits nothing. Passive panels PASS,
## labels IGNORE. The number field is a button; the LineEdit (and with it the soft
## keyboard) exists only after a deliberate tap on it.
##
## Rendering probe: tests/p3_render_probe.gd. Tests: tests/test_p3_ui_flow.gd,
## tests/test_p3_ui_touch.gd (see tests/p3_ui_test_base.gd for the input fidelity notes).
##
## Production uses user://towngame/p3_active_run. Tests call setup() with their own
## controller (throwaway directory) before the node enters the tree.

const ControllerScript := preload("res://app/p3_month_controller.gd")
const StateScript := preload("res://domain/p3_month_state.gd")
const RulesScript := preload("res://domain/p3_rules.gd")
const ReplayDiagnosticScript := preload("res://app/p3_replay_diagnostic.gd")
const ThemeScript := preload("res://ui/p3_theme.gd")
const IconScript := preload("res://ui/p3_icon.gd")
const TapButtonScript := preload("res://ui/p3_tap_button.gd")
const AllocBarScript := preload("res://ui/p3_alloc_bar.gd")
const SegmentBarScript := preload("res://ui/p3_segment_bar.gd")
const ScrollScript := preload("res://ui/p3_scroll_container.gd")

## Debug command line argument (after "--"): prints the P3 replay result and exits.
const COMMAND_ARG := "--towngame-replay-diagnostic"
const SCROLL_DEADZONE := 12.0
const SEAL_DEBOUNCE_SEC := 0.8
## Same bound as the controller's claim amounts (P2 rules).
const CLAIM_AMOUNT_MAX := 1000000
## Logical heights/widths below which the compact / single-column layouts apply.
const COMPACT_HEIGHT := 500.0
const NARROW_WIDTH := 900.0
const RESOURCE_ORDER: Array[String] = ["food", "wood", "stone", "coin"]
const JOB_ORDER: Array[String] = ["food", "wood", "stone"]
const GROUP_NAMES := {"adults": "Adults", "children": "Children", "elderly": "Elders"}
const PRIORITY_NAMES := {"high": "High", "normal": "Normal", "low": "Low"}
const TAB_NAMES: Array[String] = ["Overview", "People", "Economy", "Debug"]
const TAB_ICONS: Array[String] = ["home", "people", "coin", ""]

enum Tab { OVERVIEW, PEOPLE, ECONOMY, DEBUG }

var _controller: ControllerScript = null
var _quit_handler: Callable = Callable()
var _ui_scale: float = 0.0
var _safe_override: Variant = null
var _tab: int = Tab.OVERVIEW
var _compact: bool = false
var _narrow: bool = false
var _insets: Vector4 = Vector4.ZERO
var _displayed_token: int = -1
var _seal_locked: bool = false
var _notice: String = ""
var _job_notice: String = ""
var _confirm_action: Callable = Callable()
var _editing_job: String = ""
var _show_raw: bool = false
var _show_claims: bool = false
var _replay_text: String = "Replay diagnostic: not run"
var _replay_started: bool = false
var _replay_result: Dictionary = {}
var _debug_clock: float = 0.0

var _margin: MarginContainer
var _scroll: ScrollContainer
var _pages: Array[Control] = []
var _adaptive_grids: Array[GridContainer] = []
var _nav_buttons: Array = []
var _nav_rail: Control
var _header_month: Label
var _header_people: Label
var _header_stock: Dictionary = {}
var _header_captions: Array[Label] = []
var _header_saved: Label
var _banner: PanelContainer
var _banner_title: Label
var _banner_text: Label
var _recovery_box: HFlowContainer
var _retry_button
var _discard_button
var _reconcile_button
var _reopen_button
var _notice_panel: PanelContainer
var _notice_label: Label
var _seal_bar: Control
var _seal_hint: Label
var _seal_button
var _overlay: PanelContainer
var _dialog: PanelContainer
var _confirm_label: Label
var _confirm_ok
var _confirm_cancel

# Overview
var _warn_card: PanelContainer
var _warn_label: Label
var _snap_pop: Label
var _snap_homes: Label
var _housing_bar
var _housing_status: Label
var _housing_status_icon
var _snap_workers: Label
var _work_bar
var _work_legend: Label
var _need_ui: Dictionary = {}
var _proj_ui: Dictionary = {}
var _migration_label: Label
var _migration_icon
var _next_pop_label: Label
var _hardship_label: Label
var _last_card: PanelContainer
var _last_title: Label
var _last_ui: Dictionary = {}
var _last_migration: Label

# People
var _group_labels: Dictionary = {}
var _group_total: Label
var _people_work_bar
var _people_work_legend: Label
var _job_ui: Dictionary = {}
var _job_note: Label
var _changes_label: Label
var _undo_button
var _reset_button

# Economy
var _eco_ui: Dictionary = {}
var _eco_need_ui: Dictionary = {}
var _eco_homes: Label
var _extra_card: PanelContainer
var _extra_label: Label

# Debug
var _replay_label: Label
var _save_label: Label
var _raw_toggle
var _raw_label: Label
var _claims_toggle
var _claims_box: VBoxContainer
var _claim_ui: Dictionary = {}
var _scroll_info: Label


## Optional injection before the node enters the tree (tests). quit_handler
## replaces get_tree().quit(); ui_scale > 0 overrides the scale (logical pixels are
## then size / ui_scale); safe_insets is a Vector4(left, top, right, bottom) in
## logical pixels that replaces the display safe-area query.
func setup(controller: ControllerScript, quit_handler: Callable = Callable(), ui_scale: float = 0.0, safe_insets: Variant = null) -> void:
	_controller = controller
	_quit_handler = quit_handler
	if ui_scale > 0.0:
		_ui_scale = ui_scale
	_safe_override = safe_insets


func _ready() -> void:
	if _controller == null and OS.get_cmdline_user_args().has(COMMAND_ARG):
		# In-memory only: no controller, no storage access, no save side effect.
		var result := ReplayDiagnosticScript.run()
		print("towngame P3 replay diagnostic: ", JSON.stringify(diagnostic_summary(result)))
		get_tree().quit(0 if result["ok"] else 1)
		return
	if _ui_scale <= 0.0:
		_ui_scale = 1.0  # canvas_items stretch already works in logical pixels
	get_tree().set_auto_accept_quit(false)
	get_tree().set_quit_on_go_back(false)
	theme = ThemeScript.build(_ui_scale)
	_build()
	resized.connect(_apply_layout)
	if _controller == null:
		_controller = ControllerScript.new()
	if _controller.get_phase() == ControllerScript.Phase.CLOSED:
		_controller.open()
	_apply_layout()
	_refresh()
	set_process(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		request_close()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		go_back()
	elif what == NOTIFICATION_WM_SIZE_CHANGED or what == NOTIFICATION_APPLICATION_RESUMED:
		if _margin != null:
			_apply_layout.call_deferred()


# --- Public commands (also used by back/close requests and tests) ----------------

func show_tab(tab: int) -> void:
	if _overlay == null or _overlay.visible or tab < 0 or tab >= TAB_NAMES.size():
		return
	_end_edit(true)
	_tab = tab
	_notice = ""
	_job_notice = ""
	var touch_scroll := _scroll as ScrollScript
	touch_scroll.stop_inertia("navigation")  # no fling carries over to the next tab
	_refresh()
	touch_scroll.scroll_vertical = 0
	set_process(tab == Tab.DEBUG)
	if tab == Tab.DEBUG and not _replay_started and OS.is_debug_build():
		_replay_started = true
		_on_replay_pressed.call_deferred()


func show_overview() -> void:
	show_tab(Tab.OVERVIEW)


func current_tab() -> int:
	return _tab


## Android back: closes the dialog or the number editor, leaves a tab, or asks to close.
func go_back() -> void:
	if _overlay == null:
		return
	if _overlay.visible:
		_on_confirm_cancel()
	elif not _editing_job.is_empty():
		_end_edit(false)
	elif _tab != Tab.OVERVIEW:
		show_tab(Tab.OVERVIEW)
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


static func format_self_check(result: Dictionary) -> String:
	var digest: String = result["sha256"]
	var expected: String = result["expected"]
	if result["ok"]:
		return "P3 replay diagnostic: MATCH (%s)" % digest.left(8)
	return "P3 replay diagnostic: FAIL (%s, expected %s)" % [digest.left(8), expected.left(8)]


## JSON-safe digest result printed by the command line diagnostic.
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


func is_compact_layout() -> bool:
	return _compact


## Layout facts for the render probe and tests (logical pixels).
func layout_report() -> Dictionary:
	return {
		"size": size / _ui_scale, "scale": _ui_scale, "compact": _compact, "narrow": _narrow,
		"insets": _insets, "tab": TAB_NAMES[_tab],
	}


# --- Building ------------------------------------------------------------------------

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
	column.add_theme_constant_override("separation", int(_px(8)))
	_margin.add_child(column)
	column.add_child(_build_top_bar())

	var body := HBoxContainer.new()
	body.name = "Body"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", int(_px(10)))
	column.add_child(body)
	body.add_child(_build_nav())

	var content := VBoxContainer.new()
	content.name = "Content"
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", int(_px(8)))
	body.add_child(content)
	content.add_child(_build_banner())

	var touch_scroll := ScrollScript.new()
	touch_scroll.drag_deadzone = _px(SCROLL_DEADZONE)
	_scroll = touch_scroll
	_scroll.name = "Scroll"
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.scroll_deadzone = int(_px(SCROLL_DEADZONE))
	content.add_child(_scroll)
	var pages := VBoxContainer.new()
	pages.name = "Pages"
	pages.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(pages)
	for page in [_build_overview(), _build_people(), _build_economy(), _build_debug()]:
		pages.add_child(page)
		_pages.append(page)
	_make_passive(pages)
	_seal_bar = _build_seal_bar()
	content.add_child(_seal_bar)

	_overlay = _build_overlay()
	add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## Lets input on passive content reach the scroll container: containers and panels
## PASS, labels IGNORE; interactive P3 controls and the LineEdits keep their own
## filter.
func _make_passive(node: Node) -> void:
	if node.has_meta("p3_interactive") or node is LineEdit or node is BaseButton:
		return
	if node is Label:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	elif node is Control and (node as Control).mouse_filter == Control.MOUSE_FILTER_STOP:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_PASS
	for child in node.get_children():
		_make_passive(child)


func _label(text: String = "", variation: String = "", node_name: String = "", wrap: bool = false) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text = text
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not variation.is_empty():
		label.theme_type_variation = variation
	if not node_name.is_empty():
		label.name = node_name
	return label


func _icon(kind: String, color: Color, logical_size: float = 24.0, node_name: String = "") -> Control:
	var icon := IconScript.new(kind, color, _px(logical_size), maxf(1.6, _px(2.0)))
	if not node_name.is_empty():
		icon.name = node_name
	return icon


## Returns the P3 tap button (untyped on purpose: callers set its script properties).
func _button(text: String, node_name: String, handler: Callable, style: String = "normal", icon_kind: String = ""):
	var button := TapButtonScript.new(text, node_name)
	button.ui_scale = _ui_scale
	button.deadzone = _px(SCROLL_DEADZONE)
	button.style = style
	button.icon_kind = icon_kind
	button.font_size = ThemeScript.FS_BODY
	button.custom_minimum_size = Vector2(_px(ThemeScript.TOUCH_TARGET), _px(ThemeScript.TOUCH_TARGET))
	button.activated.connect(handler)
	return button


func _hbox(separation: float = 8.0, node_name: String = "") -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", int(_px(separation)))
	if not node_name.is_empty():
		box.name = node_name
	return box


func _vbox(separation: float = 6.0, node_name: String = "") -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", int(_px(separation)))
	if not node_name.is_empty():
		box.name = node_name
	return box


func _spacer() -> Control:
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return spacer


## Card = PanelContainer (CardPanel) with a VBoxContainer child (get_child(0)) and
## an optional title row.
func _card(title: String, node_name: String, icon_kind: String = "", icon_color: Color = ThemeScript.ACCENT) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.theme_type_variation = "CardPanel"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.name = node_name
	var box := _vbox(8)
	panel.add_child(box)
	if not title.is_empty():
		var head := _hbox(8)
		if not icon_kind.is_empty():
			head.add_child(_icon(icon_kind, icon_color, 24))
		head.add_child(_label(title, "SectionLabel"))
		box.add_child(head)
	return panel


func _body(card: Control) -> VBoxContainer:
	return card.get_child(0) as VBoxContainer


## Row: icon, caption, value; returns the value label.
func _kv_row(parent: Control, icon_kind: String, icon_color: Color, caption: String, value_name: String) -> Label:
	var row := _hbox(10)
	row.add_child(_icon(icon_kind, icon_color, 26))
	var cap := _label(caption, "MutedLabel")
	cap.custom_minimum_size.x = _px(86)
	row.add_child(cap)
	var value := _label("", "ValueLabel", value_name)
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(value)
	parent.add_child(row)
	return value


func _build_top_bar() -> Control:
	var panel := PanelContainer.new()
	panel.name = "TopBar"
	panel.theme_type_variation = "TopBarPanel"
	var row := _hbox(20)
	panel.add_child(row)

	var month := _vbox(0)
	var month_caption := _label("Month", "CaptionLabel")
	month.add_child(month_caption)
	_header_month = _label("1", "NumberLabel", "HeaderMonth")
	month.add_child(_header_month)
	row.add_child(month)

	var people := _hbox(8)
	people.add_child(_icon("people", ThemeScript.TEXT, 30))
	var people_text := _vbox(0)
	var people_caption := _label("People", "CaptionLabel")
	people_text.add_child(people_caption)
	_header_people = _label("0", "NumberLabel", "HeaderPeople")
	people_text.add_child(_header_people)
	people.add_child(people_text)
	row.add_child(people)
	_header_captions.append(month_caption)
	_header_captions.append(people_caption)

	row.add_child(_spacer())
	_header_saved = _label("Saved stock", "CaptionLabel", "HeaderSaved")
	_header_saved.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_header_saved)
	for r in RESOURCE_ORDER:
		var counter := _hbox(6)
		counter.add_child(_icon(r, ThemeScript.RESOURCE_COLORS[r], 30))
		var text := _vbox(0)
		var caption := _label(RulesScript.RESOURCE_LABELS[r], "CaptionLabel", "HeaderName_" + r)
		text.add_child(caption)
		_header_captions.append(caption)
		var number := _label("0", "NumberLabel", "HeaderRes_" + r)
		number.custom_minimum_size.x = _px(58)
		text.add_child(number)
		counter.add_child(text)
		_header_stock[r] = number
		row.add_child(counter)
	return panel


func _build_nav() -> Control:
	_nav_rail = _vbox(8, "NavRail")
	_nav_rail.custom_minimum_size.x = _px(150)
	for tab in TAB_NAMES.size():
		var quiet: bool = tab == Tab.DEBUG
		var button = _button(TAB_NAMES[tab], "Nav" + TAB_NAMES[tab], show_tab.bind(tab), "quiet" if quiet else "nav", TAB_ICONS[tab])
		button.left_aligned = true
		button.font_size = ThemeScript.FS_SMALL if quiet else ThemeScript.FS_BODY
		if quiet:
			_nav_rail.add_child(_spacer_v())
		_nav_rail.add_child(button)
		_nav_buttons.append(button)
	return _nav_rail


func _spacer_v() -> Control:
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return spacer


func _build_banner() -> Control:
	_banner = PanelContainer.new()
	_banner.name = "StatusBanner"
	_banner.theme_type_variation = "AlertPanel"
	_banner.visible = false
	var box := _vbox(6)
	_banner.add_child(box)
	var head := _hbox(8)
	head.add_child(_icon("warn", ThemeScript.LOSS, 26))
	_banner_title = _label("", "ValueLabel", "BannerTitle", true)
	head.add_child(_banner_title)
	box.add_child(head)
	_banner_text = _label("", "", "BannerText", true)
	box.add_child(_banner_text)
	_recovery_box = HFlowContainer.new()
	_recovery_box.name = "RecoveryActions"
	_recovery_box.add_theme_constant_override("h_separation", int(_px(10)))
	_recovery_box.add_theme_constant_override("v_separation", int(_px(8)))
	_retry_button = _button("Retry saving", "RetryButton", _on_retry_pressed, "primary", "next")
	_discard_button = _button("Discard unsaved result", "DiscardButton", _on_discard_pressed, "danger")
	_reconcile_button = _button("Check saved result", "ReconcileButton", _on_reconcile_pressed, "primary", "check")
	_reopen_button = _button("Check storage again", "ReopenButton", _on_reopen_pressed, "primary")
	for button in [_retry_button, _discard_button, _reconcile_button, _reopen_button]:
		_recovery_box.add_child(button)
	box.add_child(_recovery_box)
	return _banner


func _build_seal_bar() -> Control:
	var bar := PanelContainer.new()
	bar.name = "SealBar"
	bar.theme_type_variation = "NoticePanel"
	var row := _hbox(14)
	bar.add_child(row)
	row.add_child(_icon("check", ThemeScript.ACCENT, 26))
	_seal_hint = _label("", "ValueLabel", "SealHint", true)
	_seal_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_seal_hint)
	_seal_button = _button("Seal Month", "SealButton", _on_seal_pressed, "primary")
	_seal_button.custom_minimum_size = Vector2(_px(250), _px(ThemeScript.TOUCH_TARGET + 4))
	_seal_button.font_size = ThemeScript.FS_BODY + 2
	row.add_child(_seal_button)
	return bar


# -- Overview ---

func _build_overview() -> Control:
	var page := _vbox(10, "OverviewPage")
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	_notice_panel = PanelContainer.new()
	_notice_panel.name = "NoticePanel"
	_notice_panel.theme_type_variation = "NoticePanel"
	var notice_row := _hbox(10)
	notice_row.add_child(_icon("check", ThemeScript.GAIN, 24))
	_notice_label = _label("", "ValueLabel", "NoticeLabel", true)
	notice_row.add_child(_notice_label)
	_notice_panel.add_child(notice_row)
	page.add_child(_notice_panel)

	_warn_card = PanelContainer.new()
	_warn_card.name = "WarningsCard"
	_warn_card.theme_type_variation = "WarnPanel"
	var warn_box := _vbox(6)
	var warn_head := _hbox(8)
	warn_head.add_child(_icon("warn", ThemeScript.WARN, 26))
	warn_head.add_child(_label("Warnings", "SectionLabel"))
	warn_box.add_child(warn_head)
	_warn_label = _label("", "WarnLabel", "WarningsLabel", true)
	warn_box.add_child(_warn_label)
	_warn_card.add_child(warn_box)
	page.add_child(_warn_card)

	var columns := GridContainer.new()
	columns.name = "OverviewColumns"
	columns.columns = 2
	columns.set_meta("wide_columns", 2)
	columns.set_meta("stack_below", 1000.0)
	columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("h_separation", int(_px(10)))
	columns.add_theme_constant_override("v_separation", int(_px(10)))
	_adaptive_grids.append(columns)
	page.add_child(columns)

	# Left: settlement snapshot.
	var left := _vbox(10)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(left)
	var settlement := _card("Settlement", "SettlementCard", "home")
	var s := _body(settlement)
	_snap_pop = _kv_row(s, "people", ThemeScript.TEXT, "People", "SnapPeople")
	_snap_homes = _kv_row(s, "home", ThemeScript.TEXT, "Homes", "SnapHomes")
	_housing_bar = SegmentBarScript.new()
	_housing_bar.name = "HousingBar"
	_housing_bar.ui_scale = _ui_scale
	_housing_bar.custom_minimum_size = Vector2(_px(60), _px(14))
	s.add_child(_housing_bar)
	var status_row := _hbox(8)
	_housing_status_icon = _icon("check", ThemeScript.GAIN, 22, "HousingStatusIcon")
	status_row.add_child(_housing_status_icon)
	_housing_status = _label("", "MutedLabel", "HousingStatus", true)
	status_row.add_child(_housing_status)
	s.add_child(status_row)
	_snap_workers = _kv_row(s, "people", ThemeScript.ACCENT, "Workers", "SnapWorkers")
	_work_bar = SegmentBarScript.new()
	_work_bar.name = "WorkBar"
	_work_bar.ui_scale = _ui_scale
	_work_bar.custom_minimum_size = Vector2(_px(60), _px(14))
	s.add_child(_work_bar)
	_work_legend = _label("", "MutedLabel", "WorkLegend", true)
	s.add_child(_work_legend)
	for need in RulesScript.NEED_IDS:
		var row := _hbox(10, "NeedRow_" + need)
		var resource: String = RulesScript.NEED_RESOURCES[need]
		row.add_child(_icon(resource, ThemeScript.RESOURCE_COLORS[resource], 26))
		var name_label := _label(RulesScript.NEED_LABELS[need] + " needed", "MutedLabel")
		name_label.custom_minimum_size.x = _px(130)
		row.add_child(name_label)
		var value := _label("", "ValueLabel", "NeedValue_" + need)
		value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(value)
		var status := _icon("check", ThemeScript.GAIN, 24, "NeedIcon_" + need)
		row.add_child(status)
		s.add_child(row)
		_need_ui[need] = {"value": value, "icon": status}
	left.add_child(settlement)

	# Right: projected change, next month, last month.
	var right := _vbox(10)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(right)
	var projected := _card("Expected by end of month", "ProjectedCard", "next")
	var p := _body(projected)
	var badge := PanelContainer.new()
	badge.theme_type_variation = "BadgePanel"
	badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	badge.add_child(_label("PROJECTED, NOT SEALED", "BadgeLabel", "ProjectedBadge"))
	p.add_child(badge)
	for r in RESOURCE_ORDER:
		var row := _hbox(10, "ProjRow_" + r)
		row.add_child(_icon(r, ThemeScript.RESOURCE_COLORS[r], 28))
		var rname := _label(RulesScript.RESOURCE_LABELS[r], "", "ProjName_" + r)
		rname.custom_minimum_size.x = _px(70)
		row.add_child(rname)
		var now := _label("", "MutedLabel", "ProjNow_" + r)
		now.custom_minimum_size.x = _px(48)
		now.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(now)
		row.add_child(_icon("next", ThemeScript.MUTED, 20))
		var after := _label("", "ValueLabel", "ProjAfter_" + r)
		after.custom_minimum_size.x = _px(52)
		row.add_child(after)
		row.add_child(_spacer())
		var delta_icon := _icon("flat", ThemeScript.MUTED, 22, "DeltaIcon_" + r)
		row.add_child(delta_icon)
		var delta := _label("", "MutedLabel", "Delta_" + r)
		delta.custom_minimum_size.x = _px(52)
		delta.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(delta)
		p.add_child(row)
		_proj_ui[r] = {"now": now, "after": after, "delta": delta, "icon": delta_icon}
	right.add_child(projected)

	var next := _card("Next month", "NextMonthCard", "people")
	var n := _body(next)
	var mig_row := _hbox(10)
	_migration_icon = _icon("flat", ThemeScript.MUTED, 24, "MigrationIcon")
	mig_row.add_child(_migration_icon)
	_migration_label = _label("", "ValueLabel", "MigrationLabel", true)
	mig_row.add_child(_migration_label)
	n.add_child(mig_row)
	_next_pop_label = _label("", "MutedLabel", "NextPopulation", true)
	n.add_child(_next_pop_label)
	_hardship_label = _label("", "WarnLabel", "HardshipLabel", true)
	n.add_child(_hardship_label)
	right.add_child(next)

	_last_card = _card("Last month", "LastMonthCard", "check", ThemeScript.GAIN)
	var l := _body(_last_card)
	_last_title = _label("", "MutedLabel", "LastTitle", true)
	l.add_child(_last_title)
	var chips := _hbox(14)
	for r in RESOURCE_ORDER:
		var chip := _hbox(4)
		chip.add_child(_icon(r, ThemeScript.RESOURCE_COLORS[r], 22))
		var value := _label("", "MutedLabel", "Last_" + r)
		chip.add_child(value)
		var arrow := _icon("flat", ThemeScript.MUTED, 18, "LastIcon_" + r)
		chip.add_child(arrow)
		chips.add_child(chip)
		_last_ui[r] = {"value": value, "icon": arrow}
	l.add_child(chips)
	_last_migration = _label("", "MutedLabel", "LastMigration", true)
	l.add_child(_last_migration)
	right.add_child(_last_card)
	return page


# -- People ---

func _build_people() -> Control:
	var page := _vbox(10, "PeoplePage")
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var columns := GridContainer.new()
	columns.name = "PeopleColumns"
	columns.columns = 2
	columns.set_meta("wide_columns", 2)
	columns.set_meta("stack_below", 1180.0)
	columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("h_separation", int(_px(10)))
	columns.add_theme_constant_override("v_separation", int(_px(10)))
	_adaptive_grids.append(columns)
	page.add_child(columns)

	var left := _vbox(10)
	left.custom_minimum_size.x = _px(270)
	columns.add_child(left)
	var groups := _card("Population", "GroupsCard", "people")
	var g := _body(groups)
	for group in RulesScript.GROUP_IDS:
		var row := _hbox(10)
		var group_name := _label(GROUP_NAMES[group], "MutedLabel")
		group_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(group_name)
		var count := _label("0", "NumberLabel", "Group_" + group)
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(count)
		g.add_child(row)
		_group_labels[group] = count
	var total_row := _hbox(10)
	var total_name := _label("Total", "ValueLabel")
	total_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	total_row.add_child(total_name)
	_group_total = _label("0", "NumberLabel", "GroupTotal")
	total_row.add_child(_group_total)
	g.add_child(total_row)
	g.add_child(_label("Only adults can work.", "MutedLabel", "AdultsNote", true))
	left.add_child(groups)

	var workers := _card("Adults this month", "WorkersCard", "people", ThemeScript.ACCENT)
	var w := _body(workers)
	_people_work_bar = SegmentBarScript.new()
	_people_work_bar.name = "PeopleWorkBar"
	_people_work_bar.ui_scale = _ui_scale
	_people_work_bar.custom_minimum_size = Vector2(_px(60), _px(16))
	w.add_child(_people_work_bar)
	_people_work_legend = _label("", "", "PeopleWorkLegend", true)
	w.add_child(_people_work_legend)
	left.add_child(workers)

	var jobs := _card("Jobs", "JobsCard", "wood", ThemeScript.RESOURCE_COLORS["wood"])
	jobs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var j := _body(jobs)
	for job in JOB_ORDER:
		j.add_child(_build_job_row(job))
	_job_note = _label("", "WarnLabel", "JobNote", true)
	j.add_child(_job_note)
	var actions := _hbox(10)
	_undo_button = _button("Undo", "UndoButton", _on_undo_pressed)
	_reset_button = _button("Reset to saved", "ResetButton", _on_reset_pressed)
	actions.add_child(_undo_button)
	actions.add_child(_reset_button)
	_changes_label = _label("", "MutedLabel", "ChangesLabel", true)
	_changes_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	actions.add_child(_changes_label)
	j.add_child(actions)
	columns.add_child(jobs)
	return page


func _build_job_row(job: String) -> Control:
	var resource: String = RulesScript.JOB_RESOURCES[job]
	var color: Color = ThemeScript.RESOURCE_COLORS[resource]
	var panel := PanelContainer.new()
	panel.name = "Job_" + job
	panel.theme_type_variation = "RowPanel"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := _hbox(10)
	panel.add_child(row)

	var name_cell := _vbox(0)
	name_cell.custom_minimum_size.x = _px(150)
	var title := _hbox(8)
	title.add_child(_icon(resource, color, 26))
	title.add_child(_label(RulesScript.JOB_LABELS[job], "ValueLabel", "JobName_" + job))
	name_cell.add_child(title)
	var places := _label("", "MutedLabel", "Places_" + job)
	name_cell.add_child(places)
	var limit := _label("", "MutedLabel", "Limit_" + job)
	name_cell.add_child(limit)
	row.add_child(name_cell)

	var bar := AllocBarScript.new()
	bar.name = "Bar_" + job
	bar.ui_scale = _ui_scale
	bar.deadzone = _px(SCROLL_DEADZONE)
	bar.fill_color = color
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.custom_minimum_size = Vector2(_px(150), _px(ThemeScript.TOUCH_TARGET))
	bar.previewed.connect(_on_job_previewed.bind(job))
	bar.committed.connect(_on_job_committed.bind(job))
	row.add_child(bar)

	var minus = _button("-", "Minus_" + job, _on_job_step.bind(job, -1))
	minus.font_size = 30
	row.add_child(minus)
	var stack := Control.new()
	stack.name = "FieldStack_" + job
	stack.custom_minimum_size = Vector2(_px(92), _px(ThemeScript.TOUCH_TARGET))
	var field = _button("0", "Field_" + job, _on_field_pressed.bind(job), "field")
	field.font_size = ThemeScript.FS_BODY + 2
	stack.add_child(field)
	field.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var edit := LineEdit.new()
	edit.name = "Edit_" + job
	edit.visible = false
	edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	edit.max_length = 9
	edit.select_all_on_focus = true
	edit.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	edit.text_submitted.connect(_on_edit_submitted)
	edit.gui_input.connect(_on_edit_gui_input)
	stack.add_child(edit)
	edit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_child(stack)
	var plus = _button("+", "Plus_" + job, _on_job_step.bind(job, 1))
	plus.font_size = 30
	row.add_child(plus)

	var out_cell := _vbox(0)
	out_cell.custom_minimum_size.x = _px(104)
	var out_row := _hbox(4)
	var out_icon := _icon("flat", ThemeScript.MUTED, 20, "OutputIcon_" + job)
	out_row.add_child(out_icon)
	var output := _label("", "GainLabel", "Output_" + job)
	out_row.add_child(output)
	out_cell.add_child(out_row)
	out_cell.add_child(_label("per month", "CaptionLabel"))
	row.add_child(out_cell)

	_job_ui[job] = {
		"bar": bar, "field": field, "edit": edit, "minus": minus, "plus": plus, "places": places,
		"limit": limit, "output": output, "output_icon": out_icon,
	}
	return panel


# -- Economy ---

func _build_economy() -> Control:
	var page := _vbox(10, "EconomyPage")
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var table := _card("This month by resource", "EconomyCard", "coin", ThemeScript.RESOURCE_COLORS["coin"])
	var t := _body(table)
	var badge := PanelContainer.new()
	badge.theme_type_variation = "BadgePanel"
	badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	badge.add_child(_label("PROJECTED, NOT SEALED", "BadgeLabel", "EconomyBadge"))
	t.add_child(badge)
	var grid := GridContainer.new()
	grid.name = "EconomyGrid"
	grid.columns = 8
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", int(_px(8)))
	grid.add_theme_constant_override("v_separation", int(_px(6)))
	var heads := ["", "Now", "Produced", "Inflow", "Households", "Used", "Net", "Closing"]
	for i in heads.size():
		var head := _label(heads[i], "CaptionLabel")
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if i > 0 else HORIZONTAL_ALIGNMENT_LEFT
		head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.custom_minimum_size.x = _px(112 if i == 0 else 62)
		grid.add_child(head)
	for r in RESOURCE_ORDER:
		var ui := {}
		var first := _hbox(8)
		first.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		first.custom_minimum_size.x = _px(112)
		first.add_child(_icon(r, ThemeScript.RESOURCE_COLORS[r], 28))
		first.add_child(_label(RulesScript.RESOURCE_LABELS[r], "ValueLabel", "EcoName_" + r))
		grid.add_child(first)
		for col in ["now", "prod", "inflow", "house", "used"]:
			var cell := _label("", "MutedLabel", "Eco_%s_%s" % [r, col])
			cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			grid.add_child(cell)
			ui[col] = cell
		var net_cell := _hbox(4)
		net_cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		net_cell.alignment = BoxContainer.ALIGNMENT_END
		var net_icon := _icon("flat", ThemeScript.MUTED, 20, "EcoIcon_" + r)
		net_cell.add_child(net_icon)
		var net := _label("", "ValueLabel", "Eco_%s_net" % r)
		net_cell.add_child(net)
		grid.add_child(net_cell)
		ui["net"] = net
		ui["net_icon"] = net_icon
		var closing := _label("", "NumberLabel", "Eco_%s_close" % r)
		closing.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		closing.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(closing)
		ui["close"] = closing
		_eco_ui[r] = ui
	t.add_child(grid)
	page.add_child(table)

	var lower := GridContainer.new()
	lower.name = "EconomyLower"
	lower.columns = 2
	lower.set_meta("wide_columns", 2)
	lower.set_meta("stack_below", 900.0)
	lower.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lower.add_theme_constant_override("h_separation", int(_px(10)))
	lower.add_theme_constant_override("v_separation", int(_px(10)))
	_adaptive_grids.append(lower)
	page.add_child(lower)

	var needs := _card("Household needs", "EconomyNeedsCard", "home")
	var nb := _body(needs)
	for need in RulesScript.NEED_IDS:
		var row := _hbox(10, "EcoNeedRow_" + need)
		var resource: String = RulesScript.NEED_RESOURCES[need]
		row.add_child(_icon(resource, ThemeScript.RESOURCE_COLORS[resource], 26))
		var value := _label("", "ValueLabel", "EcoNeed_" + need, true)
		row.add_child(value)
		var status := _icon("check", ThemeScript.GAIN, 24, "EcoNeedIcon_" + need)
		row.add_child(status)
		nb.add_child(row)
		_eco_need_ui[need] = {"value": value, "icon": status}
	_eco_homes = _label("", "MutedLabel", "EcoHomes", true)
	nb.add_child(_eco_homes)
	lower.add_child(needs)

	_extra_card = _card("Extra demand (debug requests)", "ExtraDemandCard", "warn", ThemeScript.WARN)
	_extra_label = _label("", "", "ExtraDemandLabel", true)
	_body(_extra_card).add_child(_extra_label)
	lower.add_child(_extra_card)
	return page


# -- Debug ---

func _build_debug() -> Control:
	var page := _vbox(10, "DebugPage")
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var replay := _card("Replay diagnostic", "ReplayCard")
	var rb := _body(replay)
	var replay_row := _hbox(10)
	replay_row.add_child(_button("Run replay diagnostic", "ReplayRun", _on_replay_pressed, "normal"))
	_replay_label = _label(_replay_text, "DebugLabel", "ReplayStatus", true)
	_replay_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	replay_row.add_child(_replay_label)
	rb.add_child(replay_row)
	page.add_child(replay)

	var save := _card("Save status", "SaveCard")
	_save_label = _label("", "DebugLabel", "SaveStatus", true)
	_body(save).add_child(_save_label)
	page.add_child(save)

	var raw := _card("Raw ledgers", "RawCard")
	var raw_box := _body(raw)
	_raw_toggle = _button("Show raw ledgers", "RawToggle", _on_raw_toggle_pressed, "quiet")
	_raw_toggle.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	raw_box.add_child(_raw_toggle)
	_raw_label = _label("", "DebugLabel", "RawLabel", true)
	_raw_label.visible = false
	raw_box.add_child(_raw_label)
	page.add_child(raw)

	var claims := _card("Fixture requests", "ClaimsCard")
	var cb := _body(claims)
	_claims_toggle = _button("Enable fixture requests", "ClaimsToggle", _on_claims_toggle_pressed, "quiet")
	_claims_toggle.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	cb.add_child(_claims_toggle)
	_claims_box = _vbox(8, "ClaimsBox")
	_claims_box.visible = false
	cb.add_child(_claims_box)
	for claim in RulesScript.CLAIM_IDS:
		_claims_box.add_child(_build_claim(claim))
	var claim_actions := _hbox(10)
	claim_actions.add_child(_button("Reset fixture requests", "ClaimsReset", _on_claims_reset_pressed, "normal"))
	_claims_box.add_child(claim_actions)
	page.add_child(claims)

	var scroll_card := _card("Scroll and layout", "ScrollCard")
	var sb := _body(scroll_card)
	_scroll_info = _label("", "DebugLabel", "ScrollInfo", true)
	sb.add_child(_scroll_info)
	var scroll_actions := _hbox(10)
	scroll_actions.add_child(_button("Scroll to end", "ScrollEnd", _on_scroll_end_pressed, "quiet"))
	scroll_actions.add_child(_button("Scroll to top", "ScrollTop", _on_scroll_top_pressed, "quiet"))
	sb.add_child(scroll_actions)
	page.add_child(scroll_card)
	return page


func _build_claim(claim: String) -> Control:
	var card := PanelContainer.new()
	card.name = "Claim_" + claim
	card.theme_type_variation = "RowPanel"
	var box := _vbox(6)
	card.add_child(box)
	var ui := {}
	ui["info"] = _label("", "ValueLabel", "ClaimInfo_" + claim, true)
	box.add_child(ui["info"])

	var res_row := _hbox(6)
	res_row.add_child(_label("Resource", "MutedLabel"))
	var res_buttons := {}
	for r in RESOURCE_ORDER:
		var b = _button(RulesScript.RESOURCE_LABELS[r], "ClaimRes_%s_%s" % [claim, r], _on_claim_resource_pressed.bind(claim, r))
		res_row.add_child(b)
		res_buttons[r] = b
	box.add_child(res_row)
	ui["res"] = res_buttons

	var prio_row := _hbox(6)
	prio_row.add_child(_label("Priority", "MutedLabel"))
	var prio_buttons := {}
	for p in RulesScript.PRIORITIES:
		var b = _button(PRIORITY_NAMES[p], "ClaimPrio_%s_%s" % [claim, p], _on_claim_priority_pressed.bind(claim, p))
		prio_row.add_child(b)
		prio_buttons[p] = b
	box.add_child(prio_row)
	ui["prio"] = prio_buttons

	var amount_row := _hbox(6)
	amount_row.add_child(_label("Amount", "MutedLabel"))
	var steps := {}
	for step in [-10, -1]:
		steps[step] = _button("%d" % step, "ClaimMinus%d_%s" % [-step, claim], _on_claim_amount_pressed.bind(claim, step))
		amount_row.add_child(steps[step])
	var amount := _label("", "NumberLabel", "ClaimAmount_" + claim)
	amount.custom_minimum_size.x = _px(70)
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	amount_row.add_child(amount)
	for step in [1, 10]:
		steps[step] = _button("+%d" % step, "ClaimPlus%d_%s" % [step, claim], _on_claim_amount_pressed.bind(claim, step))
		amount_row.add_child(steps[step])
	box.add_child(amount_row)
	ui["amount"] = amount
	ui["steps"] = steps

	var override_row := _hbox(10)
	var override_button = _button("Household override: off", "ClaimOverride_" + claim, _on_claim_override_pressed.bind(claim), "normal")
	override_row.add_child(override_button)
	ui["override"] = override_button
	box.add_child(override_row)
	ui["note"] = _label("", "MutedLabel", "ClaimNote_" + claim, true)
	box.add_child(ui["note"])
	_claim_ui[claim] = ui
	return card


func _build_overlay() -> PanelContainer:
	var overlay := PanelContainer.new()
	overlay.name = "ConfirmOverlay"
	overlay.theme_type_variation = "OverlayPanel"
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.visible = false
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_PASS
	overlay.add_child(center)
	_dialog = PanelContainer.new()
	_dialog.name = "ConfirmDialog"
	_dialog.theme_type_variation = "DialogPanel"
	center.add_child(_dialog)
	var box := _vbox(14)
	_dialog.add_child(box)
	_confirm_label = _label("", "", "ConfirmLabel", true)
	box.add_child(_confirm_label)
	var buttons := _hbox(10)
	buttons.alignment = BoxContainer.ALIGNMENT_END
	_confirm_cancel = _button("Keep planning", "ConfirmCancel", _on_confirm_cancel)
	_confirm_ok = _button("Confirm", "ConfirmOk", _on_confirm_ok, "primary")
	buttons.add_child(_confirm_cancel)
	buttons.add_child(_confirm_ok)
	box.add_child(buttons)
	return overlay


# --- Layout ----------------------------------------------------------------------------

## Safe-area insets (left, top, right, bottom) in logical pixels.
func _safe_insets() -> Vector4:
	if _safe_override != null:
		return _safe_override
	if not is_inside_tree() or get_viewport() != get_tree().root:
		return Vector4.ZERO
	var window := get_window()
	var view := get_viewport().get_visible_rect().size
	var safe := DisplayServer.get_display_safe_area()
	if view.x <= 0.0 or view.y <= 0.0 or safe.size.x <= 0 or safe.size.y <= 0:
		return Vector4.ZERO
	var factor := Vector2(window.size) / view
	var win := Rect2i(window.position, window.size)
	var left := maxi(0, safe.position.x - win.position.x)
	var top := maxi(0, safe.position.y - win.position.y)
	var right := maxi(0, win.end.x - safe.end.x)
	var bottom := maxi(0, win.end.y - safe.end.y)
	var result := Vector4(left / factor.x, top / factor.y, right / factor.x, bottom / factor.y)
	return result


func _apply_layout() -> void:
	if _margin == null or _ui_scale <= 0.0:
		return
	var logical := size / _ui_scale
	_compact = logical.y < COMPACT_HEIGHT
	_narrow = logical.x < NARROW_WIDTH
	var raw := _safe_insets()
	var limit := Vector4(logical.x * 0.25, logical.y * 0.25, logical.x * 0.25, logical.y * 0.25)
	_insets = Vector4(clampf(raw.x, 0.0, limit.x), clampf(raw.y, 0.0, limit.y), clampf(raw.z, 0.0, limit.z), clampf(raw.w, 0.0, limit.w))
	var base := 5.0 if _compact else 10.0
	_margin.add_theme_constant_override("margin_left", int(_px(base + 4.0 + _insets.x)))
	_margin.add_theme_constant_override("margin_top", int(_px(base * 0.6 + _insets.y)))
	_margin.add_theme_constant_override("margin_right", int(_px(base + 4.0 + _insets.z)))
	_margin.add_theme_constant_override("margin_bottom", int(_px(base * 0.6 + _insets.w)))
	_nav_rail.custom_minimum_size.x = _px(132 if _compact else 150)
	for caption in _header_captions:
		caption.visible = not _compact
	_header_saved.visible = not _narrow
	for grid in _adaptive_grids:
		grid.columns = 1 if logical.x < float(grid.get_meta("stack_below", NARROW_WIDTH)) else int(grid.get_meta("wide_columns", 2))
	if _dialog != null:
		_dialog.custom_minimum_size.x = maxf(0.0, minf(size.x - 2.0 * _px(24) - _px(16), _px(620)))


# --- Rendering (reads only; updates existing nodes) ------------------------------------

func _set_text(label: Label, text: String) -> void:
	if label.text != text:
		label.text = text


func _set_variation(label: Label, variation: String) -> void:
	if label.theme_type_variation != variation:
		label.theme_type_variation = variation


func _signed(value: int) -> String:
	return "+%d" % value if value > 0 else "%d" % value


func _delta_variation(value: int) -> String:
	return "GainLabel" if value > 0 else ("LossLabel" if value < 0 else "MutedLabel")


func _delta_icon(value: int) -> String:
	return "up" if value > 0 else ("down" if value < 0 else "flat")


func _delta_color(value: int) -> Color:
	return ThemeScript.GAIN if value > 0 else (ThemeScript.LOSS if value < 0 else ThemeScript.MUTED)


func _can_edit() -> bool:
	return _controller != null and _controller.get_phase() == ControllerScript.Phase.READY and not _controller.is_busy()


func _refresh() -> void:
	if _controller == null or _header_month == null:
		return
	var phase: int = _controller.get_phase()
	var planning: bool = phase == ControllerScript.Phase.READY
	var busy: bool = _controller.is_busy()
	var baseline: StateScript = _controller.get_baseline()
	var ov: Dictionary = _controller.get_overview()
	_displayed_token = _controller.get_seal_token()

	_render_header(baseline)
	_render_banner(phase, busy, baseline)
	var is_overview: bool = _tab == Tab.OVERVIEW
	for i in _pages.size():
		_pages[i].visible = i == _tab
	for i in _nav_buttons.size():
		var button = _nav_buttons[i]
		var active: bool = i == _tab
		if i == Tab.DEBUG:
			button.style = "nav_active" if active else "quiet"
		else:
			button.style = "nav_active" if active else "nav"
	_seal_bar.visible = is_overview
	_notice_panel.visible = is_overview and not _notice.is_empty()
	_set_text(_notice_label, _notice)
	_render_seal(planning, busy, baseline)
	_render_overview(ov, baseline, planning)
	_render_people(ov, baseline, planning)
	_render_economy(ov, baseline)
	if _tab == Tab.DEBUG:
		_render_debug(baseline)


func _render_header(baseline: StateScript) -> void:
	if baseline == null:
		_set_text(_header_month, "-")
		_set_text(_header_people, "-")
		for r in RESOURCE_ORDER:
			_set_text(_header_stock[r], "-")
		return
	_set_text(_header_month, str(baseline.month))
	_set_text(_header_people, str(RulesScript.population_total(baseline.population)))
	for r in RESOURCE_ORDER:
		_set_text(_header_stock[r], str(baseline.stocks[r]))


func _render_banner(phase: int, busy: bool, baseline: StateScript) -> void:
	var month: int = baseline.month if baseline != null else 0
	var show := phase != ControllerScript.Phase.READY
	_banner.visible = show
	_retry_button.visible = phase == ControllerScript.Phase.SAVE_FAILED
	_discard_button.visible = phase == ControllerScript.Phase.SAVE_FAILED
	_reconcile_button.visible = phase == ControllerScript.Phase.RECONCILE_REQUIRED
	_reopen_button.visible = phase == ControllerScript.Phase.CLOSED or phase == ControllerScript.Phase.FAILED_CLOSED
	for button in [_retry_button, _discard_button, _reconcile_button, _reopen_button]:
		button.disabled = busy
	if not show:
		return
	match phase:
		ControllerScript.Phase.SAVE_FAILED:
			_set_text(_banner_title, "Month %d could not be saved" % month)
			_set_text(_banner_text, "Your sealed result is kept for now. Retry saving it, or discard it and keep planning. Seal is paused.")
		ControllerScript.Phase.RECONCILE_REQUIRED:
			_set_text(_banner_title, "Saving was not confirmed")
			_set_text(_banner_text, "Check what was saved before continuing. The month will not be resolved twice.")
		ControllerScript.Phase.FAILED_CLOSED:
			_set_text(_banner_title, "Saved game cannot be loaded safely")
			_set_text(_banner_text, "Nothing was reset or overwritten. Fix storage, then check again.")
		_:
			_set_text(_banner_title, "No month is open yet")
			_set_text(_banner_text, "Check storage again to continue.")


func _render_seal(planning: bool, busy: bool, baseline: StateScript) -> void:
	var month: int = baseline.month if baseline != null else 0
	_set_seal_text(_seal_button, "Seal Month %d" % month if month > 0 else "Seal Month")
	_seal_button.disabled = not planning or busy or _seal_locked or not _controller.can_seal()
	if not planning:
		_set_text(_seal_hint, "Sealing is paused until the problem above is resolved.")
		return
	if _seal_locked:
		_set_text(_seal_hint, "Saved. Sealing is available again in a moment.")
		return
	var count := _controller.pending_changes().size()
	var hint := "Plan for month %d: " % month
	hint += "no changes" if count == 0 else ("%d unsealed change%s" % [count, "" if count == 1 else "s"])
	if _controller.has_override():
		hint += ". Household override is ON"
	_set_text(_seal_hint, hint)


func _set_seal_text(button, text: String) -> void:
	if button.text != text:
		button.text = text


func _render_overview(ov: Dictionary, baseline: StateScript, planning: bool) -> void:
	var has_forecast := ov.has("stocks")
	if baseline != null:
		var total := RulesScript.population_total(baseline.population)
		_set_text(_snap_pop, "%d (%d adults)" % [total, baseline.population["adults"]])
		var room: int = baseline.housing_units * baseline.fixture_inputs["residents_per_unit"]
		_set_text(_snap_homes, "%d homes, room for %d" % [baseline.housing_units, room])
	else:
		_set_text(_snap_pop, "-")
		_set_text(_snap_homes, "-")

	var lines: Array[String] = []
	if has_forecast:
		var housing: Dictionary = ov["housing"]
		var workforce: Dictionary = ov["workforce"]
		var room_now: int = housing["supported_population"]
		var pressure: String = housing["pressure"]
		_housing_bar.set_segments([[mini(housing["occupancy"], room_now), ThemeScript.ACCENT],
			[maxi(0, housing["occupancy"] - room_now), ThemeScript.LOSS]], maxi(room_now, housing["occupancy"]))
		if pressure == "overcrowded":
			_housing_status_icon.set_icon("warn", ThemeScript.LOSS)
			_set_text(_housing_status, "Projected: %d more people than homes can hold" % housing["overcrowded_by"])
			_set_variation(_housing_status, "LossLabel")
		elif pressure == "full":
			_housing_status_icon.set_icon("warn", ThemeScript.WARN)
			_set_text(_housing_status, "Projected: homes full" + (", %d new home%s planned" % [housing["built"], "" if housing["built"] == 1 else "s"] if housing["built"] > 0 else ""))
			_set_variation(_housing_status, "WarnLabel")
		else:
			_housing_status_icon.set_icon("check", ThemeScript.GAIN)
			_set_text(_housing_status, "Projected: %d places spare" % housing["spare"] + (", %d new home%s planned" % [housing["built"], "" if housing["built"] == 1 else "s"] if housing["built"] > 0 else ""))
			_set_variation(_housing_status, "MutedLabel")
		_set_text(_snap_workers, "%d adults available" % workforce["available"])
		_work_bar.set_segments(_work_segments(workforce), workforce["available"])
		_set_text(_work_legend, _work_legend_text(workforce))
		for need in RulesScript.NEED_IDS:
			var n: Dictionary = ov["needs"][need]
			var ui: Dictionary = _need_ui[need]
			if n["unmet"] > 0:
				_set_text(ui["value"], "%d, short %d" % [n["required"], n["unmet"]])
				_set_variation(ui["value"], "LossLabel")
				ui["icon"].set_icon("cross", ThemeScript.LOSS)
			else:
				_set_text(ui["value"], "%d, met" % n["required"])
				_set_variation(ui["value"], "ValueLabel")
				ui["icon"].set_icon("check", ThemeScript.GAIN)
		for r in RESOURCE_ORDER:
			var s: Dictionary = ov["stocks"][r]
			var ui: Dictionary = _proj_ui[r]
			var change: int = s["expected_change"]
			_set_text(ui["now"], str(s["opening"]))
			_set_text(ui["after"], str(s["closing"]))
			_set_text(ui["delta"], _signed(change))
			_set_variation(ui["delta"], _delta_variation(change))
			ui["icon"].set_icon(_delta_icon(change), _delta_color(change))
		var migration: Dictionary = ov["migration"]
		var next_pop: Dictionary = migration["population_next"]
		if migration["immigrants"] > 0:
			_set_text(_migration_label, "%d newcomer%s expected" % [migration["immigrants"], "" if migration["immigrants"] == 1 else "s"])
			_set_variation(_migration_label, "GainLabel")
			_migration_icon.set_icon("up", ThemeScript.GAIN)
		elif migration["emigrants"] > 0:
			_set_text(_migration_label, "%d people will leave" % migration["emigrants"])
			_set_variation(_migration_label, "LossLabel")
			_migration_icon.set_icon("down", ThemeScript.LOSS)
		else:
			_set_text(_migration_label, "No one arrives or leaves")
			_set_variation(_migration_label, "ValueLabel")
			_migration_icon.set_icon("flat", ThemeScript.MUTED)
		_set_text(_next_pop_label, "Population %d, then %d (adults %d)" % [ov["population"]["total"], next_pop["total"], next_pop["adults"]])
		_hardship_label.visible = migration["hardship"]
		_set_text(_hardship_label, "Hard month %d of %d before people start leaving" % [migration["hardship_months"], migration["emigration_after_months"]])
		lines = _warning_lines(ov)
	else:
		_housing_bar.set_segments([])
		_work_bar.set_segments([])
		_set_text(_housing_status, "-")
		_set_text(_snap_workers, "-")
		_set_text(_work_legend, "")
		for need in RulesScript.NEED_IDS:
			_set_text(_need_ui[need]["value"], "-")
		for r in RESOURCE_ORDER:
			var ui: Dictionary = _proj_ui[r]
			for key in ["now", "after", "delta"]:
				_set_text(ui[key], "-")
		_set_text(_migration_label, "-")
		_set_text(_next_pop_label, "")
		_hardship_label.visible = false
		if planning:
			lines.append("This plan cannot be resolved. Use Undo or Reset on the People page.")
	_warn_card.visible = not lines.is_empty()
	_set_text(_warn_label, "\n".join(lines))

	var last: Dictionary = _controller.get_last_summary()
	_last_card.visible = not last.is_empty()
	if not last.is_empty():
		_set_text(_last_title, "Month %d was sealed and saved." % last["month"])
		for r in RESOURCE_ORDER:
			var change: int = last["stocks"][r]["expected_change"]
			var ui: Dictionary = _last_ui[r]
			_set_text(ui["value"], _signed(change))
			_set_variation(ui["value"], _delta_variation(change))
			ui["icon"].set_icon(_delta_icon(change), _delta_color(change))
		var m: Dictionary = last["migration"]
		var text := "No one arrived or left."
		if m["immigrants"] > 0:
			text = "%d newcomer%s arrived." % [m["immigrants"], "" if m["immigrants"] == 1 else "s"]
		elif m["emigrants"] > 0:
			text = "%d people left." % m["emigrants"]
		_set_text(_last_migration, text)


## Warnings: household override first (hardship risk), the rules' own warnings, then
## the effect of debug fixture requests.
func _warning_lines(ov: Dictionary) -> Array[String]:
	var lines: Array[String] = []
	if not (ov["overrides"] as Array).is_empty():
		lines.append("Household override is ON: requests are paid before household food and heating, so people may go short this month.")
	for line in ov["warnings"]:
		lines.append(line)
	for r in RESOURCE_ORDER:
		var claims: int = ov["stocks"][r]["claims"]
		if claims > 0:
			lines.append("Debug requests take %d %s this month." % [claims, RulesScript.RESOURCE_LABELS[r]])
	return lines


func _work_segments(workforce: Dictionary) -> Array:
	var segments: Array = []
	for job in JOB_ORDER:
		segments.append([workforce["assigned"][job], ThemeScript.RESOURCE_COLORS[RulesScript.JOB_RESOURCES[job]]])
	segments.append([workforce["housing_workers"], ThemeScript.TEXT])
	segments.append([workforce["idle"], ThemeScript.STONE])
	return segments


func _work_legend_text(workforce: Dictionary) -> String:
	var parts := PackedStringArray()
	for job in JOB_ORDER:
		parts.append("%s %d" % [RulesScript.JOB_LABELS[job], workforce["assigned"][job]])
	parts.append("Building %d" % workforce["housing_workers"])
	parts.append("Idle %d" % workforce["idle"])
	return ", ".join(parts)


# -- People ---

func _limits(job: String, values: Dictionary, baseline: StateScript) -> Dictionary:
	var capacity: int = baseline.fixture_inputs["job_capacity"][job]
	var adults: int = baseline.population[RulesScript.WORKING_GROUP]
	var others := 0
	for other in RulesScript.JOB_IDS:
		if other != job:
			others += int(values[RulesScript.ASSIGN_PREFIX + other])
	return {"capacity": capacity, "adults": adults, "others": others, "free": maxi(0, adults - others), "hard": clampi(adults - others, 0, capacity)}


func _render_people(ov: Dictionary, baseline: StateScript, planning: bool) -> void:
	if baseline == null:
		return
	var values: Dictionary = _controller.get_plan_values()
	var editable := _can_edit()
	for group in RulesScript.GROUP_IDS:
		_set_text(_group_labels[group], str(baseline.population[group]))
	_set_text(_group_total, str(RulesScript.population_total(baseline.population)))
	if ov.has("workforce"):
		var workforce: Dictionary = ov["workforce"]
		_people_work_bar.set_segments(_work_segments(workforce), workforce["available"])
		_set_text(_people_work_legend, "%d adults: %d working, %d building homes, %d idle" % [
			workforce["available"], workforce["assigned_total"], workforce["housing_workers"], workforce["idle"]])
	else:
		_people_work_bar.set_segments([])
		_set_text(_people_work_legend, "%d adults" % baseline.population["adults"])
	if values.is_empty():
		return
	for job in JOB_ORDER:
		_render_job(job, values, baseline, editable)
	_set_text(_job_note, _job_notice if not _job_notice.is_empty() else ("Editing is locked until the problem on Overview is resolved." if not planning else ""))
	_job_note.visible = not _job_note.text.is_empty()
	var changes := _job_changes_text(baseline)
	_set_text(_changes_label, changes if not changes.is_empty() else "Matches the saved jobs.")
	_undo_button.disabled = not editable or not _controller.can_undo()
	_reset_button.disabled = not editable or changes.is_empty()


func _render_job(job: String, values: Dictionary, baseline: StateScript, editable: bool) -> void:
	var ui: Dictionary = _job_ui[job]
	var lim := _limits(job, values, baseline)
	var assigned: int = values[RulesScript.ASSIGN_PREFIX + job]
	var bar = ui["bar"]
	if not bar.is_dragging():
		bar.set_state(assigned, lim["capacity"], lim["hard"])
		bar.disabled = not editable
		_show_job_values(job, assigned, baseline)
	_set_text(ui["places"], "of %d places" % lim["capacity"])
	_set_text(ui["limit"], "up to %d now" % lim["hard"])
	ui["minus"].disabled = not editable or assigned <= 0
	ui["plus"].disabled = not editable or assigned >= lim["hard"]
	ui["field"].disabled = not editable


## Number field and expected output of one row for a value (committed or previewed).
func _show_job_values(job: String, assigned: int, baseline: StateScript) -> void:
	var ui: Dictionary = _job_ui[job]
	var per_worker: int = baseline.fixture_inputs["job_output_per_worker"][job]
	var output := assigned * per_worker
	ui["field"].text = str(assigned)
	_set_text(ui["output"], _signed(output))
	_set_variation(ui["output"], _delta_variation(output))
	ui["output_icon"].set_icon(_delta_icon(output), _delta_color(output))


func _job_changes_text(baseline: StateScript) -> String:
	var parts := PackedStringArray()
	for change in _controller.pending_changes():
		var job := RulesScript.job_of(change["id"])
		if not job.is_empty():
			parts.append("%s %d to %d" % [RulesScript.JOB_LABELS[job], change["from"], change["to"]])
	return ", ".join(parts)


# -- Economy ---

func _render_economy(ov: Dictionary, baseline: StateScript) -> void:
	var has_forecast := ov.has("stocks")
	for r in RESOURCE_ORDER:
		var ui: Dictionary = _eco_ui[r]
		if not has_forecast:
			for key in ["now", "prod", "inflow", "house", "used", "net", "close"]:
				_set_text(ui[key], "-")
			continue
		var s: Dictionary = ov["stocks"][r]
		var used: int = s["claims"] + s["housing"]
		_set_eco(ui["now"], str(s["opening"]), "MutedLabel")
		_set_eco(ui["prod"], _signed(s["production"]), _delta_variation(s["production"]))
		_set_eco(ui["inflow"], _signed(s["background"]), _delta_variation(s["background"]))
		_set_eco(ui["house"], "-%d" % s["household_topup"] if s["household_topup"] > 0 else "0", "LossLabel" if s["household_topup"] > 0 else "MutedLabel")
		_set_eco(ui["used"], "-%d" % used if used > 0 else "0", "LossLabel" if used > 0 else "MutedLabel")
		_set_eco(ui["net"], _signed(s["expected_change"]), _delta_variation(s["expected_change"]))
		ui["net_icon"].set_icon(_delta_icon(s["expected_change"]), _delta_color(s["expected_change"]))
		_set_text(ui["close"], str(s["closing"]))
	var extra_lines: Array[String] = []
	if has_forecast:
		for need in RulesScript.NEED_IDS:
			var n: Dictionary = ov["needs"][need]
			var ui: Dictionary = _eco_need_ui[need]
			if n["unmet"] > 0:
				_set_text(ui["value"], "%s: %d of %d %s supplied, short %d" % [RulesScript.NEED_LABELS[need], n["supplied"], n["required"], RulesScript.RESOURCE_LABELS[n["resource"]], n["unmet"]])
				_set_variation(ui["value"], "LossLabel")
				ui["icon"].set_icon("cross", ThemeScript.LOSS)
			else:
				_set_text(ui["value"], "%s: %d needed, all supplied" % [RulesScript.NEED_LABELS[need], n["required"]])
				_set_variation(ui["value"], "ValueLabel")
				ui["icon"].set_icon("check", ThemeScript.GAIN)
		var housing: Dictionary = ov["housing"]
		if housing["built"] > 0:
			var mats := PackedStringArray()
			for r in RESOURCE_ORDER:
				if ov["stocks"][r]["housing"] > 0:
					mats.append("%d %s" % [ov["stocks"][r]["housing"], RulesScript.RESOURCE_LABELS[r]])
			mats.append("%d workers" % ov["workforce"]["housing_workers"])
			_set_text(_eco_homes, "New homes: %d (uses %s)" % [housing["built"], ", ".join(mats)])
		else:
			_set_text(_eco_homes, "New homes: none this month")
		for r in RESOURCE_ORDER:
			var claims: int = ov["stocks"][r]["claims"]
			if claims > 0:
				extra_lines.append("%s: %d taken by requests" % [RulesScript.RESOURCE_LABELS[r], claims])
		if not (ov["overrides"] as Array).is_empty():
			extra_lines.append("Household override is ON: households may go short.")
	else:
		for need in RulesScript.NEED_IDS:
			_set_text(_eco_need_ui[need]["value"], "-")
		_set_text(_eco_homes, "")
	_extra_card.visible = not extra_lines.is_empty()
	_set_text(_extra_label, "\n".join(extra_lines))


func _set_eco(label: Label, text: String, variation: String) -> void:
	_set_text(label, text)
	_set_variation(label, variation)


# -- Debug ---

func _render_debug(baseline: StateScript) -> void:
	_set_text(_replay_label, _replay_text)
	var phase_names := ["closed", "ready", "save failed", "reconcile required", "failed closed"]
	var lines: Array[String] = []
	lines.append("phase: %s, busy: %s, can seal: %s, token: %d" % [phase_names[_controller.get_phase()], _controller.is_busy(), _controller.can_seal(), _controller.get_seal_token()])
	if baseline != null:
		lines.append("run %s, month %d, generation %d, hardship streak %d" % [baseline.run_id, baseline.month, baseline.generation, baseline.hardship_streak])
	lines.append("directory: " + _controller.get_directory())
	for e in _controller.get_errors():
		lines.append("error: " + e)
	for d in _controller.get_diagnostics():
		lines.append("note: " + d)
	_set_text(_save_label, "\n".join(lines))

	_raw_toggle.selected = _show_raw
	_set_seal_text(_raw_toggle, "Hide raw ledgers" if _show_raw else "Show raw ledgers")
	_raw_label.visible = _show_raw
	if _show_raw:
		var raw := ""
		var forecast = _controller.get_forecast()
		if forecast != null and forecast.is_ok():
			raw += "forecast ledger:\n" + JSON.stringify(forecast.get_record()["ledger"], "  ", true)
		var outcome := _controller.get_last_outcome()
		if not outcome.is_empty():
			raw += "\n\nlast sealed ledger (month %d):\n" % outcome["from_month"] + JSON.stringify(outcome["record"]["ledger"], "  ", true)
		_set_text(_raw_label, raw)

	_claims_toggle.selected = _show_claims
	_set_seal_text(_claims_toggle, "Hide fixture requests" if _show_claims else "Enable fixture requests")
	_claims_box.visible = _show_claims
	if _show_claims:
		_render_claims(baseline)
	_update_scroll_info()


func _render_claims(baseline: StateScript) -> void:
	var values: Dictionary = _controller.get_plan_values()
	var editable := _can_edit()
	for claim in RulesScript.CLAIM_IDS:
		var ui: Dictionary = _claim_ui[claim]
		var committed: Dictionary = baseline.claims[claim] if baseline != null else {"amount": 0, "priority": "normal", "resource": "coin"}
		var resource: String = values.get(claim + "_resource", committed["resource"])
		var priority: String = values.get(claim + "_priority", committed["priority"])
		var amount: int = values.get(claim + "_amount", committed["amount"])
		var reserved: bool = values.get(claim + "_reserve", false)
		_set_text(ui["info"], "%s: %d %s, %s priority" % [RulesScript.CLAIM_LABELS[claim], amount, RulesScript.RESOURCE_LABELS[resource], PRIORITY_NAMES[priority].to_lower()])
		for r in ui["res"]:
			ui["res"][r].selected = r == resource
			ui["res"][r].disabled = not editable
		for p in ui["prio"]:
			ui["prio"][p].selected = p == priority
			ui["prio"][p].disabled = not editable
		_set_text(ui["amount"], str(amount))
		for step in ui["steps"]:
			var delta: int = step
			ui["steps"][step].disabled = not editable or (delta < 0 and amount <= 0) or (delta > 0 and amount >= CLAIM_AMOUNT_MAX)
		ui["override"].selected = reserved
		ui["override"].disabled = not editable
		_set_seal_text(ui["override"], "Household override: ON (tap to turn off)" if reserved else "Household override: off")
		_set_text(ui["note"], "Override is paid before household food and heating this month only; households may go short. Resets after Seal." if reserved else "Default: households are supplied before this request.")
		_set_variation(ui["note"], "WarnLabel" if reserved else "MutedLabel")


func _update_scroll_info() -> void:
	var touch_scroll := _scroll as ScrollScript
	var bar := touch_scroll.get_v_scroll_bar()
	var max_scroll := maxi(0, int(bar.max_value - bar.page))
	var text := "view %dx%d logical (scale %.2f), compact %s, narrow %s\n" % [int(size.x / _ui_scale), int(size.y / _ui_scale), _ui_scale, _compact, _narrow]
	text += "safe insets l%.0f t%.0f r%.0f b%.0f\n" % [_insets.x, _insets.y, _insets.z, _insets.w]
	text += "scroll %d of %d, dragging %s, inertia %s\n" % [touch_scroll.scroll_vertical, max_scroll, touch_scroll.is_touch_dragging(), touch_scroll.is_inertia_active()]
	text += touch_scroll.debug_line()
	_set_text(_scroll_info, text)


func _process(delta: float) -> void:
	_debug_clock += delta
	if _debug_clock >= 0.25 and _tab == Tab.DEBUG and _scroll_info != null:
		_debug_clock = 0.0
		_update_scroll_info()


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


# --- Handlers (commands go through the controller) ----------------------------------------

func _on_job_previewed(value: int, job: String) -> void:
	var baseline: StateScript = _controller.get_baseline()
	if baseline != null:
		_show_job_values(job, value, baseline)


func _on_job_committed(value: int, job: String) -> void:
	_commit_job(job, value)


func _on_job_step(job: String, delta: int) -> void:
	if not _can_edit():
		return
	_end_edit(true)
	var current: int = _controller.get_plan_values().get(RulesScript.ASSIGN_PREFIX + job, 0)
	_commit_job(job, current + delta)


func _commit_job(job: String, workers: int) -> void:
	if not _can_edit():
		_refresh()
		return
	var baseline: StateScript = _controller.get_baseline()
	var values: Dictionary = _controller.get_plan_values()
	var current: int = values[RulesScript.ASSIGN_PREFIX + job]
	_job_notice = ""
	if workers != current:
		var lim := _limits(job, values, baseline)
		if workers < 0:
			_job_notice = "Workers cannot go below 0."
		elif workers > lim["capacity"]:
			_job_notice = "%s has only %d places." % [RulesScript.JOB_LABELS[job], lim["capacity"]]
		elif workers > lim["free"]:
			_job_notice = "Only %d adults are free for %s: %d of %d are on other jobs. Lower another job first." % [lim["free"], RulesScript.JOB_LABELS[job], lim["others"], lim["adults"]]
		elif not _controller.set_assignment(job, workers):
			_job_notice = "That change was not accepted."
	_refresh()


func _on_undo_pressed() -> void:
	_end_edit(false)
	_controller.undo()
	_job_notice = ""
	_refresh()


func _on_reset_pressed() -> void:
	_end_edit(false)
	_job_notice = ""
	_controller.reset_subpage(RulesScript.SUBPAGE_WORKFORCE)
	_refresh()


# Number field: a deliberate tap swaps the field button for a LineEdit.

func _on_field_pressed(job: String) -> void:
	if not _can_edit():
		return
	_end_edit(true)
	var ui: Dictionary = _job_ui[job]
	var edit: LineEdit = ui["edit"]
	_editing_job = job
	edit.text = str(_controller.get_plan_values()[RulesScript.ASSIGN_PREFIX + job])
	edit.visible = true
	ui["field"].visible = false
	edit.grab_focus()
	edit.select_all()


func _end_edit(commit: bool) -> void:
	if _editing_job.is_empty():
		return
	var job := _editing_job
	_editing_job = ""
	var ui: Dictionary = _job_ui[job]
	var edit: LineEdit = ui["edit"]
	var typed := edit.text
	edit.release_focus()
	edit.visible = false
	ui["field"].visible = true
	if commit:
		_apply_typed(job, typed)
	else:
		_refresh()


func _apply_typed(job: String, typed: String) -> void:
	var text := typed.strip_edges()
	if text.is_empty() or not text.is_valid_int() or text.begins_with("-") or text.begins_with("+") or text.length() > 9:
		_job_notice = "Enter a whole number, 0 or more."
		_refresh()
		return
	_commit_job(job, text.to_int())


func _on_edit_submitted(_text: String) -> void:
	_end_edit(true)


func _on_edit_gui_input(event: InputEvent) -> void:
	if event is InputEventKey and (event as InputEventKey).pressed and (event as InputEventKey).keycode == KEY_ESCAPE:
		accept_event()
		_end_edit(false)


## A press outside the open number editor commits it (closes the soft keyboard).
func _input(event: InputEvent) -> void:
	if _editing_job.is_empty():
		return
	var point := Vector2.ZERO
	if event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		point = (event as InputEventScreenTouch).position
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed and event.device != InputEvent.DEVICE_ID_EMULATION \
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		point = (event as InputEventMouseButton).position
	else:
		return
	var edit: LineEdit = _job_ui[_editing_job]["edit"]
	if not edit.get_global_rect().has_point(point):
		_end_edit(true)


func _on_seal_pressed() -> void:
	if _seal_locked or _controller.is_busy() or not _controller.can_seal() or _tab != Tab.OVERVIEW:
		return
	var token := _displayed_token
	var month: int = _controller.get_baseline().month
	var had_override := _controller.has_override()
	_seal_locked = true
	_seal_button.disabled = true
	if _controller.seal(token):
		_notice = "Month %d sealed and saved. Now planning month %d." % [month, month + 1]
		if had_override:
			_notice += " The household override was reset."
		_start_seal_debounce()
		(_scroll as ScrollScript).stop_inertia("seal")
		_scroll.scroll_vertical = 0
	else:
		_seal_locked = false
		_notice = "Month %d was not advanced." % month
	_refresh()


func _start_seal_debounce() -> void:
	_seal_locked = true
	if is_inside_tree():
		get_tree().create_timer(SEAL_DEBOUNCE_SEC).timeout.connect(end_seal_debounce)


func _on_retry_pressed() -> void:
	if _controller.is_busy() or _controller.get_phase() != ControllerScript.Phase.SAVE_FAILED:
		return
	if _controller.retry_save():
		_notice = "Saved. Now planning month %d." % _controller.get_baseline().month
		_start_seal_debounce()
	else:
		_notice = ""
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
	_notice = ""
	_refresh()


# Debug handlers.

func _on_replay_pressed() -> void:
	_replay_started = true
	_replay_text = "Replay diagnostic: running"
	_refresh()
	await get_tree().process_frame
	_replay_result = ReplayDiagnosticScript.run()
	_replay_text = format_self_check(_replay_result)
	_refresh()


func get_replay_result() -> Dictionary:
	return _replay_result


func _on_raw_toggle_pressed() -> void:
	_show_raw = not _show_raw
	_refresh()


func _on_claims_toggle_pressed() -> void:
	_show_claims = not _show_claims
	_refresh()


func _on_claim_resource_pressed(claim: String, resource: String) -> void:
	_controller.apply_edits({claim + "_resource": resource})
	_refresh()


func _on_claim_priority_pressed(claim: String, priority: String) -> void:
	_controller.apply_edits({claim + "_priority": priority})
	_refresh()


func _on_claim_amount_pressed(claim: String, delta: int) -> void:
	var current: int = _controller.get_plan_values().get(claim + "_amount", 0)
	_controller.apply_edits({claim + "_amount": clampi(current + delta, 0, CLAIM_AMOUNT_MAX)})
	_refresh()


## Turning the override ON needs an explicit confirmation; turning it off does not.
func _on_claim_override_pressed(claim: String) -> void:
	if not _can_edit():
		return
	var reserved: bool = _controller.get_plan_values().get(claim + "_reserve", false)
	if reserved:
		_controller.set_override(claim, false)
		_refresh()
	else:
		_ask("Turn the household override ON for %s? It is paid before household food and heating this month, so people may go short and a hard month can follow. It resets after Seal." % RulesScript.CLAIM_LABELS[claim],
			"Turn override on", _enable_override.bind(claim))


func _enable_override(claim: String) -> void:
	if _can_edit():
		_controller.set_override(claim, true)
	_refresh()


func _on_claims_reset_pressed() -> void:
	_controller.reset_subpage(RulesScript.SUBPAGE_CLAIMS)
	_controller.restore_default_protection()
	_refresh()


func _on_scroll_end_pressed() -> void:
	var touch_scroll := _scroll as ScrollScript
	touch_scroll.stop_inertia("debug")
	touch_scroll.scroll_vertical = 100000000


func _on_scroll_top_pressed() -> void:
	var touch_scroll := _scroll as ScrollScript
	touch_scroll.stop_inertia("debug")
	touch_scroll.scroll_vertical = 0


func _ask(message: String, ok_text: String, action: Callable) -> void:
	_end_edit(true)
	_confirm_label.text = message
	_confirm_ok.text = ok_text
	_confirm_action = action
	_overlay.visible = true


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
