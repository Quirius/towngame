extends "res://ui/p20_main_ui.gd"
## P21 Church and institutional credibility on the P20 pages
## (docs/P21_CHURCH.md). The look, layout, tabs, Seal, Market, region reveal,
## difficulty, Ambition, card choice and every earlier route are P20's; the
## settlements are the P21 slots (P21MonthController, and the Holy Patronage
## practice in P21PatronageController) and the pages change only where P21
## adds the Church:
##   Overview  a compact Church card, shown only once the Church is founded:
##             status, credibility and ceiling, the Church's own coin, the
##             standing voluntary subsidy (set with its own saved commit; no
##             withdrawal, no control switch), the forecast tithe, subsidy,
##             support and relief of the open month, the transition, and the
##             last month's ledger in Details. The treasury chip and line show
##             the Lord's Coin after the forecast subsidy. The politics metrics
##             add one Church chip when the Church moves anything.
##   Cards     Church faces name their tier and institution type, their effect
##             and their explicit political trade-off; Open Control is marked
##             rare and irreversible and asks a confirmation naming that.
##   Report    the sealed Church month (its ledger, the Lord's closing after
##             the subsidy, charity as political relief, support, credibility);
##             the Chronicle month detail adds the subsidy paid after a month.
##   Holy Patronage  objectives, the suggested card, subsidy and plan before
##             each Seal, Restart challenge on Overview and in the card dialog.
## Menus: Home has Normal (P21), Legacy (the P21 profile), Challenges (Holy
## Patronage first, then the Proving Ground in the P20 scene and every earlier
## challenge in its own scene) and Archive (P20 Normal first in the P20 scene
## with its own saves and profile, then P19 Normal and the earlier
## settlements). The entry-point diagnostic is P20's (all sixteen lines
## unchanged), then the compact P21 Church replay as the seventeenth
## (app/p21_compact_diagnostic.gd, called unchanged, against its reviewed pin).
## Debug adds the same compact replay on request, first on the page, and the
## P17 cards replay between the P16 and P18 ones (P18 extends P16, so the P17
## scene's card never reached this page); each runs only when pressed.
## Compact layout (narrow screens below 800 logical px only; wider screens
## keep the P20 layout untouched): when the seven tab icons cannot stand in
## one column at 46 logical px they stand in two columns, all shown at once
## and each a 48 px square touch target; and whatever still forces a page
## wider than its scroller is reflowed, measured on the rendered page: an
## unwrapped text wraps (never cut), a row of controls wraps onto further
## lines, a grid drops a column and an oversized fixed width shrinks to the
## room. Every control and word stays; leaving the narrow size undoes it.
const P21Controller := preload("res://app/p21_month_controller.gd")
const P21Patronage := preload("res://app/p21_patronage_controller.gd")
const P21Text := preload("res://ui/p21_feedback.gd")
const P21ProfileScript := preload("res://app/p21_profile.gd")
const P21ChurchRules := preload("res://domain/p21_church.gd")
const P21Fixture := preload("res://app/p21_patronage_fixture.gd")
const P20ArchivedUI := preload("res://ui/p20_main_ui.gd")
const P21Compact := preload("res://app/p21_compact_diagnostic.gd")
const P21_SELF_SCENE := "res://ui/p21_main.tscn"
const P20_ENTRY_SCENE := "res://ui/p20_main.tscn"
const P21_ARCHIVE_P20 := ["p20", "Difficulty Normal", "P20 · DIFFICULTY", P20_ENTRY_SCENE, "normal",
	"Your P20 settlement under the P20 rules (difficulty and Ambitions as achievements, no Church), with its own saves, records and Legacy profile, kept exactly as saved. It never adds to the P21 profile.",
	"P20 rules and profile, kept exactly as saved."]
const P21_TIGHT_WIDTH := 800.0
const P21_RAIL_MIN := 46.0
const P21_GRID_TAB := 48.0
const P21_FIT_STEPS := 64

var _p21_card: PanelContainer
var _p21_title: Label
var _p21_credibility_chip: PanelContainer
var _p21_treasury_chip: PanelContainer
var _p21_subsidy_chip: PanelContainer
var _p21_transition_chip: PanelContainer
var _p21_forecast: Label
var _p21_relief: Label
var _p21_subsidy_less
var _p21_subsidy_more
var _p21_subsidy_set
var _p21_subsidy_value: Label
var _p21_subsidy_note: Label
var _p21_last: Label
var _p21_tithe: Label
var _p21_rules: Label
var _p21_draft := -1
var _p21_draft_key := ""
var _p21_notice := ""
var _p21_politics_chip: PanelContainer
var _p21_pat_card: PanelContainer
var _p21_pat_short: Label
var _p21_pat_objectives: Label
var _p21_pat_guide: Label
var _p21_pat_goal: Label
var _p21_pat_end: Label
var _p21_pat_plan
var _p21_pat_subsidy
var _p21_pat_restart
var _p21_nav_grid: GridContainer
var _p21_nav_order: Array = []
## Each compact reflow change, undone in reverse when the screen widens; one
## record (the original value) per control and kind of change.
var _p21_reflowed: Array = []
var _p21_reflow_keys: Dictionary = {}
var _p21_fit_queued := false
var _p21_replay_label: Label
var _p21_replay_run
var _p21_replay_text := "P21 church replay: not run"
var _p21_replay_result: Dictionary = {}
var _p21_p17_replay_label: Label
var _p21_p17_replay_run
var _p21_p17_replay_text := "P17 cards replay: not run"
var _p21_p17_replay_result: Dictionary = {}


func _init() -> void:
	super()
	save_root = P21Controller.P21_ROOT


func _ready() -> void:
	if OS.get_cmdline_user_args().has(COMMAND_ARG):
		# In-memory only. P4-P20 exactly as from the P20 scene (the sixteen
		# lines printed, with their quit code), then the compact P21 Church
		# replay; a P21 failure makes the exit code 1, and nothing here turns
		# an earlier failure into a pass.
		super._ready()
		var church := P21Compact.run()
		print("towngame P21 church replay diagnostic: ", JSON.stringify(P21Compact.summary(church)))
		if not (church.ok and church.complete and church.agree):
			get_tree().quit(1)
		return
	super._ready()


