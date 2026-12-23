extends SceneTree
## Headless P2 resources/households tests: state, wire format, plan, forecast,
## allocation, resolver and the pure 100-month replay (no storage, no UI).
##
##   godot --headless --path . --script res://tests/test_p2_rules.gd
##
## Exit code 0 when every check passes, 1 otherwise.

const StateScript := preload("res://domain/p2_month_state.gd")
const RulesScript := preload("res://domain/p2_rules.gd")
const WireScript := preload("res://domain/p2_wire.gd")
const PlanScript := preload("res://domain/p2_plan.gd")
const ForecastScript := preload("res://domain/p2_forecast.gd")
const ResolverScript := preload("res://domain/p2_resolver.gd")
const FrozenPlanScript := preload("res://domain/frozen_plan.gd")
const RngScript := preload("res://domain/deterministic_rng.gd")
const MonthStateScript := preload("res://domain/month_state.gd")
const ReplayScript := preload("res://app/p2_replay_diagnostic.gd")

const INT64_MAX := 9223372036854775807

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_test_fixture_and_round_trip()
	_test_state_strict()
	_test_wire_strict()
	_test_plan_basics()
	_test_plan_rejects()
	_test_plan_alias_safety()
	_test_default_protection_vs_override()
	_test_override_not_inherited()
	_test_housing_material_limit()
	_test_housing_labor_limit_and_zero()
	_test_housing_spends_once()
	_test_priority_order()
	_test_routine_shortfall_and_bounds()
	_test_forecast_matches_seal()
	_test_resolve_rejects()
	_test_month1_values()
	_test_replay_100_months()
	print("test_p2_rules: %d checks, %d failures" % [_checks, _failures])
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


func _open(baseline: StateScript) -> PlanScript:
	var errors: Array[String] = []
	var plan := PlanScript.from_baseline(baseline, errors)
	if plan == null:
		printerr("could not open plan: ", errors)
	return plan


func _edit(plan: PlanScript, edits: Dictionary) -> bool:
	var errors: Array[String] = []
	return plan.apply_edits(edits, errors)


## Complete choices: the baseline's standing claims, no override, plus edits.
func _choices(baseline: StateScript, edits: Dictionary) -> Dictionary:
	var choices := RulesScript.baseline_choices(baseline.claims)
	for id in edits:
		choices[id] = edits[id]
	return choices


func _frozen(baseline: StateScript, edits: Dictionary) -> FrozenPlanScript:
	return FrozenPlanScript.create(baseline.run_id, baseline.month, baseline.generation, _choices(baseline, edits))


func _allocation(baseline: StateScript, edits: Dictionary) -> Dictionary:
	var forecast := ForecastScript.project(baseline, _frozen(baseline, edits))
	if not forecast.is_ok():
		printerr("forecast failed: ", forecast.get_errors())
	return forecast.get_allocation()


## Fixture with the given stocks, no routine flow, no unmet needs and no
## housing demand (housing == households); tests switch on what they need.
func _bare_state(stocks: Dictionary) -> StateScript:
	var state := StateScript.make_fixture()
	for r in RulesScript.RESOURCE_IDS:
		state.stocks[r] = stocks.get(r, 0)
	state.housing_units = state.households
	state.fixture_inputs["routine_flow"] = {"coin": 0, "food": 0, "stone": 0, "wood": 0}
	state.fixture_inputs["unmet_need"] = {"food": 0, "heating": 0}
	return state


func _claim(claim: String, resource: String, amount: int, priority: String) -> Dictionary:
	return {claim + "_resource": resource, claim + "_amount": amount, claim + "_priority": priority}


func _merge(a: Dictionary, b: Dictionary) -> Dictionary:
	var out := a.duplicate()
	for key in b:
		out[key] = b[key]
	return out


# --- State --------------------------------------------------------------------

func _test_fixture_and_round_trip() -> void:
	var state := StateScript.make_fixture()
	_check(state.validate().is_empty(), "P2 fixture validates")
	var text := state.to_json_text()
	_check(text.contains("\"run_kind\":\"p2_resources\""), "state carries explicit run kind")
	_check(text.contains("\"format\":\"towngame.p2_month_state\""), "state carries P2 format")
	_check(not text.contains("sample_"), "P2 state contains no P1 fixture counters")
	_check(text.contains("\"wood\":\"30\""), "stocks serialized as decimal strings")
	var errors: Array[String] = []
	var reloaded := StateScript.from_json_text(text, errors)
	_check(reloaded != null and errors.is_empty() and reloaded.equals(state), "state JSON round trip")
	_check_eq(reloaded.to_json_text() if reloaded != null else "", text, "round trip is byte-identical")

	var copy := state.duplicate_state()
	copy.stocks["wood"] = 1
	copy.claims["claim_a"]["amount"] = 9
	copy.fixture_inputs["routine_flow"]["wood"] = 99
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
	_check(StateScript.from_dict(MonthStateScript.make_fixture().to_dict(), errors) == null, "P1 month state is not loaded as a P2 state")
	errors = []
	_check(MonthStateScript.from_dict(StateScript.make_fixture().to_dict(), errors) == null, "P2 state is not loaded as a P1 month state")
	errors = []
	_check(StateScript.from_json_text("{not json", errors) == null and not errors.is_empty(), "invalid JSON rejected")

	var bad := StateScript.make_fixture()
	bad.stocks["wood"] = -1
	_check(not bad.validate().is_empty(), "negative stock invalid in memory")
	bad = StateScript.make_fixture()
	bad.stocks["iron"] = 1
	_check(not bad.validate().is_empty(), "unknown resource invalid in memory")
	bad = StateScript.make_fixture()
	bad.claims["claim_a"]["amount"] = 1.0
	_check(not bad.validate().is_empty(), "float claim amount invalid in memory")


