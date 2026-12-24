extends SceneTree
## Headless P3 workforce/production/population/housing tests: state, wire
## format, plan, forecast, simulation, resolver and the pure 100-month replay
## (no storage, no UI).
##
##   godot --headless --path . --script res://tests/test_p3_rules.gd
##
## Exit code 0 when every check passes, 1 otherwise.

const StateScript := preload("res://domain/p3_month_state.gd")
const RulesScript := preload("res://domain/p3_rules.gd")
const WireScript := preload("res://domain/p2_wire.gd")
const PlanScript := preload("res://domain/p3_plan.gd")
const ForecastScript := preload("res://domain/p3_forecast.gd")
const ResolverScript := preload("res://domain/p3_resolver.gd")
const FrozenPlanScript := preload("res://domain/frozen_plan.gd")
const MonthStateScript := preload("res://domain/month_state.gd")
const P2StateScript := preload("res://domain/p2_month_state.gd")
const ReplayScript := preload("res://app/p3_replay_diagnostic.gd")

const INT64_MAX := 9223372036854775807

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_test_fixture_and_round_trip()
	_test_state_strict()
	_test_plan_basics()
	_test_plan_rejects()
	_test_production_linear_and_no_double_count()
	_test_overassignment_hard_guard()
	_test_labor_conservation_and_housing_workers()
	_test_housing_costs_once_and_insufficient()
	_test_default_protection_vs_override()
	_test_override_not_inherited()
	_test_priority_order()
	_test_background_shortfall()
	_test_needs_scale_with_population()
	_test_migration_thresholds()
	_test_no_retroactive_workforce()
	_test_apportion()
	_test_workforce_reduction()
	_test_forecast_matches_seal()
	_test_resolve_rejects()
	_test_integer_bounds()
	_test_month1_values()
	_test_summary_and_warnings()
	_test_replay_100_months()
	print("test_p3_rules: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


# --- Harness ------------------------------------------------------------------

func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + label)


func _check_eq(actual: Variant, expected: Variant, label: String) -> void:
	_checks += 1
	if actual != expected:
		_failures += 1
		printerr("FAIL: %s\n  expected: %s\n  actual:   %s" % [label, expected, actual])


func _canon(value: Variant) -> String:
	return JSON.stringify(value, "", true)


func _any_contains(lines: Array[String], fragment: String) -> bool:
	for line in lines:
		if line.contains(fragment):
			return true
	return false


func _open(baseline: StateScript) -> PlanScript:
	var errors: Array[String] = []
	var plan := PlanScript.from_baseline(baseline, errors)
	if plan == null:
		printerr("could not open plan: ", errors)
	return plan


func _edit(plan: PlanScript, edits: Dictionary) -> bool:
	var errors: Array[String] = []
	return plan.apply_edits(edits, errors)


## Complete choices: the baseline's standing assignments and claims, no
## override, plus edits (not checked against the workforce limit).
func _choices(baseline: StateScript, edits: Dictionary) -> Dictionary:
	var choices := RulesScript.baseline_choices(baseline.assignments, baseline.claims)
	for id in edits:
		choices[id] = edits[id]
	return choices


func _frozen(baseline: StateScript, edits: Dictionary) -> FrozenPlanScript:
	return FrozenPlanScript.create(baseline.run_id, baseline.month, baseline.generation, _choices(baseline, edits))


func _record(baseline: StateScript, edits: Dictionary) -> Dictionary:
	var forecast := ForecastScript.project(baseline, _frozen(baseline, edits))
	if not forecast.is_ok():
		printerr("forecast failed: ", forecast.get_errors())
	return forecast.get_record()


## Records a check that a record exists; callers return early when false.
func _ok(record: Dictionary, label: String) -> bool:
	_check(not record.is_empty(), label + ": month simulated")
	return not record.is_empty()


func _assign(food: int, stone: int, wood: int) -> Dictionary:
	return {"assign_food": food, "assign_stone": stone, "assign_wood": wood}


func _people(adults: int, children: int, elderly: int) -> Dictionary:
	return {"adults": adults, "children": children, "elderly": elderly}


func _claim(claim: String, resource: String, amount: int, priority: String) -> Dictionary:
	return {claim + "_resource": resource, claim + "_amount": amount, claim + "_priority": priority}


func _merge(a: Dictionary, b: Dictionary) -> Dictionary:
	var out := a.duplicate()
	for key in b:
		out[key] = b[key]
	return out


## Fixture with the given stocks and people, nobody assigned, no background
## flow, no needs, ample housing without demand and no migration; tests
## switch on what they need.
func _bare_state(stocks: Dictionary, people: Dictionary) -> StateScript:
	var state := StateScript.make_fixture()
	for r in RulesScript.RESOURCE_IDS:
		state.stocks[r] = stocks.get(r, 0)
	state.population = people.duplicate()
	state.assignments = {"food": 0, "stone": 0, "wood": 0}
	state.housing_units = 1000
	var inputs: Dictionary = state.fixture_inputs
	inputs["background_flow"] = {"coin": 0, "food": 0, "stone": 0, "wood": 0}
	inputs["need_per_100_people"] = {"food": 0, "heating": 0}
	inputs["immigration_max_per_month"] = 0
	inputs["emigration_max_per_month"] = 0
	return state


## Migration test state: needs met from ample stock, no housing built,
## immigration up to 3 and emigration up to 4 a month.
func _mig_state(adults: int, children: int, elderly: int, units: int) -> StateScript:
	var state := _bare_state({"food": 1000, "stone": 1000, "wood": 1000}, _people(adults, children, elderly))
	state.housing_units = units
	state.fixture_inputs["need_per_100_people"] = {"food": 30, "heating": 10}
	state.fixture_inputs["housing_max_units_per_month"] = 0
	state.fixture_inputs["immigration_max_per_month"] = 3
	state.fixture_inputs["emigration_max_per_month"] = 4
	return state


## Moves a state to a later month with a hardship streak (streak < month).
func _at(state: StateScript, month: int, streak: int) -> StateScript:
	state.month = month
	state.generation = month - 1
	state.hardship_streak = streak
	return state


# --- State --------------------------------------------------------------------

func _test_fixture_and_round_trip() -> void:
	var state := StateScript.make_fixture()
	_check(state.validate().is_empty(), "P3 fixture validates")
	var text := state.to_json_text()
	_check(text.contains("\"run_kind\":\"p3_workforce\""), "state carries explicit run kind")
	_check(text.contains("\"format\":\"towngame.p3_month_state\""), "state carries P3 format")
	_check(not text.contains("sample_") and not text.contains("routine_flow") and not text.contains("households"), "P3 state contains no P1/P2 fields")
	_check(text.contains("\"adults\":\"24\"") and text.contains("\"wood\":\"30\""), "counts serialized as decimal strings")
	_check_eq(_canon(state.fixture_inputs["background_flow"]), _canon({"coin": 3, "food": 0, "stone": 0, "wood": 0}), "background flow does not repeat job production")
	var errors: Array[String] = []
	var reloaded := StateScript.from_json_text(text, errors)
	_check(reloaded != null and errors.is_empty() and reloaded.equals(state), "state JSON round trip")
	_check_eq(reloaded.to_json_text() if reloaded != null else "", text, "round trip is byte-identical")
	_check_eq(StateScript.make_fixture().to_json_text(), text, "fixture serialization is stable")
	var keys := (JSON.parse_string(text) as Dictionary).keys()
	var sorted := keys.duplicate()
	sorted.sort()
	_check_eq(keys, sorted, "serialized keys in sorted order")

	var copy := state.duplicate_state()
	copy.stocks["wood"] = 1
	copy.population["adults"] = 99
	copy.assignments["food"] = 0
	copy.claims["claim_a"]["amount"] = 9
	copy.fixture_inputs["job_capacity"]["food"] = 1
	copy.rng.next_u32()
	_check_eq(state.to_json_text(), text, "duplicate_state is a deep, independent copy")


