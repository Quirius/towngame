extends "res://ui/p19_main_ui.gd"
## P20 Difficulty and Progressive Onboarding on the P19 Ambition pages
## (docs/P20_DIFFICULTY.md). The look, layout, tabs, Seal, Market, region
## reveal, Ambition choice, card choice, Town page and every earlier route are
## P19's; the settlements are the P20 slots (P20MonthController) and the pages
## change only where P20 adds the difficulty and the two achievements:
##   Difficulty  before the region reveal, when Hard was open at founding: one
##               full-screen choice of Normal or Hard with their exact rules
##               (no Inspect town: Back to menu keeps it open); each choice
##               asks first and is saved (choose_difficulty, named by its
##               token) before it is shown. The region stays hidden and the
##               Ambition, the cards and the Seal stay off until it is decided.
##   Onboarding  a run founded with a gate closed shows no screen for it: no
##               difficulty choice without Hard, and no Ambition choice, card
##               or Chronicle entry without the Ambitions.
##   Overview    a Normal/Hard chip once the run had the choice; on Hard the
##               score line shows base -> final (x1.5) and the LP from the
##               final score, World Pressure its Hard and base value, and the
##               politics card the month's Hard extras (only when there are
##               any). In the Proving Ground, its three objectives, the
##               suggested plan and Restart challenge.
##   Report, Chronicle and records  the Hard month; the run's difficulty with
##               base and final score; each record's difficulty and scores.
##   Run end     base score, the x1.5 factor and the final score; the LP from
##               the final score and the fixed Ambition reward separately; an
##               achievement the award opened.
##   Legacy      the P19 talents and tiers (tiers only once the Ambitions are
##               open) plus Legacy Achievements: each gate's requirement,
##               progress and the run that opened it.
## Menus: Home has Normal (P20), Legacy (the P20 profile), Challenges (the
## Proving Ground first, then the Ambition Trial in the P19 scene and every
## earlier challenge in its own scene) and Archive (P19 Normal first in the
## P19 scene with its own saves and profile, then P18 Normal and the earlier
## settlements). The entry-point diagnostic is P19's (all fifteen lines
## unchanged), then the compact P20 difficulty replay as the sixteenth; Debug
## adds the same compact replay on request (the full P20 replay candidate runs
## only in its own process: tests/run_p20_replay_candidate.gd).
const P20Controller := preload("res://app/p20_month_controller.gd")
const P20Text := preload("res://ui/p20_feedback.gd")
const P20ProfileScript := preload("res://app/p20_profile.gd")
const P20Rules := preload("res://domain/p20_difficulty.gd")
const P19ArchivedUI := preload("res://ui/p19_main_ui.gd")
const P20Compact := preload("res://app/p20_compact_diagnostic.gd")
const P20Replay := preload("res://app/p20_replay_diagnostic.gd")
const P20_SELF_SCENE := "res://ui/p20_main.tscn"
const P19_ENTRY_SCENE := "res://ui/p19_main.tscn"
## [id, title, badge, scene ("" = this scene), slot key, icon, description, one-line summary].
const P20_TRIAL_CHALLENGE := ["difficulty_trial", "Proving Ground", "P20 · DIFFICULTY", "", "difficulty_trial", "warn",
	"A fixed region and the same hands every attempt, with both choices open: choose Hard before the region, then a Tier I Ambition, and secure it before the deadline. The optional suggested plan and suggested cards are tuned to Hard and Thriving population I. Practice only: no Legacy Points, records, tiers or achievements.",
	"Choose Hard and secure a Tier I Ambition (practice)."]
const P20_ARCHIVE_P19 := ["p19", "Ambitions Normal", "P19 · AMBITIONS", P19_ENTRY_SCENE, "normal",
	"Your P19 settlement under the P19 rules (an optional Ambition after the region, no difficulty), with its own saves, records and Legacy profile, kept exactly as saved. It never adds to the P20 profile.",
	"P19 rules and profile, kept exactly as saved."]

var _p20_overlay: PanelContainer
var _p20_margin: MarginContainer
var _p20_dialog: PanelContainer
var _p20_scroll: ScrollContainer
var _p20_scroll_content: VBoxContainer
var _p20_grid: GridContainer
var _p20_heading: Label
var _p20_kicker: Label
var _p20_intro: Label
var _p20_blocker: Label
var _p20_note: Label
var _p20_foot: HBoxContainer
var _p20_leave
var _p20_faces: Dictionary = {}
var _p20_notice := ""
var _p20_region_result: Label
var _p20_chip: PanelContainer
var _p20_politics_chip: PanelContainer
var _p20_politics_note: Label
var _p20_chronicle_card: PanelContainer
var _p20_chronicle_text: Label
var _p20_trial_objectives: Label
var _p20_achievements: Dictionary = {}
var _p20_tiers_card: Control
var _p20_replay_label: Label
var _p20_replay_run
var _p20_replay_text := "P20 difficulty replay: not run"
var _p20_replay_result: Dictionary = {}


func _init() -> void:
	super()
	save_root = P20Controller.P20_ROOT


