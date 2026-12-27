extends "res://ui/p14_main_ui.gd"
## P15 Research and Knowledge with a signed treasury on the accepted P14
## ledger pages (docs/P15_RESEARCH_KNOWLEDGE.md). The look, layout, tabs,
## Seal, scrolling, stores, cover, taxes, score, the Regional Market,
## production and every earlier route are P14's; the settlements are the P15
## slots (P15MonthController) and the pages gain only compact parts (no new
## top-level tab, the five-counter top bar unchanged):
##   Top bar   Coin turns red below zero (the number keeps its sign).
##   People    a Scholars card: places, standing scholars with -/+ steps and
##             the forecast research; sick scholars are covered on the Cover
##             the sick card like every other role.
##   Projects  a Research card first: the focus and its exact forecast, the
##             three discoveries (state, progress, costs, locked reasons,
##             Commission / Pause / Resume) sharing the month's action point
##             with the catalogue; the Scholar's Hall and the three unlocked
##             kinds in the catalogue and the buildings list.
##   Economy   a Treasury card: Coin now and at closing, research charges,
##             debt months, the expected pressure and Legitimacy loss.
##   Report and Chronicle  the month's research and treasury in one row each.
## Menus: Home has Normal (P15), Legacy (the P15 profile), Challenges and
## Archive. Challenges lists the P15 Research challenge first, then the P14
## Production challenge (in the P14 scene) and every earlier challenge.
## Archive opens P14 Normal first (its own scene, saves and profile), then
## P13 Normal and the earlier settlements. Back returns here.
const P15Controller := preload("res://app/p15_month_controller.gd")
const P15Slot := preload("res://domain/p15_state.gd")
const P15R := preload("res://domain/p15_rules.gd")
const P15Text := preload("res://ui/p15_feedback.gd")
const P15Replay := preload("res://app/p15_replay_diagnostic.gd")
const P15_SELF_SCENE := "res://ui/p15_main.tscn"
const P14_SCENE := "res://ui/p14_main.tscn"
const RESEARCH := "research"
## [id, title, badge, scene ("" = this scene), slot key, icon, description, one-line summary].
const P15_RESEARCH_CHALLENGE := ["research", "Research", "P15 · SCHOLARS", "", "research", "research",
	"June 1255. A Scholar's Hall with six scholars, one Granary and only 10 Coin. Research Improved granaries (the treasury may go into debt), repay it from taxes, build a Granary upgrade and close September with Coin at or above zero, with food and heating met every month. Practice only: no Legacy Points.",
	"June 1255: research, run a short debt, build the upgrade, repay."]
const P15_ARCHIVE_P14 := ["p14", "Production Normal", "P14 · NO RESEARCH", P14_SCENE, "normal",
	"Your P14 settlement under the P14 rules with the Sawmill and Planks, without research or debt, with its own saves, records and Legacy profile, kept exactly as saved. It never adds to the P15 profile.",
	"P14 rules and profile, kept exactly as saved."]

var _scholar_card: PanelContainer
var _scholar_label: Label
var _scholar_note: Label
var _scholar_less
var _scholar_more
var _research_card: PanelContainer
var _research_line: Label
var _research_short: Label
var _research_rows: Dictionary = {}
var _treasury_card: PanelContainer
var _treasury_chip: PanelContainer
var _treasury_line: Label
var _p15_replay_label: Label
var _p15_replay_text := "P15 research replay: not run"
var _p15_replay_result: Dictionary = {}


func _init() -> void:
	super()
	save_root = P15Controller.P15_ROOT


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
		# Require the independently verified P15 pin along with every earlier replay.
		get_tree().quit(0 if result.ok and seasonal.ok and political.ok and crises.ok and policies.ok and chronicle.ok and legacy.ok and balance.ok
			and market.ok and production.ok and research.ok and research.pinned else 1)
		return
	super._ready()


func _self_scene() -> String:
	return P15_SELF_SCENE


func _is_slot_key(key: String) -> bool:
	return P15Slot.P15_SLOTS.has(key)


