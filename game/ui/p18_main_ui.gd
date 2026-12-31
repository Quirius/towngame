extends "res://ui/p16_main_ui.gd"
## P18 Milestone Cards on the accepted P16 ledger pages
## (docs/P18_MILESTONE_CARDS.md). The look, layout, tabs, Seal, Market,
## production, treasury, region reveal and every earlier route are P16's; the
## settlements are the P18 slots (P18MonthController) and the pages change
## only where P18 changes the rules:
##   Top bar   the Action point chip is hidden; a Cards chip shows the next
##             milestone or "Choose" while a card waits.
##   Cards     one full-screen choice of three cards (tier ribbon and border,
##             type and affinity, region-favoured marker, one short effect
##             line), each with its own Choose button and a confirmation; a
##             Reroll for the whole hand; Inspect town hides it (the Seal
##             stays off until the card is claimed); Last month opens the
##             report. It opens after the region reveal's Begin and after
##             every Seal that reaches a milestone.
##   Overview  a Milestone card (next milestone, population and peak,
##             rerolls, affinity chips, the waiting card) and, in the
##             Charter Year, its goal; the Projects summary is hidden.
##   Town      the Projects tab becomes the town's buildings, homes,
##             technologies, card odds and gates, affinities, Progression and
##             the claimed cards; no catalogue, research or action point.
##   People    no project workers or scholars (automatic housing stays).
##   Chronicle and report  the claimed cards; the month's milestones.
##   Legacy    the four P11 talents and the three Progression talents of the
##             fresh P18 profile, with ranks and prices.
## Menus: Home has Normal (P18), Legacy (the P18 profile), Challenges (the
## Charter Year first, then Timber Road and every earlier challenge in its
## own scene) and Archive (P16 Normal first, in its own scene, saves and
## profile, then P15 Normal and the earlier settlements).
const P18Controller := preload("res://app/p18_month_controller.gd")
const P18Text := preload("res://ui/p18_feedback.gd")
const P18ProfileScript := preload("res://app/p18_profile.gd")
const P18ProgScript := preload("res://domain/p18_progression.gd")
const P18CardsScript := preload("res://domain/p18_cards.gd")
const P17Replay := preload("res://app/p17_replay_diagnostic.gd")
const P18Replay := preload("res://app/p18_replay_diagnostic.gd")
const P18_SELF_SCENE := "res://ui/p18_main.tscn"
const P16_ENTRY_SCENE := "res://ui/p16_main.tscn"
const P17_ENTRY_SCENE := "res://ui/p17_main.tscn"
const P17ArchivedUI := preload("res://ui/p17_main_ui.gd")
const P18_HAND := 3
const P18_AFFINITY_CHIPS := 6
## [id, title, badge, scene ("" = this scene), slot key, icon, description, one-line summary].
const P18_CHARTER_CHALLENGE := ["guild_charter", "Guild Charter", "P18 · SPECIALIZATION", "", "guild_charter", "crown",
	"A prepared settlement with 3 Agricultural and 3 Forestry affinity points. Permanently recognize Agricultural, reach its second tier and claim the Shelterbelts hybrid before month 40. An optional practice-only suggested plan sets monthly decisions but never Seals. No Legacy Points or records.",
	"Lock Agricultural, tier II, and Shelterbelts hybrid."]
const P18_ARCHIVE_P16 := ["p16", "Geography Normal", "P16 · PROJECTS", P16_ENTRY_SCENE, "normal",
	"Your P16 settlement under the P16 rules with projects, research and the action point in its starting region, with its own saves, records and Legacy profile, kept exactly as saved. It never adds to the P18 profile.",
	"P16 rules and profile, kept exactly as saved."]

var _p18_cards_card: PanelContainer
var _p18_next: Label
var _p18_claimed: Label
var _p18_identity: Label
var _p18_reroll_chip: PanelContainer
var _p18_affinity: Array = []
var _p18_waiting: Label
var _p18_open
var _p18_result: Label
var _p18_odds: Label
var _p18_prog: Label
var _p18_charter_card: PanelContainer
var _p18_charter_goal: Label
var _p18_charter_short: Label
var _p18_charter_end: Label
var _p18_charter_guide: Label
var _p18_guild_suggest
var _p18_guild_restart
var _p18_header_chip: PanelContainer
var _p18_header_value: Label
var _p18_projects_page: Control
var _p18_town_card: PanelContainer
var _p18_town_summary: Label
var _p18_town_rows: Dictionary = {}
var _p18_town_tech: Label
var _p18_town_odds: Label
var _p18_town_gates: Label
var _p18_town_affinity: Array = []
var _p18_town_prog: Label
var _p18_town_history: Label
var _p18_hidden: Array = []
var _p18_chronicle_card: PanelContainer
var _p18_chronicle_list: Label
var _p18_overlay: PanelContainer
var _p18_margin: MarginContainer
var _p18_dialog: PanelContainer
var _p18_compact_header: VBoxContainer
var _p18_stock_row: HBoxContainer
var _p18_card_foot: HBoxContainer
var _p18_nav_scroll: ScrollContainer
var _p18_nav_labels: Dictionary = {}
var _p18_scroll: ScrollContainer
var _p18_hand: GridContainer
var _p18_title: Label
var _p18_kicker: Label
var _p18_intro: Label
var _p18_faces: Array = []
var _p18_odds_line: Label
var _p18_reroll_note: Label
var _p18_reroll
var _p18_inspect
var _p18_report
var _p18_card_restart
var _p18_card_guide: Label
var _p18_blocker: Label
var _p18_offer: Dictionary = {}
var _p18_inspect_key := ""
var _p18_notice := ""
var _p18_prog_ui: Dictionary = {}
var _p18_replay_label: Label
var _p18_replay_text := "P18 cards replay: not run"
var _p18_replay_result: Dictionary = {}


func _init() -> void:
	super()
	save_root = P18Controller.P18_ROOT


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
		var balance := P12Replay.run()
		print("towngame P12 balance replay diagnostic: ", JSON.stringify(P12Replay.summary(balance)))
		var market := P13Replay.run()
		print("towngame P13 market replay diagnostic: ", JSON.stringify(P13Replay.summary(market)))
		var production := P14Replay.run()
		print("towngame P14 production replay diagnostic: ", JSON.stringify(P14Replay.summary(production)))
		var research := P15Replay.run()
		print("towngame P15 research replay diagnostic: ", JSON.stringify(P15Replay.summary(research)))
		var geography := P16Replay.run()
		print("towngame P16 geography replay diagnostic: ", JSON.stringify(P16Replay.summary(geography)))
		var older_cards := P17Replay.run()
		print("towngame P17 cards replay diagnostic: ", JSON.stringify(P17Replay.summary(older_cards)))
		var cards := P18Replay.run()
		print("towngame P18 cards replay diagnostic: ", JSON.stringify(P18Replay.summary(cards)))
		# Every earlier pin must MATCH (P15 and P16 pinned); P18 is independently pinned.
		get_tree().quit(0 if result.ok and seasonal.ok and political.ok and crises.ok and policies.ok and chronicle.ok and legacy.ok and balance.ok
			and market.ok and production.ok and research.ok and research.pinned and geography.ok and geography.pinned and older_cards.ok and older_cards.pinned and cards.ok and cards.pinned else 1)
		return
	super._ready()