func _self_scene() -> String:
	return P21_SELF_SCENE


func _is_slot_key(key: String) -> bool:
	return P21Controller.P21_KEYS.has(key) or P21Patronage.PATRONAGE_KEYS.has(key)


func _new_legacy_desk(key: String) -> LegacyController:
	if P21Patronage.PATRONAGE_KEYS.has(key):
		return P21Patronage.new(key, save_root, storage_io)
	return P21Controller.new(key, save_root, storage_io)


func _p21c() -> P21Controller:
	return _scenario as P21Controller


func _patronage() -> P21Patronage:
	return _scenario as P21Patronage


func _name_of_slot() -> String:
	var key := _p21c().get_p21_key()
	return str(P21Patronage.PATRONAGE_KEYS.get(key, P21Controller.P21_KEYS.get(key, "Normal")))


## Holy Patronage first, then the Proving Ground in the P20 scene, then every
## earlier challenge in its own scene.
static func p21_challenges() -> Array:
	var out := [P21Text.challenge_entry()]
	for entry in P20ArchivedUI.p20_challenges():
		var copy: Array = (entry as Array).duplicate()
		if (copy[3] as String).is_empty():
			copy[3] = P20_ENTRY_SCENE
		out.append(copy)
	return out


## P20 Normal first (its own scene, saves and profile), then P19 Normal and
## every earlier settlement.
static func p21_archive() -> Array:
	var out := [P21_ARCHIVE_P20.duplicate()]
	for entry in P20ArchivedUI.p20_archive():
		var copy: Array = (entry as Array).duplicate()
		if (copy[3] as String).is_empty():
			copy[3] = P20_ENTRY_SCENE
		out.append(copy)
	return out


# --- Menus ------------------------------------------------------------------------

func _build_home() -> Control:
	var view := _vbox(10, "HomeView")
	var grid := _grid("HomeGrid", NARROW_WIDTH)
	grid.add_child(_menu_card("Home_normal", "Normal", "YOUR SETTLEMENT", "Endless; a Church may be offered from 80 residents. An overthrow earns Legacy Points.",
		"Endless from March 1250 in a starting region drawn once for the run; every building comes from milestone cards. From 80 residents an optional Parish church may be offered: an institution with its own coin, tithes, charity and credibility that backs or opposes you. When you are overthrown, floor(final score / 100) Legacy Points are earned once in your fresh P21 profile; Ambitions and Hard open as achievements.",
		_choose.bind("normal"), "primary", "home"))
	var legacy := _menu_card("Home_legacy", "Legacy", "TALENTS & ACHIEVEMENTS", "Seven talents, your achievements and Ambition tiers.",
		"Spend P21 Legacy Points between settlements on the seven talents you know, and see your achievements and Ambition tiers. The P20 and earlier profiles stay with their settlements in the Archive.",
		_show_legacy.bind("normal"), "normal", "crown")
	grid.add_child(legacy)
	grid.add_child(_menu_card("Home_challenges", "Challenges", "%d CHALLENGES" % p21_challenges().size(), "Every challenge in one list.",
		"Every challenge in one list, from the P21 Holy Patronage and the P20 Proving Ground to Construction.", _show_view.bind(CHALLENGES), "normal", "warn"))
	grid.add_child(_menu_card("Home_archive", "Archive", "EARLIER SETTLEMENTS", "Earlier Normal settlements, kept as saved.",
		"Earlier Normal settlements under their own rules, each kept exactly as saved, from P20 Normal back to the first sandbox.",
		_show_view.bind(ARCHIVE), "normal", "book"))
	view.add_child(grid)
	_home_legacy = _label("", "ChipLabel", "HomeLegacy", true)
	legacy.find_child("Home_legacy_summary", true, false).get_parent().add_child(_home_legacy)
	return view


func _build_challenges() -> Control:
	var view := _vbox(10, "ChallengesView")
	var grid := _grid("ChallengeGrid", NARROW_WIDTH)
	for entry in p21_challenges():
		var handler: Callable = _open_elsewhere.bind(entry[3], entry[4], CHALLENGES)
		if (entry[3] as String).is_empty():
			handler = _choose.bind(entry[4])
		grid.add_child(_menu_card("Challenge_" + entry[0], entry[1], entry[2], entry[7], entry[6], handler, "normal", entry[5]))
	view.add_child(grid)
	return view


func _build_archive() -> Control:
	var view := _vbox(10, "ArchiveView")
	var grid := _grid("ArchiveGrid", NARROW_WIDTH)
	for entry in p21_archive():
		grid.add_child(_menu_card("Archive_" + entry[0], entry[1], entry[2], entry[6], entry[5], _open_elsewhere.bind(entry[3], entry[4], ARCHIVE),
			"normal", "home"))
	view.add_child(grid)
	return view


## The P21 profile's balance on Home (the earlier readers cannot read it).
func _render_menu_view() -> void:
	super._render_menu_view()
	if _view == HOME and _home_legacy != null:
		var profile := P21ProfileScript.new(P21Controller.p21_profile_directory(save_root), "normal", storage_io)
		_set_text(_home_legacy, ("Legacy: %s to spend." % LegacyFeedback.lp(profile.balance())) if profile.reload() else "Legacy cannot be read right now.")


func _choose(key: String) -> void:
	_p21_notice = ""
	_p21_draft = -1
	_p21_draft_key = ""
	super._choose(key)


# --- Building -----------------------------------------------------------------------

