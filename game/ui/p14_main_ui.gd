extends "res://ui/p13_main_ui.gd"
## P14 Production and Market upgrades on the accepted P13 ledger pages
## (docs/P14_PRODUCTION_MARKET_UPGRADES.md). The look, layout, tabs, Seal,
## scrolling, stores, cover, taxes, score, the Regional Market and every
## earlier route are P13's; the settlements are the P14 slots
## (P14MonthController) and the pages gain only compact production parts,
## chips first and the full sentence under Details (no new top-level tab):
##   Top bar   Planks as a fifth resource counter (captions drop first on
##             narrow screens, then the resource names; icons stay).
##   People    a Sawmill card: places, standing workers with -/+ steps and
##             the forecast Planks; the sick Sawmill workers are covered on
##             the Cover the sick card like every other role.
##   Economy   a Planks row in the Regional Market card (the same order
##             editor) and a Sawmill and Planks card: the Plank stock and
##             room, the exact milling forecast, the Wood reserve with -/+
##             steps and the full sentence under Details.
##   Projects  the Sawmill and the Market upgrade as kinds with their tier
##             costs (Planks included); the upgrade shows the finished,
##             queued and eligible Markets and the trade capacity.
##   Report and Chronicle  the month's Planks and milling in one line.
## Menus: Home has Normal (P14), Legacy (the P14 profile), Challenges and
## Archive. Challenges lists the P14 Production challenge first, then the
## P13 Trade challenge (in the P13 scene) and every earlier challenge.
## Archive opens P13 Normal first (its own scene, saves and profile), then
## P12 Normal and the earlier settlements. Back returns here.
const P14Controller := preload("res://app/p14_month_controller.gd")
const P14Slot := preload("res://domain/p14_state.gd")
const P14R := preload("res://domain/p14_rules.gd")
const P14Text := preload("res://ui/p14_feedback.gd")
const P14Replay := preload("res://app/p14_replay_diagnostic.gd")
const P14_SELF_SCENE := "res://ui/p14_main.tscn"
const P13_SCENE := "res://ui/p13_main.tscn"
const PLANKS := "planks"
## [id, title, badge, scene ("" = this scene), slot key, icon, description, one-line summary].
const P14_CHALLENGES := [
	["production", "Production", "P14 · SAWMILL", "", "production", "planks",
		"June 1254. A Sawmill with four workers already turns surplus Wood into Planks and keeps 20 Wood for the town. Upgrade the Market with Planks and sell at least 8 Planks by the end of August, with food and heating met every month. Practice only: no Legacy Points.",
		"June 1254: mill surplus Wood, upgrade the Market, sell 8 Planks."],
	["trade", "Trade", "P13 · MARKET", P13_SCENE, "trade", "coin",
		"The P13 Trade challenge under its own rules: July 1253, a severe drought and full Wood stores. Import Food so nobody goes hungry and sell at least 16 surplus Wood. Practice only.",
		"P13 rules: import Food, sell 16 surplus Wood."],
	["harvest", "Sick harvest", "P12 · ECONOMY", P12_SCENE, "harvest", "epidemic",
		"The P12 Sick harvest under its own rules: October 1253, an extreme epidemic keeps 3 in 10 adults sick until December. Keep food and heating fully met and close December with at least 55 Food. Practice only.",
		"P12 rules: cover the sick, feed the town through December."],
	["legacy", "Legacy challenge", "P11 · PRACTICE", P11_SCENE, "challenge", "crown",
		"The P11 Legacy challenge under its old rules: be overthrown, earn practice Legacy Points once, buy Preparedness and start the next settlement. Its own practice profile.",
		"P11 rules: practise an overthrow and a purchase."],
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
## [id, title, badge, scene, slot key, description, one-line summary].
const P14_ARCHIVE := [
	["p13", "Market Normal", "P13 · NO SAWMILL", P13_SCENE, "normal",
		"Your P13 settlement under the P13 rules with the Regional Market, without the Sawmill and Planks, with its own saves, records and Legacy profile, kept exactly as saved. It never adds to the P14 profile.",
		"P13 rules and profile, kept exactly as saved."],
	["p12", "Balanced Normal", "P12 · NO MARKET", P12_SCENE, "normal",
		"Your P12 settlement under the P12 balance rules, without the Regional Market, with its own saves, records and Legacy profile, kept exactly as saved.",
		"P12 rules and profile, kept exactly as saved."],
	["p11", "Legacy Normal", "P11 · OLD RULES", P11_SCENE, "normal",
		"Your P11 Legacy settlement under its old rules, with its own saves, records and Legacy profile, kept exactly as saved.",
		"P11 rules and profile, kept exactly as saved."],
	["p10", "Scored Normal", "CHRONICLE", "res://ui/p10_main.tscn", "normal",
		"The scored, endless run with its Chronicle and run records, from before Legacy. It earns no Legacy Points.",
		"Scored run with its Chronicle; no Legacy Points."],
	["p9", "Governed Normal", "POLICIES", "res://ui/p9_main.tscn", "normal", "The endless settlement with taxes, rationing and immigration policies.",
		"Endless, with taxes, rationing and immigration."],
	["p8", "Crisis Normal", "CRISES", "res://ui/p8_main.tscn", "normal", "The endless settlement with droughts, storms and epidemics.",
		"Endless, with droughts, storms and epidemics."],
	["p7", "Political Normal", "POLITICS", "res://ui/p7_main.tscn", "normal", "The endless settlement with Unrest, Legitimacy and the monthly overthrow risk.",
		"Endless, with Unrest and the overthrow risk."],
	["p6", "Seasonal Normal", "SEASONS", "res://ui/p6_main.tscn", "normal", "The endless settlement with seasons and known monthly weather.",
		"Endless, with seasons and known weather."],
	["p5", "First sandbox", "SANDBOX", "res://ui/p5_main.tscn", "normal", "The first endless sandbox with jobs, homes and projects.",
		"The first sandbox: jobs, homes and projects."],
]
const MILL_RESERVE_STEP := 5

var _header_planks: Label
var _header_planks_delta: Dictionary = {}
var _header_names: Array = []
var _store_plank_chip: PanelContainer
var _mill_card: PanelContainer
var _mill_label: Label
var _mill_note: Label
var _mill_less
var _mill_more
var _works_card: PanelContainer
var _works_plank_chip: PanelContainer
var _works_mill_chip: PanelContainer
var _works_reserve_label: Label
var _works_reserve_less
var _works_reserve_more
var _works_short: Label
var _works_line: Label
var _upgrade_line: Label
var _p14_replay_label: Label
var _p14_replay_text := "P14 production replay: not run"
var _p14_replay_result: Dictionary = {}


func _init() -> void:
	super()
	save_root = P14Controller.P14_ROOT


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
		# The P14 replay is not pinned yet, so only a failure fails the entry.
		get_tree().quit(0 if result.ok and seasonal.ok and political.ok and crises.ok and policies.ok and chronicle.ok and legacy.ok and balance.ok
			and market.ok and production.complete and production.agree else 1)
		return
	super._ready()


func _self_scene() -> String:
	return P14_SELF_SCENE


func _is_slot_key(key: String) -> bool:
	return P14Slot.P14_SLOTS.has(key)


func _new_legacy_desk(key: String) -> LegacyController:
	return P14Controller.new(key, save_root, storage_io)


func _p14c() -> P14Controller:
	return _scenario as P14Controller


func _name_of_slot() -> String:
	return P14Slot.P14_SLOTS[_p14c().get_p14_key()]


# --- Menus ------------------------------------------------------------------------

func _build_home() -> Control:
	var view := _vbox(10, "HomeView")
	var grid := _grid("HomeGrid", NARROW_WIDTH)
	grid.add_child(_menu_card("Home_normal", "Normal", "YOUR SETTLEMENT", "Endless, with the Market and the Sawmill; an overthrow earns Legacy Points.",
		"Endless from March 1250 under the P13 rules plus production: a Sawmill turns surplus Wood into Planks, Planks trade at the Regional Market and pay for Market upgrades. Milestones and survived years score; when you are overthrown, floor(score / 100) Legacy Points are earned once in your P14 profile.",
		_choose.bind("normal"), "primary", "home"))
	var legacy := _menu_card("Home_legacy", "Legacy", "TALENTS", "Four permanent talents, bought between settlements.",
		"Spend P14 Legacy Points between settlements on four permanent talents. The P13, P12 and P11 profiles stay with their settlements in the Archive.",
		_show_legacy.bind("normal"), "normal", "crown")
	grid.add_child(legacy)
	grid.add_child(_menu_card("Home_challenges", "Challenges", "%d CHALLENGES" % P14_CHALLENGES.size(), "Every challenge in one list.",
		"Every challenge in one list, from the P14 Production challenge to Construction.", _show_view.bind(CHALLENGES), "normal", "warn"))
	grid.add_child(_menu_card("Home_archive", "Archive", "EARLIER SETTLEMENTS", "Earlier Normal settlements, kept as saved.",
		"Earlier Normal settlements under their own rules, each kept exactly as saved, from P13 Normal back to the first sandbox.",
		_show_view.bind(ARCHIVE), "normal", "book"))
	view.add_child(grid)
	_home_legacy = _label("", "ChipLabel", "HomeLegacy", true)
	legacy.find_child("Home_legacy_summary", true, false).get_parent().add_child(_home_legacy)
	return view


func _build_challenges() -> Control:
	var view := _vbox(10, "ChallengesView")
	var grid := _grid("ChallengeGrid", NARROW_WIDTH)
	for entry in P14_CHALLENGES:
		var handler: Callable = _open_elsewhere.bind(entry[3], entry[4], CHALLENGES)
		if (entry[3] as String).is_empty():
			handler = _choose.bind(entry[4])
		grid.add_child(_menu_card("Challenge_" + entry[0], entry[1], entry[2], entry[7], entry[6], handler, "normal", entry[5]))
	view.add_child(grid)
	return view


func _build_archive() -> Control:
	var view := _vbox(10, "ArchiveView")
	var grid := _grid("ArchiveGrid", NARROW_WIDTH)
	for entry in P14_ARCHIVE:
		grid.add_child(_menu_card("Archive_" + entry[0], entry[1], entry[2], entry[6], entry[5], _open_elsewhere.bind(entry[3], entry[4], ARCHIVE),
			"normal", "home"))
	view.add_child(grid)
	return view


# --- Building -----------------------------------------------------------------------

func _build() -> void:
	super._build()
	var rule := _chronicle_page.find_child("ChronicleRule", true, false) as Label
	if rule != null:
		rule.text = rule.text + " " + P14Text.rule_line()


## P13's top bar plus a fifth counter for the Planks.
func _build_top_bar() -> Control:
	var panel := super._build_top_bar()
	var counter := _hbox(6, "HeaderCounter_planks")
	counter.add_child(_icon(PLANKS, ThemeScript.RESOURCE_COLORS[PLANKS], 26))
	var text := _vbox(0)
	var top := _hbox(4)
	var caption := _label("Planks", "CaptionLabel", "HeaderName_planks")
	top.add_child(caption)
	_header_captions.append(caption)
	var delta_icon = _icon("flat", ThemeScript.MUTED, 14, "HeaderDeltaIcon_planks")
	top.add_child(delta_icon)
	var delta := _label("", "DeltaMutedLabel", "HeaderDelta_planks")
	top.add_child(delta)
	text.add_child(top)
	_header_planks = _label("0", "NumberLabel", "HeaderRes_planks")
	_header_planks.custom_minimum_size.x = _px(44)
	text.add_child(_header_planks)
	counter.add_child(text)
	_header_row.add_child(counter)
	_header_planks_delta = {"icon": delta_icon, "label": delta}
	_header_delta[PLANKS] = _header_planks_delta
	_header_names.clear()
	for r in ["food", "wood", "stone", "coin", PLANKS]:
		var name_label := _header_row.find_child("HeaderName_" + r, true, false)
		if name_label != null:
			_header_names.append(name_label)
	return panel


func _build_overview() -> Control:
	var page := super._build_overview()
	var chips := _store_card.find_child("StoreChips", true, false)
	_store_plank_chip = _chip("StorePlankChip", PLANKS, ThemeScript.RESOURCE_COLORS[PLANKS])
	if chips != null:
		chips.add_child(_store_plank_chip)
	return page


func _build_people() -> Control:
	var page := super._build_people()
	_mill_card = _card("Sawmill", "MillCard", PLANKS, ThemeScript.RESOURCE_COLORS[PLANKS])
	var body := _body(_mill_card)
	var row := _hbox(8, "MillRow")
	_mill_label = _label("", "ValueLabel", "MillWorkers", true)
	_mill_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mill_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_mill_label)
	_mill_less = _button("", "MillLess", _on_mill_step.bind(-1), "normal", "down")
	_mill_more = _button("", "MillMore", _on_mill_step.bind(1), "normal", "up")
	row.add_child(_mill_less)
	row.add_child(_mill_more)
	body.add_child(row)
	_mill_note = _label("", "MutedLabel", "MillNote", true)
	body.add_child(_mill_note)
	page.add_child(_mill_card)
	page.move_child(_mill_card, mini(1, page.get_child_count() - 1))
	_mill_card.visible = false
	return page