const STATE_MUTATIONS := [
	"extra key", "missing key", "numeric month", "leading zero", "plus sign", "negative stock",
	"stock above max", "unknown resource", "missing resource", "numeric stock", "float text",
	"claim extra field", "claim bad priority", "claim bad resource", "claim missing", "claim unknown",
	"override stored", "flow above limit", "inputs missing", "inputs extra", "need unknown",
	"run kind", "format", "schema", "rng missing", "households negative", "month zero",
	"bad run id", "bool as text", "housing above max",
]


func _mutate_state(label: String, d: Dictionary) -> void:
	match label:
		"extra key":
			d["note"] = "x"
		"missing key":
			d.erase("households")
		"numeric month":
			d["month"] = 1
		"leading zero":
			d["month"] = "01"
		"plus sign":
			d["stocks"]["wood"] = "+5"
		"negative stock":
			d["stocks"]["wood"] = "-1"
		"stock above max":
			d["stocks"]["wood"] = str(RulesScript.STOCK_MAX + 1)
		"unknown resource":
			d["stocks"]["iron"] = "1"
		"missing resource":
			d["stocks"].erase("coin")
		"numeric stock":
			d["stocks"]["wood"] = 5
		"float text":
			d["stocks"]["wood"] = "5.0"
		"claim extra field":
			d["claims"]["claim_a"]["note"] = "x"
		"claim bad priority":
			d["claims"]["claim_a"]["priority"] = "urgent"
		"claim bad resource":
			d["claims"]["claim_a"]["resource"] = "iron"
		"claim missing":
			d["claims"].erase("claim_b")
		"claim unknown":
			d["claims"]["claim_c"] = {"amount": "0", "priority": "low", "resource": "wood"}
		"override stored":
			d["claims"]["claim_a"]["reserve"] = false
		"flow above limit":
			d["fixture_inputs"]["routine_flow"]["wood"] = str(RulesScript.FLOW_LIMIT + 1)
		"inputs missing":
			d["fixture_inputs"].erase("construction_labor")
		"inputs extra":
			d["fixture_inputs"]["growth"] = "1"
		"need unknown":
			d["fixture_inputs"]["unmet_need"]["water"] = "1"
		"run kind":
			d["run_kind"] = "p1_fixture"
		"format":
			d["format"] = "towngame.month_state"
		"schema":
			d["schema_version"] = "2"
		"rng missing":
			d["rng"] = null
		"households negative":
			d["households"] = "-1"
		"month zero":
			d["month"] = "0"
		"bad run id":
			d["run_id"] = "Bad Run"
		"bool as text":
			d["claims"]["claim_a"]["amount"] = "true"
		"housing above max":
			d["housing_units"] = str(RulesScript.HOUSING_MAX + 1)


func _test_wire_strict() -> void:
	var errors: Array[String] = []
	_check(WireScript.to_wire(1.0, "int", "x", errors) == null, "to_wire rejects float int")
	_check(WireScript.to_wire(true, "nat", "x", errors) == null, "to_wire rejects bool as int")
	_check(WireScript.to_wire(-1, "nat", "x", errors) == null, "to_wire rejects negative nat")
	_check(WireScript.to_wire(1, "bool", "x", errors) == null, "to_wire rejects int as bool")
	_check(WireScript.from_wire(5, "int", "x", errors) == null, "from_wire rejects JSON number")
	_check(WireScript.from_wire("true", "bool", "x", errors) == null, "from_wire rejects bool text")
	_check(WireScript.from_wire(["b", "a"], "id_set", "x", errors) == null, "id_set must be sorted")
	_check(WireScript.from_wire(["a", "a"], "id_seq", "x", errors) == null, "id_seq must be distinct")
	_check(WireScript.from_wire(["Bad"], "id_seq", "x", errors) == null, "ids must be stable ids")
	_check(WireScript.from_wire({"a": "1", "b": "2"}, {"a": "int"}, "x", errors) == null, "unknown key rejected")
	_check(WireScript.from_wire({}, {"a": "int"}, "x", errors) == null, "missing key rejected")
	_check(not errors.is_empty(), "wire rejections report errors")
	errors = []
	_check_eq(WireScript.from_wire(["housing", "claim_a"], "id_seq", "x", errors), ["housing", "claim_a"], "id_seq keeps order")
	_check_eq(WireScript.to_wire(-12, "int", "x", errors), "-12", "signed int as decimal string")
	_check_eq(WireScript.from_wire("9223372036854775807", "nat", "x", errors), INT64_MAX, "int64 max parses exactly")
	_check(errors.is_empty(), "valid wire values report no errors")


# --- Plan ---------------------------------------------------------------------