func _build_overview() -> Control:
	var page := super._build_overview()
	_p21_card = _card("", "ChurchCard")
	var body := _body(_p21_card)
	var head := _hbox(10, "ChurchHead")
	head.add_child(_icon(P21Text.ICON, ThemeScript.ACCENT, 30, "ChurchIcon"))
	var names := _vbox(2)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.add_child(_kicker("Church", "ChurchKicker"))
	_p21_title = _label("", "SectionLabel", "ChurchTitle", true)
	names.add_child(_p21_title)
	head.add_child(names)
	head.add_child(_details_button("church"))
	body.add_child(head)
	var chips := _flow("ChurchChips")
	_p21_credibility_chip = _chip("ChurchCredibilityChip", "scales", ThemeScript.ACCENT)
	_p21_treasury_chip = _chip("ChurchTreasuryChip", "coin", ThemeScript.RESOURCE_COLORS["coin"])
	_p21_subsidy_chip = _chip("ChurchSubsidyChip", "coin", ThemeScript.RESOURCE_COLORS["coin"])
	_p21_transition_chip = _chip("ChurchTransitionChip", P21Text.CONTROL_ICON, ThemeScript.WARN, "ChipWarnLabel")
	for chip in [_p21_credibility_chip, _p21_treasury_chip, _p21_subsidy_chip, _p21_transition_chip]:
		chips.add_child(chip)
	body.add_child(chips)
	_p21_forecast = _label("", "ValueLabel", "ChurchForecast", true)
	body.add_child(_p21_forecast)
	_p21_relief = _label("", "MutedLabel", "ChurchRelief", true)
	body.add_child(_p21_relief)
	# The voluntary subsidy: - / amount / + and its own saved commit.
	var row := _flow("ChurchSubsidyRow")
	_p21_subsidy_less = _button("-1", "ChurchSubsidyLess", _on_p21_subsidy_step.bind(-1), "quiet", "down")
	row.add_child(_p21_subsidy_less)
	_p21_subsidy_value = _label("", "ValueLabel", "ChurchSubsidyValue", true)
	_p21_subsidy_value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_p21_subsidy_value)
	_p21_subsidy_more = _button("+1", "ChurchSubsidyMore", _on_p21_subsidy_step.bind(1), "quiet", "up")
	row.add_child(_p21_subsidy_more)
	_p21_subsidy_set = _button("Set subsidy", "ChurchSubsidySet", _on_p21_subsidy_set, "normal", "coin")
	row.add_child(_p21_subsidy_set)
	body.add_child(row)
	_p21_subsidy_note = _label("", "MutedLabel", "ChurchSubsidyNote", true)
	body.add_child(_p21_subsidy_note)
	var more := _details_box("church", body)
	_p21_last = _label("", "MutedLabel", "ChurchLast", true)
	more.add_child(_p21_last)
	_p21_tithe = _label("", "MutedLabel", "ChurchTithe", true)
	more.add_child(_p21_tithe)
	_p21_rules = _label("", "MutedLabel", "ChurchRules", true)
	more.add_child(_p21_rules)
	page.add_child(_p21_card)
	page.move_child(_p21_card, mini(_p18_cards_card.get_index() + 1, page.get_child_count() - 1))
	_p21_card.visible = false
	# Holy Patronage: goal, practice controls first, objectives and guidance.
	_p21_pat_card = _card("", "PatronageCard")
	var pb := _body(_p21_pat_card)
	var pat_head := _hbox(10)
	pat_head.add_child(_icon(P21Text.ICON, ThemeScript.ACCENT, 26))
	pat_head.add_child(_kicker(P21Text.kicker(), "PatronageKicker"))
	pb.add_child(pat_head)
	_p21_pat_short = _label("", "SectionLabel", "PatronageProgress", true)
	pb.add_child(_p21_pat_short)
	var actions := _flow("PatronageActions")
	_p21_pat_plan = _button("Prepare suggested plan", "PatronageSuggestedPlan", _on_p21_pat_plan, "normal", "check")
	actions.add_child(_p21_pat_plan)
	_p21_pat_subsidy = _button("Set suggested subsidy", "PatronageSubsidy", _on_p21_pat_subsidy, "normal", "coin")
	actions.add_child(_p21_pat_subsidy)
	_p21_pat_restart = _button("Restart challenge", "PatronageRestart", _ask_restart, "normal", "back")
	actions.add_child(_p21_pat_restart)
	pb.add_child(actions)
	_p21_pat_end = _label("", "WarnLabel", "PatronageEnd", true)
	pb.add_child(_p21_pat_end)
	_p21_pat_guide = _label("", "ValueLabel", "PatronageGuide", true)
	pb.add_child(_p21_pat_guide)
	_p21_pat_objectives = _label("", "ValueLabel", "PatronageObjectives", true)
	pb.add_child(_p21_pat_objectives)
	_p21_pat_goal = _label("", "MutedLabel", "PatronageGoal", true)
	pb.add_child(_p21_pat_goal)
	page.add_child(_p21_pat_card)
	page.move_child(_p21_pat_card, 0)
	_p21_pat_card.visible = false
	return page


func _build() -> void:
	super._build()
	# One Church chip next to the exact Unrest and Legitimacy chips.
	_p21_politics_chip = _chip("ChurchPoliticsChip", P21Text.ICON, ThemeScript.ACCENT)
	var metrics := find_child("PoliticsMetrics", true, false)
	if metrics != null:
		metrics.add_child(_p21_politics_chip)
	if _scroll != null:
		_scroll.resized.connect(_p21_queue_fit)


func _p21_tight() -> bool:
	return is_inside_tree() and _ui_scale > 0.0 and get_viewport_rect().size.x / _ui_scale < P21_TIGHT_WIDTH


func _apply_layout() -> void:
	var tight := _p21_tight()
	if not tight:
		_p21_unfit()
	super._apply_layout()
	if _p21_subsidy_set == null:
		return
	_p21_fit_nav(tight)
	if tight:
		# The inherited column fit measured the rail before it took its
		# compact shape; measure again, then reflow what still overflows.
		_fit_layout()
		_p21_queue_fit()
	for button in [_p21_subsidy_less, _p21_subsidy_more]:
		button.custom_minimum_size = Vector2(_px(56), _px(ThemeScript.TOUCH_TARGET))
	for button in [_p21_subsidy_set, _p21_pat_plan, _p21_pat_subsidy, _p21_pat_restart]:
		button.custom_minimum_size = Vector2(_px(112 if tight else 150), _px(ThemeScript.TOUCH_TARGET))
	_set_button_text(_p21_subsidy_set, "Set" if tight else "Set subsidy")
	_set_button_text(_p21_pat_plan, "Suggested plan" if tight else "Prepare suggested plan")
	_set_button_text(_p21_pat_subsidy, ("Subsidy %d" % P21Fixture.SUGGESTED_SUBSIDY) if tight else "Set suggested subsidy")
	_set_button_text(_p21_pat_restart, "Restart" if tight else "Restart challenge")
	for button in [_p21_replay_run, _p21_p17_replay_run]:
		if button != null:
			button.custom_minimum_size = Vector2(_px(112 if tight else 150), _px(ThemeScript.TOUCH_TARGET))