func _test_state_strict() -> void:
	for label in STATE_MUTATIONS:
		var d := StateScript.make_fixture().to_dict()
		_mutate_state(label, d)
		var errors: Array[String] = []
		var parsed := StateScript.from_dict(JSON.parse_string(JSON.stringify(d)), errors)
		_check(parsed == null and not errors.is_empty(), "state rejects " + label)

	var errors: Array[String] = []
	_check(StateScript.from_dict(P2StateScript.make_fixture().to_dict(), errors) == null, "P2 state is not loaded as a P3 state")
	errors = []
	_check(StateScript.from_dict(MonthStateScript.make_fixture().to_dict(), errors) == null, "P1 state is not loaded as a P3 state")
	errors = []
	_check(P2StateScript.from_dict(StateScript.make_fixture().to_dict(), errors) == null, "P3 state is not loaded as a P2 state")
	errors = []
	_check(MonthStateScript.from_dict(StateScript.make_fixture().to_dict(), errors) == null, "P3 state is not loaded as a P1 state")
	errors = []
	_check(StateScript.from_json_text("{not json", errors) == null and not errors.is_empty(), "invalid JSON rejected")

	var bad := StateScript.make_fixture()
	bad.population["adults"] = 13
	_check(_any_contains(bad.validate(), "adults available"), "over-assigned baseline invalid in memory")
	bad = StateScript.make_fixture()
	bad.assignments["food"] = 8.0
	_check(not bad.validate().is_empty(), "float assignment invalid in memory")
	bad = StateScript.make_fixture()
	bad.population["infants"] = 1
	_check(not bad.validate().is_empty(), "unknown group invalid in memory")
	bad = StateScript.make_fixture()
	bad.hardship_streak = 1
	_check(not bad.validate().is_empty(), "streak above sealed months invalid in memory")


const STATE_MUTATIONS := [
	"extra key", "missing key", "numeric month", "leading zero", "negative stock", "stock above max",
	"unknown resource", "missing group", "unknown group", "numeric adults", "float text", "negative children",
	"population above max", "assignment above capacity", "assignments above adults", "unknown job",
	"missing job", "streak negative", "streak above month", "inputs missing", "inputs extra",
	"residents zero", "emigration threshold zero", "flow above limit", "capacity above max",
	"override stored", "run kind", "format", "schema", "rng missing", "bad run id", "housing above max",
	"claim bad priority", "p2 routine flow", "bool as count", "households field",
]


func _mutate_state(label: String, d: Dictionary) -> void:
	match label:
		"extra key":
			d["note"] = "x"
		"missing key":
			d.erase("population")
		"numeric month":
			d["month"] = 1
		"leading zero":
			d["month"] = "01"
		"negative stock":
			d["stocks"]["wood"] = "-1"
		"stock above max":
			d["stocks"]["wood"] = str(RulesScript.STOCK_MAX + 1)
		"unknown resource":
			d["stocks"]["iron"] = "1"
		"missing group":
			d["population"].erase("elderly")
		"unknown group":
			d["population"]["infants"] = "1"
		"numeric adults":
			d["population"]["adults"] = 24
		"float text":
			d["population"]["adults"] = "24.0"
		"negative children":
			d["population"]["children"] = "-1"
		"population above max":
			d["population"]["adults"] = str(RulesScript.POPULATION_MAX + 1)
		"assignment above capacity":
			d["fixture_inputs"]["job_capacity"]["stone"] = "1"
		"assignments above adults":
			d["population"]["adults"] = "13"
		"unknown job":
			d["assignments"]["iron"] = "0"
		"missing job":
			d["assignments"].erase("wood")
		"streak negative":
			d["hardship_streak"] = "-1"
		"streak above month":
			d["hardship_streak"] = "1"
		"inputs missing":
			d["fixture_inputs"].erase("residents_per_unit")
		"inputs extra":
			d["fixture_inputs"]["birth_rate"] = "1"
		"residents zero":
			d["fixture_inputs"]["residents_per_unit"] = "0"
		"emigration threshold zero":
			d["fixture_inputs"]["emigration_after_hardship_months"] = "0"
		"flow above limit":
			d["fixture_inputs"]["background_flow"]["coin"] = str(RulesScript.FLOW_LIMIT + 1)
		"capacity above max":
			d["fixture_inputs"]["job_capacity"]["food"] = str(RulesScript.JOB_CAPACITY_MAX + 1)
		"override stored":
			d["claims"]["claim_a"]["reserve"] = false
		"run kind":
			d["run_kind"] = "p2_resources"
		"format":
			d["format"] = "towngame.p2_month_state"
		"schema":
			d["schema_version"] = "2"
		"rng missing":
			d["rng"] = null
		"bad run id":
			d["run_id"] = "Bad Run"
		"housing above max":
			d["housing_units"] = str(RulesScript.HOUSING_MAX + 1)
		"claim bad priority":
			d["claims"]["claim_a"]["priority"] = "urgent"
		"p2 routine flow":
			d["fixture_inputs"]["routine_flow"] = d["fixture_inputs"]["background_flow"]
			d["fixture_inputs"].erase("background_flow")
		"bool as count":
			d["assignments"]["food"] = true
		"households field":
			d["households"] = "12"


# --- Plan ---------------------------------------------------------------------

func _test_plan_basics() -> void:
	_check_eq(RulesScript.choice_ids(), [
		"assign_food", "assign_stone", "assign_wood",
		"claim_a_amount", "claim_a_priority", "claim_a_reserve", "claim_a_resource",
		"claim_b_amount", "claim_b_priority", "claim_b_reserve", "claim_b_resource",
	] as Array[String], "P3 choice ids in stable order")
	_check_eq(RulesScript.subpage_ids(), ["claims", "protection", "workforce"] as Array[String], "P3 subpages")
	_check_eq(RulesScript.ids_on_subpage("workforce"), ["assign_food", "assign_stone", "assign_wood"] as Array[String], "assignment ids on workforce subpage")
	_check_eq(RulesScript.ids_on_subpage("protection"), ["claim_a_reserve", "claim_b_reserve"] as Array[String], "override ids on protection subpage")

	var baseline := StateScript.make_fixture()
	var plan := _open(baseline)
	if plan == null:
		_check(false, "plan opens on P3 fixture")
		return
	_check_eq(_canon(plan.get_values()), _canon(_merge(_assign(8, 2, 4), {
		"claim_a_amount": 0, "claim_a_priority": "normal", "claim_a_reserve": false, "claim_a_resource": "wood",
		"claim_b_amount": 0, "claim_b_priority": "low", "claim_b_reserve": false, "claim_b_resource": "stone",
	})), "plan starts at standing assignments and claims with default protection")
	_check(not plan.has_pending_changes() and not plan.can_undo() and not plan.has_override(), "new plan is clean")
	_check_eq([plan.get_workforce(), plan.get_unassigned()], [24, 10], "workforce 24, unassigned 10")

	_check(_edit(plan, {"assign_food": 12}), "assignment edit accepted")
	_check_eq(plan.get_unassigned(), 6, "unassigned follows the plan")
	_check_eq(plan.pending_changes(), [{"id": "assign_food", "from": 8, "to": 12}], "pending assignment change")
	_check(_edit(plan, _merge(_claim("claim_a", "food", 5, "high"), {"claim_a_reserve": true})), "claim and override edit accepted")
	var errors: Array[String] = []
	_check(plan.reset_subpage("workforce", errors), "reset workforce")
	_check(plan.get_value("assign_food") == 8 and plan.has_override(), "reset workforce restores assignments only")
	_check(plan.undo() and plan.get_value("assign_food") == 12, "undo reset workforce")
	_check(plan.reset_subpage("protection", errors) and not plan.has_override(), "restore default protection")
	plan.reset_all()
	_check(not plan.has_pending_changes(), "reset all clears pending")
	_check(plan.undo() and plan.get_value("assign_food") == 12 and plan.get_value("claim_a_amount") == 5, "reset all is undoable")
	_check(not plan.reset_subpage("gamma", errors) and not errors.is_empty(), "unknown subpage rejected")
	_check(plan.get_baseline().equals(baseline), "baseline unchanged by edits/resets/undo")

	for i in PlanScript.MAX_UNDO + 10:
		_edit(plan, {"assign_stone": 1 + (i % 2)})
	_check_eq(plan.get_undo_depth(), PlanScript.MAX_UNDO, "undo history capped")
	plan.reset_all()
	_check(not plan.has_pending_changes(), "pending still exact after cap")


func _expect_edit_rejected(plan: PlanScript, edits: Dictionary, label: String, fragment: String = "") -> void:
	var before := _canon(plan.get_values())
	var depth := plan.get_undo_depth()
	var errors: Array[String] = []
	_check(not plan.apply_edits(edits, errors) and not errors.is_empty(), "edit rejected: " + label)
	if not fragment.is_empty():
		_check(_any_contains(errors, fragment), "rejection explains '%s': %s" % [fragment, label])
	_check_eq(_canon(plan.get_values()), before, "rejected edit changes nothing: " + label)
	_check_eq(plan.get_undo_depth(), depth, "rejected edit not recorded: " + label)