func _build_economy() -> Control:
	var page := super._build_economy()
	var body := _body(_market_card)
	body.add_child(_build_market_row(PLANKS))
	_works_card = _card("Sawmill and Planks", "EcoWorksCard", PLANKS, ThemeScript.RESOURCE_COLORS[PLANKS])
	var wb := _body(_works_card)
	var head := _flow("WorksChips")
	_works_plank_chip = _chip("WorksPlankChip", PLANKS, ThemeScript.RESOURCE_COLORS[PLANKS])
	head.add_child(_works_plank_chip)
	_works_mill_chip = _chip("WorksMillChip", "wood", ThemeScript.RESOURCE_COLORS["wood"])
	head.add_child(_works_mill_chip)
	head.add_child(_details_button("works"))
	wb.add_child(head)
	var row := _hbox(8, "WorksReserveRow")
	_works_reserve_label = _label("", "ValueLabel", "WorksReserve", true)
	_works_reserve_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_works_reserve_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_works_reserve_label)
	_works_reserve_less = _button("", "WorksReserveLess", _on_reserve_step.bind(-MILL_RESERVE_STEP), "normal", "down")
	_works_reserve_more = _button("", "WorksReserveMore", _on_reserve_step.bind(MILL_RESERVE_STEP), "normal", "up")
	row.add_child(_works_reserve_less)
	row.add_child(_works_reserve_more)
	wb.add_child(row)
	_works_short = _label("", "WarnLabel", "WorksShort", true)
	wb.add_child(_works_short)
	var more := _details_box("works", wb)
	_works_line = _label("", "MutedLabel", "WorksLine", true)
	more.add_child(_works_line)
	more.add_child(_label(P14Text.rule_line(), "MutedLabel", "WorksRule", true))
	page.add_child(_works_card)
	page.move_child(_works_card, mini(_market_card.get_index() + 1, page.get_child_count() - 1))
	return page