func _self_scene() -> String:
	return P18_SELF_SCENE


func _is_slot_key(key: String) -> bool:
	return P18Controller.P18_KEYS.has(key)


func _new_legacy_desk(key: String) -> LegacyController:
	return P18Controller.new(key, save_root, storage_io)


func _p18c() -> P18Controller:
	return _scenario as P18Controller


func _name_of_slot() -> String:
	return str(P18Controller.P18_KEYS.get(_p18c().get_p18_key(), "Normal"))


## The Charter Year first, then Timber Road in the P16 scene, then every
## earlier challenge in its own scene.
static func p18_challenges() -> Array:
	var out := [P18_CHARTER_CHALLENGE.duplicate()]
	for entry in P17ArchivedUI.p17_challenges():
		var copy: Array = (entry as Array).duplicate()
		if (copy[3] as String).is_empty():
			copy[3] = P17_ENTRY_SCENE
		out.append(copy)
	return out


static func p18_archive() -> Array:
	var out := [["p17", "Milestone Cards Normal", "P17 - CARDS", P17_ENTRY_SCENE, "normal", "Your P17 settlement under its own original milestone-card rules, with saves, records and Legacy profile unchanged.", "P17 rules and profile, kept exactly as saved."]]
	for entry in P17ArchivedUI.p17_archive():
		out.append((entry as Array).duplicate())
	return out


# --- Menus ------------------------------------------------------------------------

func _build_home() -> Control:
	var view := _vbox(10, "HomeView")
	var grid := _grid("HomeGrid", NARROW_WIDTH)
	grid.add_child(_menu_card("Home_normal", "Normal", "YOUR SETTLEMENT", "Endless; every building comes from milestone cards. An overthrow earns Legacy Points.",
		"Endless from March 1250 in a starting region drawn once for the run. There are no construction projects, research or action points: at every population milestone you claim one of three free cards (a building, an upgrade, homes or a permanent technology) and it takes effect at once. When you are overthrown, floor(score / 100) Legacy Points are earned once in your fresh P18 profile.",
		_choose.bind("normal"), "primary", "home"))
	var legacy := _menu_card("Home_legacy", "Legacy", "TALENTS", "Seven permanent talents, bought between settlements.",
		"Spend P18 Legacy Points between settlements on the four talents you know and three Progression talents: sooner milestones, more rerolls and better card odds. The P17 and earlier profiles stay with their settlements in the Archive.",
		_show_legacy.bind("normal"), "normal", "crown")
	grid.add_child(legacy)
	grid.add_child(_menu_card("Home_challenges", "Challenges", "%d CHALLENGES" % p18_challenges().size(), "Every challenge in one list.",
		"Every challenge in one list, from the P18 Guild Charter to Construction.", _show_view.bind(CHALLENGES), "normal", "warn"))
	grid.add_child(_menu_card("Home_archive", "Archive", "EARLIER SETTLEMENTS", "Earlier Normal settlements, kept as saved.",
		"Earlier Normal settlements under their own rules, each kept exactly as saved, from P17 Normal back to the first sandbox.",
		_show_view.bind(ARCHIVE), "normal", "book"))
	view.add_child(grid)
	_home_legacy = _label("", "ChipLabel", "HomeLegacy", true)
	legacy.find_child("Home_legacy_summary", true, false).get_parent().add_child(_home_legacy)
	return view


func _build_challenges() -> Control:
	var view := _vbox(10, "ChallengesView")
	var grid := _grid("ChallengeGrid", NARROW_WIDTH)
	for entry in p18_challenges():
		var handler: Callable = _open_elsewhere.bind(entry[3], entry[4], CHALLENGES)
		if (entry[3] as String).is_empty():
			handler = _choose.bind(entry[4])
		grid.add_child(_menu_card("Challenge_" + entry[0], entry[1], entry[2], entry[7], entry[6], handler, "normal", entry[5]))
	view.add_child(grid)
	return view


func _build_archive() -> Control:
	var view := _vbox(10, "ArchiveView")
	var grid := _grid("ArchiveGrid", NARROW_WIDTH)
	for entry in p18_archive():
		grid.add_child(_menu_card("Archive_" + entry[0], entry[1], entry[2], entry[6], entry[5], _open_elsewhere.bind(entry[3], entry[4], ARCHIVE),
			"normal", "home"))
	view.add_child(grid)
	return view


## The P18 profile's balance on Home (the P11 reader cannot read it).
func _render_menu_view() -> void:
	super._render_menu_view()
	if _view == HOME and _home_legacy != null:
		var profile := P18ProfileScript.new(P18Controller.p18_profile_directory(save_root), "normal", storage_io)
		_set_text(_home_legacy, ("Legacy: %s to spend." % LegacyFeedback.lp(profile.balance())) if profile.reload() else "Legacy cannot be read right now.")


# --- Legacy: the three Progression talents ------------------------------------------

func _build_legacy() -> Control:
	var view := super._build_legacy()
	var grid := view.find_child("TalentGrid", true, false) as Control
	if grid == null:
		return view
	for talent in P18ProgScript.TALENTS:
		var card := _card("", "Talent_" + talent)
		var box := _body(card)
		var row := _hbox(10)
		row.add_child(_icon(P18ProgScript.TALENT_ICONS[talent], ThemeScript.ACCENT, 26))
		row.add_child(_label(P18ProgScript.TALENT_LABELS[talent], "SectionLabel", "TalentName_" + talent, true))
		var rank := _label("", "ValueLabel", "TalentRank_" + talent)
		row.add_child(rank)
		box.add_child(row)
		box.add_child(_kicker("Progression · ranks 0-%d" % P18ProgScript.MAX_RANK, "TalentKind_" + talent))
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
		_p18_prog_ui[talent] = {"rank": rank, "pips": pips, "benefit": benefit, "buy": buy, "reason": reason}
	return view


func _render_legacy() -> void:
	super._render_legacy()
	if _legacy_desk == null:
		return
	var profile_view := _legacy_desk.get_profile_view()
	var readable: bool = int(profile_view.balance) >= 0
	for talent in P18ProgScript.TALENTS:
		if not _p18_prog_ui.has(talent):
			continue
		var ui: Dictionary = _p18_prog_ui[talent]
		var rank: int = int((profile_view.ranks as Dictionary).get(talent, 0))
		_set_text(ui.rank, "Rank %d of %d" % [rank, P18ProgScript.MAX_RANK])
		var pips: Array = []
		for i in P18ProgScript.MAX_RANK:
			pips.append([1, ThemeScript.ACCENT if i < rank else ThemeScript.PANEL_RAISED])
		ui.pips.set_segments(pips, P18ProgScript.MAX_RANK)
		_set_text(ui.benefit, P18Text.talent_benefit(talent, rank))
		_set_button_text(ui.buy, P18Text.talent_buy_text(rank))
		var reason := _legacy_desk.purchase_blocker(talent) if readable else "Legacy cannot be read right now."
		ui.buy.disabled = not reason.is_empty()
		_set_text(ui.reason, reason)
		(ui.reason as Label).visible = not reason.is_empty()