func _test_plan_rejects() -> void:
	var plan := _open(StateScript.make_fixture())
	_expect_edit_rejected(plan, {}, "empty command")
	_expect_edit_rejected(plan, {"assign_iron": 1}, "unknown job")
	_expect_edit_rejected(plan, {"assign_": 1}, "empty job")
	_expect_edit_rejected(plan, {"adults": 30}, "population is not editable")
	_expect_edit_rejected(plan, {"housing_units": 20}, "housing is not editable")
	_expect_edit_rejected(plan, {"wood": 5}, "stock is not editable")
	_expect_edit_rejected(plan, {5: 1}, "non-string id")
	_expect_edit_rejected(plan, {"assign_food": -1}, "negative workers")
	_expect_edit_rejected(plan, {"assign_food": 5.0}, "float workers")
	_expect_edit_rejected(plan, {"assign_food": "5"}, "string workers")
	_expect_edit_rejected(plan, {"assign_food": true}, "bool workers")
	_expect_edit_rejected(plan, {"assign_food": null}, "null workers")
	_expect_edit_rejected(plan, {"assign_food": RulesScript.JOB_CAPACITY_MAX + 1}, "workers above any capacity")
	_expect_edit_rejected(plan, {"claim_a_priority": "urgent"}, "unknown priority")
	_expect_edit_rejected(plan, {"claim_a_reserve": 1}, "int override")

	# Workforce boundary: 24 adults, 2 stone and 4 wood assigned.
	_check(_edit(plan, {"assign_food": 18}), "assigning exactly every adult accepted")
	_check_eq(plan.get_unassigned(), 0, "no unassigned adults at the boundary")
	_expect_edit_rejected(plan, {"assign_food": 19}, "one worker more than adults", "only 24 adults available")
	_expect_edit_rejected(plan, {"assign_wood": 12}, "raising a job while others are full", "adults available")
	_check(_edit(plan, {"assign_food": 10, "assign_wood": 12}), "moving workers in one multi-edit accepted")
	_check_eq(plan.get_unassigned(), 0, "moved workers keep the total")
	_expect_edit_rejected(plan, {"assign_food": 0, "assign_wood": 13, "assign_stone": 12}, "multi-edit above adults", "adults available")
	_expect_edit_rejected(plan, {"assign_food": 1, "claim_b_priority": "urgent"}, "one invalid value in multi-edit")
	_check(plan.undo() and plan.get_value("assign_food") == 18, "undo returns to a valid recorded plan")

	# Capacity boundary with plenty of adults.
	var roomy := StateScript.make_fixture()
	roomy.population["adults"] = 100
	roomy.fixture_inputs["job_capacity"]["food"] = 5
	roomy.assignments["food"] = 5
	var roomy_plan := _open(roomy)
	_check(roomy_plan != null and _edit(roomy_plan, {"assign_food": 5}), "assignment at capacity accepted")
	_expect_edit_rejected(roomy_plan, {"assign_food": 6}, "assignment above capacity", "only 5 places")
	_check(_edit(roomy_plan, {"assign_food": 0}), "zero workers accepted")

	var empty := _bare_state({}, _people(0, 3, 2))
	var empty_plan := _open(empty)
	_check(empty_plan != null and empty_plan.get_workforce() == 0, "town without adults opens a plan")
	_expect_edit_rejected(empty_plan, {"assign_food": 1}, "no adults to assign", "only 0 adults")


# --- Production ---------------------------------------------------------------

func _test_production_linear_and_no_double_count() -> void:
	var state := _bare_state({}, _people(10, 0, 0))
	var rec := _record(state, {})
	if not _ok(rec, "zero workers"):
		return
	for r in RulesScript.RESOURCE_IDS:
		_check_eq([rec["ledger"][r]["production"], rec["ledger"][r]["closing"]], [0, 0], "zero workers produce no %s" % r)
	_check_eq(_canon(rec["workforce"]["output"]), _canon({"food": 0, "stone": 0, "wood": 0}), "zero output per job")

	rec = _record(state, _assign(5, 3, 2))
	if not _ok(rec, "staffed jobs"):
		return
	_check_eq(_canon(rec["workforce"]["output"]), _canon({"food": 10, "stone": 3, "wood": 4}), "output = workers * output per worker")
	_check_eq([rec["ledger"]["food"]["closing"], rec["ledger"]["stone"]["closing"], rec["ledger"]["wood"]["closing"], rec["ledger"]["coin"]["closing"]],
		[10, 3, 4, 0], "staffed output enters stock once; coin has no job")
	var more := _record(state, _assign(6, 3, 1))
	if not _ok(more, "one more food worker"):
		return
	_check_eq(more["ledger"]["food"]["closing"] - rec["ledger"]["food"]["closing"], 2, "one more worker adds exactly the output per worker")

	var flowing := _bare_state({"food": 7}, _people(10, 0, 0))
	flowing.fixture_inputs["background_flow"]["food"] = 5
	var both := _record(flowing, _assign(5, 0, 0))
	if not _ok(both, "background plus production"):
		return
	var food: Dictionary = both["ledger"]["food"]
	_check_eq([food["opening"], food["background_applied"], food["production"], food["closing"]], [7, 5, 10, 22], "background and job output each counted once")
	_check_eq(food["closing"], food["opening"] + food["background_applied"] + food["production"] - food["household_topup"] - food["claims_paid"] - food["housing_paid"], "ledger identity with production")

	var at_cap := _bare_state({}, _people(40, 0, 0))
	var capped := _record(at_cap, _assign(30, 0, 0))
	if not _ok(capped, "job at capacity"):
		return
	_check_eq(capped["workforce"]["output"]["food"], 60, "linear output up to capacity")
	var zero_rate := _bare_state({}, _people(10, 0, 0))
	zero_rate.fixture_inputs["job_output_per_worker"]["stone"] = 0
	var none := _record(zero_rate, _assign(0, 5, 0))
	if _ok(none, "zero output rate"):
		_check_eq(none["ledger"]["stone"]["production"], 0, "zero output per worker produces nothing")

	# Household top-ups only charge the unmet need, never private consumption again.
	var fed := _bare_state({"food": 0}, _people(10, 0, 0))
	fed.fixture_inputs["need_per_100_people"]["food"] = 30
	var topup := _record(fed, _assign(5, 0, 0))
	if _ok(topup, "top-up from production"):
		_check_eq([topup["needs"]["food"]["required"], topup["ledger"]["food"]["household_topup"], topup["ledger"]["food"]["closing"]], [3, 3, 7],
			"unmet need 3 topped up once from 10 produced")


func _test_overassignment_hard_guard() -> void:
	var baseline := StateScript.make_fixture()
	for case in [[_assign(19, 2, 4), "adults available"], [_assign(31, 0, 0), "places"], [_assign(0, 0, 41), "places"]]:
		var frozen := _frozen(baseline, case[0])
		var forecast := ForecastScript.project(baseline, frozen)
		_check(not forecast.is_ok() and _any_contains(forecast.get_errors(), case[1]), "forecast refuses overassignment %s" % [case[0]])
		var resolution := ResolverScript.resolve(baseline, frozen)
		_check(not resolution.is_ok() and resolution.get_state() == null, "seal refuses overassignment %s" % [case[0]])
	var errors: Array[String] = []
	var direct := RulesScript.simulate(baseline.stocks, baseline.housing_units, baseline.population, 0, baseline.fixture_inputs,
		{"food": 25, "stone": 0, "wood": 0}, baseline.claims, {"claim_a": false, "claim_b": false}, errors)
	_check(direct.is_empty() and _any_contains(errors, "adults available"), "simulation itself enforces the hard limit")
	var exact := _record(baseline, _assign(18, 2, 4))
	_check(not exact.is_empty(), "assigning every adult is allowed")


func _test_labor_conservation_and_housing_workers() -> void:
	var baseline := StateScript.make_fixture()
	var rec := _record(baseline, {})
	if not _ok(rec, "fixture month"):
		return
	var w: Dictionary = rec["workforce"]
	_check_eq([w["available"], w["assigned_total"], w["housing_workers"], w["idle"]], [24, 14, 3, 7], "fixture: 14 assigned, 3 build housing, 7 idle")
	_check_eq(w["assigned_total"] + w["housing_workers"] + w["idle"], w["available"], "labor conservation")
	_check_eq(_canon(w["assigned"]), _canon({"food": 8, "stone": 2, "wood": 4}), "housing never moves assigned workers")

	var full := _record(baseline, _assign(18, 2, 4))
	if not _ok(full, "everyone assigned"):
		return
	_check_eq([full["housing"]["desired"], full["housing"]["built"], full["workforce"]["housing_workers"], full["workforce"]["idle"]], [1, 0, 0, 0], "no idle workers: housing waits")
	_check_eq(full["housing"]["limited_by"], ["workers"], "housing limited by free workers")
	_check_eq([full["ledger"]["wood"]["housing_paid"], full["ledger"]["stone"]["housing_paid"]], [0, 0], "unbuilt housing charges nothing")
	_check_eq(full["workforce"]["assigned_total"], 24, "assignments untouched when housing lacks workers")

	var two_idle := _record(baseline, _assign(16, 2, 4))
	if _ok(two_idle, "two idle"):
		_check_eq([two_idle["housing"]["built"], two_idle["workforce"]["idle"]], [0, 2], "2 idle workers cannot build a 3-worker unit")

	var state := StateScript.make_fixture()
	state.housing_units = 9
	var six_idle := _record(state, _assign(12, 2, 4))
	if _ok(six_idle, "six idle"):
		_check_eq([six_idle["housing"]["desired"], six_idle["housing"]["built"], six_idle["workforce"]["housing_workers"], six_idle["workforce"]["idle"]],
			[2, 2, 6, 0], "6 idle workers build 2 units")
		_check_eq([six_idle["housing"]["workers_needed"], six_idle["housing"]["workers_used"], six_idle["housing"]["workers_available"]], [6, 6, 6], "housing worker accounting")