func _build_projects() -> Control:
	var page := super._build_projects()
	var catalogue := page.get_node("CatalogueCard") as Control
	var cb := _body(catalogue)
	var after := cb.get_node("Option_market").get_index()
	for kind in [P14R.SAWMILL_KIND, P14R.UPGRADE_KIND]:
		cb.add_child(_build_option(kind))
		after += 1
		cb.move_child(cb.get_node("Option_" + kind), after)
	_upgrade_line = _label("", "MutedLabel", "UpgradeLine", true)
	var upgrade_box := (_option_ui[P14R.UPGRADE_KIND]["reason"] as Control).get_parent()
	upgrade_box.add_child(_upgrade_line)
	upgrade_box.move_child(_upgrade_line, (_option_ui[P14R.UPGRADE_KIND]["reason"] as Control).get_index())
	var buildings := page.find_child("BuildingsCard", true, false) as Control
	var bb := _body(buildings)
	for kind in [P14R.SAWMILL_KIND, P14R.UPGRADE_KIND]:
		var row := _hbox(10, "BuildingRow_" + kind)
		var icon: String = P14R.KIND_ICONS[kind]
		row.add_child(_icon(icon, ThemeScript.RESOURCE_COLORS[icon], 24))
		var value := _label("", "ValueLabel", "Building_" + kind, true)
		row.add_child(value)
		bb.add_child(row)
		_building_labels[kind] = value
	bb.move_child(_capacity_note, bb.get_child_count() - 1)
	return page