func _ready() -> void:
	if OS.get_cmdline_user_args().has(COMMAND_ARG):
		# In-memory only. P4-P19 exactly as from the P19 scene (printed, with
		# its quit code), then the compact P20 replay; a P20 failure makes the
		# exit code 1, and nothing here turns an earlier failure into a pass.
		super._ready()
		var difficulty := P20Compact.run()
		print("towngame P20 difficulty replay diagnostic: ", JSON.stringify(P20Compact.summary(difficulty)))
		if not (difficulty.ok and difficulty.complete and difficulty.agree):
			get_tree().quit(1)
		return
	super._ready()


func _self_scene() -> String:
	return P20_SELF_SCENE


func _is_slot_key(key: String) -> bool:
	return P20Controller.P20_KEYS.has(key)


func _new_legacy_desk(key: String) -> LegacyController:
	return P20Controller.new(key, save_root, storage_io)


func _p20c() -> P20Controller:
	return _scenario as P20Controller


func _name_of_slot() -> String:
	return str(P20Controller.P20_KEYS.get(_p20c().get_p20_key(), "Normal"))


## The Proving Ground first, then the Ambition Trial in the P19 scene, then
## every earlier challenge in its own scene.
static func p20_challenges() -> Array:
	var out := [P20_TRIAL_CHALLENGE.duplicate()]
	for entry in P19ArchivedUI.p19_challenges():
		var copy: Array = (entry as Array).duplicate()
		if (copy[3] as String).is_empty():
			copy[3] = P19_ENTRY_SCENE
		out.append(copy)
	return out


## P19 Normal first (its own scene, saves and profile), then P18 Normal and
## every earlier settlement.
static func p20_archive() -> Array:
	var out := [P20_ARCHIVE_P19.duplicate()]
	for entry in P19ArchivedUI.p19_archive():
		var copy: Array = (entry as Array).duplicate()
		if (copy[3] as String).is_empty():
			copy[3] = P19_ENTRY_SCENE
		out.append(copy)
	return out


# --- Menus ------------------------------------------------------------------------

func _build_home() -> Control:
	var view := _vbox(10, "HomeView")
	var grid := _grid("HomeGrid", NARROW_WIDTH)
	grid.add_child(_menu_card("Home_normal", "Normal", "YOUR SETTLEMENT", "Endless; an overthrow earns Legacy Points. Ambitions and Hard open as achievements.",
		"Endless from March 1250 in a starting region drawn once for the run; every building comes from milestone cards. When you are overthrown, floor(final score / 100) Legacy Points are earned once in your fresh P20 profile. Good runs open two free, permanent achievements: an optional Ambition after the region, then a choice of Normal or Hard before it.",
		_choose.bind("normal"), "primary", "home"))
	var legacy := _menu_card("Home_legacy", "Legacy", "TALENTS & ACHIEVEMENTS", "Seven talents, your achievements and Ambition tiers.",
		"Spend P20 Legacy Points between settlements on the seven talents you know, see which achievements (Ambitions, Hard) your finished runs have opened and how to open the rest, and your open Ambition tiers. The P19 and earlier profiles stay with their settlements in the Archive.",
		_show_legacy.bind("normal"), "normal", "crown")
	grid.add_child(legacy)
	grid.add_child(_menu_card("Home_challenges", "Challenges", "%d CHALLENGES" % p20_challenges().size(), "Every challenge in one list.",
		"Every challenge in one list, from the P20 Proving Ground and the P19 Ambition Trial to Construction.", _show_view.bind(CHALLENGES), "normal", "warn"))
	grid.add_child(_menu_card("Home_archive", "Archive", "EARLIER SETTLEMENTS", "Earlier Normal settlements, kept as saved.",
		"Earlier Normal settlements under their own rules, each kept exactly as saved, from P19 Normal back to the first sandbox.",
		_show_view.bind(ARCHIVE), "normal", "book"))
	view.add_child(grid)
	_home_legacy = _label("", "ChipLabel", "HomeLegacy", true)
	legacy.find_child("Home_legacy_summary", true, false).get_parent().add_child(_home_legacy)
	return view


func _build_challenges() -> Control:
	var view := _vbox(10, "ChallengesView")
	var grid := _grid("ChallengeGrid", NARROW_WIDTH)
	for entry in p20_challenges():
		var handler: Callable = _open_elsewhere.bind(entry[3], entry[4], CHALLENGES)
		if (entry[3] as String).is_empty():
			handler = _choose.bind(entry[4])
		grid.add_child(_menu_card("Challenge_" + entry[0], entry[1], entry[2], entry[7], entry[6], handler, "normal", entry[5]))
	view.add_child(grid)
	return view


func _build_archive() -> Control:
	var view := _vbox(10, "ArchiveView")
	var grid := _grid("ArchiveGrid", NARROW_WIDTH)
	for entry in p20_archive():
		grid.add_child(_menu_card("Archive_" + entry[0], entry[1], entry[2], entry[6], entry[5], _open_elsewhere.bind(entry[3], entry[4], ARCHIVE),
			"normal", "home"))
	view.add_child(grid)
	return view