func _test_plan_basics() -> void:
	var baseline := StateScript.make_fixture()
	var plan := _open(baseline)
	if plan == null:
		_check(false, "plan opens on P2 fixture")
		return
	_check_eq(_canon(plan.get_values()), _canon({
		"claim_a_amount": 0, "claim_a_priority": "normal", "claim_a_reserve": false, "claim_a_resource": "wood",
		"claim_b_amount": 0, "claim_b_priority": "low", "claim_b_reserve": false, "claim_b_resource": "stone",
	}), "plan starts at standing claims with default protection")
	_check(not plan.has_pending_changes() and not plan.can_undo() and not plan.has_override(), "new plan is clean")
	_check_eq(RulesScript.subpage_ids(), ["claims", "protection"] as Array[String], "P2 subpages")
	_check_eq(RulesScript.ids_on_subpage("protection"), ["claim_a_reserve", "claim_b_reserve"] as Array[String], "override ids on protection subpage")

	_check(_edit(plan, _claim("claim_a", "food", 5, "high")), "claim multi-edit accepted")
	_check_eq(plan.get_undo_depth(), 1, "multi-edit is one transaction")
	_check(_edit(plan, {"claim_a_reserve": true}), "override edit accepted")
	_check(plan.has_override(), "override visible in plan")
	_check(_edit(plan, {"claim_a_reserve": true}), "no-op edit accepted")
	_check_eq(plan.get_undo_depth(), 2, "no-op edit not recorded")
	_check_eq(plan.pending_changes(), [
		{"id": "claim_a_amount", "from": 0, "to": 5},
		{"id": "claim_a_priority", "from": "normal", "to": "high"},
		{"id": "claim_a_reserve", "from": false, "to": true},
		{"id": "claim_a_resource", "from": "wood", "to": "food"},
	], "pending changes are net planned edits vs baseline in id order")

	var errors: Array[String] = []
	_check(plan.reset_subpage("protection", errors), "reset protection")
	_check(not plan.has_override() and plan.get_value("claim_a_amount") == 5, "reset protection restores default protection only")
	_check(plan.undo(), "undo reset protection")
	_check(plan.has_override(), "undo restores override")
	_check(plan.reset_subpage("claims", errors), "reset claims")
	_check_eq(plan.pending_changes(), [{"id": "claim_a_reserve", "from": false, "to": true}], "reset claims keeps override")
	plan.reset_all()
	_check(not plan.has_pending_changes(), "reset all clears pending")
	_check(not plan.reset_subpage("gamma", errors) and not errors.is_empty(), "unknown subpage rejected")
	_check(plan.get_baseline().equals(baseline), "baseline unchanged by edits/resets/undo")

	for i in PlanScript.MAX_UNDO + 10:
		_edit(plan, {"claim_b_amount": 1 + (i % 2)})
	_check_eq(plan.get_undo_depth(), PlanScript.MAX_UNDO, "undo history capped")
	_edit(plan, {"claim_b_amount": 0})
	_check(not plan.has_pending_changes(), "pending still exact after cap")


func _expect_edit_rejected(plan: PlanScript, edits: Dictionary, label: String) -> void:
	var before := _canon(plan.get_values())
	var depth := plan.get_undo_depth()
	var errors: Array[String] = []
	_check(not plan.apply_edits(edits, errors) and not errors.is_empty(), "edit rejected: " + label)
	_check_eq(_canon(plan.get_values()), before, "rejected edit changes nothing: " + label)
	_check_eq(plan.get_undo_depth(), depth, "rejected edit not recorded: " + label)


func _test_plan_rejects() -> void:
	var plan := _open(StateScript.make_fixture())
	_expect_edit_rejected(plan, {}, "empty command")
	_expect_edit_rejected(plan, {"claim_c_amount": 1}, "unknown claim")
	_expect_edit_rejected(plan, {"claim_a_note": 1}, "unknown field")
	_expect_edit_rejected(plan, {"wood": 5}, "stock is not editable")
	_expect_edit_rejected(plan, {"housing_units": 20}, "housing is not editable")
	_expect_edit_rejected(plan, {5: 1}, "non-string id")
	_expect_edit_rejected(plan, {"claim_a_amount": -1}, "negative amount")
	_expect_edit_rejected(plan, {"claim_a_amount": RulesScript.CLAIM_AMOUNT_MAX + 1}, "amount above max")
	_expect_edit_rejected(plan, {"claim_a_amount": 5.0}, "float amount")
	_expect_edit_rejected(plan, {"claim_a_amount": "5"}, "string amount")
	_expect_edit_rejected(plan, {"claim_a_amount": true}, "bool amount")
	_expect_edit_rejected(plan, {"claim_a_priority": "urgent"}, "unknown priority")
	_expect_edit_rejected(plan, {"claim_a_priority": 1}, "numeric priority")
	_expect_edit_rejected(plan, {"claim_a_resource": "iron"}, "unknown resource")
	_expect_edit_rejected(plan, {"claim_a_resource": "Wood"}, "resource case")
	_expect_edit_rejected(plan, {"claim_a_reserve": 1}, "int override")
	_expect_edit_rejected(plan, {"claim_a_reserve": "true"}, "string override")
	_expect_edit_rejected(plan, {"claim_a_reserve": null}, "null override")
	_expect_edit_rejected(plan, {"claim_a_amount": 3, "claim_b_priority": "urgent"}, "one invalid value in multi-edit")