## P13's catalogue entry with the P14 kinds and a Plank cost line.
func _build_option(kind: String) -> Control:
	var panel := PanelContainer.new()
	panel.name = "Option_" + kind
	panel.theme_type_variation = "RowPanel"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box := _vbox(6)
	panel.add_child(box)
	var ui := {}
	var head := _hbox(10)
	var icon: String = P14R.KIND_ICONS[kind]
	head.add_child(_icon(icon, ThemeScript.RESOURCE_COLORS[icon], 26))
	head.add_child(_label(P14R.KIND_LABELS[kind], "ValueLabel", "OptionName_" + kind))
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
	ui["planks"] = _label("", "ValueLabel", "OptionPlanks_" + kind)
	costs.add_child(ui["planks"])
	box.add_child(costs)
	var row := _hbox(10)
	var work := _label("", "MutedLabel", "OptionWork_" + kind, true)
	work.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	work.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(work)
	ui["work"] = work
	ui["plan"] = _button("Plan " + str(P14R.KIND_LABELS[kind]), "Plan_" + kind, _on_plan_pressed.bind(kind), "primary", "ap")
	row.add_child(ui["plan"])
	box.add_child(row)
	ui["reason"] = _label("", "WarnLabel", "OptionReason_" + kind, true)
	box.add_child(ui["reason"])
	_option_ui[kind] = ui
	return panel


func _build_debug() -> Control:
	var page := super._build_debug()
	var card := _card("P14 production replay", "P14ReplayCard")
	var body := _body(card)
	var row := _hbox(10)
	row.add_child(_button("Run P14 replay", "P14ReplayRun", _on_p14_replay_pressed, "normal"))
	_p14_replay_label = _label(_p14_replay_text, "DebugLabel", "P14ReplayStatus", true)
	_p14_replay_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_p14_replay_label)
	body.add_child(row)
	body.add_child(_label("In-memory P14 replay: %d months of P14 Normal played by the production-aware strategy, the Production challenge route and a %d-month no-production identity check against P13, run twice; it never opens a save." % [
		P14Replay.PRODUCTION_MONTHS, P14Replay.IDENTITY_MONTHS], "DebugLabel", "P14ReplayNote", true))
	page.add_child(card)
	page.move_child(card, mini(8, page.get_child_count() - 1))
	return page


# --- Top bar ----------------------------------------------------------------------

func _render_header(baseline: StateScript, ap: Dictionary) -> void:
	super._render_header(baseline, ap)
	if _header_planks == null:
		return
	var town: Variant = baseline
	_set_text(_header_planks, "-" if baseline == null or not "works" in town else str(town.works["planks"]))


func _render_header_deltas(ov: Dictionary) -> void:
	super._render_header_deltas(ov)
	if not _header_has_forecast or _header_planks_delta.is_empty() or not ov.has("planks"):
		return
	var change: int = ov["planks"]["expected_change"]
	_set_text(_header_planks_delta.label, _signed(change))
	_set_variation(_header_planks_delta.label, "DeltaGainLabel" if change > 0 else ("DeltaLossLabel" if change < 0 else "DeltaMutedLabel"))
	_header_planks_delta.icon.set_icon(_delta_icon(change), _delta_color(change))


## P11's levels, then one more: the resource names drop (the icons stay).
func _fit_header() -> void:
	if _header_row == null or _margin == null or _header_delta.is_empty():
		return
	var bar := _header_row.get_parent() as Control
	var room := size.x - float(_margin.get_theme_constant("margin_left") + _margin.get_theme_constant("margin_right"))
	for level in [3, 2, 1, 0, -1]:
		_header_level(level)
		if bar.get_combined_minimum_size().x <= room + 0.5:
			break


func _header_level(level: int) -> void:
	super._header_level(maxi(0, level))
	for caption in _header_names:
		(caption as Control).visible = level >= 0


# --- Rendering --------------------------------------------------------------------

func _render_store_card(ov: Dictionary) -> void:
	super._render_store_card(ov)
	if not _store_card.visible or _store_plank_chip == null:
		return
	var view := _p14c().get_works_view()
	_set_chip(_store_plank_chip, PLANKS, ThemeScript.RESOURCE_COLORS[PLANKS], P14Text.plank_chip(view),
		"ChipWarnLabel" if view.get("forecast", false) and int(view["plank_storage"]["lost"]) > 0 else "ChipLabel")


func _render_people(ov: Dictionary, baseline: StateScript, planning: bool, wf: Dictionary, projects: Array[Dictionary], pending: Dictionary) -> void:
	super._render_people(ov, baseline, planning, wf, projects, pending)
	if _mill_card == null or _scenario == null:
		return
	var view := _p14c().get_works_view()
	_mill_card.visible = not view.is_empty() and not _scenario.is_terminal() and (int(view["places"]) > 0 or int(view["planned"]) > 0)
	if not _mill_card.visible:
		return
	var editable := _can_edit()
	_set_text(_mill_label, P14Text.mill_row(view))
	var note := ""
	if view.get("forecast", false):
		note = P14Text.mill_short(view["mill"])
		if note.is_empty():
			note = "%d Wood → %d Planks; keeps %d Wood. Sick workers: Cover the sick." % [view["mill"]["made"], view["mill"]["made"], view["reserve"]]
	_set_text(_mill_note, note)
	_set_variation(_mill_note, "WarnLabel" if view.get("forecast", false) and not P14Text.mill_short(view["mill"]).is_empty() else "MutedLabel")
	_mill_less.disabled = not editable or int(view["planned"]) <= 0
	_mill_more.disabled = not editable or int(view["planned"]) >= int(view["places"]) or int(wf.get("unassigned", 0)) <= 0


