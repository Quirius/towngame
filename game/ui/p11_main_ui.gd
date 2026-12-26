extends "res://ui/p10_main_ui.gd"
## P11 Legacy on the P10 pages: the same Chronicle, score, governing,
## political and crisis pages and landscape layout over P11 slots, a Legacy
## card on Overview and the award on the end-of-run card, plus one top-level
## selector with four clear choices:
##   Normal      the real, endless, scored P11 settlement;
##   Legacy      the real profile: balance, the four talents with rank, exact
##               price and benefit, why a purchase is unavailable, the last
##               finished run and Start next settlement;
##   Challenges  every challenge in one flat, scrolling list: the Legacy
##               challenge (practice profile, in this scene) and the earlier
##               Score, Governance, Compound crisis, Political crisis, Hard
##               winter, Heating and Construction challenges, each opened
##               directly in its own unchanged scene and save;
##   Archive     the earlier Normal settlements (P10 down to P5), each opened
##               directly in its own scene and save.
## Back from any challenge or archived settlement returns straight to its
## menu here (P11Route: one bounded scene entry, consumed once); Back on a
## menu returns to the top; Back at the top asks to close. Opening a menu or
## the Legacy screen never creates a run. Debug keeps every earlier replay
## and adds the P11 Legacy replay.
##
## Ledger polish (docs/UI_POLISH.md; presentation only, this scene only): the
## P11 ledger theme and buttons (p11_ledger_theme.gd, p11_tap_button.gd);
## a status bar with the way back to the menus, the month and season, people,
## the action point and each resource's saved stock with its exact signed
## change if this plan is sealed; seven full-size tabs with icons; an
## Overview that leads with what needs attention, then compact cards whose
## key values are chips (icon, exact value, sign and arrow) and whose longer
## explanations open with Details (UI state only, never saved); one-line menu
## cards with their full guidance under Details; rank pips on Legacy.
const LegacyController := preload("res://app/p11_month_controller.gd")
const LegacySlot := preload("res://domain/p11_state.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const LegacyFeedback := preload("res://ui/p11_feedback.gd")
const LegacyReplay := preload("res://app/p11_replay_diagnostic.gd")
const LegacyProfile := preload("res://app/p11_profile.gd")
const LedgerTheme := preload("res://ui/p11_ledger_theme.gd")
const LedgerButton := preload("res://ui/p11_tap_button.gd")
const SELF_SCENE := "res://ui/p11_main.tscn"
const HOME := "home"
const CHALLENGES := "challenges"
const ARCHIVE := "archive"
const LEGACY_VIEW := "legacy"
const VIEW_TITLES := {"home": "Choose how to play", "challenges": "Challenges", "archive": "Archive · earlier Normal settlements"}
## [id, title, badge, scene ("" = this scene), slot key, icon, description, one-line summary] in menu order.
const CHALLENGE_ENTRIES := [
	["legacy", "Legacy challenge", "LEGACY · PRACTICE", "", "challenge", "crown",
		"One Seal from defeat in a long scored run: be overthrown, earn practice Legacy Points once, buy Preparedness for 5 LP and start the next settlement with 5 more Food. Its own practice profile; your real Legacy never changes.",
		"Practise an overthrow, earn LP once, buy Preparedness."],
	["scoring", "Score challenge", "SCORE", "res://ui/p10_main.tscn", "scoring", "laurel",
		"June 1252, the old lord's burdens: score at least 150 points in three sealed months.",
		"June 1252: 150 points in three sealed months."],
	["governance", "Governance challenge", "GOVERNANCE", "res://ui/p9_main.tscn", "governance", "policy",
		"June 1252. Very high taxes and strict rations: ease the burden, feed the town and rebuild the treasury.",
		"June 1252: ease harsh taxes and rations, refill the treasury."],
	["compound", "Compound crisis", "CRISES", "res://ui/p8_main.tscn", "compound", "storm",
		"March 1256, world pressure 72. Drought, storms and an epidemic at once: get through them, then hold three calm, fully supplied months.",
		"March 1256: drought, storms and an epidemic at once."],
	["crisis", "Political crisis", "POLITICS", "res://ui/p7_main.tscn", "crisis", "scales",
		"March 1250. Unrest 92, Legitimacy 25: calm the town for three safe, fully supplied months in a row.",
		"March 1250: Unrest 92. Three calm, supplied months."],
	["winter", "Hard winter", "SEASONS", "res://ui/p6_main.tscn", "winter", "snow",
		"October 1250. A harsh winter is coming: keep food and heat met from December to February.",
		"October 1250: keep food and heat met all winter."],
	["heating", "Heating shortage", "HEATING", "res://ui/p5_main.tscn", "heating", "wood",
		"Restore food and heat for three months in a row and finish the stalled Farm.",
		"Three supplied months in a row; finish the Farm."],
	["construction", "Construction", "CONSTRUCTION", "res://ui/p5_main.tscn", "construction", "build",
		"Finish the Farm and Quarry while meeting household needs every month.",
		"Finish the Farm and Quarry; meet every need."],
]
## [id, title, badge, scene, description, one-line summary] of the earlier Normal settlements.
const ARCHIVE_ENTRIES := [
	["p10", "Scored Normal", "CHRONICLE", "res://ui/p10_main.tscn",
		"The scored, endless run with its Chronicle and run records, from before Legacy. It earns no Legacy Points.",
		"Scored run with its Chronicle; no Legacy Points."],
	["p9", "Governed Normal", "POLICIES", "res://ui/p9_main.tscn", "The endless settlement with taxes, rationing and immigration policies.",
		"Endless, with taxes, rationing and immigration."],
	["p8", "Crisis Normal", "CRISES", "res://ui/p8_main.tscn", "The endless settlement with droughts, storms and epidemics.",
		"Endless, with droughts, storms and epidemics."],
	["p7", "Political Normal", "POLITICS", "res://ui/p7_main.tscn", "The endless settlement with Unrest, Legitimacy and the monthly overthrow risk.",
		"Endless, with Unrest and the overthrow risk."],
	["p6", "Seasonal Normal", "SEASONS", "res://ui/p6_main.tscn", "The endless settlement with seasons and known monthly weather.",
		"Endless, with seasons and known weather."],
	["p5", "First sandbox", "SANDBOX", "res://ui/p5_main.tscn", "The first endless sandbox with jobs, homes and projects.",
		"The first sandbox: jobs, homes and projects."],
]
## Rail icons of the P11 tabs (the earlier scenes keep theirs).
const NAV_ICONS := {"NavOverview": "home", "NavPeople": "people", "NavProjects": "build", "NavEconomy": "coin",
	"NavGovernance": "policy", "NavChronicle": "book", "NavDebug": "gear"}
const SEASON_ICONS := {"spring": "sprout", "summer": "drought", "autumn": "leaf", "winter": "snow"}
const DETAILS_TEXT := "Details"
const HIDE_TEXT := "Hide"

var _view := HOME
## Menu shown after leaving the open settlement.
var _leave_view := HOME
var _legacy_key := "normal"
var _legacy_desk: LegacyController = null
var _legacy_notice := ""
var _menu_title: Label
var _menu_intro: Label
var _menu_back
var _menu_scroll: ScrollContainer
var _views: Dictionary = {}
var _home_legacy: Label
var _menu_buttons: Array = []
var _legacy_title: Label
var _legacy_badge: Label
var _legacy_balance: Label
var _legacy_status: Label
var _legacy_notice_label: Label
var _legacy_play
var _legacy_retry
var _legacy_run: Label
var _legacy_history: Label
var _talent_ui: Dictionary = {}
var _legacy_card: PanelContainer
var _legacy_card_title: Label
var _legacy_card_ranks: Label
var _legacy_card_bonus: Label
var _legacy_card_prepared: Label
var _open_legacy_button
var _legacy_replay_label: Label
var _legacy_replay_text := "Legacy replay: not run"
var _legacy_replay_result: Dictionary = {}
# Ledger polish (presentation only).
## Details key -> PanelContainer of secondary text, its toggle and open state
## (UI state only: never saved, never part of a plan).
var _details_panels: Dictionary = {}
var _details_buttons: Dictionary = {}
var _details_open: Dictionary = {}
## Resource -> {icon, label} of the signed change in the status bar.
var _header_delta: Dictionary = {}
var _header_has_forecast := false
var _header_season_icon
var _objective_short: Label
var _score_chip: PanelContainer
var _legacy_award_chip: PanelContainer
var _legacy_none_chip: PanelContainer
var _talent_chips: Dictionary = {}
var _crisis_chip: PanelContainer
var _unrest_chip: PanelContainer
var _legitimacy_chip: PanelContainer
var _risk_chip: PanelContainer
var _policy_chips: HFlowContainer
var _coin_chip: PanelContainer
var _withheld_chip: PanelContainer
var _newcomer_chip: PanelContainer
var _grievance_chip: PanelContainer
var _season_icon
var _food_work_chip: PanelContainer
var _heating_chip: PanelContainer
var _conditions: GridContainer
var _family_grid: GridContainer
var _eco_need_bars: Dictionary = {}


func _init() -> void:
	save_root = LegacyController.P11_ROOT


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
		var policies := PolicyReplay.run()
		print("towngame P9 policy replay diagnostic: ", JSON.stringify(PolicyReplay.summary(policies)))
		var chronicle := ChronicleReplay.run()
		print("towngame P10 chronicle replay diagnostic: ", JSON.stringify(ChronicleReplay.summary(chronicle)))
		var legacy := LegacyReplay.run()
		print("towngame P11 legacy replay diagnostic: ", JSON.stringify(LegacyReplay.summary(legacy)))
		get_tree().quit(0 if result.ok and seasonal.ok and political.ok and crises.ok and policies.ok and chronicle.ok and legacy.ok else 1)
		return
	super._ready()


# --- Menus -----------------------------------------------------------------------------

func _build_selector() -> Control:
	var list := _vbox(10, "ScenarioSelector")
	var heading := _hbox(12, "MenuHead")
	heading.add_child(_icon("home", ThemeScript.ACCENT, 34))
	heading.add_child(_label("TownGame", "NumberLabel"))
	_menu_title = _label("", "SectionLabel", "MenuTitle")
	heading.add_child(_menu_title)
	heading.add_child(_spacer())
	_menu_back = _button("Back", "MenuBack", _on_menu_back, "normal", "up")
	heading.add_child(_menu_back)
	list.add_child(heading)
	_menu_intro = _label("", "MutedLabel", "MenuIntro", true)
	list.add_child(_menu_intro)
	var touch_scroll := ScrollScript.new()
	touch_scroll.drag_deadzone = _px(SCROLL_DEADZONE)
	touch_scroll.name = "MenuScroll"
	touch_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	touch_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	touch_scroll.scroll_deadzone = int(_px(SCROLL_DEADZONE))
	_menu_scroll = touch_scroll
	list.add_child(touch_scroll)
	var pages := _vbox(10, "MenuPages")
	pages.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	touch_scroll.add_child(pages)
	_views[HOME] = _build_home()
	_views[CHALLENGES] = _build_challenges()
	_views[ARCHIVE] = _build_archive()
	_views[LEGACY_VIEW] = _build_legacy()
	for key in _views:
		pages.add_child(_views[key])
	_make_passive(pages)
	return list


## One menu card: the choice as a full-size button, a ledger kicker and a
## one-line summary; the full guidance (id + "_info", unchanged text) opens
## with its Details toggle.
func _menu_card(id: String, title: String, badge: String, summary: String, text: String, handler: Callable, style: String, icon_kind: String) -> Control:
	var card := _card("", "Card_" + id)
	var row := _hbox(14)
	var button = _button(title, id, handler, style, icon_kind)
	button.custom_minimum_size.x = _px(240)
	button.left_aligned = true
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(button)
	_menu_buttons.append(button)
	row.add_child(_details_button("menu_" + id))
	_body(card).add_child(row)
	var info := _hbox(8)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_child(_kicker(badge, id + "_badge"))
	var summary_label := _label(summary, "MutedLabel", id + "_summary", true)
	summary_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_child(summary_label)
	_body(card).add_child(info)
	_details_box("menu_" + id, _body(card)).add_child(_label(text, "MutedLabel", id + "_info", true))
	return card


func _build_home() -> Control:
	var view := _vbox(10, "HomeView")
	var grid := _grid("HomeGrid", NARROW_WIDTH)
	grid.add_child(_menu_card("Home_normal", "Normal", "YOUR SETTLEMENT", "Endless and scored; an overthrow earns Legacy Points.",
		"Endless and scored from March 1250. When you are overthrown, the final score earns Legacy Points once.", _choose.bind("normal"), "primary", "home"))
	var legacy := _menu_card("Home_legacy", "Legacy", "TALENTS", "Four permanent talents, bought between settlements.",
		"Spend Legacy Points between settlements on four permanent talents.", _show_legacy.bind("normal"), "normal", "crown")
	grid.add_child(legacy)
	grid.add_child(_menu_card("Home_challenges", "Challenges", "%d CHALLENGES" % CHALLENGE_ENTRIES.size(), "Every challenge in one list.",
		"Every challenge in one list, from the Legacy challenge to Construction.", _show_view.bind(CHALLENGES), "normal", "warn"))
	grid.add_child(_menu_card("Home_archive", "Archive", "EARLIER SETTLEMENTS", "Earlier Normal settlements, kept as saved.",
		"Earlier Normal settlements, each kept exactly as saved.", _show_view.bind(ARCHIVE), "normal", "book"))
	view.add_child(grid)
	# The balance sits on the Legacy card itself.
	_home_legacy = _label("", "ChipLabel", "HomeLegacy", true)
	legacy.find_child("Home_legacy_summary", true, false).get_parent().add_child(_home_legacy)
	return view


func _build_challenges() -> Control:
	var view := _vbox(10, "ChallengesView")
	var grid := _grid("ChallengeGrid", NARROW_WIDTH)
	for entry in CHALLENGE_ENTRIES:
		var handler: Callable = _open_elsewhere.bind(entry[3], entry[4], CHALLENGES)
		if (entry[3] as String).is_empty():
			handler = _choose.bind(entry[4])
		grid.add_child(_menu_card("Challenge_" + entry[0], entry[1], entry[2], entry[7], entry[6], handler, "normal", entry[5]))
	view.add_child(grid)
	return view


func _build_archive() -> Control:
	var view := _vbox(10, "ArchiveView")
	var grid := _grid("ArchiveGrid", NARROW_WIDTH)
	for entry in ARCHIVE_ENTRIES:
		grid.add_child(_menu_card("Archive_" + entry[0], entry[1], entry[2], entry[5], entry[4], _open_elsewhere.bind(entry[3], "normal", ARCHIVE),
			"normal", "home"))
	view.add_child(grid)
	return view


func _build_legacy() -> Control:
	var view := _vbox(10, "LegacyView")
	var profile := _card("", "LegacyProfileCard")
	var body := _body(profile)
	var head := _hbox(10)
	head.add_child(_icon("crown", ThemeScript.ACCENT, 30))
	_legacy_title = _label("", "SectionLabel", "LegacyTitle", true)
	head.add_child(_legacy_title)
	_legacy_badge = _label("", "BadgeLabel", "LegacyBadge")
	head.add_child(_legacy_badge)
	_legacy_balance = _label("", "NumberLabel", "LegacyBalance")
	head.add_child(_legacy_balance)
	body.add_child(head)
	_legacy_status = _label("", "", "LegacyStatus", true)
	body.add_child(_legacy_status)
	_legacy_notice_label = _label("", "WarnLabel", "LegacyNotice", true)
	body.add_child(_legacy_notice_label)
	var actions := _flow("LegacyActions")
	_legacy_play = _button("Start next settlement", "LegacyPlay", _on_legacy_play, "primary", "next")
	actions.add_child(_legacy_play)
	_legacy_retry = _button("Save Legacy Points again", "LegacyRetry", _on_legacy_retry, "normal", "check")
	actions.add_child(_legacy_retry)
	body.add_child(actions)
	view.add_child(profile)
	var grid := _grid("TalentGrid", NARROW_WIDTH)
	for talent in Legacy.TALENTS:
		var card := _card("", "Talent_" + talent)
		var box := _body(card)
		var row := _hbox(10)
		row.add_child(_icon(Legacy.TALENT_ICONS[talent], ThemeScript.ACCENT, 26))
		row.add_child(_label(Legacy.TALENT_LABELS[talent], "SectionLabel", "TalentName_" + talent, true))
		var rank := _label("", "ValueLabel", "TalentRank_" + talent)
		row.add_child(rank)
		box.add_child(row)
		# One pip per rank: filled for every rank owned (the words say it too).
		var pips := SegmentBarScript.new()
		pips.name = "TalentPips_" + talent
		pips.ui_scale = _ui_scale
		pips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pips.custom_minimum_size = Vector2(_px(60), _px(12))
		box.add_child(pips)
		var benefit := _label("", "", "TalentBenefit_" + talent, true)
		box.add_child(benefit)
		var buy = _button("", "Buy_" + talent, _ask_purchase.bind(talent), "normal", "up")
		buy.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		box.add_child(buy)
		var reason := _label("", "MutedLabel", "TalentReason_" + talent, true)
		box.add_child(reason)
		grid.add_child(card)
		_talent_ui[talent] = {"rank": rank, "pips": pips, "benefit": benefit, "buy": buy, "reason": reason}
	view.add_child(grid)
	var run := _card("Finished runs", "LegacyRunCard", "laurel")
	var run_head := _body(run).get_child(0)
	run_head.add_child(_spacer())
	run_head.add_child(_details_button("legacy_rules"))
	_legacy_run = _label("", "", "LegacyRun", true)
	_body(run).add_child(_legacy_run)
	_legacy_history = _label("", "MutedLabel", "LegacyHistory", true)
	_body(run).add_child(_legacy_history)
	_details_box("legacy_rules", _body(run)).add_child(_label(LegacyFeedback.rules_line(), "MutedLabel", "LegacyRules", true))
	view.add_child(run)
	return view


## Shows one menu (navigation only: nothing is opened or written, except
## that the Legacy screen saves a pending award, see _render_legacy()).
func _show_view(view: String) -> void:
	if _selector == null or not _views.has(view) or (_overlay != null and _overlay.visible):
		return
	_view = view
	for key in _views:
		(_views[key] as Control).visible = key == view
	(_menu_scroll as ScrollScript).stop_inertia("navigation")
	_menu_scroll.scroll_vertical = 0
	_render_menu()


func current_view() -> String:
	return _view if _selector != null and _selector.visible else ""


func _parent_view() -> String:
	if _view == LEGACY_VIEW and _legacy_key == "challenge":
		return CHALLENGES
	return HOME


func _on_menu_back() -> void:
	if _selector.visible and not _overlay.visible and _view != HOME:
		_show_view(_parent_view())


func _render_menu() -> void:
	if _menu_title == null:
		return
	_render_menu_view()
	_apply_details()


func _render_menu_view() -> void:
	_menu_back.visible = _view != HOME
	if _view == LEGACY_VIEW:
		_set_text(_menu_title, LegacyFeedback.profile_name(_legacy_key))
		_set_text(_menu_intro, "Practice only: this profile, its runs and its Legacy Points are separate from your real Legacy." if _legacy_key == "challenge"
			else "Legacy Points are earned once per ended Normal settlement and spent here, between settlements.")
		_render_legacy()
		return
	_set_text(_menu_title, VIEW_TITLES[_view])
	match _view:
		HOME:
			_set_text(_menu_intro, "Each settlement saves separately. Leaving never ends a run; only an overthrow does, or an abandonment you confirm.")
			var profile := LegacyProfile.new(LegacyController.profile_directory_of("normal", save_root), "normal", storage_io)
			_set_text(_home_legacy, ("Legacy: %s to spend." % LegacyFeedback.lp(profile.balance())) if profile.reload() else "Legacy cannot be read right now.")
		CHALLENGES:
			_set_text(_menu_intro, "All challenges in one place. Each opens directly with its own save; Back returns here.")
		ARCHIVE:
			_set_text(_menu_intro, "Earlier Normal settlements, kept exactly as saved and never changed by going back. They earn no Legacy Points.")


## Opens an earlier settlement directly in its own scene (navigation only).
func _open_elsewhere(scene: String, key: String, view: String) -> void:
	if not _selector.visible or _overlay.visible:
		return
	_leave_view = view
	Route.go(self, route_handler, scene, key, _self_scene(), view)


## The scene an opened earlier settlement returns to.
func _self_scene() -> String:
	return SELF_SCENE


## A P11 entry: the menu an earlier settlement returns to. Since P12 an
## entry that names one of this scene's slots (opened from the P12 menus)
## opens it directly, and its Back returns to the P12 menu; an entry without
## a key behaves exactly as before.
func _follow_route_entry() -> void:
	var entry := Route.take(self)
	if entry.is_empty():
		return
	var key := str(entry.get("key", ""))
	if not key.is_empty() and _is_slot_key(key):
		_choose(key)
		if _scenario != null:
			_route_back = entry
		return
	_show_view(str(entry.get("view", HOME)))


## Slot keys this scene opens (P11: the Legacy profiles).
func _is_slot_key(key: String) -> bool:
	return Legacy.PROFILES.has(key)


## The controller of one of this scene's slots (P11 Legacy).
func _new_legacy_desk(key: String) -> LegacyController:
	return LegacyController.new(key, save_root, storage_io)


func _choose(key: String) -> void:
	if not _selector.visible or not _is_slot_key(key) or _overlay.visible:
		return
	_leave_view = HOME if key == "normal" else CHALLENGES
	_scenario = _new_legacy_desk(key)
	_controller = _scenario
	_scenario.open()
	_selector.hide()
	_settlement.show()
	_show_raw = false
	_seal_locked = false
	_policy_notice_text = ""
	_run_notice = ""
	_reset_timeline()
	show_overview()


func _return_to_selector() -> void:
	super._return_to_selector()
	if _menu_title != null:
		_show_view(_leave_view)


## Back closes a dialog, then leaves a menu for its parent; at the top it asks
## to close.
func go_back() -> void:
	if _selector != null and _selector.visible and not _report_open():
		if _overlay.visible:
			_on_confirm_cancel()
		elif _view != HOME:
			_show_view(_parent_view())
		else:
			_quit()
		return
	super.go_back()


func _apply_layout() -> void:
	super._apply_layout()
	if _header_row != null:
		_header_row.add_theme_constant_override("separation", int(_px(10)))
	_fit_rail()
	_fit_header()
	# Grid columns come from the measured widths of their cards (the inherited
	# People breakpoint assumed the full viewport, so wide safe insets could
	# force the fixed shell wider than the screen).
	_fit_layout()
	if _menu_scroll == null:
		return
	for button in _menu_buttons:
		button.custom_minimum_size = Vector2(_px(200.0 if _narrow else 240.0), _px(52.0 if _compact else ThemeScript.TOUCH_TARGET))


# --- Legacy screen -----------------------------------------------------------------------

func _show_legacy(key: String) -> void:
	if _selector == null or not Legacy.PROFILES.has(key):
		return
	_legacy_key = key
	_legacy_notice = ""
	_show_view(LEGACY_VIEW)


## Reads the profile and its settlement (never creating a run; an ended run's
## record and award are saved here if they were interrupted).
func _render_legacy() -> void:
	_legacy_desk = _new_legacy_desk(_legacy_key)
	var readable := _legacy_desk.inspect()
	var view := _legacy_desk.get_profile_view()
	var status := _legacy_desk.get_slot_status()
	var final_state := _legacy_desk.get_final_state()
	var practice := _legacy_key == "challenge"
	_set_text(_legacy_title, LegacyFeedback.profile_name(_legacy_key))
	_set_text(_legacy_badge, "PRACTICE" if practice else "REAL PROFILE")
	_set_text(_legacy_balance, LegacyFeedback.lp(view.balance) if view.balance >= 0 else "—")
	_set_text(_legacy_status, LegacyFeedback.slot_line(_legacy_key, status, final_state))
	var notice := _legacy_notice
	if not readable:
		notice = "\n".join(PackedStringArray(_legacy_desk.get_book_errors()))
	elif final_state == "pending":
		notice = ("\n".join(PackedStringArray(_legacy_desk.get_final_errors())) + "\n" + notice).strip_edges()
	_set_text(_legacy_notice_label, notice)
	_legacy_notice_label.visible = not notice.is_empty()
	_legacy_retry.visible = final_state == "pending"
	_set_button_text(_legacy_play, {"none": "Start first settlement", "active": "Continue settlement", "ended": "Start next settlement"}.get(status, "Continue settlement"))
	_legacy_play.disabled = not readable or status == "unavailable" or (status == "ended" and final_state != "saved")
	for talent in Legacy.TALENTS:
		var ui: Dictionary = _talent_ui[talent]
		var rank: int = view.ranks[talent]
		_set_text(ui.rank, LegacyFeedback.rank_line(rank))
		var pips: Array = []
		for i in Legacy.MAX_RANK:
			pips.append([1, ThemeScript.ACCENT if i < rank else ThemeScript.PANEL_RAISED])
		ui.pips.set_segments(pips, Legacy.MAX_RANK)
		_set_text(ui.benefit, LegacyFeedback.benefit_line(talent, rank))
		_set_button_text(ui.buy, LegacyFeedback.buy_text(rank))
		var reason := _legacy_desk.purchase_blocker(talent) if readable else "Legacy cannot be read right now."
		ui.buy.disabled = not reason.is_empty()
		_set_text(ui.reason, reason)
		(ui.reason as Label).visible = not reason.is_empty()
	var awards: Array = view.awards
	if awards.is_empty():
		_set_text(_legacy_run, "No finished run yet. A run is finished, and earns its Legacy Points once, when you are overthrown.")
	else:
		var last: Dictionary = awards.back()
		_set_text(_legacy_run, "Last finished run %d: final score %s, earned %s." % [last.serial, ChronicleFeedback.number(last.score), LegacyFeedback.lp(last.lp)])
	var lines := PackedStringArray(["Earned %s in total, spent %s." % [LegacyFeedback.lp(view.earned), LegacyFeedback.lp(view.spent)]])
	for i in range(awards.size() - 2, maxi(-1, awards.size() - 6), -1):
		lines.append("Run %d: final score %s, %s." % [awards[i].serial, ChronicleFeedback.number(awards[i].score), LegacyFeedback.lp(awards[i].lp)])
	_set_text(_legacy_history, "\n".join(lines))


func _ask_purchase(talent: String) -> void:
	if not _selector.visible or _overlay.visible or _view != LEGACY_VIEW or _legacy_desk == null:
		return
	var reason := _legacy_desk.purchase_blocker(talent)
	if not reason.is_empty():
		return
	var rank: int = _legacy_desk.get_profile_view().ranks[talent] + 1
	var generation: int = _legacy_desk.get_profile_view().generation
	_ask("Buy %s rank %d for %s? %s for every later settlement. Ranks are permanent: no refund or respec." % [Legacy.TALENT_LABELS[talent], rank,
		LegacyFeedback.lp(Legacy.cost_of(rank)), LegacyFeedback.effect(talent, rank)], "Buy rank %d" % rank,
		_purchase.bind(_legacy_desk, talent, generation))


func _purchase(desk: LegacyController, talent: String, generation: int) -> void:
	if desk != _legacy_desk:
		return
	_legacy_notice = "" if desk.purchase(talent, generation) else "\n".join(PackedStringArray(desk.get_purchase_errors()))
	_render_menu()


func _on_legacy_retry() -> void:
	if _legacy_desk == null or _overlay.visible:
		return
	_legacy_notice = "" if _legacy_desk.retry_record() else "\n".join(PackedStringArray(_legacy_desk.get_final_errors()))
	_render_menu()


## Opens this profile's settlement; after an ended run whose Legacy Points are
## saved, starts the next settlement with the current talents.
func _on_legacy_play() -> void:
	if _legacy_desk == null or not _selector.visible or _overlay.visible:
		return
	var start_next := _legacy_desk.get_slot_status() == "ended" and _legacy_desk.get_final_state() == "saved"
	var key := _legacy_key
	_choose(key)
	if start_next and _scenario != null and _scenario.is_terminal():
		_new_run(_legacy(), _scenario.get_seal_token(), false)


# --- Settlement ----------------------------------------------------------------------------

func _legacy() -> LegacyController:
	return _scenario as LegacyController


func _name_of_slot() -> String:
	return Legacy.PROFILES[_legacy().get_profile_key()]


## The ledger theme is set before anything is built; then the way back to
## the menus moves from the rail into the status bar, so the seven tabs keep
## full 58 px touch targets at a 590 px landscape height with safe insets.
func _build() -> void:
	theme = LedgerTheme.build(_ui_scale)
	super._build()
	_switch.get_parent().remove_child(_switch)
	_header_row.add_child(_switch)
	_header_row.move_child(_switch, 0)
	_set_button_text(_switch, "Menu")
	_switch.icon_kind = "back"
	for button in _nav_buttons:
		button.icon_kind = NAV_ICONS.get(String(button.name), button.icon_kind)
	_regroup_governance()
	_regroup_chronicle()


## Same tap button and sizes as P4 (p3_tap_button.gd), drawn in the ledger look.
func _button(text: String, node_name: String, handler: Callable, style: String = "normal", icon_kind: String = ""):
	var button := LedgerButton.new(text, node_name)
	button.ui_scale = _ui_scale
	button.deadzone = _px(SCROLL_DEADZONE)
	button.style = style
	button.icon_kind = icon_kind
	button.font_size = ThemeScript.FS_BODY
	button.custom_minimum_size = Vector2(_px(ThemeScript.TOUCH_TARGET), _px(ThemeScript.TOUCH_TARGET))
	button.activated.connect(handler)
	return button


## Ledger status bar (same node names as P4): the month with its season,
## people, the action point, then per resource its icon, the SAVED stock
## and, beside its name, the exact signed change if this plan is sealed (a
## drawn arrow and a sign, never colour alone). The Menu button joins it in
## _build().
func _build_top_bar() -> Control:
	var panel := PanelContainer.new()
	panel.name = "TopBar"
	panel.theme_type_variation = "TopBarPanel"
	var row := _hbox(10, "HeaderRow")
	_header_row = row
	panel.add_child(row)

	var month := _hbox(6, "HeaderDate")
	_header_season_icon = _icon("calendar", ThemeScript.ACCENT, 24, "HeaderSeasonIcon")
	month.add_child(_header_season_icon)
	var month_text := _vbox(0)
	var month_caption := _label("Month", "CaptionLabel")
	month_text.add_child(month_caption)
	_header_month = _label("1", "NumberLabel", "HeaderMonth")
	month_text.add_child(_header_month)
	month.add_child(month_text)
	row.add_child(month)

	var people := _hbox(6, "HeaderPeopleBlock")
	people.add_child(_icon("people", ThemeScript.TEXT, 26))
	var people_text := _vbox(0)
	var people_caption := _label("People", "CaptionLabel")
	people_text.add_child(people_caption)
	_header_people = _label("0", "NumberLabel", "HeaderPeople")
	people_text.add_child(_header_people)
	people.add_child(people_text)
	row.add_child(people)
	_header_captions.append(month_caption)
	_header_captions.append(people_caption)

	# This month's plan (free / reserved), not saved state.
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
	_header_saved = _label("Stores · change if sealed", "CaptionLabel", "HeaderSaved")
	_header_saved.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_header_saved)
	for r in RESOURCE_ORDER:
		var counter := _hbox(6, "HeaderCounter_" + r)
		counter.add_child(_icon(r, ThemeScript.RESOURCE_COLORS[r], 26))
		var text := _vbox(0)
		var top := _hbox(4)
		var caption := _label(RulesScript.RESOURCE_LABELS[r], "CaptionLabel", "HeaderName_" + r)
		top.add_child(caption)
		_header_captions.append(caption)
		var delta_icon = _icon("flat", ThemeScript.MUTED, 14, "HeaderDeltaIcon_" + r)
		top.add_child(delta_icon)
		var delta := _label("", "DeltaMutedLabel", "HeaderDelta_" + r)
		top.add_child(delta)
		text.add_child(top)
		var number := _label("0", "NumberLabel", "HeaderRes_" + r)
		number.custom_minimum_size.x = _px(52)
		text.add_child(number)
		counter.add_child(text)
		_header_stock[r] = number
		_header_delta[r] = {"icon": delta_icon, "label": delta}
		row.add_child(counter)
	return panel


