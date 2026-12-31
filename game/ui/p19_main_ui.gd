extends "res://ui/p18_main_ui.gd"
## P19 Ambitions on the P18 Milestone Cards pages (docs/P19_AMBITIONS.md).
## The look, layout, tabs, Seal, Market, region reveal, card choice, Town page
## and every earlier route are P18's; the settlements are the P19 slots
## (P19MonthController) and the pages change only where P19 adds the
## Ambition:
##   Ambition  after the region reveal's Begin and before the first card, one
##             full-screen choice of four goals (the unlocked tiers with their
##             exact targets and rewards, the trade-off, a short hint of the
##             revealed region) and an explicit No Ambition; each choice asks
##             first and is saved (P19MonthController.choose_ambition /
##             decline_ambition, named by its token) before it is shown.
##             Inspect town hides it; the Seal and the cards stay off until
##             the Ambition is decided.
##   Overview  an Ambition card (the goal, its exact target, the derived
##             progress, Secured once complete) and, in the Ambition Trial,
##             its goal, the suggested plan (tuned to the recommended goal
##             only) and Restart challenge.
##   Chronicle the Ambition's counted months and its completion.
##   Report    the sealed month's Ambition progress.
##   Run end   floor(score / 100) plus the Ambition reward, read from the saved
##             award (shown once it is saved; practice shows none).
##   Legacy    the P18 talents plus the open Ambition tiers of the P19 profile.
## Menus: Home has Normal (P19), Legacy (the P19 profile), Challenges (the
## Ambition Trial first, then the Guild Charter in the P18 scene and every
## earlier challenge in its own scene) and Archive (P18 Normal first in the
## P18 scene with its own saves and profile, then P17 Normal and the earlier
## settlements).
const P19Controller := preload("res://app/p19_month_controller.gd")
const P19Text := preload("res://ui/p19_feedback.gd")
const P19ProfileScript := preload("res://app/p19_profile.gd")
const P19Ambitions := preload("res://domain/p19_ambitions.gd")
const P18ArchivedUI := preload("res://ui/p18_main_ui.gd")
const P19Replay := preload("res://app/p19_replay_diagnostic.gd")
const P19_SELF_SCENE := "res://ui/p19_main.tscn"
const P18_ENTRY_SCENE := "res://ui/p18_main.tscn"
## [id, title, badge, scene ("" = this scene), slot key, icon, description, one-line summary].
const P19_TRIAL_CHALLENGE := ["ambition_trial", "Ambition Trial", "P19 · AMBITIONS", "", "ambition_trial", "laurel",
	"A fixed region and the same hands every attempt. After the region reveal choose one Tier I Ambition and complete it before the deadline. The optional suggested plan and suggested cards are tuned to Thriving population I. Practice only: no Legacy Points, records or tier unlocks.",
	"Choose and complete a Tier I Ambition (practice)."]
const P19_ARCHIVE_P18 := ["p18", "Specialization Normal", "P18 · SPECIALIZATION", P18_ENTRY_SCENE, "normal",
	"Your P18 settlement under the P18 rules (milestone cards and specializations, no Ambition), with its own saves, records and Legacy profile, kept exactly as saved. It never adds to the P19 profile.",
	"P18 rules and profile, kept exactly as saved."]

var _p19_card: PanelContainer
var _p19_card_title: Label
var _p19_card_target: Label
var _p19_card_progress: Label
var _p19_card_bar
var _p19_card_secured: Label
var _p19_card_waiting: Label
var _p19_card_result: Label
var _p19_card_reward: Label
var _p19_card_tradeoff: Label
var _p19_open
var _p19_trial_card: PanelContainer
var _p19_trial_short: Label
var _p19_trial_end: Label
var _p19_trial_guide: Label
var _p19_trial_goal: Label
var _p19_trial_suggest
var _p19_trial_restart
var _p19_chronicle_card: PanelContainer
var _p19_chronicle_list: Label
var _p19_overlay: PanelContainer
var _p19_margin: MarginContainer
var _p19_dialog: PanelContainer
var _p19_scroll: ScrollContainer
var _p19_scroll_content: VBoxContainer
var _p19_grid: GridContainer
var _p19_heading: Label
var _p19_kicker: Label
var _p19_intro: Label
var _p19_region: Label
var _p19_blocker: Label
var _p19_note: Label
var _p19_foot: HBoxContainer
var _p19_inspect
var _p19_decline
var _p19_faces: Dictionary = {}
var _p19_ambition: Dictionary = {}
var _p19_inspect_key := ""
var _p19_notice := ""
var _p19_legacy_rows: Dictionary = {}
var _p19_legacy_total: Label
var _p19_replay_label: Label
var _p19_replay_text := "P19 ambitions replay: not run"
var _p19_replay_result: Dictionary = {}


func _init() -> void:
	super()
	save_root = P19Controller.P19_ROOT


func _ready() -> void:
	if OS.get_cmdline_user_args().has(COMMAND_ARG):
		# In-memory only. P4-P18 exactly as from the P18 scene (printed, with
		# its quit code), then P19; a P19 failure makes the exit code 1, and
		# nothing here turns an earlier failure into a pass.
		super._ready()
		var ambitions := P19Replay.run()
		print("towngame P19 ambitions replay diagnostic: ", JSON.stringify(P19Replay.summary(ambitions)))
		if not (ambitions.ok and ambitions.complete and ambitions.agree):
			get_tree().quit(1)
		return
	super._ready()


