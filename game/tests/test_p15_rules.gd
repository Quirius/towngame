extends SceneTree
## P15 Research and Knowledge rules, in memory (no storage, no UI), through
## the real P15 simulation (P15Rules.simulate) and month resolver (P15Month):
## the P15 opening (P14 Normal's without the wrapper) and the Research
## challenge opening, the debt pressure stages (depth, duration, erosion) at
## their boundaries, the signed treasury (no clamp, exact ledger, positive
## resources never below zero), opening-only commissions and imports (no
## credit import), deep and lasting debt in the political month, research
## work, pause, switch and resume (paid progress kept, nothing refunded, no
## second action point), the shared action point, the three institutions and
## their effect from the next month, forecast/Seal parity, the paired
## no-research identity with P14 and the exact Research challenge route.
const Rules := preload("res://domain/p15_rules.gd")
const Town := preload("res://domain/p15_town.gd")
const Slot := preload("res://domain/p15_state.gd")
const Month := preload("res://domain/p15_month.gd")
const Politics := preload("res://domain/p15_politics.gd")
const Strategy := preload("res://app/p15_strategy.gd")
const Replay := preload("res://app/p15_replay_diagnostic.gd")
const P14Town := preload("res://domain/p14_town.gd")
const P14Rules := preload("res://domain/p14_rules.gd")
const Market := preload("res://domain/p13_market.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const Codec := preload("res://persistence/p15_generation_codec.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_test_opening()
	_test_debt_stages()
	_test_debt_block()
	_test_research_month()
	_test_opening_only_commissions()
	_test_signed_ledger_and_market()
	_test_deep_lasting_debt()
	_test_pause_switch_resume()
	_test_action_point()
	_test_institutions()
	_test_challenge()
	_test_no_research_identity()
	_test_long_runs()
	print("test_p15_rules: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + label)


func _eq(actual: Variant, expected: Variant, label: String) -> void:
	_check(typeof(actual) == typeof(expected) and actual == expected, "%s (expected %s, got %s)" % [label, expected, actual])


func _research() -> Variant:
	return Slot.open_p15("research", 0, 1, Legacy.empty_ranks())


func _plan(slot: Variant, edits: Dictionary = {}) -> Variant:
	var errors: Array[String] = []
	var plan: Variant = Month.open_plan(slot, errors)
	if plan != null and not edits.is_empty() and not plan.apply_edits(edits, errors):
		printerr("edits rejected: %s" % [errors])
		return null
	return plan


func _record(slot: Variant, edits: Dictionary = {}) -> Dictionary:
	var plan: Variant = _plan(slot, edits)
	if plan == null:
		return {}
	var errors: Array[String] = []
	var record := Month.simulate(slot, plan.freeze(), errors)
	if record.is_empty():
		printerr("simulate: %s" % [errors])
	return record


## Seals edits on slot; [next slot, record] or [] (a failed check).
func _seal(slot: Variant, edits: Dictionary, label: String) -> Array:
	var plan: Variant = _plan(slot, edits)
	if plan == null:
		_check(false, label + ": the plan is accepted")
		return []
	var frozen: Variant = plan.freeze()
	var forecast := Month.project(slot, frozen)
	var step := Month.resolve(slot, frozen)
	if not step.is_ok() or not forecast.is_ok():
		_check(false, label + ": seals (%s)" % [step.get_errors()])
		return []
	var record: Dictionary = step.get_outcome()["record"]
	_eq(Rules.record_text(forecast.get_record()), Rules.record_text(record), label + ": the forecast is the Seal")
	var problems := Replay.labor_problems(record)
	problems.append_array(Replay.works_problems(record))
	problems.append_array(Replay.research_problems(record, slot.town.fixture_inputs))
	_eq(problems, [] as Array[String], label + ": every P12-P15 identity holds")
	return [step.get_state(), record]


const GRANARIES := {"research_commission": "granaries", "research_focus": "granaries"}


func _test_opening() -> void:
	var town := Town.make_p15_opening()
	_eq(town.validate(), [] as Array[String], "the P15 opening is valid")
	var p14 := P14Town.make_p14_opening()
	_eq(JSON.stringify(Rules.strip_wrapper(town.to_opening()), "", true), JSON.stringify(Rules.strip_wrapper(p14.to_opening()), "", true),
		"the P15 opening is the P14 opening without the P15 wrapper")
	for kind in Rules.NEW_KINDS:
		_eq(town.buildings[kind], 0, "no %s at the start" % kind)
	_eq([town.research["scholars"], town.research["active"], town.research["debt_months"], town.scholar_places()], [0, "none", 0, 0],
		"no scholars, no focus, no debt, no scholar places")
	for id in Rules.DISCOVERY_IDS:
		_eq(town.research["discoveries"][id], {"done": 0, "funded": false, "progress": 0}, id + " is not commissioned")
	var normal: Variant = Slot.open_p15("normal", 0, 1, Legacy.empty_ranks())
	_eq(normal.validate(), [] as Array[String], "P15 Normal opens valid")
	_eq(normal.month_index(), 1250 * 12 + 2, "P15 Normal opens in March 1250")
	var slot: Variant = _research()
	_eq(slot.validate(), [] as Array[String], "the Research challenge opens valid")
	var t: Variant = slot.town
	_eq([slot.month_index(), t.stocks, t.population, t.housing_units, t.assignments, t.research["scholars"], t.buildings["granary"],
		t.buildings["scholars_hall"], t.scholar_places()],
		[1255 * 12 + 5, {"coin": 10, "food": 40, "stone": 20, "wood": 30}, {"adults": 40, "children": 14, "elderly": 6}, 15,
		{"food": 14, "stone": 12, "wood": 8}, 6, 1, 1, 6],
		"Research opens in June 1255: 60 people, 10 Coin, 40 Food, 20 Stone, 30 Wood, a Granary and a Hall with 6 scholars")
	_eq(slot.policy, {"immigration": "closed", "rationing": "full", "taxation": "normal"}, "immigration closed, full rations, normal taxes")
	var spec: Dictionary = t.fixture_inputs["research"]["discoveries"]
	_eq(spec, {"granaries": {"coin_unit": 2, "coin_upfront": 8, "work": 10}, "infirmary": {"coin_unit": 2, "coin_upfront": 12, "work": 14},
		"irrigation": {"coin_unit": 2, "coin_upfront": 10, "work": 12}}, "the three discoveries' work and Coin")
	var kinds: Dictionary = t.fixture_inputs["project_kinds"]
	_eq([kinds["scholars_hall"]["upfront_cost"], kinds["scholars_hall"]["unit_cost"], kinds["scholars_hall"]["work_units"],
		kinds["scholars_hall"]["max_workers"], kinds["scholars_hall"]["growth_pct"]],
		[{"coin": 14, "food": 0, "stone": 6, "wood": 8}, {"coin": 0, "food": 0, "stone": 1, "wood": 1}, 8, 4, 30], "the Scholar's Hall costs")
	_eq([kinds["irrigation_works"]["upfront_cost"], kinds["irrigation_works"]["unit_cost"], kinds["irrigation_works"]["work_units"],
		kinds["irrigation_works"]["max_workers"]], [{"coin": 10, "food": 0, "stone": 4, "wood": 6}, {"coin": 0, "food": 0, "stone": 0, "wood": 1}, 6, 3],
		"the Irrigation works costs")
	_eq([kinds["granary_upgrade"]["upfront_cost"], kinds["granary_upgrade"]["unit_cost"], kinds["granary_upgrade"]["work_units"],
		kinds["granary_upgrade"]["max_workers"]], [{"coin": 6, "food": 0, "stone": 6, "wood": 4}, {"coin": 0, "food": 0, "stone": 1, "wood": 0}, 4, 4],
		"the Granary upgrade costs")
	_eq([kinds["infirmary"]["upfront_cost"], kinds["infirmary"]["unit_cost"], kinds["infirmary"]["work_units"], kinds["infirmary"]["max_workers"],
		kinds["infirmary"]["growth_pct"]], [{"coin": 12, "food": 0, "stone": 6, "wood": 6}, {"coin": 0, "food": 0, "stone": 1, "wood": 1}, 8, 4, 30],
		"the Infirmary costs (repeatable, +30 %)")
	for kind in P14Rules.PROJECT_KIND_IDS:
		_eq(JSON.stringify(kinds[kind]), JSON.stringify(P14Town.p14_inputs()["project_kinds"][kind]), "the P14 kind %s is unchanged" % kind)


func _test_debt_stages() -> void:
	var cases := [[1, 5], [100, 5], [101, 10], [300, 10], [301, 20], [600, 20], [601, 30], [1200, 30], [1201, 40], [100000, 40]]
	for c in cases:
		_eq(Rules.depth_pressure(c[0], 1), c[1], "depth %d %% -> %d" % c)
	_eq(Rules.depth_pressure(500, 0), 0, "no depth pressure without a debt")
	var durations := [[0, 0], [1, 0], [2, 0], [3, 3], [4, 6], [11, 27], [12, 30], [13, 30], [400, 30]]
	for c in durations:
		_eq(Rules.duration_pressure(c[0]), c[1], "duration %d months -> %d" % c)
	var erosion := [[1, 0], [2, 0], [3, 1], [5, 1], [6, 2], [11, 2], [12, 3], [60, 3]]
	for c in erosion:
		_eq(Rules.debt_erosion(c[0]), c[1], "erosion in debt month %d -> -%d Legitimacy" % c)


func _test_debt_block() -> void:
	# 40 working at Normal: 8 Coin of taxes.
	_eq(Rules.normal_tax(40, 0), 8, "normal tax of 40 working adults")
	var b := Rules.debt_block(10, -2, 0, 40, 0, 8, 12)
	_eq([b["indebted"], b["depth"], b["depth_pct"], b["depth_pressure"], b["duration_pressure"], b["pressure"], b["erosion"], b["debt_months_after"]],
		[true, 2, 25, 5, 0, 5, 0, 1], "-2 Coin against 8 taxes: 25 %, +5 pressure, the first indebted month")
	b = Rules.debt_block(-50, -9, 1, 40, 0, 0, 0)
	_eq([b["depth_pct"], b["depth_pressure"], b["debt_months_after"], b["duration_pressure"], b["pressure"]], [112, 10, 2, 0, 10],
		"-9 against 8 is 112 %: +10, the second month still in grace")
	b = Rules.debt_block(-50, -49, 4, 40, 0, 0, 0)
	_eq([b["depth_pct"], b["depth_pressure"], b["debt_months_after"], b["duration_pressure"], b["erosion"], b["pressure"]], [612, 30, 5, 9, 1, 39],
		"-49 against 8 is 612 %: +30, five months +9, -1 Legitimacy")
	b = Rules.debt_block(-200, -97, 11, 40, 0, 0, 0)
	_eq([b["depth_pct"], b["depth_pressure"], b["debt_months_after"], b["duration_pressure"], b["erosion"], b["pressure"]], [1212, 40, 12, 30, 3, 70],
		"-97 against 8 is 1212 %: +40, twelve months +30, -3 Legitimacy")
	b = Rules.debt_block(-20, 0, 7, 40, 0, 0, 0)
	_eq([b["indebted"], b["pressure"], b["erosion"], b["debt_months_after"], b["depth"]], [false, 0, 0, 0, 0],
		"a closing at zero ends the debt: no pressure, the months reset")
	b = Rules.debt_block(5, 3, 0, 40, 0, 0, 0)
	_eq([b["indebted"], b["pressure"], b["debt_months_after"]], [false, 0, 0], "a positive closing has no debt pressure")
	b = Rules.debt_block(0, -1, 0, 0, 0, 0, 0)
	_eq([b["normal_tax"], b["depth_pct"], b["depth_pressure"]], [0, 100, 5], "no taxpayers: the normal tax counts as 1")


func _test_research_month() -> void:
	var slot: Variant = _research()
	var record := _record(slot, GRANARIES)
	if record.is_empty():
		_check(false, "the June research month simulates")
		return
	var work: Dictionary = record["research"]["work"]
	_eq([work["planned"], work["effective"], work["capacity"], work["points"], work["lost"], work["cost"], work["unit"], work["progress_after"]],
		[6, 6, 6, 6, 0, 12, 2, 6], "6 healthy scholars do 6 points for 12 Coin")
	var coin: Dictionary = record["ledger"]["coin"]
	_eq([coin["opening"], coin["research_upfront_paid"], coin["research_work_paid"], coin["tax_income"], coin["closing"]], [10, 8, 12, 8, -2],
		"Coin 10 - 8 up front - 12 research + 8 taxes = -2")
	_eq(Rules.ledger_identity(coin), -2, "the signed Coin ledger identity")
	_eq([record["tax"]["working"], record["tax"]["resting"]], [40, 0], "the scholars on duty are working for taxes")
	var t: Dictionary = record["treasury"]
	_eq([t["opening"], t["closing"], t["indebted"], t["depth_pct"], t["pressure"], t["debt_months_after"], t["research_upfront"], t["research_work"]],
		[10, -2, true, 25, 5, 1, 8, 12], "the treasury block: in debt one month, +5 pressure")
	_eq(record["action_points"]["spent"], 1, "the new discovery spends the month's action point")
	for r in ["food", "stone", "wood"]:
		_check(int(record["ledger"][r]["closing"]) >= 0, "%s stays non-negative" % r)
	# With the scholars off nothing is studied and nothing is paid.
	var idle := _record(slot, {"research_commission": "granaries", "research_focus": "granaries", "scholars_workers": 0})
	if not idle.is_empty():
		_eq([idle["research"]["work"]["points"], idle["research"]["work"]["cost"], idle["ledger"]["coin"]["research_upfront_paid"]], [0, 0, 8],
			"no scholars: only the up-front Coin is paid")
		_check((idle["research"]["work"]["reasons"] as Array).has("no_scholars"), "the reason is given")
	# Two scholars: capacity is linear.
	var two := _record(slot, {"research_commission": "granaries", "research_focus": "granaries", "scholars_workers": 2})
	if not two.is_empty():
		_eq([two["research"]["work"]["capacity"], two["research"]["work"]["points"], two["research"]["work"]["cost"]], [2, 2, 4],
			"2 scholars do 2 points for 4 Coin")


func _test_opening_only_commissions() -> void:
	var slot: Variant = _research()
	var opening: Dictionary = slot.town.to_opening()
	var inputs: Dictionary = slot.town.fixture_inputs
	_eq(Rules.research_blockers(opening, inputs, "granaries"), [] as Array[String], "Improved granaries can be commissioned in June")
	_eq(Rules.research_blockers(opening, inputs, "infirmary").size(), 1, "the Infirmary also needs 12 Coin up front (10 at the opening)")
	_check(Rules.research_blockers(opening, inputs, "irrigation").size() >= 1, "Irrigation needs a finished Farm")
	_check(not Rules.commission_blockers(opening, inputs, Rules.GRANARY_UPGRADE_KIND).is_empty(), "the upgrade needs the discovery")
	var normal: Variant = Slot.open_p15("normal", 0, 1, Legacy.empty_ranks())
	var n_open: Dictionary = normal.town.to_opening()
	for id in Rules.DISCOVERY_IDS:
		_check(not Rules.research_blockers(n_open, normal.town.fixture_inputs, id).is_empty(), "no discovery without a Scholar's Hall: " + id)
	var june := _seal(slot, GRANARIES, "June")
	if june.is_empty():
		return
	var july: Variant = june[0]
	opening = july.town.to_opening()
	_eq([july.town.stocks["coin"], july.town.research["debt_months"], july.town.research["active"]], [-2, 1, "granaries"],
		"July opens at -2 Coin, one indebted month, Improved granaries the focus")
	_eq(july.validate(), [] as Array[String], "an indebted slot is valid")
	_check(Rules.research_blockers(opening, inputs, "infirmary").size() >= 1, "no new discovery while in debt")
	_check(_plan(july, {"research_commission": "infirmary", "research_focus": "infirmary"}) == null, "the plan refuses a discovery while in debt")
	var built := _seal(july, {}, "July")
	if built.is_empty():
		return
	var august: Variant = built[0]
	_eq(august.town.research["discoveries"]["granaries"]["done"], july.town.month, "Improved granaries completed in July")
	opening = august.town.to_opening()
	var reasons := Rules.commission_blockers(opening, inputs, Rules.GRANARY_UPGRADE_KIND)
	_eq(reasons.size(), 1, "in August the unlocked upgrade is blocked only by the debt")
	if reasons.size() == 1:
		_check(reasons[0].contains("in debt"), "the reason names the debt")
	_check(_plan(august, {Rules.COMMISSION_PREFIX + "kind": Rules.GRANARY_UPGRADE_KIND, Rules.COMMISSION_PREFIX + "workers": 4}) == null,
		"the plan refuses a construction while in debt")


func _test_signed_ledger_and_market() -> void:
	var slot: Variant = _research()
	# Focused fixture has an existing Market: surplus sales can actually
	# repay enough debt to fund next month's upgrade. Other route tests
	# retain the exact unmodified Research challenge opening.
	slot.town.buildings["market"] = 1
	slot.town.works["founded"]["market"] = 1
	var stone_import := {Market.choice_id("stone", "side"): "import", Market.choice_id("stone", "reserve"): 60}
	var edits: Dictionary = GRANARIES.duplicate()
	edits.merge(stone_import)
	var record := _record(slot, edits)
	if not record.is_empty():
		_eq(record["market"]["budget"], 2, "the import budget is the opening Coin after the discovery's 8 up front")
		_check(int(record["market"]["paid"]) <= 2, "imports never spend beyond the opening funds")
	var june := _seal(slot, GRANARIES, "June (market)")
	if june.is_empty():
		return
	var july: Variant = june[0]
	record = _record(july, stone_import)
	if record.is_empty():
		_check(false, "the indebted import month simulates")
		return
	_eq([record["market"]["budget"], record["market"]["paid"], record["ledger"]["coin"]["market_paid"]], [0, 0, 0], "no credit import while in debt")
	_eq(int(record["market"]["bought"]["stone"]), 0, "nothing is bought on credit")
	var wood_export := {Market.choice_id("wood", "side"): "export", Market.choice_id("wood", "reserve"): 20}
	record = _record(july, wood_export)
	if record.is_empty():
		_check(false, "the indebted export month simulates")
		return
	var c: Dictionary = record["ledger"]["coin"]
	_check(int(c["market_earned"]) > 0, "exports earn Coin while in debt")
	_eq(int(c["closing"]), -2 - int(c["research_work_paid"]) + int(c["tax_income"]) + int(c["market_earned"]),
		"closing = opening - research + taxes + exports, no clamp")
	_eq(Rules.ledger_identity(c), int(c["closing"]), "the signed ledger identity with exports")
	_eq(int(record["treasury"]["closing"]), int(c["closing"]), "the treasury block is the ledger")
	# Opening debt cannot be turned into buying power by late sale receipts.
	var both: Dictionary = stone_import.duplicate()
	both.merge(wood_export)
	both.merge({Market.choice_id("food", "side"): "export", Market.choice_id("food", "reserve"): 20})
	var impossible: Dictionary = both.duplicate()
	impossible.merge({Rules.RESEARCH_COMMISSION_ID: "infirmary", Rules.RESEARCH_FOCUS_ID: "infirmary"})
	_check(_plan(july, impossible) == null, "late exports cannot fund a new discovery this month")
	impossible.assign(both)
	impossible.merge({Rules.COMMISSION_PREFIX + "kind": "granary", Rules.COMMISSION_PREFIX + "workers": 0})
	_check(_plan(july, impossible) == null, "late exports cannot fund a new project this month")
	var plan: Variant = _plan(july, both)
	if plan == null:
		_check(false, "indebted import and export plan accepted")
		return
	var settled := Month.resolve(july, plan.freeze())
	_check(settled.is_ok(), "the combined trade and research month seals")
	if not settled.is_ok():
		return
	var outcome: Dictionary = settled.get_outcome()
	var row: Dictionary = outcome["record"]
	var paid: Dictionary = row["ledger"]["coin"]
	_eq([row["market"]["budget"], paid["market_paid"], paid["research_work_paid"]], [0, 0, 8], "no early imports, ongoing research paid despite opening arrears")
	_check(int(paid["closing"]) >= 6 and int(paid["market_earned"]) > 0 and int(paid["opening"]) + int(paid["tax_income"]) - int(paid["research_work_paid"]) < 0,
		"only late exports make the closing solvent enough for next month's upgrade")
	_eq([row["treasury"]["pressure"], row["treasury"]["debt_months_after"]], [0, 0], "late repayment resets closing debt pressure")
	var next: Variant = settled.get_state()
	var errors: Array[String] = []
	var text: String = Codec.new("research").encode(next, outcome, errors)
	var reopened: Variant = Codec.new("research").decode(text)
	_check(reopened.is_valid() and reopened.get_state().to_text() == next.to_text(), "repaid settlement reopens exactly")
	_check(_plan(next, {Rules.COMMISSION_PREFIX + "kind": Rules.GRANARY_UPGRADE_KIND, Rules.COMMISSION_PREFIX + "workers": 0}) != null,
		"next month may commission the upgrade with now-real opening funds")


func _test_deep_lasting_debt() -> void:
	var june := _seal(_research(), GRANARIES, "June (deep)")
	if june.is_empty():
		return
	var slot: Variant = june[0]
	slot.town.stocks["coin"] = -100
	_eq(slot.validate(), [] as Array[String], "a deep but consistent debt is a valid opening")
	var pause := {"research_focus": "none"}
	var a := _seal(slot, pause, "July (deep)")
	if a.is_empty():
		return
	var t: Dictionary = a[1]["treasury"]
	_eq([t["closing"], t["depth_pct"], t["depth_pressure"], t["debt_months_after"], t["duration_pressure"], t["erosion"], t["pressure"]],
		[-92, 1150, 30, 2, 0, 0, 30], "-92 against 8: 1150 %, +30, two months, no duration yet")
	var stances: Dictionary = Month.split(_plan(slot, pause).freeze())[1]
	var expected := Month.project_politics(slot, a[1], stances)
	_eq([expected.get("debt_pressure", -1), expected.get("debt_erosion", -1)], [30, 0], "the political month carries the debt pressure")
	_eq(int(a[0].politics["debt_pressure"]), 30, "the Seal records the same pressure")
	var b := _seal(a[0], pause, "August (deep)")
	if b.is_empty():
		return
	t = b[1]["treasury"]
	_eq([t["closing"], t["depth_pct"], t["depth_pressure"], t["debt_months_after"], t["duration_pressure"], t["erosion"], t["pressure"]],
		[-84, 1050, 30, 3, 3, 1, 33], "-84: three months, +3 duration, -1 Legitimacy")
	_eq([int(b[0].politics["debt_pressure"]), int(b[0].politics["debt_erosion"])], [33, 1], "the political record of a lasting debt")
	if int(b[0].politics["unrest_after"]) < 80:
		_eq(int(b[0].politics["risk_bp"]), 0, "risk is still exactly 0 below Unrest 80")
	# Repaid: a closing at or above zero resets the months and the pressure.
	var again := _seal(_research(), GRANARIES, "June (repaid)")
	if again.is_empty():
		return
	var c := _seal(again[0], pause, "July (repaid)")
	if c.is_empty():
		return
	t = c[1]["treasury"]
	_eq([t["closing"], t["indebted"], t["pressure"], t["debt_months_after"]], [6, false, 0, 0], "-2 + 8 taxes = 6: out of debt, no pressure")
	_eq([int(c[0].town.research["debt_months"]), int(c[0].politics["debt_pressure"])], [0, 0], "the debt months reset")


func _test_pause_switch_resume() -> void:
	var slot: Variant = _research()
	slot.town.stocks["coin"] = 100
	var june := _seal(slot, GRANARIES, "June (switch)")
	if june.is_empty():
		return
	var july: Variant = june[0]
	var infirmary := _seal(july, {"research_commission": "infirmary", "research_focus": "infirmary"}, "July: switch to a new discovery")
	if infirmary.is_empty():
		return
	var r: Dictionary = infirmary[1]
	_eq([r["research"]["work"]["focus"], r["research"]["work"]["points"], r["ledger"]["coin"]["research_upfront_paid"]], ["infirmary", 6, 12],
		"the new discovery works at once and charges its 12 up front")
	var d: Dictionary = infirmary[0].town.research["discoveries"]
	_eq([d["granaries"]["progress"], d["granaries"]["funded"], d["infirmary"]["progress"]], [6, true, 6], "the paid progress of the first is kept")
	var august: Variant = infirmary[0]
	var paused := _seal(august, {"research_focus": "none"}, "August paused")
	if paused.is_empty():
		return
	r = paused[1]
	_eq([r["research"]["work"]["points"], r["research"]["work"]["cost"], r["action_points"]["spent"]], [0, 0, 0], "a pause costs nothing and no action point")
	_check((r["research"]["work"]["reasons"] as Array).has("paused"), "the pause is explained")
	_eq(paused[0].town.research["active"], "none", "no focus after a pause")
	var sept: Variant = paused[0]
	var resumed := _seal(sept, {"research_focus": "granaries"}, "September resumed")
	if resumed.is_empty():
		return
	r = resumed[1]
	_eq([r["research"]["commission"]["id"], r["ledger"]["coin"]["research_upfront_paid"], r["action_points"]["spent"]], ["none", 0, 0],
		"resuming a funded discovery is free and uses no action point")
	_eq([r["research"]["work"]["points"], r["research"]["work"]["lost"], r["research"]["work"]["completed"], r["research"]["work"]["unlocks"]],
		[4, 2, "granaries", Rules.GRANARY_UPGRADE_KIND], "4 points finish it; the 2 left over are lost, not stored")
	d = resumed[0].town.research["discoveries"]
	_eq([d["granaries"]["done"], d["infirmary"]["progress"], d["infirmary"]["funded"]], [sept.town.month, 6, true], "the other progress is kept")
	_check(not Rules.research_blockers(resumed[0].town.to_opening(), slot.town.fixture_inputs, "granaries").is_empty(), "a discovery completes once")


func _test_action_point() -> void:
	var slot: Variant = _research()
	slot.town.stocks["coin"] = 100
	var granary := {Rules.COMMISSION_PREFIX + "kind": "granary", Rules.COMMISSION_PREFIX + "workers": 2, Rules.SCHOLARS_ID: 4}
	_check(_plan(slot, granary) != null, "a construction alone is accepted")
	_check(_plan(slot, GRANARIES) != null, "a discovery alone is accepted")
	var both: Dictionary = GRANARIES.duplicate()
	both.merge(granary)
	_check(_plan(slot, both) == null, "a discovery and a construction never share one month")


func _test_institutions() -> void:
	var inputs := Town.p15_inputs()
	var none := {"irrigation_works": 0, "infirmary": 0}
	_eq(Rules.infirmary_step(inputs, none, 9), {"after": 9, "before": 9, "infirmaries": 0, "relief": 0}, "no Infirmary, no relief")
	_eq(Rules.infirmary_step(inputs, {"infirmary": 1}, 9)["after"], 7, "one Infirmary: 2 fewer sick")
	_eq(Rules.infirmary_step(inputs, {"infirmary": 3}, 9)["after"], 5, "three Infirmaries: at most half the sick")
	_eq(Rules.infirmary_step(inputs, {"infirmary": 3}, 1)["after"], 1, "never a cure: one sick stays sick")
	_eq(Rules.infirmary_step(inputs, {"infirmary": 1}, 0)["after"], 0, "no epidemic, no effect")
	var slot: Variant = _research()
	var plan: Variant = _plan(slot)
	var modifiers := Month.modifiers_for(slot, Month.split(plan.freeze())[1])
	var drought: Dictionary = modifiers.duplicate()
	drought["food_crisis_pct"] = 50
	for staff in [4, 8, 14]:
		var plain := Rules.food_output(staff, inputs, drought, {"irrigation_works": 0})
		var irrigated := Rules.food_output(staff, inputs, drought, {"irrigation_works": 1})
		var clear := Rules.food_output(staff, inputs, modifiers, {"irrigation_works": 1})
		if plain.is_empty() or irrigated.is_empty() or clear.is_empty():
			_check(false, "food output computes")
			continue
		var loss: int = int(clear[0]) - int(plain[0])
		@warning_ignore("integer_division")
		var relief: int = loss * mini(staff, 8) / (staff * 4)
		_eq(irrigated[0], int(plain[0]) + relief, "%d food staff in a drought: relief floor(loss x min(staff, 8) / (4 x staff))" % staff)
		_check(int(irrigated[0]) <= int(clear[0]), "never above the undisturbed output (%d staff)" % staff)
		_eq(Rules.food_output(staff, inputs, modifiers, {"irrigation_works": 2})[0], clear[0], "no drought, no effect (%d staff)" % staff)
	var opening: Dictionary = slot.town.to_opening()
	var storage := Rules.storage_capacity(inputs, opening["buildings"])
	var upgraded: Dictionary = (opening["buildings"] as Dictionary).duplicate()
	upgraded[Rules.GRANARY_UPGRADE_KIND] = 1
	_eq(int(Rules.storage_capacity(inputs, upgraded)["food"]) - int(storage["food"]), 75, "a Granary upgrade adds 75 Food storage")
	upgraded[Rules.HALL_KIND] = 2
	_eq(Rules.scholar_places(inputs, upgraded), 12, "each Hall opens 6 scholar places")
	_eq(int(Rules.cost_at(inputs, Rules.HALL_KIND, 1)["upfront"]["coin"]) > 14, true, "a further Hall is dearer")
	opening["buildings"][Rules.GRANARY_UPGRADE_KIND] = 1
	opening["research"]["discoveries"]["granaries"] = {"done": 1, "funded": true, "progress": 10}
	_check(not Rules.commission_blockers(opening, inputs, Rules.GRANARY_UPGRADE_KIND).is_empty(), "one upgrade per finished Granary")


func _test_challenge() -> void:
	var errors: Array[String] = []
	var lines := PackedStringArray()
	var route := Replay.challenge_route(lines, errors)
	_eq(errors, [] as Array[String], "the Research route seals")
	_eq(route.get("status", ""), "complete", "the Research route completes")
	_eq(route.get("coins", []), [-2, -2, 6, 8], "Coin -2, -2, 6, 8")
	_eq([route.get("debt", -1), route.get("discovered", -1), route.get("upgraded", -1)], [2, 1, 1], "two indebted closings, discovered, upgraded")
	# The route month by month, with the stocks and the upgrade's next-month effect.
	var slot: Variant = _research()
	var steps := [GRANARIES, {}, {}, {"scholars_workers": 2, Rules.COMMISSION_PREFIX + "kind": Rules.GRANARY_UPGRADE_KIND, Rules.COMMISSION_PREFIX + "workers": 4}]
	var stocks := []
	var pressure := []
	var points := []
	var last := {}
	for i in steps.size():
		var sealed := _seal(slot, steps[i], "Research month %d" % (i + 1))
		if sealed.is_empty():
			return
		slot = sealed[0]
		last = sealed[1]
		stocks.append([slot.town.stocks["food"], slot.town.stocks["stone"], slot.town.stocks["wood"], slot.town.stocks["coin"]])
		pressure.append(int(last["treasury"]["pressure"]))
		points.append(int(last["research"]["work"]["points"]))
	_eq(stocks, [[48, 32, 46, -2], [56, 44, 62, -2], [64, 56, 78, 6], [79, 58, 84, 8]], "Food, Stone, Wood and Coin along the route")
	_eq(pressure, [5, 5, 0, 0], "+5 debt pressure in June and July, none after")
	_eq(points, [6, 4, 0, 0], "6 then 4 research points")
	_eq([last["commission"]["status"], last["ledger"]["coin"]["project_upfront_paid"], last["ledger"]["stone"]["project_work_paid"]],
		[Rules.STATUS_COMPLETED, 6, 4], "September: 6 Coin up front, 4 Stone of work, the upgrade finished")
	_eq(int(last["storage_next"]["food"]) - int(last["storage"]["food"]["capacity"]), 75, "+75 Food storage from October, not in September")
	_eq(slot.status, "complete", "Challenge complete")
	# Without the upgrade the challenge fails at the end of September.
	slot = _research()
	for i in 4:
		var s := _seal(slot, GRANARIES if i == 0 else {}, "no upgrade month %d" % (i + 1))
		if s.is_empty():
			return
		slot = s[0]
	_eq(slot.status, "failed", "without the Granary upgrade it fails")


func _test_no_research_identity() -> void:
	for name in ["naive", "adaptive", "market"]:
		var errors: Array[String] = []
		var result := Replay.identity(24, errors, name)
		_eq(errors, [] as Array[String], "no-research identity with P14: " + name)
		_check(int(result.get("months", 0)) > 0, name + ": months compared")


func _test_long_runs() -> void:
	for name in Strategy.RESEARCH_NAMES:
		var errors: Array[String] = []
		var lines := PackedStringArray()
		var result := Replay.play(name, 36, 1250, lines, errors)
		_eq(errors, [] as Array[String], name + ": 36 months keep every identity")
		_check(int(result.get("months", 0)) > 0, name + ": months sealed")
		if name == "research":
			_check(int(result.get("tally", {}).get("discoveries", 0)) >= 1, "the research strategy completes a discovery")
		if name == "debt":
			_check(int(result.get("tally", {}).get("debt_months", 0)) >= 1, "the debt strategy really runs a debt")