func _build_overview() -> Control:
	var page := super._build_overview()
	_legacy_card = _card("", "LegacyCard")
	var body := _body(_legacy_card)
	var head := _hbox(10)
	head.add_child(_icon("crown", ThemeScript.ACCENT, 26))
	_legacy_card_title = _label("", "SectionLabel", "LegacyCardTitle", true)
	head.add_child(_legacy_card_title)
	_legacy_award_chip = _chip("LegacyAwardChip", "crown", ThemeScript.ACCENT)
	head.add_child(_legacy_award_chip)
	head.add_child(_details_button("legacy"))
	body.add_child(head)
	var talents := _flow("LegacyChips")
	for talent in Legacy.TALENTS:
		var chip := _chip("LegacyTalent_" + talent, Legacy.TALENT_ICONS[talent], ThemeScript.ACCENT)
		talents.add_child(chip)
		_talent_chips[talent] = chip
	_legacy_none_chip = _chip("LegacyTalent_none", "flat", ThemeScript.MUTED)
	talents.add_child(_legacy_none_chip)
	body.add_child(talents)
	_legacy_card_prepared = _label("", "WarnLabel", "LegacyCardPrepared", true)
	body.add_child(_legacy_card_prepared)
	var more := _details_box("legacy", body)
	_legacy_card_ranks = _label("", "", "LegacyCardRanks", true)
	more.add_child(_legacy_card_ranks)
	_legacy_card_bonus = _label("", "MutedLabel", "LegacyCardBonus", true)
	more.add_child(_legacy_card_bonus)
	page.add_child(_legacy_card)
	page.move_child(_legacy_card, page.get_node("ScoreCard").get_index() + 1)
	_open_legacy_button = _button("Legacy talents", "OpenLegacy", _on_open_legacy, "normal", "crown")
	_new_run_button.get_parent().add_child(_open_legacy_button)
	_new_run_button.get_parent().move_child(_open_legacy_button, 1)
	_build_ledger_overview(page)
	return page


