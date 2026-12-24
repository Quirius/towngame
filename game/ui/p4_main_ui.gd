extends Control
## TownGame P4 main scene (the default scene): provisional landscape GAME UI over
## P4MonthController. Same look, controls and touch scheme as the accepted P3 scene
## (ui/p3_main_ui.gd, kept unchanged and loadable); no 3D, no final artwork, no new
## mechanics. All numbers are the provisional fixture, not balance.
##
## Layout (logical 1280x590 base; project stretch = canvas_items / expand):
##   TopBar     fixed: Month, People, the month's action point chip (plan state: free /
##              reserved) and the four COMMITTED (saved) stock counters
##   NavRail    fixed: Overview / People / Projects / Economy / (quiet) Debug
##   Content    status banner (only when something needs attention) + one page in a
##              touch scroll container + the Seal bar (Overview only)
## Pages
##   Overview   settlement snapshot, PROJECTED end-of-month change (exact forecast,
##              never mixed with the committed header), project summary (action point,
##              projects under way, project costs, planned events), next month
##              (migration, freed workers, new job places), warnings, last sealed month.
##              The ONLY place with Seal Month and the save retry/reconcile/discard actions.
##   People     population, shared adult workforce (jobs + projects + free), housing,
##              one allocation control per job (capacity bar + exact field + -/+).
##   Projects   action point and buildings, the planned new project (separate from the
##              committed ones), the Farm/Quarry catalogue, and one card per committed
##              project: progress now and after Seal, workers (same allocation control),
##              priority, the per-month "ahead of households" override, pause, planned
##              cancellation with Keep project, and this month's materials.
##   Economy    per-resource flows (production, background inflow, households, homes,
##              projects), project costs up front and for work, needs, overrides.
##   Debug      P4 replay diagnostic, technical save status, raw month trace, scroll
##              diagnostics. Nothing from this page appears elsewhere.
##
## Plan rules shown, not invented: the controller holds the plan, so edits survive tab
## switches, scrolling and gestures until Seal; every edit goes through one controller
## command and is rejected (with a plain message), never clamped or moved from another
## job or project. Workers of jobs, committed projects and the planned project share one
## adult pool; each allocation control's hard limit is its own value plus the adults
## assigned to nothing. Planning a project reserves the action point; nothing is paid,
## no project exists and the point is not used until a Seal funds it.
##
## Touch scheme as P3 (p3_tap_button.gd / p3_alloc_bar.gd): interactive controls PASS and
## never accept touch, so a swipe that starts on a button or slider scrolls the page;
## a finger that only stops a fling edits nothing; LineEdits exist only after a
## deliberate tap on a number field.
##
## Rendering probe: tests/p4_render_probe.gd. Tests: tests/test_p4_ui_flow.gd,
## tests/test_p4_ui_touch.gd (tests/p4_ui_test_base.gd has the input fidelity notes).
##
## Production uses user://towngame/p4_active_run (the controller refuses the P1-P3
## save directories before any storage access). Tests call setup() with their own
## controller (throwaway directory) before the node enters the tree.

const ControllerScript := preload("res://app/p4_month_controller.gd")
const StateScript := preload("res://domain/p4_month_state.gd")
const RulesScript := preload("res://domain/p4_rules.gd")
const P3RulesScript := preload("res://domain/p3_rules.gd")
const ReplayDiagnosticScript := preload("res://app/p4_replay_diagnostic.gd")
const ThemeScript := preload("res://ui/p3_theme.gd")
const IconScript := preload("res://ui/p3_icon.gd")
const TapButtonScript := preload("res://ui/p3_tap_button.gd")
const AllocBarScript := preload("res://ui/p3_alloc_bar.gd")
const SegmentBarScript := preload("res://ui/p3_segment_bar.gd")
const ScrollScript := preload("res://ui/p3_scroll_container.gd")

## Debug command line argument (after "--"): prints the P4 replay result and exits.
const COMMAND_ARG := "--towngame-replay-diagnostic"
const SCROLL_DEADZONE := 12.0
const SEAL_DEBOUNCE_SEC := 0.8
## Logical heights/widths below which the compact / tiny / single-column layouts apply.
const COMPACT_HEIGHT := 500.0
const TINY_HEIGHT := 400.0
const NARROW_WIDTH := 900.0
const RESOURCE_ORDER: Array[String] = ["food", "wood", "stone", "coin"]
const JOB_ORDER: Array[String] = ["food", "wood", "stone"]
const GROUP_NAMES := {"adults": "Adults", "children": "Children", "elderly": "Elders"}
const KIND_PLURALS := {"farm": "Farms", "quarry": "Quarries"}
const TAB_NAMES: Array[String] = ["Overview", "People", "Projects", "Economy", "Debug"]
const TAB_ICONS: Array[String] = ["home", "people", "build", "coin", ""]
## Allocation key of the planned (not yet sealed) project; jobs use their job id and
## committed projects their project id.
const NEW_KEY := "new"
## Project workers in bars and sliders (distinct from every resource colour).
const PROJECT_COLOR := Color("79a6b8")
const OVERRIDE_NOTE := "This month only: paid before household food and heating, so people may go short. Resets after Seal."

enum Tab { OVERVIEW, PEOPLE, PROJECTS, ECONOMY, DEBUG }

var _controller: ControllerScript = null
var _quit_handler: Callable = Callable()
var _ui_scale: float = 0.0
var _safe_override: Variant = null
var _tab: int = Tab.OVERVIEW
var _compact: bool = false
var _tiny: bool = false
var _narrow: bool = false
var _insets: Vector4 = Vector4.ZERO
var _displayed_token: int = -1
var _seal_locked: bool = false
var _notice: String = ""
## Allocation key -> plain message shown on that row's card (constraints, outcomes).
var _alloc_notice: Dictionary = {}
var _confirm_action: Callable = Callable()
var _editing_key: String = ""
var _show_raw: bool = false
var _replay_text: String = "Replay diagnostic: not run"
var _replay_started: bool = false
var _replay_result: Dictionary = {}
var _debug_clock: float = 0.0
var _card_ids: Array[String] = []

var _margin: MarginContainer
var _scroll: ScrollContainer
var _pages: Array[Control] = []
var _adaptive_grids: Array[GridContainer] = []
var _nav_buttons: Array = []
var _nav_rail: VBoxContainer
var _header_row: HBoxContainer
var _header_month: Label
var _header_people: Label
var _header_ap: Label
var _header_ap_icon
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

# Allocation rows (jobs, committed projects, the planned project): key -> controls.
var _alloc_ui: Dictionary = {}

# Overview
var _warn_card: PanelContainer
var _warn_list: VBoxContainer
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
var _ov_ap: Label
var _ov_ap_icon
var _ov_projects: Label
var _ov_cost: Dictionary = {}
var _events_list: VBoxContainer
var _migration_label: Label
var _migration_icon
var _next_pop_label: Label
var _hardship_label: Label
var _next_workers_label: Label
var _next_capacity_label: Label
var _last_card: PanelContainer
var _last_title: Label
var _last_ui: Dictionary = {}
var _last_migration: Label
var _last_projects: Label

# People
var _group_labels: Dictionary = {}
var _group_total: Label
var _people_work_bar
var _people_work_legend: Label
var _pool_ui: Dictionary = {}
var _people_homes: Label
var _people_housing: Label
var _people_next: Label
var _job_note: Label
var _changes_label: Label
var _undo_button
var _reset_button
var _people_projects_list: VBoxContainer
var _people_projects_empty: Label

# Projects
var _ap_status: Label
var _ap_icon
var _ap_note: Label
var _building_labels: Dictionary = {}
var _capacity_note: Label
var _projects_undo
var _projects_changes: Label
var _override_card: PanelContainer
var _override_label: Label
var _new_card: PanelContainer
var _option_ui: Dictionary = {}
var _ongoing_title: Label
var _empty_projects: Label
var _project_list: VBoxContainer
var _project_ui: Dictionary = {}

# Economy
var _eco_grid: GridContainer
var _eco_first: Array[Control] = []
var _eco_ui: Dictionary = {}
var _eco_need_ui: Dictionary = {}
var _eco_homes: Label
var _cost_upfront: Dictionary = {}
var _cost_work: Dictionary = {}
var _cost_list: VBoxContainer
var _eco_override_card: PanelContainer
var _eco_override_list: VBoxContainer

# Debug
var _replay_label: Label
var _save_label: Label
var _raw_toggle
var _raw_label: Label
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
		print("towngame P4 replay diagnostic: ", JSON.stringify(diagnostic_summary(result)))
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
	_alloc_notice.clear()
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
	elif not _editing_key.is_empty():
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
		return "P4 replay diagnostic: MATCH (%s)" % digest.left(8)
	if not result.get("complete", true):
		return "P4 replay diagnostic: FAIL (stopped after %d months)" % int(result["months"])
	if expected.is_empty():
		return "P4 replay diagnostic: PENDING (%s, no pinned digest)" % digest.left(8)
	return "P4 replay diagnostic: FAIL (%s, expected %s)" % [digest.left(8), expected.left(8)]