func _self_scene() -> String:
	return P19_SELF_SCENE


func _is_slot_key(key: String) -> bool:
	return P19Controller.P19_KEYS.has(key)


func _new_legacy_desk(key: String) -> LegacyController:
	return P19Controller.new(key, save_root, storage_io)


func _p19c() -> P19Controller:
	return _scenario as P19Controller


func _name_of_slot() -> String:
	return str(P19Controller.P19_KEYS.get(_p19c().get_p19_key(), "Normal"))


## The Ambition Trial first, then the Guild Charter in the P18 scene, then
## every earlier challenge in its own scene.
static func p19_challenges() -> Array:
	var out := [P19_TRIAL_CHALLENGE.duplicate()]
	for entry in P18ArchivedUI.p18_challenges():
		var copy: Array = (entry as Array).duplicate()
		if (copy[3] as String).is_empty():
			copy[3] = P18_ENTRY_SCENE
		out.append(copy)
	return out


## P18 Normal first (its own scene, saves and profile), then P17 Normal and
## every earlier settlement.
static func p19_archive() -> Array:
	var out := [P19_ARCHIVE_P18.duplicate()]
	for entry in P18ArchivedUI.p18_archive():
		var copy: Array = (entry as Array).duplicate()
		if (copy[3] as String).is_empty():
			copy[3] = P18_ENTRY_SCENE
		out.append(copy)
	return out


# --- Menus ------------------------------------------------------------------------

func _build_home() -> Control:
	var view := _vbox(10, "HomeView")
	var grid := _grid("HomeGrid", NARROW_WIDTH)
	grid.add_child(_menu_card("Home_normal", "Normal", "YOUR SETTLEMENT", "Endless; choose an optional Ambition after the region. An overthrow earns Legacy Points.",
		"Endless from March 1250 in a starting region drawn once for the run. After the region reveal you choose one optional Ambition (or No Ambition) for the whole run; then every building comes from milestone cards, as in P18. When you are overthrown, floor(score / 100) Legacy Points plus a completed Ambition's reward are earned once in your fresh P19 profile.",
		_choose.bind("normal"), "primary", "home"))
	var legacy := _menu_card("Home_legacy", "Legacy", "TALENTS & AMBITIONS", "Seven permanent talents and your open Ambition tiers.",
		"Spend P19 Legacy Points between settlements on the seven talents you know, and see which Ambition tiers your completed runs have opened. The P18 and earlier profiles stay with their settlements in the Archive.",
		_show_legacy.bind("normal"), "normal", "crown")
	grid.add_child(legacy)
	grid.add_child(_menu_card("Home_challenges", "Challenges", "%d CHALLENGES" % p19_challenges().size(), "Every challenge in one list.",
		"Every challenge in one list, from the P19 Ambition Trial and the P18 Guild Charter to Construction.", _show_view.bind(CHALLENGES), "normal", "warn"))
	grid.add_child(_menu_card("Home_archive", "Archive", "EARLIER SETTLEMENTS", "Earlier Normal settlements, kept as saved.",
		"Earlier Normal settlements under their own rules, each kept exactly as saved, from P18 Normal back to the first sandbox.",
		_show_view.bind(ARCHIVE), "normal", "book"))
	view.add_child(grid)
	_home_legacy = _label("", "ChipLabel", "HomeLegacy", true)
	legacy.find_child("Home_legacy_summary", true, false).get_parent().add_child(_home_legacy)
	return view


func _build_challenges() -> Control:
	var view := _vbox(10, "ChallengesView")
	var grid := _grid("ChallengeGrid", NARROW_WIDTH)
	for entry in p19_challenges():
		var handler: Callable = _open_elsewhere.bind(entry[3], entry[4], CHALLENGES)
		if (entry[3] as String).is_empty():
			handler = _choose.bind(entry[4])
		grid.add_child(_menu_card("Challenge_" + entry[0], entry[1], entry[2], entry[7], entry[6], handler, "normal", entry[5]))
	view.add_child(grid)
	return view


func _build_archive() -> Control:
	var view := _vbox(10, "ArchiveView")
	var grid := _grid("ArchiveGrid", NARROW_WIDTH)
	for entry in p19_archive():
		grid.add_child(_menu_card("Archive_" + entry[0], entry[1], entry[2], entry[6], entry[5], _open_elsewhere.bind(entry[3], entry[4], ARCHIVE),
			"normal", "home"))
	view.add_child(grid)
	return view


## The P19 profile's balance on Home (the earlier readers cannot read it).
func _render_menu_view() -> void:
	super._render_menu_view()
	if _view == HOME and _home_legacy != null:
		var profile := P19ProfileScript.new(P19Controller.p19_profile_directory(save_root), "normal", storage_io)
		_set_text(_home_legacy, ("Legacy: %s to spend." % LegacyFeedback.lp(profile.balance())) if profile.reload() else "Legacy cannot be read right now.")


func _choose(key: String) -> void:
	_p19_inspect_key = ""
	_p19_notice = ""
	super._choose(key)


# --- Legacy: the open Ambition tiers ------------------------------------------------

