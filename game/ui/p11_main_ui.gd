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
const LegacyController := preload("res://app/p11_month_controller.gd")
const LegacySlot := preload("res://domain/p11_state.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const LegacyFeedback := preload("res://ui/p11_feedback.gd")
const LegacyReplay := preload("res://app/p11_replay_diagnostic.gd")
const LegacyProfile := preload("res://app/p11_profile.gd")
const SELF_SCENE := "res://ui/p11_main.tscn"
const HOME := "home"
const CHALLENGES := "challenges"
const ARCHIVE := "archive"
const LEGACY_VIEW := "legacy"
const VIEW_TITLES := {"home": "Choose how to play", "challenges": "Challenges", "archive": "Archive · earlier Normal settlements"}
## [id, title, badge, scene ("" = this scene), slot key, icon, description] in menu order.
const CHALLENGE_ENTRIES := [
	["legacy", "Legacy challenge", "LEGACY · PRACTICE", "", "challenge", "check",
		"One Seal from defeat in a long scored run: be overthrown, earn practice Legacy Points once, buy Preparedness for 5 LP and start the next settlement with 5 more Food. Its own practice profile; your real Legacy never changes."],
	["scoring", "Score challenge", "SCORE", "res://ui/p10_main.tscn", "scoring", "check",
		"June 1252, the old lord's burdens: score at least 150 points in three sealed months."],
	["governance", "Governance challenge", "GOVERNANCE", "res://ui/p9_main.tscn", "governance", "policy",
		"June 1252. Very high taxes and strict rations: ease the burden, feed the town and rebuild the treasury."],
	["compound", "Compound crisis", "CRISES", "res://ui/p8_main.tscn", "compound", "storm",
		"March 1256, world pressure 72. Drought, storms and an epidemic at once: get through them, then hold three calm, fully supplied months."],
	["crisis", "Political crisis", "POLITICS", "res://ui/p7_main.tscn", "crisis", "people",
		"March 1250. Unrest 92, Legitimacy 25: calm the town for three safe, fully supplied months in a row."],
	["winter", "Hard winter", "SEASONS", "res://ui/p6_main.tscn", "winter", "wood",
		"October 1250. A harsh winter is coming: keep food and heat met from December to February."],
	["heating", "Heating shortage", "HEATING", "res://ui/p5_main.tscn", "heating", "wood",
		"Restore food and heat for three months in a row and finish the stalled Farm."],
	["construction", "Construction", "CONSTRUCTION", "res://ui/p5_main.tscn", "construction", "build",
		"Finish the Farm and Quarry while meeting household needs every month."],
]
## [id, title, badge, scene, description] of the earlier Normal settlements.
const ARCHIVE_ENTRIES := [
	["p10", "Scored Normal", "CHRONICLE", "res://ui/p10_main.tscn",
		"The scored, endless run with its Chronicle and run records, from before Legacy. It earns no Legacy Points."],
	["p9", "Governed Normal", "POLICIES", "res://ui/p9_main.tscn", "The endless settlement with taxes, rationing and immigration policies."],
	["p8", "Crisis Normal", "CRISES", "res://ui/p8_main.tscn", "The endless settlement with droughts, storms and epidemics."],
	["p7", "Political Normal", "POLITICS", "res://ui/p7_main.tscn", "The endless settlement with Unrest, Legitimacy and the monthly overthrow risk."],
	["p6", "Seasonal Normal", "SEASONS", "res://ui/p6_main.tscn", "The endless settlement with seasons and known monthly weather."],
	["p5", "First sandbox", "SANDBOX", "res://ui/p5_main.tscn", "The first endless sandbox with jobs, homes and projects."],
]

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


func _menu_card(id: String, title: String, badge: String, text: String, handler: Callable, style: String, icon_kind: String) -> Control:
	var card := _card("", "Card_" + id)
	var row := _hbox(14)
	var button = _button(title, id, handler, style, icon_kind)
	button.custom_minimum_size.x = _px(240)
	button.left_aligned = true
	row.add_child(button)
	_menu_buttons.append(button)
	var info := _vbox(2)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_child(_label(badge, "BadgeLabel", id + "_badge"))
	info.add_child(_label(text, "", id + "_info", true))
	row.add_child(info)
	_body(card).add_child(row)
	return card


func _build_home() -> Control:
	var view := _vbox(10, "HomeView")
	var grid := _grid("HomeGrid", NARROW_WIDTH)
	grid.add_child(_menu_card("Home_normal", "Normal", "YOUR SETTLEMENT",
		"Endless and scored from March 1250. When you are overthrown, the final score earns Legacy Points once.", _choose.bind("normal"), "primary", "home"))
	grid.add_child(_menu_card("Home_legacy", "Legacy", "TALENTS",
		"Spend Legacy Points between settlements on four permanent talents.", _show_legacy.bind("normal"), "normal", "check"))
	grid.add_child(_menu_card("Home_challenges", "Challenges", "%d CHALLENGES" % CHALLENGE_ENTRIES.size(),
		"Every challenge in one list, from the Legacy challenge to Construction.", _show_view.bind(CHALLENGES), "normal", "warn"))
	grid.add_child(_menu_card("Home_archive", "Archive", "EARLIER SETTLEMENTS",
		"Earlier Normal settlements, each kept exactly as saved.", _show_view.bind(ARCHIVE), "normal", "next"))
	view.add_child(grid)
	_home_legacy = _label("", "MutedLabel", "HomeLegacy", true)
	view.add_child(_home_legacy)
	return view


func _build_challenges() -> Control:
	var view := _vbox(10, "ChallengesView")
	var grid := _grid("ChallengeGrid", NARROW_WIDTH)
	for entry in CHALLENGE_ENTRIES:
		var handler: Callable = _open_elsewhere.bind(entry[3], entry[4], CHALLENGES)
		if (entry[3] as String).is_empty():
			handler = _choose.bind(entry[4])
		grid.add_child(_menu_card("Challenge_" + entry[0], entry[1], entry[2], entry[6], handler, "normal", entry[5]))
	view.add_child(grid)
	return view


func _build_archive() -> Control:
	var view := _vbox(10, "ArchiveView")
	var grid := _grid("ArchiveGrid", NARROW_WIDTH)
	for entry in ARCHIVE_ENTRIES:
		grid.add_child(_menu_card("Archive_" + entry[0], entry[1], entry[2], entry[4], _open_elsewhere.bind(entry[3], "normal", ARCHIVE), "normal", "home"))
	view.add_child(grid)
	return view


func _build_legacy() -> Control:
	var view := _vbox(10, "LegacyView")
	var profile := _card("", "LegacyProfileCard")
	var body := _body(profile)
	var head := _hbox(10)
	head.add_child(_icon("check", ThemeScript.ACCENT, 26))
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
		var benefit := _label("", "", "TalentBenefit_" + talent, true)
		box.add_child(benefit)
		var buy = _button("", "Buy_" + talent, _ask_purchase.bind(talent), "normal", "up")
		buy.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		box.add_child(buy)
		var reason := _label("", "MutedLabel", "TalentReason_" + talent, true)
		box.add_child(reason)
		grid.add_child(card)
		_talent_ui[talent] = {"rank": rank, "benefit": benefit, "buy": buy, "reason": reason}
	view.add_child(grid)
	var run := _card("Finished runs", "LegacyRunCard", "check")
	_legacy_run = _label("", "", "LegacyRun", true)
	_body(run).add_child(_legacy_run)
	_legacy_history = _label("", "MutedLabel", "LegacyHistory", true)
	_body(run).add_child(_legacy_history)
	_body(run).add_child(_label(LegacyFeedback.rules_line(), "MutedLabel", "LegacyRules", true))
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
	Route.go(self, route_handler, scene, key, SELF_SCENE, view)


## A P11 entry: the menu an earlier settlement returns to.
func _follow_route_entry() -> void:
	var entry := Route.take(self)
	if not entry.is_empty():
		_show_view(str(entry.get("view", HOME)))


func _choose(key: String) -> void:
	if not _selector.visible or not Legacy.PROFILES.has(key) or _overlay.visible:
		return
	_leave_view = HOME if key == "normal" else CHALLENGES
	_scenario = LegacyController.new(key, save_root, storage_io)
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
	# The inherited People two-column breakpoint assumed the full viewport.
	# With wide safe insets it can force the fixed shell wider than the screen.
	var available := get_viewport_rect().size.x / _ui_scale - _insets.x - _insets.z
	for grid in _adaptive_grids:
		if grid.name == &"PeopleColumns":
			grid.columns = 1 if available < float(grid.get_meta("stack_below", 1180.0)) else 2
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
	_legacy_desk = LegacyController.new(_legacy_key, save_root, storage_io)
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


func _build_overview() -> Control:
	var page := super._build_overview()
	_legacy_card = _card("", "LegacyCard")
	var body := _body(_legacy_card)
	var head := _hbox(10)
	head.add_child(_icon("check", ThemeScript.ACCENT, 26))
	_legacy_card_title = _label("", "SectionLabel", "LegacyCardTitle", true)
	head.add_child(_legacy_card_title)
	body.add_child(head)
	_legacy_card_ranks = _label("", "", "LegacyCardRanks", true)
	body.add_child(_legacy_card_ranks)
	_legacy_card_bonus = _label("", "MutedLabel", "LegacyCardBonus", true)
	body.add_child(_legacy_card_bonus)
	_legacy_card_prepared = _label("", "WarnLabel", "LegacyCardPrepared", true)
	body.add_child(_legacy_card_prepared)
	page.add_child(_legacy_card)
	page.move_child(_legacy_card, page.get_node("ScoreCard").get_index() + 1)
	_open_legacy_button = _button("Legacy talents", "OpenLegacy", _on_open_legacy, "normal", "check")
	_new_run_button.get_parent().add_child(_open_legacy_button)
	_new_run_button.get_parent().move_child(_open_legacy_button, 1)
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


func _render_legacy_card() -> void:
	var controller := _legacy()
	var talents := controller.get_talents()
	_legacy_card.visible = not talents.is_empty() and not controller.is_terminal()
	if not _legacy_card.visible:
		return
	var practice := controller.is_practice()
	_set_text(_legacy_card_title, "Legacy · practice profile" if practice else "Legacy")
	_set_text(_legacy_card_ranks, LegacyFeedback.ranks_line(talents) + " When this run ends in an overthrow, its final score earns floor(score / 100) Legacy Points once (now %s)." % (
		LegacyFeedback.lp(Legacy.award_lp(controller.get_score()))))
	var bonus := LegacyFeedback.bonus_line(controller.get_bonus_estimate(), talents, false)
	_set_text(_legacy_card_bonus, bonus)
	_legacy_card_bonus.visible = not bonus.is_empty()
	var prepared := controller.is_prepared_turn()
	_set_text(_legacy_card_prepared, "Prepared plan: sealing it ends this run in an overthrow (the same roll against the same risk every time). Change the plan only to practise surviving; Restart challenge returns here." if prepared else "")
	_legacy_card_prepared.visible = prepared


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
	if baseline == null or run.is_empty():
		return
	var status: String = run.status
	_title.text = "%s · run %d" % [_name_of_slot(), run.serial]
	if controller.is_practice():
		_title.text += "  ·  PRACTICE"
	if status != "active":
		_title.text += "  ·  " + ChronicleFeedback.STATUS_LABELS[status]
		_objective.text = ChronicleFeedback.end_reason("normal", status, controller.get_last_row()) + " Spend its Legacy Points, then start the next settlement."
		return
	if controller.is_prepared_turn():
		_objective.text = "Legacy challenge (practice): a long scored run is one Seal from defeat. Seal the prepared plan: the townsfolk remove you, the final score earns practice Legacy Points once, then buy Preparedness for 5 LP on Legacy talents and start the next settlement with 5 more Food."
	elif controller.is_practice():
		_objective.text = "Legacy challenge (practice): an endless scored run in the practice profile, with the talents bought there. An overthrow earns practice Legacy Points; Restart challenge returns to the prepared start with 0 LP."
	else:
		_objective.text = "Endless scored run with your Legacy talents. Every sealed month you survive adds to the score; an overthrow ends the run, is recorded and earns floor(score / 100) Legacy Points once. At Unrest %d or more every Seal carries a chance of overthrow." % Politics.SAFE_BELOW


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