## The P20 profile's balance on Home (the earlier readers cannot read it).
func _render_menu_view() -> void:
	super._render_menu_view()
	if _view == HOME and _home_legacy != null:
		var profile := P20ProfileScript.new(P20Controller.p20_profile_directory(save_root), "normal", storage_io)
		_set_text(_home_legacy, ("Legacy: %s to spend." % LegacyFeedback.lp(profile.balance())) if profile.reload() else "Legacy cannot be read right now.")


func _choose(key: String) -> void:
	_p20_notice = ""
	super._choose(key)


# --- Legacy: the achievements ------------------------------------------------------

func _build_legacy() -> Control:
	var view := super._build_legacy()
	var card := _card("Legacy achievements", "LegacyAchievementsCard", "crown")
	var body := _body(card)
	body.add_child(_label(P20Text.achievements_intro(), "MutedLabel", "AchievementsIntro", true))
	for gate in P20Rules.GATES:
		var row := _hbox(10, "AchievementRow_" + gate)
		var icon := _icon(P20Text.GATE_ICONS[gate], ThemeScript.MUTED, 22, "AchievementIcon_" + gate)
		row.add_child(icon)
		var text := _label("", "", "Achievement_" + gate, true)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		body.add_child(row)
		_p20_achievements[gate] = {"icon": icon, "text": text}
	view.add_child(card)
	_p20_tiers_card = view.find_child("AmbitionTiersCard", false, false) as Control
	if _p20_tiers_card != null:
		view.move_child(card, _p20_tiers_card.get_index())
	return view


## Each gate from the verified profile (folded from the awards); the
## Ambition tiers only once the Ambitions are open.
func _render_legacy() -> void:
	super._render_legacy()
	if _legacy_desk == null or _p20_achievements.is_empty():
		return
	var profile_view := _legacy_desk.get_profile_view()
	var readable: bool = int(profile_view["balance"]) >= 0
	var achieved: Dictionary = profile_view.get("achievements", P20Rules.no_achievements())
	var awards: Array = profile_view.get("awards", [])
	for entry in profile_view.get("achievement_list", P20Rules.achievements_view(achieved)):
		var gate := str(entry["id"])
		if not _p20_achievements.has(gate):
			continue
		var ui: Dictionary = _p20_achievements[gate]
		var open := readable and bool(entry["unlocked"])
		ui["icon"].set_icon(P20Text.GATE_ICONS[gate], ThemeScript.GAIN if open else ThemeScript.MUTED)
		_set_text(ui["text"], P20Text.achievement_row(entry, awards, achieved) if readable else "Achievements cannot be read right now.")
	if _p20_tiers_card != null:
		_p20_tiers_card.visible = readable and bool(achieved.get("ambitions", false))
	if readable and not awards.is_empty():
		_set_text(_legacy_run, P20Text.last_run_line(awards.back()))


# --- Building -----------------------------------------------------------------------

func _build() -> void:
	super._build()
	_p20_chronicle_card = _card("Difficulty", "ChronicleDifficulty", "hourglass")
	_p20_chronicle_text = _label("", "", "ChronicleDifficultyText", true)
	_body(_p20_chronicle_card).add_child(_p20_chronicle_text)
	_chronicle_page.add_child(_p20_chronicle_card)
	_chronicle_page.move_child(_p20_chronicle_card, mini(1, _chronicle_page.get_child_count() - 1))
	_p20_chronicle_card.visible = false
	if _region_card != null:
		_p20_region_result = _label("", "GainLabel", "DifficultyResult", true)
		var region := _body(_region_card)
		region.add_child(_p20_region_result)
		region.move_child(_p20_region_result, mini(1, region.get_child_count() - 1))
		_p20_region_result.visible = false
	# The run's difficulty under the score headline, one compact chip.
	var chips := _flow("DifficultyChips")
	_p20_chip = _chip("DifficultyChip", "check", ThemeScript.MUTED)
	chips.add_child(_p20_chip)
	var score := _body(_score_card)
	score.add_child(chips)
	score.move_child(chips, mini(1, score.get_child_count() - 1))
	# The month's Hard extras next to the exact Unrest and Legitimacy chips.
	_p20_politics_chip = _chip("HardPoliticsChip", "warn", ThemeScript.WARN)
	var metrics := find_child("PoliticsMetrics", true, false)
	if metrics != null:
		metrics.add_child(_p20_politics_chip)
	_p20_politics_note = _label("", "MutedLabel", "HardPoliticsNote", true)
	_p20_politics_note.visible = false
	var why := find_child("DetailsBody_politics", true, false)
	if why != null:
		why.add_child(_p20_politics_note)
	# Proving Ground: its name and three objectives on the practice card.
	var kicker := _p19_trial_card.find_child("TrialKicker", true, false) as Label
	if kicker != null:
		kicker.text = P20Text.trial_kicker()
	_p20_trial_objectives = _label("", "ValueLabel", "TrialObjectives", true)
	var trial := _body(_p19_trial_card)
	trial.add_child(_p20_trial_objectives)
	trial.move_child(_p20_trial_objectives, _p19_trial_end.get_index())
	_p20_overlay = _build_p20_modal()
	add_child(_p20_overlay)
	_p20_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	move_child(_p20_overlay, _overlay.get_index())


