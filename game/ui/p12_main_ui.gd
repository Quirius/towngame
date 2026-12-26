extends "res://ui/p11_main_ui.gd"
## P12 balance on the accepted P11 ledger pages (docs/P12_BALANCE.md). The
## look, layout, tabs, Seal, scrolling and every earlier route are P11's; the
## settlements are the P12 slots (P12MonthController) and the pages gain only
## compact P12 parts, each with chips first and the full sentence under
## Details:
##   Overview  a Stores card: per stored resource the stock after this Seal
##             against capacity (bar and chip) and any overflow loss; taxes;
##             the sick and their cover; new homes against the homes wanted.
##             The score card shows the milestone and survival score.
##   People    a Cover the sick card during an epidemic: per role sick and
##             cover with -/+ steps, Cover all sick and Clear.
##   Projects  all five kinds with the tier's exact up-front cost, cost per
##             work unit, work units and growth; stores show their capacity.
##   Economy   the stores after this Seal and the tax breakdown.
## Menus: Home has Normal (P12), Legacy (the P12 profile), Challenges and
## Archive. Challenges lists the P12 Sick harvest first, then every earlier
## challenge (the P11 Legacy challenge opens in the P11 scene). Archive opens
## the P11 Legacy Normal (old rules, its own saves and profile) and the
## earlier Normal settlements. Back from any of them returns here.
const P12Controller := preload("res://app/p12_month_controller.gd")
const P12Slot := preload("res://domain/p12_state.gd")
const P12R := preload("res://domain/p12_rules.gd")
const P12Text := preload("res://ui/p12_feedback.gd")
const P12Replay := preload("res://app/p12_replay_diagnostic.gd")
const P12_SELF_SCENE := "res://ui/p12_main.tscn"
const P11_SCENE := "res://ui/p11_main.tscn"
## [id, title, badge, scene ("" = this scene), slot key, icon, description, one-line summary].
const P12_CHALLENGES := [
	["harvest", "Sick harvest", "P12 · ECONOMY", "", "harvest", "epidemic",
		"October 1253. An extreme epidemic keeps 3 in 10 adults sick until December and winter is coming. Keep food and heating fully met for three months and close December with at least 55 Food. Practice only: no Legacy Points.",
		"October 1253: cover the sick, feed the town through December."],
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
const P12_ARCHIVE := [
	["p11", "Legacy Normal", "P11 · OLD RULES", P11_SCENE, "normal",
		"Your P11 Legacy settlement under its old rules, with its own saves, records and Legacy profile, kept exactly as saved. It never adds to the P12 profile.",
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
const STORE_ICONS := {"food": "food", "stone": "stone", "wood": "wood"}

var _store_card: PanelContainer
var _store_chips: Dictionary = {}
var _store_bars: Dictionary = {}
var _tax_chip: PanelContainer
var _cover_chip: PanelContainer
var _homes_chip: PanelContainer
var _store_line: Label
var _tax_line: Label
var _cover_card: PanelContainer
var _cover_line: Label
var _cover_rows: VBoxContainer
var _cover_ids: Array = []
var _cover_values: Dictionary = {}
var _cover_all_button
var _cover_clear_button
var _eco_store_rows: Dictionary = {}
var _eco_tax_label: Label
var _p12_replay_label: Label
var _p12_replay_text := "P12 balance replay: not run"
var _p12_replay_result: Dictionary = {}


func _init() -> void:
	super()
	save_root = P12Controller.P12_ROOT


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
		get_tree().quit(0 if result.ok and seasonal.ok and political.ok and crises.ok and policies.ok and chronicle.ok and legacy.ok and balance.ok else 1)
		return
	super._ready()


func _self_scene() -> String:
	return P12_SELF_SCENE


func _is_slot_key(key: String) -> bool:
	return P12Slot.P12_SLOTS.has(key)


func _new_legacy_desk(key: String) -> LegacyController:
	return P12Controller.new(key, save_root, storage_io)


func _p12c() -> P12Controller:
	return _scenario as P12Controller


func _name_of_slot() -> String:
	return P12Slot.P12_SLOTS[_p12c().get_p12_key()]


# --- Menus ------------------------------------------------------------------------

func _build_home() -> Control:
	var view := _vbox(10, "HomeView")
	var grid := _grid("HomeGrid", NARROW_WIDTH)
	grid.add_child(_menu_card("Home_normal", "Normal", "YOUR SETTLEMENT", "Endless and scored by milestones and years; an overthrow earns Legacy Points.",
		"Endless from March 1250 under the P12 rules: finite stores, rising building costs, taxes earned by work and harder crises over the years. Milestones and survived years score; when you are overthrown, floor(score / 100) Legacy Points are earned once in your P12 profile.",
		_choose.bind("normal"), "primary", "home"))
	var legacy := _menu_card("Home_legacy", "Legacy", "TALENTS", "Four permanent talents, bought between settlements.",
		"Spend P12 Legacy Points between settlements on four permanent talents. The P11 profile stays with the P11 settlement in the Archive.",
		_show_legacy.bind("normal"), "normal", "crown")
	grid.add_child(legacy)
	grid.add_child(_menu_card("Home_challenges", "Challenges", "%d CHALLENGES" % P12_CHALLENGES.size(), "Every challenge in one list.",
		"Every challenge in one list, from the P12 Sick harvest to Construction.", _show_view.bind(CHALLENGES), "normal", "warn"))
	grid.add_child(_menu_card("Home_archive", "Archive", "EARLIER SETTLEMENTS", "Earlier Normal settlements, kept as saved.",
		"Earlier Normal settlements under their own rules, each kept exactly as saved, from P11 Legacy Normal back to the first sandbox.",
		_show_view.bind(ARCHIVE), "normal", "book"))
	view.add_child(grid)
	_home_legacy = _label("", "ChipLabel", "HomeLegacy", true)
	legacy.find_child("Home_legacy_summary", true, false).get_parent().add_child(_home_legacy)
	return view


func _build_challenges() -> Control:
	var view := _vbox(10, "ChallengesView")
	var grid := _grid("ChallengeGrid", NARROW_WIDTH)
	for entry in P12_CHALLENGES:
		var handler: Callable = _open_elsewhere.bind(entry[3], entry[4], CHALLENGES)
		if (entry[3] as String).is_empty():
			handler = _choose.bind(entry[4])
		grid.add_child(_menu_card("Challenge_" + entry[0], entry[1], entry[2], entry[7], entry[6], handler, "normal", entry[5]))
	view.add_child(grid)
	return view


func _build_archive() -> Control:
	var view := _vbox(10, "ArchiveView")
	var grid := _grid("ArchiveGrid", NARROW_WIDTH)
	for entry in P12_ARCHIVE:
		grid.add_child(_menu_card("Archive_" + entry[0], entry[1], entry[2], entry[6], entry[5], _open_elsewhere.bind(entry[3], entry[4], ARCHIVE),
			"normal", "home"))
	view.add_child(grid)
	return view


# --- Building -----------------------------------------------------------------------

func _build() -> void:
	super._build()
	var rule := _chronicle_page.find_child("ChronicleRule", true, false) as Label
	if rule != null:
		rule.text = P12Text.rule_line()


func _build_overview() -> Control:
	var page := super._build_overview()
	_store_card = _card("", "StoreCard")
	var body := _body(_store_card)
	var head := _hbox(10)
	head.add_child(_icon("home", ThemeScript.ACCENT, 26))
	head.add_child(_label("Stores, taxes and labor", "SectionLabel", "StoreTitle", true))
	head.add_child(_spacer())
	head.add_child(_details_button("store"))
	body.add_child(head)
	var chips := _flow("StoreChips")
	for r in P12R.STORED:
		var box := _vbox(2, "StoreBox_" + r)
		var chip := _chip("StoreChip_" + r, STORE_ICONS[r], ThemeScript.RESOURCE_COLORS[r])
		box.add_child(chip)
		var bar := SegmentBarScript.new()
		bar.name = "StoreBar_" + r
		bar.ui_scale = _ui_scale
		bar.custom_minimum_size = Vector2(_px(120), _px(8))
		box.add_child(bar)
		chips.add_child(box)
		_store_chips[r] = chip
		_store_bars[r] = bar
	_tax_chip = _chip("StoreTaxChip", "coin", ThemeScript.RESOURCE_COLORS["coin"])
	_cover_chip = _chip("StoreCoverChip", "epidemic", ThemeScript.WARN)
	_homes_chip = _chip("StoreHomesChip", "home", ThemeScript.TEXT)
	for chip in [_tax_chip, _cover_chip, _homes_chip]:
		chips.add_child(chip)
	body.add_child(chips)
	var more := _details_box("store", body)
	_store_line = _label("", "MutedLabel", "StoreLine", true)
	more.add_child(_store_line)
	_tax_line = _label("", "MutedLabel", "StoreTaxLine", true)
	more.add_child(_tax_line)
	page.add_child(_store_card)
	page.move_child(_store_card, _legacy_card.get_index() + 1)
	return page


func _build_people() -> Control:
	var page := super._build_people()
	_cover_card = _card("Cover the sick", "CoverCard", "epidemic", ThemeScript.WARN)
	var body := _body(_cover_card)
	_cover_line = _label("", "MutedLabel", "CoverLine", true)
	body.add_child(_cover_line)
	_cover_rows = _vbox(6, "CoverRows")
	body.add_child(_cover_rows)
	var actions := _flow("CoverActions")
	_cover_all_button = _button("Cover all sick", "CoverAll", _on_cover_all, "primary", "check")
	actions.add_child(_cover_all_button)
	_cover_clear_button = _button("Clear cover", "CoverClear", _on_cover_clear, "quiet", "cross")
	actions.add_child(_cover_clear_button)
	body.add_child(actions)
	page.add_child(_cover_card)
	page.move_child(_cover_card, 0)
	_cover_card.visible = false
	return page


func _build_economy() -> Control:
	var page := super._build_economy()
	var card := _card("Stores after this Seal", "EcoStoreCard", "home")
	var body := _body(card)
	for r in P12R.STORED:
		var row := _hbox(8, "EcoStoreRow_" + r)
		row.add_child(_icon(STORE_ICONS[r], ThemeScript.RESOURCE_COLORS[r], 24))
		var label := _label("", "ValueLabel", "EcoStore_" + r, true)
		label.custom_minimum_size.x = _px(220)
		row.add_child(label)
		var bar := SegmentBarScript.new()
		bar.name = "EcoStoreBar_" + r
		bar.ui_scale = _ui_scale
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.custom_minimum_size = Vector2(_px(60), _px(10))
		row.add_child(bar)
		body.add_child(row)
		_eco_store_rows[r] = {"label": label, "bar": bar}
	_eco_tax_label = _label("", "MutedLabel", "EcoTax", true)
	body.add_child(_eco_tax_label)
	page.add_child(card)
	page.move_child(card, 1)
	return page


func _build_projects() -> Control:
	var page := super._build_projects()
	var catalogue := page.get_node("CatalogueCard") as Control
	var cb := _body(catalogue)
	for kind in ["logging_camp", "granary", "stockyard"]:
		cb.add_child(_build_option(kind))
	var first := cb.get_node("Option_farm").get_index()
	for i in P12R.DISPLAY_KINDS.size():
		cb.move_child(cb.get_node("Option_" + P12R.DISPLAY_KINDS[i]), first + i)
	var buildings := page.find_child("BuildingsCard", true, false) as Control
	var bb := _body(buildings)
	for kind in ["logging_camp", "granary", "stockyard"]:
		var row := _hbox(10, "BuildingRow_" + kind)
		var icon: String = P12R.KIND_ICONS[kind]
		row.add_child(_icon(icon, ThemeScript.RESOURCE_COLORS[icon], 24))
		var value := _label("", "ValueLabel", "Building_" + kind, true)
		row.add_child(value)
		bb.add_child(row)
		_building_labels[kind] = value
	bb.move_child(_capacity_note, bb.get_child_count() - 1)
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
	var icon: String = P12R.KIND_ICONS[kind]
	head.add_child(_icon(icon, ThemeScript.RESOURCE_COLORS[icon], 26))
	head.add_child(_label(P12R.KIND_LABELS[kind], "ValueLabel", "OptionName_" + kind))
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
	ui["plan"] = _button("Plan " + str(P12R.KIND_LABELS[kind]), "Plan_" + kind, _on_plan_pressed.bind(kind), "primary", "ap")
	row.add_child(ui["plan"])
	box.add_child(row)
	ui["reason"] = _label("", "WarnLabel", "OptionReason_" + kind, true)
	box.add_child(ui["reason"])
	_option_ui[kind] = ui
	return panel


func _build_debug() -> Control:
	var page := super._build_debug()
	var card := _card("P12 balance replay", "P12ReplayCard")
	var body := _body(card)
	var row := _hbox(10)
	row.add_child(_button("Run P12 replay", "P12ReplayRun", _on_p12_replay_pressed, "normal"))
	_p12_replay_label = _label(_p12_replay_text, "DebugLabel", "P12ReplayStatus", true)
	_p12_replay_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_p12_replay_label)
	body.add_child(row)
	body.add_child(_label("In-memory P12 replay: %d months of P12 Normal played by the adaptive strategy and the Sick harvest route, run twice; it never opens a save." % P12Replay.ADAPTIVE_MONTHS,
		"DebugLabel", "P12ReplayNote", true))
	page.add_child(card)
	page.move_child(card, mini(6, page.get_child_count() - 1))
	return page


# --- Rendering --------------------------------------------------------------------

func _render_overview(ov: Dictionary, baseline: StateScript, planning: bool, projects: Array[Dictionary], ap: Dictionary, pending: Dictionary) -> void:
	super._render_overview(ov, baseline, planning, projects, ap, pending)
	_render_store_card(ov)


func _render_store_card(ov: Dictionary) -> void:
	var controller := _p12c()
	var storage := controller.get_storage()
	_store_card.visible = not storage.is_empty() and not controller.is_terminal() and ov.has("stocks")
	if not _store_card.visible:
		return
	for r in P12R.STORED:
		var entry: Dictionary = storage[r]
		var lost: int = entry.get("lost", 0)
		_set_chip(_store_chips[r], STORE_ICONS[r], ThemeScript.RESOURCE_COLORS[r], P12Text.storage_chip(r, entry),
			"ChipWarnLabel" if lost > 0 else "ChipLabel")
		var closing: int = entry.get("closing", entry["stock"])
		var capacity: int = entry["capacity"]
		_store_bars[r].set_segments([[mini(closing, capacity), ThemeScript.RESOURCE_COLORS[r]], [lost, ThemeScript.LOSS]], maxi(1, capacity + lost))
	var tax := controller.get_tax_view()
	_set_chip(_tax_chip, "coin", ThemeScript.RESOURCE_COLORS["coin"], P12Text.tax_chip(tax), "ChipGainLabel" if not tax.is_empty() and int(tax["income"]) > 0 else "ChipLabel")
	var cover := controller.get_cover_view()
	var uncovered := 0
	for role in cover.get("roles", []):
		uncovered += int(role["sick"]) - int(role["applied"])
	_set_chip(_cover_chip, "epidemic", ThemeScript.WARN, P12Text.cover_chip(cover), "ChipWarnLabel" if uncovered > 0 else "ChipLabel")
	var housing: Dictionary = ov.get("housing", {})
	var homes := ""
	if int(housing.get("desired", 0)) > 0:
		homes = "Homes +%d of %d wanted" % [housing["built"], housing["desired"]]
	_set_chip(_homes_chip, "home", ThemeScript.TEXT, homes, "ChipWarnLabel" if int(housing.get("built", 0)) < int(housing.get("desired", 0)) else "ChipLabel")
	_set_text(_store_line, P12Text.storage_line(storage))
	_set_text(_tax_line, P12Text.tax_line(tax))


func _render_people(ov: Dictionary, baseline: StateScript, planning: bool, wf: Dictionary, projects: Array[Dictionary], pending: Dictionary) -> void:
	super._render_people(ov, baseline, planning, wf, projects, pending)
	if _cover_card == null or _scenario == null:
		return
	var view := _p12c().get_cover_view()
	_cover_card.visible = not view.is_empty() and int(view["sick"]) > 0
	if not _cover_card.visible:
		return
	_set_text(_cover_line, P12Text.cover_line(view))
	var ids := []
	for role in view["roles"]:
		if int(role["planned"]) > 0:
			ids.append(role["id"])
	if ids != _cover_ids:
		_rebuild_cover_rows(view, ids)
	var editable := _can_edit()
	_cover_values.clear()
	var requested := 0
	for role in view["roles"]:
		var id: String = role["id"]
		_cover_values[id] = role
		requested += int(role["requested"])
		var row := _cover_rows.get_node_or_null("CoverRow_" + id)
		if row == null:
			continue
		var text := "%s: %d of %d sick · cover %d" % [role["label"], role["sick"], role["planned"], role["applied"]]
		if int(role["requested"]) > int(role["applied"]):
			text += " (%d asked)" % role["requested"]
		_set_text(row.get_node("CoverText_" + id) as Label, text)
		var less = row.get_node("CoverLess_" + id)
		var more = row.get_node("CoverMore_" + id)
		less.disabled = not editable or int(role["requested"]) <= 0
		more.disabled = not editable or int(role["requested"]) >= int(role["planned"])
	_cover_all_button.disabled = not editable
	_cover_clear_button.disabled = not editable or requested == 0


func _rebuild_cover_rows(view: Dictionary, ids: Array) -> void:
	for child in _cover_rows.get_children():
		_cover_rows.remove_child(child)
		child.queue_free()
	for role in view["roles"]:
		var id: String = role["id"]
		if not ids.has(id):
			continue
		var row := _hbox(8, "CoverRow_" + id)
		var icon: String = id if P12R.JOB_IDS.has(id) else "build"
		row.add_child(_icon(icon, ThemeScript.RESOURCE_COLORS.get(icon, ThemeScript.ACCENT), 22))
		var text := _label("", "ValueLabel", "CoverText_" + id, true)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		row.add_child(_button("", "CoverLess_" + id, _on_cover_step.bind(id, -1), "normal", "down"))
		row.add_child(_button("", "CoverMore_" + id, _on_cover_step.bind(id, 1), "normal", "up"))
		_cover_rows.add_child(row)
	_cover_ids = ids.duplicate()
	_make_passive(_cover_rows)


func _on_cover_step(id: String, delta: int) -> void:
	if not _can_edit() or not _cover_values.has(id):
		return
	_end_edit(true)
	var role: Dictionary = _cover_values[id]
	_p12c().set_cover(id, clampi(int(role["requested"]) + delta, 0, int(role["planned"])))
	_refresh()


func _on_cover_all() -> void:
	if not _can_edit():
		return
	_end_edit(true)
	_p12c().cover_all_sick()
	_refresh()


func _on_cover_clear() -> void:
	if not _can_edit():
		return
	_end_edit(true)
	_p12c().clear_cover()
	_refresh()


func _render_economy(ov: Dictionary, baseline: StateScript) -> void:
	super._render_economy(ov, baseline)
	if _eco_tax_label == null or _scenario == null:
		return
	var storage := _p12c().get_storage()
	for r in P12R.STORED:
		var ui: Dictionary = _eco_store_rows[r]
		if not storage.has(r):
			_set_text(ui["label"], "-")
			ui["bar"].set_segments([])
			continue
		var entry: Dictionary = storage[r]
		var closing: int = entry.get("closing", entry["stock"])
		var lost: int = entry.get("lost", 0)
		var text := "%s %d of %d" % [P12Text.RESOURCE_NAMES[r], closing, entry["capacity"]]
		if lost > 0:
			text += " · %d lost at closing" % lost
		if int(entry.get("next", entry["capacity"])) != int(entry["capacity"]):
			text += " · room %d next month" % entry["next"]
		_set_text(ui["label"], text)
		_set_variation(ui["label"], "WarnLabel" if lost > 0 else "ValueLabel")
		ui["bar"].set_segments([[mini(closing, int(entry["capacity"])), ThemeScript.RESOURCE_COLORS[r]], [lost, ThemeScript.LOSS]],
			maxi(1, int(entry["capacity"]) + lost))
		if lost > 0 and _eco_ui.has(r):
			_set_text(_eco_ui[r]["close"], "%d (−%d)" % [closing, lost])
	_set_text(_eco_tax_label, P12Text.tax_line(_p12c().get_tax_view()))


func _render_projects(ov: Dictionary, baseline: StateScript, planning: bool, projects: Array[Dictionary], ap: Dictionary, wf: Dictionary, pending: Dictionary) -> void:
	super._render_projects(ov, baseline, planning, projects, ap, wf, pending)
	if baseline == null:
		return
	var inputs: Dictionary = baseline.fixture_inputs
	for kind in P12R.DISPLAY_KINDS:
		if not _building_labels.has(kind):
			continue
		var count: int = baseline.buildings[kind]
		var spec: Dictionary = inputs["project_kinds"][kind]
		var text := ""
		if P12R.is_storage(kind):
			var parts := PackedStringArray()
			for r in P12R.STORED:
				if int(spec["storage_bonus"][r]) > 0:
					parts.append("+%d %s" % [count * int(spec["storage_bonus"][r]), r])
			text = "%s: %d built, %s storage" % [P12R.KIND_PLURALS[kind], count, " and ".join(parts)]
		else:
			text = "%s: %d built, +%d %s job places" % [P12R.KIND_PLURALS[kind], count, count * int(spec["capacity_bonus"]),
				str(P12R.JOB_LABELS[spec["job"]]).to_lower()]
		_set_text(_building_labels[kind], text)
	var storage := P12R.storage_capacity(inputs, baseline.buildings)
	_set_text(_capacity_note, _capacity_note.text + ". Storage: Food %d, Stone %d, Wood %d" % [storage["food"], storage["stone"], storage["wood"]])


func _render_options(options: Array[Dictionary], pending: Dictionary, baseline: StateScript, editable: bool) -> void:
	for o in options:
		var kind: String = o["kind"]
		if not _option_ui.has(kind):
			continue
		var ui: Dictionary = _option_ui[kind]
		_set_text(ui["bonus"], P12Text.kind_bonus(o))
		_show_chips(ui["upfront"], o["upfront_cost"])
		_show_chips(ui["unit"], o["unit_cost"])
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


func _render_new_card(pending: Dictionary, view: Dictionary, baseline: StateScript, wf: Dictionary, editable: bool) -> void:
	_new_card.visible = not pending.is_empty()
	if pending.is_empty():
		return
	var ui: Dictionary = _project_ui[NEW_KEY]
	var spec: Dictionary = baseline.fixture_inputs["project_kinds"][pending["kind"]]
	var icon: String = P12R.KIND_ICONS[pending["kind"]]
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
	_render_work(ui, view, spec)
	_render_note(ui, NEW_KEY)


func _render_project_card(p: Dictionary, wf: Dictionary, baseline: StateScript, editable: bool) -> void:
	var key: String = p["id"]
	if not _project_ui.has(key):
		return
	var ui: Dictionary = _project_ui[key]
	var spec: Dictionary = baseline.fixture_inputs["project_kinds"][p["kind"]]
	var icon: String = P12R.KIND_ICONS[p["kind"]]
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
	_render_work(ui, view, spec)
	_render_note(ui, key)


## The P4 work line with the P12 completion bonus (job places or storage).
func _render_work(ui: Dictionary, view: Dictionary, spec: Dictionary) -> void:
	var bonus := ""
	if spec["job"] == P12R.NO_JOB:
		var parts := PackedStringArray()
		for r in P12R.STORED:
			if int(spec["storage_bonus"][r]) > 0:
				parts.append("+%d %s" % [spec["storage_bonus"][r], r])
		bonus = " and ".join(parts) + " storage"
	else:
		bonus = "+%d %s job places" % [spec["capacity_bonus"], str(P12R.JOB_LABELS[spec["job"]]).to_lower()]
	_set_text(ui["bonus"], "When finished: " + bonus)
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
		P12R.STATUS_CANCELLED:
			text = "Removed at Seal and its progress is lost. Materials already spent are not returned."
			variation = "LossLabel"
		P12R.STATUS_PAUSED:
			text = "No workers yet: it starts at Seal but no work is done this month." if view["new"] else "Paused: no workers this month. Progress is kept."
		P12R.STATUS_STALLED:
			text = "%s wait: not enough %s for any work this month." % [_plural(workers, "worker"), " or ".join(limited)] if not limited.is_empty() \
				else "No work this month: its workers are sick (cover them on People)."
			variation = "WarnLabel"
		P12R.STATUS_COMPLETED:
			text = "Finishes this month. %s free again next month." % _plural(workers, "worker")
			variation = "GainLabel"
			_set_text(ui["bonus"], "%s from next month" % bonus)
		P12R.STATUS_BLOCKED:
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


## P4's last-month project sentences with the P12 completion bonus.
func _project_outcomes(summary: Dictionary) -> PackedStringArray:
	var parts := PackedStringArray()
	var c: Dictionary = summary["commission"]
	if not c.is_empty():
		if c["status"] == P12R.STATUS_BLOCKED:
			parts.append("%s could not start (not enough %s): nothing was charged and the action point was not used." % [c["label"], " or ".join(PackedStringArray(c["blocked_by"]))])
		elif c["status"] == P12R.STATUS_COMPLETED:
			parts.append("%s started and finished; the action point was used." % c["label"])
		else:
			parts.append("%s started; the action point was used." % c["label"])
	for v in summary["projects"]:
		if v["status"] == P12R.STATUS_COMPLETED:
			var bonus := ""
			if v.get("storage", false):
				var bits := PackedStringArray()
				for r in P12R.STORED:
					if int(v["storage_bonus"][r]) > 0:
						bits.append("+%d %s" % [v["storage_bonus"][r], r])
				bonus = " and ".join(bits) + " storage"
			else:
				bonus = "+%d %s job places" % [v["capacity_bonus"]["places"], str(P12R.JOB_LABELS[v["capacity_bonus"]["job"]]).to_lower()]
			parts.append("%s finished: %s." % [v["label"], bonus])
		elif v["status"] == P12R.STATUS_CANCELLED:
			parts.append("%s was cancelled." % v["label"])
	return parts


func _alloc_limits(key: String, wf: Dictionary, baseline: StateScript) -> Dictionary:
	var lim := super._alloc_limits(key, wf, baseline)
	if lim.is_empty() or baseline == null or not key.begins_with(RulesScript.PROJECT_PREFIX):
		return lim
	for p in baseline.projects:
		if p["id"] == key:
			lim["label"] = P12R.project_label(p["kind"], key)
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
		_alloc_notice["plan_" + kind] = "%s cannot be planned this month." % P12R.KIND_LABELS.get(kind, kind)
	_refresh()


func _render_score_card() -> void:
	var controller := _p12c()
	var run := controller.get_run()
	_score_card.visible = not run.is_empty()
	if run.is_empty():
		return
	var ended := controller.is_terminal()
	var practice := controller.is_practice()
	_set_text(_score_title, ("Final score %s" if ended else "Score %s") % ChronicleFeedback.number(run.total)
		+ "  ·  %s run %d" % [_name_of_slot(), run.serial] + ("" if practice else "  ·  %s if it ended now" % LegacyFeedback.lp(Legacy.award_lp(run.total))))
	var view := controller.get_score_view()
	var estimate := controller.get_score_estimate()
	var line := P12Text.estimate_line(estimate, view) if not ended else ""
	_set_text(_score_line, line)
	_score_line.visible = not line.is_empty()
	var text := P12Text.last_line(controller.get_last_row())
	_set_text(_score_last, text)
	_score_last.visible = not text.is_empty()
	if ended or estimate.is_empty():
		_score_chip.visible = false
		return
	var points: int = estimate["points"]
	_set_chip(_score_chip, _delta_icon(points), _delta_color(points), P12Text.chip_text(estimate, view), _chip_tone(points))


func _render_legacy_card() -> void:
	if _p12c().is_practice():
		_legacy_card.visible = false
		return
	super._render_legacy_card()


func _render_policy_card() -> void:
	super._render_policy_card()
	if _grievance_chip == null or _scenario == null or _scenario.is_terminal() or not _policy_card.visible:
		return
	var tax := _p12c().get_tax_view()
	if tax.is_empty() or int(tax["burden"]) == 0:
		return
	var grievance: int = _policy().get_policy_forecast().get("grievance", 0)
	_set_chip(_grievance_chip, "warn", ThemeScript.WARN, "Tax burden +%d%s" % [tax["burden"], (" · grievance +%d" % grievance) if grievance > 0 else ""],
		"ChipWarnLabel")


func _render_run_end() -> void:
	super._render_run_end()
	var controller := _p12c()
	if not controller.is_terminal() or not controller.is_practice():
		return
	var run := controller.get_run()
	_set_text(_end_title, "%s · %s" % [_name_of_slot(), ChronicleFeedback.STATUS_LABELS.get(run.status, run.status)])
	_set_text(_end_reason, P12Text.harvest_end(run.status))
	_set_text(_end_record, "Practice only: no record and no Legacy Points.")
	_set_variation(_end_record, "ValueLabel")
	_retry_record_button.visible = false
	_set_button_text(_new_run_button, "Try again")


func _ask_new_run() -> void:
	if _scenario != null and _p12c().is_practice() and _scenario.is_terminal() and _scenario.get_phase() == ControllerScript.Phase.READY \
			and not _overlay.visible and not _report_open():
		var controller := _p12c()
		_ask("Start Sick harvest again from October 1253? Practice only: nothing is recorded.", "Try again",
			_new_run.bind(controller, controller.get_seal_token(), false))
		return
	super._ask_new_run()


func _ask_restart() -> void:
	if _scenario == null or _scenario.get_phase() != ControllerScript.Phase.READY or _overlay.visible or _report_open():
		return
	var controller := _p12c()
	if controller.is_practice():
		_ask("Restart Sick harvest from October 1253? This attempt is discarded. Practice only: your Normal settlement and Legacy are not touched.",
			"Restart challenge", _restart_challenge.bind(controller, controller.get_seal_token()))
		return
	super._ask_restart()


func _render_chronicle_objective(baseline: StateScript) -> void:
	var controller := _p12c()
	if not controller.is_practice():
		super._render_chronicle_objective(baseline)
		var run := controller.get_run()
		if baseline != null and not run.is_empty() and run.status == "active":
			_objective.text = "Endless P12 run: finite stores, rising building costs, taxes earned by work and crises that grow harder over the years. Milestones and survived years score; an overthrow ends the run, is recorded and earns floor(score / 100) Legacy Points once. At Unrest %d or more every Seal carries a chance of overthrow." % Politics.SAFE_BELOW
			_set_text(_objective_short, "Grow, store and survive. Overthrow awards Legacy Points.")
		return
	var run := controller.get_run()
	_set_text(_objective_short, "")
	if baseline == null or run.is_empty():
		return
	_title.text = "%s · run %d  ·  PRACTICE" % [_name_of_slot(), run.serial]
	if run.status != "active":
		_title.text += "  ·  " + str(ChronicleFeedback.STATUS_LABELS.get(run.status, run.status))
		_objective.text = P12Text.harvest_end(run.status)
		_set_text(_objective_short, P12Text.harvest_end(run.status))
		return
	_objective.text = P12Text.harvest_goal(controller.get_objective())
	_set_text(_objective_short, P12Text.harvest_short())


func _render_chronicle() -> void:
	super._render_chronicle()
	var title := _history_card.find_child("ChronicleRecordsTitle", true, false) as Label
	if title != null and _scenario != null:
		_set_text(title, "Practice: no records" if _p12c().is_practice() else "Normal run records")
	if _scenario != null and _p12c().is_practice():
		_history_card.visible = false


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
	for row in P12Text.detail_rows(month):
		_report_row(_timeline_detail, "TimelineDetail_" + row[0], row[1], _tone(row[2]), row[3])
	_make_passive(_timeline_detail)


## The score row of the popup is the P12 score; then stores, taxes and cover.
func _fill_report(model: Dictionary) -> void:
	super._fill_report(model)
	var controller := _p12c()
	var last := controller.get_last_row()
	var label := _report_body.find_child("ReportScoreMonth_text", true, false) as Label
	if label != null and not last.is_empty():
		label.text = P12Text.breakdown_line(last)
	var outcome := controller.get_last_outcome()
	if outcome.is_empty():
		return
	var record: Dictionary = outcome["record"]
	var card := _report_card("Stores, taxes and labor", "ReportP12", "home")
	_report_body.move_child(card, mini(2, _report_body.get_child_count() - 1))
	for r in P12R.STORED:
		var s: Dictionary = record["storage"][r]
		var lost: int = s["lost"]
		_report_row(_body(card), "ReportStore_" + r, STORE_ICONS[r], ThemeScript.WARN if lost > 0 else ThemeScript.MUTED,
			"%s %d of %d stored%s." % [P12Text.RESOURCE_NAMES[r], record["ledger"][r]["closing"], s["capacity"],
				(", %d lost to full stores" % lost) if lost > 0 else ""])
	var tax: Dictionary = record["tax"]
	_report_row(_body(card), "ReportTax", "coin", ThemeScript.GAIN, "Taxes +%d Coin from %d working and %d not working adults; %d sick paid nothing." % [
		tax["income"], tax["working"], tax["resting"], tax["sick"]])
	var cover: Dictionary = record["cover"]
	if int(record["workforce"]["sick"]) > 0:
		_report_row(_body(card), "ReportCover", "epidemic", ThemeScript.WARN, "%d sick; %d covered by healthy free adults." % [
			record["workforce"]["sick"], cover["applied"]])


func _render_debug(baseline: StateScript) -> void:
	super._render_debug(baseline)
	_set_text(_p12_replay_label, _p12_replay_text)
	var controller := _p12c()
	var lines := PackedStringArray([_save_label.text])
	lines.append("p12: slot %s, storage %s" % [controller.get_p12_key(), JSON.stringify(controller.get_storage(), "", true)])
	lines.append("p12 tax: " + JSON.stringify(controller.get_tax_view(), "", true))
	lines.append("p12 score: " + JSON.stringify(controller.get_score_view(), "", true))
	_set_text(_save_label, "\n".join(lines))


func get_p12_replay_result() -> Dictionary:
	return _p12_replay_result


func _on_p12_replay_pressed() -> void:
	_p12_replay_text = "P12 balance replay: running"
	_refresh()
	await get_tree().process_frame
	_p12_replay_result = P12Replay.run()
	_p12_replay_text = P12Replay.format_status(_p12_replay_result)
	_refresh()