func _new_legacy_desk(key: String) -> LegacyController:
	return P15Controller.new(key, save_root, storage_io)


func _p15c() -> P15Controller:
	return _scenario as P15Controller


func _name_of_slot() -> String:
	return P15Slot.P15_SLOTS[_p15c().get_p15_key()]


static func _color_of(icon: String) -> Color:
	return ThemeScript.RESOURCE_COLORS.get(icon, ThemeScript.ACCENT)


## Research first, then the P14 Production challenge in its own scene, then
## every earlier challenge.
static func p15_challenges() -> Array:
	var out := [P15_RESEARCH_CHALLENGE.duplicate()]
	for entry in P14_CHALLENGES:
		var copy: Array = (entry as Array).duplicate()
		if copy[0] == "production":
			copy[2] = "P14 · SAWMILL"
			copy[3] = P14_SCENE
			copy[6] = "The P14 Production challenge under its own rules: June 1254, a Sawmill already turns surplus Wood into Planks. Upgrade the Market and sell 8 Planks. Practice only."
			copy[7] = "P14 rules: mill, upgrade the Market, sell 8 Planks."
		out.append(copy)
	return out


static func p15_archive() -> Array:
	var out := [P15_ARCHIVE_P14.duplicate()]
	for entry in P14_ARCHIVE:
		out.append((entry as Array).duplicate())
	return out


# --- Menus ------------------------------------------------------------------------

func _build_home() -> Control:
	var view := _vbox(10, "HomeView")
	var grid := _grid("HomeGrid", NARROW_WIDTH)
	grid.add_child(_menu_card("Home_normal", "Normal", "YOUR SETTLEMENT", "Endless, with the Market, the Sawmill and scholars; an overthrow earns Legacy Points.",
		"Endless from March 1250 under the P14 rules plus research: a Scholar's Hall trains scholars, discoveries unlock Irrigation works, Granary upgrades and Infirmaries, and the treasury may run into debt that the town will not forgive for long. Milestones and survived years score; when you are overthrown, floor(score / 100) Legacy Points are earned once in your P15 profile.",
		_choose.bind("normal"), "primary", "home"))
	var legacy := _menu_card("Home_legacy", "Legacy", "TALENTS", "Four permanent talents, bought between settlements.",
		"Spend P15 Legacy Points between settlements on four permanent talents. The P14, P13, P12 and P11 profiles stay with their settlements in the Archive.",
		_show_legacy.bind("normal"), "normal", "crown")
	grid.add_child(legacy)
	grid.add_child(_menu_card("Home_challenges", "Challenges", "%d CHALLENGES" % p15_challenges().size(), "Every challenge in one list.",
		"Every challenge in one list, from the P15 Research challenge to Construction.", _show_view.bind(CHALLENGES), "normal", "warn"))
	grid.add_child(_menu_card("Home_archive", "Archive", "EARLIER SETTLEMENTS", "Earlier Normal settlements, kept as saved.",
		"Earlier Normal settlements under their own rules, each kept exactly as saved, from P14 Normal back to the first sandbox.",
		_show_view.bind(ARCHIVE), "normal", "book"))
	view.add_child(grid)
	_home_legacy = _label("", "ChipLabel", "HomeLegacy", true)
	legacy.find_child("Home_legacy_summary", true, false).get_parent().add_child(_home_legacy)
	return view


func _build_challenges() -> Control:
	var view := _vbox(10, "ChallengesView")
	var grid := _grid("ChallengeGrid", NARROW_WIDTH)
	for entry in p15_challenges():
		var handler: Callable = _open_elsewhere.bind(entry[3], entry[4], CHALLENGES)
		if (entry[3] as String).is_empty():
			handler = _choose.bind(entry[4])
		grid.add_child(_menu_card("Challenge_" + entry[0], entry[1], entry[2], entry[7], entry[6], handler, "normal", entry[5]))
	view.add_child(grid)
	return view