## Decision first: the scenario strip, then what needs attention, then the
## standing cards (score, Legacy, crises) and the conditions (politics,
## policies, season) side by side. Each card leads with chips of its key
## exact values; its longer explanation moves under Details.
func _build_ledger_overview(page: Control) -> void:
	var info := _title.get_parent() as VBoxContainer
	var strip := info.get_parent() as HBoxContainer
	_set_variation(_title, "TitleLabel")
	var crown := _icon("crown", ThemeScript.ACCENT, 30, "ScenarioIcon")
	strip.add_child(crown)
	strip.move_child(crown, 0)
	_objective_short = _label("", "", "ObjectiveShort", true)
	info.add_child(_objective_short)
	info.move_child(_objective_short, 1)
	_move_into(_objective, _details_box("goal", info))
	var goal = _details_button("goal")
	strip.add_child(goal)
	strip.move_child(goal, info.get_index() + 1)
	_last_button.icon_kind = "calendar"

	page.move_child(_warn_card, _end_card.get_index() + 1)

	var score_head := _score_title.get_parent() as HBoxContainer
	var score_icon = score_head.get_child(0)
	score_icon.set_icon("laurel", ThemeScript.ACCENT)
	_score_chip = _chip("ScoreEstimateChip", "up", ThemeScript.GAIN)
	score_head.add_child(_score_chip)
	score_head.add_child(_details_button("score"))
	var score_details := _details_box("score", _body(_score_card))
	_move_into(_score_line, score_details)
	_move_into(_score_last, score_details)

	var crisis_head := _crisis_title.get_parent() as HBoxContainer
	_crisis_chip = _chip("CrisisPressureChip", "hourglass", ThemeScript.MUTED)
	crisis_head.add_child(_crisis_chip)
	crisis_head.add_child(_details_button("crisis"))
	_move_into(_crisis_outlook, _details_box("crisis", _body(_crisis_card)))

	var politics := _body(_politics_card)
	_politics_state.get_parent().add_child(_details_button("politics"))
	var metrics := _flow("PoliticsMetrics")
	politics.add_child(metrics)
	politics.move_child(metrics, 1)
	_move_into(_politics_values, metrics)
	_unrest_chip = _chip("UnrestChip", "flat", ThemeScript.MUTED)
	_legitimacy_chip = _chip("LegitimacyChip", "flat", ThemeScript.MUTED)
	_risk_chip = _chip("RiskChip", "check", ThemeScript.GAIN)
	for chip in [_unrest_chip, _legitimacy_chip, _risk_chip]:
		metrics.add_child(chip)
	var why := _details_box("politics", politics)
	for label in [_politics_forecast, _politics_risk, _politics_reasons]:
		_move_into(label, why)

	var policy := _body(_policy_card)
	_policy_card_title.get_parent().add_child(_details_button("policy"))
	_policy_chips = _flow("PolicyChips")
	policy.add_child(_policy_chips)
	policy.move_child(_policy_chips, 1)
	_coin_chip = _chip("PolicyCoinChip", "coin", ThemeScript.RESOURCE_COLORS["coin"])
	_withheld_chip = _chip("PolicyWithheldChip", "food", ThemeScript.WARN)
	_newcomer_chip = _chip("PolicyNewcomerChip", "people", ThemeScript.TEXT)
	_grievance_chip = _chip("PolicyGrievanceChip", "check", ThemeScript.GAIN)
	for chip in [_coin_chip, _withheld_chip, _newcomer_chip, _grievance_chip]:
		_policy_chips.add_child(chip)
	_move_into(_policy_card_line, _details_box("policy", policy))

	var season := _body(_season_card)
	var season_head := _hbox(10, "SeasonHead")
	season.add_child(season_head)
	season.move_child(season_head, 0)
	_season_icon = _icon("calendar", ThemeScript.ACCENT, 26, "SeasonIcon")
	season_head.add_child(_season_icon)
	_move_into(_season_title, season_head)
	season_head.add_child(_details_button("season"))
	var weather := _flow("SeasonChips")
	season.add_child(weather)
	season.move_child(weather, 1)
	_food_work_chip = _chip("SeasonFoodChip", "food", ThemeScript.RESOURCE_COLORS["food"])
	_heating_chip = _chip("SeasonHeatChip", "wood", ThemeScript.RESOURCE_COLORS["wood"])
	weather.add_child(_food_work_chip)
	weather.add_child(_heating_chip)
	var outlook := _details_box("season", season)
	_move_into(_season_effects, outlook)
	_move_into(_season_outlook, outlook)

	_conditions = GridContainer.new()
	_conditions.name = "ConditionsGrid"
	_conditions.columns = 3
	_conditions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_conditions.add_theme_constant_override("h_separation", int(_px(10)))
	_conditions.add_theme_constant_override("v_separation", int(_px(10)))
	page.add_child(_conditions)
	page.move_child(_conditions, _politics_card.get_index())
	for card in [_politics_card, _policy_card, _season_card]:
		_move_into(card, _conditions)