func _housing_state(stocks: Dictionary) -> StateScript:
	# 10 adults, no homes: 3 needed + 1 vacancy target, desired 2 (monthly limit).
	var state := _bare_state(stocks, _people(10, 0, 0))
	state.housing_units = 0
	return state


func _test_housing_costs_once_and_insufficient() -> void:
	var rec := _record(_housing_state({"wood": 6, "stone": 50}), {})
	if not _ok(rec, "wood-limited housing"):
		return
	var housing: Dictionary = rec["housing"]
	_check_eq([housing["units_needed"], housing["vacancy_target"], housing["desired"], housing["built"]], [3, 1, 2, 1], "6 wood builds 1 of 2 units")
	_check_eq(housing["limited_by"], ["wood"], "limited by wood")
	_check_eq(_canon(housing["materials"]["wood"]), _canon({"needed": 8, "paid": 4}), "wood needed vs consumed")
	_check_eq(_canon(housing["materials"]["stone"]), _canon({"needed": 4, "paid": 2}), "stone needed vs consumed")
	_check_eq([housing["workers_needed"], housing["workers_used"]], [6, 3], "workers needed vs used")
	_check_eq([rec["ledger"]["wood"]["closing"], rec["ledger"]["stone"]["closing"], housing["units_after"]], [2, 48, 1], "one whole unit charged once")

	var poor := _record(_housing_state({"wood": 3, "stone": 50}), {})
	if _ok(poor, "unaffordable housing"):
		_check_eq([poor["housing"]["built"], poor["housing"]["materials"]["wood"]["paid"], poor["housing"]["materials"]["stone"]["paid"]], [0, 0, 0], "no partial-unit charge")
		_check_eq([poor["ledger"]["wood"]["closing"], poor["ledger"]["stone"]["closing"], poor["housing"]["units_after"]], [3, 50, 0], "stock and housing kept when not feasible")
		_check(_any_contains(RulesScript.describe_warnings(poor), "0 of 2 new homes can be built; not enough wood"), "unaffordable housing explained")

	var both := _housing_state({"wood": 5, "stone": 50})
	var busy := _record(both, _assign(8, 0, 0))
	if _ok(busy, "workers and wood limited"):
		_check_eq(busy["housing"]["limited_by"], ["wood", "workers"], "several limits in stable order")
		_check_eq(busy["housing"]["built"], 0, "2 idle workers: most restrictive limit applies")

	var state := _housing_state({"wood": 9, "stone": 50})
	var plan := _open(state)
	var forecast := ForecastScript.project(state, plan.freeze())
	_check_eq(state.stocks["wood"], 9, "forecast debits nothing")
	var resolution := ResolverScript.resolve(state, plan.freeze())
	if not resolution.is_ok():
		_check(false, "housing month resolves")
		return
	var next := resolution.get_state()
	_check_eq([next.stocks["wood"], next.stocks["stone"], next.housing_units], [1, 46, 2], "2 units debited exactly once on seal")
	_check_eq(forecast.get_closing_stocks()["wood"], 1, "forecast showed the same single debit")
	var after := _record(next, {})
	if _ok(after, "month after housing"):
		_check_eq([after["ledger"]["wood"]["opening"], after["housing"]["units_before"]], [1, 2], "next month opens from the debited stock and built units")

	var housed := _record(_bare_state({"wood": 50, "stone": 50}, _people(10, 0, 0)), {})
	if _ok(housed, "no demand"):
		_check_eq([housed["housing"]["desired"], housed["housing"]["limited_by"]], [0, []], "no housing demand with ample homes")


# --- Protection and priority (P2 contract) ------------------------------------

## Approved P2 example on P3: 8 wood, heating need 6 (60 people at 10 per
## 100), competing claim 5.
func _protection_state() -> StateScript:
	var state := _bare_state({"wood": 8}, _people(20, 20, 20))
	state.fixture_inputs["need_per_100_people"]["heating"] = 10
	return state


func _test_default_protection_vs_override() -> void:
	var state := _protection_state()
	var claim := _claim("claim_a", "wood", 5, "normal")
	var by_default := _record(state, claim)
	if not _ok(by_default, "default protection"):
		return
	_check_eq([by_default["needs"]["heating"]["required"], by_default["needs"]["heating"]["supplied"], by_default["needs"]["heating"]["unmet"]], [6, 6, 0], "default: heating protected first")
	_check_eq([by_default["claims"]["claim_a"]["paid"], by_default["claims"]["claim_a"]["short"]], [2, 3], "default: claim gets the remaining 2")
	_check_eq([by_default["ledger"]["wood"]["household_topup"], by_default["ledger"]["wood"]["claims_paid"], by_default["ledger"]["wood"]["closing"]], [6, 2, 0], "default ledger")
	_check_eq(by_default["allocation_order"], ["need_food", "need_heating", "housing", "claim_a", "claim_b"], "default allocation order")
	_check(not by_default["migration"]["hardship"], "default: no hardship")

	var override := _record(state, _merge(claim, {"claim_a_reserve": true}))
	if not _ok(override, "override"):
		return
	_check_eq([override["needs"]["heating"]["supplied"], override["needs"]["heating"]["unmet"], override["needs"]["heating"]["diverted_by_override"]], [3, 3, 3], "override: heating short 3, diverted 3")
	_check_eq([override["claims"]["claim_a"]["paid"], override["claims"]["claim_a"]["reserved"]], [5, true], "override: claim gets 5")
	_check_eq(override["ledger"]["wood"]["closing"], 0, "override: closing wood 0")
	_check_eq(override["override_claims"], ["claim_a"], "override listed")
	_check_eq(override["allocation_order"], ["claim_a", "need_food", "need_heating", "housing", "claim_b"], "override allocation order")
	_check(override["migration"]["hardship"] and override["migration"]["hardship_streak_after"] == 1, "override hardship counts toward the streak")
	var lines := RulesScript.describe_warnings(override)
	_check(_any_contains(lines, "Heating: households are short 3 of 6 wood") and _any_contains(lines, "3 of it is set aside"), "override hardship quantified")

	var plenty := _bare_state({"wood": 20}, _people(20, 20, 20))
	plenty.fixture_inputs["need_per_100_people"]["heating"] = 10
	var relaxed := _record(plenty, _merge(claim, {"claim_a_reserve": true}))
	if _ok(relaxed, "override with plenty"):
		_check_eq([relaxed["needs"]["heating"]["diverted_by_override"], relaxed["ledger"]["wood"]["closing"]], [0, 9], "override diverts nothing when stock suffices")

	# Staffed production is available to protection in the same month.
	var producing := _protection_state()
	producing.population = _people(20, 20, 20)
	var helped := _record(producing, _merge(_merge(claim, {"claim_a_reserve": true}), _assign(0, 0, 2)))
	if _ok(helped, "override with wood workers"):
		_check_eq([helped["needs"]["heating"]["supplied"], helped["claims"]["claim_a"]["paid"]], [6, 5], "4 produced wood covers the diverted heating")


func _test_override_not_inherited() -> void:
	var state := _protection_state()
	var plan := _open(state)
	_edit(plan, _merge(_claim("claim_a", "wood", 5, "normal"), _merge({"claim_a_reserve": true}, _assign(3, 0, 0))))
	var resolution := ResolverScript.resolve(state, plan.freeze())
	_check(resolution.is_ok(), "override month resolves")
	if not resolution.is_ok():
		return
	var next := resolution.get_state()
	_check_eq(_canon(next.claims["claim_a"]), _canon({"amount": 5, "priority": "normal", "resource": "wood"}), "claim settings persist")
	_check_eq(_canon(next.assignments), _canon({"food": 3, "stone": 0, "wood": 0}), "assignments persist")
	_check(not next.to_json_text().contains("reserve"), "override is not stored in the baseline")
	var next_plan := _open(next)
	_check(not next_plan.has_override() and not next_plan.has_pending_changes(), "next month starts with default protection")
	_check_eq(resolution.get_outcome()["record"]["override_claims"], ["claim_a"], "outcome records the override")