func _build_archive() -> Control:
	var view := _vbox(10, "ArchiveView")
	var grid := _grid("ArchiveGrid", NARROW_WIDTH)
	for entry in p15_archive():
		grid.add_child(_menu_card("Archive_" + entry[0], entry[1], entry[2], entry[6], entry[5], _open_elsewhere.bind(entry[3], entry[4], ARCHIVE),
			"normal", "home"))
	view.add_child(grid)
	return view


# --- Building -----------------------------------------------------------------------

func _build() -> void:
	super._build()
	var rule := _chronicle_page.find_child("ChronicleRule", true, false) as Label
	if rule != null:
		rule.text = rule.text + " " + P15Text.rule_line()


func _build_people() -> Control:
	var page := super._build_people()
	_scholar_card = _card("Scholars", "ScholarCard", RESEARCH, _color_of(RESEARCH))
	var body := _body(_scholar_card)
	var row := _hbox(8, "ScholarRow")
	_scholar_label = _label("", "ValueLabel", "ScholarWorkers", true)
	_scholar_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scholar_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_scholar_label)
	_scholar_less = _button("", "ScholarLess", _on_scholar_step.bind(-1), "normal", "down")
	_scholar_more = _button("", "ScholarMore", _on_scholar_step.bind(1), "normal", "up")
	row.add_child(_scholar_less)
	row.add_child(_scholar_more)
	body.add_child(row)
	_scholar_note = _label("", "MutedLabel", "ScholarNote", true)
	body.add_child(_scholar_note)
	page.add_child(_scholar_card)
	page.move_child(_scholar_card, mini(2, page.get_child_count() - 1))
	_scholar_card.visible = false
	return page


func _build_economy() -> Control:
	var page := super._build_economy()
	_treasury_card = _card("Treasury", "TreasuryCard", "coin", _color_of("coin"))
	var body := _body(_treasury_card)
	var head := _flow("TreasuryChips")
	_treasury_chip = _chip("TreasuryChip", "coin", _color_of("coin"))
	head.add_child(_treasury_chip)
	head.add_child(_details_button("treasury"))
	body.add_child(head)
	_treasury_line = _label("", "MutedLabel", "TreasuryLine", true)
	body.add_child(_treasury_line)
	var more := _details_box("treasury", body)
	more.add_child(_label(P15Text.rule_line(), "MutedLabel", "TreasuryRule", true))
	page.add_child(_treasury_card)
	page.move_child(_treasury_card, mini(1, page.get_child_count() - 1))
	return page


func _build_projects() -> Control:
	var page := super._build_projects()
	var catalogue := page.get_node("CatalogueCard") as Control
	var cb := _body(catalogue)
	var after := cb.get_node("Option_" + P15R.UPGRADE_KIND).get_index()
	for kind in [P15R.HALL_KIND, P15R.IRRIGATION_KIND, P15R.GRANARY_UPGRADE_KIND, P15R.INFIRMARY_KIND]:
		cb.add_child(_build_option(kind))
		after += 1
		cb.move_child(cb.get_node("Option_" + kind), after)
	var buildings := page.find_child("BuildingsCard", true, false) as Control
	var bb := _body(buildings)
	for kind in P15R.NEW_KINDS:
		var row := _hbox(10, "BuildingRow_" + kind)
		var icon: String = P15R.KIND_ICONS[kind]
		row.add_child(_icon(icon, _color_of(icon), 24))
		var value := _label("", "ValueLabel", "Building_" + kind, true)
		row.add_child(value)
		bb.add_child(row)
		_building_labels[kind] = value
	bb.move_child(_capacity_note, bb.get_child_count() - 1)
	_research_card = _card("Research", "ResearchCard", RESEARCH, _color_of(RESEARCH))
	var rb := _body(_research_card)
	_research_line = _label("", "ValueLabel", "ResearchLine", true)
	rb.add_child(_research_line)
	_research_short = _label("", "WarnLabel", "ResearchShort", true)
	rb.add_child(_research_short)
	for id in P15R.DISPLAY_DISCOVERIES:
		var panel := PanelContainer.new()
		panel.name = "Discovery_" + id
		panel.theme_type_variation = "RowPanel"
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var box := _vbox(4)
		panel.add_child(box)
		var line := _hbox(10)
		var text := _label("", "ValueLabel", "DiscoveryText_" + id, true)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		line.add_child(text)
		var action = _button("Commission", "DiscoveryAction_" + id, _on_discovery_pressed.bind(id), "primary", "ap")
		line.add_child(action)
		box.add_child(line)
		var reason := _label("", "WarnLabel", "DiscoveryReason_" + id, true)
		box.add_child(reason)
		rb.add_child(panel)
		_research_rows[id] = {"text": text, "action": action, "reason": reason}
	rb.add_child(_details_button("research"))
	var more := _details_box("research", rb)
	more.add_child(_label(P15Text.rule_line(), "MutedLabel", "ResearchRule", true))
	page.add_child(_research_card)
	page.move_child(_research_card, 0)
	return page