func _on_mill_step(delta: int) -> void:
	if not _can_edit():
		return
	_end_edit(true)
	var view := _p14c().get_works_view()
	if view.is_empty():
		return
	_p14c().set_mill_workers(clampi(int(view["planned"]) + delta, 0, int(view["places"])))
	_refresh()


func _on_reserve_step(delta: int) -> void:
	if not _can_edit():
		return
	_end_edit(true)
	var view := _p14c().get_works_view()
	if view.is_empty():
		return
	_p14c().set_mill_reserve(clampi(int(view["reserve"]) + delta, 0, P14R.MILL_RESERVE_MAX))
	_refresh()


func _render_economy(ov: Dictionary, baseline: StateScript) -> void:
	super._render_economy(ov, baseline)
	_render_works()


func _render_works() -> void:
	if _works_card == null or _scenario == null:
		return
	var view := _p14c().get_works_view()
	_works_card.visible = not view.is_empty() and not _scenario.is_terminal()
	if not _works_card.visible:
		return
	var editable := _can_edit()
	var lost: int = view["plank_storage"]["lost"] if view.get("forecast", false) else 0
	_set_chip(_works_plank_chip, PLANKS, ThemeScript.RESOURCE_COLORS[PLANKS], P14Text.plank_chip(view), "ChipWarnLabel" if lost > 0 else "ChipLabel")
	var mill := P14Text.mill_chip(view)
	_works_mill_chip.visible = not mill.is_empty() and int(view["places"]) > 0
	if _works_mill_chip.visible:
		_set_chip(_works_mill_chip, "wood", ThemeScript.RESOURCE_COLORS["wood"], mill, "ChipLabel")
	_set_text(_works_reserve_label, "Keep %d wood for the town" % int(view["reserve"]))
	_works_reserve_less.disabled = not editable or int(view["reserve"]) <= 0
	_works_reserve_more.disabled = not editable or int(view["reserve"]) >= P14R.MILL_RESERVE_MAX
	var short := ""
	if int(view["places"]) == 0:
		short = "No Sawmill yet: build one on Projects."
	elif view.get("forecast", false):
		short = P14Text.mill_short(view["mill"])
	_set_text(_works_short, short)
	(_works_short as Label).visible = not short.is_empty()
	_set_variation(_works_short, "MutedLabel" if int(view["places"]) == 0 else "WarnLabel")
	_set_text(_works_line, P14Text.mill_line(view))


## P13's market rows, then the Planks row with the same editor.
func _render_market() -> void:
	super._render_market()
	if _market_card == null or _scenario == null or not _market_card.visible or not _market_rows.has(PLANKS):
		return
	var view := _p14c().get_market_view()
	if not (view["planned"] as Dictionary).has(PLANKS):
		return
	var editable := _can_edit()
	var works := _p14c().get_works_view()
	# Reset orders also restores the committed milling reserve.
	_market_reset_button.disabled = not editable or (view["planned"] == view["committed"] and not works.is_empty()
		and int(works["reserve"]) == int(works["committed_reserve"]))
	var good := PLANKS
	var ui: Dictionary = _market_rows[good]
	var order: Dictionary = view["planned"][good]
	var quote: Dictionary = view["quotes"][good]
	var side: String = order["side"]
	ui["side_icon"].set_icon(P13Text.side_icon(side), ThemeScript.GAIN if side == "import" else (ThemeScript.ACCENT if side == "export" else ThemeScript.MUTED))
	_set_text(ui["order"], "%s: %s" % [P14Text.RESOURCE_NAMES[good], P13Text.order_text(order)])
	_set_text(ui["quote"], "%s · %s" % [P13Text.quote_text(quote), "can buy %d, sell %d" % [quote["supply"], quote["demand"]]])
	var entry: Dictionary = view["entries"][good] if view.get("forecast", false) else {}
	_set_text(ui["fill"], P14Text.fill_text(entry) if not entry.is_empty() else "")
	_set_variation(ui["fill"], "WarnLabel" if not entry.is_empty() and int(entry["short"]) > 0 and entry["side"] == "import" else "MutedLabel")
	_set_text(ui["detail"], P14Text.detail_text(entry, quote) if not entry.is_empty() else "")
	for s in ui["sides"]:
		ui["sides"][s].selected = s == side
		ui["sides"][s].disabled = not editable
	for priority in ui["prio"]:
		ui["prio"][priority].selected = order["priority"] == priority
		ui["prio"][priority].disabled = not editable or side == "off"
	for field in ["reserve", "limit", "price"]:
		var value: int = order[field]
		var text := ""
		match field:
			"reserve":
				text = "Keep %d planks" % value
			"limit":
				text = "Up to %d a month" % value
			"price":
				text = ("Any price" if value == 0 else ("Pay at most %s" if side == "import" else "Sell for at least %s") % P13Text.price(value))
		_set_text(ui[field]["label"], text)
		var top: int = P13Market.RESERVE_MAX if field == "reserve" else (P13Market.LIMIT_MAX if field == "limit" else P13Market.PRICE_MAX)
		ui[field]["less"].disabled = not editable or side == "off" or value <= 0
		ui[field]["more"].disabled = not editable or side == "off" or value >= top
	# The P13 detail of a Wood export does not know the milling floor.
	if view.get("forecast", false) and _market_rows.has("wood"):
		var wood: Dictionary = view["entries"]["wood"]
		if wood.get("milling_floor", false):
			_set_text(_market_rows["wood"]["detail"], P14Text.detail_text(wood, view["quotes"]["wood"]))