## Governance: how policies work under Details; the three policy families
## side by side when they fit.
func _regroup_governance() -> void:
	var page := _governance_page
	var summary := page.get_node("GovernanceSummary") as PanelContainer
	var head := _body(summary).get_child(0)
	head.add_child(_spacer())
	head.add_child(_details_button("governance"))
	_move_into(_governance_intro, _details_box("governance", _body(summary)))
	_family_grid = GridContainer.new()
	_family_grid.name = "PolicyFamilies"
	_family_grid.columns = 3
	_family_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_family_grid.add_theme_constant_override("h_separation", int(_px(10)))
	_family_grid.add_theme_constant_override("v_separation", int(_px(10)))
	page.add_child(_family_grid)
	page.move_child(_family_grid, summary.get_index() + 1)
	for family in Policy.FAMILIES:
		_move_into(page.get_node("PolicyFamily_" + family) as Control, _family_grid)
	_make_passive(page)


## Chronicle: the scoring rule under Details.
func _regroup_chronicle() -> void:
	var summary := _chronicle_page.get_node("ChronicleSummary") as PanelContainer
	var head := _chronicle_title.get_parent()
	var icon = head.get_child(0)
	icon.set_icon("book", ThemeScript.ACCENT)
	head.add_child(_details_button("chronicle"))
	_move_into(summary.find_child("ChronicleRule", true, false) as Control, _details_box("chronicle", _body(summary)))
	_make_passive(summary)


