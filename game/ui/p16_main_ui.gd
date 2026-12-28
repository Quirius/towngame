extends "res://ui/p15_main_ui.gd"
## P16 Starting Geography on the accepted P15 ledger pages
## (docs/P16_STARTING_GEOGRAPHY.md). The look, layout, tabs, Seal, research,
## treasury, Market, production and every earlier route are P15's; the
## settlements are the P16 slots (P16MonthController) and the pages gain only
## compact parts (no new top-level tab, the five-counter top bar unchanged):
##   Overview  a Region card at the top. Before the first month it is the
##             reveal: archetype and trait, their short blurbs, the advantage
##             and drawback chips with exact signed percentages, "fixed for
##             this run" and Begin (no reroll; Seal stays off until Begin).
##             After Begin it shrinks to the title and the chips, with the
##             month's regional line and the blurbs under Details.
##   Economy   the Regional Market card names the regional capacity and every
##             changed supply or demand.
##   Report    one Region row: the regional output, trade limit and crisis
##             severity of the sealed month.
## Menus: Home has Normal (P16), Legacy (the P16 profile), Challenges and
## Archive. Challenges lists Timber Road first, then the P15 Research
## challenge (in the P15 scene) and every earlier challenge. Archive opens
## P15 Normal first (its own scene, saves and profile), then P14 Normal and
## the earlier settlements. Back returns here.
const P16Controller := preload("res://app/p16_month_controller.gd")
const P16Slot := preload("res://domain/p16_state.gd")
const P16R := preload("res://domain/p16_rules.gd")
const P16Text := preload("res://ui/p16_feedback.gd")
const P16Replay := preload("res://app/p16_replay_diagnostic.gd")
const P16Geo := preload("res://domain/p16_geography.gd")
const P16_SELF_SCENE := "res://ui/p16_main.tscn"
const P15_SCENE := "res://ui/p15_main.tscn"
const REGION := "region"
const REGION_CHIPS := 10
## [id, title, badge, scene ("" = this scene), slot key, icon, description, one-line summary].
const P16_GEOGRAPHY_CHALLENGE := ["geography", "Timber Road", "P16 · REGION", "", "geography", "region",
	"June 1256 in the Wooded uplands (Dense forest): fields yield 15% less, timber 25% more, buyers want Wood and Stone, but the Market moves only 16 goods a month. Feed 40 people from 2 Food, export 40 Wood and Stone and close August with 30 Coin. Practice only: no Legacy Points.",
	"June 1256: feed 40 in the uplands, export 40 timber, close at 30 Coin."]
const P16_ARCHIVE_P15 := ["p15", "Research Normal", "P15 · NO REGION", P15_SCENE, "normal",
	"Your P15 settlement under the P15 rules with research and the signed treasury, without a starting region, with its own saves, records and Legacy profile, kept exactly as saved. It never adds to the P16 profile.",
	"P15 rules and profile, kept exactly as saved."]

var _region_card: PanelContainer
var _region_kicker: Label
var _region_title: Label
var _region_blurb: Label
var _region_chips: Array = []
var _region_pros: Label
var _region_cons: Label
var _region_note: Label
var _region_month: Label
var _region_begin
var _region_detail_text: Label
var _market_region: Label
var _p16_replay_label: Label
var _p16_replay_text := "P16 geography replay: not run"
var _p16_replay_result: Dictionary = {}


func _init() -> void:
	super()
	save_root = P16Controller.P16_ROOT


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
		# Every earlier pin must MATCH; P16 must self-match (the orchestrator pins it later).
		get_tree().quit(0 if result.ok and seasonal.ok and political.ok and crises.ok and policies.ok and chronicle.ok and legacy.ok and balance.ok
			and market.ok and production.ok and research.ok and research.pinned and geography.ok else 1)
		return
	super._ready()


func _self_scene() -> String:
	return P16_SELF_SCENE