func _render_projects(ov: Dictionary, baseline: StateScript, planning: bool, projects: Array[Dictionary], ap: Dictionary, wf: Dictionary, pending: Dictionary) -> void:
	super._render_projects(ov, baseline, planning, projects, ap, wf, pending)
	if baseline == null or not _building_labels.has(P14R.SAWMILL_KIND):
		return
	var b: Variant = baseline
	var trade := P14R.trade_capacity(b.fixture_inputs, b.buildings)
	var mills: int = b.buildings.get(P14R.SAWMILL_KIND, 0)
	var counts := P14R.upgrade_counts(b.to_opening())
	_set_text(_building_labels["market"], "%s: %d built, %d trade capacity" % [P14R.KIND_PLURALS["market"], b.buildings.get("market", 0), trade])
	_set_text(_building_labels[P14R.SAWMILL_KIND], "%s: %d built, %d Sawmill places" % [P14R.KIND_PLURALS[P14R.SAWMILL_KIND], mills,
		P14R.mill_places(b.fixture_inputs, b.buildings)])
	_set_text(_building_labels[P14R.UPGRADE_KIND], "%s: %d finished, %d queued, %d of %d Markets left" % [P14R.KIND_PLURALS[P14R.UPGRADE_KIND],
		counts["upgraded"], counts["queued"], counts["eligible"], counts["markets"]])
	_set_text(_capacity_note, _capacity_note.text.replace(". Trade capacity %d" % P13R.trade_capacity(b.fixture_inputs, b.buildings), "")
		+ ". Trade capacity %d. Planks room %d" % [trade, P14R.plank_storage(b.fixture_inputs, b.buildings)])
	if _upgrade_line != null:
		_set_text(_upgrade_line, P14Text.upgrade_line(counts, trade, int(b.fixture_inputs["works"]["upgrade_capacity_bonus"])))


func _render_options(options: Array[Dictionary], pending: Dictionary, baseline: StateScript, editable: bool) -> void:
	for o in options:
		var kind: String = o["kind"]
		if not _option_ui.has(kind):
			continue
		var ui: Dictionary = _option_ui[kind]
		_set_text(ui["bonus"], P14Text.kind_bonus(o))
		_show_chips(ui["upfront"], o["upfront_cost"])
		_show_chips(ui["unit"], o["unit_cost"])
		if ui.has("planks"):
			var planks := P14Text.plank_cost_text(int(o.get("plank_upfront", 0)), int(o.get("plank_unit", 0)))
			_set_text(ui["planks"], planks)
			(ui["planks"] as Label).visible = not planks.is_empty()
		_set_text(ui["work"], P12Text.tier_text(o))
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


## P4's reason with the Plank and upgrade blockers.
func _option_reason(option: Dictionary, pending: Dictionary, baseline: StateScript) -> String:
	var text := super._option_reason(option, pending, baseline)
	if not pending.is_empty() or baseline == null:
		return text
	var b: Variant = baseline
	if option.get("upgrade", false) and int(option["upgrades"].get("eligible", 0)) < 1:
		return text
	var need: int = option.get("plank_upfront", 0)
	if need > int(b.works["planks"]):
		return "Not enough Planks in store now: %d more needed up front. This month's milling and imports do not count." % (need - int(b.works["planks"]))
	return text


func _render_new_card(pending: Dictionary, view: Dictionary, baseline: StateScript, wf: Dictionary, editable: bool) -> void:
	_new_card.visible = not pending.is_empty()
	if pending.is_empty():
		return
	var ui: Dictionary = _project_ui[NEW_KEY]
	var spec: Dictionary = baseline.fixture_inputs["project_kinds"][pending["kind"]]
	var icon: String = P14R.KIND_ICONS[pending["kind"]]
	ui["icon"].set_icon(icon, ThemeScript.RESOURCE_COLORS[icon])
	_set_text(ui["title"], pending["label"])
	_set_text(ui["since"], "number %d if it starts" % P12R.project_seq(pending["id"]))
	_render_status(ui, view, true)
	_render_progress(ui, view, 0, int(pending["work_units"]))
	_show_chips(ui["upfront"], pending["upfront_cost"])
	_render_alloc(NEW_KEY, wf, baseline, editable)
	_set_text(ui["max"], "max %d" % spec["max_workers"])
	for priority in ui["prio"]:
		ui["prio"][priority].selected = pending["priority"] == priority
		ui["prio"][priority].disabled = not editable
	_render_override_button(ui, pending["reserve"], editable)
	ui["cancel"].disabled = not editable
	_render_p14_work(ui, view, pending["kind"], int(pending.get("plank_upfront", 0)), int(pending.get("plank_unit", 0)))
	_render_note(ui, NEW_KEY)


func _render_project_card(p: Dictionary, wf: Dictionary, baseline: StateScript, editable: bool) -> void:
	var key: String = p["id"]
	if not _project_ui.has(key):
		return
	var ui: Dictionary = _project_ui[key]
	var icon: String = P14R.KIND_ICONS[p["kind"]]
	ui["icon"].set_icon(icon, ThemeScript.RESOURCE_COLORS[icon])
	_set_text(ui["title"], p["label"])
	_set_text(ui["since"], "since month %d · number %d of its kind" % [p["commissioned_month"], int(p["tier"]) + 1])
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
	_render_p14_work(ui, view, p["kind"], 0, int(p.get("plank_unit", 0)))
	_render_note(ui, key)