## The difficulty choice: a full-screen scrim like the Ambition choice, one
## dialog with a fixed heading and footer around a touch scroller of the two
## levels. No Inspect town: the region is not revealed before it.
func _build_p20_modal() -> PanelContainer:
	var overlay := PanelContainer.new()
	overlay.name = "DifficultyOverlay"
	overlay.theme_type_variation = "OverlayPanel"
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.visible = false
	_p20_margin = MarginContainer.new()
	_p20_margin.name = "DifficultyMargin"
	_p20_margin.mouse_filter = Control.MOUSE_FILTER_PASS
	overlay.add_child(_p20_margin)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_PASS
	_p20_margin.add_child(center)
	_p20_dialog = PanelContainer.new()
	_p20_dialog.name = "DifficultyDialog"
	_p20_dialog.theme_type_variation = "DialogPanel"
	center.add_child(_p20_dialog)
	var box := _vbox(8, "DifficultyBox")
	_p20_dialog.add_child(box)
	var head := _hbox(10, "DifficultyModalHead")
	head.add_child(_icon("hourglass", ThemeScript.ACCENT, 28, "DifficultyModalIcon"))
	_p20_heading = _label("Choose this run's difficulty", "SectionLabel", "DifficultyHeading", true)
	_p20_heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_p20_heading)
	_p20_kicker = _kicker("", "DifficultyModalKicker")
	head.add_child(_p20_kicker)
	box.add_child(head)
	_p20_intro = _label("", "MutedLabel", "DifficultyIntro", true)
	box.add_child(_p20_intro)
	var touch_scroll := ScrollScript.new()
	touch_scroll.drag_deadzone = _px(SCROLL_DEADZONE)
	touch_scroll.name = "DifficultyScroll"
	touch_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	touch_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	touch_scroll.scroll_deadzone = int(_px(SCROLL_DEADZONE))
	_p20_scroll = touch_scroll
	box.add_child(touch_scroll)
	_p20_scroll_content = _vbox(8, "DifficultyScrollContent")
	_p20_scroll_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	touch_scroll.add_child(_p20_scroll_content)
	_p20_grid = GridContainer.new()
	_p20_grid.name = "DifficultyGrid"
	_p20_grid.columns = 2
	_p20_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_p20_grid.add_theme_constant_override("h_separation", int(_px(12)))
	_p20_grid.add_theme_constant_override("v_separation", int(_px(12)))
	_p20_scroll_content.add_child(_p20_grid)
	for level in P20Rules.LEVELS:
		_p20_grid.add_child(_build_p20_face(level))
	_p20_blocker = _label("", "WarnLabel", "DifficultyBlocker", true)
	box.add_child(_p20_blocker)
	_p20_foot = _hbox(10, "DifficultyFoot")
	_p20_note = _label("", "MutedLabel", "DifficultyNote", true)
	_p20_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_p20_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_p20_foot.add_child(_p20_note)
	_p20_leave = _button("Back to menu", "DifficultyLeave", _on_p20_leave, "normal", "back")
	_p20_leave.tooltip_text = "Leave to the menu; the choice stays open and nothing is saved."
	_p20_foot.add_child(_p20_leave)
	box.add_child(_p20_foot)
	_make_passive(box)
	return overlay