# --- Compact layout -----------------------------------------------------------------

## The P18 compact rail (icons in CompactNavScroll) in two columns when its
## one column cannot keep every tab at 46 logical px in the height the body
## really has; otherwise, and on every wider screen, the inherited rail.
func _p21_fit_nav(tight: bool) -> void:
	if _nav_rail == null or _margin == null:
		return
	var wanted := tight and _p18_nav_scroll != null and _p21_rail_short()
	if wanted and _p21_nav_grid == null:
		_p21_nav_order = _nav_rail.get_children()
		_p21_nav_grid = GridContainer.new()
		_p21_nav_grid.name = "CompactNavGrid"
		_p21_nav_grid.columns = 2
		_nav_rail.add_child(_p21_nav_grid)
		_nav_rail.move_child(_p21_nav_grid, 0)
		for child in _p21_nav_order:
			if _nav_buttons.has(child):
				child.reparent(_p21_nav_grid, false)
	elif not wanted and _p21_nav_grid != null:
		for child in _p21_nav_order:
			if is_instance_valid(child) and child.get_parent() == _p21_nav_grid:
				child.reparent(_nav_rail, false)
		for i in _p21_nav_order.size():
			if is_instance_valid(_p21_nav_order[i]) and _p21_nav_order[i].get_parent() == _nav_rail:
				_nav_rail.move_child(_p21_nav_order[i], i)
		_nav_rail.remove_child(_p21_nav_grid)
		_p21_nav_grid.queue_free()
		_p21_nav_grid = null
		_p21_nav_order = []
	if _p21_nav_grid == null:
		return
	var gap := int(_px(2))
	_p21_nav_grid.add_theme_constant_override("h_separation", gap)
	_p21_nav_grid.add_theme_constant_override("v_separation", gap)
	for button in _nav_buttons:
		button.custom_minimum_size = Vector2(_px(P21_GRID_TAB), _px(P21_GRID_TAB))


## Whether one column of the tabs at 46 logical px (with the spacer before
## Debug, one more separation) is taller than the body: the screen less the
## margins and everything else in the column, as measured.
func _p21_rail_short() -> bool:
	var body := _p18_nav_scroll.get_parent() as Control
	if body == null or not (body.get_parent() is Control):
		return false
	var column := body.get_parent() as Control
	var margins := float(_margin.get_theme_constant("margin_top") + _margin.get_theme_constant("margin_bottom"))
	var others := column.get_combined_minimum_size().y - body.get_combined_minimum_size().y
	var room := size.y - margins - others
	var count := _nav_buttons.size()
	return count * _px(P21_RAIL_MIN) + count * float(_nav_rail.get_theme_constant("separation")) > room + 0.5


## The page width the inherited column fit measures, with the compact rail's
## scroller (not the rail inside it) beside the page.
func _content_width() -> float:
	if _p18_nav_scroll == null or _margin == null or _nav_rail == null:
		return super._content_width()
	var margins := float(_margin.get_theme_constant("margin_left") + _margin.get_theme_constant("margin_right"))
	var body := _p18_nav_scroll.get_parent() as Control
	var gap := float(body.get_theme_constant("separation")) if body != null else 0.0
	var rail := maxf(_p18_nav_scroll.get_combined_minimum_size().x, _nav_rail.get_combined_minimum_size().x)
	return size.x - margins - rail - gap - _px(16.0)


func _p21_queue_fit() -> void:
	if _p21_fit_queued:
		return
	_p21_fit_queued = true
	_p21_fit_pages.call_deferred()


## Narrow screens only: until the shown page fits its scroller (less its
## vertical bar), the one control that sets the overflowing width is
## reflowed, one step at a time, measured on the rendered page.
func _p21_fit_pages() -> void:
	_p21_fit_queued = false
	if _scroll == null or not is_inside_tree() or not _p21_tight():
		return
	_p21_reflowed = _p21_reflowed.filter(func(r: Dictionary) -> bool: return is_instance_valid(r["node"]))
	_p21_reflow_keys.clear()
	for r in _p21_reflowed:
		_p21_reflow_keys[_p21_reflow_key(r["node"], str(r["kind"]))] = true
	var pages := _scroll.get_child(0) as Control
	var bar := _scroll.get_v_scroll_bar()
	var room := _scroll.size.x - (bar.size.x if bar != null and bar.visible else 0.0)
	# Before the first layout the scroller has no width yet; its resize refits.
	if pages == null or room < _px(160.0):
		return
	for step in P21_FIT_STEPS:
		if pages.get_combined_minimum_size().x <= room + 0.5:
			return
		if not _p21_fit_step(pages, room):
			return