static func _p14_amounts(amounts: Dictionary, resources: Array) -> String:
	var parts := PackedStringArray()
	for r in resources:
		var amount: int = amounts.get(r, 0)
		if amount != 0:
			parts.append("%d %s" % [amount, str(P14Text.RESOURCE_NAMES.get(r, r)).to_lower()])
	return ", ".join(parts) if not parts.is_empty() else "nothing"


## P12's work line for any P14 kind: the completion bonus of the kind, the
## Planks it pays and a blocked start that names Planks.
func _render_p14_work(ui: Dictionary, view: Dictionary, kind: String, plank_upfront: int, plank_unit: int) -> void:
	var baseline: Variant = _controller.get_baseline() if _controller != null else null
	if baseline == null:
		return
	var inputs: Dictionary = baseline.fixture_inputs
	var spec: Dictionary = inputs["project_kinds"][kind]
	var blocked: bool = not view.is_empty() and view["status"] == P14R.STATUS_BLOCKED
	if not blocked:
		_render_work(ui, view, spec)
	else:
		var needed := {}
		var left := {}
		var listed: Array = view["blocked_by"]
		for r in listed:
			needed[r] = view["upfront"][r]["needed"]
			left[r] = view["upfront"][r]["available"]
		_set_text(ui["work"], "Not enough %s at its turn: needs %s up front, only %s left. Nothing is charged and the action point is kept." % [
			" or ".join(PackedStringArray(listed)), _p14_amounts(needed, listed), _p14_amounts(left, listed)])
		_set_variation(ui["work"], "LossLabel")
		_show_chips(ui["paid"], view["paid_this_month"])
		_show_chips(ui["remaining"], view["remaining_materials"])
	if not P14R.NEW_KINDS.has(kind) and not P14R.is_market(kind):
		return
	var bonus := P14R.bonus_text(inputs, kind)
	var planks := P14Text.plank_cost_text(plank_upfront, plank_unit)
	var done: bool = not view.is_empty() and view["status"] == P14R.STATUS_COMPLETED
	_set_text(ui["bonus"], ("%s from next month" % bonus) if done else "When finished: " + bonus + ("  ·  " + planks if not planks.is_empty() else ""))
	if not view.is_empty() and not blocked and PackedStringArray(view["limited_by"]).has(PLANKS) and int(view["work_done"]) < int(view["work_wanted"]):
		_set_text(ui["work"], "Only %d of %d work units: not enough Planks in store (new Planks arrive after construction)." % [view["work_done"],
			view["work_wanted"]])
		_set_variation(ui["work"], "WarnLabel")


## P13's last-month project sentences with the P14 kinds.
func _project_outcomes(summary: Dictionary) -> PackedStringArray:
	var parts := PackedStringArray()
	var c: Dictionary = summary["commission"]
	if not c.is_empty():
		if c["status"] == P14R.STATUS_BLOCKED:
			parts.append("%s could not start (not enough %s): nothing was charged and the action point was not used." % [c["label"], " or ".join(PackedStringArray(c["blocked_by"]))])
		elif c["status"] == P14R.STATUS_COMPLETED:
			parts.append("%s started and finished; the action point was used." % c["label"])
		else:
			parts.append("%s started; the action point was used." % c["label"])
	for v in summary["projects"]:
		if v["status"] == P14R.STATUS_COMPLETED:
			var bonus := ""
			if v.get("sawmill", false) or v.get("upgrade", false):
				bonus = str(v["bonus_text"])
			elif v.get("market", false):
				bonus = "+%d trade capacity" % v["trade_bonus"]
			elif v.get("storage", false):
				var bits := PackedStringArray()
				for r in P14R.STORED:
					if int(v["storage_bonus"][r]) > 0:
						bits.append("+%d %s" % [v["storage_bonus"][r], r])
				bonus = " and ".join(bits) + " storage"
			else:
				bonus = "+%d %s job places" % [v["capacity_bonus"]["places"], str(P14R.JOB_LABELS[v["capacity_bonus"]["job"]]).to_lower()]
			parts.append("%s finished: %s (from next month)." % [v["label"], bonus])
		elif v["status"] == P14R.STATUS_CANCELLED:
			parts.append("%s was cancelled; nothing spent is returned." % v["label"])
	return parts


func _alloc_limits(key: String, wf: Dictionary, baseline: StateScript) -> Dictionary:
	var lim := super._alloc_limits(key, wf, baseline)
	if lim.is_empty() or baseline == null or not key.begins_with(RulesScript.PROJECT_PREFIX):
		return lim
	for p in baseline.projects:
		if p["id"] == key:
			lim["label"] = P14R.project_label(p["kind"], key)
	return lim


func _on_plan_pressed(kind: String) -> void:
	if not _can_edit():
		return
	_end_edit(true)
	_alloc_notice.clear()
	if not _controller.get_pending_commission().is_empty():
		_refresh()
		return
	if not _controller.commission_project(kind, 0, "normal"):
		_alloc_notice["plan_" + kind] = "%s cannot be planned this month." % P14R.KIND_LABELS.get(kind, kind)
	_refresh()


# --- Runs, Chronicle and report --------------------------------------------------

func _render_run_end() -> void:
	super._render_run_end()
	var controller := _p14c()
	if not controller.is_terminal() or not controller.is_practice():
		return
	_set_text(_end_reason, P14Text.production_end(controller.get_run().status))