func _ask_purchase(talent: String) -> void:
	if not P18ProgScript.is_progression(talent):
		super._ask_purchase(talent)
		return
	if not _selector.visible or _overlay.visible or _view != LEGACY_VIEW or _legacy_desk == null:
		return
	if not _legacy_desk.purchase_blocker(talent).is_empty():
		return
	var profile_view := _legacy_desk.get_profile_view()
	var rank: int = int((profile_view.ranks as Dictionary).get(talent, 0)) + 1
	var generation: int = profile_view.generation
	_ask(P18Text.talent_question(talent, rank), "Buy rank %d" % rank, _purchase.bind(_legacy_desk, talent, generation))


# --- Building -----------------------------------------------------------------------

func _build() -> void:
	super._build()
	var rule := _chronicle_page.find_child("ChronicleRule", true, false) as Label
	if rule != null:
		rule.text = rule.text + " " + P18Text.rule_line()
	_p18_chronicle_card = _card("Milestone cards claimed", "ChronicleCards", "crown")
	_p18_chronicle_list = _label("", "", "ChronicleCardsList", true)
	_body(_p18_chronicle_card).add_child(_p18_chronicle_list)
	_chronicle_page.add_child(_p18_chronicle_card)
	_chronicle_page.move_child(_p18_chronicle_card, mini(1, _chronicle_page.get_child_count() - 1))
	for node_name in ["ProjectsSummaryCard", "PeopleProjectsCard"]:
		var node := find_child(node_name, true, false) as Control
		if node != null:
			_p18_hidden.append(node)
	if _nav_buttons.size() > Tab.PROJECTS:
		_set_button_text(_nav_buttons[Tab.PROJECTS], "Town")
	_p18_overlay = _build_card_modal()
	add_child(_p18_overlay)
	_p18_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	move_child(_p18_overlay, _overlay.get_index())


func _build_top_bar() -> Control:
	var panel := super._build_top_bar()
	var chip := PanelContainer.new()
	chip.name = "CardsChip"
	chip.theme_type_variation = "BadgePanel"
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.tooltip_text = "Milestone cards: the next population milestone, or Choose while a card waits."
	var chip_row := _hbox(6)
	chip_row.add_child(_icon("crown", ThemeScript.ACCENT, 22, "HeaderCardsIcon"))
	var chip_text := _vbox(0)
	chip_text.add_child(_label("Cards", "CaptionLabel", "HeaderCardsCaption"))
	_p18_header_value = _label("-", "BadgeLabel", "HeaderCards")
	chip_text.add_child(_p18_header_value)
	chip_row.add_child(chip_text)
	chip.add_child(chip_row)
	_header_row.add_child(chip)
	var ap := _header_row.get_node_or_null("APChip") as Control
	if ap != null:
		_header_row.move_child(chip, ap.get_index() + 1)
		ap.visible = false
	_p18_header_chip = chip
	return panel


func _build_overview() -> Control:
	var page := super._build_overview()
	_p18_cards_card = _card("", "MilestoneCard")
	var body := _body(_p18_cards_card)
	var head := _hbox(10, "MilestoneHead")
	head.add_child(_icon("crown", ThemeScript.ACCENT, 30, "MilestoneIcon"))
	var names := _vbox(2)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.add_child(_kicker("Milestone cards", "MilestoneKicker"))
	_p18_next = _label("", "SectionLabel", "MilestoneNext", true)
	names.add_child(_p18_next)
	head.add_child(names)
	head.add_child(_details_button("milestones"))
	body.add_child(head)
	_p18_claimed = _label("", "MutedLabel", "MilestoneClaimed", true)
	body.add_child(_p18_claimed)
	_p18_identity = _label("", "ValueLabel", "SpecializationBadge", true)
	body.add_child(_p18_identity)
	var chips := _flow("MilestoneChips")
	_p18_reroll_chip = _chip("MilestoneRerolls", "more", ThemeScript.ACCENT)
	_p18_reroll_chip.tooltip_text = "Rerolls replace a whole hand of three cards; they are finite."
	chips.add_child(_p18_reroll_chip)
	for i in P18_AFFINITY_CHIPS:
		var chip := _chip("MilestoneAffinity_%d" % i, "scales", ThemeScript.ACCENT)
		chip.tooltip_text = "Claimed cards of this affinity. The region favours some affinities: their cards come a little more often (never only those)."
		chips.add_child(chip)
		_p18_affinity.append(chip)
	body.add_child(chips)
	var row := _hbox(10, "MilestoneWaitRow")
	_p18_waiting = _label("", "WarnLabel", "MilestoneWaiting", true)
	_p18_waiting.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_p18_waiting.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_p18_waiting)
	_p18_open = _button("Choose card", "CardOpen", _on_card_open, "primary", "crown")
	row.add_child(_p18_open)
	body.add_child(row)
	_p18_result = _label("", "GainLabel", "MilestoneResult", true)
	body.add_child(_p18_result)
	var more := _details_box("milestones", body)
	_p18_odds = _label("", "MutedLabel", "MilestoneOdds", true)
	more.add_child(_p18_odds)
	_p18_prog = _label("", "MutedLabel", "MilestoneProgression", true)
	more.add_child(_p18_prog)
	more.add_child(_label(P18Text.rule_line(), "MutedLabel", "MilestoneRule", true))
	page.add_child(_p18_cards_card)
	page.move_child(_p18_cards_card, mini(_region_card.get_index() + 1, page.get_child_count() - 1))
	_p18_charter_card = _card("", "CharterCard")
	var cb := _body(_p18_charter_card)
	var charter_head := _hbox(10)
	charter_head.add_child(_icon("laurel", ThemeScript.ACCENT, 26))
	charter_head.add_child(_kicker("Guild Charter · practice", "CharterKicker"))
	cb.add_child(charter_head)
	_p18_charter_short = _label("", "SectionLabel", "CharterProgress", true)
	cb.add_child(_p18_charter_short)
	_p18_charter_end = _label("", "WarnLabel", "CharterEnd", true)
	cb.add_child(_p18_charter_end)
	_p18_charter_guide = _label("", "ValueLabel", "CharterGuide", true)
	cb.add_child(_p18_charter_guide)
	_p18_charter_goal = _label("", "MutedLabel", "CharterGoal", true)
	cb.add_child(_p18_charter_goal)
	var actions := _flow("CharterActions")
	_p18_guild_suggest = _button("Prepare suggested practice plan", "GuildSuggestedPlan", _on_guild_suggest, "normal", "check")
	actions.add_child(_p18_guild_suggest)
	# Practice only: back to the prepared checkpoint, asked first (never Normal).
	_p18_guild_restart = _button("Restart challenge", "GuildRestart", _ask_restart, "normal", "back")
	actions.add_child(_p18_guild_restart)
	cb.add_child(actions)
	# Keep the two practice controls above the explanatory text and regional
	# card, so a phone player sees Restart without scrolling.
	cb.move_child(actions, _p18_charter_short.get_index() + 1)
	page.add_child(_p18_charter_card)
	page.move_child(_p18_charter_card, 0)
	_p18_cards_card.visible = false
	_p18_charter_card.visible = false
	return page