## P14's catalogue entry; the P15 kinds get their own icon colours.
func _build_option(kind: String) -> Control:
	if not P15R.is_new_kind(kind):
		return super._build_option(kind)
	var panel := PanelContainer.new()
	panel.name = "Option_" + kind
	panel.theme_type_variation = "RowPanel"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box := _vbox(6)
	panel.add_child(box)
	var ui := {}
	var head := _hbox(10)
	var icon: String = P15R.KIND_ICONS[kind]
	head.add_child(_icon(icon, _color_of(icon), 26))
	head.add_child(_label(P15R.KIND_LABELS[kind], "ValueLabel", "OptionName_" + kind))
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
	work.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(work)
	ui["work"] = work
	ui["plan"] = _button("Plan " + str(P15R.KIND_LABELS[kind]), "Plan_" + kind, _on_plan_pressed.bind(kind), "primary", "ap")
	row.add_child(ui["plan"])
	box.add_child(row)
	ui["reason"] = _label("", "WarnLabel", "OptionReason_" + kind, true)
	box.add_child(ui["reason"])
	_option_ui[kind] = ui
	return panel


func _build_debug() -> Control:
	var page := super._build_debug()
	var card := _card("P15 research replay", "P15ReplayCard")
	var body := _body(card)
	var row := _hbox(10)
	row.add_child(_button("Run P15 replay", "P15ReplayRun", _on_p15_replay_pressed, "normal"))
	_p15_replay_label = _label(_p15_replay_text, "DebugLabel", "P15ReplayStatus", true)
	_p15_replay_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_p15_replay_label)
	body.add_child(row)
	body.add_child(_label("In-memory P15 replay: %d months of P15 Normal played by the research-aware strategy, %d months of debt stress, the Research challenge route and a %d-month no-research identity check against P14, run twice; it never opens a save." % [
		P15Replay.RESEARCH_MONTHS, P15Replay.DEBT_MONTHS, P15Replay.IDENTITY_MONTHS], "DebugLabel", "P15ReplayNote", true))
	page.add_child(card)
	page.move_child(card, mini(9, page.get_child_count() - 1))
	return page


# --- Top bar ----------------------------------------------------------------------

## P14's counters; a negative treasury is shown in red (it keeps its sign).
func _render_header(baseline: StateScript, ap: Dictionary) -> void:
	super._render_header(baseline, ap)
	if not _header_stock.has("coin"):
		return
	var label: Label = _header_stock["coin"]
	if baseline != null and int(baseline.stocks["coin"]) < 0:
		label.add_theme_color_override("font_color", ThemeScript.LOSS)
	else:
		label.remove_theme_color_override("font_color")


# --- Rendering --------------------------------------------------------------------

