extends "res://ui/p12_main_ui.gd"
## P13 Regional Market on the accepted P12 ledger pages
## (docs/P13_REGIONAL_MARKET.md). The look, layout, tabs, Seal, scrolling,
## stores, cover, taxes, score and every earlier route are P12's; the
## settlements are the P13 slots (P13MonthController) and the pages gain only
## compact market parts, each with chips first and the full sentence under
## Details:
##   Economy   a Regional Market card: the shared trade capacity and the
##             market's Coin as chips, then one row per good (Food, Wood,
##             Stone) with the order (side arrow, reserve, limit, priority,
##             price), the month's quote and the forecast fill; each row's
##             Details opens its editor (Off / Import / Export, -/+ steps for
##             reserve, limit and price, priority) and the exact sentence.
##   Overview  a trade chip on the Stores card.
##   Projects  the Market as a sixth kind with its tier costs.
##   Report and Chronicle  the month's trade actuals in one line.
## Menus: Home has Normal (P13), Legacy (the P13 profile), Challenges and
## Archive. Challenges lists the P13 Trade challenge first, then the P12 Sick
## harvest (opened in the P12 scene) and every earlier challenge. Archive
## opens P12 Normal first (its own scene, saves and profile), then P11 Legacy
## Normal and the earlier Normal settlements. Back from any of them returns
## here.
const P13Controller := preload("res://app/p13_month_controller.gd")
const P13Slot := preload("res://domain/p13_state.gd")
const P13R := preload("res://domain/p13_rules.gd")
const P13Market := preload("res://domain/p13_market.gd")
const P13Text := preload("res://ui/p13_feedback.gd")
const P13Replay := preload("res://app/p13_replay_diagnostic.gd")
const P13_SELF_SCENE := "res://ui/p13_main.tscn"
const P12_SCENE := "res://ui/p12_main.tscn"
## [id, title, badge, scene ("" = this scene), slot key, icon, description, one-line summary].
const P13_CHALLENGES := [
	["trade", "Trade", "P13 · MARKET", "", "trade", "coin",
		"July 1253. A severe drought keeps only 4 in 10 parts of food work and the stores are full of Wood. Use the Regional Market: import Food so nobody goes hungry and sell at least 16 surplus Wood by the end of August. Practice only: no Legacy Points.",
		"July 1253: import Food, sell 16 surplus Wood."],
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
const P13_ARCHIVE := [
	["p12", "Balanced Normal", "P12 · NO MARKET", P12_SCENE, "normal",
		"Your P12 settlement under the P12 balance rules, without the Regional Market, with its own saves, records and Legacy profile, kept exactly as saved. It never adds to the P13 profile.",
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
const RESERVE_STEP := 5
const LIMIT_STEP := 2
const PRICE_STEP := 1

var _trade_chip: PanelContainer
var _market_card: PanelContainer
var _market_capacity_chip: PanelContainer
var _market_coin_chip: PanelContainer
var _market_line: Label
var _market_rows: Dictionary = {}
var _market_reset_button
var _p13_replay_label: Label
var _p13_replay_text := "P13 market replay: not run"
var _p13_replay_result: Dictionary = {}


func _init() -> void:
	super()
	save_root = P13Controller.P13_ROOT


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
		# The P13 replay is not pinned yet, so only a failure fails the entry.
		get_tree().quit(0 if result.ok and seasonal.ok and political.ok and crises.ok and policies.ok and chronicle.ok and legacy.ok and balance.ok
			and market.complete and market.agree else 1)
		return
	super._ready()


func _self_scene() -> String:
	return P13_SELF_SCENE


func _is_slot_key(key: String) -> bool:
	return P13Slot.P13_SLOTS.has(key)


func _new_legacy_desk(key: String) -> LegacyController:
	return P13Controller.new(key, save_root, storage_io)


func _p13c() -> P13Controller:
	return _scenario as P13Controller


func _name_of_slot() -> String:
	return P13Slot.P13_SLOTS[_p13c().get_p13_key()]


# --- Menus ------------------------------------------------------------------------

func _build_home() -> Control:
	var view := _vbox(10, "HomeView")
	var grid := _grid("HomeGrid", NARROW_WIDTH)
	grid.add_child(_menu_card("Home_normal", "Normal", "YOUR SETTLEMENT", "Endless, with the Regional Market; an overthrow earns Legacy Points.",
		"Endless from March 1250 under the P12 balance rules plus the Regional Market: standing import and export orders, monthly quotes and a shared trade capacity that Markets raise. Milestones and survived years score; when you are overthrown, floor(score / 100) Legacy Points are earned once in your P13 profile.",
		_choose.bind("normal"), "primary", "home"))
	var legacy := _menu_card("Home_legacy", "Legacy", "TALENTS", "Four permanent talents, bought between settlements.",
		"Spend P13 Legacy Points between settlements on four permanent talents. The P12 and P11 profiles stay with their settlements in the Archive.",
		_show_legacy.bind("normal"), "normal", "crown")
	grid.add_child(legacy)
	grid.add_child(_menu_card("Home_challenges", "Challenges", "%d CHALLENGES" % P13_CHALLENGES.size(), "Every challenge in one list.",
		"Every challenge in one list, from the P13 Trade challenge to Construction.", _show_view.bind(CHALLENGES), "normal", "warn"))
	grid.add_child(_menu_card("Home_archive", "Archive", "EARLIER SETTLEMENTS", "Earlier Normal settlements, kept as saved.",
		"Earlier Normal settlements under their own rules, each kept exactly as saved, from P12 Normal back to the first sandbox.",
		_show_view.bind(ARCHIVE), "normal", "book"))
	view.add_child(grid)
	_home_legacy = _label("", "ChipLabel", "HomeLegacy", true)
	legacy.find_child("Home_legacy_summary", true, false).get_parent().add_child(_home_legacy)
	return view


func _build_challenges() -> Control:
	var view := _vbox(10, "ChallengesView")
	var grid := _grid("ChallengeGrid", NARROW_WIDTH)
	for entry in P13_CHALLENGES:
		var handler: Callable = _open_elsewhere.bind(entry[3], entry[4], CHALLENGES)
		if (entry[3] as String).is_empty():
			handler = _choose.bind(entry[4])
		grid.add_child(_menu_card("Challenge_" + entry[0], entry[1], entry[2], entry[7], entry[6], handler, "normal", entry[5]))
	view.add_child(grid)
	return view


func _build_archive() -> Control:
	var view := _vbox(10, "ArchiveView")
	var grid := _grid("ArchiveGrid", NARROW_WIDTH)
	for entry in P13_ARCHIVE:
		grid.add_child(_menu_card("Archive_" + entry[0], entry[1], entry[2], entry[6], entry[5], _open_elsewhere.bind(entry[3], entry[4], ARCHIVE),
			"normal", "home"))
	view.add_child(grid)
	return view


# --- Building -----------------------------------------------------------------------

func _build() -> void:
	super._build()
	var rule := _chronicle_page.find_child("ChronicleRule", true, false) as Label
	if rule != null:
		rule.text = P12Text.rule_line() + " " + P13Text.rule_line()


func _build_overview() -> Control:
	var page := super._build_overview()
	var chips := _store_card.find_child("StoreChips", true, false)
	_trade_chip = _chip("StoreTradeChip", "coin", ThemeScript.RESOURCE_COLORS["coin"])
	if chips != null:
		chips.add_child(_trade_chip)
	return page


func _build_economy() -> Control:
	var page := super._build_economy()
	_market_card = _card("Regional Market", "EcoMarketCard", "coin")
	var body := _body(_market_card)
	var head := _flow("MarketChips")
	_market_capacity_chip = _chip("MarketCapacityChip", "build", ThemeScript.ACCENT)
	head.add_child(_market_capacity_chip)
	_market_coin_chip = _chip("MarketCoinChip", "coin", ThemeScript.RESOURCE_COLORS["coin"])
	head.add_child(_market_coin_chip)
	head.add_child(_details_button("market"))
	body.add_child(head)
	var more := _details_box("market", body)
	_market_line = _label("", "MutedLabel", "MarketLine", true)
	more.add_child(_market_line)
	more.add_child(_label(P13Text.rule_line(), "MutedLabel", "MarketRule", true))
	_market_reset_button = _button("Reset orders", "MarketReset", _on_market_reset, "quiet", "back")
	more.add_child(_market_reset_button)
	for good in P13Text.ROWS:
		body.add_child(_build_market_row(good))
	page.add_child(_market_card)
	page.move_child(_market_card, 1)
	return page


## One compact row per good; its editor and sentence open under Details.
func _build_market_row(good: String) -> Control:
	var panel := PanelContainer.new()
	panel.name = "MarketRow_" + good
	panel.theme_type_variation = "RowPanel"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box := _vbox(4)
	panel.add_child(box)
	var ui := {}
	var head := _hbox(8)
	head.add_child(_icon(good, ThemeScript.RESOURCE_COLORS[good], 24))
	ui["side_icon"] = _icon("cross", ThemeScript.MUTED, 20, "MarketSideIcon_" + good)
	head.add_child(ui["side_icon"])
	ui["order"] = _label("", "ValueLabel", "MarketOrder_" + good, true)
	ui["order"].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(ui["order"])
	head.add_child(_details_button("market_" + good))
	box.add_child(head)
	var line := _flow("MarketLine_" + good)
	ui["quote"] = _label("", "MutedLabel", "MarketQuote_" + good)
	line.add_child(ui["quote"])
	ui["fill"] = _label("", "MutedLabel", "MarketFill_" + good, true)
	line.add_child(ui["fill"])
	box.add_child(line)
	var edit := _details_box("market_" + good, box)
	var sides := _flow("MarketSides_" + good)
	ui["sides"] = {}
	for side in P13Market.SIDES:
		var button = _button(P13Market.SIDE_LABELS[side], "MarketSide_%s_%s" % [good, side], _on_market_set.bind(good, "side", side), "normal",
			P13Text.side_icon(side))
		sides.add_child(button)
		ui["sides"][side] = button
	edit.add_child(sides)
	for field in ["reserve", "limit", "price"]:
		var row := _hbox(8, "MarketField_%s_%s" % [good, field])
		var label := _label("", "ValueLabel", "MarketValue_%s_%s" % [good, field], true)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(label)
		var step: int = RESERVE_STEP if field == "reserve" else (LIMIT_STEP if field == "limit" else PRICE_STEP)
		var less = _button("", "MarketLess_%s_%s" % [good, field], _on_market_step.bind(good, field, -step), "normal", "down")
		var plus = _button("", "MarketMore_%s_%s" % [good, field], _on_market_step.bind(good, field, step), "normal", "up")
		row.add_child(less)
		row.add_child(plus)
		edit.add_child(row)
		ui[field] = {"label": label, "less": less, "more": plus}
	var priorities := _flow("MarketPriorities_" + good)
	ui["prio"] = {}
	for priority in P13Market.PRIORITIES:
		var button = _button(P13Text.PRIORITY_LABELS[priority], "MarketPrio_%s_%s" % [good, priority], _on_market_set.bind(good, "priority", priority),
			"normal")
		priorities.add_child(button)
		ui["prio"][priority] = button
	edit.add_child(priorities)
	ui["detail"] = _label("", "MutedLabel", "MarketDetail_" + good, true)
	edit.add_child(ui["detail"])
	_market_rows[good] = ui
	return panel


func _build_projects() -> Control:
	var page := super._build_projects()
	var catalogue := page.get_node("CatalogueCard") as Control
	var cb := _body(catalogue)
	cb.add_child(_build_option("market"))
	cb.move_child(cb.get_node("Option_market"), cb.get_node("Option_stockyard").get_index() + 1)
	var buildings := page.find_child("BuildingsCard", true, false) as Control
	var bb := _body(buildings)
	var row := _hbox(10, "BuildingRow_market")
	row.add_child(_icon("coin", ThemeScript.RESOURCE_COLORS["coin"], 24))
	var value := _label("", "ValueLabel", "Building_market", true)
	row.add_child(value)
	bb.add_child(row)
	_building_labels["market"] = value
	bb.move_child(_capacity_note, bb.get_child_count() - 1)
	return page


## P12's catalogue entry with the P13 kinds (the Market included).
func _build_option(kind: String) -> Control:
	var panel := PanelContainer.new()
	panel.name = "Option_" + kind
	panel.theme_type_variation = "RowPanel"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box := _vbox(6)
	panel.add_child(box)
	var ui := {}
	var head := _hbox(10)
	var icon: String = P13R.KIND_ICONS[kind]
	head.add_child(_icon(icon, ThemeScript.RESOURCE_COLORS[icon], 26))
	head.add_child(_label(P13R.KIND_LABELS[kind], "ValueLabel", "OptionName_" + kind))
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
	ui["plan"] = _button("Plan " + str(P13R.KIND_LABELS[kind]), "Plan_" + kind, _on_plan_pressed.bind(kind), "primary", "ap")
	row.add_child(ui["plan"])
	box.add_child(row)
	ui["reason"] = _label("", "WarnLabel", "OptionReason_" + kind, true)
	box.add_child(ui["reason"])
	_option_ui[kind] = ui
	return panel


func _build_debug() -> Control:
	var page := super._build_debug()
	var card := _card("P13 market replay", "P13ReplayCard")
	var body := _body(card)
	var row := _hbox(10)
	row.add_child(_button("Run P13 replay", "P13ReplayRun", _on_p13_replay_pressed, "normal"))
	_p13_replay_label = _label(_p13_replay_text, "DebugLabel", "P13ReplayStatus", true)
	_p13_replay_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_p13_replay_label)
	body.add_child(row)
	body.add_child(_label("In-memory P13 replay: %d months of P13 Normal played by the market-aware strategy, the Trade challenge route and a %d-month no-trade identity check against P12, run twice; it never opens a save." % [
		P13Replay.MARKET_MONTHS, P13Replay.IDENTITY_MONTHS], "DebugLabel", "P13ReplayNote", true))
	page.add_child(card)
	page.move_child(card, mini(7, page.get_child_count() - 1))
	return page


# --- Rendering --------------------------------------------------------------------

func _render_store_card(ov: Dictionary) -> void:
	super._render_store_card(ov)
	if not _store_card.visible or _trade_chip == null:
		return
	var view := _p13c().get_market_view()
	_set_chip(_trade_chip, "coin", ThemeScript.RESOURCE_COLORS["coin"], P13Text.capacity_chip(view) + ("  ·  " + P13Text.coin_chip(view)
		if not P13Text.coin_chip(view).is_empty() else ""), "ChipLabel")


func _render_economy(ov: Dictionary, baseline: StateScript) -> void:
	super._render_economy(ov, baseline)
	_render_market()


func _render_market() -> void:
	if _market_card == null or _scenario == null:
		return
	var controller := _p13c()
	var view := controller.get_market_view()
	_market_card.visible = not view.is_empty() and not controller.is_terminal() and not (view["planned"] as Dictionary).is_empty()
	if not _market_card.visible:
		return
	var editable := _can_edit()
	_set_chip(_market_capacity_chip, "build", ThemeScript.ACCENT, P13Text.capacity_chip(view),
		"ChipWarnLabel" if view.get("forecast", false) and int(view["left"]) == 0 and int(view["used"]) > 0 else "ChipLabel")
	var coin := P13Text.coin_chip(view)
	_market_coin_chip.visible = not coin.is_empty()
	if not coin.is_empty():
		var net: int = int(view["earned"]) - int(view["paid"])
		_set_chip(_market_coin_chip, _delta_icon(net), _delta_color(net), coin, _chip_tone(net))
	_set_text(_market_line, P13Text.market_line(view))
	_market_reset_button.disabled = not editable or view["planned"] == view["committed"]
	for good in P13Text.ROWS:
		var ui: Dictionary = _market_rows[good]
		var order: Dictionary = view["planned"][good]
		var quote: Dictionary = view["quotes"][good]
		var side: String = order["side"]
		ui["side_icon"].set_icon(P13Text.side_icon(side), ThemeScript.GAIN if side == "import" else (ThemeScript.ACCENT if side == "export" else ThemeScript.MUTED))
		_set_text(ui["order"], "%s: %s" % [P13Text.RESOURCE_NAMES[good], P13Text.order_text(order)])
		_set_text(ui["quote"], "%s · %s" % [P13Text.quote_text(quote), "can buy %d, sell %d" % [quote["supply"], quote["demand"]]])
		var entry: Dictionary = view["entries"][good] if view.get("forecast", false) else {}
		_set_text(ui["fill"], P13Text.fill_text(entry) if not entry.is_empty() else "")
		_set_variation(ui["fill"], "WarnLabel" if not entry.is_empty() and int(entry["short"]) > 0 and entry["side"] == "import" else "MutedLabel")
		_set_text(ui["detail"], P13Text.detail_text(entry, quote) if not entry.is_empty() else "")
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
					text = "Keep %d %s" % [value, str(P13Text.RESOURCE_NAMES[good]).to_lower()]
				"limit":
					text = "Up to %d a month" % value
				"price":
					text = ("Any price" if value == 0 else ("Pay at most %s" if side == "import" else "Sell for at least %s") % P13Text.price(value))
			_set_text(ui[field]["label"], text)
			var top: int = P13Market.RESERVE_MAX if field == "reserve" else (P13Market.LIMIT_MAX if field == "limit" else P13Market.PRICE_MAX)
			ui[field]["less"].disabled = not editable or side == "off" or value <= 0
			ui[field]["more"].disabled = not editable or side == "off" or value >= top


func _on_market_set(good: String, field: String, value: Variant) -> void:
	if not _can_edit():
		return
	_end_edit(true)
	_p13c().set_order(good, field, value)
	_refresh()


func _on_market_step(good: String, field: String, delta: int) -> void:
	if not _can_edit():
		return
	_end_edit(true)
	var orders := _p13c().get_orders()
	if not orders.has(good):
		return
	var top: int = P13Market.RESERVE_MAX if field == "reserve" else (P13Market.LIMIT_MAX if field == "limit" else P13Market.PRICE_MAX)
	_p13c().set_order(good, field, clampi(int(orders[good][field]) + delta, 0, top))
	_refresh()


func _on_market_reset() -> void:
	if not _can_edit():
		return
	_end_edit(true)
	_p13c().reset_orders()
	_refresh()


func _render_projects(ov: Dictionary, baseline: StateScript, planning: bool, projects: Array[Dictionary], ap: Dictionary, wf: Dictionary, pending: Dictionary) -> void:
	super._render_projects(ov, baseline, planning, projects, ap, wf, pending)
	if baseline == null or not _building_labels.has("market"):
		return
	var b: Variant = baseline
	var count: int = b.buildings.get("market", 0)
	_set_text(_building_labels["market"], "%s: %d built, %d trade capacity" % [P13R.KIND_PLURALS["market"], count, P13R.trade_capacity(b.fixture_inputs, b.buildings)])
	_set_text(_capacity_note, _capacity_note.text + ". Trade capacity %d" % P13R.trade_capacity(b.fixture_inputs, b.buildings))


func _render_options(options: Array[Dictionary], pending: Dictionary, baseline: StateScript, editable: bool) -> void:
	for o in options:
		var kind: String = o["kind"]
		if not _option_ui.has(kind):
			continue
		var ui: Dictionary = _option_ui[kind]
		_set_text(ui["bonus"], P13Text.kind_bonus(o))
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
	var icon: String = P13R.KIND_ICONS[pending["kind"]]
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
	var icon: String = P13R.KIND_ICONS[p["kind"]]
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


static func _is_market_spec(spec: Dictionary) -> bool:
	if spec["job"] != P13R.NO_JOB:
		return false
	for r in P13R.STORED:
		if int(spec["storage_bonus"][r]) > 0:
			return false
	return true


## P12's work line; a Market's completion bonus is trade capacity.
func _render_work(ui: Dictionary, view: Dictionary, spec: Dictionary) -> void:
	super._render_work(ui, view, spec)
	if not _is_market_spec(spec) or _controller == null or _controller.get_baseline() == null:
		return
	var baseline: Variant = _controller.get_baseline()
	var bonus := "+%d trade capacity" % int(baseline.fixture_inputs["market"]["capacity_bonus"])
	var done: bool = not view.is_empty() and view["status"] == P13R.STATUS_COMPLETED
	_set_text(ui["bonus"], ("%s from next month" % bonus) if done else "When finished: " + bonus)


## P12's last-month project sentences with the Market's bonus.
func _project_outcomes(summary: Dictionary) -> PackedStringArray:
	var parts := PackedStringArray()
	var c: Dictionary = summary["commission"]
	if not c.is_empty():
		if c["status"] == P13R.STATUS_BLOCKED:
			parts.append("%s could not start (not enough %s): nothing was charged and the action point was not used." % [c["label"], " or ".join(PackedStringArray(c["blocked_by"]))])
		elif c["status"] == P13R.STATUS_COMPLETED:
			parts.append("%s started and finished; the action point was used." % c["label"])
		else:
			parts.append("%s started; the action point was used." % c["label"])
	for v in summary["projects"]:
		if v["status"] == P13R.STATUS_COMPLETED:
			var bonus := ""
			if v.get("market", false):
				bonus = "+%d trade capacity" % v["trade_bonus"]
			elif v.get("storage", false):
				var bits := PackedStringArray()
				for r in P13R.STORED:
					if int(v["storage_bonus"][r]) > 0:
						bits.append("+%d %s" % [v["storage_bonus"][r], r])
				bonus = " and ".join(bits) + " storage"
			else:
				bonus = "+%d %s job places" % [v["capacity_bonus"]["places"], str(P13R.JOB_LABELS[v["capacity_bonus"]["job"]]).to_lower()]
			parts.append("%s finished: %s." % [v["label"], bonus])
		elif v["status"] == P13R.STATUS_CANCELLED:
			parts.append("%s was cancelled." % v["label"])
	return parts


func _alloc_limits(key: String, wf: Dictionary, baseline: StateScript) -> Dictionary:
	var lim := super._alloc_limits(key, wf, baseline)
	if lim.is_empty() or baseline == null or not key.begins_with(RulesScript.PROJECT_PREFIX):
		return lim
	for p in baseline.projects:
		if p["id"] == key:
			lim["label"] = P13R.project_label(p["kind"], key)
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
		_alloc_notice["plan_" + kind] = "%s cannot be planned this month." % P13R.KIND_LABELS.get(kind, kind)
	_refresh()


func _render_run_end() -> void:
	super._render_run_end()
	var controller := _p13c()
	if not controller.is_terminal() or not controller.is_practice():
		return
	_set_text(_end_reason, P13Text.trade_end(controller.get_run().status))


func _ask_new_run() -> void:
	if _scenario != null and _p13c().is_practice() and _scenario.is_terminal() and _scenario.get_phase() == ControllerScript.Phase.READY \
			and not _overlay.visible and not _report_open():
		var controller := _p13c()
		_ask("Start the Trade challenge again from July 1253? Practice only: nothing is recorded.", "Try again",
			_new_run.bind(controller, controller.get_seal_token(), false))
		return
	super._ask_new_run()


func _ask_restart() -> void:
	if _scenario == null or _scenario.get_phase() != ControllerScript.Phase.READY or _overlay.visible or _report_open():
		return
	var controller := _p13c()
	if controller.is_practice():
		_ask("Restart the Trade challenge from July 1253? This attempt is discarded. Practice only: your Normal settlement and Legacy are not touched.",
			"Restart challenge", _restart_challenge.bind(controller, controller.get_seal_token()))
		return
	super._ask_restart()


func _render_chronicle_objective(baseline: StateScript) -> void:
	var controller := _p13c()
	if not controller.is_practice():
		super._render_chronicle_objective(baseline)
		var run := controller.get_run()
		if baseline != null and not run.is_empty() and run.status == "active":
			_objective.text = "Endless P13 run: the P12 rules (finite stores, rising building costs, taxes earned by work and crises that grow harder) plus the Regional Market, where standing orders buy toward your reserves and sell what is left above them. Milestones and survived years score; an overthrow ends the run, is recorded and earns floor(score / 100) Legacy Points once. At Unrest %d or more every Seal carries a chance of overthrow." % Politics.SAFE_BELOW
			_set_text(_objective_short, "Grow, trade and survive. Overthrow awards Legacy Points.")
		return
	var run := controller.get_run()
	_set_text(_objective_short, "")
	if baseline == null or run.is_empty():
		return
	_title.text = "%s · run %d  ·  PRACTICE" % [_name_of_slot(), run.serial]
	if run.status != "active":
		_title.text += "  ·  " + str(ChronicleFeedback.STATUS_LABELS.get(run.status, run.status))
		_objective.text = P13Text.trade_end(run.status)
		_set_text(_objective_short, P13Text.trade_end(run.status))
		return
	_objective.text = P13Text.trade_goal(controller.get_objective())
	_set_text(_objective_short, P13Text.trade_short())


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
	for row in P13Text.detail_rows(month):
		_report_row(_timeline_detail, "TimelineDetail_" + row[0], row[1], _tone(row[2]), row[3])
	_make_passive(_timeline_detail)


## P12's report plus the sealed month's trade, one row per filled order.
func _fill_report(model: Dictionary) -> void:
	super._fill_report(model)
	var market := _p13c().get_last_market()
	if market.is_empty():
		return
	var card := _report_card("Regional Market", "ReportP13", "coin")
	_report_body.move_child(card, mini(3, _report_body.get_child_count() - 1))
	var traded := 0
	for good in P13Text.ROWS:
		var e: Dictionary = market["entries"][good]
		if e["side"] == "off":
			continue
		traded += 1
		_report_row(_body(card), "ReportTrade_" + good, P13Text.side_icon(e["side"]), ThemeScript.WARN if int(e["short"]) > 0 and e["side"] == "import"
			else ThemeScript.MUTED, "%s: %s." % [P13Text.RESOURCE_NAMES[good], P13Text.fill_text(e)])
	_report_row(_body(card), "ReportTradeTotal", "coin", ThemeScript.MUTED, "%d of %d trade units used; paid %d, earned %d Coin." % [market["used"],
		market["capacity"], market["paid"], market["earned"]] if traded > 0 else "No orders this month.")


func _render_debug(baseline: StateScript) -> void:
	super._render_debug(baseline)
	_set_text(_p13_replay_label, _p13_replay_text)
	var controller := _p13c()
	var lines := PackedStringArray([_save_label.text])
	lines.append("p13 market: " + JSON.stringify(controller.get_market_view(), "", true))
	_set_text(_save_label, "\n".join(lines))


func get_p13_replay_result() -> Dictionary:
	return _p13_replay_result


func _on_p13_replay_pressed() -> void:
	_p13_replay_text = "P13 market replay: running"
	_refresh()
	await get_tree().process_frame
	_p13_replay_result = P13Replay.run()
	_p13_replay_text = P13Replay.format_status(_p13_replay_result)
	_refresh()