func _build_p20_face(level: String) -> Control:
	var panel := PanelContainer.new()
	panel.name = "DifficultyFace_" + level
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var color: Color = ThemeScript.WARN if level == P20Rules.HARD else ThemeScript.ACCENT
	var style := StyleBoxFlat.new()
	style.bg_color = ThemeScript.PANEL_RAISED
	style.border_color = color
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
	head.add_child(_icon(P20Text.LEVEL_ICONS[level], color, 26, "DifficultyFaceIcon_" + level))
	var title := _label(P20Text.level_label(level), "SectionLabel", "DifficultyName_" + level, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	box.add_child(head)
	var badge := _label("", "GainLabel", "DifficultySuggested_" + level, true)
	badge.visible = false
	box.add_child(badge)
	box.add_child(_label(P20Text.face_summary(level), "", "DifficultySummary_" + level, true))
	var facts := _label("", "MutedLabel", "DifficultyFacts_" + level, true)
	box.add_child(facts)
	var choose = _button("Choose " + P20Text.level_label(level), "DifficultyChoose_" + level, _on_p20_choose.bind(level),
		"primary" if level == P20Rules.NORMAL else "normal", P20Text.LEVEL_ICONS[level])
	choose.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(choose)
	_p20_faces[level] = {"panel": panel, "badge": badge, "facts": facts, "choose": choose}
	return panel


func _apply_layout() -> void:
	super._apply_layout()
	if _p20_margin == null:
		return
	var logical := get_viewport_rect().size / _ui_scale
	var tight := logical.x < 800.0
	var pad := 8.0 if tight else 12.0
	_p20_margin.add_theme_constant_override("margin_left", int(_px(_insets.x + pad)))
	_p20_margin.add_theme_constant_override("margin_top", int(_px(_insets.y + pad)))
	_p20_margin.add_theme_constant_override("margin_right", int(_px(_insets.z + pad)))
	_p20_margin.add_theme_constant_override("margin_bottom", int(_px(_insets.w + pad)))
	var gutter := 24.0 if tight else 0.0
	var width := minf(1120.0, logical.x - _insets.x - _insets.z - 2.0 * pad - gutter)
	var height := logical.y - _insets.y - _insets.w - 2.0 * pad - gutter
	_p20_dialog.custom_minimum_size = Vector2(_px(maxf(width, 0.0)), _px(maxf(height, 0.0)))
	# The two levels side by side when each keeps 260 logical pixels, else
	# stacked; the faces never force the scroller wider than itself.
	var inner := width - 72.0
	var columns: int = 2 if inner >= 2.0 * 260.0 + 12.0 else 1
	_p20_grid.columns = columns
	var face_width: float = floorf((inner - 12.0 * (columns - 1)) / columns) if columns > 1 else 0.0
	for level in _p20_faces:
		var ui: Dictionary = _p20_faces[level]
		(ui["panel"] as Control).custom_minimum_size = Vector2(_px(face_width), 0)
		ui["choose"].custom_minimum_size = Vector2(0, _px(ThemeScript.TOUCH_TARGET))
	_p20_scroll.custom_minimum_size.y = _px(64) if tight else 0
	# On compact screens the explanatory copy scrolls with the levels; the
	# heading and Back to menu stay fixed with a full touch target.
	var box := _p20_foot.get_parent()
	if tight and _p20_intro.get_parent() == box:
		_p20_intro.reparent(_p20_scroll_content, false)
		_p20_scroll_content.move_child(_p20_intro, 0)
		_p20_note.reparent(_p20_scroll_content, false)
	elif not tight and _p20_intro.get_parent() == _p20_scroll_content:
		_p20_intro.reparent(box, false)
		box.move_child(_p20_intro, 1)
		_p20_note.reparent(_p20_foot, false)
		_p20_foot.move_child(_p20_note, 0)
	_set_button_text(_p20_leave, "Menu" if tight else "Back to menu")
	_p20_leave.custom_minimum_size = Vector2(_px(112 if tight else 150), _px(ThemeScript.TOUCH_TARGET))
	_p20_leave.size_flags_horizontal = Control.SIZE_EXPAND_FILL if tight else Control.SIZE_FILL


# --- Rendering --------------------------------------------------------------------

func _render_p18() -> void:
	super._render_p18()
	_render_p20()


func _render_p20() -> void:
	if _scenario == null or _p20_overlay == null:
		return
	var controller := _p20c()
	var view := controller.get_difficulty_view()
	if controller.get_difficulty_outcome().is_empty():
		# The decision line lasts until the next commit (or a reopen).
		_p20_notice = ""
	_render_p20_modal(controller, view)
	if _p20_region_result != null:
		_set_text(_p20_region_result, _p20_notice)
		_p20_region_result.visible = not _p20_notice.is_empty()
	_apply_details()


func _render_p20_modal(controller: P20Controller, view: Dictionary) -> void:
	var show_modal := _settlement.visible and bool(view.get("pending", false)) and controller.get_phase() == ControllerScript.Phase.READY
	_p20_overlay.visible = show_modal
	if not show_modal:
		return
	var tight := get_viewport_rect().size.x / _ui_scale < 800.0
	var practice := bool(view["practice"])
	_set_text(_p20_kicker, P20Text.modal_kicker(practice))
	_set_text(_p20_intro, P20Text.modal_intro(practice, tight))
	var blocker := str(view.get("blocker", ""))
	for option in view.get("options", []):
		var level := str(option["level"])
		if not _p20_faces.has(level):
			continue
		var ui: Dictionary = _p20_faces[level]
		_set_text(ui["facts"], P20Text.face_facts(option))
		var badge := P20Text.face_badge(level, practice)
		_set_text(ui["badge"], badge)
		_set_variation(ui["badge"], "GainLabel" if level == P20Rules.HARD else "WarnLabel")
		(ui["badge"] as Label).visible = not badge.is_empty()
		_set_button_text(ui["choose"], "Choose " + str(option["label"]))
		ui["choose"].disabled = not blocker.is_empty()
	_set_text(_p20_blocker, blocker)
	_p20_blocker.visible = not blocker.is_empty()
	_set_text(_p20_note, P20Text.modal_note(practice))
	_p20_leave.disabled = controller.is_busy()


## While the difficulty is open the region stays hidden (it is revealed
## next); the decision line shows on the region card.
func _render_region() -> void:
	super._render_region()
	if _region_card == null or _scenario == null:
		return
	if _p20c().has_pending_difficulty():
		_region_card.visible = false


## A run founded with the Ambitions closed shows no Ambition card.
func _render_p19_card(controller: P19Controller, view: Dictionary) -> void:
	if bool(view.get("locked", false)):
		_p19_card.visible = false
		return
	super._render_p19_card(controller, view)


func _render_p19_chronicle(controller: P19Controller, view: Dictionary) -> void:
	if bool(view.get("locked", false)):
		if _p19_chronicle_card != null:
			_p19_chronicle_card.visible = false
		return
	super._render_p19_chronicle(controller, view)


## The Proving Ground card: its short state, the three objectives, the
## suggested route (Hard and the recommended goal only) and Restart.
func _render_p19_trial(controller: P19Controller, view: Dictionary) -> void:
	var trial := controller.get_trial_view()
	_p19_trial_card.visible = not trial.is_empty()
	if trial.is_empty():
		return
	_set_text(_p19_trial_short, P20Text.trial_short(trial, view))
	_set_text(_p20_trial_objectives, P20Text.trial_objectives(trial))
	_set_text(_p19_trial_goal, P20Text.trial_goal(trial, view))
	var guide := P20Text.trial_guide(trial)
	_set_text(_p19_trial_guide, guide)
	_p19_trial_guide.visible = not guide.is_empty()
	var tuned := str(trial["family"]) == str(trial["recommended"]) and str(trial["level"]) == str(trial["recommended_level"])
	_set_variation(_p19_trial_guide, "ValueLabel" if tuned else "WarnLabel")
	_p19_trial_suggest.disabled = not tuned or str(trial["status"]) != "active" or not controller.can_seal()
	_p19_trial_restart.disabled = not controller.can_restart_challenge()
	var end := P20Text.trial_end(trial)
	_set_text(_p19_trial_end, end)
	_p19_trial_end.visible = not end.is_empty()
	_set_variation(_p19_trial_end, "GainLabel" if trial["status"] == "complete" else "WarnLabel")


## The Ambition choice in the Proving Ground names the Proving Ground.
func _render_p19_modal(controller: P19Controller, view: Dictionary) -> void:
	super._render_p19_modal(controller, view)
	if not _p19_modal_open() or not controller.is_trial():
		return
	var tight := get_viewport_rect().size.x / _ui_scale < 800.0
	_set_text(_p19_intro, P20Text.ambition_intro(tight))
	for family in _p19_faces:
		var locked: Label = _p19_faces[family]["locked"]
		if locked.visible:
			_set_text(locked, P20Text.ambition_locked_line())
	_set_text(_p19_note, P20Text.ambition_decline_note())


## The difficulty comes before the region, the Ambition and the first card:
## the card choice stays closed while it is open.
func _render_card_modal(controller: P18Controller) -> void:
	super._render_card_modal(controller)
	var c := controller as P20Controller
	if c != null and c.has_pending_difficulty():
		_p18_overlay.visible = false


func _render_score_card() -> void:
	super._render_score_card()
	if _scenario == null or _p20_chip == null:
		return
	var controller := _p20c()
	var run := controller.get_run()
	var view := controller.get_difficulty_view()
	var shown := not run.is_empty() and not view.is_empty() and bool(view["hard_open"]) and not bool(view["pending"])
	if shown:
		var hard := P20Text.is_hard(view)
		_set_chip(_p20_chip, P20Text.LEVEL_ICONS[str(view["applied"])], ThemeScript.WARN if hard else ThemeScript.MUTED, P20Text.chip_text(view),
			"ChipWarnLabel" if hard else "ChipMutedLabel")
	else:
		_p20_chip.visible = false
	if run.is_empty() or not P20Text.is_hard(view):
		return
	var score := controller.get_score_view()
	if not score.is_empty():
		_set_text(_score_title, P20Text.score_title(score, int(run["serial"]), controller.is_terminal(), controller.is_practice()))


## World Pressure on Hard: the effective value and the base it comes from.
func _render_crises() -> void:
	super._render_crises()
	if _scenario == null or _scenario.is_terminal():
		return
	var text := P20Text.pressure_chip(_crisis().get_world_pressure())
	if not text.is_empty():
		_set_chip(_crisis_chip, "hourglass", ThemeScript.WARN, text, "ChipWarnLabel")


## The month's Hard extras, only when Hard adds any (they are already in the
## Unrest and Legitimacy chips).
func _render_politics() -> void:
	super._render_politics()
	if _p20_politics_chip == null:
		return
	var month: Dictionary = _political().get_political_forecast() if _scenario != null and _politics_card.visible else {}
	_set_chip(_p20_politics_chip, "warn", ThemeScript.WARN, P20Text.politics_chip(month), "ChipWarnLabel")
	var note := P20Text.politics_note(month)
	_set_text(_p20_politics_note, note)
	_p20_politics_note.visible = not note.is_empty()


## P19's Seal; an open difficulty or an ended Proving Ground keeps it off.
func _render_seal(planning: bool, busy: bool, baseline: StateScript, ov: Dictionary, pending: Dictionary) -> void:
	super._render_seal(planning, busy, baseline, ov, pending)
	if _scenario == null:
		return
	var controller := _p20c()
	if controller.has_pending_difficulty():
		_seal_button.disabled = true
		_set_text(_seal_hint, P20Text.seal_hint_pending())
		return
	if controller.is_region_reveal_pending():
		return
	var trial := controller.get_trial_view()
	if not trial.is_empty() and trial["status"] != "active":
		_seal_button.disabled = true
		_set_text(_seal_hint, P20Text.trial_end(trial))


func _p20_modal_open() -> bool:
	return _p20_overlay != null and _p20_overlay.visible


func _on_p20_choose(level: String) -> void:
	if _scenario == null or not _p20_modal_open() or _overlay.visible or _report_open():
		return
	var controller := _p20c()
	var view := controller.get_difficulty_view()
	if not bool(view.get("pending", false)) or not str(view.get("blocker", "")).is_empty():
		return
	for option in view.get("options", []):
		if str(option["level"]) == level:
			_ask(P20Text.choose_question(option, bool(view["practice"])), "Play on %s" % option["label"], _confirm_p20.bind(controller, view["token"], level))
			return


## Saves the decision named by token; shown only once it is saved.
func _confirm_p20(selected: P20Controller, token: Dictionary, level: String) -> void:
	if selected != _scenario:
		return
	if selected.choose_difficulty(token, level):
		_p20_notice = P20Text.decided_line(selected.get_difficulty_view())
		var carry := _carry_line(selected.get_plan_carry())
		if not carry.is_empty():
			_p20_notice += " " + carry
	else:
		_p20_notice = ""
		_notice = "The difficulty was not saved: " + "; ".join(PackedStringArray(selected.get_difficulty_errors()))
	_refresh()


## Back to menu: the choice stays open (nothing is saved or bypassed).
func _on_p20_leave() -> void:
	if not _p20_modal_open() or _overlay.visible or _report_open():
		return
	_ask_switch()


## In the Proving Ground the Ambition questions name it.
func _on_p19_choose(family: String, tier: int) -> void:
	if _scenario == null or not _p20c().is_trial():
		super._on_p19_choose(family, tier)
		return
	if not _p19_modal_open() or _overlay.visible or _report_open():
		return
	var controller := _p20c()
	var view := controller.get_ambition_view()
	if not bool(view.get("pending", false)) or not str(view.get("blocker", "")).is_empty():
		return
	for option in view.get("options", []):
		if str(option["family"]) == family and tier >= 1 and tier <= int(option["unlocked"]):
			_ask(P20Text.ambition_choose_question(option, tier), "Commit to Tier %s" % P19Text.tier_label(tier),
				_confirm_p19.bind(controller, view["token"], family, tier))
			return


func _on_p19_decline() -> void:
	if _scenario == null or not _p20c().is_trial():
		super._on_p19_decline()
		return
	if not _p19_modal_open() or _overlay.visible or _report_open():
		return
	var controller := _p20c()
	var view := controller.get_ambition_view()
	if not bool(view.get("pending", false)) or not str(view.get("blocker", "")).is_empty():
		return
	_ask(P20Text.ambition_decline_question(), "No Ambition", _confirm_p19.bind(controller, view["token"], P19Ambitions.NONE, 0))


## The dialog belongs to the settlement: leaving from it (Back to menu) hides
## it with the settlement; the choice stays open in the save.
func _return_to_selector() -> void:
	super._return_to_selector()
	if _p20_overlay != null:
		_p20_overlay.visible = false


## Back on the difficulty choice leaves to the menu (it stays open).
func go_back() -> void:
	if _p20_modal_open() and not _overlay.visible and not _report_open():
		_on_p20_leave()
		return
	super.go_back()


# --- Runs, Chronicle and report --------------------------------------------------

func _render_run_end() -> void:
	super._render_run_end()
	var controller := _p20c()
	if not controller.is_terminal():
		return
	if controller.is_practice():
		_set_text(_end_reason, P20Text.trial_end({"status": "overthrown"}))
		_set_text(_end_record, P20Text.practice_record_line())
		_set_variation(_end_record, "ValueLabel")
		return
	var run := controller.get_run()
	var view := controller.get_difficulty_view()
	_set_text(_end_title, P20Text.end_title(str(run["status"]), int(view["base_total"]), int(view["final_score"]), str(view["applied"])))
	var profile := controller.get_profile_view()
	var text := P20Text.award_line(controller.get_award(), controller.get_ambition_view(), controller.get_award_preview(), controller.get_final_state(),
		int(profile["balance"]), profile.get("achievements", {}))
	if text.is_empty():
		text = "The final score, its Legacy Points and any Ambition reward are being saved."
	if not _run_notice.is_empty():
		text += "\n" + _run_notice
	_set_text(_end_record, text)


func _new_run(selected: ChronicleController, token: int, abandon: bool) -> void:
	_p20_notice = ""
	super._new_run(selected, token, abandon)


func _restart_challenge(selected: LegacyController, token: int) -> void:
	_p20_notice = ""
	super._restart_challenge(selected, token)


func _ask_new_run() -> void:
	if _scenario != null and _p20c().is_trial() and _scenario.is_terminal() and _scenario.get_phase() == ControllerScript.Phase.READY \
			and not _overlay.visible and not _report_open():
		var controller := _p20c()
		_ask(P20Text.trial_again_question(), "Try again", _new_run.bind(controller, controller.get_seal_token(), false))
		return
	super._ask_new_run()


## The Proving Ground restarts after a confirmation (from Overview or the
## card dialog); abandoning a Normal or Hard run names what it forfeits.
func _ask_restart() -> void:
	if _scenario == null or _scenario.get_phase() != ControllerScript.Phase.READY or _overlay.visible or _report_open():
		return
	var controller := _p20c()
	if controller.is_trial():
		if controller.can_restart_challenge():
			_ask(P20Text.trial_restart_question(), "Restart challenge", _restart_challenge.bind(controller, controller.get_seal_token()))
		return
	if not controller.is_terminal() and not controller.region_restart_blocked():
		var run := controller.get_run()
		_ask(P20Text.abandon_question(int(run["serial"]), int(run["total"]), controller.get_ambition_view(), controller.get_difficulty_view()), "Abandon run",
			_new_run.bind(controller, controller.get_seal_token(), true))
		return
	super._ask_restart()


func _render_chronicle_objective(baseline: StateScript) -> void:
	super._render_chronicle_objective(baseline)
	var controller := _p20c()
	var run := controller.get_run()
	if baseline == null or run.is_empty():
		return
	var view := controller.get_difficulty_view()
	if controller.is_practice():
		var trial := controller.get_trial_view()
		if not trial.is_empty():
			var ambition := controller.get_ambition_view()
			_objective.text = P20Text.trial_goal(trial, ambition)
			_set_text(_objective_short, P20Text.trial_short(trial, ambition))
	elif str(run["status"]) == "active":
		_objective.text = P20Text.objective(controller.get_region_view(), view)
		_set_text(_objective_short, P20Text.objective_short(view))
	if P20Text.is_hard(view):
		_title.text += "  ·  HARD"


## The run's difficulty with base and final score; each record's difficulty.
func _render_chronicle() -> void:
	super._render_chronicle()
	if _scenario == null or _p20_chronicle_card == null:
		return
	var controller := _p20c()
	var view := controller.get_difficulty_view()
	var shown := not view.is_empty() and bool(view["hard_open"])
	_p20_chronicle_card.visible = shown
	if shown:
		_set_text(_p20_chronicle_text, P20Text.chronicle_line(view))
	if P20Text.is_hard(view) and not controller.get_run().is_empty():
		_set_text(_chronicle_score, "%s → %s" % [ChronicleFeedback.number(int(view["base_total"])), ChronicleFeedback.number(int(view["final_score"]))])
	if _history_card.visible and not controller.is_practice():
		_set_text(_history_label, P20Text.records_text(controller.get_records()))


## P19's report plus the sealed Hard month.
func _fill_report(model: Dictionary) -> void:
	super._fill_report(model)
	var text := P20Text.report_line(_scenario.get_last_outcome().get("difficulty", {}))
	if text.is_empty():
		return
	var card := _report_card("Difficulty", "ReportDifficulty", "hourglass")
	_report_row(_body(card), "ReportDifficultyRow", "warn", ThemeScript.WARN, text)


## Debug: the compact P20 replay next to the P19 one, run only when asked.
func _build_debug() -> Control:
	var page := super._build_debug()
	var card := _card("P20 difficulty replay", "P20ReplayCard")
	var body := _body(card)
	var row := _hbox(10)
	_p20_replay_run = _button("P20 difficulty replay", "P20ReplayRun", _on_p20_replay_pressed, "normal")
	row.add_child(_p20_replay_run)
	_p20_replay_label = _label(_p20_replay_text, "DebugLabel", "P20ReplayStatus", true)
	_p20_replay_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_p20_replay_label)
	body.add_child(row)
	body.add_child(_label("In-memory compact P20 replay: the Proving Ground run %d on Hard (Normal shown choosable first) with %s I, the genuine warm-up cards and the suggested plan, %d Seals until secured and %d more, every generation reopened through the P20 codec, each month's Hard World Pressure and x1.5 final score checked, run twice; it never opens a save. SELF-MATCH means not yet pinned. The full P20 replay runs only in its own process." % [
		P20Replay.TRIAL_SERIAL, P19Ambitions.LABELS[P20Replay.TRIAL_FAMILY], P20Compact.EXPECTED_SEALS, P20Replay.SECURED_MONTHS], "DebugLabel", "P20ReplayNote", true))
	page.add_child(card)
	var earlier := page.find_child("P19ReplayCard", false, false) as Control
	page.move_child(card, earlier.get_index() + 1 if earlier != null else page.get_child_count() - 1)
	return page


func get_p20_replay_result() -> Dictionary:
	return _p20_replay_result


## Runs the compact replay once; only its own status line is updated (no page
## refresh), and a second press while it runs is ignored.
func _on_p20_replay_pressed() -> void:
	if _p20_replay_run == null or _p20_replay_run.disabled:
		return
	_p20_replay_run.disabled = true
	_p20_replay_text = "P20 difficulty replay: running"
	_set_text(_p20_replay_label, _p20_replay_text)
	await get_tree().process_frame
	_p20_replay_result = P20Compact.run()
	_p20_replay_text = P20Compact.format_status(_p20_replay_result)
	_set_text(_p20_replay_label, _p20_replay_text)
	_p20_replay_run.disabled = false


func _render_debug(baseline: StateScript) -> void:
	super._render_debug(baseline)
	if _p20_replay_label != null:
		_set_text(_p20_replay_label, _p20_replay_text)
	if _scenario == null:
		return
	var view := _p20c().get_difficulty_view()
	view.erase("options")
	_set_text(_save_label, _save_label.text + "\np20 difficulty: " + JSON.stringify(view, "", true))