func _is_slot_key(key: String) -> bool:
	return P16Slot.P16_SLOTS.has(key)


func _new_legacy_desk(key: String) -> LegacyController:
	return P16Controller.new(key, save_root, storage_io)


func _p16c() -> P16Controller:
	return _scenario as P16Controller


func _name_of_slot() -> String:
	return P16Slot.P16_SLOTS[_p16c().get_p16_key()]


## Timber Road first, then the P15 Research challenge in its own scene, then
## every earlier challenge.
static func p16_challenges() -> Array:
	var out := [P16_GEOGRAPHY_CHALLENGE.duplicate()]
	for entry in p15_challenges():
		var copy: Array = (entry as Array).duplicate()
		if (copy[3] as String).is_empty():
			copy[3] = P15_SCENE
		if copy[0] == "research":
			copy[2] = "P15 · SCHOLARS"
		out.append(copy)
	return out


static func p16_archive() -> Array:
	var out := [P16_ARCHIVE_P15.duplicate()]
	for entry in p15_archive():
		out.append((entry as Array).duplicate())
	return out


# --- Menus ------------------------------------------------------------------------

func _build_home() -> Control:
	var view := _vbox(10, "HomeView")
	var grid := _grid("HomeGrid", NARROW_WIDTH)
	grid.add_child(_menu_card("Home_normal", "Normal", "YOUR SETTLEMENT", "Endless, in a region drawn for the run; an overthrow earns Legacy Points.",
		"Endless from March 1250 under the P15 rules (the Market, the Sawmill, scholars and a treasury that may run into debt) in a starting region drawn once for the run and shown before the first month: Fertile plains, Wooded uplands or a River crossroads, each with a trait. The region shifts yields, trade and crisis harm; it never adds score. When you are overthrown, floor(score / 100) Legacy Points are earned once in your P16 profile.",
		_choose.bind("normal"), "primary", "home"))
	var legacy := _menu_card("Home_legacy", "Legacy", "TALENTS", "Four permanent talents, bought between settlements.",
		"Spend P16 Legacy Points between settlements on four permanent talents. The P15, P14, P13, P12 and P11 profiles stay with their settlements in the Archive.",
		_show_legacy.bind("normal"), "normal", "crown")
	grid.add_child(legacy)
	grid.add_child(_menu_card("Home_challenges", "Challenges", "%d CHALLENGES" % p16_challenges().size(), "Every challenge in one list.",
		"Every challenge in one list, from the P16 Timber Road to Construction.", _show_view.bind(CHALLENGES), "normal", "warn"))
	grid.add_child(_menu_card("Home_archive", "Archive", "EARLIER SETTLEMENTS", "Earlier Normal settlements, kept as saved.",
		"Earlier Normal settlements under their own rules, each kept exactly as saved, from P15 Normal back to the first sandbox.",
		_show_view.bind(ARCHIVE), "normal", "book"))
	view.add_child(grid)
	_home_legacy = _label("", "ChipLabel", "HomeLegacy", true)
	legacy.find_child("Home_legacy_summary", true, false).get_parent().add_child(_home_legacy)
	return view


func _build_challenges() -> Control:
	var view := _vbox(10, "ChallengesView")
	var grid := _grid("ChallengeGrid", NARROW_WIDTH)
	for entry in p16_challenges():
		var handler: Callable = _open_elsewhere.bind(entry[3], entry[4], CHALLENGES)
		if (entry[3] as String).is_empty():
			handler = _choose.bind(entry[4])
		grid.add_child(_menu_card("Challenge_" + entry[0], entry[1], entry[2], entry[7], entry[6], handler, "normal", entry[5]))
	view.add_child(grid)
	return view


func _build_archive() -> Control:
	var view := _vbox(10, "ArchiveView")
	var grid := _grid("ArchiveGrid", NARROW_WIDTH)
	for entry in p16_archive():
		grid.add_child(_menu_card("Archive_" + entry[0], entry[1], entry[2], entry[6], entry[5], _open_elsewhere.bind(entry[3], entry[4], ARCHIVE),
			"normal", "home"))
	view.add_child(grid)
	return view