func _priority_case(a_priority: String, b_priority: String) -> Dictionary:
	# 10 wood; housing wants 1 unit (4 wood); claim_a and claim_b want 4 wood each.
	var state := _bare_state({"wood": 10, "stone": 50}, _people(12, 0, 0))
	state.housing_units = 3
	return _record(state, _merge(_claim("claim_a", "wood", 4, a_priority), _claim("claim_b", "wood", 4, b_priority)))


func _test_priority_order() -> void:
	var rec := _priority_case("high", "normal")
	if not _ok(rec, "priority case"):
		return
	_check_eq([rec["claims"]["claim_a"]["paid"], rec["housing"]["built"], rec["claims"]["claim_b"]["paid"]], [4, 1, 2], "high beats housing; normal claim follows housing")
	rec = _priority_case("normal", "normal")
	_check_eq([rec["housing"]["built"], rec["claims"]["claim_a"]["paid"], rec["claims"]["claim_b"]["paid"]], [1, 4, 2], "normal tie: housing, then claims by id")
	rec = _priority_case("low", "normal")
	_check_eq([rec["housing"]["built"], rec["claims"]["claim_b"]["paid"], rec["claims"]["claim_a"]["paid"]], [1, 4, 2], "low follows normal claims and housing")
	rec = _priority_case("high", "high")
	_check_eq([rec["claims"]["claim_a"]["paid"], rec["claims"]["claim_b"]["paid"], rec["housing"]["built"]], [4, 4, 0], "two high claims starve housing")
	_check_eq([rec["housing"]["limited_by"], rec["ledger"]["wood"]["housing_paid"], rec["workforce"]["housing_workers"]], [["wood"], 0, 0], "starved housing charges nothing and uses no workers")

	var state := _bare_state({"wood": 5}, _people(10, 10, 10))
	state.fixture_inputs["need_per_100_people"]["heating"] = 10
	rec = _record(state, _claim("claim_a", "wood", 10, "high"))
	if _ok(rec, "protection before high"):
		_check_eq([rec["needs"]["heating"]["supplied"], rec["claims"]["claim_a"]["paid"]], [3, 2], "household protection precedes high priority")
	rec = _record(state, _merge(_claim("claim_a", "wood", 10, "low"), {"claim_a_reserve": true}))
	if _ok(rec, "override low"):
		_check_eq([rec["claims"]["claim_a"]["paid"], rec["needs"]["heating"]["supplied"], rec["needs"]["heating"]["diverted_by_override"]], [5, 0, 3], "override applies to a low claim too")


func _test_background_shortfall() -> void:
	var state := _bare_state({"coin": 4, "food": 2}, _people(10, 0, 0))
	state.fixture_inputs["background_flow"]["coin"] = -10
	state.fixture_inputs["background_flow"]["food"] = -10
	var rec := _record(state, _assign(3, 0, 0))
	if not _ok(rec, "background shortfall"):
		return
	var coin: Dictionary = rec["ledger"]["coin"]
	_check_eq([coin["background_applied"], coin["background_shortfall"], coin["closing"]], [-4, 6, 0], "negative flow empties the stock and reports the shortfall")
	var food: Dictionary = rec["ledger"]["food"]
	_check_eq([food["production"], food["background_applied"], food["background_shortfall"], food["closing"]], [6, -8, 2, 0], "shortfall after production; production still recorded once")
	for r in RulesScript.RESOURCE_IDS:
		var e: Dictionary = rec["ledger"][r]
		_check(e["closing"] >= 0, "no negative %s stock" % r)
		_check_eq(e["closing"], e["opening"] + e["background_applied"] + e["production"] - e["household_topup"] - e["claims_paid"] - e["housing_paid"], "ledger identity for %s" % r)
	_check(_any_contains(RulesScript.describe_warnings(rec), "Coin: everyday use is 6 more than the store holds"), "background shortfall explained")


func _test_needs_scale_with_population() -> void:
	for case in [[_people(24, 10, 6), 12], [_people(25, 10, 6), 13], [_people(0, 0, 0), 0], [_people(0, 1, 0), 1], [_people(100, 0, 0), 30]]:
		var state := _bare_state({"food": 100}, case[0])
		state.fixture_inputs["need_per_100_people"]["food"] = 30
		var rec := _record(state, {})
		if _ok(rec, "needs for %s" % [case[0]]):
			_check_eq(rec["needs"]["food"]["required"], case[1], "food need ceil(people * 30 / 100) for %s" % [case[0]])
	_check_eq([RulesScript.ceil_div(0, 100), RulesScript.ceil_div(1, 100), RulesScript.ceil_div(100, 100), RulesScript.ceil_div(101, 100)], [0, 1, 1, 2], "exact integer ceil division")


# --- Migration ----------------------------------------------------------------

func _test_migration_thresholds() -> void:
	var rec := _record(_mig_state(8, 0, 0, 3), {})
	if not _ok(rec, "spare housing"):
		return
	var m: Dictionary = rec["migration"]
	_check_eq([m["supported_population"], m["spare_capacity"], m["needs_met"], m["hardship"], m["immigrants"], m["emigrants"]], [12, 4, true, false, 3, 0], "spare 4, needs met: 3 immigrants (monthly limit)")
	_check_eq(_canon(m["population_after"]), _canon(_people(11, 0, 0)), "immigrants are adults")

	rec = _record(_mig_state(10, 0, 0, 3), {})
	if _ok(rec, "small spare"):
		_check_eq(rec["migration"]["immigrants"], 2, "immigration bounded by spare housing")
	rec = _record(_mig_state(12, 0, 0, 3), {})
	if _ok(rec, "full housing"):
		_check_eq([rec["migration"]["immigrants"], rec["migration"]["hardship"], RulesScript.summarize(rec)["housing"]["pressure"]], [0, false, "full"], "full housing: no immigration, no hardship")

	rec = _record(_mig_state(13, 0, 0, 3), {})
	if not _ok(rec, "overcrowded"):
		return
	m = rec["migration"]
	_check_eq([m["overcrowded_by"], m["hardship"], m["hardship_streak_after"], m["immigrants"], m["emigrants"]], [1, true, 1, 0, 0], "first overcrowded month: hardship, nobody leaves yet")
	var lines := RulesScript.describe_warnings(rec)
	_check(_any_contains(lines, "Housing: 1 more people than the homes can hold") and _any_contains(lines, "start leaving after 2 in a row"), "overcrowding explained with threshold")

	rec = _record(_at(_mig_state(13, 0, 0, 3), 5, 1), {})
	if _ok(rec, "sustained overcrowding"):
		_check_eq([rec["migration"]["hardship_streak_after"], rec["migration"]["emigrants"], rec["migration"]["population_after"]["adults"]], [2, 4, 9], "second hard month: 4 leave (monthly limit)")
		_check(_any_contains(RulesScript.describe_warnings(rec), "4 people will leave at the end of the month after 2 hard months"), "emigration explained")

	var slow := _at(_mig_state(13, 0, 0, 3), 5, 1)
	slow.fixture_inputs["emigration_after_hardship_months"] = 3
	rec = _record(slow, {})
	if _ok(rec, "threshold 3, streak 2"):
		_check_eq(rec["migration"]["emigrants"], 0, "below the threshold nobody leaves")
	slow.hardship_streak = 2
	rec = _record(slow, {})
	if _ok(rec, "threshold 3, streak 3"):
		_check_eq([rec["migration"]["hardship_streak_after"], rec["migration"]["emigrants"]], [3, 4], "at the threshold people leave")

	var hungry := _mig_state(12, 0, 0, 3)
	hungry.stocks["food"] = 0
	rec = _record(hungry, {})
	if _ok(rec, "unmet food"):
		_check_eq([rec["needs"]["food"]["unmet"], rec["migration"]["needs_met"], rec["migration"]["hardship"], rec["migration"]["hardship_streak_after"]], [4, false, true, 1], "unmet basic need is hardship")

	rec = _record(_at(_mig_state(8, 0, 0, 3), 5, 3), {})
	if _ok(rec, "recovery"):
		_check_eq([rec["migration"]["hardship_streak_after"], rec["migration"]["immigrants"]], [0, 3], "a good month resets the streak and allows immigration")

	rec = _record(_at(_mig_state(2, 0, 0, 0), 3, 1), {})
	if _ok(rec, "everyone leaves"):
		_check_eq([rec["migration"]["emigrants"], rec["migration"]["total_after"]], [2, 0], "emigration bounded by the population")

	rec = _record(_at(_mig_state(13, 4, 3, 4), 4, 1), {})
	if _ok(rec, "families leave"):
		_check_eq(_canon(rec["migration"]["emigrants_by_group"]), _canon(_people(3, 1, 0)), "emigrants split by largest remainder, tie by group id")
		_check_eq(_canon(rec["migration"]["population_after"]), _canon(_people(10, 3, 3)), "population after proportional emigration")

	var building := _mig_state(12, 0, 0, 3)
	building.fixture_inputs["housing_max_units_per_month"] = 2
	rec = _record(building, {})
	if _ok(rec, "housing then migration"):
		_check_eq([rec["housing"]["built"], rec["migration"]["supported_population"], rec["migration"]["immigrants"]], [1, 16, 3], "migration uses the housing built this month")

	var big := _mig_state(1000000, 0, 0, 300000)
	big.fixture_inputs["need_per_100_people"] = {"food": 0, "heating": 0}
	big.fixture_inputs["immigration_max_per_month"] = 1000000
	rec = _record(big, {})
	if _ok(rec, "large town"):
		_check_eq([rec["migration"]["immigrants"], rec["migration"]["total_after"]], [200000, 1200000], "no population cap: bounded only by spare housing and the monthly limit")


