extends SceneTree
## P7 political rules: pure, in memory, no storage. Run headless from game/.

const Politics := preload("res://domain/p7_politics.gd")
const Slot := preload("res://domain/p7_state.gd")
const P6Slot := preload("res://domain/p6_state.gd")
const Kind := preload("res://app/p7_run_kind.gd")
const Climate := preload("res://domain/p6_climate.gd")
const Rules := preload("res://domain/p4_rules.gd")
const RngScript := preload("res://domain/deterministic_rng.gd")
const Replay := preload("res://app/p7_replay_diagnostic.gd")
const PREPARED := {"assign_food": 10, "assign_stone": 0, "assign_wood": 6}
## First bounded rolls 0..9999 of the published PCG32 stream (42, 54):
## 0xa15c02b7, 0x7b47f409, 0xba1d3330, 0x83d2f293, 0xbfa4784b, 0xcbed606e
## modulo 10000 (none is rejected).
const REFERENCE_ROLLS := [1783, 3097, 5824, 9955, 6955, 1566]
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_test_risk_table()
	_test_fractions_and_steps()
	_test_pressure_and_recovery()
	_test_legitimacy()
	_test_actual_override_cost()
	_test_roll_stream()
	_test_roll_edges()
	_test_openings()
	_test_crisis_routes()
	_test_forecast_draws_nothing()
	_test_replay()
	print("test_p7_rules: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + label)


func _eq(actual: Variant, expected: Variant, label: String) -> void:
	_check(typeof(actual) == typeof(expected) and actual == expected,
		"%s (expected %s, got %s)" % [label, expected, actual])


## Minimal month record with the fields the political rules read.
func _record(food_unmet: int, food_required: int, heat_unmet: int, heat_required: int, overcrowded: int = 0,
		population: int = 48, streak: int = 0, food_diverted: int = 0, heat_diverted: int = 0) -> Dictionary:
	return {
		"needs": {
			"food": {"diverted_by_override": food_diverted, "required": food_required, "resource": "food",
				"supplied": food_required - food_unmet, "unmet": food_unmet},
			"heating": {"diverted_by_override": heat_diverted, "required": heat_required, "resource": "wood",
				"supplied": heat_required - heat_unmet, "unmet": heat_unmet},
		},
		"migration": {"hardship_streak_before": streak, "overcrowded_by": overcrowded, "total_before": population},
	}


func _values(unrest: int, legitimacy: int) -> Dictionary:
	return {"legitimacy": legitimacy, "unrest": unrest}


func _test_risk_table() -> void:
	var knots := {80: 59, 85: 130, 90: 350, 95: 1000, 97: 1700, 99: 3000, 100: 5000}
	for unrest in knots:
		_eq(Politics.base_risk_bp(unrest), knots[unrest], "knot U%d" % unrest)
		_eq(Politics.risk_bp(unrest, 0), knots[unrest], "knot U%d at L0 is the base" % unrest)
	_eq(Politics.risk_bp(80, 20), 50, "anchor U80 L20 = 0.50%")
	_eq(Politics.risk_bp(99, 0), 3000, "anchor U99 L0 = 30%")
	_eq(Politics.risk_bp(100, 0), 5000, "anchor U100 L0 = 50%")
	_eq([Politics.base_risk_bp(81), Politics.base_risk_bp(86), Politics.base_risk_bp(96), Politics.base_risk_bp(98)],
		[73, 174, 1350, 2350], "rounded interpolation between knots")
	_eq(Politics.risk_bp(86, 26), 140, "U86 L26 = 1.40%")
	_eq(Politics.risk_bp(80, 27), 47, "U80 L27 = 0.47%")
	_eq(Politics.risk_bp(100, 25), 4063, "U100 L25 = 40.63%")
	_eq(Politics.risk_bp(80, 100), 15, "high legitimacy never removes the danger")
	_eq(Politics.risk_bp(100, 100), 1250, "U100 L100 = 12.50%")
	var zero_below := true
	var monotonic := true
	var bounded := true
	for legitimacy in 101:
		for unrest in 80:
			zero_below = zero_below and Politics.risk_bp(unrest, legitimacy) == 0
		for unrest in range(80, 101):
			var risk := Politics.risk_bp(unrest, legitimacy)
			bounded = bounded and risk > 0 and risk <= Politics.RISK_CAP_BP
			if unrest < 100:
				monotonic = monotonic and Politics.risk_bp(unrest + 1, legitimacy) >= risk
			if legitimacy < 100:
				monotonic = monotonic and Politics.risk_bp(unrest, legitimacy + 1) <= risk
	_check(zero_below, "exactly zero below Unrest 80 at every Legitimacy, also 0")
	_check(monotonic, "risk rises with Unrest and falls with Legitimacy")
	_check(bounded, "risk at 80 or more is positive and at most 50%")
	var strictly := true
	for unrest in range(80, 100):
		strictly = strictly and Politics.base_risk_bp(unrest + 1) > Politics.base_risk_bp(unrest)
	_check(strictly, "base risk strictly increasing from 80 to 100")
	_check(Politics.risk_bp(95, 0) > Politics.risk_bp(95, 25) and Politics.risk_bp(95, 25) > Politics.risk_bp(95, 100), "low legitimacy is more dangerous")
	_eq([Politics.percent_text(0), Politics.percent_text(47), Politics.percent_text(140), Politics.percent_text(4063), Politics.percent_text(5000)],
		["0%", "0.47%", "1.40%", "40.63%", "50.00%"], "exact percent text")


func _test_fractions_and_steps() -> void:
	_eq([Politics.fraction_bp(0, 0), Politics.fraction_bp(5, 0), Politics.fraction_bp(0, 7), Politics.fraction_bp(1, 3),
		Politics.fraction_bp(3, 3), Politics.fraction_bp(4, 3), Politics.fraction_bp(10, 15)],
		[0, 0, 0, 3333, 10000, 10000, 6666], "basis-point fractions, zero required is zero")
	_eq([Politics.step_unrest(92, 0), Politics.step_unrest(3, 0), Politics.step_unrest(10, 100), Politics.step_unrest(95, 100),
		Politics.step_unrest(40, 44), Politics.step_unrest(40, 37), Politics.step_unrest(50, 50)],
		[86, 0, 20, 100, 44, 37, 50], "Unrest moves at most +10 or -6 toward the target")
	_eq([Politics.state_label(0), Politics.state_label(24), Politics.state_label(25), Politics.state_label(79),
		Politics.state_label(80), Politics.state_label(94), Politics.state_label(95), Politics.state_label(100)],
		["Stable", "Stable", "Strained", "Unstable", "Volatile", "Volatile", "Near collapse", "Near collapse"], "descriptive state")


func _test_pressure_and_recovery() -> void:
	var met := Politics.project(_values(92, 25), _record(0, 15, 0, 5))
	_eq([met.base, met.target, met.unrest_after, met.fully_supplied, met.risk_bp], [0, 0, 86, true, 140], "fully met: Unrest eases by 6")
	var zero := Politics.project(_values(40, 50), _record(0, 0, 0, 0, 0, 0))
	_eq([zero.food_bp, zero.heating_bp, zero.housing_bp, zero.fully_supplied], [0, 0, 0, true], "zero required and zero people mean no pressure")
	var tiny := Politics.project(_values(0, 50), _record(1, 15, 0, 5))
	_eq([tiny.food_bp, tiny.base, tiny.target, tiny.unrest_after], [666, 666, 7, 7], "one missing food is a small step")
	var famine := Politics.project(_values(10, 50), _record(15, 15, 5, 5, 12, 48))
	_eq([famine.base, famine.target, famine.unrest_after, famine.risk_bp], [18375, 100, 20, 0], "total shortage: no instant collapse")
	var housing := Politics.project(_values(30, 50), _record(0, 15, 0, 5, 6, 48))
	_eq([housing.housing_bp, housing.base, housing.target, housing.fully_supplied], [1250, 687, 7, false], "overcrowding is proportional hardship")
	var partial := Politics.project(_values(92, 25), _record(3, 15, 0, 5))
	_eq([partial.target, partial.unrest_after, partial.fully_supplied], [20, 86, false], "partial recovery while some need is unmet")
	var amplified := []
	for streak in [0, 1, 2, 6, 9]:
		var month := Politics.project(_values(0, 50), _record(6, 15, 0, 5, 0, 48, streak))
		amplified.append([month.amplify_pct, month.pressure, month.target])
	_eq(amplified, [[100, 4000, 40], [115, 4600, 46], [130, 5200, 52], [190, 7600, 76], [190, 7600, 76]],
		"+15% per earlier consecutive hardship month, at most six")
	var climb := []
	var values := _values(50, 50)
	for i in 6:
		var month := Politics.project(values, _record(15, 15, 5, 5, 0, 48, i))
		values = Politics.values_after(month)
		climb.append(month.unrest_after)
	_eq(climb, [60, 70, 80, 90, 100, 100], "sustained famine climbs by at most 10 a month")


func _test_legitimacy() -> void:
	var gain := Politics.project(_values(50, 99), _record(0, 15, 0, 5))
	_eq([gain.legitimacy_gain, gain.legitimacy_after], [1, 100], "fully supplied month +1")
	_eq(Politics.project(_values(50, 100), _record(0, 15, 0, 5)).legitimacy_after, 100, "Legitimacy capped at 100")
	var first := Politics.project(_values(50, 40), _record(10, 15, 3, 5))
	_eq([first.legitimacy_gain, first.legitimacy_erosion, first.legitimacy_after], [0, 0, 40], "first hardship month does not erode")
	var erosion := []
	for food_unmet in [1, 4, 8, 12, 15]:
		var month := Politics.project(_values(50, 40), _record(food_unmet, 15, 0, 5, 0, 48, 1))
		erosion.append(month.legitimacy_erosion)
	_eq(erosion, [1, 2, 3, 4, 4], "recurring hardship erodes 1..4 by severity")
	var bottom := Politics.project(_values(50, 2), _record(15, 15, 5, 5, 0, 48, 3, 4, 0))
	_eq([bottom.legitimacy_erosion, bottom.override_cost, bottom.legitimacy_after], [4, 3, 0], "Legitimacy floored at 0")
	var diverted := Politics.project(_values(50, 40), _record(0, 15, 3, 5, 0, 48, 0, 0, 3))
	_eq([diverted.diverted, diverted.override_cost, diverted.legitimacy_gain, diverted.legitimacy_after], [3, 3, 0, 37], "actual diversion costs 3 at once")
	_eq(Politics.project(_values(50, 40), _record(0, 15, 0, 5)).override_cost, 0, "no diversion, no cost")
	var independent := Politics.project(_values(90, 90), _record(0, 15, 0, 5))
	_eq([independent.unrest_after, independent.legitimacy_after], [84, 91], "values move independently")


## The cost reads the actual P4 diversion, never the override flag alone.
func _test_actual_override_cost() -> void:
	var errors: Array[String] = []
	var reserve := {"commission_kind": "farm", "commission_priority": "normal", "commission_reserve": true, "commission_workers": 0}
	var cases := []
	for key: String in ["crisis", "normal"]:
		for reserved: bool in [true, false]:
			var kind := Kind.new(key)
			var slot: Slot = kind.make_initial_state()
			if key == "crisis":
				slot.town.stocks.wood = 6
			var plan: Variant = kind.open_plan(slot, errors)
			var edits := reserve.duplicate()
			edits.commission_reserve = reserved
			_check(plan != null and plan.apply_edits(edits, errors), "%s farm commission planned (%s)" % [key, errors])
			var forecast: Variant = kind.project(slot, plan.freeze())
			var record: Dictionary = forecast.get_record()
			var month := Kind.project_politics(slot, forecast)
			cases.append([key, reserved, record.needs.heating.diverted_by_override, month.override_cost])
	_eq(cases, [["crisis", true, 3, 3], ["crisis", false, 0, 0], ["normal", true, 0, 0], ["normal", false, 0, 0]],
		"only an override that actually diverts household wood costs Legitimacy")


func _test_roll_stream() -> void:
	var rng := RngScript.from_seed(Slot.POLITICAL_SEED, Slot.POLITICAL_STREAM)
	var rolls := []
	for i in REFERENCE_ROLLS.size():
		rolls.append(Politics.draw_roll(rng))
	_eq(rolls, REFERENCE_ROLLS, "deterministic reference rolls of the fixed political stream")
	_eq(rng.get_draw_count(), REFERENCE_ROLLS.size(), "one 32-bit draw per roll here (no rejection)")
	var safe := RngScript.from_seed(Slot.POLITICAL_SEED, Slot.POLITICAL_STREAM)
	for i in 3:
		var month := Politics.resolve(_values(10, 60), _record(0, 15, 0, 5), safe)
		_eq([month.risk_bp, month.overthrown, month.roll], [0, false, REFERENCE_ROLLS[i]], "a safe month still draws its roll %d" % i)
	_eq(safe.get_draw_count(), 3, "exactly one bounded call per resolved month")
	var low := RngScript.from_seed(Slot.POLITICAL_SEED, Slot.POLITICAL_STREAM)
	var low_month := Politics.resolve(_values(0, 60), _record(0, 15, 0, 5), low)
	_check(not low_month.overthrown and low_month.roll < 2000, "a low roll cannot overthrow at zero risk")


func _test_roll_edges() -> void:
	# First roll is 1783. U95 L85/86 under a total shortage resolves to U100,
	# risks 1813 and 1775: just above and just below the roll.
	var above := Politics.resolve(_values(95, 85), _record(15, 15, 5, 5), RngScript.from_seed(42, 54))
	_eq([above.unrest_after, above.legitimacy_after, above.risk_bp, above.roll, above.overthrown], [100, 85, 1813, 1783, true], "roll below the risk overthrows")
	var below := Politics.resolve(_values(95, 86), _record(15, 15, 5, 5), RngScript.from_seed(42, 54))
	_eq([below.unrest_after, below.risk_bp, below.roll, below.overthrown], [100, 1775, 1783, false], "roll at or above the risk survives, even at Unrest 100")
	_check(not Politics.is_safe_supplied(Politics.project(_values(86, 50), _record(0, 15, 0, 5))), "resulting U80 is not safe")
	_check(Politics.is_safe_supplied(Politics.project(_values(85, 50), _record(0, 15, 0, 5))), "resulting U79 fully supplied is safe")
	_check(not Politics.is_safe_supplied(Politics.project(_values(50, 50), _record(1, 15, 0, 5))), "a short month is not safe supplied")
	var objective := {"met": 2, "status": "active"}
	var overthrown := above.duplicate()
	overthrown.unrest_after = 70
	overthrown.fully_supplied = true
	_eq(Slot.advance_objective("crisis", objective, overthrown), {"met": 2, "status": "overthrown"}, "overthrow takes precedence")
	var safe := Politics.project(_values(70, 50), _record(0, 15, 0, 5))
	_eq(Slot.advance_objective("crisis", objective, safe), {"met": 3, "status": "complete"}, "third safe supplied month completes")
	_eq(Slot.advance_objective("crisis", {"met": 1, "status": "active"}, Politics.project(_values(70, 50), _record(1, 15, 0, 5))),
		{"met": 0, "status": "active"}, "a short month resets the count without failing")
	_eq(Slot.advance_objective("normal", {"met": 0, "status": "active"}, safe), {"met": 0, "status": "active"}, "Normal never completes")
	_eq(Slot.advance_objective("normal", {"met": 0, "status": "active"}, overthrown), {"met": 0, "status": "overthrown"}, "Normal ends only by overthrow")


func _test_openings() -> void:
	var normal := Slot.start("normal")
	var crisis := Slot.start("crisis")
	_eq(normal.political, _values(10, 60), "Normal opens at U10 L60")
	_eq(crisis.political, _values(92, 25), "Political crisis opens at U92 L25")
	for slot: Slot in [normal, crisis]:
		_eq(Climate.date_label(slot.climate()), "March 1250", slot.scenario + " opens in March 1250")
		_eq([slot.climate().severity, Climate.view(slot.calendar, 2).severity, Climate.view(slot.calendar, 3).severity],
			["normal", "normal", "mild"], slot.scenario + " has the P6 Normal spring")
		_check(slot.rng != slot.town.rng and slot.rng.get_draw_count() == 0, slot.scenario + " owns a separate, unused political stream")
		_eq(slot.objective, {"met": 0, "status": "active"}, slot.scenario + " objective")
	_eq(crisis.town.population, {"adults": 16, "children": 20, "elderly": 12}, "crisis people")
	_eq([crisis.town.housing_units, crisis.town.stocks, crisis.town.assignments],
		[12, {"coin": 40, "food": 1, "stone": 10, "wood": 0}, {"food": 2, "stone": 13, "wood": 1}], "crisis homes, stores and jobs")
	_check(crisis.town.validate().is_empty(), "crisis town is a valid P4 opening")
	var p6 := P6Slot.opening("normal")
	_eq(normal.town.to_opening(), p6.town.to_opening(), "Normal is the P6 Normal town")


## Seals slot with kind; returns [next slot, record].
func _seal(kind: Kind, slot: Slot, edits: Dictionary) -> Array:
	var errors: Array[String] = []
	var plan: Variant = kind.open_plan(slot, errors)
	if not edits.is_empty():
		_check(plan.apply_edits(edits, errors), "edits accepted %s" % [errors])
	var step: Variant = kind.resolve(slot, plan.freeze())
	_check(step.is_ok(), "month resolves %s" % [step.get_errors() if not step.is_ok() else []])
	return [step.get_state(), step.get_outcome().record]


func _test_crisis_routes() -> void:
	var kind := Kind.new("crisis")
	var slot: Slot = kind.make_initial_state()
	var rows := []
	var stocks := []
	for i in 5:
		var sealed := _seal(kind, slot, PREPARED if i == 0 else {})
		var record: Dictionary = sealed[1]
		slot = sealed[0]
		var month := slot.politics
		rows.append([month.unrest_after, month.legitimacy_after, month.risk_bp, month.roll, month.overthrown, slot.objective.met, slot.objective.status])
		stocks.append([record.needs.food.unmet, record.needs.heating.unmet, record.migration.overcrowded_by, slot.town.stocks.food, slot.town.stocks.wood])
	_eq(rows, [
		[86, 26, 140, 1783, false, 0, "active"],
		[80, 27, 47, 3097, false, 0, "active"],
		[74, 28, 0, 5824, false, 1, "active"],
		[68, 29, 0, 9955, false, 2, "active"],
		[62, 30, 0, 6955, false, 3, "complete"],
	], "prepared route crosses 86, 80, 74, 68, 62 and completes")
	_eq((stocks.slice(0, 3) as Array), [[0, 0, 0, 6, 7], [0, 0, 0, 11, 14], [0, 0, 0, 20, 23]], "prepared spring is fully supplied with exact stores")
	var supplied := true
	for entry in stocks:
		supplied = supplied and entry[0] == 0 and entry[1] == 0 and entry[2] == 0
	_check(supplied, "every prepared month is fully supplied, housing included")
	_eq(Climate.date_label(slot.climate()), "August 1250", "challenge completes at the opening of August 1250")
	_eq(slot.rng.get_draw_count(), 5, "five Seals, five rolls")
	_eq(slot.town.rng.to_dict(), RngScript.from_seed(42, 54).to_dict(), "the P4 town stream is never drawn")
	# Deliberately unchanged: the first Seal is short of food and heat.
	var bad: Slot = kind.make_initial_state()
	var bad_sealed := _seal(kind, bad, {})
	bad = bad_sealed[0]
	var bad_record: Dictionary = bad_sealed[1]
	_eq([bad_record.needs.food.unmet, bad_record.needs.food.required, bad_record.needs.heating.unmet, bad_record.needs.heating.required], [10, 15, 3, 5], "unchanged March shortages")
	var bad_month := bad.politics
	_eq([bad_month.food_bp, bad_month.heating_bp, bad_month.base, bad_month.target, bad_month.unrest_after, bad_month.legitimacy_after, bad_month.risk_bp, bad_month.roll, bad_month.overthrown],
		[6666, 6000, 10866, 100, 100, 25, 4063, 1783, true], "unchanged plan is overthrown at its first Seal")
	_eq(bad.objective, {"met": 0, "status": "overthrown"}, "overthrow ends the attempt")
	# Late but real recovery: the same opening survives a cautious first month.
	var cautious: Slot = kind.make_initial_state()
	var sealed_cautious := _seal(kind, cautious, {"assign_food": 8, "assign_stone": 0, "assign_wood": 8})
	_check((sealed_cautious[0] as Slot).politics.risk_bp > 0, "every crisis route carries a nonzero first-month chance")


func _test_forecast_draws_nothing() -> void:
	var kind := Kind.new("crisis")
	var slot: Slot = kind.make_initial_state()
	var errors: Array[String] = []
	var plan: Variant = kind.open_plan(slot, errors)
	var first := Kind.project_politics(slot, kind.project(slot, plan.freeze()))
	for value in [3, 5, 7, 9, 10]:
		plan.apply_edits({"assign_stone": 0, "assign_food": value, "assign_wood": 16 - value}, errors)
		Kind.project_politics(slot, kind.project(slot, plan.freeze()))
	plan.apply_edits({"assign_food": 2, "assign_stone": 13, "assign_wood": 1}, errors)
	_eq(JSON.stringify(Kind.project_politics(slot, kind.project(slot, plan.freeze())), "", true), JSON.stringify(first, "", true), "same plan, same projection")
	_eq(slot.rng.get_draw_count(), 0, "forecasts never draw a political roll")
	_eq([first.roll, first.overthrown], [0, false], "a projection has no roll and no result")


func _test_replay() -> void:
	var result := Replay.run()
	_check(result.complete and result.agree, "repeated P7 replay complete and identical %s" % [result.errors])
	_eq(result.routes.prepared.status, "complete", "replay prepared route completes")
	_eq(result.routes.unchanged.status, "overthrown", "replay unchanged route is overthrown")
	_eq(result.routes.unchanged.counts.months, 1, "unchanged route ends at its first Seal")
	_check(result.routes.normal.counts.months > 0, "Normal months replayed")
	_check(result.routes.normal.draws >= result.routes.normal.counts.months, "a roll for every Normal month")
	print("P7 political replay SHA-256 ", result.sha256)