## JSON-safe digest result printed by the command line diagnostic.
static func diagnostic_summary(result: Dictionary) -> Dictionary:
	return {
		"run_kind": RulesScript.RUN_KIND, "ok": result["ok"], "complete": result.get("complete", false),
		"pinned": result.get("pinned", false), "months": result["months"], "sha256": result["sha256"],
		"expected": result["expected"], "coverage": result.get("coverage", {}), "errors": result["errors"],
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


func is_tiny_layout() -> bool:
	return _tiny


## Layout facts for the render probe and tests (logical pixels).
func layout_report() -> Dictionary:
	return {
		"size": size / _ui_scale, "scale": _ui_scale, "compact": _compact, "tiny": _tiny, "narrow": _narrow,
		"insets": _insets, "tab": TAB_NAMES[_tab],
	}


## Texts of the visible rows of a line list (WarningsList, EventsList, ...).
func visible_lines(list_name: String) -> PackedStringArray:
	var out := PackedStringArray()
	var list := find_child(list_name, true, false)
	if list == null:
		return out
	for row in list.get_children():
		if (row as Control).visible and row.get_child_count() > 1:
			out.append((row.get_child(1) as Label).text)
	return out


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
	for page in [_build_overview(), _build_people(), _build_projects(), _build_economy(), _build_debug()]:
		pages.add_child(page)
		_pages.append(page)
	_make_passive(pages)
	_seal_bar = _build_seal_bar()
	content.add_child(_seal_bar)

	_overlay = _build_overlay()
	add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## Lets input on passive content reach the scroll container: containers and panels
## PASS, labels IGNORE; interactive controls and the LineEdits keep their own filter.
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


func _flow(node_name: String = "") -> HFlowContainer:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", int(_px(10)))
	flow.add_theme_constant_override("v_separation", int(_px(8)))
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not node_name.is_empty():
		flow.name = node_name
	return flow


func _spacer() -> Control:
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return spacer


func _spacer_v() -> Control:
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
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
		head.add_child(_label(title, "SectionLabel", node_name + "Title"))
		box.add_child(head)
	return panel


func _body(card: Control) -> VBoxContainer:
	return card.get_child(0) as VBoxContainer


func _badge(text: String, node_name: String) -> PanelContainer:
	var badge := PanelContainer.new()
	badge.theme_type_variation = "BadgePanel"
	badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.add_child(_label(text, "BadgeLabel", node_name))
	return badge


func _grid(node_name: String, stack_below: float) -> GridContainer:
	var grid := GridContainer.new()
	grid.name = node_name
	grid.columns = 2
	grid.set_meta("wide_columns", 2)
	grid.set_meta("stack_below", stack_below)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", int(_px(10)))
	grid.add_theme_constant_override("v_separation", int(_px(10)))
	_adaptive_grids.append(grid)
	return grid


## Row: icon, caption, value; returns the value label.
func _kv_row(parent: Control, icon_kind: String, icon_color: Color, caption: String, value_name: String) -> Label:
	var row := _hbox(10)
	row.add_child(_icon(icon_kind, icon_color, 26))
	var cap := _label(caption, "MutedLabel")
	cap.custom_minimum_size.x = _px(86)
	row.add_child(cap)
	var value := _label("", "ValueLabel", value_name, true)
	row.add_child(value)
	parent.add_child(row)
	return value


## Resource chips (icon + number per resource; zero amounts hidden, "none" when all
## are zero). Returns {box, chip {r}, value {r}, none}.
func _make_chips(node_prefix: String, icon_size: float = 22.0) -> Dictionary:
	var box := _hbox(12, node_prefix)
	var ui := {"box": box, "chip": {}, "value": {}}
	for r in RESOURCE_ORDER:
		var chip := _hbox(4, node_prefix + "_chip_" + r)
		chip.add_child(_icon(r, ThemeScript.RESOURCE_COLORS[r], icon_size))
		var value := _label("0", "ValueLabel", node_prefix + "_" + r)
		chip.add_child(value)
		box.add_child(chip)
		ui["chip"][r] = chip
		ui["value"][r] = value
	var none := _label("none", "MutedLabel", node_prefix + "_none")
	box.add_child(none)
	ui["none"] = none
	return ui


## Reusable line list (icon + wrapped label per row); see _set_rows().
func _line_list(node_name: String) -> VBoxContainer:
	return _vbox(4, node_name)


func _build_top_bar() -> Control:
	var panel := PanelContainer.new()
	panel.name = "TopBar"
	panel.theme_type_variation = "TopBarPanel"
	var row := _hbox(14, "HeaderRow")
	_header_row = row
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

	# Compact action point chip. It shows this month's plan (free / reserved), not
	# saved state: every month starts with one free action point.
	var chip := PanelContainer.new()
	chip.name = "APChip"
	chip.theme_type_variation = "BadgePanel"
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var chip_row := _hbox(6)
	_header_ap_icon = _icon("ap", ThemeScript.ACCENT, 22, "HeaderAPIcon")
	chip_row.add_child(_header_ap_icon)
	var chip_text := _vbox(0)
	chip_text.add_child(_label("Action point", "CaptionLabel", "HeaderAPCaption"))
	_header_ap = _label("-", "BadgeLabel", "HeaderAP")
	chip_text.add_child(_header_ap)
	chip_row.add_child(chip_text)
	chip.add_child(chip_row)
	row.add_child(chip)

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
	warn_head.add_child(_label("Needs attention", "SectionLabel"))
	warn_box.add_child(warn_head)
	_warn_list = _line_list("WarningsList")
	warn_box.add_child(_warn_list)
	_warn_card.add_child(warn_box)
	page.add_child(_warn_card)

	var columns := _grid("OverviewColumns", 1000.0)
	page.add_child(columns)

	# Left: settlement snapshot and the month's projects.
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

	var projects := _card("Projects this month", "ProjectsSummaryCard", "build")
	var pb := _body(projects)
	var ap_row := _hbox(10)
	_ov_ap_icon = _icon("ap", ThemeScript.ACCENT, 24, "OvAPIcon")
	ap_row.add_child(_ov_ap_icon)
	_ov_ap = _label("", "ValueLabel", "OvAP", true)
	ap_row.add_child(_ov_ap)
	pb.add_child(ap_row)
	_ov_projects = _label("", "MutedLabel", "OvProjects", true)
	pb.add_child(_ov_projects)
	var cost_row := _hbox(10, "OvCostRow")
	var cost_caption := _label("Project costs", "MutedLabel")
	cost_caption.custom_minimum_size.x = _px(120)
	cost_row.add_child(cost_caption)
	_ov_cost = _make_chips("OvCost")
	cost_row.add_child(_ov_cost["box"])
	pb.add_child(cost_row)
	_events_list = _line_list("EventsList")
	pb.add_child(_events_list)
	var manage = _button("Manage projects", "OvManage", show_tab.bind(Tab.PROJECTS), "quiet", "build")
	manage.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	pb.add_child(manage)
	left.add_child(projects)

	# Right: projected change, next month, last month.
	var right := _vbox(10)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(right)
	var projected := _card("Expected by end of month", "ProjectedCard", "next")
	var p := _body(projected)
	p.add_child(_badge("PROJECTED, NOT SEALED", "ProjectedBadge"))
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
	_next_workers_label = _label("", "MutedLabel", "NextWorkers", true)
	n.add_child(_next_workers_label)
	_next_capacity_label = _label("", "GainLabel", "NextCapacity", true)
	n.add_child(_next_capacity_label)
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
	_last_projects = _label("", "MutedLabel", "LastProjects", true)
	l.add_child(_last_projects)
	right.add_child(_last_card)
	return page


# -- People ---

func _build_people() -> Control:
	var page := _vbox(10, "PeoplePage")
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var columns := _grid("PeopleColumns", 1180.0)
	page.add_child(columns)

	var left := _vbox(10)
	left.custom_minimum_size.x = _px(280)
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
	for entry in [["jobs", "On jobs", "wood", ThemeScript.RESOURCE_COLORS["wood"]], ["projects", "On projects", "build", PROJECT_COLOR],
			["free", "Free", "people", ThemeScript.STONE]]:
		var row := _hbox(10, "PoolRow_" + str(entry[0]))
		row.add_child(_icon(entry[2], entry[3], 24))
		var cap := _label(entry[1], "MutedLabel")
		cap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(cap)
		var value := _label("0", "NumberLabel", "Pool_" + str(entry[0]))
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(value)
		w.add_child(row)
		_pool_ui[entry[0]] = value
	_people_work_bar = SegmentBarScript.new()
	_people_work_bar.name = "PeopleWorkBar"
	_people_work_bar.ui_scale = _ui_scale
	_people_work_bar.custom_minimum_size = Vector2(_px(60), _px(16))
	w.add_child(_people_work_bar)
	_people_work_legend = _label("", "MutedLabel", "PeopleWorkLegend", true)
	w.add_child(_people_work_legend)
	left.add_child(workers)

	var homes := _card("Homes", "HomesCard", "home")
	var hb := _body(homes)
	_people_homes = _label("", "ValueLabel", "PeopleHomes", true)
	hb.add_child(_people_homes)
	_people_housing = _label("", "MutedLabel", "PeopleHousing", true)
	hb.add_child(_people_housing)
	_people_next = _label("", "MutedLabel", "PeopleNext", true)
	hb.add_child(_people_next)
	left.add_child(homes)

	var right := _vbox(10)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(right)
	var jobs := _card("Jobs", "JobsCard", "wood", ThemeScript.RESOURCE_COLORS["wood"])
	var j := _body(jobs)
	for job in JOB_ORDER:
		j.add_child(_build_job_row(job))
	_job_note = _label("", "WarnLabel", "JobNote", true)
	j.add_child(_job_note)
	var actions := _hbox(10)
	_undo_button = _button("Undo", "UndoButton", _on_undo_pressed)
	_reset_button = _button("Reset jobs to saved", "ResetButton", _on_reset_pressed)
	actions.add_child(_undo_button)
	actions.add_child(_reset_button)
	_changes_label = _label("", "MutedLabel", "ChangesLabel", true)
	_changes_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	actions.add_child(_changes_label)
	j.add_child(actions)
	right.add_child(jobs)

	var proj := _card("Workers on projects", "PeopleProjectsCard", "build", PROJECT_COLOR)
	var pj := _body(proj)
	_people_projects_list = _line_list("PeopleProjectsList")
	pj.add_child(_people_projects_list)
	_people_projects_empty = _label("No workers on projects.", "MutedLabel", "PeopleProjectsEmpty", true)
	pj.add_child(_people_projects_empty)
	var open_projects = _button("Change on Projects", "PeopleOpenProjects", show_tab.bind(Tab.PROJECTS), "quiet", "build")
	open_projects.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	pj.add_child(open_projects)
	right.add_child(proj)
	return page


## Allocation controls of one key (job id, project id or NEW_KEY) appended to row:
## capacity bar + "-" + exact number field (LineEdit only after a deliberate tap) + "+".
## Node names: Bar_<key>, Minus_<key>, Field_<key>, Edit_<key>, Plus_<key>.
func _build_alloc_controls(key: String, color: Color, row: HBoxContainer) -> Dictionary:
	var bar := AllocBarScript.new()
	bar.name = "Bar_" + key
	bar.ui_scale = _ui_scale
	bar.deadzone = _px(SCROLL_DEADZONE)
	bar.fill_color = color
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.custom_minimum_size = Vector2(_px(_bar_min_width()), _px(ThemeScript.TOUCH_TARGET))
	bar.previewed.connect(_on_alloc_previewed.bind(key))
	bar.committed.connect(_on_alloc_committed.bind(key))
	row.add_child(bar)

	var minus = _button("-", "Minus_" + key, _on_alloc_step.bind(key, -1))
	minus.font_size = 30
	row.add_child(minus)
	var stack := Control.new()
	stack.name = "FieldStack_" + key
	stack.custom_minimum_size = Vector2(_px(92), _px(ThemeScript.TOUCH_TARGET))
	var field = _button("0", "Field_" + key, _on_field_pressed.bind(key), "field")
	field.font_size = ThemeScript.FS_BODY + 2
	stack.add_child(field)
	field.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var edit := LineEdit.new()
	edit.name = "Edit_" + key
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
	var plus = _button("+", "Plus_" + key, _on_alloc_step.bind(key, 1))
	plus.font_size = 30
	row.add_child(plus)
	var ui := {"bar": bar, "field": field, "edit": edit, "minus": minus, "plus": plus}
	_alloc_ui[key] = ui
	return ui


## Logical minimum width of an allocation bar (shorter on narrow screens so a job row
## still fits next to the rail).
func _bar_min_width() -> float:
	return 110.0 # Flexible bar expands when there is room; respect inset-constrained layouts.


func _build_job_row(job: String) -> Control:
	var resource: String = P3RulesScript.JOB_RESOURCES[job]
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

	var ui := _build_alloc_controls(job, color, row)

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
	ui["places"] = places
	ui["limit"] = limit
	ui["output"] = output
	ui["output_icon"] = out_icon
	return panel


# -- Projects ---

func _build_projects() -> Control:
	var page := _vbox(10, "ProjectsPage")
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var top := _grid("ProjectsTop", 1000.0)
	page.add_child(top)
	var ap := _card("Action point", "APCard", "ap")
	var ab := _body(ap)
	var ap_row := _hbox(10)
	_ap_icon = _icon("ap", ThemeScript.ACCENT, 30, "APIcon")
	ap_row.add_child(_ap_icon)
	_ap_status = _label("", "NumberLabel", "APStatus")
	ap_row.add_child(_ap_status)
	ab.add_child(ap_row)
	_ap_note = _label("", "MutedLabel", "APNote", true)
	ab.add_child(_ap_note)
	top.add_child(ap)

	var buildings := _card("Finished buildings", "BuildingsCard", "home")
	var bb := _body(buildings)
	for kind in RulesScript.PROJECT_KIND_IDS:
		var row := _hbox(10, "BuildingRow_" + kind)
		var job: String = "food" if kind == "farm" else "stone"
		row.add_child(_icon(job, ThemeScript.RESOURCE_COLORS[job], 24))
		var value := _label("", "ValueLabel", "Building_" + kind, true)
		row.add_child(value)
		bb.add_child(row)
		_building_labels[kind] = value
	_capacity_note = _label("", "MutedLabel", "CapacityNote", true)
	bb.add_child(_capacity_note)
	top.add_child(buildings)

	var actions := _hbox(10, "ProjectsActions")
	_projects_undo = _button("Undo", "ProjectsUndo", _on_undo_pressed)
	actions.add_child(_projects_undo)
	_projects_changes = _label("", "MutedLabel", "ProjectsChanges", true)
	_projects_changes.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	actions.add_child(_projects_changes)
	page.add_child(actions)

	_override_card = PanelContainer.new()
	_override_card.name = "OverrideCard"
	_override_card.theme_type_variation = "WarnPanel"
	var ob := _vbox(8)
	_override_card.add_child(ob)
	var ohead := _hbox(8)
	ohead.add_child(_icon("warn", ThemeScript.WARN, 24))
	_override_label = _label("", "WarnLabel", "OverrideLabel", true)
	ohead.add_child(_override_label)
	ob.add_child(ohead)
	var restore = _button("Put households first again", "RestoreProtection", _on_restore_protection_pressed, "normal", "home")
	restore.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	ob.add_child(restore)
	page.add_child(_override_card)

	_new_card = _build_project_card(NEW_KEY, true)
	page.add_child(_new_card)

	var catalogue := _card("Plan a new project", "CatalogueCard", "build")
	var cb := _body(catalogue)
	cb.add_child(_label("One new project per month. It uses the action point when you seal and it starts.", "MutedLabel", "CatalogueNote", true))
	for kind in RulesScript.PROJECT_KIND_IDS:
		cb.add_child(_build_option(kind))
	page.add_child(catalogue)

	var ongoing := _card("", "OngoingCard")
	var gb := _body(ongoing)
	var ghead := _hbox(8)
	ghead.add_child(_icon("build", ThemeScript.ACCENT, 24))
	_ongoing_title = _label("Projects under way", "SectionLabel", "OngoingTitle")
	ghead.add_child(_ongoing_title)
	gb.add_child(ghead)
	_empty_projects = _label("No projects under way yet.", "MutedLabel", "EmptyProjects", true)
	gb.add_child(_empty_projects)
	_project_list = _vbox(10, "ProjectList")
	gb.add_child(_project_list)
	page.add_child(ongoing)
	return page


func _build_option(kind: String) -> Control:
	var panel := PanelContainer.new()
	panel.name = "Option_" + kind
	panel.theme_type_variation = "RowPanel"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box := _vbox(6)
	panel.add_child(box)
	var ui := {}
	var head := _hbox(10)
	var job: String = "food" if kind == "farm" else "stone"
	head.add_child(_icon(job, ThemeScript.RESOURCE_COLORS[job], 26))
	head.add_child(_label(RulesScript.KIND_LABELS[kind], "ValueLabel", "OptionName_" + kind))
	ui["bonus"] = _label("", "GainLabel", "OptionBonus_" + kind, true)
	head.add_child(ui["bonus"])
	box.add_child(head)
	var costs := _flow("OptionCosts_" + kind)
	costs.add_child(_label("Up front", "MutedLabel"))
	ui["upfront"] = _make_chips("OptionUp_" + kind)
	costs.add_child(ui["upfront"]["box"])
	costs.add_child(_label("Each work unit", "MutedLabel"))
	ui["unit"] = _make_chips("OptionUnit_" + kind)
	costs.add_child(ui["unit"]["box"])
	box.add_child(costs)
	var row := _hbox(10)
	var work := _label("", "MutedLabel", "OptionWork_" + kind, true)
	work.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(work)
	ui["work"] = work
	ui["plan"] = _button("Plan " + RulesScript.KIND_LABELS[kind], "Plan_" + kind, _on_plan_pressed.bind(kind), "primary", "ap")
	row.add_child(ui["plan"])
	box.add_child(row)
	ui["reason"] = _label("", "WarnLabel", "OptionReason_" + kind, true)
	box.add_child(ui["reason"])
	_option_ui[kind] = ui
	return panel


## One project card (committed project, or the planned new project when is_new).
## Node names carry the key (project id or NEW_KEY).
func _build_project_card(key: String, is_new: bool) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "NewProjectCard" if is_new else "Project_" + key
	panel.theme_type_variation = "CardPanel" if is_new else "RowPanel"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box := _vbox(8)
	panel.add_child(box)
	var ui := {}

	var head := _flow("Head_" + key)  # wraps on narrow screens
	ui["icon"] = _icon("food", ThemeScript.RESOURCE_COLORS["food"], 26, "KindIcon_" + key)
	head.add_child(ui["icon"])
	ui["title"] = _label("", "SectionLabel" if is_new else "ValueLabel", "Title_" + key)
	head.add_child(ui["title"])
	if is_new:
		head.add_child(_badge("PLANNED, NOT STARTED", "PlannedBadge"))
	var chip := PanelContainer.new()
	chip.name = "Status_" + key
	chip.theme_type_variation = "BadgePanel"
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var chip_row := _hbox(4)
	ui["status_icon"] = _icon("flat", ThemeScript.MUTED, 18, "StatusIcon_" + key)
	chip_row.add_child(ui["status_icon"])
	ui["status"] = _label("", "BadgeLabel", "StatusText_" + key)
	chip_row.add_child(ui["status"])
	chip.add_child(chip_row)
	head.add_child(chip)
	ui["since"] = _label("", "MutedLabel", "Since_" + key)
	head.add_child(ui["since"])
	box.add_child(head)

	var progress_row := _hbox(10)
	var bar := SegmentBarScript.new()
	bar.name = "Progress_" + key
	bar.ui_scale = _ui_scale
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.custom_minimum_size = Vector2(_px(60), _px(14))
	progress_row.add_child(bar)
	ui["progress"] = bar
	ui["progress_text"] = _label("", "ValueLabel", "ProgressText_" + key)
	progress_row.add_child(ui["progress_text"])
	box.add_child(progress_row)

	if is_new:
		var pay := _hbox(10, "PayRow_" + key)
		var pay_caption := _label("Upfront required", "MutedLabel")
		pay_caption.custom_minimum_size.x = _px(110)
		pay.add_child(pay_caption)
		ui["upfront"] = _make_chips("Upfront_" + key)
		pay.add_child(ui["upfront"]["box"])
		box.add_child(pay)

	var workers := _hbox(10, "WorkersRow_" + key)
	var workers_caption := _label("Workers", "MutedLabel")
	workers_caption.custom_minimum_size.x = _px(80)
	workers_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	workers.add_child(workers_caption)
	_build_alloc_controls(key, PROJECT_COLOR, workers)
	var max_label := _label("", "MutedLabel", "Max_" + key)
	max_label.custom_minimum_size.x = _px(80)
	max_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	workers.add_child(max_label)
	ui["max"] = max_label
	box.add_child(workers)

	var actions := _flow("Actions_" + key)
	var prio_caption := _label("Priority", "MutedLabel")
	prio_caption.custom_minimum_size.y = _px(ThemeScript.TOUCH_TARGET)
	prio_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	actions.add_child(prio_caption)
	ui["prio"] = {}
	for priority in RulesScript.PRIORITIES:
		var b = _button(RulesScript.PRIORITY_LABELS[priority], "Prio_%s_%s" % [key, priority], _on_priority_pressed.bind(key, priority))
		# A selected P3 tap button draws a check icon; reserve its width.
		b.custom_minimum_size.x = maxf(b.custom_minimum_size.x, b.get_minimum_size().x + _px(32))
		actions.add_child(b)
		ui["prio"][priority] = b
	ui["override"] = _button("Ahead of households: off", "Override_" + key, _on_override_pressed.bind(key))
	actions.add_child(ui["override"])
	if is_new:
		ui["cancel"] = _button("Cancel plan", "Cancel_" + key, _on_new_cancel_pressed, "danger", "cross")
		actions.add_child(ui["cancel"])
	else:
		ui["pause"] = _button("Pause", "Pause_" + key, _on_pause_pressed.bind(key), "normal", "pause")
		actions.add_child(ui["pause"])
		ui["cancel"] = _button("Plan cancel", "Cancel_" + key, _on_cancel_pressed.bind(key), "danger", "cross")
		actions.add_child(ui["cancel"])
		ui["restore"] = _button("Keep project (undo cancel)", "Restore_" + key, _on_restore_pressed.bind(key), "primary")
		actions.add_child(ui["restore"])
	box.add_child(actions)

	ui["work"] = _label("", "MutedLabel", "Work_" + key, true)
	box.add_child(ui["work"])
	var costs := _flow("CostRow_" + key)
	costs.add_child(_label("Expected payment", "CaptionLabel"))
	ui["paid"] = _make_chips("Paid_" + key, 20)
	costs.add_child(ui["paid"]["box"])
	costs.add_child(_label("Still needed to finish", "CaptionLabel"))
	ui["remaining"] = _make_chips("Remaining_" + key, 20)
	costs.add_child(ui["remaining"]["box"])
	box.add_child(costs)
	ui["bonus"] = _label("", "MutedLabel", "Bonus_" + key, true)
	box.add_child(ui["bonus"])
	ui["override_note"] = _label(OVERRIDE_NOTE, "WarnLabel", "OverrideNote_" + key, true)
	box.add_child(ui["override_note"])
	ui["note"] = _label("", "WarnLabel", "Note_" + key, true)
	box.add_child(ui["note"])
	_project_ui[key] = ui
	return panel


# -- Economy ---

func _build_economy() -> Control:
	var page := _vbox(10, "EconomyPage")
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var table := _card("This month by resource", "EconomyCard", "coin", ThemeScript.RESOURCE_COLORS["coin"])
	var t := _body(table)
	t.add_child(_badge("PROJECTED, NOT SEALED", "EconomyBadge"))
	_eco_grid = GridContainer.new()
	_eco_grid.name = "EconomyGrid"
	_eco_grid.columns = 9
	_eco_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_eco_grid.add_theme_constant_override("h_separation", int(_px(8)))
	_eco_grid.add_theme_constant_override("v_separation", int(_px(6)))
	var heads := ["", "Now", "Produced", "Inflow", "Households", "Homes", "Projects", "Net", "Closing"]
	for i in heads.size():
		var head := _label(heads[i], "CaptionLabel", "EcoHead_%d" % i)
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if i > 0 else HORIZONTAL_ALIGNMENT_LEFT
		head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.custom_minimum_size.x = _px(112 if i == 0 else 56)
		_eco_grid.add_child(head)
		if i == 0:
			_eco_first.append(head)
	for r in RESOURCE_ORDER:
		var ui := {}
		var first := _hbox(8)
		first.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		first.custom_minimum_size.x = _px(112)
		first.add_child(_icon(r, ThemeScript.RESOURCE_COLORS[r], 28))
		first.add_child(_label(RulesScript.RESOURCE_LABELS[r], "ValueLabel", "EcoName_" + r))
		_eco_grid.add_child(first)
		_eco_first.append(first)
		for col in ["now", "prod", "inflow", "house", "homes", "projects"]:
			var cell := _label("", "MutedLabel", "Eco_%s_%s" % [r, col])
			cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_eco_grid.add_child(cell)
			ui[col] = cell
		var net_cell := _hbox(4)
		net_cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		net_cell.alignment = BoxContainer.ALIGNMENT_END
		var net_icon := _icon("flat", ThemeScript.MUTED, 20, "EcoIcon_" + r)
		net_cell.add_child(net_icon)
		var net := _label("", "ValueLabel", "Eco_%s_net" % r)
		net_cell.add_child(net)
		_eco_grid.add_child(net_cell)
		ui["net"] = net
		ui["net_icon"] = net_icon
		var closing := _label("", "NumberLabel", "Eco_%s_close" % r)
		closing.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		closing.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_eco_grid.add_child(closing)
		ui["close"] = closing
		_eco_ui[r] = ui
	t.add_child(_eco_grid)
	page.add_child(table)

	var lower := _grid("EconomyLower", 900.0)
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

	var costs := _card("Project costs this month", "ProjectCostsCard", "build")
	var cb := _body(costs)
	var up_row := _hbox(10, "CostUpfrontRow")
	var up_caption := _label("New project, up front", "MutedLabel")
	up_caption.custom_minimum_size.x = _px(190)
	up_row.add_child(up_caption)
	_cost_upfront = _make_chips("CostUpfront")
	up_row.add_child(_cost_upfront["box"])
	cb.add_child(up_row)
	var work_row := _hbox(10, "CostWorkRow")
	var work_caption := _label("Work on projects", "MutedLabel")
	work_caption.custom_minimum_size.x = _px(190)
	work_row.add_child(work_caption)
	_cost_work = _make_chips("CostWork")
	work_row.add_child(_cost_work["box"])
	cb.add_child(work_row)
	_cost_list = _line_list("CostList")
	cb.add_child(_cost_list)
	lower.add_child(costs)

	_eco_override_card = _card("Ahead of households", "EcoOverrideCard", "warn", ThemeScript.WARN)
	_eco_override_list = _line_list("EcoOverrideList")
	_body(_eco_override_card).add_child(_eco_override_list)
	page.add_child(_eco_override_card)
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
	rb.add_child(_label("In-memory 100-month replay; it never opens a save.", "DebugLabel", "ReplayNote", true))
	page.add_child(replay)

	var save := _card("Save status", "SaveCard")
	_save_label = _label("", "DebugLabel", "SaveStatus", true)
	_body(save).add_child(_save_label)
	page.add_child(save)

	var raw := _card("Raw month trace", "RawCard")
	var raw_box := _body(raw)
	_raw_toggle = _button("Show raw month trace", "RawToggle", _on_raw_toggle_pressed, "quiet")
	_raw_toggle.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	raw_box.add_child(_raw_toggle)
	_raw_label = _label("", "DebugLabel", "RawLabel", true)
	_raw_label.visible = false
	raw_box.add_child(_raw_label)
	page.add_child(raw)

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


## Rebuilds the committed project cards when the set of committed projects changed
## (open, Seal, recovery); planning never changes it, so cards and their gestures
## stay in place while the player edits.
func _sync_project_cards(projects: Array[Dictionary]) -> void:
	var ids: Array[String] = []
	for p in projects:
		ids.append(p["id"])
	if ids == _card_ids:
		return
	if _editing_key.begins_with(RulesScript.PROJECT_PREFIX):
		_end_edit(false)
	for id in _card_ids:
		_alloc_ui.erase(id)
		_project_ui.erase(id)
		_alloc_notice.erase(id)
	for card in _project_list.get_children():
		_project_list.remove_child(card)
		card.queue_free()
	for p in projects:
		var card := _build_project_card(p["id"], false)
		_project_list.add_child(card)
		_make_passive(card)
	_card_ids = ids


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
	return Vector4(left / factor.x, top / factor.y, right / factor.x, bottom / factor.y)


func _apply_layout() -> void:
	if _margin == null or _ui_scale <= 0.0:
		return
	var logical := size / _ui_scale
	_compact = logical.y < COMPACT_HEIGHT
	_tiny = logical.y < TINY_HEIGHT
	_narrow = logical.x < NARROW_WIDTH
	var raw := _safe_insets()
	var limit := Vector4(logical.x * 0.25, logical.y * 0.25, logical.x * 0.25, logical.y * 0.25)
	_insets = Vector4(clampf(raw.x, 0.0, limit.x), clampf(raw.y, 0.0, limit.y), clampf(raw.z, 0.0, limit.z), clampf(raw.w, 0.0, limit.w))
	var base := 5.0 if _compact else 10.0
	_margin.add_theme_constant_override("margin_left", int(_px(base + 4.0 + _insets.x)))
	_margin.add_theme_constant_override("margin_top", int(_px(base * 0.6 + _insets.y)))
	_margin.add_theme_constant_override("margin_right", int(_px(base + 4.0 + _insets.z)))
	_margin.add_theme_constant_override("margin_bottom", int(_px(base * 0.6 + _insets.w)))
	# Five tabs stay in the fixed rail at every landscape height: shorter (still
	# >= 44 logical px) buttons and tighter spacing on short screens.
	_nav_rail.custom_minimum_size.x = _px(132 if _compact else 150)
	var nav_height := 46.0 if _tiny else (50.0 if _compact else ThemeScript.TOUCH_TARGET)
	_nav_rail.add_theme_constant_override("separation", int(_px(3.0 if _tiny else (6.0 if _compact else 8.0))))
	for button in _nav_buttons:
		button.custom_minimum_size = Vector2(_px(nav_height), _px(nav_height))
	for caption in _header_captions:
		caption.visible = not _compact
	_header_saved.visible = not _narrow
	_header_row.add_theme_constant_override("separation", int(_px(10 if _narrow else 14)))
	for grid in _adaptive_grids:
		grid.columns = 1 if logical.x < float(grid.get_meta("stack_below", NARROW_WIDTH)) else int(grid.get_meta("wide_columns", 2))
	for key in _alloc_ui:
		var bar: Control = _alloc_ui[key]["bar"]
		bar.custom_minimum_size.x = _px(_bar_min_width())
	_eco_grid.add_theme_constant_override("h_separation", int(_px(4 if _narrow else 8)))
	for cell in _eco_first:
		cell.custom_minimum_size.x = _px(84 if _narrow else 112)
	if _dialog != null:
		_dialog.custom_minimum_size.x = maxf(0.0, minf(size.x - 2.0 * _px(24) - _px(16), _px(620)))


# --- Rendering (reads only; updates existing nodes) ------------------------------------

func _set_text(label: Label, text: String) -> void:
	if label.text != text:
		label.text = text


func _set_variation(label: Label, variation: String) -> void:
	if label.theme_type_variation != variation:
		label.theme_type_variation = variation


func _set_button_text(button, text: String) -> void:
	if button.text != text:
		button.text = text


func _signed(value: int) -> String:
	return "+%d" % value if value > 0 else "%d" % value


func _delta_variation(value: int) -> String:
	return "GainLabel" if value > 0 else ("LossLabel" if value < 0 else "MutedLabel")


func _delta_icon(value: int) -> String:
	return "up" if value > 0 else ("down" if value < 0 else "flat")


func _delta_color(value: int) -> Color:
	return ThemeScript.GAIN if value > 0 else (ThemeScript.LOSS if value < 0 else ThemeScript.MUTED)


func _plural(count: int, word: String) -> String:
	return "%d %s%s" % [count, word, "" if count == 1 else "s"]


## "6 wood, 2 stone" for the listed resources (all when empty) of a {resource: amount}
## bundle.
func _amount_text(amounts: Dictionary, resources: Array = []) -> String:
	var parts := PackedStringArray()
	var listed: Array = resources
	if listed.is_empty():
		listed = RESOURCE_ORDER
	for r in listed:
		var amount: int = amounts.get(r, 0)
		if amount != 0:
			parts.append("%d %s" % [amount, RulesScript.RESOURCE_LABELS[r].to_lower()])
	return ", ".join(parts) if not parts.is_empty() else "nothing"


func _show_chips(ui: Dictionary, amounts: Dictionary) -> void:
	var any := false
	for r in RESOURCE_ORDER:
		var amount: int = amounts.get(r, 0)
		var chip: Control = ui["chip"][r]
		chip.visible = amount != 0
		if amount != 0:
			any = true
			_set_text(ui["value"][r], str(amount))
	(ui["none"] as Label).visible = not any


## Fills a line list with rows [text, icon kind, icon color]; rows are reused.
func _set_rows(list: VBoxContainer, rows: Array, variation: String) -> void:
	var prefix := String(list.name)
	while list.get_child_count() < rows.size():
		var index := list.get_child_count()
		var row := _hbox(8, "%sRow_%d" % [prefix, index])
		row.add_child(_icon("flat", ThemeScript.MUTED, 22))
		row.add_child(_label("", variation, "%sText_%d" % [prefix, index], true))
		list.add_child(row)
		_make_passive(row)
	for i in list.get_child_count():
		var row := list.get_child(i) as Control
		row.visible = i < rows.size()
		if i < rows.size():
			var entry: Array = rows[i]
			var icon = row.get_child(0)
			icon.set_icon(entry[1], entry[2])
			_set_text(row.get_child(1) as Label, str(entry[0]))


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
	var projects: Array[Dictionary] = _controller.get_projects()
	var ap: Dictionary = _controller.get_action_points()
	var wf: Dictionary = _controller.get_workforce_plan()
	var pending: Dictionary = _controller.get_pending_commission()
	_displayed_token = _controller.get_seal_token()
	_sync_project_cards(projects)

	_render_header(baseline, ap)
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
	_render_seal(planning, busy, baseline, ov, pending)
	_render_overview(ov, baseline, planning, projects, ap, pending)
	_render_people(ov, baseline, planning, wf, projects, pending)
	_render_projects(ov, baseline, planning, projects, ap, wf, pending)
	_render_economy(ov, baseline)
	if _tab == Tab.DEBUG:
		_render_debug(baseline)


func _render_header(baseline: StateScript, ap: Dictionary) -> void:
	if baseline == null:
		_set_text(_header_month, "-")
		_set_text(_header_people, "-")
		for r in RESOURCE_ORDER:
			_set_text(_header_stock[r], "-")
	else:
		_set_text(_header_month, str(baseline.month))
		_set_text(_header_people, str(P3RulesScript.population_total(baseline.population)))
		for r in RESOURCE_ORDER:
			_set_text(_header_stock[r], str(baseline.stocks[r]))
	if ap.is_empty():
		_set_text(_header_ap, "-")
		_header_ap_icon.set_icon("ap", ThemeScript.MUTED)
	elif int(ap["reserved"]) > 0:
		_set_text(_header_ap, "Reserved")
		_header_ap_icon.set_icon("ap", ThemeScript.MUTED)
	else:
		_set_text(_header_ap, "Free")
		_header_ap_icon.set_icon("ap", ThemeScript.ACCENT)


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


func _render_seal(planning: bool, busy: bool, baseline: StateScript, ov: Dictionary, pending: Dictionary) -> void:
	var month: int = baseline.month if baseline != null else 0
	_set_button_text(_seal_button, "Seal Month %d" % month if month > 0 else "Seal Month")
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
	if not pending.is_empty():
		var view: Dictionary = ov.get("commission", {})
		if not view.is_empty() and view["status"] == RulesScript.STATUS_BLOCKED:
			hint += ". %s cannot start (action point kept)" % pending["label"]
		else:
			hint += ". %s starts (uses the action point)" % pending["label"]
	if _controller.has_override():
		hint += ". Override ON: projects before households"
	_set_text(_seal_hint, hint)


func _render_overview(ov: Dictionary, baseline: StateScript, planning: bool, projects: Array[Dictionary], ap: Dictionary, pending: Dictionary) -> void:
	var has_forecast := ov.has("stocks")
	if baseline != null:
		var total := P3RulesScript.population_total(baseline.population)
		_set_text(_snap_pop, "%d (%d adults)" % [total, baseline.population["adults"]])
		var room: int = baseline.housing_units * baseline.fixture_inputs["residents_per_unit"]
		_set_text(_snap_homes, "%d homes, room for %d" % [baseline.housing_units, room])
	else:
		_set_text(_snap_pop, "-")
		_set_text(_snap_homes, "-")

	var lines: Array = []
	if has_forecast:
		var housing: Dictionary = ov["housing"]
		var workforce: Dictionary = ov["workforce"]
		var room_now: int = housing["supported_population"]
		var pressure: String = housing["pressure"]
		_housing_bar.set_segments([[mini(housing["occupancy"], room_now), ThemeScript.ACCENT],
			[maxi(0, housing["occupancy"] - room_now), ThemeScript.LOSS]], maxi(room_now, housing["occupancy"]))
		var built_text := (", %s planned" % _plural(housing["built"], "new home")) if housing["built"] > 0 else ""
		if pressure == "overcrowded":
			_housing_status_icon.set_icon("warn", ThemeScript.LOSS)
			_set_text(_housing_status, "Projected: %d more people than homes can hold" % housing["overcrowded_by"])
			_set_variation(_housing_status, "LossLabel")
		elif pressure == "full":
			_housing_status_icon.set_icon("warn", ThemeScript.WARN)
			_set_text(_housing_status, "Projected: homes full" + built_text)
			_set_variation(_housing_status, "WarnLabel")
		else:
			_housing_status_icon.set_icon("check", ThemeScript.GAIN)
			_set_text(_housing_status, "Projected: %d places spare" % housing["spare"] + built_text)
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
		_render_next_month(ov)
		lines = _warning_rows(ov)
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
		_next_workers_label.visible = false
		_next_capacity_label.visible = false
		if planning:
			lines.append(["This plan cannot be resolved. Use Undo, or change jobs or projects.", "warn", ThemeScript.LOSS])
	_warn_card.visible = not lines.is_empty()
	_set_rows(_warn_list, lines, "WarnLabel")
	_render_overview_projects(ov, projects, ap, pending)
	_render_last_month()


func _render_next_month(ov: Dictionary) -> void:
	var migration: Dictionary = ov["migration"]
	var next_pop: Dictionary = migration["population_next"]
	if migration["immigrants"] > 0:
		_set_text(_migration_label, "%s expected" % _plural(migration["immigrants"], "newcomer"))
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
	var next_month: Dictionary = ov["next_month"]
	var released: int = next_month["released"]
	_next_workers_label.visible = released > 0
	_set_text(_next_workers_label, "%s free again next month (finished or not started projects)" % _plural(released, "project worker"))
	var parts := PackedStringArray()
	for job in JOB_ORDER:
		var now: int = ov["capacity"]["now"][job]
		var later: int = ov["capacity"]["next"][job]
		if later != now:
			parts.append("%s job places %d to %d" % [RulesScript.JOB_LABELS[job], now, later])
	_next_capacity_label.visible = not parts.is_empty()
	_set_text(_next_capacity_label, ", ".join(parts) + " next month (new places start empty)")


## Warnings: deliberate overrides first (hardship risk), then the rules' own warnings.
func _warning_rows(ov: Dictionary) -> Array:
	var rows: Array = []
	var overrides: Array = ov["overrides"]
	if not overrides.is_empty():
		rows.append(["%s ahead of households this month: food and heating may run short." % _override_names(ov), "warn", ThemeScript.LOSS])
	for line in ov["warnings"]:
		rows.append([line, "warn", ThemeScript.WARN])
	return rows


## Plain names of the projects with this month's override.
func _override_names(ov: Dictionary) -> String:
	var names := PackedStringArray()
	for id in ov["overrides"]:
		if id == RulesScript.COMMISSION_STEP:
			var pending: Dictionary = ov.get("pending_commission", {})
			names.append(pending.get("label", "New project"))
			continue
		for view in ov["projects"]:
			if view["id"] == id:
				names.append(view["label"])
	return ", ".join(names)


func _render_overview_projects(ov: Dictionary, projects: Array[Dictionary], ap: Dictionary, pending: Dictionary) -> void:
	var view: Dictionary = ov.get("commission", {})
	if ap.is_empty():
		_set_text(_ov_ap, "-")
		_ov_ap_icon.set_icon("ap", ThemeScript.MUTED)
	elif pending.is_empty():
		_set_text(_ov_ap, "Action point free: plan a new project on Projects")
		_ov_ap_icon.set_icon("ap", ThemeScript.ACCENT)
	elif not view.is_empty() and view["status"] == RulesScript.STATUS_BLOCKED:
		_set_text(_ov_ap, "Action point reserved, but %s cannot start: it will not be used" % pending["label"])
		_ov_ap_icon.set_icon("warn", ThemeScript.WARN)
	else:
		_set_text(_ov_ap, "Action point reserved for %s: used when you seal" % pending["label"])
		_ov_ap_icon.set_icon("ap", ThemeScript.MUTED)
	var under_way := 0
	for p in projects:
		if not p["planned"]["cancel"]:
			under_way += 1
	if ov.has("workforce"):
		if under_way == 0 and pending.is_empty():
			_set_text(_ov_projects, "No projects under way")
		else:
			_set_text(_ov_projects, "%d under way, %s on projects" % [under_way, _plural(ov["workforce"]["project_workers"], "worker")])
		var costs := {}
		for r in RESOURCE_ORDER:
			costs[r] = ov["stocks"][r]["projects"]
		_show_chips(_ov_cost, costs)
		_set_rows(_events_list, _event_rows(ov), "ValueLabel")
	else:
		_set_text(_ov_projects, "%d under way" % under_way)
		_show_chips(_ov_cost, {})
		_set_rows(_events_list, [], "ValueLabel")


## The forecast's project events (P4Rules.describe_events) with an icon per event, in
## the order the rules list them. Paused projects are folded into one short row so a
## long project list does not flood the Overview; the new project's "paused" line
## (planned with 0 workers) is left out, its card says it.
func _event_rows(ov: Dictionary) -> Array:
	var lines: Array = ov["events"]
	var kinds: Array = []  # parallel to lines, same order as P4Rules.describe_events
	var commission: Dictionary = ov["commission"]
	var results: Array = (ov["projects"] as Array).duplicate()
	if not commission.is_empty() and commission["status"] != RulesScript.STATUS_BLOCKED:
		kinds.append("start")
		results.append(commission)
	for v in results:
		match v["status"]:
			RulesScript.STATUS_COMPLETED:
				kinds.append("done")
			RulesScript.STATUS_CANCELLED:
				kinds.append("cancel")
			RulesScript.STATUS_PAUSED:
				kinds.append("new_paused" if v["new"] else "paused")
	var icons := {
		"start": ["build", ThemeScript.ACCENT], "done": ["check", ThemeScript.GAIN], "cancel": ["cross", ThemeScript.LOSS],
	}
	var rows: Array = []
	var paused := 0
	for i in lines.size():
		var kind: String = kinds[i] if i < kinds.size() else ""
		if kind == "paused":
			paused += 1
		elif kind != "new_paused":
			var icon: Array = icons.get(kind, ["next", ThemeScript.MUTED])
			rows.append([lines[i], icon[0], icon[1]])
	if paused > 0:
		rows.append(["%s paused, progress kept" % _plural(paused, "project"), "pause", ThemeScript.MUTED])
	return rows


func _render_last_month() -> void:
	var last: Dictionary = _controller.get_last_summary()
	_last_card.visible = not last.is_empty()
	if last.is_empty():
		return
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
		text = "%s arrived." % _plural(m["immigrants"], "newcomer")
	elif m["emigrants"] > 0:
		text = "%d people left." % m["emigrants"]
	_set_text(_last_migration, text)
	var parts := _project_outcomes(last)
	_last_projects.visible = not parts.is_empty()
	_set_text(_last_projects, " ".join(parts))


## Short sentences about the projects of a sealed month summary.
func _project_outcomes(summary: Dictionary) -> PackedStringArray:
	var parts := PackedStringArray()
	var c: Dictionary = summary["commission"]
	if not c.is_empty():
		if c["status"] == RulesScript.STATUS_BLOCKED:
			parts.append("%s could not start (not enough %s): nothing was charged and the action point was not used." % [c["label"], " or ".join(PackedStringArray(c["blocked_by"]))])
		elif c["status"] == RulesScript.STATUS_COMPLETED:
			parts.append("%s started and finished; the action point was used." % c["label"])
		else:
			parts.append("%s started; the action point was used." % c["label"])
	for v in summary["projects"]:
		if v["status"] == RulesScript.STATUS_COMPLETED:
			parts.append("%s finished: +%d %s job places." % [v["label"], v["capacity_bonus"]["places"], RulesScript.JOB_LABELS[v["capacity_bonus"]["job"]].to_lower()])
		elif v["status"] == RulesScript.STATUS_CANCELLED:
			parts.append("%s was cancelled." % v["label"])
	return parts


func _work_segments(workforce: Dictionary) -> Array:
	var segments: Array = []
	for job in JOB_ORDER:
		segments.append([workforce["assigned"][job], ThemeScript.RESOURCE_COLORS[P3RulesScript.JOB_RESOURCES[job]]])
	segments.append([workforce["project_workers"], PROJECT_COLOR])
	segments.append([workforce["housing_workers"], ThemeScript.TEXT])
	segments.append([workforce["idle"], ThemeScript.STONE])
	return segments


func _work_legend_text(workforce: Dictionary) -> String:
	var parts := PackedStringArray()
	for job in JOB_ORDER:
		parts.append("%s %d" % [RulesScript.JOB_LABELS[job], workforce["assigned"][job]])
	parts.append("Projects %d" % workforce["project_workers"])
	parts.append("Homes %d" % workforce["housing_workers"])
	parts.append("Idle %d" % workforce["idle"])
	return ", ".join(parts)


# -- Allocation rows (shared by People and Projects) ---

## Limits of one allocation key in the current plan: {value, track (bar length:
## job places or the project's max workers), free (value + adults assigned to
## nothing), hard (what can be set now), label, job, adults}; {} when unknown.
func _alloc_limits(key: String, wf: Dictionary, baseline: StateScript) -> Dictionary:
	if wf.is_empty() or baseline == null:
		return {}
	var value := 0
	var track := 0
	var label := ""
	var kinds: Dictionary = baseline.fixture_inputs["project_kinds"]
	var is_job := false
	if key == NEW_KEY:
		var pending := _controller.get_pending_commission()
		if pending.is_empty():
			return {}
		value = wf["commission_workers"]
		track = kinds[pending["kind"]]["max_workers"]
		label = pending["label"]
	elif key.begins_with(RulesScript.PROJECT_PREFIX):
		var planned: Dictionary = wf["projects"]
		if not planned.has(key):
			return {}
		value = planned[key]
		for p in baseline.projects:
			if p["id"] == key:
				track = kinds[p["kind"]]["max_workers"]
				label = RulesScript.project_label(p["kind"], key)
	else:
		value = wf["jobs"][key]
		track = wf["capacity"][key]
		label = RulesScript.JOB_LABELS[key]
		is_job = true
	var unassigned: int = wf["unassigned"]
	return {
		"value": value, "track": track, "free": value + unassigned, "hard": clampi(value + unassigned, 0, track),
		"label": label, "job": is_job, "adults": wf["adults"],
	}


func _render_alloc(key: String, wf: Dictionary, baseline: StateScript, editable: bool) -> void:
	if not _alloc_ui.has(key):
		return
	var ui: Dictionary = _alloc_ui[key]
	var lim := _alloc_limits(key, wf, baseline)
	if lim.is_empty():
		return
	var value: int = lim["value"]
	var bar = ui["bar"]
	if not bar.is_dragging():
		bar.set_state(value, lim["track"], lim["hard"])
		bar.disabled = not editable
		_show_alloc_value(key, value, baseline)
	ui["minus"].disabled = not editable or value <= 0
	ui["plus"].disabled = not editable or value >= lim["hard"]
	ui["field"].disabled = not editable


## Number field (and a job's expected output) for a value, committed or previewed.
func _show_alloc_value(key: String, value: int, baseline: StateScript) -> void:
	var ui: Dictionary = _alloc_ui[key]
	ui["field"].text = str(value)
	if ui.has("output"):
		var output: int = value * int(baseline.fixture_inputs["job_output_per_worker"][key])
		_set_text(ui["output"], _signed(output))
		_set_variation(ui["output"], _delta_variation(output))
		ui["output_icon"].set_icon(_delta_icon(output), _delta_color(output))


# -- People ---

func _render_people(ov: Dictionary, baseline: StateScript, planning: bool, wf: Dictionary, projects: Array[Dictionary], pending: Dictionary) -> void:
	if baseline == null:
		return
	var editable := _can_edit()
	for group in RulesScript.GROUP_IDS:
		_set_text(_group_labels[group], str(baseline.population[group]))
	_set_text(_group_total, str(P3RulesScript.population_total(baseline.population)))
	var room: int = baseline.housing_units * baseline.fixture_inputs["residents_per_unit"]
	_set_text(_people_homes, "%d homes, room for %d" % [baseline.housing_units, room])
	if ov.has("workforce"):
		var workforce: Dictionary = ov["workforce"]
		_people_work_bar.set_segments(_work_segments(workforce), workforce["available"])
		_set_text(_people_work_legend, "Projected: %d on jobs, %d on projects, %d building homes, %d idle" % [
			workforce["assigned_total"], workforce["project_workers"], workforce["housing_workers"], workforce["idle"]])
		var housing: Dictionary = ov["housing"]
		if housing["built"] > 0:
			_set_text(_people_housing, "%s this month, built by %d free adults" % [_plural(housing["built"], "new home"), workforce["housing_workers"]])
		elif housing["desired"] > 0:
			_set_text(_people_housing, "No new homes this month: not enough materials or free adults")
		else:
			_set_text(_people_housing, "No new homes needed this month")
		var next_pop: Dictionary = ov["migration"]["population_next"]
		_set_text(_people_next, "Next month: %d people, %d adults" % [next_pop["total"], next_pop["adults"]])
	else:
		_people_work_bar.set_segments([])
		_set_text(_people_work_legend, "%d adults" % baseline.population["adults"])
		_set_text(_people_housing, "")
		_set_text(_people_next, "")
	if wf.is_empty():
		return
	var job_total := 0
	for job in JOB_ORDER:
		job_total += int(wf["jobs"][job])
	_set_text(_pool_ui["jobs"], str(job_total))
	_set_text(_pool_ui["projects"], str(int(wf["assigned_total"]) - job_total))
	_set_text(_pool_ui["free"], str(wf["unassigned"]))
	var base_capacity: Dictionary = baseline.fixture_inputs["job_capacity"]
	for job in JOB_ORDER:
		_render_alloc(job, wf, baseline, editable)
		var ui: Dictionary = _alloc_ui[job]
		var capacity: int = wf["capacity"][job]
		var extra: int = capacity - int(base_capacity[job])
		_set_text(ui["places"], "of %d places" % capacity + (" (+%d built)" % extra if extra > 0 else ""))
		_set_text(ui["limit"], "up to %d now" % _alloc_limits(job, wf, baseline)["hard"])
	var note := ""
	for job in JOB_ORDER:
		if _alloc_notice.has(job):
			note = _alloc_notice[job]
	if note.is_empty() and not planning:
		note = "Editing is locked until the problem on Overview is resolved."
	_set_text(_job_note, note)
	_job_note.visible = not note.is_empty()
	var changes := _job_changes_text()
	_set_text(_changes_label, changes if not changes.is_empty() else "Same as the saved jobs.")
	_undo_button.disabled = not editable or not _controller.can_undo()
	_reset_button.disabled = not editable or changes.is_empty()

	var rows: Array = []
	var paused := 0
	for p in projects:
		var planned: Dictionary = p["planned"]
		if planned["cancel"]:
			rows.append(["%s: cancel planned, workers freed" % p["label"], "cross", ThemeScript.LOSS])
		elif int(planned["workers"]) == 0:
			paused += 1
		else:
			rows.append(["%s: %s" % [p["label"], _plural(planned["workers"], "worker")], "build", PROJECT_COLOR])
	if not pending.is_empty():
		rows.append(["%s (planned): %s" % [pending["label"], _plural(pending["workers"], "worker")], "ap", ThemeScript.ACCENT])
	if paused > 0:
		rows.append(["%s paused, 0 workers" % _plural(paused, "project"), "pause", ThemeScript.MUTED])
	_set_rows(_people_projects_list, rows, "ValueLabel")
	_people_projects_empty.visible = rows.is_empty()


func _job_changes_text() -> String:
	var parts := PackedStringArray()
	for change in _controller.pending_changes():
		var spec := RulesScript.parse_choice(change["id"])
		if not spec.is_empty() and spec[0] == "assign":
			parts.append("%s %d to %d" % [RulesScript.JOB_LABELS[spec[1]], change["from"], change["to"]])
	return ", ".join(parts)


# -- Projects ---

func _render_projects(ov: Dictionary, baseline: StateScript, planning: bool, projects: Array[Dictionary], ap: Dictionary, wf: Dictionary, pending: Dictionary) -> void:
	if baseline == null:
		_new_card.visible = false
		_override_card.visible = false
		_set_text(_ap_status, "-")
		_set_text(_ap_note, "Planning is paused until the problem above is resolved.")
		_projects_undo.disabled = true
		for kind in _option_ui:
			_option_ui[kind]["plan"].disabled = true
		return
	var editable := _can_edit()
	var kinds: Dictionary = baseline.fixture_inputs["project_kinds"]
	var view: Dictionary = ov.get("commission", {})

	# Action point.
	if ap.is_empty():
		_set_text(_ap_status, "-")
		_set_text(_ap_note, "Planning is paused until the problem above is resolved." if not planning else "")
	elif pending.is_empty():
		_set_text(_ap_status, "1 free")
		_ap_icon.set_icon("ap", ThemeScript.ACCENT)
		_set_text(_ap_note, "Plan one new project below. It is used only when you seal and the project starts; staffing, priority, pause and cancel are free.")
	elif not view.is_empty() and view["status"] == RulesScript.STATUS_BLOCKED:
		_set_text(_ap_status, "Reserved")
		_ap_icon.set_icon("warn", ThemeScript.WARN)
		_set_text(_ap_note, "%s cannot start with this plan, so the action point would not be used. You can still seal everything else." % pending["label"])
	else:
		_set_text(_ap_status, "Reserved")
		_ap_icon.set_icon("ap", ThemeScript.MUTED)
		_set_text(_ap_note, "For %s: used when you seal and it starts. Cancel the plan to get it back." % pending["label"])

	# Buildings and job places.
	var capacity_now: Dictionary = ov["capacity"]["now"] if ov.has("capacity") else RulesScript.effective_capacity(baseline.fixture_inputs, baseline.buildings)
	for kind in RulesScript.PROJECT_KIND_IDS:
		var count: int = baseline.buildings[kind]
		var spec: Dictionary = kinds[kind]
		_set_text(_building_labels[kind], "%s: %d built, +%d %s job places" % [KIND_PLURALS[kind], count, count * int(spec["capacity_bonus"]),
			RulesScript.JOB_LABELS[spec["job"]].to_lower()])
	var places := PackedStringArray()
	for job in JOB_ORDER:
		places.append("%s %d" % [RulesScript.JOB_LABELS[job], capacity_now[job]])
	var capacity_text := "Job places now: " + ", ".join(places)
	if ov.has("capacity"):
		var later := PackedStringArray()
		for job in JOB_ORDER:
			if ov["capacity"]["next"][job] != capacity_now[job]:
				later.append("%s %d" % [RulesScript.JOB_LABELS[job], ov["capacity"]["next"][job]])
		if not later.is_empty():
			capacity_text += ". Next month: " + ", ".join(later)
	_set_text(_capacity_note, capacity_text)

	# Undo and changes.
	var count_changes := _controller.pending_changes().size()
	_set_text(_projects_changes, "No changes this month" if count_changes == 0 else "%d unsealed change%s (all tabs)" % [count_changes, "" if count_changes == 1 else "s"])
	_projects_undo.disabled = not editable or not _controller.can_undo()

	# Overrides.
	var has_override := _controller.has_override()
	_override_card.visible = has_override
	if has_override and ov.has("overrides"):
		_set_text(_override_label, "%s ahead of households this month. People may go short of food or heating." % _override_names(ov))
	elif has_override:
		_set_text(_override_label, "A project is ahead of households this month. People may go short of food or heating.")

	_render_new_card(pending, view, baseline, wf, editable)
	_render_options(_controller.get_commission_options(), pending, baseline, editable)

	var under_way := 0
	for p in projects:
		if not p["planned"]["cancel"]:
			under_way += 1
	_set_text(_ongoing_title, "Projects under way (%d)" % projects.size() if projects.size() == under_way else "Projects under way (%d, %d to cancel)" % [projects.size(), projects.size() - under_way])
	_empty_projects.visible = projects.is_empty()
	# Existing construction should be the first thing the player sees, ahead
	# of the catalogue. Keep the catalogue first for an empty settlement.
	var ongoing := _project_list.get_parent().get_parent() as Control
	var projects_page := ongoing.get_parent()
	var catalogue := projects_page.get_node("CatalogueCard") as Control
	if not projects.is_empty() and ongoing.get_index() > catalogue.get_index():
		projects_page.move_child(ongoing, catalogue.get_index())
	elif projects.is_empty() and ongoing.get_index() < catalogue.get_index():
		projects_page.move_child(catalogue, ongoing.get_index())
	for p in projects:
		_render_project_card(p, wf, baseline, editable)


func _render_new_card(pending: Dictionary, view: Dictionary, baseline: StateScript, wf: Dictionary, editable: bool) -> void:
	_new_card.visible = not pending.is_empty()
	if pending.is_empty():
		return
	var ui: Dictionary = _project_ui[NEW_KEY]
	var spec: Dictionary = baseline.fixture_inputs["project_kinds"][pending["kind"]]
	var resource: String = P3RulesScript.JOB_RESOURCES[spec["job"]]
	ui["icon"].set_icon(resource, ThemeScript.RESOURCE_COLORS[resource])
	_set_text(ui["title"], pending["label"])
	_set_text(ui["since"], "number %d if it starts" % RulesScript.project_seq(pending["id"]))
	_render_status(ui, view, true)
	_render_progress(ui, view, 0, spec["work_units"])
	_show_chips(ui["upfront"], spec["upfront_cost"])
	_render_alloc(NEW_KEY, wf, baseline, editable)
	_set_text(ui["max"], "max %d" % spec["max_workers"])
	for priority in ui["prio"]:
		ui["prio"][priority].selected = pending["priority"] == priority
		ui["prio"][priority].disabled = not editable
	_render_override_button(ui, pending["reserve"], editable)
	ui["cancel"].disabled = not editable
	_render_work(ui, view, spec)
	_render_note(ui, NEW_KEY)


func _render_project_card(p: Dictionary, wf: Dictionary, baseline: StateScript, editable: bool) -> void:
	var key: String = p["id"]
	if not _project_ui.has(key):
		return
	var ui: Dictionary = _project_ui[key]
	var spec: Dictionary = baseline.fixture_inputs["project_kinds"][p["kind"]]
	var resource: String = P3RulesScript.JOB_RESOURCES[spec["job"]]
	ui["icon"].set_icon(resource, ThemeScript.RESOURCE_COLORS[resource])
	_set_text(ui["title"], p["label"])
	_set_text(ui["since"], "since month %d" % p["commissioned_month"])
	var planned: Dictionary = p["planned"]
	var cancel: bool = planned["cancel"]
	var view: Dictionary = p["forecast"]
	_render_status(ui, view, false)
	_render_progress(ui, view, p["progress"], p["work_units"])
	_render_alloc(key, wf, baseline, editable and not cancel)
	_set_text(ui["max"], "max %d" % p["max_workers"])
	for priority in ui["prio"]:
		ui["prio"][priority].selected = planned["priority"] == priority
		ui["prio"][priority].disabled = not editable or cancel
	_render_override_button(ui, planned["reserve"], editable and not cancel)
	ui["pause"].visible = not cancel
	ui["pause"].disabled = not editable or int(planned["workers"]) == 0
	ui["cancel"].visible = not cancel
	ui["cancel"].disabled = not editable
	ui["restore"].visible = cancel
	ui["restore"].disabled = not editable
	_render_work(ui, view, spec)
	_render_note(ui, key)


func _render_note(ui: Dictionary, key: String) -> void:
	var note: String = _alloc_notice.get(key, "")
	_set_text(ui["note"], note)
	(ui["note"] as Label).visible = not note.is_empty()


## Status chip: drawn icon + plain words (never colour alone).
func _render_status(ui: Dictionary, view: Dictionary, is_new: bool) -> void:
	var text := "-"
	var icon := "flat"
	var color := ThemeScript.MUTED
	var status: String = view.get("status", "")
	match status:
		RulesScript.STATUS_PROGRESSED:
			if int(view["work_done"]) < int(view["work_wanted"]):
				text = "Short of materials"
				icon = "warn"
				color = ThemeScript.WARN
			else:
				text = "Working"
				icon = "check"
				color = ThemeScript.GAIN
		RulesScript.STATUS_COMPLETED:
			text = "Finishes this month"
			icon = "check"
			color = ThemeScript.GAIN
		RulesScript.STATUS_STALLED:
			text = "Waiting for materials"
			icon = "warn"
			color = ThemeScript.WARN
		RulesScript.STATUS_PAUSED:
			text = "Paused"
			icon = "pause"
		RulesScript.STATUS_CANCELLED:
			text = "Cancel planned"
			icon = "cross"
			color = ThemeScript.LOSS
		RulesScript.STATUS_BLOCKED:
			text = "Cannot start"
			icon = "cross"
			color = ThemeScript.LOSS
	if is_new and status != RulesScript.STATUS_BLOCKED and not status.is_empty():
		text = "Starts at Seal: " + text.to_lower()
	_set_text(ui["status"], text)
	ui["status_icon"].set_icon(icon, color)


## Progress now (committed) and after Seal (forecast) on one bar.
func _render_progress(ui: Dictionary, view: Dictionary, progress: int, units: int) -> void:
	var before := progress
	var after := progress
	var status: String = view.get("status", "")
	if not view.is_empty() and status != RulesScript.STATUS_BLOCKED:
		before = view["progress_before"]
		after = view["progress_after"]
	if status == RulesScript.STATUS_CANCELLED:
		ui["progress"].set_segments([[before, ThemeScript.MUTED]], units)
		_set_text(ui["progress_text"], "%d of %d units, lost at Seal" % [before, units])
	else:
		ui["progress"].set_segments([[before, PROJECT_COLOR], [after - before, ThemeScript.GAIN]], units)
		if after != before:
			_set_text(ui["progress_text"], "%d of %d units, %d after Seal" % [before, units, after])
		else:
			_set_text(ui["progress_text"], "%d of %d units" % [before, units])


func _render_override_button(ui: Dictionary, on: bool, enabled: bool) -> void:
	var button = ui["override"]
	button.selected = on
	button.disabled = not enabled
	_set_button_text(button, "Ahead of households: ON" if on else "Ahead of households: off")
	button.custom_minimum_size.x = maxf(_px(ThemeScript.TOUCH_TARGET), button.get_minimum_size().x + _px(32))
	(ui["override_note"] as Label).visible = on


## This month's work line, materials and completion bonus of one project view.
func _render_work(ui: Dictionary, view: Dictionary, spec: Dictionary) -> void:
	var places: int = spec["capacity_bonus"]
	var job: String = RulesScript.JOB_LABELS[spec["job"]].to_lower()
	_set_text(ui["bonus"], "When finished: +%d %s job places" % [places, job])
	if view.is_empty():
		_set_text(ui["work"], "-")
		_show_chips(ui["paid"], {})
		_show_chips(ui["remaining"], {})
		return
	var workers: int = view["workers"]
	var limited := PackedStringArray(view["limited_by"])
	var text := ""
	var variation := "MutedLabel"
	match view["status"]:
		RulesScript.STATUS_CANCELLED:
			text = "Removed at Seal and its progress is lost. Materials already spent are not returned."
			variation = "LossLabel"
		RulesScript.STATUS_PAUSED:
			if view["new"]:
				text = "No workers yet: it starts at Seal but no work is done this month."
			else:
				text = "Paused: no workers this month. Progress is kept."
		RulesScript.STATUS_STALLED:
			text = "%s wait: not enough %s for any work this month." % [_plural(workers, "worker"), " or ".join(limited)]
			variation = "WarnLabel"
		RulesScript.STATUS_COMPLETED:
			text = "Finishes this month. %s free again next month." % _plural(workers, "worker")
			variation = "GainLabel"
			_set_text(ui["bonus"], "+%d %s job places from next month (they start empty)" % [places, job])
		RulesScript.STATUS_BLOCKED:
			var blocked: Array = view["blocked_by"]
			var needed := {}
			var left := {}
			for r in blocked:
				needed[r] = view["upfront"][r]["needed"]
				left[r] = view["upfront"][r]["available"]
			text = "Not enough %s at its turn: needs %s up front, only %s left. Nothing is charged and the action point is kept." % [
				" or ".join(PackedStringArray(blocked)), _amount_text(needed, blocked), _amount_text(left, blocked)]
			variation = "LossLabel"
		_:
			if int(view["work_done"]) < int(view["work_wanted"]):
				text = "Only %d of %d work units can be paid: not enough %s." % [view["work_done"], view["work_wanted"], " or ".join(limited)]
				variation = "WarnLabel"
			else:
				text = "%s funded at Seal." % _plural(view["work_done"], "work unit")
	_set_text(ui["work"], text)
	_set_variation(ui["work"], variation)
	_show_chips(ui["paid"], view["paid_this_month"])
	_show_chips(ui["remaining"], view["remaining_materials"])


func _render_options(options: Array[Dictionary], pending: Dictionary, baseline: StateScript, editable: bool) -> void:
	for o in options:
		var kind: String = o["kind"]
		var ui: Dictionary = _option_ui[kind]
		_set_text(ui["bonus"], "+%d %s job places when finished" % [o["capacity_bonus"], RulesScript.JOB_LABELS[o["job"]].to_lower()])
		_show_chips(ui["upfront"], o["upfront_cost"])
		_show_chips(ui["unit"], o["unit_cost"])
		_set_text(ui["work"], "%d work units, up to %s" % [o["work_units"], _plural(o["max_workers"], "worker")])
		var plan = ui["plan"]
		if o["pending"]:
			_set_button_text(plan, "Planned")
			plan.selected = true
			plan.disabled = true
		else:
			_set_button_text(plan, "Plan " + str(o["label"]))
			plan.selected = false
			plan.disabled = not editable or not o["eligible"]
		var reason: String = _alloc_notice.get("plan_" + kind, "")
		if reason.is_empty() and not o["eligible"] and not o["pending"]:
			reason = _option_reason(o, pending, baseline)
		_set_text(ui["reason"], reason)
		(ui["reason"] as Label).visible = not reason.is_empty()


## Why a kind cannot be planned now, in plain words.
func _option_reason(option: Dictionary, pending: Dictionary, baseline: StateScript) -> String:
	if not pending.is_empty():
		return "The action point is reserved for %s. Cancel that plan to choose another." % pending["label"]
	var short := {}
	var missing: Array = []
	for r in RESOURCE_ORDER:
		var need: int = option["upfront_cost"][r]
		var have: int = baseline.stocks[r]
		if have < need:
			short[r] = need - have
			missing.append(r)
	if not missing.is_empty():
		return "Not enough in store now: %s more needed up front. This month's production does not count." % _amount_text(short, missing)
	return " ".join(PackedStringArray(option["reasons"]))


# -- Economy ---

func _render_economy(ov: Dictionary, baseline: StateScript) -> void:
	var has_forecast := ov.has("stocks")
	for r in RESOURCE_ORDER:
		var ui: Dictionary = _eco_ui[r]
		if not has_forecast:
			for key in ["now", "prod", "inflow", "house", "homes", "projects", "net", "close"]:
				_set_text(ui[key], "-")
			continue
		var s: Dictionary = ov["stocks"][r]
		_set_eco(ui["now"], str(s["opening"]), "MutedLabel")
		_set_eco(ui["prod"], _signed(s["production"]), _delta_variation(s["production"]))
		_set_eco(ui["inflow"], _signed(s["background"]), _delta_variation(s["background"]))
		_set_eco(ui["house"], _minus(s["household_topup"]), "LossLabel" if s["household_topup"] > 0 else "MutedLabel")
		_set_eco(ui["homes"], _minus(s["housing"]), "LossLabel" if s["housing"] > 0 else "MutedLabel")
		_set_eco(ui["projects"], _minus(s["projects"]), "LossLabel" if s["projects"] > 0 else "MutedLabel")
		_set_eco(ui["net"], _signed(s["expected_change"]), _delta_variation(s["expected_change"]))
		ui["net_icon"].set_icon(_delta_icon(s["expected_change"]), _delta_color(s["expected_change"]))
		_set_text(ui["close"], str(s["closing"]))
	var cost_rows: Array = []
	var override_rows: Array = []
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
			if n["diverted_by_override"] > 0:
				override_rows.append(["%s: %d %s goes to projects first; households are short %d." % [RulesScript.NEED_LABELS[need], n["diverted_by_override"],
					RulesScript.RESOURCE_LABELS[n["resource"]].to_lower(), n["unmet"]], "cross", ThemeScript.LOSS])
		var housing: Dictionary = ov["housing"]
		if housing["built"] > 0:
			var mats := {}
			for r in RESOURCE_ORDER:
				mats[r] = ov["stocks"][r]["housing"]
			_set_text(_eco_homes, "New homes: %d (uses %s and %d free adults)" % [housing["built"], _amount_text(mats), ov["workforce"]["housing_workers"]])
		else:
			_set_text(_eco_homes, "New homes: none this month")
		var upfront := {}
		var work := {}
		for r in RESOURCE_ORDER:
			upfront[r] = ov["stocks"][r]["project_upfront"]
			work[r] = ov["stocks"][r]["project_work"]
		_show_chips(_cost_upfront, upfront)
		_show_chips(_cost_work, work)
		var views: Array = (ov["projects"] as Array).duplicate()
		if not (ov["commission"] as Dictionary).is_empty():
			views.append(ov["commission"])
		for v in views:
			var paid: Dictionary = v["paid_this_month"]
			var total := 0
			for r in RESOURCE_ORDER:
				total += int(paid[r])
			if total > 0:
				cost_rows.append(["%s: %s" % [v["label"], _amount_text(paid)], "build", PROJECT_COLOR])
		if not (ov["overrides"] as Array).is_empty():
			override_rows.push_front(["%s paid before household food and heating this month." % _override_names(ov), "warn", ThemeScript.WARN])
	else:
		for need in RulesScript.NEED_IDS:
			_set_text(_eco_need_ui[need]["value"], "-")
		_set_text(_eco_homes, "")
		_show_chips(_cost_upfront, {})
		_show_chips(_cost_work, {})
	_set_rows(_cost_list, cost_rows, "MutedLabel")
	_eco_override_card.visible = not override_rows.is_empty()
	_set_rows(_eco_override_list, override_rows, "WarnLabel")


func _minus(value: int) -> String:
	return "-%d" % value if value > 0 else "0"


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
		lines.append("run %s (%s), month %d, generation %d, hardship streak %d" % [baseline.run_id, RulesScript.RUN_KIND, baseline.month, baseline.generation, baseline.hardship_streak])
		lines.append("open projects %d, next project number %d, buildings %s" % [baseline.projects.size(), baseline.next_project_seq, JSON.stringify(baseline.buildings, "", true)])
	lines.append("directory: " + _controller.get_directory())
	for e in _controller.get_errors():
		lines.append("error: " + e)
	for d in _controller.get_diagnostics():
		lines.append("note: " + d)
	_set_text(_save_label, "\n".join(lines))

	_raw_toggle.selected = _show_raw
	_set_button_text(_raw_toggle, "Hide raw month trace" if _show_raw else "Show raw month trace")
	_raw_toggle.custom_minimum_size.x = maxf(_px(ThemeScript.TOUCH_TARGET), _raw_toggle.get_minimum_size().x + _px(32))
	_raw_label.visible = _show_raw
	if _show_raw:
		var raw := ""
		var forecast = _controller.get_forecast()
		if forecast != null and forecast.is_ok():
			raw += "forecast record (month %d):\n" % forecast.get_month() + _trace_text(forecast.get_record())
		elif forecast != null:
			raw += "forecast errors:\n" + "\n".join(forecast.get_errors())
		var outcome := _controller.get_last_outcome()
		if not outcome.is_empty():
			raw += "\n\nlast sealed record (month %d):\n" % outcome["from_month"] + _trace_text(outcome["record"])
		_set_text(_raw_label, raw)
	_update_scroll_info()


## One line per record section (sorted keys, compact JSON).
func _trace_text(record: Dictionary) -> String:
	var keys := record.keys()
	keys.sort()
	var lines := PackedStringArray()
	for key in keys:
		lines.append("%s: %s" % [key, JSON.stringify(record[key], "", true)])
	return "\n".join(lines)


func _update_scroll_info() -> void:
	var touch_scroll := _scroll as ScrollScript
	var bar := touch_scroll.get_v_scroll_bar()
	var max_scroll := maxi(0, int(bar.max_value - bar.page))
	var text := "view %dx%d logical (scale %.2f), compact %s, tiny %s, narrow %s\n" % [int(size.x / _ui_scale), int(size.y / _ui_scale), _ui_scale, _compact, _tiny, _narrow]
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
			return "Month %d has %d unsealed change(s). Closing discards them (a planned project, a planned cancellation and any override are never kept); the last sealed month stays saved." % [baseline.month, count]
	elif phase == ControllerScript.Phase.SAVE_FAILED:
		return "The sealed month is not saved. Closing discards that result; month %d stays as last saved." % baseline.month
	elif phase == ControllerScript.Phase.RECONCILE_REQUIRED:
		return "Saving was not confirmed. On next start the latest valid saved month is loaded; an unconfirmed result may be lost."
	return ""


# --- Handlers (commands go through the controller) ----------------------------------------

func _on_alloc_previewed(value: int, key: String) -> void:
	var baseline: StateScript = _controller.get_baseline()
	if baseline != null and _alloc_ui.has(key):
		_show_alloc_value(key, value, baseline)


func _on_alloc_committed(value: int, key: String) -> void:
	_commit_alloc(key, value)


func _on_alloc_step(key: String, delta: int) -> void:
	if not _can_edit():
		return
	_end_edit(true)
	var lim := _alloc_limits(key, _controller.get_workforce_plan(), _controller.get_baseline())
	if lim.is_empty():
		return
	_commit_alloc(key, int(lim["value"]) + delta)


## One workforce edit. Values beyond the hard limits are rejected with the actual
## constraint; nothing is clamped and nobody is moved from another job or project.
func _commit_alloc(key: String, workers: int) -> void:
	if not _can_edit():
		_refresh()
		return
	var wf := _controller.get_workforce_plan()
	var lim := _alloc_limits(key, wf, _controller.get_baseline())
	if lim.is_empty():
		_refresh()
		return
	_alloc_notice.erase(key)
	if workers != int(lim["value"]):
		var label: String = lim["label"]
		if workers < 0:
			_alloc_notice[key] = "Workers cannot go below 0."
		elif workers > int(lim["track"]):
			if lim["job"]:
				_alloc_notice[key] = "%s has only %d places." % [label, lim["track"]]
			else:
				_alloc_notice[key] = "At most %d workers can work on %s." % [lim["track"], label]
		elif workers > int(lim["free"]):
			_alloc_notice[key] = "Only %d adults are free for %s: %d of %d are on other jobs and projects. Lower another job or project first." % [
				lim["free"], label, int(lim["adults"]) - int(lim["free"]), lim["adults"]]
		elif not _set_workers(key, workers):
			_alloc_notice[key] = "That change was not accepted."
	_refresh()


func _set_workers(key: String, workers: int) -> bool:
	if key == NEW_KEY:
		return _controller.set_commission_workers(workers)
	if key.begins_with(RulesScript.PROJECT_PREFIX):
		return _controller.set_project_workers(key, workers)
	return _controller.set_assignment(key, workers)


func _on_undo_pressed() -> void:
	_end_edit(false)
	_controller.undo()
	_alloc_notice.clear()
	_refresh()


func _on_reset_pressed() -> void:
	_end_edit(false)
	_alloc_notice.clear()
	if not _controller.reset_subpage(RulesScript.SUBPAGE_WORKFORCE):
		_alloc_notice[JOB_ORDER[0]] = "The saved jobs do not fit next to the planned project workers. Lower project workers first."
	_refresh()


# Number field: a deliberate tap swaps the field button for a LineEdit.

func _on_field_pressed(key: String) -> void:
	if not _can_edit() or not _alloc_ui.has(key):
		return
	_end_edit(true)
	var lim := _alloc_limits(key, _controller.get_workforce_plan(), _controller.get_baseline())
	if lim.is_empty():
		return
	var ui: Dictionary = _alloc_ui[key]
	var edit: LineEdit = ui["edit"]
	_editing_key = key
	edit.text = str(lim["value"])
	edit.visible = true
	ui["field"].visible = false
	edit.grab_focus()
	edit.select_all()


func _end_edit(commit: bool) -> void:
	if _editing_key.is_empty():
		return
	var key := _editing_key
	_editing_key = ""
	if not _alloc_ui.has(key):
		return
	var ui: Dictionary = _alloc_ui[key]
	var edit: LineEdit = ui["edit"]
	var typed := edit.text
	edit.release_focus()
	edit.visible = false
	ui["field"].visible = true
	if commit:
		_apply_typed(key, typed)
	else:
		_refresh()


func _apply_typed(key: String, typed: String) -> void:
	var text := typed.strip_edges()
	if text.is_empty() or not text.is_valid_int() or text.begins_with("-") or text.begins_with("+") or text.length() > 9:
		_alloc_notice[key] = "Enter a whole number, 0 or more."
		_refresh()
		return
	_commit_alloc(key, text.to_int())


func _on_edit_submitted(_text: String) -> void:
	_end_edit(true)


func _on_edit_gui_input(event: InputEvent) -> void:
	if event is InputEventKey and (event as InputEventKey).pressed and (event as InputEventKey).keycode == KEY_ESCAPE:
		accept_event()
		_end_edit(false)


## A press outside the open number editor commits it (closes the soft keyboard).
func _input(event: InputEvent) -> void:
	if _editing_key.is_empty() or not _alloc_ui.has(_editing_key):
		return
	var point := Vector2.ZERO
	if event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		point = (event as InputEventScreenTouch).position
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed and event.device != InputEvent.DEVICE_ID_EMULATION \
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		point = (event as InputEventMouseButton).position
	else:
		return
	var edit: LineEdit = _alloc_ui[_editing_key]["edit"]
	if not edit.get_global_rect().has_point(point):
		_end_edit(true)


# Projects: planning a new project (the action point) and the free project actions.

func _on_plan_pressed(kind: String) -> void:
	if not _can_edit():
		return
	_end_edit(true)
	_alloc_notice.clear()
	if not _controller.get_pending_commission().is_empty():
		_refresh()  # the action point is already reserved; the button is disabled
		return
	if not _controller.commission_project(kind, 0, "normal"):
		_alloc_notice["plan_" + kind] = "%s cannot be planned this month." % RulesScript.KIND_LABELS[kind]
	_refresh()


func _on_new_cancel_pressed() -> void:
	if not _can_edit():
		return
	_end_edit(false)
	_alloc_notice.erase(NEW_KEY)
	_controller.cancel_commission()
	_refresh()


func _on_priority_pressed(key: String, priority: String) -> void:
	if not _can_edit():
		return
	_end_edit(true)
	if key == NEW_KEY:
		_controller.set_commission_priority(priority)
	else:
		_controller.set_project_priority(key, priority)
	_refresh()


## Turning an override ON needs an explicit confirmation; turning it off does not.
func _on_override_pressed(key: String) -> void:
	if not _can_edit():
		return
	_end_edit(true)
	var on := _override_value(key)
	if on:
		_set_override(key, false)
		return
	_ask("Put %s ahead of household food and heating this month? Its materials are paid before households, so people may go short and a hard month can follow. It resets after Seal." % _key_label(key),
		"Put project first", _set_override.bind(key, true))


func _override_value(key: String) -> bool:
	if key == NEW_KEY:
		return bool(_controller.get_pending_commission().get("reserve", false))
	return bool(_controller.get_plan_values().get(key + "_reserve", false))


func _set_override(key: String, on: bool) -> void:
	if _can_edit():
		if key == NEW_KEY:
			_controller.set_commission_override(on)
		else:
			_controller.set_project_override(key, on)
	_refresh()


func _key_label(key: String) -> String:
	if key == NEW_KEY:
		return str(_controller.get_pending_commission().get("label", "the new project"))
	for p in _controller.get_projects():
		if p["id"] == key:
			return p["label"]
	return key


func _on_pause_pressed(key: String) -> void:
	if not _can_edit():
		return
	_end_edit(false)
	_alloc_notice.erase(key)
	if not _controller.pause_project(key):
		_alloc_notice[key] = "That change was not accepted."
	_refresh()


## Plans a cancellation (asks first). It takes effect only at Seal; until then Keep
## project or Undo withdraws it.
func _on_cancel_pressed(key: String) -> void:
	if not _can_edit():
		return
	_end_edit(true)
	var project := {}
	for p in _controller.get_projects():
		if p["id"] == key:
			project = p
	if project.is_empty():
		return
	_ask("Plan to cancel %s when you seal? Its progress (%d of %d units) will be lost and materials already spent are not returned. Its %s are freed in this plan now. Until you seal, Keep project withdraws it." % [
			project["label"], project["progress"], project["work_units"], _plural(project["planned"]["workers"], "worker")],
		"Plan cancel", _plan_cancel.bind(key))


func _plan_cancel(key: String) -> void:
	if _can_edit():
		_alloc_notice.erase(key)
		if not _controller.cancel_project(key):
			_alloc_notice[key] = "That change was not accepted."
	_refresh()


func _on_restore_pressed(key: String) -> void:
	if not _can_edit():
		return
	_end_edit(false)
	if _controller.restore_project(key):
		_alloc_notice[key] = "Kept. It is paused with 0 workers until you assign workers again (Undo restores the previous workers)."
	else:
		_alloc_notice[key] = "That change was not accepted."
	_refresh()


func _on_restore_protection_pressed() -> void:
	if not _can_edit():
		return
	_controller.restore_default_protection()
	_refresh()


func _on_seal_pressed() -> void:
	if _seal_locked or _controller.is_busy() or not _controller.can_seal() or _tab != Tab.OVERVIEW:
		return
	var token := _displayed_token
	var month: int = _controller.get_baseline().month
	var had_override := _controller.has_override()
	_seal_locked = true
	_seal_button.disabled = true
	if _controller.seal(token):
		_notice = _sealed_notice(month, had_override)
		_start_seal_debounce()
		(_scroll as ScrollScript).stop_inertia("seal")
		_scroll.scroll_vertical = 0
	else:
		_seal_locked = false
		_notice = "Month %d was not advanced." % month
	_refresh()


func _sealed_notice(month: int, had_override: bool) -> String:
	var parts := PackedStringArray(["Month %d sealed and saved." % month])
	var last: Dictionary = _controller.get_last_summary()
	if not last.is_empty():
		parts.append_array(_project_outcomes(last))
	if had_override:
		parts.append("Overrides were reset.")
	parts.append("Now planning month %d." % (month + 1))
	return " ".join(parts)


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