func _test_no_retroactive_workforce() -> void:
	var state := _mig_state(8, 0, 0, 3)
	state.assignments = {"food": 2, "stone": 1, "wood": 1}
	var rec := _record(state, {})
	if not _ok(rec, "immigration month"):
		return
	_check_eq([rec["workforce"]["available"], rec["workforce"]["idle"], rec["workforce"]["output"]["food"]], [8, 4, 4], "this month works with the adults at its start")
	_check_eq(rec["needs"]["food"]["required"], 3, "needs use the population at the start of the month")
	var nw: Dictionary = rec["next_workforce"]
	_check_eq([nw["available"], nw["idle"], nw["reduced_total"]], [11, 7, 0], "immigrants join next month's workforce as idle")
	_check_eq(_canon(nw["assigned_after"]), _canon({"food": 2, "stone": 1, "wood": 1}), "assignments unchanged by immigration")
	var resolution := ResolverScript.resolve(state, _frozen(state, {}))
	if not resolution.is_ok():
		_check(false, "immigration month resolves")
		return
	var next := resolution.get_state()
	_check_eq([next.population["adults"], next.assignments["food"]], [11, 2], "next baseline: more adults, same assignments")
	var next_plan := _open(next)
	_check_eq(next_plan.get_unassigned(), 7, "new adults start idle")


func _test_apportion() -> void:
	var ids := ["food", "stone", "wood"]
	var cases := [
		[{"food": 1, "stone": 1, "wood": 1}, 1, {"food": 1, "stone": 0, "wood": 0}, "three-way tie goes to the first id"],
		[{"food": 1, "stone": 1, "wood": 1}, 2, {"food": 1, "stone": 1, "wood": 0}, "two of three tied"],
		[{"food": 5, "stone": 3, "wood": 2}, 5, {"food": 3, "stone": 1, "wood": 1}, "half of 5/3/2 with a remainder tie"],
		[{"food": 7, "stone": 2, "wood": 1}, 3, {"food": 2, "stone": 1, "wood": 0}, "largest remainder, not the largest job"],
		[{"food": 4, "stone": 2, "wood": 2}, 2, {"food": 1, "stone": 1, "wood": 0}, "stone/wood tie by id"],
		[{"food": 0, "stone": 0, "wood": 6}, 4, {"food": 0, "stone": 0, "wood": 4}, "only one job staffed"],
		[{"food": 3, "stone": 2, "wood": 1}, 0, {"food": 0, "stone": 0, "wood": 0}, "zero amount"],
		[{"food": 3, "stone": 2, "wood": 1}, 6, {"food": 3, "stone": 2, "wood": 1}, "whole amount"],
		[{"food": 0, "stone": 0, "wood": 0}, 0, {"food": 0, "stone": 0, "wood": 0}, "nothing to split"],
	]
	for case in cases:
		_check_eq(_canon(RulesScript.apportion(case[0], ids, case[1])), _canon(case[2]), "apportion: " + case[3])
	_check(RulesScript.apportion({"food": 1, "stone": 0, "wood": 0}, ids, 2).is_empty(), "apportion refuses more than the total")
	_check(RulesScript.apportion({"food": 1, "stone": 0, "wood": 0}, ids, -1).is_empty(), "apportion refuses a negative amount")

	var exhaustive_ok := true
	for a in 5:
		for b in 5:
			for c in 5:
				var counts := {"food": a, "stone": b, "wood": c}
				for amount in a + b + c + 1:
					var shares := RulesScript.apportion(counts, ids, amount)
					var sum := 0
					for id in ids:
						sum += shares[id]
						if shares[id] > counts[id] or shares[id] < 0:
							exhaustive_ok = false
					if sum != amount or _canon(shares) != _canon(RulesScript.apportion(counts, ids, amount)):
						exhaustive_ok = false
	_check(exhaustive_ok, "apportion: shares sum exactly, never exceed counts, deterministic (all 0..4 counts)")


func _reduction_state(emigration_max: int) -> StateScript:
	# 12 adults, 8 assigned (4 idle), homes for 8: second hard month.
	var state := _at(_mig_state(12, 0, 0, 2), 4, 1)
	state.assignments = {"food": 4, "stone": 2, "wood": 2}
	state.fixture_inputs["emigration_max_per_month"] = emigration_max
	return state


func _test_workforce_reduction() -> void:
	var rec := _record(_reduction_state(4), {})
	if not _ok(rec, "idle absorbs"):
		return
	_check_eq([rec["migration"]["emigrants"], rec["next_workforce"]["available"], rec["next_workforce"]["reduced_total"], rec["next_workforce"]["idle"]], [4, 8, 0, 0], "4 leave: idle absorbs every loss")
	_check_eq(_canon(rec["next_workforce"]["assigned_after"]), _canon({"food": 4, "stone": 2, "wood": 2}), "no job loses workers while idle covers it")

	rec = _record(_reduction_state(6), {})
	if not _ok(rec, "proportional reduction"):
		return
	_check_eq([rec["next_workforce"]["available"], rec["next_workforce"]["reduced_total"], rec["next_workforce"]["idle"]], [6, 2, 0], "6 leave: idle absorbs 4 first, jobs lose 2")
	_check_eq(_canon(rec["next_workforce"]["reduced"]), _canon({"food": 1, "stone": 1, "wood": 0}), "loss apportioned by largest remainder, tie by job id")
	_check_eq(_canon(rec["next_workforce"]["assigned_after"]), _canon({"food": 3, "stone": 1, "wood": 2}), "reduced assignments")
	_check_eq(_canon(rec["workforce"]["assigned"]), _canon({"food": 4, "stone": 2, "wood": 2}), "this month's work is not reduced retroactively")
	_check(_any_contains(RulesScript.describe_warnings(rec), "Workers: 2 fewer assigned workers next month (Food 1, Stone 1)"), "reduction explained")

	rec = _record(_reduction_state(12), {})
	if _ok(rec, "everyone leaves"):
		_check_eq(_canon(rec["next_workforce"]["assigned_after"]), _canon({"food": 0, "stone": 0, "wood": 0}), "no adults left: no assignments")

	var state := _reduction_state(6)
	var resolution := ResolverScript.resolve(state, _frozen(state, {}))
	if not resolution.is_ok():
		_check(false, "reduction month resolves")
		return
	var next := resolution.get_state()
	_check(next.validate().is_empty(), "reduced baseline is valid (no overassignment)")
	_check_eq([next.population["adults"], _canon(next.assignments)], [6, _canon({"food": 3, "stone": 1, "wood": 2})], "reduced assignments committed")
	var plan := _open(next)
	_check(plan != null and plan.get_unassigned() == 0, "next plan opens at the reduced assignments")
	var calm := next.duplicate_state()
	calm.housing_units = 10
	var after := ResolverScript.resolve(calm, _frozen(calm, {}))
	if after.is_ok():
		_check_eq(_canon(after.get_state().assignments), _canon({"food": 3, "stone": 1, "wood": 2}), "reduced assignments persist into later months")


# --- Forecast / resolve -------------------------------------------------------