func _render_people(ov: Dictionary, baseline: StateScript, planning: bool, wf: Dictionary, projects: Array[Dictionary], pending: Dictionary) -> void:
	super._render_people(ov, baseline, planning, wf, projects, pending)
	if _scholar_card == null or _scenario == null:
		return
	var view := _p15c().get_research_view()
	_scholar_card.visible = not view.is_empty() and not _scenario.is_terminal() and (int(view["places"]) > 0 or int(view["planned"]) > 0)
	if not _scholar_card.visible:
		return
	var editable := _can_edit()
	_set_text(_scholar_label, P15Text.scholars_row(view))
	var note := ""
	var warn := false
	if view.get("forecast", false):
		note = P15Text.research_short(view["work"])
		warn = not note.is_empty()
		if note.is_empty():
			note = P15Text.research_line(view)
	_set_text(_scholar_note, note)
	_set_variation(_scholar_note, "WarnLabel" if warn else "MutedLabel")
	_scholar_less.disabled = not editable or int(view["planned"]) <= 0
	_scholar_more.disabled = not editable or int(view["planned"]) >= int(view["places"]) or int(wf.get("unassigned", 0)) <= 0


func _on_scholar_step(delta: int) -> void:
	if not _can_edit():
		return
	_end_edit(true)
	var view := _p15c().get_research_view()
	if view.is_empty():
		return
	_p15c().set_scholars(clampi(int(view["planned"]) + delta, 0, int(view["places"])))
	_refresh()


func _render_economy(ov: Dictionary, baseline: StateScript) -> void:
	super._render_economy(ov, baseline)
	if _treasury_card == null or _scenario == null:
		return
	var view := _p15c().get_treasury_view()
	_treasury_card.visible = not view.is_empty() and not _scenario.is_terminal()
	if not _treasury_card.visible:
		return
	var negative: bool = int(view["coin"]) < 0 or (view.get("forecast", false) and bool(view["treasury"]["indebted"]))
	_set_chip(_treasury_chip, "coin", _color_of("coin"), P15Text.treasury_chip(view), "ChipWarnLabel" if negative else "ChipLabel")
	_set_text(_treasury_line, P15Text.treasury_line(view))
	_set_variation(_treasury_line, "WarnLabel" if negative else "MutedLabel")


func _render_projects(ov: Dictionary, baseline: StateScript, planning: bool, projects: Array[Dictionary], ap: Dictionary, wf: Dictionary, pending: Dictionary) -> void:
	super._render_projects(ov, baseline, planning, projects, ap, wf, pending)
	if baseline == null or not _building_labels.has(P15R.HALL_KIND):
		return
	var b: Variant = baseline
	var opening: Dictionary = b.to_opening()
	_set_text(_building_labels[P15R.HALL_KIND], "%s: %d built, %d scholar places" % [P15R.KIND_PLURALS[P15R.HALL_KIND], b.buildings[P15R.HALL_KIND],
		P15R.scholar_places(b.fixture_inputs, b.buildings)])
	for kind in [P15R.IRRIGATION_KIND, P15R.GRANARY_UPGRADE_KIND]:
		var c := P15R.per_building_counts(opening, kind)
		_set_text(_building_labels[kind], "%s: %d finished, %d queued, %d of %d %s left" % [P15R.KIND_PLURALS[kind], c["done"], c["queued"], c["eligible"],
			c["base"], P15R.KIND_PLURALS[P15R.UPGRADE_BASES[kind]]])
	_set_text(_building_labels[P15R.INFIRMARY_KIND], "%s: %d built, up to %d fewer sick in an epidemic" % [P15R.KIND_PLURALS[P15R.INFIRMARY_KIND],
		b.buildings[P15R.INFIRMARY_KIND], int(b.buildings[P15R.INFIRMARY_KIND]) * int(b.fixture_inputs["research"]["infirmary_relief"])])
	_render_research()


func _render_research() -> void:
	if _research_card == null or _scenario == null:
		return
	_research_card.visible = not _scenario.is_terminal()
	if not _research_card.visible:
		return
	var view := _p15c().get_research_view()
	var editable := _can_edit()
	var line := P15Text.research_line(view)
	if int(view.get("places", 0)) == 0:
		line = "No Scholar's Hall yet: build one below to train scholars."
	_set_text(_research_line, line)
	var short := P15Text.research_short(view.get("work", {})) if view.get("forecast", false) else ""
	_set_text(_research_short, short)
	(_research_short as Label).visible = not short.is_empty()
	for option in _p15c().get_research_options():
		var id: String = option["id"]
		if not _research_rows.has(id):
			continue
		var ui: Dictionary = _research_rows[id]
		_set_text(ui["text"], P15Text.discovery_line(option))
		var action = ui["action"]
		action.visible = option["state"] != "done"
		action.selected = option["planned"] or option["focus"]
		if option["planned"]:
			_set_button_text(action, "Cancel")
			action.disabled = not editable
		elif option["resumable"]:
			_set_button_text(action, "Pause" if option["focus"] else "Resume")
			action.disabled = not editable
		else:
			_set_button_text(action, "Commission")
			action.disabled = not editable or not option["eligible"]
		var reason := P15Text.discovery_reason(option)
		_set_text(ui["reason"], reason)
		(ui["reason"] as Label).visible = not reason.is_empty()