## One reflow below node, which has room logical-scaled px: down the widest
## visible child (the one that sets a panel's or column's width), to the
## row, grid, text or fixed width that overflows.
func _p21_fit_step(node: Control, room: float) -> bool:
	var width := node.get_combined_minimum_size().x
	if width <= room + 0.5:
		return false
	if node.custom_minimum_size.x > room + 0.5:
		return _p21_shrink(node, room)
	if node is Label:
		return _p21_wrap(node as Label, room)
	# Chronicle uses a hand-drawn touch button with a one-line natural width.
	# Retain the complete text at the same touch height by reducing the font
	# only for an overflowing timeline row; never below the compact 16px size.
	if str(node.name).begins_with("TimelineRow_") and "font_size" in node:
		var f := int(node.get("font_size"))
		if f > 16:
			_p21_record({"kind": "timeline_font", "node": node, "font_size": f})
			node.set("font_size", f - 1)
			node.update_minimum_size()
			node.queue_redraw()
			return true
	if not (node is Container):
		return false
	var kids: Array[Control] = []
	for child in node.get_children():
		var control := child as Control
		if control != null and control.visible and not control.is_set_as_top_level():
			kids.append(control)
	if kids.is_empty():
		return false
	var widest: Control = kids[0]
	for control in kids:
		if control.get_combined_minimum_size().x > widest.get_combined_minimum_size().x:
			widest = control
	var inner := widest.get_combined_minimum_size().x
	var grid := node as GridContainer
	if kids.size() > 1 and grid != null and grid.columns > 1:
		_p21_record({"kind": "columns", "node": grid, "columns": grid.columns})
		grid.columns = grid.columns - 1
		return true
	if kids.size() > 1 and node is HBoxContainer:
		if inner <= room + 0.5 and _p21_wrap_row(node as HBoxContainer, room):
			return true
		if widest is Label and (widest as Label).autowrap_mode == TextServer.AUTOWRAP_OFF:
			return _p21_wrap(widest as Label, room)
		return _p21_fit_step(widest, room)
	# Panels, margins, columns and flows: their widest child plus padding.
	return _p21_fit_step(widest, room - maxf(0.0, width - inner))


func _p21_reflow_key(node: Object, kind: String) -> String:
	return "%d:%s" % [node.get_instance_id(), kind]


## Keeps the first (original) value of a control's change only.
func _p21_record(entry: Dictionary) -> void:
	var key := _p21_reflow_key(entry["node"], str(entry["kind"]))
	if _p21_reflow_keys.has(key):
		return
	_p21_reflow_keys[key] = true
	_p21_reflowed.append(entry)


func _p21_shrink(node: Control, room: float) -> bool:
	_p21_record({"kind": "min", "node": node, "x": node.custom_minimum_size.x})
	node.custom_minimum_size.x = floorf(room)
	return true


## An unwrapped text wraps instead (its words are kept, never cut), keeping
## up to half the room so it never collapses to a narrow column.
func _p21_wrap(label: Label, room: float) -> bool:
	if label.autowrap_mode != TextServer.AUTOWRAP_OFF:
		return false
	var natural := label.get_combined_minimum_size().x
	_p21_record({"kind": "wrap", "node": label, "autowrap": label.autowrap_mode, "flags": label.size_flags_horizontal, "x": label.custom_minimum_size.x})
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.custom_minimum_size.x = floorf(minf(natural, room * 0.5))
	return true


## A row whose parts each fit but not side by side: the same parts, in the
## same order and with the same names, in a flow inside the row, so they
## continue on the next line. A chip keeps its icon and text as they are
## (its text wraps instead).
func _p21_wrap_row(row: HBoxContainer, room: float) -> bool:
	var parent := row.get_parent() as Control
	if row.has_meta("p21_flow") or (parent is PanelContainer and String(parent.theme_type_variation) == "ChipPanel"):
		return false
	var flow := HFlowContainer.new()
	flow.name = "P21RowWrap"
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.add_theme_constant_override("h_separation", row.get_theme_constant("separation"))
	flow.add_theme_constant_override("v_separation", int(_px(6)))
	var kids := row.get_children()
	row.add_child(flow)
	for child in kids:
		child.reparent(flow, false)
	row.set_meta("p21_flow", flow)
	_p21_record({"kind": "row", "node": row, "flow": flow})
	var half := floorf(room * 0.5)
	for child in kids:
		var label := child as Label
		if label != null and label.autowrap_mode != TextServer.AUTOWRAP_OFF and label.custom_minimum_size.x < half:
			_p21_record({"kind": "min", "node": label, "x": label.custom_minimum_size.x})
			label.custom_minimum_size.x = half
	return true


## Undoes every compact reflow, newest first (leaving the narrow size).
func _p21_unfit() -> void:
	for i in range(_p21_reflowed.size() - 1, -1, -1):
		var r: Dictionary = _p21_reflowed[i]
		if not is_instance_valid(r["node"]):
			continue
		var node: Control = r["node"]
		match str(r["kind"]):
			"timeline_font":
				node.set("font_size", int(r["font_size"]))
				node.update_minimum_size()
				node.queue_redraw()
			"min":
				node.custom_minimum_size.x = float(r["x"])
			"wrap":
				var label := node as Label
				label.autowrap_mode = r["autowrap"]
				label.size_flags_horizontal = r["flags"]
				label.custom_minimum_size.x = float(r["x"])
			"columns":
				(node as GridContainer).columns = int(r["columns"])
			"row":
				var flow: Node = r["flow"]
				if is_instance_valid(flow):
					for child in flow.get_children():
						child.reparent(node, false)
					node.remove_child(flow)
					flow.queue_free()
				node.remove_meta("p21_flow")
	_p21_reflowed.clear()
	_p21_reflow_keys.clear()


# --- Rendering --------------------------------------------------------------------

## Every render can lengthen a text: the shown page is measured again after it.
func _refresh() -> void:
	super._refresh()
	if _p21_tight():
		_p21_fit_pages()

func _render_p18() -> void:
	super._render_p18()
	_render_p21()


func _render_p21() -> void:
	if _scenario == null or _p21_card == null:
		return
	var controller := _p21c()
	if controller.get_church_outcome().is_empty():
		# The subsidy line lasts until the next commit (or a reopen).
		_p21_notice = ""
	_render_p21_church(controller)
	_render_p21_patronage(controller)
	_apply_details()