func _test_forecast_matches_seal() -> void:
	var baseline := StateScript.make_fixture()
	var before := baseline.to_json_text()
	var plan := _open(baseline)
	_edit(plan, _merge(_claim("claim_a", "wood", 9, "high"), _claim("claim_b", "stone", 7, "normal")))
	_edit(plan, _merge({"claim_b_reserve": true}, _assign(10, 4, 6)))
	var frozen := plan.freeze()
	var first := ForecastScript.project(baseline, frozen)
	var second := ForecastScript.project(baseline, frozen)
	_check(first.is_ok() and first.equals(second), "repeated forecasts identical")
	_check(first.get_uncertain_ids().is_empty(), "P3 forecast has no uncertain values")
	_check_eq(baseline.to_json_text(), before, "forecast does not mutate baseline")
	_check_eq(baseline.rng.get_draw_count(), 0, "forecast consumes no RNG")

	var other := StateScript.make_fixture()
	for i in 5:
		other.rng.next_u32()
	var other_forecast := ForecastScript.project(other, FrozenPlanScript.create(other.run_id, 1, 0, frozen.get_choices()))
	_check(first.equals(other_forecast), "forecast independent of RNG state")

	var resolution := ResolverScript.resolve(baseline, frozen)
	_check(resolution.is_ok(), "resolve ok")
	if not resolution.is_ok():
		return
	var outcome := resolution.get_outcome()
	_check_eq(RulesScript.record_text(outcome["record"]), RulesScript.record_text(first.get_record()), "forecast record equals sealed record")
	var next := resolution.get_state()
	_check_eq(_canon(first.get_closing_stocks()), _canon(next.stocks), "forecast closing equals sealed stocks")
	_check_eq(first.get_housing_units(), next.housing_units, "forecast housing equals sealed housing")
	_check_eq(_canon(first.get_next_population()), _canon(next.population), "forecast population equals sealed population")
	_check_eq(_canon(first.get_next_assignments()), _canon(next.assignments), "forecast assignments equal sealed assignments")
	_check(next.rng.equals(baseline.rng), "seal preserves the RNG state unchanged")
	_check_eq(outcome["draws_used"], 0, "seal draws nothing")
	_check_eq([next.month, next.generation], [2, 1], "month and generation advance once")
	_check_eq(baseline.to_json_text(), before, "resolve does not mutate baseline")
	var again := ResolverScript.resolve(baseline, frozen)
	_check(again.get_state().equals(next) and _canon(again.get_outcome()) == _canon(outcome), "same input -> same resolution")
	var mutated := resolution.get_state()
	mutated.population["adults"] = 0
	_check(resolution.get_state().equals(next), "mutating returned state does not alter resolution")
	var record := first.get_record()
	record["ledger"]["wood"]["closing"] = 0
	_check(first.equals(second), "mutating a returned record does not alter the forecast")


func _expect_resolve_rejected(baseline: StateScript, frozen: FrozenPlanScript, label: String, forecast_too: bool = true) -> void:
	var before := baseline.to_json_text() if baseline != null else ""
	var resolution := ResolverScript.resolve(baseline, frozen)
	_check(not resolution.is_ok() and not resolution.get_errors().is_empty(), "resolve rejects " + label)
	_check(resolution.get_state() == null and resolution.get_outcome().is_empty(), "rejected resolve exposes nothing: " + label)
	if forecast_too:
		var forecast := ForecastScript.project(baseline, frozen)
		_check(not forecast.is_ok() and forecast.get_summary().is_empty() and forecast.get_record().is_empty(), "forecast rejects " + label)
	if baseline != null:
		_check_eq(baseline.to_json_text(), before, "rejected resolve leaves baseline unchanged: " + label)


func _test_resolve_rejects() -> void:
	var baseline := StateScript.make_fixture()
	var good := _choices(baseline, {})
	_expect_resolve_rejected(null, _frozen(baseline, {}), "null baseline")
	_expect_resolve_rejected(baseline, null, "null plan")
	var missing := good.duplicate()
	missing.erase("assign_wood")
	_expect_resolve_rejected(baseline, FrozenPlanScript.create(baseline.run_id, 1, 0, missing), "missing choice")
	var extra := good.duplicate()
	extra["adults"] = 99
	_expect_resolve_rejected(baseline, FrozenPlanScript.create(baseline.run_id, 1, 0, extra), "population smuggled into choices")
	_expect_resolve_rejected(baseline, _frozen(baseline, {"assign_food": 2.0}), "float assignment")
	_expect_resolve_rejected(baseline, _frozen(baseline, {"assign_food": -1}), "negative assignment")
	_expect_resolve_rejected(baseline, _frozen(baseline, {"claim_a_reserve": 1}), "int override")
	_expect_resolve_rejected(baseline, FrozenPlanScript.create("other-run", 1, 0, good), "other run")
	_expect_resolve_rejected(baseline, FrozenPlanScript.create(baseline.run_id, 2, 0, good), "other month")
	_expect_resolve_rejected(baseline, FrozenPlanScript.create(baseline.run_id, 1, 1, good), "other generation")
	var invalid := StateScript.make_fixture()
	invalid.stocks["food"] = -5
	_expect_resolve_rejected(invalid, _frozen(invalid, {}), "negative baseline stock")
	invalid = StateScript.make_fixture()
	invalid.population["adults"] = 10
	_expect_resolve_rejected(invalid, _frozen(invalid, {}), "over-assigned baseline")
	invalid = StateScript.make_fixture()
	invalid.fixture_inputs["residents_per_unit"] = 0
	_expect_resolve_rejected(invalid, _frozen(invalid, {}), "zero residents per unit")
	invalid = StateScript.make_fixture()
	invalid.rng = null
	_expect_resolve_rejected(invalid, FrozenPlanScript.create(invalid.run_id, 1, 0, good), "baseline without rng")
	var exhausted := StateScript.make_fixture()
	exhausted.month = INT64_MAX
	_expect_resolve_rejected(exhausted, _frozen(exhausted, {}), "exhausted month counter", false)
	exhausted = StateScript.make_fixture()
	exhausted.generation = INT64_MAX
	_expect_resolve_rejected(exhausted, _frozen(exhausted, {}), "exhausted generation counter", false)


func _test_integer_bounds() -> void:
	var edge := _bare_state({"food": RulesScript.STOCK_MAX - 2}, _people(10, 0, 0))
	var at_max := ResolverScript.resolve(edge, _frozen(edge, _assign(1, 0, 0)))
	_check(at_max.is_ok() and at_max.get_state().stocks["food"] == RulesScript.STOCK_MAX, "production may reach the stock limit exactly")
	var over := ForecastScript.project(edge, _frozen(edge, _assign(2, 0, 0)))
	_check(not over.is_ok() and _any_contains(over.get_errors(), "stock limit"), "production above the stock limit is refused, not clamped")
	_check(not ResolverScript.resolve(edge, _frozen(edge, _assign(2, 0, 0))).is_ok(), "seal refuses the stock limit too")

	var crowd := _bare_state({}, _people(RulesScript.POPULATION_MAX - 1, 0, 0))
	crowd.housing_units = RulesScript.HOUSING_MAX
	crowd.fixture_inputs["immigration_max_per_month"] = 3
	var too_many := ForecastScript.project(crowd, _frozen(crowd, {}))
	_check(not too_many.is_ok() and _any_contains(too_many.get_errors(), "supported integer range"), "population beyond the integer-safety bound fails visibly")
	crowd.fixture_inputs["immigration_max_per_month"] = 1
	var exact := ResolverScript.resolve(crowd, _frozen(crowd, {}))
	_check(exact.is_ok() and RulesScript.population_total(exact.get_state().population) == RulesScript.POPULATION_MAX, "population may reach the integer-safety bound exactly")

	var wide := StateScript.make_fixture()
	wide.stocks["coin"] = RulesScript.STOCK_MAX
	var errors: Array[String] = []
	var reloaded := StateScript.from_json_text(wide.to_json_text(), errors)
	_check(reloaded != null and reloaded.stocks["coin"] == RulesScript.STOCK_MAX, "largest stock survives serialization exactly")
	_check(wide.to_json_text().contains("\"coin\":\"1000000000000\""), "large integers stored as decimal strings")
	_check(RulesScript.checked_mul(INT64_MAX, 2).is_empty() and RulesScript.checked_add(INT64_MAX, 1).is_empty(), "checked arithmetic reports int64 overflow")

	var heavy := _bare_state({"food": RulesScript.STOCK_MAX}, _people(RulesScript.POPULATION_MAX, 0, 0))
	heavy.fixture_inputs["need_per_100_people"]["food"] = RulesScript.NEED_RATE_MAX
	var rec := _record(heavy, {})
	if _ok(rec, "maximum needs"):
		_check_eq(rec["needs"]["food"]["required"], RulesScript.POPULATION_MAX * 100, "largest need computed exactly")