func _test_plan_alias_safety() -> void:
	var baseline := StateScript.make_fixture()
	var before := baseline.to_json_text()
	var plan := _open(baseline)
	baseline.stocks["wood"] = 0
	baseline.claims["claim_a"]["amount"] = 9
	baseline.rng.next_u32()
	_check_eq(plan.get_value("claim_a_amount"), 0, "editing source baseline does not change plan")
	_check_eq(plan.get_baseline().to_json_text(), before, "plan baseline isolated from source")
	var copy := plan.get_baseline()
	copy.claims["claim_b"]["priority"] = "high"
	_check_eq(plan.get_baseline().to_json_text(), before, "plan baseline isolated from returned copy")
	var values := plan.get_values()
	values["claim_a_amount"] = 7
	_check_eq(plan.get_value("claim_a_amount"), 0, "returned values are a copy")

	_edit(plan, {"claim_a_amount": 4, "claim_a_reserve": true})
	var frozen := plan.freeze()
	_edit(plan, {"claim_a_amount": 6, "claim_a_reserve": false})
	_check_eq(frozen.get_choices()["claim_a_amount"], 4, "frozen plan unaffected by later edits")
	_check_eq(frozen.get_choices()["claim_a_reserve"], true, "frozen override unaffected by later edits")
	var choices := frozen.get_choices()
	choices["claim_a_amount"] = 0
	_check_eq(frozen.get_choices()["claim_a_amount"], 4, "frozen choices returned as a copy")


# --- Allocation scenarios -----------------------------------------------------

## Approved example: 8 wood, unmet heating 6, competing claim 5.
func _test_default_protection_vs_override() -> void:
	var state := _bare_state({"wood": 8})
	state.fixture_inputs["unmet_need"]["heating"] = 6
	var claim := _claim("claim_a", "wood", 5, "normal")

	var by_default := _allocation(state, claim)
	_check_eq(by_default["needs"]["heating"]["supplied"], 6, "default: heating protected first (6)")
	_check_eq(by_default["needs"]["heating"]["unmet"], 0, "default: no unmet heating")
	_check_eq(by_default["claims"]["claim_a"]["paid"], 2, "default: claim gets the remaining 2")
	_check_eq(by_default["claims"]["claim_a"]["short"], 3, "default: claim shortage 3 reported")
	_check_eq(by_default["ledger"]["wood"]["closing"], 0, "default: closing wood 0")
	_check_eq(by_default["ledger"]["wood"]["household_topup"], 6, "default: household top-up debit 6")
	_check_eq(by_default["ledger"]["wood"]["claims_paid"], 2, "default: claim debit 2")
	_check_eq(by_default["override_claims"], [], "default: no override")
	_check_eq(by_default["allocation_order"], ["need_food", "need_heating", "housing", "claim_a", "claim_b"], "default allocation order")

	var override := _allocation(state, _merge(claim, {"claim_a_reserve": true}))
	_check_eq(override["needs"]["heating"]["supplied"], 3, "override: heating gets 3")
	_check_eq(override["needs"]["heating"]["unmet"], 3, "override: unmet heating 3 reported")
	_check_eq(override["needs"]["heating"]["diverted_by_override"], 3, "override: 3 diverted by the override")
	_check_eq(override["claims"]["claim_a"]["paid"], 5, "override: claim gets 5")
	_check_eq(override["claims"]["claim_a"]["reserved"], true, "override recorded on the claim")
	_check_eq(override["ledger"]["wood"]["closing"], 0, "override: closing wood 0")
	_check_eq(override["override_claims"], ["claim_a"], "override listed")
	_check_eq(override["allocation_order"], ["claim_a", "need_food", "need_heating", "housing", "claim_b"], "override allocation order")
	var lines := RulesScript.describe_shortages(override)
	var explained := false
	for line in lines:
		if line.contains("heating: households lack 3 of 6 wood") and line.contains("3 reserved"):
			explained = true
	_check(explained, "override hardship explained quantitatively")
	_check(not RulesScript.describe_shortages(by_default).is_empty(), "default claim shortage described")

	var plenty := _bare_state({"wood": 20})
	plenty.fixture_inputs["unmet_need"]["heating"] = 6
	var relaxed := _allocation(plenty, _merge(claim, {"claim_a_reserve": true}))
	_check_eq(relaxed["needs"]["heating"]["diverted_by_override"], 0, "override diverts nothing when stock suffices")
	_check_eq(relaxed["ledger"]["wood"]["closing"], 9, "plenty: 20 - 5 - 6 = 9")


func _test_override_not_inherited() -> void:
	var state := _bare_state({"wood": 8})
	state.fixture_inputs["unmet_need"]["heating"] = 6
	var plan := _open(state)
	_edit(plan, _merge(_claim("claim_a", "wood", 5, "normal"), {"claim_a_reserve": true}))
	var resolution := ResolverScript.resolve(state, plan.freeze())
	_check(resolution.is_ok(), "override month resolves")
	if not resolution.is_ok():
		return
	var next := resolution.get_state()
	_check_eq(next.stocks["wood"], 0, "override month closes at 0 wood")
	_check_eq(_canon(next.claims["claim_a"]), _canon({"amount": 5, "priority": "normal", "resource": "wood"}), "claim settings persist")
	_check(not next.to_json_text().contains("reserve"), "override is not stored in the baseline")
	var next_plan := _open(next)
	_check(not next_plan.has_override() and next_plan.get_value("claim_a_reserve") == false, "next month starts with default protection")
	_check(not next_plan.has_pending_changes(), "next plan has no inherited edits")
	_check_eq(resolution.get_outcome()["allocation"]["override_claims"], ["claim_a"], "outcome records the override")