## Economy: a supplied / short bar under each household need.
func _build_economy() -> Control:
	var page := super._build_economy()
	for need in RulesScript.NEED_IDS:
		var row := page.find_child("EcoNeedRow_" + need, true, false) as Control
		if row == null:
			continue
		var bar := SegmentBarScript.new()
		bar.name = "EcoNeedBar_" + need
		bar.ui_scale = _ui_scale
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.custom_minimum_size = Vector2(_px(60), _px(10))
		var parent := row.get_parent()
		parent.add_child(bar)
		parent.move_child(bar, row.get_index() + 1)
		_eco_need_bars[need] = bar
	return page


func _build_debug() -> Control:
	var page := super._build_debug()
	var card := _card("Legacy replay", "LegacyReplayCard")
	var body := _body(card)
	var row := _hbox(10)
	row.add_child(_button("Run legacy replay", "LegacyReplayRun", _on_legacy_replay_pressed, "normal"))
	_legacy_replay_label = _label(_legacy_replay_text, "DebugLabel", "LegacyReplayStatus", true)
	_legacy_replay_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_legacy_replay_label)
	body.add_child(row)
	body.add_child(_label("In-memory P11 replay of the Legacy challenge (prepared start, defeat, award, purchase, next settlement) and a %d-month run with talents, run twice; it never opens a save." % LegacyReplay.TALENTED_MONTHS,
		"DebugLabel", "LegacyReplayNote", true))
	page.add_child(card)
	page.move_child(card, 5)
	return page