func _render_p21_church(controller: P21Controller) -> void:
	var view := controller.get_church_view()
	var shown := not view.is_empty() and controller.has_church() and not controller.is_terminal()
	_p21_card.visible = shown
	if not shown:
		return
	_set_text(_p21_title, P21Text.title(view))
	_set_chip(_p21_credibility_chip, "scales", ThemeScript.ACCENT, P21Text.credibility_chip(view))
	_set_chip(_p21_treasury_chip, "coin", ThemeScript.RESOURCE_COLORS["coin"], P21Text.treasury_chip(view))
	_set_chip(_p21_subsidy_chip, "coin", ThemeScript.RESOURCE_COLORS["coin"], P21Text.subsidy_chip(view), "ChipLabel" if int(view["subsidy"]) > 0 else "ChipMutedLabel")
	_set_chip(_p21_transition_chip, P21Text.CONTROL_ICON, ThemeScript.WARN, P21Text.transition_chip(view), "ChipWarnLabel")
	var forecast := P21Text.forecast_line(view)
	_set_text(_p21_forecast, forecast)
	_p21_forecast.visible = not forecast.is_empty()
	var relief := P21Text.relief_line(view)
	_set_text(_p21_relief, relief)
	_p21_relief.visible = not relief.is_empty()
	# The draft follows the saved subsidy until the player steps it.
	var key := JSON.stringify(view.get("token", {}), "", true)
	if key != _p21_draft_key or _p21_draft < 0:
		_p21_draft = int(view["subsidy"])
		_p21_draft_key = key
	var blocker := str(view.get("blocker", ""))
	_set_text(_p21_subsidy_value, "Subsidy %d of %d Coin a month" % [_p21_draft, int(view["subsidy_max"])])
	_p21_subsidy_less.disabled = not blocker.is_empty() or _p21_draft <= 0
	_p21_subsidy_more.disabled = not blocker.is_empty() or _p21_draft >= int(view["subsidy_max"])
	var set_reason := controller.subsidy_blocker(_p21_draft) if _p21_draft != int(view["subsidy"]) else ""
	_p21_subsidy_set.disabled = not blocker.is_empty() or _p21_draft == int(view["subsidy"]) or not set_reason.is_empty()
	var note := _p21_notice if not _p21_notice.is_empty() else (blocker if not blocker.is_empty() else set_reason)
	_set_text(_p21_subsidy_note, note)
	_p21_subsidy_note.visible = not note.is_empty()
	_set_variation(_p21_subsidy_note, "GainLabel" if note == _p21_notice and not _p21_notice.is_empty() else "MutedLabel")
	_set_text(_p21_last, P21Text.last_line(view))
	var tithe := P21Text.tithe_line(view.get("last", {}))
	_set_text(_p21_tithe, tithe)
	_p21_tithe.visible = not tithe.is_empty()
	_set_text(_p21_rules, "\n".join(P21Text.rules_lines(view)))


func _render_p21_patronage(controller: P21Controller) -> void:
	var p := controller as P21Patronage
	var view: Dictionary = p.get_patronage_view() if p != null else {}
	_p21_pat_card.visible = not view.is_empty()
	if view.is_empty():
		return
	var status := str(view["status"])
	_set_text(_p21_pat_short, P21Text.short(view))
	_set_text(_p21_pat_objectives, P21Text.objectives(view))
	var guide := P21Text.guide(view)
	_set_text(_p21_pat_guide, guide)
	_p21_pat_guide.visible = not guide.is_empty()
	_set_variation(_p21_pat_guide, "ValueLabel" if bool(view["on_route"]) else "WarnLabel")
	_set_text(_p21_pat_goal, P21Text.goal(view))
	_p21_pat_plan.disabled = not bool(view["plan"]) or not controller.can_seal()
	var subsidy: Dictionary = view["subsidy"]
	_p21_pat_subsidy.visible = bool(view["founded"])
	_p21_pat_subsidy.disabled = status != "active" or int(subsidy["current"]) == int(subsidy["suggested"]) or not str(subsidy["blocker"]).is_empty()
	_p21_pat_restart.disabled = not p.can_restart_challenge()
	var end := P21Text.end_line(view)
	_set_text(_p21_pat_end, end)
	_p21_pat_end.visible = not end.is_empty()
	_set_variation(_p21_pat_end, "GainLabel" if status == "complete" else "WarnLabel")


## The Lord's treasury after the forecast subsidy (the month record's closing
## is before it).
func _render_economy(ov: Dictionary, baseline: StateScript) -> void:
	super._render_economy(ov, baseline)
	if _treasury_card == null or _scenario == null or not _treasury_card.visible:
		return
	var controller := _p21c()
	if not controller.has_church():
		return
	var t := controller.get_treasury_view()
	if not t.get("forecast", false):
		return
	var f: Dictionary = controller.get_church_view().get("forecast", {})
	var closing := int(t["treasury"]["closing"])
	var chip := P21Text.treasury_chip_after(int(t["coin"]), closing, f)
	if not chip.is_empty():
		var negative: bool = int(t["coin"]) < 0 or bool(t["treasury"]["indebted"])
		_set_chip(_treasury_chip, "coin", _color_of("coin"), chip, "ChipWarnLabel" if negative else "ChipLabel")
	var note := P21Text.treasury_note(closing, f)
	if not note.is_empty():
		_set_text(_treasury_line, (_treasury_line.text + " " if not _treasury_line.text.is_empty() else "") + note)


## The Church's forecast effect next to the exact Unrest and Legitimacy chips
## (already included in them).
func _render_politics() -> void:
	super._render_politics()
	if _p21_politics_chip == null:
		return
	var month: Dictionary = _political().get_political_forecast() if _scenario != null and _politics_card.visible else {}
	_set_chip(_p21_politics_chip, P21Text.ICON, ThemeScript.ACCENT, P21Text.politics_chip(month.get("church", {})))


func _render_seal(planning: bool, busy: bool, baseline: StateScript, ov: Dictionary, pending: Dictionary) -> void:
	super._render_seal(planning, busy, baseline, ov, pending)
	var p := _patronage()
	if p == null:
		return
	var view := p.get_patronage_view()
	var status := str(view.get("status", ""))
	if status == "unprepared":
		_seal_button.disabled = true
		_set_text(_seal_hint, P21Text.short(view))
	elif status == "complete" or status == "overthrown":
		_seal_button.disabled = true
		_set_text(_seal_hint, P21Text.end_line(view))