func _housing_state(stocks: Dictionary) -> StateScript:
	var state := _bare_state(stocks)
	state.housing_units = 8
	state.households = 12
	state.fixture_inputs["construction_labor"] = 100
	return state


func _test_housing_material_limit() -> void:
	# Desired 2 units (rate 2); 6 wood affords 1 unit at 4 wood.
	var state := _housing_state({"wood": 6, "stone": 50})
	var alloc := _allocation(state, {})
	var housing: Dictionary = alloc["housing"]
	_check_eq(housing["desired"], 2, "housing desired 2")
	_check_eq(housing["built"], 1, "wood-limited housing slows to 1 unit")
	_check_eq(housing["limited_by"], ["wood"], "limited by wood")
	_check_eq(housing["materials"]["wood"], {"needed": 8, "paid": 4}, "wood needed vs consumed")
	_check_eq(housing["materials"]["stone"], {"needed": 4, "paid": 2}, "stone needed vs consumed")
	_check_eq(housing["labor_needed"], 6, "labor needed in worker-equivalents")
	_check_eq(housing["labor_used"], 3, "labor consumed in worker-equivalents")
	_check_eq(housing["units_after"], 9, "one whole unit gained")
	_check_eq(alloc["ledger"]["wood"]["closing"], 2, "wood closing 6 - 4")
	_check_eq(alloc["ledger"]["stone"]["closing"], 48, "stone closing 50 - 2")

	var both := _housing_state({"wood": 5, "stone": 50})
	both.fixture_inputs["construction_labor"] = 3
	var limited: Dictionary = _allocation(both, {})["housing"]
	_check_eq(limited["limited_by"], ["labor", "wood"], "several limits reported in stable order")
	_check_eq(limited["built"], 1, "most restrictive limit applies")


func _test_housing_labor_limit_and_zero() -> void:
	var state := _housing_state({"wood": 50, "stone": 50})
	state.fixture_inputs["construction_labor"] = 2
	var alloc := _allocation(state, {})
	_check_eq(alloc["housing"]["built"], 0, "labor below one unit stalls housing")
	_check_eq(alloc["housing"]["limited_by"], ["labor"], "stall attributed to labor")
	_check_eq(alloc["housing"]["labor_used"], 0, "no labor consumed without housing")
	_check_eq(alloc["ledger"]["wood"]["housing_paid"], 0, "no wood charged without housing")
	_check_eq(alloc["ledger"]["stone"]["housing_paid"], 0, "no stone charged without housing")
	_check_eq(alloc["ledger"]["wood"]["closing"], 50, "stock untouched when housing stalls")

	var poor := _housing_state({"wood": 3, "stone": 50})
	var none := _allocation(poor, {})
	_check_eq(none["housing"]["built"], 0, "3 wood cannot fund a 4-wood unit: zero housing")
	_check_eq(none["housing"]["materials"]["wood"]["paid"], 0, "no partial-unit charge")
	_check_eq(none["ledger"]["wood"]["closing"], 3, "wood kept when not feasible")
	_check_eq(none["housing"]["units_after"], 8, "housing capacity unchanged")
	_check_eq(none["housing"]["unhoused_after"], 4, "unhoused households reported")

	var housed := _housing_state({"wood": 50, "stone": 50})
	housed.housing_units = 12
	var idle := _allocation(housed, {})
	_check_eq(idle["housing"]["desired"], 0, "no demand when every household is housed")
	_check_eq(idle["housing"]["limited_by"], [], "nothing limited without demand")


func _test_housing_spends_once() -> void:
	var state := _housing_state({"wood": 9, "stone": 50})
	state.fixture_inputs["construction_labor"] = 3
	var plan := _open(state)
	var forecast := ForecastScript.project(state, plan.freeze())
	_check_eq(state.stocks["wood"], 9, "forecast debits nothing")
	var resolution := ResolverScript.resolve(state, plan.freeze())
	var next := resolution.get_state()
	_check_eq(next.stocks["wood"], 5, "housing debited exactly once on seal (9 - 4)")
	_check_eq(next.stocks["stone"], 48, "stone debited exactly once on seal (50 - 2)")
	_check_eq(next.housing_units, 9, "housing gained once")
	_check_eq(forecast.get_closing_stocks()["wood"], 5, "forecast showed the same single debit")
	var after := _allocation(next, {})
	_check_eq(after["ledger"]["wood"]["opening"], 5, "next month opens from the debited stock")
	_check_eq(after["housing"]["units_before"], 9, "next month starts from the gained unit")


func _priority_case(a_priority: String, b_priority: String) -> Dictionary:
	# 10 wood; housing wants 1 unit (4 wood); claim_a and claim_b want 4 wood each.
	var state := _housing_state({"wood": 10, "stone": 50})
	state.households = 9
	return _allocation(state, _merge(_claim("claim_a", "wood", 4, a_priority), _claim("claim_b", "wood", 4, b_priority)))