func _render_overview(ov: Dictionary, baseline: StateScript, planning: bool, projects: Array[Dictionary], ap: Dictionary, pending: Dictionary) -> void:
	super._render_overview(ov, baseline, planning, projects, ap, pending)
	_render_legacy_card()
	_render_header_deltas(ov)


func _render_legacy_card() -> void:
	var controller := _legacy()
	var talents := controller.get_talents()
	_legacy_card.visible = not talents.is_empty() and not controller.is_terminal()
	if not _legacy_card.visible:
		return
	var practice := controller.is_practice()
	_set_text(_legacy_card_title, "Legacy · practice profile" if practice else "Legacy")
	var award := Legacy.award_lp(controller.get_score())
	_set_text(_legacy_card_ranks, LegacyFeedback.ranks_line(talents) + " When this run ends in an overthrow, its final score earns floor(score / 100) Legacy Points once (now %s)." % (
		LegacyFeedback.lp(award)))
	var estimate := controller.get_bonus_estimate()
	var bonus := LegacyFeedback.bonus_line(estimate, talents, false)
	_set_text(_legacy_card_bonus, bonus)
	_legacy_card_bonus.visible = not bonus.is_empty()
	_set_chip(_legacy_award_chip, "crown", ThemeScript.ACCENT, "%s if the run ended now" % LegacyFeedback.lp(award))
	var any := false
	for talent in Legacy.TALENTS:
		var rank: int = talents.get(talent, 0)
		var text := ""
		if rank > 0:
			any = true
			text = "%s %d" % [Legacy.TALENT_LABELS[talent], rank]
			if LegacyFeedback.is_production(talent) and estimate.has(talent):
				text += " · +%d %s if sealed" % [int(estimate[talent].bonus), LegacyFeedback.RESOURCE_NAMES[talent]]
			elif not LegacyFeedback.is_production(talent):
				text += " · +%d Food at the start" % (rank * Legacy.FOOD_PER_RANK)
		_set_chip(_talent_chips[talent], Legacy.TALENT_ICONS[talent], ThemeScript.RESOURCE_COLORS.get(talent, ThemeScript.ACCENT), text)
	_set_chip(_legacy_none_chip, "flat", ThemeScript.MUTED, "" if any else "No talents in this run", "ChipMutedLabel")
	var prepared := controller.is_prepared_turn()
	_set_text(_legacy_card_prepared, "Prepared plan: sealing it ends this run in an overthrow (the same roll against the same risk every time). Change the plan only to practise surviving; Restart challenge returns here." if prepared else "")
	_legacy_card_prepared.visible = prepared


## Same text as P10; the estimate also becomes the headline chip.
func _render_score_card() -> void:
	var controller := _legacy()
	var run := controller.get_run()
	_score_card.visible = not run.is_empty()
	if run.is_empty():
		return
	var ended := controller.is_terminal()
	_set_text(_score_title, ("Final score %s" if ended else "Score %s") % ChronicleFeedback.number(run.total)
		+ "  ·  %s run %d" % [_name_of_slot(), run.serial])
	var estimate := controller.get_score_estimate()
	var line := ChronicleFeedback.estimate_line(estimate) if not ended else ""
	_set_text(_score_line, line)
	_score_line.visible = not line.is_empty()
	var last := controller.get_last_row()
	var text := ""
	if not last.is_empty():
		text = "Last month (%s): %s" % [ChronicleFeedback.date(last.index), "+%s. %s" % [ChronicleFeedback.points(last.points), ChronicleFeedback.breakdown_line(last)]
			if last.survived else "0 points: the Seal ended in an overthrow."]
	_set_text(_score_last, text)
	_score_last.visible = not text.is_empty()
	if ended or estimate.is_empty():
		_score_chip.visible = false
		return
	var points: int = estimate.points
	_set_chip(_score_chip, _delta_icon(points), _delta_color(points), "+%s if the Seal survives" % ChronicleFeedback.number(points),
		_chip_tone(points))


func _render_crises() -> void:
	super._render_crises()
	var outlook := _crisis().get_world_pressure()
	if outlook.is_empty() or _scenario.is_terminal():
		_crisis_chip.visible = false
		return
	_set_chip(_crisis_chip, "hourglass", ThemeScript.MUTED, "World pressure %d · %s" % [outlook.pressure, outlook.label])


## Exact Unrest, Legitimacy and overthrow risk of this plan as chips; the
## full sentences and reasons stay under Details.
func _render_politics() -> void:
	super._render_politics()
	if _unrest_chip == null:
		return
	if _politics_icon.kind == "people":
		_politics_icon.set_icon("scales", _politics_icon.color)
	var month: Dictionary = _political().get_political_forecast() if _politics_card.visible else {}
	_politics_values.visible = month.is_empty()
	if month.is_empty():
		for chip in [_unrest_chip, _legitimacy_chip, _risk_chip]:
			chip.visible = false
		return
	var unrest: int = month.unrest_after - month.unrest_before
	var legitimacy: int = month.legitimacy_after - month.legitimacy_before
	# Rising Unrest is bad, rising Legitimacy good; the arrow and sign show the direction.
	_set_chip(_unrest_chip, _delta_icon(unrest), _delta_color(-unrest), "Unrest %d → %d (%s)" % [month.unrest_before, month.unrest_after, _signed(unrest)],
		_chip_tone(-unrest))
	_set_chip(_legitimacy_chip, _delta_icon(legitimacy), _delta_color(legitimacy), "Legitimacy %d → %d (%s)" % [month.legitimacy_before,
		month.legitimacy_after, _signed(legitimacy)], _chip_tone(legitimacy))
	if month.risk_bp > 0:
		_set_chip(_risk_chip, "warn", ThemeScript.WARN, "Overthrow risk %s" % Politics.percent_text(month.risk_bp), "ChipWarnLabel")
	else:
		_set_chip(_risk_chip, "check", ThemeScript.GAIN, "No overthrow risk", "ChipGainLabel")


## The exact policy effects of this plan as chips (P9Feedback.overview_line
## stays under Details).
func _render_policy_card() -> void:
	super._render_policy_card()
	if _policy_chips == null:
		return
	var effects: Dictionary = {} if _scenario.is_terminal() or not _policy_card.visible else _policy().get_policy_effects()
	_policy_chips.visible = not effects.is_empty()
	if effects.is_empty():
		return
	var forecast := _policy().get_policy_forecast()
	var coin: int = effects.coin
	_set_chip(_coin_chip, "coin", ThemeScript.RESOURCE_COLORS["coin"], "Taxes +%d Coin" % coin, "ChipGainLabel" if coin > 0 else "ChipLabel")
	var withheld: int = effects.food_withheld
	_set_chip(_withheld_chip, "warn", ThemeScript.WARN, "%d food withheld" % withheld if withheld > 0 else "", "ChipWarnLabel")
	_set_chip(_newcomer_chip, "people", ThemeScript.TEXT, "Up to %d newcomers" % int(effects.immigration_limit))
	var grievance: int = forecast.get("grievance", 0)
	if grievance > 0:
		_set_chip(_grievance_chip, "warn", ThemeScript.WARN, "Policy grievance +%d" % grievance, "ChipWarnLabel")
	else:
		_set_chip(_grievance_chip, "check", ThemeScript.GAIN, "No policy grievance", "ChipGainLabel")


## Season icon and the month's exact food-work and heating rates as chips;
## the effects sentence and the outlook stay under Details.
func _render_season(view: Dictionary, ov: Dictionary, baseline: StateScript, ended: bool) -> void:
	super._render_season(view, ov, baseline, ended)
	if _season_icon == null or view.is_empty():
		return
	_season_icon.set_icon(SEASON_ICONS.get(view.season, "calendar"), ThemeScript.MUTED if ended else ThemeScript.ACCENT)
	var food: int = view.food_pct
	_set_chip(_food_work_chip, "food", ThemeScript.RESOURCE_COLORS["food"], "Food work %d%%" % food,
		"ChipWarnLabel" if food < 100 else ("ChipGainLabel" if food > 100 else "ChipLabel"))
	var heat: int = view.heating_pct
	_set_chip(_heating_chip, "wood", ThemeScript.RESOURCE_COLORS["wood"], "No heating needed" if heat == 0 else "Heating %d%% of usual" % heat,
		"ChipWarnLabel" if heat > 100 else "ChipLabel")


func _render_economy(ov: Dictionary, baseline: StateScript) -> void:
	super._render_economy(ov, baseline)
	for need in _eco_need_bars:
		var bar = _eco_need_bars[need]
		if not ov.has("needs"):
			bar.set_segments([])
			continue
		var n: Dictionary = ov["needs"][need]
		bar.set_segments([[int(n["supplied"]), ThemeScript.GAIN], [int(n["unmet"]), ThemeScript.LOSS]], int(n["required"]))