func _test_month1_values() -> void:
	var baseline := StateScript.make_fixture()
	var choices := ReplayScript.choices_for_month(1, baseline)
	_check_eq(_canon(choices), _canon(_merge(_assign(7, 2, 4), {
		"claim_a_amount": 7, "claim_a_priority": "normal", "claim_a_reserve": false, "claim_a_resource": "food",
		"claim_b_amount": 5, "claim_b_priority": "low", "claim_b_reserve": false, "claim_b_resource": "coin",
	})), "month 1 replay choices")
	var resolution := ResolverScript.resolve(baseline, FrozenPlanScript.create(baseline.run_id, 1, 0, choices))
	_check(resolution.is_ok(), "month 1 resolves")
	if not resolution.is_ok():
		return
	var next := resolution.get_state()
	# coin 40+3-5; food 60+14-12-7; stone 24+2-2; wood 30+8-4-4; 1 home by 3 of 11 idle.
	_check_eq(_canon(next.stocks), _canon({"coin": 38, "food": 55, "stone": 24, "wood": 30}), "month 1 closing stocks")
	_check_eq([next.housing_units, next.hardship_streak], [11, 0], "month 1 housing and streak")
	_check_eq(_canon(next.population), _canon(_people(27, 10, 6)), "month 1: 3 adults arrive for 4 spare places")
	_check_eq(_canon(next.assignments), _canon({"food": 7, "stone": 2, "wood": 4}), "month 1 assignments persist")
	var record: Dictionary = resolution.get_outcome()["record"]
	_check_eq([record["workforce"]["assigned_total"], record["workforce"]["housing_workers"], record["workforce"]["idle"]], [13, 3, 8], "month 1 workforce")
	_check_eq([record["needs"]["food"]["required"], record["needs"]["heating"]["required"]], [12, 4], "month 1 needs")
	_check_eq([record["migration"]["supported_population"], record["migration"]["spare_capacity"], record["migration"]["immigrants"]], [44, 4, 3], "month 1 migration")


func _test_summary_and_warnings() -> void:
	var baseline := StateScript.make_fixture()
	var forecast := ForecastScript.project(baseline, _frozen(baseline, {}))
	var s := forecast.get_summary()
	if s.is_empty():
		_check(false, "fixture summary available")
		return
	_check_eq(WireScript.sorted_keys(s), ["housing", "migration", "month", "needs", "next_month", "overrides", "population", "stocks", "warnings", "workforce"], "summary sections")
	_check_eq(s["month"], 1, "summary month")
	_check_eq(_canon(s["population"]), _canon({"adults": 24, "children": 10, "elderly": 6, "total": 40}), "summary population groups")
	_check_eq([s["workforce"]["available"], s["workforce"]["assigned_total"], s["workforce"]["housing_workers"], s["workforce"]["idle"]], [24, 14, 3, 7], "summary workforce")
	_check_eq(_canon(s["workforce"]["capacity"]), _canon({"food": 30, "stone": 30, "wood": 40}), "summary job capacities")
	_check_eq([s["stocks"]["food"]["opening"], s["stocks"]["food"]["production"], s["stocks"]["food"]["household_topup"], s["stocks"]["food"]["closing"], s["stocks"]["food"]["expected_change"]],
		[60, 16, 12, 64, 4], "summary food: opening + production - top-up = closing")
	_check_eq(_canon(s["stocks"]["coin"]), _canon({"opening": 40, "closing": 43, "expected_change": 3, "background": 3, "production": 0, "household_topup": 0, "claims": 0, "housing": 0, "shortfall": 0}), "summary coin is net ordinary flow")
	_check_eq([s["needs"]["food"]["required"], s["needs"]["food"]["unmet"]], [12, 0], "summary needs")
	_check_eq([s["housing"]["units"], s["housing"]["units_after"], s["housing"]["supported_population"], s["housing"]["occupancy"], s["housing"]["spare"], s["housing"]["pressure"]],
		[10, 11, 44, 40, 4, "spare"], "summary housing occupancy and pressure")
	_check_eq([s["migration"]["immigrants"], s["migration"]["emigrants"], s["migration"]["population_next"]["total"]], [3, 0, 43], "summary projected migration")
	_check_eq([s["next_month"]["workforce"], s["next_month"]["idle"], s["next_month"]["reduced_total"]], [27, 13, 0], "summary next-month workforce")
	_check(s["warnings"].is_empty(), "quiet fixture month has no warnings")
	_check_eq(forecast.get_warnings(), [] as Array[String], "forecast warnings accessor")


# --- Replay -------------------------------------------------------------------

func _run_months(start: StateScript, first_month: int, count: int) -> Dictionary:
	var state := start.duplicate_state()
	var outcome_log: Array[String] = []
	var records: Array[Dictionary] = []
	for i in count:
		var plan := _open(state)
		if plan == null or not _edit(plan, ReplayScript.choices_for_month(state.month, state)):
			printerr("month %d choices rejected" % state.month)
			return {}
		var resolution := ResolverScript.resolve(state, plan.freeze())
		if not resolution.is_ok():
			printerr("month %d failed: " % state.month, resolution.get_errors())
			return {}
		var outcome := resolution.get_outcome()
		outcome_log.append(_canon(WireScript.to_wire(outcome, RulesScript.outcome_schema(), "outcome", [] as Array[String])))
		records.append(outcome["record"])
		state = resolution.get_state()
	_check_eq(state.month, first_month + count, "replay advanced %d months" % count)
	return {"state": state, "log": outcome_log, "records": records}


func _test_replay_100_months() -> void:
	var fixture := StateScript.make_fixture()
	var first := _run_months(fixture, 1, 100)
	var second := _run_months(fixture, 1, 100)
	_check(not first.is_empty() and not second.is_empty(), "100-month P3 replays complete")
	if first.is_empty() or second.is_empty():
		return
	var final_state: StateScript = first["state"]
	_check_eq(final_state.to_json_text(), (second["state"] as StateScript).to_json_text(), "replay final state identical")
	_check_eq(first["log"], second["log"], "replay outcome log identical")
	_check(final_state.rng.equals(fixture.rng), "RNG unchanged after 100 months")
	_check_eq(fixture.to_json_text(), StateScript.make_fixture().to_json_text(), "replay did not mutate start state")

	var counts := {"immigration": 0, "emigration": 0, "reduction": 0, "unmet": 0, "overrides": 0, "claim_short": 0, "housing": 0}
	var invariants_ok := true
	var plain_ok := true
	for record in first["records"]:
		var r: Dictionary = record
		counts["immigration"] += 1 if r["migration"]["immigrants"] > 0 else 0
		counts["emigration"] += 1 if r["migration"]["emigrants"] > 0 else 0
		counts["reduction"] += 1 if r["next_workforce"]["reduced_total"] > 0 else 0
		counts["unmet"] += 0 if r["migration"]["needs_met"] else 1
		counts["overrides"] += (r["override_claims"] as Array).size()
		counts["housing"] += r["housing"]["built"]
		for claim in RulesScript.CLAIM_IDS:
			counts["claim_short"] += 1 if r["claims"][claim]["short"] > 0 else 0
		for res in RulesScript.RESOURCE_IDS:
			var e: Dictionary = r["ledger"][res]
			if e["closing"] < 0 or e["closing"] != e["opening"] + e["background_applied"] + e["production"] - e["household_topup"] - e["claims_paid"] - e["housing_paid"]:
				invariants_ok = false
		var w: Dictionary = r["workforce"]
		if w["assigned_total"] + w["housing_workers"] + w["idle"] != w["available"] or w["idle"] < 0:
			invariants_ok = false
		for job in RulesScript.JOB_IDS:
			if w["assigned"][job] > w["capacity"][job]:
				invariants_ok = false
		var nw: Dictionary = r["next_workforce"]
		if nw["idle"] < 0 or nw["available"] != r["migration"]["population_after"]["adults"]:
			invariants_ok = false
		for line in RulesScript.describe_warnings(r):
			if line.contains("_") or line.contains("ledger") or line.contains("allocation") or line.contains("simulation"):
				plain_ok = false
	_check(invariants_ok, "ledger identity, labor conservation, capacity and non-negative values in every month")
	_check(plain_ok, "warnings are plain language (no ids or internal terms)")
	print("P3 replay coverage: %s" % [counts])
	for key in ["immigration", "emigration", "reduction", "unmet", "overrides", "claim_short", "housing"]:
		_check(counts[key] > 0, "replay exercises %s (%d)" % [key, counts[key]])

	var head := _run_months(fixture, 1, 50)
	if head.is_empty():
		_check(false, "first 50 months complete")
		return
	var errors: Array[String] = []
	var restored := StateScript.from_json_text((head["state"] as StateScript).to_json_text(), errors)
	_check(restored != null and errors.is_empty(), "month-51 state restores from JSON")
	if restored == null:
		return
	var tail := _run_months(restored, 51, 50)
	if tail.is_empty():
		_check(false, "last 50 months complete")
		return
	_check_eq((tail["state"] as StateScript).to_json_text(), final_state.to_json_text(), "restore + continue equals uninterrupted run")
	_check_eq((head["log"] as Array) + (tail["log"] as Array), first["log"] as Array, "restore + continue outcome log equals uninterrupted run")

	var diagnostic := ReplayScript.run()
	_check_eq(diagnostic["months"], 100, "diagnostic replays 100 months")
	_check_eq(diagnostic["sha256"], final_state.to_json_text().sha256_text(), "diagnostic digest equals test replay")
	print("P3 100-month final state: " + final_state.to_json_text())
	print("P3 100-month digest: " + final_state.to_json_text().sha256_text())