func _test_priority_order() -> void:
	var alloc := _priority_case("high", "normal")
	_check_eq([alloc["claims"]["claim_a"]["paid"], alloc["housing"]["built"], alloc["claims"]["claim_b"]["paid"]], [4, 1, 2], "high beats housing; normal claim follows housing")
	alloc = _priority_case("normal", "normal")
	_check_eq([alloc["housing"]["built"], alloc["claims"]["claim_a"]["paid"], alloc["claims"]["claim_b"]["paid"]], [1, 4, 2], "normal tie: housing, then claims by id")
	alloc = _priority_case("low", "normal")
	_check_eq([alloc["housing"]["built"], alloc["claims"]["claim_b"]["paid"], alloc["claims"]["claim_a"]["paid"]], [1, 4, 2], "low follows normal claims and housing")
	alloc = _priority_case("high", "high")
	_check_eq([alloc["claims"]["claim_a"]["paid"], alloc["claims"]["claim_b"]["paid"], alloc["housing"]["built"]], [4, 4, 0], "two high claims starve housing")
	_check_eq(alloc["housing"]["limited_by"], ["wood"], "starved housing attributed to wood")
	_check_eq(alloc["ledger"]["wood"]["housing_paid"], 0, "starved housing charges nothing")
	alloc = _priority_case("low", "low")
	_check_eq([alloc["housing"]["built"], alloc["claims"]["claim_a"]["paid"], alloc["claims"]["claim_b"]["paid"]], [1, 4, 2], "low tie by claim id")
	_check_eq(alloc["allocation_order"], ["need_food", "need_heating", "housing", "claim_a", "claim_b"], "documented order for low claims")
	alloc = _priority_case("normal", "high")
	_check_eq(alloc["allocation_order"], ["need_food", "need_heating", "claim_b", "housing", "claim_a"], "documented order high/normal")

	# Basic needs stay ahead of a high-priority claim by default.
	var state := _bare_state({"wood": 5})
	state.fixture_inputs["unmet_need"]["heating"] = 3
	alloc = _allocation(state, _claim("claim_a", "wood", 10, "high"))
	_check_eq([alloc["needs"]["heating"]["supplied"], alloc["claims"]["claim_a"]["paid"]], [3, 2], "household protection precedes high priority")
	alloc = _allocation(state, _merge(_claim("claim_a", "wood", 10, "low"), {"claim_a_reserve": true}))
	_check_eq([alloc["claims"]["claim_a"]["paid"], alloc["needs"]["heating"]["supplied"]], [5, 0], "override applies to a low claim too")
	_check_eq(alloc["needs"]["heating"]["diverted_by_override"], 3, "full diversion reported")


func _test_routine_shortfall_and_bounds() -> void:
	var state := _bare_state({"coin": 4, "food": 10})
	state.fixture_inputs["routine_flow"]["coin"] = -10
	state.fixture_inputs["unmet_need"]["food"] = 15
	var alloc := _allocation(state, _claim("claim_a", "food", 5, "high"))
	var coin: Dictionary = alloc["ledger"]["coin"]
	_check_eq([coin["routine_applied"], coin["routine_shortfall"], coin["closing"]], [-4, 6, 0], "negative flow empties the stock and reports the shortfall")
	_check_eq([alloc["needs"]["food"]["supplied"], alloc["needs"]["food"]["unmet"]], [10, 5], "unmet food reported quantitatively")
	_check_eq(alloc["claims"]["claim_a"]["paid"], 0, "claim gets nothing after protection empties food")
	for r in RulesScript.RESOURCE_IDS:
		var entry: Dictionary = alloc["ledger"][r]
		_check(entry["closing"] >= 0, "no negative %s stock" % r)
		_check_eq(entry["closing"], entry["opening"] + entry["routine_applied"] - entry["household_topup"] - entry["claims_paid"] - entry["housing_paid"], "ledger identity for %s" % r)

	var full := _bare_state({"wood": RulesScript.STOCK_MAX})
	full.fixture_inputs["routine_flow"]["wood"] = 1
	var overflow := ForecastScript.project(full, _frozen(full, {}))
	_check(not overflow.is_ok() and not overflow.get_errors().is_empty(), "forecast rejects a stock above the limit")
	_check(overflow.get_allocation().is_empty() and overflow.get_closing_stocks().is_empty(), "failed forecast exposes no values")
	_check(not ResolverScript.resolve(full, _frozen(full, {})).is_ok(), "resolve rejects a stock above the limit")
	var edge := _bare_state({"wood": RulesScript.STOCK_MAX - 4})
	edge.fixture_inputs["routine_flow"]["wood"] = 4
	var at_max := ResolverScript.resolve(edge, _frozen(edge, {}))
	_check(at_max.is_ok() and at_max.get_state().stocks["wood"] == RulesScript.STOCK_MAX, "stock may reach the limit exactly")