# --- Building -----------------------------------------------------------------------

func _build() -> void:
	super._build()
	var rule := _chronicle_page.find_child("ChronicleRule", true, false) as Label
	if rule != null:
		rule.text = rule.text + " " + P16Text.rule_line()


func _build_overview() -> Control:
	var page := super._build_overview()
	_region_card = _card("", "RegionCard")
	var body := _body(_region_card)
	var head := _hbox(10, "RegionHead")
	head.add_child(_icon(REGION, ThemeScript.ACCENT, 30, "RegionIcon"))
	var names := _vbox(2, "RegionNames")
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_region_kicker = _kicker("Your region", "RegionKicker")
	names.add_child(_region_kicker)
	_region_title = _label("", "SectionLabel", "RegionTitle", true)
	names.add_child(_region_title)
	head.add_child(names)
	head.add_child(_details_button(REGION))
	body.add_child(head)
	_region_blurb = _label("", "MutedLabel", "RegionBlurb", true)
	body.add_child(_region_blurb)
	var chips := _flow("RegionChips")
	for i in REGION_CHIPS:
		var chip := _chip("RegionChip_%d" % i, REGION, ThemeScript.ACCENT)
		chips.add_child(chip)
		_region_chips.append(chip)
	body.add_child(chips)
	_region_pros = _label("", "GainLabel", "RegionPros", true)
	body.add_child(_region_pros)
	_region_cons = _label("", "WarnLabel", "RegionCons", true)
	body.add_child(_region_cons)
	var row := _hbox(10, "RegionBeginRow")
	_region_note = _label("", "MutedLabel", "RegionNote", true)
	_region_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_region_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_region_note)
	_region_begin = _button("Begin", "RegionBegin", _on_region_begin, "primary", "next")
	row.add_child(_region_begin)
	body.add_child(row)
	_region_month = _label("", "MutedLabel", "RegionMonth", true)
	body.add_child(_region_month)
	var more := _details_box(REGION, body)
	_region_detail_text = _label("", "MutedLabel", "RegionDetail", true)
	more.add_child(_region_detail_text)
	more.add_child(_label(P16Text.rule_line(), "MutedLabel", "RegionRule", true))
	page.add_child(_region_card)
	var strip := _title.get_parent().get_parent() as Control
	var at := 0
	if strip != null and strip.get_parent() == page:
		at = strip.get_index() + 1
	page.move_child(_region_card, mini(at, page.get_child_count() - 1))
	_region_card.visible = false
	return page


func _build_economy() -> Control:
	var page := super._build_economy()
	if _market_card != null:
		_market_region = _label("", "MutedLabel", "MarketRegion", true)
		_body(_market_card).add_child(_market_region)
	return page


func _build_debug() -> Control:
	var page := super._build_debug()
	var card := _card("P16 geography replay", "P16ReplayCard")
	var body := _body(card)
	var row := _hbox(10)
	row.add_child(_button("Run P16 replay", "P16ReplayRun", _on_p16_replay_pressed, "normal"))
	_p16_replay_label = _label(_p16_replay_text, "DebugLabel", "P16ReplayStatus", true)
	_p16_replay_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_p16_replay_label)
	body.add_child(row)
	body.add_child(_label("In-memory P16 replay: %d months of P16 Normal by the region-aware strategy, %d months in each of the six regions, the Timber Road route and its unchanged plan, and a %d-month neutral-region identity check against P15, run twice; it never opens a save." % [
		P16Replay.REGIONAL_MONTHS, P16Replay.REGION_MONTHS, P16Replay.IDENTITY_MONTHS], "DebugLabel", "P16ReplayNote", true))
	page.add_child(card)
	page.move_child(card, mini(10, page.get_child_count() - 1))
	return page