## Church faces: tier and institution type, the effect and its political
## trade-off; Open Control rare and irreversible. In Holy Patronage the
## suggested card and Restart challenge.
func _render_card_modal(controller: P18Controller) -> void:
	super._render_card_modal(controller)
	if not _p18_overlay.visible:
		return
	var faces: Array = _p18_offer.get("cards", [])
	var p := controller as P21Patronage
	var view: Dictionary = p.get_patronage_view() if p != null else {}
	var route_card := ""
	if not view.is_empty():
		_p18_card_restart.visible = true
		_p18_card_restart.disabled = not p.can_restart_challenge()
		var text := P21Text.card_guide(view)
		_set_text(_p18_card_guide, text)
		_p18_card_guide.visible = not text.is_empty()
		var next: Dictionary = view.get("next", {})
		_set_variation(_p18_card_guide, "GainLabel" if bool(next.get("in_hand", false)) else "WarnLabel")
		if bool(next.get("in_hand", false)):
			route_card = str(next["card"])
	for i in mini(faces.size(), _p18_faces.size()):
		var face: Dictionary = faces[i]
		var ui: Dictionary = _p18_faces[i]
		if bool(face.get("church", false)):
			var irreversible := bool(face.get("irreversible", false))
			var color: Color = ThemeScript.WARN if irreversible else P18Text.tier_color(str(face["tier"]))
			(ui["style"] as StyleBoxFlat).border_color = color
			_set_text(ui["tier"], P21Text.face_tier(face))
			(ui["tier"] as Label).add_theme_color_override("font_color", color)
			ui["icon"].set_icon(P21Text.CONTROL_ICON if irreversible else P21Text.ICON, color)
			_set_text(ui["kind"], P21Text.face_kind(face))
			_set_text(ui["text"], P21Text.face_text(face))
			_set_button_text(ui["choose"], "Take control" if irreversible else "Choose " + str(face["label"]))
		if not route_card.is_empty() and str(face["id"]) == route_card:
			var kind: Label = ui["kind"]
			_set_text(kind, kind.text + "\n" + P18Text.guide_face_note())


## A Church card asks with its trade-off (Open Control: irreversible).
func _on_card_choose(i: int) -> void:
	if _scenario == null or not _card_modal_open() or _overlay.visible or _report_open():
		return
	var faces: Array = _p18_offer.get("cards", [])
	if i >= faces.size() or not str(_p18_offer.get("blocker", "")).is_empty():
		return
	var face: Dictionary = faces[i]
	if not bool(face.get("church", false)):
		super._on_card_choose(i)
		return
	_ask(P21Text.choose_question(face), P21Text.choose_ok(face), _confirm_card.bind(_p18c(), _p18_offer["token"], str(face["id"]), str(face["label"]),
		str(face["text"])))


func _on_card_restart() -> void:
	if _scenario != null and _card_modal_open() and _patronage() != null:
		_ask_restart()
		return
	super._on_card_restart()


# --- Subsidy and practice actions ------------------------------------------------------------

func _on_p21_subsidy_step(delta: int) -> void:
	if _scenario == null or _overlay.visible or _report_open():
		return
	var view := _p21c().get_church_view()
	if view.is_empty() or not str(view.get("blocker", "")).is_empty():
		return
	_p21_draft = clampi(_p21_draft + delta, 0, int(view["subsidy_max"]))
	_p21_notice = ""
	_refresh()


## Saves the standing subsidy (its own generation; shown once saved).
func _on_p21_subsidy_set() -> void:
	if _scenario == null or _overlay.visible or _report_open():
		return
	var controller := _p21c()
	var view := controller.get_church_view()
	if view.is_empty() or _p21_draft == int(view["subsidy"]):
		return
	_p21_set_subsidy(controller, view.get("token", {}), _p21_draft)


func _p21_set_subsidy(controller: P21Controller, token: Dictionary, amount: int) -> void:
	if controller.set_church_subsidy(token, amount):
		_p21_notice = "Subsidy saved: %d Coin a month, paid at each Seal your closing treasury covers." % amount if amount > 0 else "Subsidy stopped."
		var carry := _carry_line(controller.get_plan_carry())
		if not carry.is_empty():
			_p21_notice += " " + carry
	else:
		_p21_notice = ""
		_notice = "The subsidy was not saved: " + "; ".join(PackedStringArray(controller.get_church_errors()))
	_p21_draft = -1
	_refresh()


func _on_p21_pat_plan() -> void:
	var p := _patronage()
	if p == null:
		return
	if p.apply_patronage_suggestion():
		_notice = "Suggested practice plan ready. Review it and Seal when ready."
	else:
		_notice = "Suggested practice plan could not be applied. Review your plan manually."
	_refresh()


func _on_p21_pat_subsidy() -> void:
	var p := _patronage()
	if p == null or _overlay.visible or _report_open():
		return
	_p21_set_subsidy(p, p.get_church_view().get("token", {}), P21Fixture.SUGGESTED_SUBSIDY)


# --- Runs, Chronicle and report --------------------------------------------------

func _ask_restart() -> void:
	var p := _patronage()
	if p == null:
		super._ask_restart()
		return
	if _scenario.get_phase() != ControllerScript.Phase.READY or _overlay.visible or _report_open():
		return
	if p.can_restart_challenge():
		_ask(P21Text.restart_question(), "Restart challenge", _restart_challenge.bind(p, p.get_seal_token()))


func _ask_new_run() -> void:
	var p := _patronage()
	if p != null and p.is_terminal() and p.get_phase() == ControllerScript.Phase.READY and not _overlay.visible and not _report_open():
		_ask(P21Text.again_question(), "Try again", _new_run.bind(p, p.get_seal_token(), false))
		return
	super._ask_new_run()


func _restart_challenge(selected: LegacyController, token: int) -> void:
	_p21_notice = ""
	_p21_draft = -1
	super._restart_challenge(selected, token)


func _new_run(selected: ChronicleController, token: int, abandon: bool) -> void:
	_p21_notice = ""
	_p21_draft = -1
	super._new_run(selected, token, abandon)


func _render_run_end() -> void:
	super._render_run_end()
	var p := _patronage()
	if p == null or not p.is_terminal():
		return
	_set_text(_end_reason, P21Text.end_line(p.get_patronage_view()))
	_set_text(_end_record, P21Text.practice_record_line())
	_set_variation(_end_record, "ValueLabel")