func _on_discovery_pressed(id: String) -> void:
	if not _can_edit():
		return
	_end_edit(true)
	for option in _p15c().get_research_options():
		if option["id"] != id:
			continue
		if option["planned"]:
			_p15c().commission_research(P15R.NO_DISCOVERY)
		elif option["resumable"]:
			_p15c().set_research_focus(P15R.NO_DISCOVERY if option["focus"] else id)
		elif option["eligible"]:
			_p15c().commission_research(id)
	_refresh()


## P14's catalogue rendering with the P15 bonuses; a P15 kind shows its own
## reasons first (the discovery it needs, its base building, the debt).
func _render_options(options: Array[Dictionary], pending: Dictionary, baseline: StateScript, editable: bool) -> void:
	for o in options:
		var kind: String = o["kind"]
		if not _option_ui.has(kind):
			continue
		var ui: Dictionary = _option_ui[kind]
		_set_text(ui["bonus"], P15Text.kind_bonus(o))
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
			if P15R.is_new_kind(kind) and pending.is_empty():
				reason = " ".join(PackedStringArray(o["reasons"]))
			else:
				reason = _option_reason(o, pending, baseline)
		_set_text(ui["reason"], reason)
		(ui["reason"] as Label).visible = not reason.is_empty()


func _render_new_card(pending: Dictionary, view: Dictionary, baseline: StateScript, wf: Dictionary, editable: bool) -> void:
	if pending.is_empty() or not P15R.is_new_kind(pending["kind"]):
		super._render_new_card(pending, view, baseline, wf, editable)
		return
	_new_card.visible = true
	var ui: Dictionary = _project_ui[NEW_KEY]
	var spec: Dictionary = baseline.fixture_inputs["project_kinds"][pending["kind"]]
	var icon: String = P15R.KIND_ICONS[pending["kind"]]
	ui["icon"].set_icon(icon, _color_of(icon))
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
	_render_p14_work(ui, view, pending["kind"], 0, 0)
	_render_note(ui, NEW_KEY)


func _render_project_card(p: Dictionary, wf: Dictionary, baseline: StateScript, editable: bool) -> void:
	if not P15R.is_new_kind(p["kind"]):
		super._render_project_card(p, wf, baseline, editable)
		return
	var key: String = p["id"]
	if not _project_ui.has(key):
		return
	var ui: Dictionary = _project_ui[key]
	var icon: String = P15R.KIND_ICONS[p["kind"]]
	ui["icon"].set_icon(icon, _color_of(icon))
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
	_render_p14_work(ui, view, p["kind"], 0, 0)
	_render_note(ui, key)


## P14's work line; a P15 kind also names its benefit.
func _render_p14_work(ui: Dictionary, view: Dictionary, kind: String, plank_upfront: int, plank_unit: int) -> void:
	super._render_p14_work(ui, view, kind, plank_upfront, plank_unit)
	if not P15R.is_new_kind(kind):
		return
	var baseline: Variant = _controller.get_baseline() if _controller != null else null
	if baseline == null:
		return
	var bonus := P15R.bonus_text(baseline.fixture_inputs, kind)
	var done: bool = not view.is_empty() and view["status"] == P15R.STATUS_COMPLETED
	_set_text(ui["bonus"], ("%s from next month" % bonus) if done else "When finished: " + bonus)