# --- Rendering --------------------------------------------------------------------

func _render_overview(ov: Dictionary, baseline: StateScript, planning: bool, projects: Array[Dictionary], ap: Dictionary, pending: Dictionary) -> void:
	super._render_overview(ov, baseline, planning, projects, ap, pending)
	_render_region()


func _render_region() -> void:
	if _region_card == null or _scenario == null:
		return
	var view := _p16c().get_region_view()
	_region_card.visible = not view.is_empty() and not bool(view.get("neutral", false))
	if not _region_card.visible:
		return
	var pending: bool = view["pending"]
	_set_text(_region_kicker, "Your region · revealed" if pending else "Region")
	_set_text(_region_title, P16Text.title(view))
	_set_text(_region_blurb, "%s %s" % [view["blurb"], view["trait_blurb"]])
	(_region_blurb as Label).visible = pending
	var rows: Array = []
	rows.append_array(view["pros"])
	rows.append_array(view["cons"])
	for i in _region_chips.size():
		var chip: PanelContainer = _region_chips[i]
		if i < rows.size():
			var row: Dictionary = rows[i]
			var icon := P16Text.icon_of(row)
			_set_chip(chip, icon, _color_of(icon) if row["kind"] != "crisis" else ThemeScript.WARN, P16Text.chip_text(row),
				"ChipGainLabel" if row["good"] else "ChipLossLabel")
		else:
			_set_chip(chip, REGION, ThemeScript.ACCENT, "")
	_set_text(_region_pros, P16Text.pros_line(view))
	_set_text(_region_cons, P16Text.cons_line(view))
	(_region_pros as Label).visible = pending
	(_region_cons as Label).visible = pending
	_set_text(_region_note, P16Text.reveal_note(view))
	(_region_note as Label).visible = pending
	_region_begin.visible = pending
	_region_begin.disabled = not pending or _scenario.get_phase() != ControllerScript.Phase.READY
	var month := P16Text.month_line(_p16c().get_geography_forecast())
	_set_text(_region_month, month)
	(_region_month as Label).visible = not pending and not month.is_empty()
	_set_text(_region_detail_text, "%s %s\n%s\n%s" % [view["blurb"], view["trait_blurb"], P16Text.pros_line(view), P16Text.cons_line(view)])


func _on_region_begin() -> void:
	if _scenario == null or not _p16c().is_region_reveal_pending():
		return
	_p16c().acknowledge_region()
	_refresh()


## P15's Seal; while the region is still being revealed the hint says so.
func _render_seal(planning: bool, busy: bool, baseline: StateScript, ov: Dictionary, pending: Dictionary) -> void:
	super._render_seal(planning, busy, baseline, ov, pending)
	if _scenario != null and _restart != null:
		var blocked := _p16c().region_restart_blocked()
		if blocked:
			_restart.disabled = true
		_restart.tooltip_text = "Seal the first month before abandoning this region." if blocked else ""
	if _scenario != null and _p16c().is_region_reveal_pending():
		_seal_button.disabled = true
		_set_text(_seal_hint, "Read your region, then press Begin to plan the first month.")


func _render_economy(ov: Dictionary, baseline: StateScript) -> void:
	super._render_economy(ov, baseline)
	if _market_region == null or _scenario == null:
		return
	var g := _p16c().get_geography_forecast()
	var text := P16Text.market_line(g) if not g.is_empty() and not P16Geo.is_neutral(P16Geo.region(str(g["archetype"]), str(g["trait"]))) else ""
	_set_text(_market_region, text)
	(_market_region as Label).visible = not text.is_empty()


# --- Runs, Chronicle and report --------------------------------------------------

func _render_run_end() -> void:
	super._render_run_end()
	var controller := _p16c()
	if not controller.is_terminal() or not controller.is_practice():
		return
	_set_text(_end_reason, P16Text.challenge_end(controller.get_run().status))