func _render_header(baseline: StateScript, ap: Dictionary) -> void:
	super._render_header(baseline, ap)
	if _header_season_icon == null:
		return
	var view: Dictionary = _scenario.get_climate() if _scenario != null else {}
	_header_season_icon.set_icon(SEASON_ICONS.get(view.get("season", ""), "calendar"), ThemeScript.ACCENT)


## The exact signed change of each resource if this plan is sealed.
func _render_header_deltas(ov: Dictionary) -> void:
	_header_has_forecast = ov.has("stocks") and not _scenario.is_terminal()
	if not _header_has_forecast:
		return
	for r in RESOURCE_ORDER:
		var change: int = ov["stocks"][r]["expected_change"]
		var ui: Dictionary = _header_delta[r]
		_set_text(ui.label, _signed(change))
		_set_variation(ui.label, "DeltaGainLabel" if change > 0 else ("DeltaLossLabel" if change < 0 else "DeltaMutedLabel"))
		ui.icon.set_icon(_delta_icon(change), _delta_color(change))


## Chronicle month rows keep the full 58 px touch target.
func _rebuild_timeline(rows: Array, from: int) -> void:
	super._rebuild_timeline(rows, from)
	for index in _timeline_buttons:
		var row: Control = _timeline_buttons[index]
		row.custom_minimum_size = Vector2(0, _px(ThemeScript.TOUCH_TARGET))


func _refresh() -> void:
	if _scenario == null:
		return
	super._refresh()
	_fit_header()
	_fit_layout()
	_apply_details()


# --- Ledger helpers ----------------------------------------------------------------------

## Ledger kicker: bold small capitals.
func _kicker(text: String, node_name: String) -> Label:
	var label := _label(text, "KickerLabel", node_name, true)
	label.uppercase = true
	return label


## Chip: a drawn icon and one short exact text in a rounded ledger tag. The
## label is node_name + "Text", the icon node_name + "Icon".
func _chip(node_name: String, icon_kind: String, color: Color, variation: String = "ChipLabel") -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = node_name
	panel.theme_type_variation = "ChipPanel"
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var row := _hbox(5)
	row.add_child(_icon(icon_kind, color, 18, node_name + "Icon"))
	row.add_child(_label("", variation, node_name + "Text"))
	panel.add_child(row)
	panel.visible = false
	return panel


## Fills a chip; an empty text hides it.
func _set_chip(chip: PanelContainer, icon_kind: String, color: Color, text: String, variation: String = "ChipLabel") -> void:
	var row := chip.get_child(0)
	var icon = row.get_child(0)
	icon.set_icon(icon_kind, color)
	var label := row.get_child(1) as Label
	_set_text(label, text)
	_set_variation(label, variation)
	chip.visible = not text.is_empty()


func _chip_tone(value: int) -> String:
	return "ChipGainLabel" if value > 0 else ("ChipLossLabel" if value < 0 else "ChipMutedLabel")


func _move_into(node: Control, box: Node) -> void:
	node.get_parent().remove_child(node)
	box.add_child(node)


## A Details toggle (chevron icon + word, full touch target) for the block
## of the same key.
func _details_button(key: String):
	var button = _button(DETAILS_TEXT, "Details_" + key, _on_details.bind(key), "quiet", "more")
	button.font_size = ThemeScript.FS_SMALL
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.custom_minimum_size.x = maxf(button.get_minimum_size().x, _px(118))
	_details_buttons[key] = button
	return button


## Secondary text shown only on request; returns the box to fill.
func _details_box(key: String, parent: Node) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.name = "DetailsBox_" + key
	panel.theme_type_variation = "DetailsPanel"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.visible = false
	var box := _vbox(6, "DetailsBody_" + key)
	panel.add_child(box)
	parent.add_child(panel)
	_details_panels[key] = panel
	return box


func _on_details(key: String) -> void:
	if (_overlay != null and _overlay.visible) or _report_open():
		return
	_details_open[key] = not bool(_details_open.get(key, false))
	_apply_details()


## A toggle shows only when its block has something to read; the block
## shows only while open.
func _apply_details() -> void:
	for key in _details_panels:
		var panel: PanelContainer = _details_panels[key]
		var has := _has_content(panel.get_child(0))
		var open: bool = _details_open.get(key, false)
		panel.visible = has and open
		var button = _details_buttons.get(key)
		if button == null:
			continue
		button.visible = has
		_set_button_text(button, HIDE_TEXT if open else DETAILS_TEXT)
		button.icon_kind = "less" if open else "more"


func _has_content(node: Node) -> bool:
	for child in node.get_children():
		var control := child as Control
		if control == null or not control.visible:
			continue
		if control is Label:
			if not (control as Label).text.is_empty():
				return true
		elif not (control is Container) or _has_content(control):
			return true
	return false


## Seven tabs at the full touch target when the safe height allows it (never
## below 46 px on very short screens); the Menu button keeps 58 px.
func _fit_rail() -> void:
	if _nav_rail == null or _header_row == null or _switch == null or _margin == null:
		return
	var bar := _header_row.get_parent() as Control
	var column := bar.get_parent() as Control
	var count := _nav_buttons.size()
	var margins := float(_margin.get_theme_constant("margin_top") + _margin.get_theme_constant("margin_bottom"))
	var room := size.y - margins - bar.get_combined_minimum_size().y - float(column.get_theme_constant("separation"))
	var gap := _px(2.0 if _compact else 4.0)
	# The spacer before Debug is one more separation.
	var height := clampf(floorf((room - gap * count) / count), _px(46.0), _px(ThemeScript.TOUCH_TARGET))
	_nav_rail.add_theme_constant_override("separation", int(gap))
	for button in _nav_buttons:
		button.custom_minimum_size = Vector2(height, height)
	_switch.custom_minimum_size = Vector2(_px(ThemeScript.TOUCH_TARGET), _px(ThemeScript.TOUCH_TARGET))


## Drops the least needed status bar parts until it fits: first the caption
## of the stores, then the season icon, then the signed changes (which the
## Overview forecast and Economy still show).
func _fit_header() -> void:
	if _header_row == null or _margin == null or _header_delta.is_empty():
		return
	var bar := _header_row.get_parent() as Control
	var room := size.x - float(_margin.get_theme_constant("margin_left") + _margin.get_theme_constant("margin_right"))
	for level in [3, 2, 1, 0]:
		_header_level(level)
		if bar.get_combined_minimum_size().x <= room + 0.5:
			break


func _header_level(level: int) -> void:
	_header_saved.visible = level >= 3 and _header_has_forecast
	_header_season_icon.visible = level >= 2
	for r in _header_delta:
		var ui: Dictionary = _header_delta[r]
		var shown := level >= 1 and _header_has_forecast
		(ui.icon as Control).visible = shown
		(ui.label as Control).visible = shown


## Content width left of the page scroll bar, in pixels.
func _content_width() -> float:
	var margins := float(_margin.get_theme_constant("margin_left") + _margin.get_theme_constant("margin_right"))
	var body := _nav_rail.get_parent() as Control
	var gap := float(body.get_theme_constant("separation")) if body != null else 0.0
	return size.x - margins - _nav_rail.get_combined_minimum_size().x - gap - _px(16.0)


## The P11 People page can keep the worker controls next to the population
## at the POCO safe-area width. The measured layout still falls back at
## genuinely narrow widths. No touch target height or input behavior changes.
func _build_people() -> Control:
	var page := super._build_people()
	var grid := page.get_node("PeopleColumns") as GridContainer
	var left := grid.get_child(0) as Control
	left.custom_minimum_size.x = _px(236)
	return page


func _build_job_row(job: String) -> Control:
	var panel := super._build_job_row(job)
	var row := panel.get_child(0) as HBoxContainer
	(row.get_child(0) as Control).custom_minimum_size.x = _px(130)
	(row.get_child(row.get_child_count() - 1) as Control).custom_minimum_size.x = _px(90)
	return panel


func _bar_min_width() -> float:
	return 96.0


func _fit_layout() -> void:
	if _margin == null or _nav_rail == null or _pages.is_empty():
		return
	var width := _content_width()
	var people := _pages[Tab.PEOPLE].get_node_or_null("PeopleColumns") as GridContainer
	if people != null:
		_fit_columns(people, width, 2)
	if _conditions != null:
		_fit_columns(_conditions, width, 3, _px(330))
	if _family_grid != null:
		_fit_columns(_family_grid, width, 3, _px(300))