## The Projects tab becomes the Town page; P15's project parts stay built
## (their renderers run) but hidden.
func _build_projects() -> Control:
	var page := super._build_projects()
	_p18_projects_page = page
	_p18_town_card = _card("Town", "TownCard", "home")
	var body := _body(_p18_town_card)
	_p18_town_summary = _label("", "ValueLabel", "TownSummary", true)
	body.add_child(_p18_town_summary)
	var grid := _grid("TownBuildings", NARROW_WIDTH)
	for kind in P18Text.TOWN_KINDS:
		var row := _hbox(8, "TownRow_" + kind)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var icon_kind: String = P18Text.KIND_ICONS[kind]
		row.add_child(_icon(icon_kind, _color_of(icon_kind), 22))
		var value := _label("", "ValueLabel", "TownBuilding_" + kind, false)
		value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(value)
		grid.add_child(row)
		_p18_town_rows[kind] = value
	body.add_child(grid)
	body.add_child(_kicker("Technologies", "TownTechKicker"))
	_p18_town_tech = _label("", "", "TownTech", true)
	body.add_child(_p18_town_tech)
	body.add_child(_kicker("Next cards", "TownOddsKicker"))
	_p18_town_odds = _label("", "", "TownOdds", true)
	body.add_child(_p18_town_odds)
	var chips := _flow("TownAffinity")
	for i in P18_AFFINITY_CHIPS:
		var chip := _chip("TownAffinity_%d" % i, "scales", ThemeScript.ACCENT)
		chips.add_child(chip)
		_p18_town_affinity.append(chip)
	body.add_child(chips)
	_p18_town_prog = _label("", "MutedLabel", "TownProgression", true)
	body.add_child(_p18_town_prog)
	body.add_child(_details_button("town_cards"))
	var more := _details_box("town_cards", body)
	_p18_town_gates = _label("", "MutedLabel", "TownGates", true)
	more.add_child(_p18_town_gates)
	_p18_town_history = _label("", "MutedLabel", "TownHistory", true)
	more.add_child(_p18_town_history)
	page.add_child(_p18_town_card)
	page.move_child(_p18_town_card, 0)
	return page


func _build_debug() -> Control:
	var page := super._build_debug()
	var card := _card("P18 cards replay", "P18ReplayCard")
	var body := _body(card)
	var row := _hbox(10)
	row.add_child(_button("Run P18 replay", "P18ReplayRun", _on_p18_replay_pressed, "normal"))
	_p18_replay_label = _label(_p18_replay_text, "DebugLabel", "P18ReplayStatus", true)
	_p18_replay_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_p18_replay_label)
	body.add_child(row)
	body.add_child(_label("In-memory P18 replay: %d months of P18 Normal run 1 and the %d-month Charter Year route by a fixed card policy over the default plans, every card commit and sampled Seals round-tripped through the codec, run twice; it never opens a save." % [
		P18Replay.NORMAL_MONTHS, P18Replay.CHARTER_MONTHS], "DebugLabel", "P18ReplayNote", true))
	page.add_child(card)
	page.move_child(card, mini(11, page.get_child_count() - 1))
	return page


## The card choice: a full-screen scrim over the settlement, one dialog with
## a fixed heading and footer around a touch scroller holding three cards.
func _build_card_modal() -> PanelContainer:
	var overlay := PanelContainer.new()
	overlay.name = "CardOverlay"
	overlay.theme_type_variation = "OverlayPanel"
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.visible = false
	_p18_margin = MarginContainer.new()
	_p18_margin.name = "CardMargin"
	_p18_margin.mouse_filter = Control.MOUSE_FILTER_PASS
	overlay.add_child(_p18_margin)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_PASS
	_p18_margin.add_child(center)
	_p18_dialog = PanelContainer.new()
	_p18_dialog.name = "CardDialog"
	_p18_dialog.theme_type_variation = "DialogPanel"
	center.add_child(_p18_dialog)
	var box := _vbox(8, "CardBox")
	_p18_dialog.add_child(box)
	var head := _hbox(10, "CardHead")
	head.add_child(_icon("crown", ThemeScript.ACCENT, 28, "CardHeadIcon"))
	_p18_title = _label("", "SectionLabel", "CardTitle", true)
	_p18_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_p18_title)
	_p18_kicker = _kicker("", "CardKicker")
	head.add_child(_p18_kicker)
	box.add_child(head)
	_p18_intro = _label("", "MutedLabel", "CardIntro", true)
	box.add_child(_p18_intro)
	# Guild Charter only: the practice route's card for this milestone.
	_p18_card_guide = _label("", "GainLabel", "CardGuide", true)
	_p18_card_guide.visible = false
	box.add_child(_p18_card_guide)
	var touch_scroll := ScrollScript.new()
	touch_scroll.drag_deadzone = _px(SCROLL_DEADZONE)
	touch_scroll.name = "CardScroll"
	touch_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	touch_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	touch_scroll.scroll_deadzone = int(_px(SCROLL_DEADZONE))
	_p18_scroll = touch_scroll
	box.add_child(touch_scroll)
	var hand := GridContainer.new()
	_p18_hand = hand
	hand.name = "CardHand"
	hand.columns = P18_HAND
	hand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hand.add_theme_constant_override("h_separation", int(_px(12)))
	hand.add_theme_constant_override("v_separation", int(_px(12)))
	touch_scroll.add_child(hand)
	for i in P18_HAND:
		hand.add_child(_build_face(i))
	_p18_odds_line = _label("", "MutedLabel", "CardOdds", true)
	box.add_child(_p18_odds_line)
	_p18_blocker = _label("", "WarnLabel", "CardBlocker", true)
	box.add_child(_p18_blocker)
	var foot := _hbox(10, "CardFoot")
	_p18_card_foot = foot
	_p18_reroll_note = _label("", "MutedLabel", "CardRerollNote", true)
	_p18_reroll_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_p18_reroll_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	foot.add_child(_p18_reroll_note)
	# Guild Charter only (hidden in Normal): restart the practice, asked first.
	_p18_card_restart = _button("Restart challenge", "CardRestart", _on_card_restart, "quiet", "back")
	_p18_card_restart.visible = false
	foot.add_child(_p18_card_restart)
	_p18_report = _button("Last month", "CardReport", _on_card_report, "quiet", "check")
	foot.add_child(_p18_report)
	_p18_inspect = _button("Inspect town", "CardInspect", _on_card_inspect, "normal", "home")
	_p18_inspect.tooltip_text = "Look at the town and adjust the plan first; your plan changes are kept when you claim or reroll. The Seal stays off until a card is claimed."
	foot.add_child(_p18_inspect)
	_p18_reroll = _button("Reroll all three", "CardReroll", _on_card_reroll, "normal", "more")
	foot.add_child(_p18_reroll)
	box.add_child(foot)
	_make_passive(box)
	return overlay