func _ask_new_run() -> void:
	if _scenario != null and _p16c().is_practice() and _scenario.is_terminal() and _scenario.get_phase() == ControllerScript.Phase.READY \
			and not _overlay.visible and not _report_open():
		var controller := _p16c()
		_ask("Start Timber Road again from June 1256? Practice only: nothing is recorded.", "Try again",
			_new_run.bind(controller, controller.get_seal_token(), false))
		return
	super._ask_new_run()


func _ask_restart() -> void:
	if _scenario == null or _scenario.get_phase() != ControllerScript.Phase.READY or _overlay.visible or _report_open():
		return
	var controller := _p16c()
	if controller.region_restart_blocked():
		return
	if controller.is_practice():
		_ask("Restart Timber Road from June 1256? This attempt is discarded. Practice only: your Normal settlement and Legacy are not touched.",
			"Restart challenge", _restart_challenge.bind(controller, controller.get_seal_token()))
		return
	super._ask_restart()


func _render_chronicle_objective(baseline: StateScript) -> void:
	var controller := _p16c()
	if not controller.is_practice():
		super._render_chronicle_objective(baseline)
		var run := controller.get_run()
		if baseline != null and not run.is_empty() and run.status == "active":
			var view := controller.get_region_view()
			_objective.text = "Endless P16 run in %s: the P15 rules (finite stores, rising building costs, taxes earned by work, harder crises, the Regional Market, the Sawmill, research and a treasury that may run into debt) with a starting region fixed for the run. The region shifts job yields, trade capacity and market supply and demand, and how hard droughts, storms and epidemics hit; it never changes when crises come and never adds score. Milestones and survived years score; an overthrow ends the run, is recorded and earns floor(score / 100) Legacy Points once. At Unrest %d or more every Seal carries a chance of overthrow." % [
				view.get("label", "your region"), Politics.SAFE_BELOW]
			_set_text(_objective_short, "Read your land, grow, trade and survive. Overthrow awards Legacy Points.")
		return
	var run := controller.get_run()
	_set_text(_objective_short, "")
	if baseline == null or run.is_empty():
		return
	_title.text = "%s · run %d  ·  PRACTICE" % [_name_of_slot(), run.serial]
	if run.status != "active":
		_title.text += "  ·  " + str(ChronicleFeedback.STATUS_LABELS.get(run.status, run.status))
		_objective.text = P16Text.challenge_end(run.status)
		_set_text(_objective_short, P16Text.challenge_end(run.status))
		return
	_objective.text = P16Text.challenge_goal(controller.get_objective())
	_set_text(_objective_short, P16Text.challenge_short(controller.get_objective()))


## P15's report plus the sealed month's regional row.
func _fill_report(model: Dictionary) -> void:
	super._fill_report(model)
	var g := _p16c().get_last_geography()
	if g.is_empty() or P16Geo.is_neutral(P16Geo.region(str(g["archetype"]), str(g["trait"]))):
		return
	var card := _report_body.find_child("ReportP13", true, false) as Control
	if card == null:
		return
	_report_row(_body(card), "ReportRegion", REGION, ThemeScript.MUTED, P16Text.month_line(g))


func _render_debug(baseline: StateScript) -> void:
	super._render_debug(baseline)
	_set_text(_p16_replay_label, _p16_replay_text)
	var lines := PackedStringArray([_save_label.text])
	lines.append("p16 region: " + JSON.stringify(_p16c().get_region_view(), "", true))
	lines.append("p16 geography forecast: " + JSON.stringify(_p16c().get_geography_forecast(), "", true))
	_set_text(_save_label, "\n".join(lines))


func get_p16_replay_result() -> Dictionary:
	return _p16_replay_result


func _on_p16_replay_pressed() -> void:
	_p16_replay_text = "P16 geography replay: running"
	_refresh()
	await get_tree().process_frame
	_p16_replay_result = P16Replay.run()
	_p16_replay_text = P16Replay.format_status(_p16_replay_result)
	_refresh()