## P14's last-month project sentences with the P15 kinds.
func _project_outcomes(summary: Dictionary) -> PackedStringArray:
	var parts := PackedStringArray()
	var c: Dictionary = summary["commission"]
	if not c.is_empty():
		if c["status"] == P15R.STATUS_BLOCKED:
			parts.append("%s could not start (not enough %s): nothing was charged and the action point was not used." % [c["label"], " or ".join(PackedStringArray(c["blocked_by"]))])
		elif c["status"] == P15R.STATUS_COMPLETED:
			parts.append("%s started and finished; the action point was used." % c["label"])
		else:
			parts.append("%s started; the action point was used." % c["label"])
	for v in summary["projects"]:
		if v["status"] == P15R.STATUS_COMPLETED:
			var bonus := ""
			if v.get("new_kind", false) or v.get("sawmill", false) or v.get("upgrade", false):
				bonus = str(v["bonus_text"])
			elif v.get("market", false):
				bonus = "+%d trade capacity" % v["trade_bonus"]
			elif v.get("storage", false):
				var bits := PackedStringArray()
				for r in P15R.STORED:
					if int(v["storage_bonus"][r]) > 0:
						bits.append("+%d %s" % [v["storage_bonus"][r], r])
				bonus = " and ".join(bits) + " storage"
			else:
				bonus = "+%d %s job places" % [v["capacity_bonus"]["places"], str(P15R.JOB_LABELS[v["capacity_bonus"]["job"]]).to_lower()]
			parts.append("%s finished: %s (from next month)." % [v["label"], bonus])
		elif v["status"] == P15R.STATUS_CANCELLED:
			parts.append("%s was cancelled; nothing spent is returned." % v["label"])
	return parts


func _alloc_limits(key: String, wf: Dictionary, baseline: StateScript) -> Dictionary:
	var lim := super._alloc_limits(key, wf, baseline)
	if lim.is_empty() or baseline == null or not key.begins_with(RulesScript.PROJECT_PREFIX):
		return lim
	for p in baseline.projects:
		if p["id"] == key:
			lim["label"] = P15R.project_label(p["kind"], key)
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
		_alloc_notice["plan_" + kind] = "%s cannot be planned this month." % P15R.KIND_LABELS.get(kind, kind)
	_refresh()


# --- Runs, Chronicle and report --------------------------------------------------

func _render_run_end() -> void:
	super._render_run_end()
	var controller := _p15c()
	if not controller.is_terminal() or not controller.is_practice():
		return
	_set_text(_end_reason, P15Text.research_end(controller.get_run().status))


func _ask_new_run() -> void:
	if _scenario != null and _p15c().is_practice() and _scenario.is_terminal() and _scenario.get_phase() == ControllerScript.Phase.READY \
			and not _overlay.visible and not _report_open():
		var controller := _p15c()
		_ask("Start the Research challenge again from June 1255? Practice only: nothing is recorded.", "Try again",
			_new_run.bind(controller, controller.get_seal_token(), false))
		return
	super._ask_new_run()


func _ask_restart() -> void:
	if _scenario == null or _scenario.get_phase() != ControllerScript.Phase.READY or _overlay.visible or _report_open():
		return
	var controller := _p15c()
	if controller.is_practice():
		_ask("Restart the Research challenge from June 1255? This attempt is discarded. Practice only: your Normal settlement and Legacy are not touched.",
			"Restart challenge", _restart_challenge.bind(controller, controller.get_seal_token()))
		return
	super._ask_restart()