func _build_legacy() -> Control:
	var view := super._build_legacy()
	var card := _card("Ambition tiers", "AmbitionTiersCard", "laurel")
	var body := _body(card)
	for family in P19Ambitions.FAMILIES:
		var row := _hbox(10, "AmbitionUnlockRow_" + family)
		row.add_child(_icon(P19Text.FAMILY_ICONS[family], ThemeScript.ACCENT, 22))
		var text := _label("", "", "AmbitionUnlock_" + family, true)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		body.add_child(row)
		_p19_legacy_rows[family] = text
	_p19_legacy_total = _label("", "MutedLabel", "AmbitionLegacyTotal", true)
	body.add_child(_p19_legacy_total)
	view.add_child(card)
	var runs := view.find_child("LegacyRunCard", false, false) as Control
	if runs != null:
		view.move_child(card, runs.get_index())
	return view


func _render_legacy() -> void:
	super._render_legacy()
	if _legacy_desk == null or _p19_legacy_rows.is_empty():
		return
	var profile_view := _legacy_desk.get_profile_view()
	var readable: bool = int(profile_view["balance"]) >= 0
	var unlocks: Dictionary = profile_view.get("ambition_unlocks", P19Ambitions.all_tier_one())
	for family in P19Ambitions.FAMILIES:
		_set_text(_p19_legacy_rows[family], P19Text.tier_status(family, int(unlocks.get(family, 1))) if readable else "Ambition tiers cannot be read right now.")
	_set_text(_p19_legacy_total, P19Text.legacy_total(profile_view) if readable else "")
	var awards: Array = profile_view.get("awards", [])
	if readable and not awards.is_empty():
		_set_text(_legacy_run, P19Text.last_run_line(awards.back()))


# --- Building -----------------------------------------------------------------------

func _build() -> void:
	super._build()
	var rule := _chronicle_page.find_child("ChronicleRule", true, false) as Label
	if rule != null:
		rule.text = rule.text + " " + P19Text.rule_line()
	_p19_chronicle_card = _card("Ambition", "ChronicleAmbition", "laurel")
	_p19_chronicle_list = _label("", "", "ChronicleAmbitionList", true)
	_body(_p19_chronicle_card).add_child(_p19_chronicle_list)
	_chronicle_page.add_child(_p19_chronicle_card)
	_chronicle_page.move_child(_p19_chronicle_card, mini(2, _chronicle_page.get_child_count() - 1))
	_p19_overlay = _build_p19_modal()
	add_child(_p19_overlay)
	_p19_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	move_child(_p19_overlay, _overlay.get_index())


func _build_overview() -> Control:
	var page := super._build_overview()
	_p19_card = _card("", "AmbitionCard")
	var body := _body(_p19_card)
	var head := _hbox(10, "AmbitionHead")
	head.add_child(_icon("laurel", ThemeScript.ACCENT, 30, "AmbitionIcon"))
	var names := _vbox(2)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.add_child(_kicker("Ambition", "AmbitionKicker"))
	_p19_card_title = _label("", "SectionLabel", "AmbitionCardTitle", true)
	names.add_child(_p19_card_title)
	head.add_child(names)
	head.add_child(_details_button("ambition"))
	body.add_child(head)
	_p19_card_target = _label("", "MutedLabel", "AmbitionTarget", true)
	body.add_child(_p19_card_target)
	_p19_card_progress = _label("", "ValueLabel", "AmbitionProgress", true)
	body.add_child(_p19_card_progress)
	_p19_card_bar = SegmentBarScript.new()
	_p19_card_bar.name = "AmbitionBar"
	_p19_card_bar.ui_scale = _ui_scale
	_p19_card_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_p19_card_bar.custom_minimum_size = Vector2(_px(60), _px(12))
	body.add_child(_p19_card_bar)
	_p19_card_secured = _label("", "GainLabel", "AmbitionSecured", true)
	body.add_child(_p19_card_secured)
	var row := _hbox(10, "AmbitionOpenRow")
	_p19_card_waiting = _label("", "WarnLabel", "AmbitionWaiting", true)
	_p19_card_waiting.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_p19_card_waiting.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_p19_card_waiting)
	_p19_open = _button("Choose Ambition", "AmbitionOpen", _on_p19_open, "primary", "laurel")
	row.add_child(_p19_open)
	body.add_child(row)
	_p19_card_result = _label("", "GainLabel", "AmbitionResult", true)
	body.add_child(_p19_card_result)
	var more := _details_box("ambition", body)
	_p19_card_reward = _label("", "MutedLabel", "AmbitionReward", true)
	more.add_child(_p19_card_reward)
	_p19_card_tradeoff = _label("", "MutedLabel", "AmbitionTradeoff", true)
	more.add_child(_p19_card_tradeoff)
	more.add_child(_label(P19Text.rule_line(), "MutedLabel", "AmbitionRule", true))
	page.add_child(_p19_card)
	page.move_child(_p19_card, mini(_p18_cards_card.get_index() + 1, page.get_child_count() - 1))
	_p19_trial_card = _card("", "TrialCard")
	var tb := _body(_p19_trial_card)
	var trial_head := _hbox(10)
	trial_head.add_child(_icon("laurel", ThemeScript.ACCENT, 26))
	trial_head.add_child(_kicker("Ambition Trial · practice", "TrialKicker"))
	tb.add_child(trial_head)
	_p19_trial_short = _label("", "SectionLabel", "TrialProgress", true)
	tb.add_child(_p19_trial_short)
	# Practice controls first, so a phone player sees Restart without scrolling.
	var actions := _flow("TrialActions")
	_p19_trial_suggest = _button("Prepare suggested plan", "TrialSuggestedPlan", _on_p19_suggest, "normal", "check")
	actions.add_child(_p19_trial_suggest)
	_p19_trial_restart = _button("Restart challenge", "TrialRestart", _ask_restart, "normal", "back")
	actions.add_child(_p19_trial_restart)
	tb.add_child(actions)
	_p19_trial_end = _label("", "WarnLabel", "TrialEnd", true)
	tb.add_child(_p19_trial_end)
	_p19_trial_guide = _label("", "ValueLabel", "TrialGuide", true)
	tb.add_child(_p19_trial_guide)
	_p19_trial_goal = _label("", "MutedLabel", "TrialGoal", true)
	tb.add_child(_p19_trial_goal)
	page.add_child(_p19_trial_card)
	page.move_child(_p19_trial_card, 0)
	_p19_card.visible = false
	_p19_trial_card.visible = false
	return page