func _render_chronicle_objective(baseline: StateScript) -> void:
	super._render_chronicle_objective(baseline)
	var p := _patronage()
	if p == null or baseline == null or p.get_run().is_empty():
		return
	var view := p.get_patronage_view()
	_title.text = "%s · run %d  ·  PRACTICE" % [_name_of_slot(), int(view.get("serial", 0))]
	if str(view.get("status", "")) == "complete":
		_title.text += "  ·  Complete"
	_objective.text = P21Text.goal(view)
	_set_text(_objective_short, P21Text.short(view))


## P20's report plus the sealed Church month.
func _fill_report(model: Dictionary) -> void:
	super._fill_report(model)
	var rows := P21Text.report_rows(_scenario.get_last_outcome().get("church", {}))
	if rows.is_empty():
		return
	var card := _report_card("Church", "ReportChurch", P21Text.ICON)
	for row in rows:
		_report_row(_body(card), "ReportChurchRow_" + str(row[0]), row[1], _tone(row[2]), row[3])


## The Chronicle month's Coin is before the subsidy; the subsidy paid after
## it is the difference to the next month's opening (no card or decision
## moves Coin between Seals).
func _render_detail(rows: Array) -> void:
	super._render_detail(rows)
	if _scenario == null or _expanded < 0 or _expanded >= rows.size() or not _timeline_buttons.has(_expanded) or not _p21c().has_church():
		return
	var month: Dictionary = rows[_expanded]
	var closing := int(month["stocks_after"]["coin"])
	var opened: int = int(rows[_expanded + 1]["stocks_before"]["coin"]) if _expanded + 1 < rows.size() else int(_p21c().get_church_view()["lord_coin"])
	var paid := closing - opened
	if paid <= 0 or paid > P21ChurchRules.SUBSIDY_MAX:
		return
	_report_row(_timeline_detail, "TimelineDetail_church_subsidy", "coin", ThemeScript.MUTED, P21Text.detail_subsidy_row(paid, closing))
	_make_passive(_timeline_detail)


## Debug: the compact P21 replay first (the newest, above the long older
## diagnostics) and the P17 cards replay back between the P16 and P18 ones;
## the button above its status, so a narrow page wraps the status, never the
## button. Every inherited replay card stays where it was.
func _build_debug() -> Control:
	var page := super._build_debug()
	var card := _card("P21 church replay", "P21ReplayCard")
	var body := _body(card)
	_p21_replay_run = _button("Run P21 church replay", "P21ReplayRun", _on_p21_replay_pressed, "normal")
	_p21_replay_run.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	body.add_child(_p21_replay_run)
	_p21_replay_label = _label(_p21_replay_text, "DebugLabel", "P21ReplayStatus", true)
	body.add_child(_p21_replay_label)
	body.add_child(_label("In-memory compact P21 replay: the Holy Patronage route from its packaged checkpoint with the guided cards and subsidy, the irreversible Open Control and its transition, then the secured Seals, every generation reopened through the P21 codec and every Church month's ledger checked, run twice; it never opens a save, record or profile. The full P21 replay runs only in its own process.",
		"DebugLabel", "P21ReplayNote", true))
	page.add_child(card)
	page.move_child(card, 0)
	var older := _card("P17 cards replay", "P17ReplayCard")
	var older_body := _body(older)
	_p21_p17_replay_run = _button("Run P17 cards replay", "P17ReplayRun", _on_p21_p17_replay_pressed, "normal")
	_p21_p17_replay_run.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	older_body.add_child(_p21_p17_replay_run)
	_p21_p17_replay_label = _label(_p21_p17_replay_text, "DebugLabel", "P17ReplayStatus", true)
	older_body.add_child(_p21_p17_replay_label)
	older_body.add_child(_label("In-memory P17 replay: %d months of P17 Normal run 1 and the %d-month Charter Year route by a fixed card policy over the default plans, every card commit and sampled Seals round-tripped through the codec, run twice; it never opens a save." % [
		P17Replay.NORMAL_MONTHS, P17Replay.CHARTER_MONTHS], "DebugLabel", "P17ReplayNote", true))
	page.add_child(older)
	var later := page.find_child("P18ReplayCard", false, false) as Control
	page.move_child(older, later.get_index() if later != null else page.get_child_count() - 1)
	return page


func get_p21_replay_result() -> Dictionary:
	return _p21_replay_result


func get_p17_replay_result() -> Dictionary:
	return _p21_p17_replay_result


## Runs the compact P21 replay once; only its own status line is updated (no
## page refresh), and a second press while it runs is ignored.
func _on_p21_replay_pressed() -> void:
	if _p21_replay_run == null or _p21_replay_run.disabled:
		return
	_p21_replay_run.disabled = true
	_p21_replay_text = "P21 church replay: running"
	_set_text(_p21_replay_label, _p21_replay_text)
	await get_tree().process_frame
	_p21_replay_result = P21Compact.run()
	_p21_replay_text = P21Compact.format_status(_p21_replay_result)
	_set_text(_p21_replay_label, _p21_replay_text)
	_p21_replay_run.disabled = false


## The P17 cards replay the same way (app/p17_replay_diagnostic.gd unchanged).
func _on_p21_p17_replay_pressed() -> void:
	if _p21_p17_replay_run == null or _p21_p17_replay_run.disabled:
		return
	_p21_p17_replay_run.disabled = true
	_p21_p17_replay_text = "P17 cards replay: running"
	_set_text(_p21_p17_replay_label, _p21_p17_replay_text)
	await get_tree().process_frame
	_p21_p17_replay_result = P17Replay.run()
	_p21_p17_replay_text = P17Replay.format_status(_p21_p17_replay_result)
	_set_text(_p21_p17_replay_label, _p21_p17_replay_text)
	_p21_p17_replay_run.disabled = false


func _render_debug(baseline: StateScript) -> void:
	super._render_debug(baseline)
	if _p21_replay_label != null:
		_set_text(_p21_replay_label, _p21_replay_text)
	if _p21_p17_replay_label != null:
		_set_text(_p21_p17_replay_label, _p21_p17_replay_text)
	if _scenario == null:
		return
	var view := _p21c().get_church_view()
	_set_text(_save_label, _save_label.text + "\np21 church: " + JSON.stringify(view, "", true))