func _test_forecast_matches_seal() -> void:
	var baseline := StateScript.make_fixture()
	var before := baseline.to_json_text()
	var plan := _open(baseline)
	_edit(plan, _merge(_claim("claim_a", "wood", 9, "high"), _claim("claim_b", "stone", 7, "normal")))
	_edit(plan, {"claim_b_reserve": true})
	var frozen := plan.freeze()
	var first := ForecastScript.project(baseline, frozen)
	var second := ForecastScript.project(baseline, frozen)
	_check(first.is_ok() and first.equals(second), "repeated forecasts identical")
	_check(first.get_uncertain_ids().is_empty(), "P2 forecast has no uncertain values")
	_check_eq(baseline.to_json_text(), before, "forecast does not mutate baseline")
	_check_eq(baseline.rng.get_draw_count(), 0, "forecast consumes no RNG")

	var other := StateScript.make_fixture()
	for i in 5:
		other.rng.next_u32()
	var other_forecast := ForecastScript.project(other, FrozenPlanScript.create(other.run_id, 1, 0, frozen.get_choices()))
	_check(first.equals(other_forecast), "forecast independent of RNG state")

	var resolution := ResolverScript.resolve(baseline, frozen)
	_check(resolution.is_ok(), "resolve ok")
	var outcome := resolution.get_outcome()
	_check_eq(RulesScript.allocation_text(outcome["allocation"]), RulesScript.allocation_text(first.get_allocation()), "forecast allocation equals sealed allocation")
	var next := resolution.get_state()
	_check_eq(_canon(first.get_closing_stocks()), _canon(next.stocks), "forecast closing equals sealed stocks")
	_check_eq(first.get_housing_units(), next.housing_units, "forecast housing equals sealed housing")
	_check(next.rng.equals(baseline.rng), "seal preserves the RNG state unchanged")
	_check_eq(outcome["draws_used"], 0, "seal draws nothing")
	_check_eq([next.month, next.generation], [2, 1], "month and generation advance once")
	_check_eq(baseline.to_json_text(), before, "resolve does not mutate baseline")
	var again := ResolverScript.resolve(baseline, frozen)
	_check(again.get_state().equals(next) and _canon(again.get_outcome()) == _canon(outcome), "same input -> same resolution")
	var mutated := resolution.get_state()
	mutated.stocks["wood"] = 0
	_check(resolution.get_state().equals(next), "mutating returned state does not alter resolution")


## Forecasts, like P1, do not check counter exhaustion (forecast_too = false).
func _expect_resolve_rejected(baseline: StateScript, frozen: FrozenPlanScript, label: String, forecast_too: bool = true) -> void:
	var before := baseline.to_json_text() if baseline != null else ""
	var resolution := ResolverScript.resolve(baseline, frozen)
	_check(not resolution.is_ok() and not resolution.get_errors().is_empty(), "resolve rejects " + label)
	_check(resolution.get_state() == null and resolution.get_outcome().is_empty(), "rejected resolve exposes nothing: " + label)
	if forecast_too:
		_check(not ForecastScript.project(baseline, frozen).is_ok(), "forecast rejects " + label)
	if baseline != null:
		_check_eq(baseline.to_json_text(), before, "rejected resolve leaves baseline unchanged: " + label)


func _test_resolve_rejects() -> void:
	var baseline := StateScript.make_fixture()
	var good := _choices(baseline, {})
	_expect_resolve_rejected(null, _frozen(baseline, {}), "null baseline")
	_expect_resolve_rejected(baseline, null, "null plan")
	var missing := good.duplicate()
	missing.erase("claim_b_reserve")
	_expect_resolve_rejected(baseline, FrozenPlanScript.create(baseline.run_id, 1, 0, missing), "missing choice")
	var extra := good.duplicate()
	extra["wood"] = 99
	_expect_resolve_rejected(baseline, FrozenPlanScript.create(baseline.run_id, 1, 0, extra), "stock smuggled into choices")
	_expect_resolve_rejected(baseline, _frozen(baseline, {"claim_a_amount": 2.0}), "float amount")
	_expect_resolve_rejected(baseline, _frozen(baseline, {"claim_a_reserve": 1}), "int override")
	_expect_resolve_rejected(baseline, FrozenPlanScript.create("other-run", 1, 0, good), "other run")
	_expect_resolve_rejected(baseline, FrozenPlanScript.create(baseline.run_id, 2, 0, good), "other month")
	_expect_resolve_rejected(baseline, FrozenPlanScript.create(baseline.run_id, 1, 1, good), "other generation")
	var invalid := StateScript.make_fixture()
	invalid.stocks["food"] = -5
	_expect_resolve_rejected(invalid, _frozen(invalid, {}), "negative baseline stock")
	invalid = StateScript.make_fixture()
	invalid.fixture_inputs["housing_unit_cost"]["wood"] = RulesScript.UNIT_COST_MAX + 1
	_expect_resolve_rejected(invalid, _frozen(invalid, {}), "unit cost above bound")
	invalid = StateScript.make_fixture()
	invalid.rng = null
	_expect_resolve_rejected(invalid, FrozenPlanScript.create(invalid.run_id, 1, 0, good), "baseline without rng")
	var exhausted := StateScript.make_fixture()
	exhausted.month = INT64_MAX
	_expect_resolve_rejected(exhausted, _frozen(exhausted, {}), "exhausted month counter", false)
	exhausted = StateScript.make_fixture()
	exhausted.generation = INT64_MAX
	_expect_resolve_rejected(exhausted, _frozen(exhausted, {}), "exhausted generation counter", false)


## Month 1 of the golden replay, worked by hand from the documented rules.
func _test_month1_values() -> void:
	var baseline := StateScript.make_fixture()
	var choices := ReplayScript.choices_for_month(1)
	_check_eq(_canon(choices), _canon({
		"claim_a_amount": 7, "claim_a_priority": "normal", "claim_a_reserve": false, "claim_a_resource": "food",
		"claim_b_amount": 5, "claim_b_priority": "low", "claim_b_reserve": false, "claim_b_resource": "coin",
	}), "month 1 replay choices")
	var resolution := ResolverScript.resolve(baseline, FrozenPlanScript.create(baseline.run_id, 1, 0, choices))
	_check(resolution.is_ok(), "month 1 resolves")
	if not resolution.is_ok():
		return
	var next := resolution.get_state()
	# coin 40+3-5, food 60+5-4-7, stone 24+2-2, wood 30+4-3-4; labor 4 allows 1 of 2 units.
	_check_eq(_canon(next.stocks), _canon({"coin": 38, "food": 54, "stone": 24, "wood": 27}), "month 1 closing stocks")
	_check_eq(next.housing_units, 9, "month 1 housing")
	var housing: Dictionary = resolution.get_outcome()["allocation"]["housing"]
	_check_eq([housing["desired"], housing["built"], housing["labor_needed"], housing["labor_used"], housing["labor_available"]], [2, 1, 6, 3, 4], "month 1 housing labor")
	_check_eq(housing["limited_by"], ["labor"], "month 1 housing limited by labor")