## The Ambition choice: a full-screen scrim like the card choice, one dialog
## with a fixed heading and footer around a touch scroller of four goals.
func _build_p19_modal() -> PanelContainer:
	var overlay := PanelContainer.new()
	overlay.name = "AmbitionOverlay"
	overlay.theme_type_variation = "OverlayPanel"
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.visible = false
	_p19_margin = MarginContainer.new()
	_p19_margin.name = "AmbitionMargin"
	_p19_margin.mouse_filter = Control.MOUSE_FILTER_PASS
	overlay.add_child(_p19_margin)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_PASS
	_p19_margin.add_child(center)
	_p19_dialog = PanelContainer.new()
	_p19_dialog.name = "AmbitionDialog"
	_p19_dialog.theme_type_variation = "DialogPanel"
	center.add_child(_p19_dialog)
	var box := _vbox(8, "AmbitionBox")
	_p19_dialog.add_child(box)
	var head := _hbox(10, "AmbitionModalHead")
	head.add_child(_icon("laurel", ThemeScript.ACCENT, 28, "AmbitionModalIcon"))
	_p19_heading = _label("Choose this run's Ambition", "SectionLabel", "AmbitionHeading", true)
	_p19_heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_p19_heading)
	_p19_kicker = _kicker("", "AmbitionModalKicker")
	head.add_child(_p19_kicker)
	box.add_child(head)
	_p19_intro = _label("", "MutedLabel", "AmbitionIntro", true)
	box.add_child(_p19_intro)
	_p19_region = _label("", "ValueLabel", "AmbitionRegion", true)
	box.add_child(_p19_region)
	var touch_scroll := ScrollScript.new()
	touch_scroll.drag_deadzone = _px(SCROLL_DEADZONE)
	touch_scroll.name = "AmbitionScroll"
	touch_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	touch_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	touch_scroll.scroll_deadzone = int(_px(SCROLL_DEADZONE))
	_p19_scroll = touch_scroll
	box.add_child(touch_scroll)
	_p19_scroll_content = _vbox(8, "AmbitionScrollContent")
	_p19_scroll_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	touch_scroll.add_child(_p19_scroll_content)
	_p19_grid = GridContainer.new()
	_p19_grid.name = "AmbitionGrid"
	_p19_grid.columns = 2
	_p19_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_p19_grid.add_theme_constant_override("h_separation", int(_px(12)))
	_p19_grid.add_theme_constant_override("v_separation", int(_px(12)))
	_p19_scroll_content.add_child(_p19_grid)
	for family in P19Ambitions.FAMILIES:
		_p19_grid.add_child(_build_p19_face(family))
	_p19_blocker = _label("", "WarnLabel", "AmbitionBlocker", true)
	box.add_child(_p19_blocker)
	_p19_foot = _hbox(10, "AmbitionFoot")
	_p19_note = _label("", "MutedLabel", "AmbitionNote", true)
	_p19_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_p19_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_p19_foot.add_child(_p19_note)
	_p19_inspect = _button("Inspect town", "AmbitionInspect", _on_p19_inspect, "normal", "home")
	_p19_inspect.tooltip_text = "Look at the region and the town first; the choice stays open and nothing is saved."
	_p19_foot.add_child(_p19_inspect)
	_p19_decline = _button("No Ambition", "AmbitionDecline", _on_p19_decline, "normal", "cross")
	_p19_foot.add_child(_p19_decline)
	box.add_child(_p19_foot)
	_make_passive(box)
	return overlay