func _build_face(i: int) -> Control:
	var panel := PanelContainer.new()
	panel.name = "CardFace_%d" % i
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var style := StyleBoxFlat.new()
	style.bg_color = ThemeScript.PANEL_RAISED
	style.border_color = P18Text.tier_color("common")
	style.set_border_width_all(int(_px(3)))
	style.set_corner_radius_all(int(_px(10)))
	style.content_margin_left = _px(12)
	style.content_margin_right = _px(12)
	style.content_margin_top = _px(10)
	style.content_margin_bottom = _px(10)
	panel.add_theme_stylebox_override("panel", style)
	var box := _vbox(6)
	panel.add_child(box)
	var tier := _kicker("", "CardTier_%d" % i)
	box.add_child(tier)
	var head := _hbox(8)
	var icon = _icon("build", ThemeScript.ACCENT, 28, "CardIcon_%d" % i)
	head.add_child(icon)
	var title := _label("", "SectionLabel", "CardName_%d" % i, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	box.add_child(head)
	var kind := _label("", "MutedLabel", "CardType_%d" % i, true)
	box.add_child(kind)
	var chips := _flow("CardChips_%d" % i)
	var affinity := _chip("CardAffinity_%d" % i, "scales", ThemeScript.ACCENT)
	chips.add_child(affinity)
	var region := _chip("CardRegion_%d" % i, REGION, ThemeScript.ACCENT)
	region.tooltip_text = "Your region favours this affinity: such cards come a little more often."
	chips.add_child(region)
	var basic := _chip("CardBasic_%d" % i, "check", ThemeScript.MUTED)
	basic.tooltip_text = "A basic card: every hand holds at least one."
	chips.add_child(basic)
	box.add_child(chips)
	var effect := _label("", "", "CardText_%d" % i, true)
	effect.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(effect)
	var choose = _button("Choose", "CardChoose_%d" % i, _on_card_choose.bind(i), "primary", "check")
	choose.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(choose)
	_p18_faces.append({"panel": panel, "style": style, "tier": tier, "icon": icon, "title": title, "kind": kind, "affinity": affinity, "region": region,
		"basic": basic, "text": effect, "choose": choose})
	return panel


## The usual ledger remains unchanged on wide layouts. At very narrow
## logical widths, move the five stock indicators beneath the date and cards
## rather than letting the inherited header force the whole page off screen.
func _fit_header() -> void:
	if _header_row == null or _margin == null:
		return
	var tight := get_viewport_rect().size.x / _ui_scale < 800.0
	if _p18_compact_header == null and tight:
		var bar := _header_row.get_parent()
		_p18_compact_header = _vbox(2, "CompactHeader")
		bar.add_child(_p18_compact_header)
		_header_row.reparent(_p18_compact_header, false)
		_p18_stock_row = _hbox(8, "CompactStocks")
		_p18_compact_header.add_child(_p18_stock_row)
		for child in _header_row.get_children():
			if str(child.name).begins_with("HeaderCounter_"):
				child.reparent(_p18_stock_row, false)
				(child as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	elif _p18_compact_header != null and not tight:
		var bar := _p18_compact_header.get_parent()
		for child in _p18_stock_row.get_children():
			child.reparent(_header_row, false)
			(child as Control).size_flags_horizontal = Control.SIZE_FILL
		_header_row.reparent(bar, false)
		bar.remove_child(_p18_compact_header)
		_p18_compact_header.queue_free()
		_p18_compact_header = null
		_p18_stock_row = null
	if tight:
		_header_level(-1)
		for caption in _header_captions:
			caption.visible = false
	else:
		super._fit_header()


func _apply_layout() -> void:
	super._apply_layout()
	if _p18_margin == null:
		return
	# A Godot Container can exceed its parent's viewport at its minimum size.
	# Compute the choice from the actual viewport, not that expanded Control.
	var logical := get_viewport_rect().size / _ui_scale
	var tight := logical.x < 800.0
	if _nav_rail != null:
		if tight and _p18_nav_scroll == null:
			var body := _nav_rail.get_parent()
			var index := _nav_rail.get_index()
			_p18_nav_scroll = ScrollScript.new()
			_p18_nav_scroll.name = "CompactNavScroll"
			_p18_nav_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
			_p18_nav_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
			_p18_nav_scroll.custom_minimum_size.x = _px(64)
			body.add_child(_p18_nav_scroll)
			body.move_child(_p18_nav_scroll, index)
			_nav_rail.reparent(_p18_nav_scroll, false)
			_nav_rail.custom_minimum_size.x = _px(48)
			_nav_rail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			for b in _nav_buttons:
				_p18_nav_labels[b] = b.text
				b.tooltip_text = b.text
				b.left_aligned = false
				_set_button_text(b, "")
		elif not tight and _p18_nav_scroll != null:
			var body := _p18_nav_scroll.get_parent()
			var index := _p18_nav_scroll.get_index()
			_nav_rail.reparent(body, false)
			body.move_child(_nav_rail, index)
			body.remove_child(_p18_nav_scroll)
			_p18_nav_scroll.queue_free()
			_p18_nav_scroll = null
			for b in _nav_buttons:
				b.left_aligned = true
				_set_button_text(b, str(_p18_nav_labels.get(b, b.text)))
			_p18_nav_labels.clear()
		if tight:
			_nav_rail.custom_minimum_size.x = _px(48)
			_seal_hint.visible = false
			_seal_button.custom_minimum_size.x = _px(170)
		else:
			_seal_hint.visible = true
	if _scroll != null:
		_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO if tight else ScrollContainer.SCROLL_MODE_DISABLED
	var pad := 8.0 if tight else 12.0
	_p18_margin.add_theme_constant_override("margin_left", int(_px(_insets.x + pad)))
	_p18_margin.add_theme_constant_override("margin_top", int(_px(_insets.y + pad)))
	_p18_margin.add_theme_constant_override("margin_right", int(_px(_insets.z + pad)))
	_p18_margin.add_theme_constant_override("margin_bottom", int(_px(_insets.w + pad)))
	var compact_gutter := 24.0 if tight else 0.0
	var width := minf(1120.0, logical.x - _insets.x - _insets.z - 2.0 * pad - compact_gutter)
	var height := logical.y - _insets.y - _insets.w - 2.0 * pad - compact_gutter
	_p18_dialog.custom_minimum_size = Vector2(_px(maxf(width, 0.0)), _px(maxf(height, 0.0)))
	var side_by_side := width - 72.0 >= 3.0 * 200.0
	_p18_hand.columns = P18_HAND if side_by_side else 1
	_p18_scroll.custom_minimum_size.y = _px(52) if tight else 0
	# On a narrow dialog, give the explanatory note its own full-width row
	# instead of squeezing it into a few pixels next to the three actions.
	var box := _p18_card_foot.get_parent()
	var note_parent := _p18_reroll_note.get_parent()
	if tight and note_parent == _p18_card_foot:
		_p18_reroll_note.reparent(box, false)
		box.move_child(_p18_reroll_note, _p18_card_foot.get_index())
	elif not tight and note_parent != _p18_card_foot:
		_p18_reroll_note.reparent(_p18_card_foot, false)
		_p18_card_foot.move_child(_p18_reroll_note, 0)
	_p18_reroll_note.size_flags_vertical = Control.SIZE_FILL
	_set_button_text(_p18_report, "Report" if tight else "Last month")
	_set_button_text(_p18_inspect, "Inspect" if tight else "Inspect town")
	_set_button_text(_p18_reroll, "Reroll" if tight else "Reroll all three")
	_set_button_text(_p18_card_restart, "Restart" if tight else "Restart challenge")
	for face in _p18_faces:
		var face_width := minf(320.0, maxf(200.0, (width - 72.0) / 3.0)) if side_by_side else 0.0
		(face["panel"] as Control).custom_minimum_size = Vector2(_px(face_width), 0)
		var choose = face["choose"]
		choose.custom_minimum_size = Vector2(0, _px(ThemeScript.TOUCH_TARGET))
	for button in [_p18_reroll, _p18_inspect, _p18_report, _p18_card_restart]:
		button.custom_minimum_size = Vector2(_px(112 if tight else 150), _px(ThemeScript.TOUCH_TARGET))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL if tight else Control.SIZE_FILL


# --- Rendering --------------------------------------------------------------------

## One refresh reads the saved state through one shared view copy
## (P18MonthController.begin_view) instead of a fresh copy per read.
func _refresh() -> void:
	if _scenario == null:
		return
	var controller := _p18c()
	controller.begin_view()
	super._refresh()
	_render_p18()
	controller.end_view()


func _render_p18() -> void:
	if _scenario == null or _p18_cards_card == null:
		return
	var controller := _p18c()
	for node in _p18_hidden:
		(node as Control).visible = false
	if _p18_projects_page != null:
		for child in _p18_projects_page.get_children():
			if child is Control and child != _p18_town_card:
				(child as Control).visible = false
	var ap := _header_row.get_node_or_null("APChip") as Control
	if ap != null:
		ap.visible = false
	var cards := controller.get_cards_view()
	var ended: bool = controller.is_terminal()
	if cards.is_empty():
		_p18_cards_card.visible = false
		_p18_header_chip.visible = false
	else:
		# The claim line lasts until the next Seal (or a reopen).
		if controller.get_card_outcome().is_empty():
			_p18_notice = ""
		_render_milestones(controller, cards, ended)
		_render_town(cards)
		_render_chronicle_cards(cards)
	_render_charter(controller)
	_render_card_modal(controller)
	# The status bar and Details toggles again, now that the P18 parts are set.
	_fit_header()
	_apply_details()


func _render_milestones(controller: P18Controller, cards: Dictionary, ended: bool) -> void:
	_p18_cards_card.visible = not ended
	var waiting: bool = cards["pending"]
	_p18_header_chip.visible = not ended
	_set_text(_p18_header_value, "Choose" if waiting else "at %d" % int(cards["next_threshold"]))
	_set_text(_p18_next, P18Text.next_line(cards))
	_set_text(_p18_claimed, P18Text.claimed_line(cards))
	_set_text(_p18_identity, P18Text.specialization_line(cards))
	_set_chip(_p18_reroll_chip, "more", ThemeScript.ACCENT, P18Text.rerolls(int(cards["rerolls"])), "ChipLabel" if int(cards["rerolls"]) > 0 else "ChipMutedLabel")
	_fill_affinity(_p18_affinity, cards)
	var blocker := controller.card_blocker() if waiting else ""
	var wait_text := ""
	if waiting:
		wait_text = "A milestone card is waiting: claim it before the Seal. Plan changes you make meanwhile are kept." if blocker.is_empty() else blocker
	_set_text(_p18_waiting, wait_text)
	_p18_waiting.visible = waiting
	_p18_open.visible = waiting
	_p18_open.disabled = not blocker.is_empty()
	_set_text(_p18_result, _p18_notice)
	_p18_result.visible = not _p18_notice.is_empty()
	_set_text(_p18_odds, "%s at the %d-resident milestone. %s" % [P18Text.odds_line(cards["odds"], int(cards["odds_threshold"])), int(cards["odds_threshold"]),
		P18Text.gates_line(cards)])
	_set_text(_p18_prog, P18Text.progression_line(cards["progression"]))


func _fill_affinity(chips: Array, cards: Dictionary) -> void:
	var rows := P18Text.affinity_chips(cards)
	for i in chips.size():
		var chip: PanelContainer = chips[i]
		if i < rows.size():
			var row: Dictionary = rows[i]
			var icon_kind: String = P18Text.AFFINITY_ICONS.get(row["affinity"], "scales")
			_set_chip(chip, icon_kind if not row["favoured"] else REGION, _color_of(icon_kind), row["text"], "ChipGainLabel" if row["favoured"] else "ChipLabel")
		else:
			_set_chip(chip, "scales", ThemeScript.ACCENT, "")


func _render_town(cards: Dictionary) -> void:
	if _p18_town_card == null:
		return
	_set_text(_p18_town_summary, "%d homes (%d from cards) · %d residents, peak %d · next milestone at %d" % [int(cards["housing_units"]), int(cards["homes"]),
		int(cards["population"]), int(cards["peak"]), int(cards["next_threshold"])])
	var buildings: Dictionary = cards["buildings"]
	for kind in _p18_town_rows:
		_set_text(_p18_town_rows[kind], P18Text.building_line(kind, int(buildings.get(kind, 0))))
	_set_text(_p18_town_tech, P18Text.tech_line(cards))
	_set_text(_p18_town_odds, "%s at %d residents · %s" % [P18Text.odds_line(cards["odds"], int(cards["odds_threshold"])), int(cards["odds_threshold"]),
		P18Text.rerolls(int(cards["rerolls"]))])
	_set_text(_p18_town_gates, P18Text.gates_line(cards))
	_fill_affinity(_p18_town_affinity, cards)
	_set_text(_p18_town_prog, P18Text.progression_line(cards["progression"]))
	var lines := PackedStringArray()
	for entry in cards["history"]:
		lines.append(P18Text.history_line(entry))
	_set_text(_p18_town_history, "\n".join(lines) if not lines.is_empty() else "No card claimed yet.")


func _render_chronicle_cards(cards: Dictionary) -> void:
	if _p18_chronicle_list == null:
		return
	var lines := PackedStringArray()
	for entry in cards["history"]:
		lines.append(P18Text.history_line(entry))
	_set_text(_p18_chronicle_list, "\n".join(lines) if not lines.is_empty() else "No card claimed yet.")


func _render_charter(controller: P18Controller) -> void:
	var view := controller.get_charter_view()
	_p18_charter_card.visible = not view.is_empty()
	if view.is_empty():
		return
	_set_text(_p18_charter_short, P18Text.charter_short(view))
	_set_text(_p18_charter_goal, P18Text.charter_goal(view))
	var guide := controller.get_charter_guide()
	var line := P18Text.guide_line(guide)
	_set_text(_p18_charter_guide, line)
	_p18_charter_guide.visible = not line.is_empty()
	_set_variation(_p18_charter_guide, "ValueLabel" if bool(guide.get("on_route", false)) else "WarnLabel")
	_p18_guild_suggest.disabled = not controller.can_seal() or view["status"] != "active"
	_p18_guild_restart.disabled = not controller.can_restart_challenge()
	var end := P18Text.charter_end(str(view["status"]))
	_set_text(_p18_charter_end, end)
	_p18_charter_end.visible = not end.is_empty()
	_set_variation(_p18_charter_end, "GainLabel" if view["status"] == "complete" else "WarnLabel")


func _offer_key(view: Dictionary) -> String:
	return JSON.stringify(view.get("token", {}), "", true)


func _render_card_modal(controller: P18Controller) -> void:
	var view := controller.get_offer_view() if _settlement.visible else {}
	_p18_offer = view
	var show_modal := not view.is_empty() and not controller.is_region_reveal_pending() and _p18_inspect_key != _offer_key(view) \
			and controller.get_phase() == ControllerScript.Phase.READY
	_p18_overlay.visible = show_modal
	if not show_modal:
		return
	var tight := get_viewport_rect().size.x / _ui_scale < 800.0
	var title := P18Text.offer_title(view)
	if tight:
		title = title.replace(" residents", "")
	_set_text(_p18_title, title)
	_set_text(_p18_kicker, "Hand %d of %d" % [int(view["hand"]) + 1, P18CardsScript.HANDS_MAX])
	var intro := P18Text.offer_intro(view)
	if tight:
		intro = intro.replace("Claim one card. It is free and takes effect at once; the other two are forfeited.", "Choose one free, immediate card; forfeit the other two.")
	_set_text(_p18_intro, intro)
	var blocker: String = view.get("blocker", "")
	var guide := controller.get_charter_guide()
	var guide_text := P18Text.guide_card_line(guide, view)
	_set_text(_p18_card_guide, guide_text)
	_p18_card_guide.visible = not guide_text.is_empty()
	_set_variation(_p18_card_guide, "GainLabel" if bool(guide.get("in_hand", false)) else "WarnLabel")
	_p18_card_restart.visible = controller.is_charter()
	_p18_card_restart.disabled = not controller.can_restart_challenge()
	var route_card := str((guide.get("next", {}) as Dictionary).get("card", "")) if bool(guide.get("in_hand", false)) else ""
	var faces: Array = view["cards"]
	for i in _p18_faces.size():
		var ui: Dictionary = _p18_faces[i]
		var panel: Control = ui["panel"]
		panel.visible = i < faces.size()
		if not panel.visible:
			continue
		var face: Dictionary = faces[i]
		var color := P18Text.tier_color(str(face["tier"]))
		(ui["style"] as StyleBoxFlat).border_color = color
		var tier: Label = ui["tier"]
		_set_text(tier, str(face["tier_label"]) + (" · basic" if face["basic"] else ""))
		tier.add_theme_color_override("font_color", color)
		ui["icon"].set_icon(P18Text.TYPE_ICONS.get(face["type"], "build"), color)
		_set_text(ui["title"], str(face["label"]))
		var identity_note := P18Text.card_identity_note(face)
		if not route_card.is_empty() and str(face["id"]) == route_card:
			identity_note = (identity_note + " · " if not identity_note.is_empty() else "") + P18Text.guide_face_note()
		_set_text(ui["kind"], P18Text.type_line(face) + ("\n" + identity_note if not identity_note.is_empty() else ""))
		var aff_icon: String = P18Text.AFFINITY_ICONS.get(face["affinity"], "scales")
		_set_chip(ui["affinity"], aff_icon, _color_of(aff_icon), str(face["affinity_label"]))
		_set_chip(ui["region"], REGION, ThemeScript.GAIN, "Region favoured" if face["region_favoured"] else "", "ChipGainLabel")
		_set_chip(ui["basic"], "check", ThemeScript.MUTED, "", "ChipMutedLabel")
		_set_text(ui["text"], str(face["text"]))
		_set_button_text(ui["choose"], "Choose " + str(face["label"]))
		ui["choose"].disabled = not blocker.is_empty()
	var odds_text := P18Text.odds_line(view["odds"], int(view["threshold"]))
	var reroll_text := P18Text.reroll_line(view)
	if tight:
		odds_text = odds_text.replace("Odds per card: ", "").replace(" from ", " at ").replace(" residents", "")
		if bool(view.get("can_reroll", false)):
			reroll_text = "%s: replaces all three (saved)." % P18Text.rerolls(int(view["rerolls"]))
	_set_text(_p18_odds_line, odds_text)
	_set_text(_p18_reroll_note, reroll_text)
	_p18_reroll.disabled = not blocker.is_empty() or not bool(view["can_reroll"])
	_p18_report.disabled = controller.get_last_outcome().is_empty()
	_set_text(_p18_blocker, blocker)
	_p18_blocker.visible = not blocker.is_empty()


func _card_modal_open() -> bool:
	return _p18_overlay != null and _p18_overlay.visible


func _on_card_choose(i: int) -> void:
	if _scenario == null or not _card_modal_open() or _overlay.visible or _report_open():
		return
	var faces: Array = _p18_offer.get("cards", [])
	if i >= faces.size() or not str(_p18_offer.get("blocker", "")).is_empty():
		return
	var face: Dictionary = faces[i]
	var token: Dictionary = _p18_offer["token"]
	_ask(P18Text.choose_question(face), "Claim " + str(face["label"]), _confirm_card.bind(_p18c(), token, str(face["id"]), str(face["label"]),
		str(face["text"])))


func _confirm_card(selected: P18Controller, token: Dictionary, card_id: String, label: String, text: String) -> void:
	if selected != _scenario:
		return
	if selected.choose_card(token, card_id):
		_p18_notice = "Claimed %s: %s" % [label, text]
		var carry := _carry_line(selected.get_plan_carry())
		if not carry.is_empty():
			_p18_notice += " " + carry
	else:
		_p18_notice = ""
		_notice = "The card was not claimed: " + "; ".join(PackedStringArray(selected.get_card_errors()))
	_refresh()


func _on_card_reroll() -> void:
	if _scenario == null or not _card_modal_open() or _overlay.visible or _report_open() or _p18_offer.is_empty():
		return
	if not str(_p18_offer.get("blocker", "")).is_empty() or not bool(_p18_offer.get("can_reroll", false)):
		return
	var token: Dictionary = _p18_offer["token"]
	_ask(P18Text.reroll_question(_p18_offer), "Reroll", _confirm_reroll.bind(_p18c(), token))


func _confirm_reroll(selected: P18Controller, token: Dictionary) -> void:
	if selected != _scenario:
		return
	if not selected.reroll_offer(token):
		_notice = "The hand was not rerolled: " + "; ".join(PackedStringArray(selected.get_card_errors()))
	elif not selected.get_plan_carry().is_empty():
		_p18_notice = _carry_line(selected.get_plan_carry())
	_refresh()


## Your unsealed plan changes across a card commit: kept, or which ones the
## new town refused (back at its defaults). "" when the plan had no changes.
func _carry_line(carry: Dictionary) -> String:
	if carry.is_empty():
		return ""
	var kept: Array = carry.get("kept", [])
	var dropped: Array = carry.get("dropped", [])
	if dropped.is_empty():
		return "Your %d plan change%s for this month %s kept." % [kept.size(), "" if kept.size() == 1 else "s", "is" if kept.size() == 1 else "are"]
	return "Kept %d plan change%s; %d could not apply to the changed town and %s back at the default: %s. Check the plan before the Seal." % [
		kept.size(), "" if kept.size() == 1 else "s", dropped.size(), "is" if dropped.size() == 1 else "are", ", ".join(PackedStringArray(dropped))]


func _on_card_inspect() -> void:
	if not _card_modal_open() or _overlay.visible or _report_open():
		return
	_p18_inspect_key = _offer_key(_p18_offer)
	_refresh()


func _on_card_open() -> void:
	if _scenario == null or _overlay.visible or _report_open():
		return
	_p18_inspect_key = ""
	_refresh()


## Guild Charter only: Restart challenge from the card choice (the same
## confirmation as everywhere else; Normal has no such button).
func _on_card_restart() -> void:
	if _scenario == null or not _card_modal_open() or not _p18c().is_charter():
		return
	_ask_restart()


func _on_card_report() -> void:
	if not _card_modal_open() or _overlay.visible or _scenario.get_last_outcome().is_empty():
		return
	_open_report()


## Back hides the card choice (Inspect town) before anything else.
func go_back() -> void:
	if _card_modal_open() and not _overlay.visible and not _report_open():
		_on_card_inspect()
		return
	super.go_back()


## P16's Seal; a waiting card or an ended Charter Year keeps it off.
func _render_seal(planning: bool, busy: bool, baseline: StateScript, ov: Dictionary, pending: Dictionary) -> void:
	super._render_seal(planning, busy, baseline, ov, pending)
	if _scenario == null or _p18c().is_region_reveal_pending():
		return
	var controller := _p18c()
	if controller.has_pending_offer():
		_seal_button.disabled = true
		_set_text(_seal_hint, P18Text.seal_hint_waiting())
		return
	var charter := controller.get_charter_view()
	if not charter.is_empty() and charter["status"] != "active":
		_seal_button.disabled = true
		_set_text(_seal_hint, P18Text.charter_end(str(charter["status"])))


func _render_run_end() -> void:
	super._render_run_end()
	var controller := _p18c()
	if controller.is_terminal() and controller.is_practice():
		_set_text(_end_reason, P18Text.charter_end("overthrown"))


func _ask_new_run() -> void:
	if _scenario != null and _p18c().is_practice() and _scenario.is_terminal() and _scenario.get_phase() == ControllerScript.Phase.READY \
			and not _overlay.visible and not _report_open():
		var controller := _p18c()
		_ask(P18Text.charter_again_question(), "Try again", _new_run.bind(controller, controller.get_seal_token(), false))
		return
	super._ask_new_run()


func _ask_restart() -> void:
	if _scenario == null or _scenario.get_phase() != ControllerScript.Phase.READY or _overlay.visible or _report_open():
		return
	var controller := _p18c()
	if controller.is_practice():
		if not controller.can_restart_challenge():
			return
		_ask(P18Text.charter_restart_question(), "Restart challenge", _restart_challenge.bind(controller, controller.get_seal_token()))
		return
	super._ask_restart()


func _render_chronicle_objective(baseline: StateScript) -> void:
	var controller := _p18c()
	if not controller.is_practice():
		super._render_chronicle_objective(baseline)
		var run := controller.get_run()
		if baseline != null and not run.is_empty() and run.status == "active":
			var view := controller.get_region_view()
			_objective.text = "Endless P18 run in %s: the P16 economy, region and crises, with no construction projects, research or action points. Every building, upgrade and technology comes from milestone cards: at each population milestone you claim one of three free cards, at once. Milestones and survived years score; an overthrow ends the run, is recorded and earns floor(score / 100) Legacy Points once in your P18 profile. At Unrest %d or more every Seal carries a chance of overthrow." % [
				view.get("label", "your region"), Politics.SAFE_BELOW]
			_set_text(_objective_short, "Grow to each milestone, claim its card, survive. Overthrow awards Legacy Points.")
		return
	var run := controller.get_run()
	_set_text(_objective_short, "")
	if baseline == null or run.is_empty():
		return
	_title.text = "%s · run %d  ·  PRACTICE" % [_name_of_slot(), run.serial]
	var charter := controller.get_charter_view()
	if charter.is_empty():
		return
	var status: String = charter["status"]
	if status != "active":
		_title.text += "  ·  " + status.capitalize()
		_objective.text = P18Text.charter_end(status)
		_set_text(_objective_short, P18Text.charter_end(status))
		return
	_objective.text = P18Text.charter_goal(charter)
	_set_text(_objective_short, P18Text.charter_short(charter))


## P16's report plus the sealed month's milestones.
func _fill_report(model: Dictionary) -> void:
	super._fill_report(model)
	var outcome := _scenario.get_last_outcome()
	if not outcome.has("cards"):
		return
	var turn: Dictionary = outcome["cards"]
	var offered: Array = turn["offered"]
	var text := "Peak %d → %d." % [int(turn["peak_before"]), int(turn["peak_after"])]
	if not bool(turn["survived"]):
		text += " An overthrown month reaches no milestone."
	elif offered.is_empty():
		text += " No new milestone this month."
	else:
		var names := PackedStringArray()
		for t in offered:
			names.append(str(t))
		text += " Milestone%s reached: %s residents; claim the card%s before the next Seal." % ["s" if offered.size() > 1 else "", ", ".join(names),
			"s" if offered.size() > 1 else ""]
	var card := _report_card("Milestones", "ReportCards", "crown")
	_report_row(_body(card), "ReportMilestones", "crown", ThemeScript.ACCENT, text)


func _render_debug(baseline: StateScript) -> void:
	super._render_debug(baseline)
	_set_text(_p18_replay_label, _p18_replay_text)
	var lines := PackedStringArray([_save_label.text])
	lines.append("p18 offer: " + JSON.stringify(_p18c().get_offer_view(), "", true))
	lines.append("p18 cards: " + JSON.stringify(_p18c().get_cards_view(), "", true))
	_set_text(_save_label, "\n".join(lines))


func get_p18_replay_result() -> Dictionary:
	return _p18_replay_result


func _on_p18_replay_pressed() -> void:
	_p18_replay_text = "P18 cards replay: running"
	_refresh()
	await get_tree().process_frame
	_p18_replay_result = P18Replay.run()
	_p18_replay_text = P18Replay.format_status(_p18_replay_result)
	_refresh()


func _on_guild_suggest() -> void:
	var controller := _p18c()
	if controller != null and controller.apply_guild_suggestion():
		_notice = "Suggested practice plan ready. Review it and Seal when ready."
	else:
		_notice = "Suggested practice plan could not be applied. Review your plan manually."
	_refresh()