func _render_chronicle_objective(baseline: StateScript) -> void:
	var controller := _p15c()
	if not controller.is_practice():
		super._render_chronicle_objective(baseline)
		var run := controller.get_run()
		if baseline != null and not run.is_empty() and run.status == "active":
			_objective.text = "Endless P15 run: the P14 rules (finite stores, rising building costs, taxes earned by work, harder crises, the Regional Market and the Sawmill) plus research, where scholars unlock Irrigation works, Granary upgrades and Infirmaries, and a treasury that may run into debt. Debt adds unrest and, when it lasts, costs Legitimacy. Milestones and survived years score; an overthrow ends the run, is recorded and earns floor(score / 100) Legacy Points once. At Unrest %d or more every Seal carries a chance of overthrow." % Politics.SAFE_BELOW
			_set_text(_objective_short, "Grow, trade, study and survive. Overthrow awards Legacy Points.")
		return
	var run := controller.get_run()
	_set_text(_objective_short, "")
	if baseline == null or run.is_empty():
		return
	_title.text = "%s · run %d  ·  PRACTICE" % [_name_of_slot(), run.serial]
	if run.status != "active":
		_title.text += "  ·  " + str(ChronicleFeedback.STATUS_LABELS.get(run.status, run.status))
		_objective.text = P15Text.research_end(run.status)
		_set_text(_objective_short, P15Text.research_end(run.status))
		return
	_objective.text = P15Text.research_goal(controller.get_objective())
	_set_text(_objective_short, P15Text.research_short_goal())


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
	for row in P15Text.detail_rows(month):
		_report_row(_timeline_detail, "TimelineDetail_" + row[0], row[1], _tone(row[2]), row[3])
	_make_passive(_timeline_detail)


## P14's report plus the sealed month's research and treasury.
func _fill_report(model: Dictionary) -> void:
	super._fill_report(model)
	var last := _p15c().get_last_research()
	if last.is_empty():
		return
	var card := _report_body.find_child("ReportP13", true, false) as Control
	if card == null:
		return
	var body := _body(card)
	var work: Dictionary = last["research"]["work"]
	var discovery: String = last["research"]["commission"]["id"]
	if int(work["points"]) > 0 or discovery != P15R.NO_DISCOVERY or work["completed"] != P15R.NO_DISCOVERY:
		var parts := PackedStringArray()
		if discovery != P15R.NO_DISCOVERY:
			parts.append("%s commissioned (%d Coin up front)" % [P15R.DISCOVERY_LABELS[discovery], last["research"]["commission"]["upfront"]])
		if int(work["points"]) > 0:
			parts.append("%d research on %s (%d Coin), %d of %d" % [work["points"], P15R.DISCOVERY_LABELS[work["focus"]], work["cost"], work["progress_after"],
				work["work"]])
		if work["completed"] != P15R.NO_DISCOVERY:
			parts.append("%s discovered: %s from next month" % [P15R.DISCOVERY_LABELS[work["completed"]], P15R.KIND_LABELS[work["unlocks"]]])
		_report_row(body, "ReportResearch", RESEARCH, ThemeScript.MUTED, "Research: %s." % "; ".join(parts))
	var t: Dictionary = last["treasury"]
	if int(t["closing"]) < 0 or int(t["opening"]) < 0:
		var text := "Treasury: Coin %d → %d." % [t["opening"], t["closing"]]
		if t["indebted"]:
			text += " In debt %d month%s: +%d unrest pressure%s." % [t["debt_months_after"], "" if int(t["debt_months_after"]) == 1 else "s", t["pressure"],
				(", Legitimacy -%d" % t["erosion"]) if int(t["erosion"]) > 0 else ""]
		else:
			text += " The debt is repaid."
		_report_row(body, "ReportTreasury", "coin", ThemeScript.WARN if t["indebted"] else ThemeScript.MUTED, text)


func _render_debug(baseline: StateScript) -> void:
	super._render_debug(baseline)
	_set_text(_p15_replay_label, _p15_replay_text)
	var lines := PackedStringArray([_save_label.text])
	lines.append("p15 research: " + JSON.stringify(_p15c().get_research_view(), "", true))
	lines.append("p15 treasury: " + JSON.stringify(_p15c().get_treasury_view(), "", true))
	_set_text(_save_label, "\n".join(lines))


func get_p15_replay_result() -> Dictionary:
	return _p15_replay_result


func _on_p15_replay_pressed() -> void:
	_p15_replay_text = "P15 research replay: running"
	_refresh()
	await get_tree().process_frame
	_p15_replay_result = P15Replay.run()
	_p15_replay_text = P15Replay.format_status(_p15_replay_result)
	_refresh()