func _build_p19_face(family: String) -> Control:
	var panel := PanelContainer.new()
	panel.name = "AmbitionFace_" + family
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var style := StyleBoxFlat.new()
	style.bg_color = ThemeScript.PANEL_RAISED
	style.border_color = ThemeScript.ACCENT
	style.set_border_width_all(int(_px(2)))
	style.set_corner_radius_all(int(_px(10)))
	style.content_margin_left = _px(12)
	style.content_margin_right = _px(12)
	style.content_margin_top = _px(10)
	style.content_margin_bottom = _px(10)
	panel.add_theme_stylebox_override("panel", style)
	var box := _vbox(6)
	panel.add_child(box)
	var head := _hbox(8)
	head.add_child(_icon(P19Text.FAMILY_ICONS[family], ThemeScript.ACCENT, 26, "AmbitionFaceIcon_" + family))
	var title := _label(P19Ambitions.LABELS[family], "SectionLabel", "AmbitionName_" + family, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	box.add_child(head)
	var suggested := _label("", "GainLabel", "AmbitionSuggested_" + family, true)
	suggested.visible = false
	box.add_child(suggested)
	box.add_child(_label(P19Ambitions.SUMMARIES[family], "", "AmbitionSummary_" + family, true))
	var hint := _label("", "ValueLabel", "AmbitionHint_" + family, true)
	box.add_child(hint)
	box.add_child(_label("Trade-off: " + str(P19Ambitions.TRADEOFFS[family]), "MutedLabel", "AmbitionTradeoff_" + family, true))
	var tiers := []
	for t in range(1, P19Ambitions.MAX_TIER + 1):
		var text := _label("", "", "AmbitionTier_%s_%d" % [family, t], true)
		box.add_child(text)
		var choose = _button("", "AmbitionChoose_%s_%d" % [family, t], _on_p19_choose.bind(family, t), "primary" if t == 1 else "normal", "check")
		choose.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_child(choose)
		tiers.append({"text": text, "button": choose})
	var locked := _label("", "MutedLabel", "AmbitionLocked_" + family, true)
	box.add_child(locked)
	_p19_faces[family] = {"panel": panel, "hint": hint, "suggested": suggested, "tiers": tiers, "locked": locked}
	return panel


func _apply_layout() -> void:
	super._apply_layout()
	if _p19_margin == null:
		return
	var logical := get_viewport_rect().size / _ui_scale
	var tight := logical.x < 800.0
	var pad := 8.0 if tight else 12.0
	_p19_margin.add_theme_constant_override("margin_left", int(_px(_insets.x + pad)))
	_p19_margin.add_theme_constant_override("margin_top", int(_px(_insets.y + pad)))
	_p19_margin.add_theme_constant_override("margin_right", int(_px(_insets.z + pad)))
	_p19_margin.add_theme_constant_override("margin_bottom", int(_px(_insets.w + pad)))
	var gutter := 24.0 if tight else 0.0
	var width := minf(1120.0, logical.x - _insets.x - _insets.z - 2.0 * pad - gutter)
	var height := logical.y - _insets.y - _insets.w - 2.0 * pad - gutter
	_p19_dialog.custom_minimum_size = Vector2(_px(maxf(width, 0.0)), _px(maxf(height, 0.0)))
	# Four goals side by side when each keeps 230 logical pixels, else two,
	# else one column; the faces never force the scroller wider than itself.
	var inner := width - 72.0
	var columns: int = 4 if inner >= 4.0 * 230.0 + 36.0 else (2 if inner >= 2.0 * 230.0 + 12.0 else 1)
	_p19_grid.columns = columns
	var face_width: float = floorf((inner - 12.0 * (columns - 1)) / columns) if columns > 1 else 0.0
	for family in _p19_faces:
		var ui: Dictionary = _p19_faces[family]
		(ui["panel"] as Control).custom_minimum_size = Vector2(_px(face_width), 0)
		for row in ui["tiers"]:
			row["button"].custom_minimum_size = Vector2(0, _px(ThemeScript.TOUCH_TARGET))
	_p19_scroll.custom_minimum_size.y = _px(64) if tight else 0
	# On compact screens the region and explanatory copy scroll with the goals.
	# Keep heading and both action buttons fixed, leaving room for a full touch target.
	var box := _p19_foot.get_parent()
	if tight and _p19_intro.get_parent() == box:
		_p19_intro.reparent(_p19_scroll_content, false)
		_p19_scroll_content.move_child(_p19_intro, 0)
		_p19_region.reparent(_p19_scroll_content, false)
		_p19_scroll_content.move_child(_p19_region, 1)
		_p19_note.reparent(_p19_scroll_content, false)
	elif not tight and _p19_intro.get_parent() == _p19_scroll_content:
		_p19_intro.reparent(box, false)
		box.move_child(_p19_intro, 1)
		_p19_region.reparent(box, false)
		box.move_child(_p19_region, 2)
		_p19_note.reparent(_p19_foot, false)
		_p19_foot.move_child(_p19_note, 0)
	_set_button_text(_p19_inspect, "Inspect" if tight else "Inspect town")
	for button in [_p19_inspect, _p19_decline]:
		button.custom_minimum_size = Vector2(_px(112 if tight else 150), _px(ThemeScript.TOUCH_TARGET))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL if tight else Control.SIZE_FILL


# --- Rendering --------------------------------------------------------------------

func _render_p18() -> void:
	super._render_p18()
	_render_p19()


func _render_p19() -> void:
	if _scenario == null or _p19_card == null:
		return
	var controller := _p19c()
	var view := controller.get_ambition_view()
	_p19_ambition = view
	if controller.get_ambition_outcome().is_empty():
		# The decision line lasts until the next commit (or a reopen).
		_p19_notice = ""
	_render_p19_card(controller, view)
	_render_p19_trial(controller, view)
	_render_p19_modal(controller, view)
	_render_p19_chronicle(controller, view)
	_apply_details()


func _render_p19_card(controller: P19Controller, view: Dictionary) -> void:
	_p19_card.visible = not view.is_empty()
	if view.is_empty():
		return
	var status := str(view["status"])
	var chosen := status == "chosen"
	var pending := bool(view.get("pending", false))
	var practice := controller.is_practice()
	_set_text(_p19_card_title, P19Text.title_line(view))
	_set_text(_p19_card_target, str(view["text"]) if chosen else P19Text.progress_line(view))
	_set_text(_p19_card_progress, P19Text.progress_line(view) if chosen else "")
	_p19_card_progress.visible = chosen
	var bar: Array = P19Text.pips(view)
	var segments: Array = []
	for i in int(bar[1]):
		segments.append([1, ThemeScript.ACCENT if i < int(bar[0]) else ThemeScript.PANEL_RAISED])
	_p19_card_bar.set_segments(segments, int(bar[1]))
	(_p19_card_bar as Control).visible = chosen
	var secured := P19Text.secured_line(view, practice)
	_set_text(_p19_card_secured, secured)
	_p19_card_secured.visible = not secured.is_empty()
	var blocker := str(view.get("blocker", ""))
	_set_text(_p19_card_waiting, blocker if not blocker.is_empty() else P19Text.seal_hint_pending())
	_p19_card_waiting.visible = pending
	_p19_open.visible = pending
	_p19_open.disabled = not blocker.is_empty()
	_set_text(_p19_card_result, _p19_notice)
	_p19_card_result.visible = not _p19_notice.is_empty()
	_set_text(_p19_card_reward, P19Text.reward_line(view, practice))
	_set_text(_p19_card_tradeoff, P19Text.tradeoff_line(view))


func _render_p19_trial(controller: P19Controller, view: Dictionary) -> void:
	var trial := controller.get_trial_view()
	_p19_trial_card.visible = not trial.is_empty()
	if trial.is_empty():
		return
	_set_text(_p19_trial_short, P19Text.trial_short(trial, view))
	_set_text(_p19_trial_goal, P19Text.trial_goal(trial, view))
	var guide := P19Text.trial_guide(trial)
	_set_text(_p19_trial_guide, guide)
	_p19_trial_guide.visible = not guide.is_empty()
	var tuned := str(trial["family"]) == str(trial["recommended"])
	_set_variation(_p19_trial_guide, "ValueLabel" if tuned else "WarnLabel")
	# The suggested plan is offered only for the goal it is tuned to.
	_p19_trial_suggest.disabled = not tuned or str(trial["status"]) != "active" or not controller.can_seal()
	_p19_trial_restart.disabled = not controller.can_restart_challenge()
	var end := P19Text.trial_end(trial)
	_set_text(_p19_trial_end, end)
	_p19_trial_end.visible = not end.is_empty()
	_set_variation(_p19_trial_end, "GainLabel" if trial["status"] == "complete" else "WarnLabel")


func _p19_key_of(view: Dictionary) -> String:
	return JSON.stringify(view.get("token", {}), "", true)


func _render_p19_modal(controller: P19Controller, view: Dictionary) -> void:
	var show_modal := _settlement.visible and bool(view.get("pending", false)) and not controller.is_region_reveal_pending() \
			and controller.get_phase() == ControllerScript.Phase.READY and _p19_inspect_key != _p19_key_of(view)
	_p19_overlay.visible = show_modal
	if not show_modal:
		return
	var tight := get_viewport_rect().size.x / _ui_scale < 800.0
	var practice := bool(view["practice"])
	_set_text(_p19_kicker, "Practice · Tier I" if practice else "Optional · once per run")
	_set_text(_p19_intro, P19Text.modal_intro(practice, tight))
	_set_text(_p19_region, P19Text.region_line(view))
	var blocker := str(view.get("blocker", ""))
	for option in view.get("options", []):
		var family := str(option["family"])
		if not _p19_faces.has(family):
			continue
		var ui: Dictionary = _p19_faces[family]
		_set_text(ui["hint"], P19Text.region_hint(family, view))
		var suggested := practice and family == P19Controller.TRIAL_RECOMMENDED
		_set_text(ui["suggested"], P19Text.trial_badge() if suggested else "")
		(ui["suggested"] as Label).visible = suggested
		for tier in option["tiers"]:
			var row: Dictionary = ui["tiers"][int(tier["tier"]) - 1]
			var open := bool(tier["unlocked"])
			(row["text"] as Label).visible = open
			row["button"].visible = open
			if open:
				_set_text(row["text"], P19Text.tier_text(tier, practice))
				_set_button_text(row["button"], "Choose Tier %s" % tier["label"])
				row["button"].disabled = not blocker.is_empty()
		var locked := P19Text.locked_line(option, practice)
		_set_text(ui["locked"], locked)
		(ui["locked"] as Label).visible = not locked.is_empty()
	_set_text(_p19_blocker, blocker)
	_p19_blocker.visible = not blocker.is_empty()
	_set_text(_p19_note, P19Text.decline_note(practice))
	_p19_decline.disabled = not blocker.is_empty()


func _render_p19_chronicle(controller: P19Controller, view: Dictionary) -> void:
	if _p19_chronicle_list == null:
		return
	_p19_chronicle_card.visible = not view.is_empty()
	if view.is_empty():
		return
	var lines := PackedStringArray(["%s: %s" % [P19Text.title_line(view), P19Text.progress_line(view)]])
	if str(view["status"]) == "chosen":
		var timeline := controller.get_ambition_timeline()
		var rows := controller.get_chronicle()
		var shown := 0
		for i in range(timeline.size() - 1, -1, -1):
			var entry: Dictionary = timeline[i]
			if not bool(entry["counts"]):
				continue
			if shown < 6 or bool(entry["complete"]):
				lines.append(P19Text.timeline_line(entry, rows[i] if i < rows.size() else {}, view))
			shown += 1
	_set_text(_p19_chronicle_list, "\n".join(lines))


## The Ambition comes before the first card: the card choice stays closed
## while it is open. In the Ambition Trial the card dialog offers Restart
## challenge and, for the recommended goal only, the suggested card.
func _render_card_modal(controller: P18Controller) -> void:
	super._render_card_modal(controller)
	var c := controller as P19Controller
	if c == null:
		return
	if c.has_pending_ambition():
		_p18_overlay.visible = false
		return
	if not _p18_overlay.visible or not c.is_trial():
		return
	_p18_card_restart.visible = true
	_p18_card_restart.disabled = not c.can_restart_challenge()
	var trial := c.get_trial_view()
	var hint: Dictionary = c.get_trial_card_hint() if str(trial.get("family", "")) == str(trial.get("recommended", "")) else {}
	var text := P19Text.card_hint_line(hint)
	_set_text(_p18_card_guide, text)
	_p18_card_guide.visible = not text.is_empty()
	_set_variation(_p18_card_guide, "GainLabel")
	var card := str(hint.get("card", ""))
	if card.is_empty():
		return
	var faces: Array = _p18_offer.get("cards", [])
	for i in mini(faces.size(), _p18_faces.size()):
		if str(faces[i]["id"]) == card:
			var kind: Label = _p18_faces[i]["kind"]
			_set_text(kind, kind.text + ("\n" if not kind.text.is_empty() else "") + P18Text.guide_face_note())


func _p19_modal_open() -> bool:
	return _p19_overlay != null and _p19_overlay.visible


func _on_p19_choose(family: String, tier: int) -> void:
	if _scenario == null or not _p19_modal_open() or _overlay.visible or _report_open():
		return
	var controller := _p19c()
	var view := controller.get_ambition_view()
	if not bool(view.get("pending", false)) or not str(view.get("blocker", "")).is_empty():
		return
	for option in view.get("options", []):
		if str(option["family"]) == family and tier >= 1 and tier <= int(option["unlocked"]):
			_ask(P19Text.choose_question(option, tier, bool(view["practice"])), "Commit to Tier %s" % P19Text.tier_label(tier),
				_confirm_p19.bind(controller, view["token"], family, tier))
			return


func _on_p19_decline() -> void:
	if _scenario == null or not _p19_modal_open() or _overlay.visible or _report_open():
		return
	var controller := _p19c()
	var view := controller.get_ambition_view()
	if not bool(view.get("pending", false)) or not str(view.get("blocker", "")).is_empty():
		return
	_ask(P19Text.decline_question(bool(view["practice"])), "No Ambition", _confirm_p19.bind(controller, view["token"], P19Ambitions.NONE, 0))


## Saves the decision named by token; shown only once it is saved.
func _confirm_p19(selected: P19Controller, token: Dictionary, family: String, tier: int) -> void:
	if selected != _scenario:
		return
	var ok: bool = selected.decline_ambition(token) if family == P19Ambitions.NONE else selected.choose_ambition(token, family, tier)
	if ok:
		_p19_notice = P19Text.decided_line(selected.get_ambition_view())
		var carry := _carry_line(selected.get_plan_carry())
		if not carry.is_empty():
			_p19_notice += " " + carry
	else:
		_p19_notice = ""
		_notice = "The Ambition was not saved: " + "; ".join(PackedStringArray(selected.get_ambition_errors()))
	_p19_inspect_key = ""
	_refresh()


func _on_p19_inspect() -> void:
	if not _p19_modal_open() or _overlay.visible or _report_open():
		return
	_p19_inspect_key = _p19_key_of(_p19_ambition)
	_refresh()


func _on_p19_open() -> void:
	if _scenario == null or _overlay.visible or _report_open():
		return
	_p19_inspect_key = ""
	_refresh()


func _on_p19_suggest() -> void:
	var controller := _p19c()
	if controller != null and controller.apply_trial_suggestion():
		_notice = "Suggested practice plan ready (tuned to %s I). Review it and Seal when ready." % P19Text.label_of(P19Controller.TRIAL_RECOMMENDED)
	else:
		_notice = "Suggested practice plan could not be applied. Review your plan manually."
	_refresh()


## Ambition Trial: Restart challenge from the card choice too.
func _on_card_restart() -> void:
	if _scenario != null and _card_modal_open() and _p19c().is_trial():
		_ask_restart()
		return
	super._on_card_restart()


## Back hides the Ambition choice (Inspect town) before anything else.
func go_back() -> void:
	if _p19_modal_open() and not _overlay.visible and not _report_open():
		_on_p19_inspect()
		return
	super.go_back()


## P18's Seal; an open Ambition or an ended Trial keeps it off.
func _render_seal(planning: bool, busy: bool, baseline: StateScript, ov: Dictionary, pending: Dictionary) -> void:
	super._render_seal(planning, busy, baseline, ov, pending)
	if _scenario == null or _p19c().is_region_reveal_pending():
		return
	var controller := _p19c()
	if controller.has_pending_ambition():
		_seal_button.disabled = true
		_set_text(_seal_hint, P19Text.seal_hint_pending())
		return
	var trial := controller.get_trial_view()
	if not trial.is_empty() and trial["status"] != "active":
		_seal_button.disabled = true
		_set_text(_seal_hint, P19Text.trial_end(trial))


# --- Runs, Chronicle and report --------------------------------------------------

func _render_run_end() -> void:
	super._render_run_end()
	var controller := _p19c()
	if not controller.is_terminal():
		return
	if controller.is_practice():
		_set_text(_end_reason, P19Text.trial_end({"status": "overthrown"}))
		_set_text(_end_record, P19Text.practice_record_line())
		_set_variation(_end_record, "ValueLabel")
		return
	var state := controller.get_final_state()
	var text := P19Text.award_line(controller.get_award(), controller.get_ambition_view(), controller.get_award_preview(), state,
		int(controller.get_profile_view()["balance"]))
	if text.is_empty():
		text = "The final score, its Legacy Points and any Ambition reward are being saved."
	if not _run_notice.is_empty():
		text += "\n" + _run_notice
	_set_text(_end_record, text)


func _new_run(selected: ChronicleController, token: int, abandon: bool) -> void:
	_p19_inspect_key = ""
	_p19_notice = ""
	super._new_run(selected, token, abandon)


func _restart_challenge(selected: LegacyController, token: int) -> void:
	_p19_inspect_key = ""
	_p19_notice = ""
	super._restart_challenge(selected, token)


func _ask_new_run() -> void:
	if _scenario != null and _p19c().is_trial() and _scenario.is_terminal() and _scenario.get_phase() == ControllerScript.Phase.READY \
			and not _overlay.visible and not _report_open():
		var controller := _p19c()
		_ask(P19Text.trial_again_question(), "Try again", _new_run.bind(controller, controller.get_seal_token(), false))
		return
	super._ask_new_run()


## The Trial restarts after a confirmation; abandoning a Normal run names the
## Ambition it forfeits.
func _ask_restart() -> void:
	if _scenario == null or _scenario.get_phase() != ControllerScript.Phase.READY or _overlay.visible or _report_open():
		return
	var controller := _p19c()
	if controller.is_trial():
		if controller.can_restart_challenge():
			_ask(P19Text.trial_restart_question(), "Restart challenge", _restart_challenge.bind(controller, controller.get_seal_token()))
		return
	if not controller.is_terminal() and not controller.region_restart_blocked():
		var run := controller.get_run()
		_ask(P19Text.abandon_question(int(run.serial), int(run.total), controller.get_ambition_view()), "Abandon run",
			_new_run.bind(controller, controller.get_seal_token(), true))
		return
	super._ask_restart()


func _render_chronicle_objective(baseline: StateScript) -> void:
	super._render_chronicle_objective(baseline)
	var controller := _p19c()
	var run := controller.get_run()
	if baseline == null or run.is_empty():
		return
	if not controller.is_practice():
		if run.status == "active":
			_objective.text = P19Text.objective(controller.get_region_view())
			_set_text(_objective_short, P19Text.objective_short())
		return
	var trial := controller.get_trial_view()
	if trial.is_empty():
		return
	var view := controller.get_ambition_view()
	_title.text = "%s · run %d  ·  PRACTICE" % [_name_of_slot(), run.serial]
	if trial["status"] != "active":
		_title.text += "  ·  " + str(ChronicleFeedback.STATUS_LABELS.get(trial["status"], str(trial["status"]).capitalize()))
	_objective.text = P19Text.trial_goal(trial, view)
	_set_text(_objective_short, P19Text.trial_short(trial, view))


## P18's report plus the sealed month's Ambition progress.
func _fill_report(model: Dictionary) -> void:
	super._fill_report(model)
	var outcome := _scenario.get_last_outcome()
	if not outcome.has("ambition"):
		return
	var text := P19Text.report_line(outcome["ambition"], _p19c().get_ambition_view())
	if text.is_empty():
		return
	var card := _report_card("Ambition", "ReportAmbition", "laurel")
	_report_row(_body(card), "ReportAmbitionRow", "laurel", ThemeScript.ACCENT, text)


func _build_debug() -> Control:
	var page := super._build_debug()
	var card := _card("P19 ambitions replay", "P19ReplayCard")
	var body := _body(card)
	var row := _hbox(10)
	row.add_child(_button("Run P19 replay", "P19ReplayRun", _on_p19_replay_pressed, "normal"))
	_p19_replay_label = _label(_p19_replay_text, "DebugLabel", "P19ReplayStatus", true)
	_p19_replay_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_p19_replay_label)
	body.add_child(row)
	body.add_child(_label("In-memory P19 replay: %d months of P19 Normal run %d with No Ambition next to P18 run %d (identical but for the decision), and the Ambition Trial route with %s I until secured, every decision, early card commit and sampled Seal round-tripped through the codec, run twice; it never opens a save. SELF-MATCH means not yet pinned." % [
		P19Replay.NORMAL_MONTHS, P19Replay.NORMAL_SERIAL, P19Replay.NORMAL_SERIAL, P19Ambitions.LABELS[P19Replay.TRIAL_FAMILY]], "DebugLabel", "P19ReplayNote", true))
	page.add_child(card)
	page.move_child(card, mini(12, page.get_child_count() - 1))
	return page


func get_p19_replay_result() -> Dictionary:
	return _p19_replay_result


func _on_p19_replay_pressed() -> void:
	_p19_replay_text = "P19 ambitions replay: running"
	_refresh()
	await get_tree().process_frame
	_p19_replay_result = P19Replay.run()
	_p19_replay_text = P19Replay.format_status(_p19_replay_result)
	_refresh()


func _render_debug(baseline: StateScript) -> void:
	super._render_debug(baseline)
	_set_text(_p19_replay_label, _p19_replay_text)
	if _scenario == null:
		return
	var view := _p19c().get_ambition_view()
	view.erase("region")
	view.erase("options")
	_set_text(_save_label, _save_label.text + "\np19 ambition: " + JSON.stringify(view, "", true))