# --- Replay -------------------------------------------------------------------

func _run_months(start: StateScript, first_month: int, count: int) -> Dictionary:
	var state := start.duplicate_state()
	var outcome_log: Array[String] = []
	for i in count:
		var plan := _open(state)
		if plan == null or not _edit(plan, ReplayScript.choices_for_month(state.month)):
			return {}
		var resolution := ResolverScript.resolve(state, plan.freeze())
		if not resolution.is_ok():
			printerr("month %d failed: " % state.month, resolution.get_errors())
			return {}
		outcome_log.append(_canon(WireScript.to_wire(resolution.get_outcome(), RulesScript.outcome_schema(), "outcome", [] as Array[String])))
		state = resolution.get_state()
	_check_eq(state.month, first_month + count, "replay advanced %d months" % count)
	return {"state": state, "log": outcome_log}


## Straight-line re-implementation of the fixture replay (independent of
## P2Rules.allocate), returning the expected final state.
@warning_ignore("integer_division")
func _reference_final_state() -> StateScript:
	var stocks := {"coin": 40, "food": 60, "stone": 24, "wood": 30}
	var flow := {"coin": 3, "food": 5, "stone": 2, "wood": 4}
	var units := 8
	var choices := {}
	for month in range(1, 101):
		choices = ReplayScript.choices_for_month(month)
		for r in stocks:
			stocks[r] = maxi(0, stocks[r] + flow[r])
		var steps: Array[String] = []
		for p in ["high", "normal", "low"]:
			for id in ["claim_a", "claim_b"]:
				if choices[id + "_reserve"] and choices[id + "_priority"] == p:
					steps.append(id)
		steps.append_array(["need_food", "need_heating"] as Array[String])
		for p in ["high", "normal", "low"]:
			if p == "normal":
				steps.append("housing")
			for id in ["claim_a", "claim_b"]:
				if not choices[id + "_reserve"] and choices[id + "_priority"] == p:
					steps.append(id)
		for step in steps:
			if step == "need_food":
				stocks["food"] -= mini(4, stocks["food"])
			elif step == "need_heating":
				stocks["wood"] -= mini(3, stocks["wood"])
			elif step == "housing":
				var want := mini(maxi(0, 12 - units), 2)
				var can := mini(mini(want, stocks["wood"] / 4), mini(stocks["stone"] / 2, 4 / 3))
				stocks["wood"] -= can * 4
				stocks["stone"] -= can * 2
				units += can
			else:
				var r: String = choices[step + "_resource"]
				stocks[r] -= mini(choices[step + "_amount"], stocks[r])
	var expected := StateScript.make_fixture()
	for r in stocks:
		expected.stocks[r] = stocks[r]
	expected.housing_units = units
	for id in ["claim_a", "claim_b"]:
		expected.claims[id] = {"amount": choices[id + "_amount"], "priority": choices[id + "_priority"], "resource": choices[id + "_resource"]}
	expected.month = 101
	expected.generation = 100
	return expected


func _test_replay_100_months() -> void:
	var fixture := StateScript.make_fixture()
	var first := _run_months(fixture, 1, 100)
	var second := _run_months(fixture, 1, 100)
	_check(not first.is_empty() and not second.is_empty(), "100-month P2 replays complete")
	if first.is_empty() or second.is_empty():
		return
	var final_state: StateScript = first["state"]
	_check_eq(final_state.to_json_text(), (second["state"] as StateScript).to_json_text(), "replay final state identical")
	_check_eq(first["log"], second["log"], "replay outcome log identical")
	_check_eq(final_state.to_json_text(), _reference_final_state().to_json_text(), "replay equals independent reference model")
	_check(final_state.rng.equals(fixture.rng), "RNG unchanged after 100 months")
	_check_eq(fixture.to_json_text(), StateScript.make_fixture().to_json_text(), "replay did not mutate start state")

	var shortages := 0
	var overrides := 0
	var identity_ok := true
	for line in first["log"]:
		var outcome: Dictionary = JSON.parse_string(line)
		var allocation: Dictionary = outcome["allocation"]
		overrides += (allocation["override_claims"] as Array).size()
		for r in RulesScript.RESOURCE_IDS:
			var e: Dictionary = allocation["ledger"][r]
			var closing := int(e["closing"])
			if closing < 0 or closing != int(e["opening"]) + int(e["routine_applied"]) - int(e["household_topup"]) - int(e["claims_paid"]) - int(e["housing_paid"]):
				identity_ok = false
		for claim in RulesScript.CLAIM_IDS:
			if int(allocation["claims"][claim]["short"]) > 0:
				shortages += 1
	_check(identity_ok, "ledger identity and non-negative stocks in every month")
	_check(shortages > 0 and overrides > 0, "replay exercises shortages and overrides (%d, %d)" % [shortages, overrides])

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