## The most columns (up to max_columns) whose widest visible child per
## column, at least min_column each, fit the width; never fewer than one.
func _fit_columns(grid: GridContainer, width: float, max_columns: int, min_column: float = 0.0) -> void:
	var children: Array[Control] = []
	for child in grid.get_children():
		var control := child as Control
		if control != null and control.visible:
			children.append(control)
	var gap := float(grid.get_theme_constant("h_separation"))
	var best := 1
	for n in range(2, max_columns + 1):
		if n > children.size():
			break
		var total := gap * (n - 1)
		for col in n:
			var widest := min_column
			var i: int = col
			while i < children.size():
				widest = maxf(widest, children[i].get_combined_minimum_size().x)
				i += n
			total += widest
		if total <= width:
			best = n
	if grid.columns != best:
		grid.columns = best


func _ask_restart() -> void:
	if _scenario == null or _scenario.get_phase() != ControllerScript.Phase.READY or _overlay.visible or _report_open():
		return
	var controller := _legacy()
	var token := controller.get_seal_token()
	var run := controller.get_run()
	if controller.is_practice():
		_ask("Restart the Legacy challenge? The practice profile goes back to 0 LP and no talents, and the challenge returns to its prepared start. Your real Legacy and Normal settlement are not touched.",
			"Restart challenge", _restart_challenge.bind(controller, token))
	elif controller.is_terminal():
		_ask_new_run()
	else:
		_ask("Abandon Normal run %d? An abandoned run earns no record and no Legacy Points, and its %s are not kept. The next settlement starts in March 1250 with your current talents. Closing the game, Back or another menu never abandons a run." % [
			run.serial, ChronicleFeedback.points(run.total)], "Abandon run", _new_run.bind(controller, token, true))


func _ask_new_run() -> void:
	if _scenario == null or not _scenario.is_terminal() or _scenario.get_phase() != ControllerScript.Phase.READY or _overlay.visible or _report_open():
		return
	var controller := _legacy()
	var run := controller.get_run()
	var kept := "are saved" if controller.get_final_state() == "saved" else "will be saved first"
	var talents := LegacyFeedback.ranks_line(controller.get_profile_view().ranks).replace("Talents of this run", "Your talents")
	_ask("Start the next settlement from March 1250? Run %d ended with %s; its record and Legacy Points %s. %s" % [run.serial,
		ChronicleFeedback.points(run.total), kept, talents], "Start next settlement", _new_run.bind(controller, controller.get_seal_token(), false))


func _restart_challenge(selected: LegacyController, token: int) -> void:
	if _scenario != selected:
		return
	_run_notice = ""
	if not selected.restart_challenge(token) and selected.get_phase() == ControllerScript.Phase.READY:
		_run_notice = "\n".join(PackedStringArray(selected.get_errors()))
	_seal_locked = false
	_reset_timeline()
	show_overview()


func _on_open_legacy() -> void:
	if _scenario == null or _overlay.visible or _report_open():
		return
	var key := _legacy().get_profile_key()
	_leave_view = LEGACY_VIEW
	_legacy_key = key
	_legacy_notice = ""
	_ask_switch()


func _render_run_end() -> void:
	var controller := _legacy()
	var ended := controller.is_terminal()
	_end_card.visible = ended
	_set_button_text(_restart, "Restart challenge" if controller.is_practice() else ("Next settlement" if ended else "Abandon run"))
	if not ended:
		return
	var run := controller.get_run()
	var status: String = run.status
	_end_icon.set_icon("cross", ThemeScript.LOSS)
	_set_text(_end_title, ChronicleFeedback.end_title("normal", status, run.total))
	_set_text(_end_reason, ChronicleFeedback.end_reason("normal", status, controller.get_last_row()))
	_set_text(_end_facts, "\n".join(ChronicleFeedback.summary_lines(controller.get_run_summary())))
	var events := []
	for entry in ChronicleFeedback.highlights(controller.get_chronicle(), 3):
		events.append([entry[0], entry[1], _tone(entry[2])])
	_set_rows(_end_events, events, "")
	_end_events.visible = not events.is_empty()
	var state := controller.get_final_state()
	var view := controller.get_profile_view()
	var text := LegacyFeedback.award_line(controller.get_profile_key(), controller.get_award(), controller.get_award_preview(), state, view.balance)
	if text.is_empty():
		text = "The final score and its Legacy Points are being saved."
	if not _run_notice.is_empty():
		text += "\n" + _run_notice
	_set_text(_end_record, text)
	_set_variation(_end_record, "WarnLabel" if state == "pending" or not _run_notice.is_empty() else "ValueLabel")
	_set_button_text(_retry_record_button, "Save Legacy Points again")
	_retry_record_button.visible = state == "pending"
	_set_button_text(_new_run_button, "Start next settlement")
	_new_run_button.disabled = not _can_start_run()


func _render_chronicle_objective(baseline: StateScript) -> void:
	var controller := _legacy()
	var run := controller.get_run()
	# One line of goal first; the full text (Objective) opens with Details.
	_set_text(_objective_short, "")
	if baseline == null or run.is_empty():
		return
	var status: String = run.status
	_title.text = "%s · run %d" % [_name_of_slot(), run.serial]
	if controller.is_practice():
		_title.text += "  ·  PRACTICE"
	if status != "active":
		_title.text += "  ·  " + ChronicleFeedback.STATUS_LABELS[status]
		_objective.text = ChronicleFeedback.end_reason("normal", status, controller.get_last_row()) + " Spend its Legacy Points, then start the next settlement."
		_set_text(_objective_short, "This run has ended: spend its Legacy Points, then start the next settlement.")
		return
	if controller.is_prepared_turn():
		_objective.text = "Legacy challenge (practice): a long scored run is one Seal from defeat. Seal the prepared plan: the townsfolk remove you, the final score earns practice Legacy Points once, then buy Preparedness for 5 LP on Legacy talents and start the next settlement with 5 more Food."
		_set_text(_objective_short, "Seal the prepared plan to earn practice LP.")
	elif controller.is_practice():
		_objective.text = "Legacy challenge (practice): an endless scored run in the practice profile, with the talents bought there. An overthrow earns practice Legacy Points; Restart challenge returns to the prepared start with 0 LP."
		_set_text(_objective_short, "Practice run: overthrow earns practice LP.")
	else:
		_objective.text = "Endless scored run with your Legacy talents. Every sealed month you survive adds to the score; an overthrow ends the run, is recorded and earns floor(score / 100) Legacy Points once. At Unrest %d or more every Seal carries a chance of overthrow." % Politics.SAFE_BELOW
		_set_text(_objective_short, "Survive to score. Overthrow awards Legacy Points.")


func _render_chronicle() -> void:
	super._render_chronicle()
	var title := _history_card.find_child("ChronicleRecordsTitle", true, false) as Label
	if title != null and _scenario != null:
		_set_text(title, "Practice run records (Legacy challenge)" if _legacy().is_practice() else "Normal run records")


## The month's talent bonus follows the score in the popup.
func _fill_report(model: Dictionary) -> void:
	super._fill_report(model)
	var controller := _legacy()
	var line := LegacyFeedback.bonus_line(controller.get_last_bonus(), controller.get_talents(), true)
	if line.is_empty():
		return
	var card := _report_card("Legacy", "ReportLegacy", "check")
	_report_body.move_child(card, mini(1, _report_body.get_child_count() - 1))
	_report_row(_body(card), "ReportLegacyBonus", "up", ThemeScript.GAIN, line)


# --- Debug ---------------------------------------------------------------------------------

func _render_debug(baseline: StateScript) -> void:
	super._render_debug(baseline)
	_set_text(_legacy_replay_label, _legacy_replay_text)
	var controller := _legacy()
	var lines := PackedStringArray([_save_label.text])
	lines.append("p11 legacy: profile %s, talents %s, carry %s, final %s" % [controller.get_profile_key(), JSON.stringify(controller.get_talents(), "", true),
		JSON.stringify(controller.get_carry(), "", true), controller.get_final_state()])
	lines.append("p11 profile: " + JSON.stringify(controller.get_profile_view().ranks, "", true) + " balance %d" % controller.get_profile_view().balance)
	_set_text(_save_label, "\n".join(lines))


func get_legacy_replay_result() -> Dictionary:
	return _legacy_replay_result


func _on_legacy_replay_pressed() -> void:
	_legacy_replay_text = "Legacy replay: running"
	_refresh()
	await get_tree().process_frame
	_legacy_replay_result = LegacyReplay.run()
	_legacy_replay_text = LegacyReplay.format_status(_legacy_replay_result)
	_refresh()