func _ask_new_run() -> void:
	if _scenario != null and _p14c().is_practice() and _scenario.is_terminal() and _scenario.get_phase() == ControllerScript.Phase.READY \
			and not _overlay.visible and not _report_open():
		var controller := _p14c()
		_ask("Start the Production challenge again from June 1254? Practice only: nothing is recorded.", "Try again",
			_new_run.bind(controller, controller.get_seal_token(), false))
		return
	super._ask_new_run()


func _ask_restart() -> void:
	if _scenario == null or _scenario.get_phase() != ControllerScript.Phase.READY or _overlay.visible or _report_open():
		return
	var controller := _p14c()
	if controller.is_practice():
		_ask("Restart the Production challenge from June 1254? This attempt is discarded. Practice only: your Normal settlement and Legacy are not touched.",
			"Restart challenge", _restart_challenge.bind(controller, controller.get_seal_token()))
		return
	super._ask_restart()


func _render_chronicle_objective(baseline: StateScript) -> void:
	var controller := _p14c()
	if not controller.is_practice():
		super._render_chronicle_objective(baseline)
		var run := controller.get_run()
		if baseline != null and not run.is_empty() and run.status == "active":
			_objective.text = "Endless P14 run: the P13 rules (finite stores, rising building costs, taxes earned by work, harder crises and the Regional Market) plus production, where a Sawmill turns surplus Wood into Planks for trade and Market upgrades. Milestones and survived years score; an overthrow ends the run, is recorded and earns floor(score / 100) Legacy Points once. At Unrest %d or more every Seal carries a chance of overthrow." % Politics.SAFE_BELOW
			_set_text(_objective_short, "Grow, trade, mill and survive. Overthrow awards Legacy Points.")
		return
	var run := controller.get_run()
	_set_text(_objective_short, "")
	if baseline == null or run.is_empty():
		return
	_title.text = "%s · run %d  ·  PRACTICE" % [_name_of_slot(), run.serial]
	if run.status != "active":
		_title.text += "  ·  " + str(ChronicleFeedback.STATUS_LABELS.get(run.status, run.status))
		_objective.text = P14Text.production_end(run.status)
		_set_text(_objective_short, P14Text.production_end(run.status))
		return
	_objective.text = P14Text.production_goal(controller.get_objective())
	_set_text(_objective_short, P14Text.production_short())


func _render_detail(rows: Array) -> void:
	for index in _timeline_buttons:
		_timeline_buttons[index].selected = index == _expanded
	_timeline_detail.visible = _expanded >= 0
	for child in _timeline_detail.get_children():
		_timeline_detail.remove_child(child)
		child.queue_free()
	if _expanded < 0 or not _timeline_buttons.has(_expanded):
		return
	var month: Dictionary = rows[_expanded]
	_timeline_rows.move_child(_timeline_detail, (_timeline_buttons[_expanded] as Control).get_index() + 1)
	var heading := _label("%s sealed" % ChronicleFeedback.date(month.index), "SectionLabel", "TimelineDetailDate")
	_timeline_detail.add_child(heading)
	for row in P14Text.detail_rows(month):
		_report_row(_timeline_detail, "TimelineDetail_" + row[0], row[1], _tone(row[2]), row[3])
	_make_passive(_timeline_detail)


## P13's report plus the sealed month's Planks trade and milling.
func _fill_report(model: Dictionary) -> void:
	super._fill_report(model)
	var market := _p14c().get_last_market()
	var works := _p14c().get_last_works()
	if market.is_empty() or works.is_empty():
		return
	var card := _report_body.find_child("ReportP13", true, false) as Control
	if card == null:
		return
	var body := _body(card)
	var e: Dictionary = market["entries"][PLANKS]
	if e["side"] != "off":
		var row := _report_row(body, "ReportTrade_planks", P13Text.side_icon(e["side"]), ThemeScript.WARN if int(e["short"]) > 0 and e["side"] == "import"
			else ThemeScript.MUTED, "Planks: %s." % P14Text.fill_text(e)).get_parent()
		var total := body.find_child("ReportTradeTotal_text", true, false) as Label
		if total != null:
			# The Planks row sits with the other goods, above the trade total.
			body.move_child(row, total.get_parent().get_index())
			total.text = "%d of %d trade units used; paid %d, earned %d Coin." % [market["used"], market["capacity"], market["paid"], market["earned"]]
	var mill: Dictionary = works["mill"]
	if int(mill["places"]) > 0 or int(mill["made"]) > 0:
		var text := "Sawmill: %d wood → %d planks (%d workers); planks %d → %d of %d." % [mill["made"], mill["made"], mill["workers_used"],
			works["planks"]["opening"], works["planks"]["closing"], works["plank_storage"]["capacity"]]
		var short := P14Text.mill_short(mill)
		if not short.is_empty():
			text += " " + short
		_report_row(body, "ReportWorks", PLANKS, ThemeScript.WARN if not short.is_empty() else ThemeScript.MUTED, text)


func _render_debug(baseline: StateScript) -> void:
	super._render_debug(baseline)
	_set_text(_p14_replay_label, _p14_replay_text)
	var lines := PackedStringArray([_save_label.text])
	lines.append("p14 works: " + JSON.stringify(_p14c().get_works_view(), "", true))
	_set_text(_save_label, "\n".join(lines))


func get_p14_replay_result() -> Dictionary:
	return _p14_replay_result


func _on_p14_replay_pressed() -> void:
	_p14_replay_text = "P14 production replay: running"
	_refresh()
	await get_tree().process_frame
	_p14_replay_result = P14Replay.run()
	_p14_replay_text = P14Replay.format_status(_p14_replay_result)
	_refresh()
