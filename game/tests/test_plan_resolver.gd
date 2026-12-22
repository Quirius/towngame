extends SceneTree
## Headless Plan / Forecast / Resolver contract tests (synthetic fixture only).
##
##   godot --headless --path . --script res://tests/test_plan_resolver.gd
##
## Exit code 0 when every check passes, 1 otherwise.

const MonthStateScript := preload("res://domain/month_state.gd")
const RngScript := preload("res://domain/deterministic_rng.gd")
const RulesScript := preload("res://domain/fixture_rules.gd")
const PlanScript := preload("res://domain/plan.gd")
const FrozenPlanScript := preload("res://domain/frozen_plan.gd")
const ForecastScript := preload("res://domain/forecast.gd")
const ResolverScript := preload("res://domain/resolver.gd")

## First outputs of pcg32(42, 54); see tests/test_rng_state.gd.
const PCG32_GOLDEN := [0xa15c02b7, 0x7b47f409, 0xba1d3330, 0x83d2f293, 0xbfa4784b, 0xcbed606e]
const FIXTURE_WIDE := 9007199254740993
## SHA-256 of the canonical MonthState JSON after the 100-month replay
## (_choices_for_month from the fixture); independently verified.
const REPLAY_100_SHA256 := "178d7ed98d0e710af51cd1767dc055dcdfd8f7694b5d4e5934d4771103a82b70"
const INT64_MAX := 9223372036854775807

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_test_plan_open()
	_test_plan_alias_safety()
	_test_edit_and_undo()
	_test_atomic_rejection()
	_test_net_pending()
	_test_reset_subpage()
	_test_reset_all()
	_test_undo_cap()
	_test_forecast_purity()
	_test_forecast_no_rng_leakage()
	_test_forecast_rejects()
	_test_resolve_golden()
	_test_resolve_deterministic_and_alias_safe()
	_test_resolve_rejects_malformed()
	_test_resolve_overflow_and_exhaustion()
	_test_replay_100_months()
	print("test_plan_resolver: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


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


func _open(baseline: MonthStateScript) -> PlanScript:
	var errors: Array[String] = []
	var plan := PlanScript.from_baseline(baseline, errors)
	if plan == null:
		printerr("could not open plan: ", errors)
	return plan


func _edit(plan: PlanScript, edits: Dictionary) -> bool:
	var errors: Array[String] = []
	return plan.apply_edits(edits, errors)


func _choices(a: int, b: int, c: int) -> Dictionary:
	return {"sample_a": a, "sample_b": b, "sample_c": c}


func _frozen_for(baseline: MonthStateScript, choices: Dictionary) -> FrozenPlanScript:
	return FrozenPlanScript.create(baseline.run_id, baseline.month, baseline.generation, choices)


func _rng_with_draws(draws: int) -> RngScript:
	var d := RngScript.from_seed(42, 54).to_dict()
	d["draws"] = str(draws)
	var errors: Array[String] = []
	return RngScript.from_dict(d, errors)


# --- Plan -------------------------------------------------------------------

func _test_plan_open() -> void:
	var baseline := MonthStateScript.make_fixture()
	var plan := _open(baseline)
	_check(plan != null, "plan opens on fixture")
	if plan == null:
		return
	_check_eq(plan.get_values(), {"sample_a": 10, "sample_b": -3, "sample_c": 4}, "plan starts at baseline values")
	_check(not plan.has_pending_changes(), "new plan has no pending changes")
	_check(not plan.can_undo(), "new plan has nothing to undo")
	_check(plan.get_baseline().equals(baseline), "plan baseline equals source")
	_check_eq(RulesScript.subpage_ids(), ["alpha", "beta"] as Array[String], "fixture subpages")

	var errors: Array[String] = []
	_check(PlanScript.from_baseline(null, errors) == null and not errors.is_empty(), "plan rejects null baseline")
	var bad := MonthStateScript.make_fixture()
	bad.fixture_values["sample_a"] = 101
	errors = []
	_check(PlanScript.from_baseline(bad, errors) == null and not errors.is_empty(), "plan rejects out-of-bounds baseline")
	bad = MonthStateScript.make_fixture()
	bad.fixture_values.erase("sample_wide")
	errors = []
	_check(PlanScript.from_baseline(bad, errors) == null and not errors.is_empty(), "plan rejects baseline missing an id")
	bad = MonthStateScript.make_fixture()
	bad.fixture_values["sample_extra"] = 1
	errors = []
	_check(PlanScript.from_baseline(bad, errors) == null and not errors.is_empty(), "plan rejects baseline with extra id")


func _test_plan_alias_safety() -> void:
	var baseline := MonthStateScript.make_fixture()
	var before := baseline.to_json_text()
	var plan := _open(baseline)

	baseline.fixture_values["sample_a"] = 99
	baseline.rng.next_u32()
	_check_eq(plan.get_value("sample_a"), 10, "editing source baseline does not change plan")
	_check_eq(plan.get_baseline().to_json_text(), before, "plan baseline isolated from source")

	var copy := plan.get_baseline()
	copy.fixture_values["sample_b"] = 7
	copy.rng.next_u32()
	_check_eq(plan.get_baseline().to_json_text(), before, "plan baseline isolated from returned copy")

	var values := plan.get_values()
	values["sample_c"] = 9
	_check_eq(plan.get_value("sample_c"), 4, "returned values are a copy")

	_edit(plan, {"sample_a": 20})
	var frozen := plan.freeze()
	_edit(plan, {"sample_a": 30})
	_check_eq(frozen.get_choices()["sample_a"], 20, "frozen plan unaffected by later edits")
	var choices := frozen.get_choices()
	choices["sample_a"] = 0
	_check_eq(frozen.get_choices()["sample_a"], 20, "frozen choices are returned as a copy")

	var source := _choices(1, 2, 3)
	var created := FrozenPlanScript.create("fixture-run-0001", 1, 0, source)
	source["sample_a"] = 50
	_check_eq(created.get_choices()["sample_a"], 1, "FrozenPlan.create copies its input")


func _test_edit_and_undo() -> void:
	var plan := _open(MonthStateScript.make_fixture())
	_check(_edit(plan, {"sample_a": 20}), "single edit accepted")
	_check_eq(plan.get_undo_depth(), 1, "single edit recorded")
	_check(_edit(plan, {"sample_a": 20}), "no-op edit accepted")
	_check_eq(plan.get_undo_depth(), 1, "no-op edit not recorded")

	_check(_edit(plan, {"sample_a": 30, "sample_b": 5, "sample_c": 7}), "multi-edit accepted")
	_check_eq(plan.get_undo_depth(), 2, "multi-edit is one transaction")
	_check_eq(plan.get_values(), {"sample_a": 30, "sample_b": 5, "sample_c": 7}, "multi-edit applied")

	_check(plan.undo(), "undo multi-edit")
	_check_eq(plan.get_values(), {"sample_a": 20, "sample_b": -3, "sample_c": 4}, "undo reverts whole multi-edit")
	_check(plan.undo(), "undo single edit")
	_check_eq(plan.get_values(), {"sample_a": 10, "sample_b": -3, "sample_c": 4}, "undo reaches baseline")
	_check(not plan.undo(), "undo on empty history returns false")

	var errors: Array[String] = []
	_check(plan.apply_edit("sample_b", -50, errors), "apply_edit at lower bound")
	_check(plan.apply_edit("sample_b", 50, errors), "apply_edit at upper bound")
	_check_eq(plan.get_value("sample_b"), 50, "apply_edit value")
	_check(errors.is_empty(), "valid edits report no errors")


func _expect_edit_rejected(plan: PlanScript, edits: Dictionary, label: String) -> void:
	var before := plan.get_values()
	var depth := plan.get_undo_depth()
	var errors: Array[String] = []
	_check(not plan.apply_edits(edits, errors) and not errors.is_empty(), "edit rejected: " + label)
	_check_eq(plan.get_values(), before, "rejected edit changes nothing: " + label)
	_check_eq(plan.get_undo_depth(), depth, "rejected edit not recorded: " + label)


func _test_atomic_rejection() -> void:
	var plan := _open(MonthStateScript.make_fixture())
	_expect_edit_rejected(plan, {}, "empty command")
	_expect_edit_rejected(plan, {"sample_a": 50, "sample_b": 999}, "one invalid value in multi-edit")
	_expect_edit_rejected(plan, {"sample_a": 50, "sample_x": 1}, "unknown id in multi-edit")
	_expect_edit_rejected(plan, {"sample_wide": 1}, "derived id")
	_expect_edit_rejected(plan, {"Sample_A": 1}, "malformed id")
	_expect_edit_rejected(plan, {5: 1}, "non-string id")
	_expect_edit_rejected(plan, {"sample_a": 5.0}, "float value")
	_expect_edit_rejected(plan, {"sample_a": true}, "bool value")
	_expect_edit_rejected(plan, {"sample_a": "5"}, "string value")
	_expect_edit_rejected(plan, {"sample_a": -1}, "below minimum")
	_expect_edit_rejected(plan, {"sample_c": 10}, "above maximum")
	_expect_edit_rejected(plan, {"sample_a": INT64_MAX}, "int64 max")


func _test_net_pending() -> void:
	var plan := _open(MonthStateScript.make_fixture())
	_edit(plan, {"sample_a": 20})
	_edit(plan, {"sample_c": 9})
	_check_eq(plan.pending_changes(), [
		{"id": "sample_a", "from": 10, "to": 20},
		{"id": "sample_c", "from": 4, "to": 9},
	], "pending lists net changes in stable id order")
	_edit(plan, {"sample_a": 10})
	_check_eq(plan.pending_changes(), [{"id": "sample_c", "from": 4, "to": 9}], "reverted edit removed from pending")
	_edit(plan, {"sample_c": 4})
	_check(not plan.has_pending_changes(), "all edits reverted -> no pending changes")
	_check_eq(plan.get_undo_depth(), 4, "history still holds the reverting transactions")


func _test_reset_subpage() -> void:
	var plan := _open(MonthStateScript.make_fixture())
	_edit(plan, {"sample_a": 20, "sample_b": 1, "sample_c": 9})
	var errors: Array[String] = []
	_check(plan.reset_subpage("alpha", errors), "reset alpha accepted")
	_check_eq(plan.get_values(), {"sample_a": 10, "sample_b": -3, "sample_c": 9}, "reset alpha restores only alpha ids")
	_check_eq(plan.pending_changes(), [{"id": "sample_c", "from": 4, "to": 9}], "pending after subpage reset")
	_check_eq(plan.get_undo_depth(), 2, "subpage reset is one transaction")
	_check(plan.reset_subpage("alpha", errors), "repeat reset accepted")
	_check_eq(plan.get_undo_depth(), 2, "reset of clean subpage not recorded")
	_check(plan.undo(), "undo subpage reset")
	_check_eq(plan.get_values(), {"sample_a": 20, "sample_b": 1, "sample_c": 9}, "undo restores reset subpage")
	_check(errors.is_empty(), "valid resets report no errors")

	_check(not plan.reset_subpage("gamma", errors) and not errors.is_empty(), "unknown subpage rejected")
	_check_eq(plan.get_undo_depth(), 1, "rejected reset not recorded")


func _test_reset_all() -> void:
	var baseline := MonthStateScript.make_fixture()
	var plan := _open(baseline)
	_edit(plan, {"sample_a": 20})
	_edit(plan, {"sample_c": 0})
	plan.reset_all()
	_check(not plan.has_pending_changes(), "reset all clears pending")
	_check_eq(plan.get_undo_depth(), 3, "reset all is one transaction")
	plan.reset_all()
	_check_eq(plan.get_undo_depth(), 3, "reset all on clean plan not recorded")
	_check(plan.undo(), "undo reset all")
	_check_eq(plan.get_values(), {"sample_a": 20, "sample_b": -3, "sample_c": 0}, "undo reset all restores edits")
	_check(plan.get_baseline().equals(baseline), "baseline unchanged by edits/resets/undo")


func _test_undo_cap() -> void:
	var plan := _open(MonthStateScript.make_fixture())
	for i in PlanScript.MAX_UNDO + 20:
		_edit(plan, {"sample_a": 11 + (i % 2)})
	_check_eq(plan.get_undo_depth(), PlanScript.MAX_UNDO, "undo history capped")
	_edit(plan, {"sample_a": 10})
	_check(not plan.has_pending_changes(), "pending still exact after cap")


# --- Forecast ---------------------------------------------------------------

func _test_forecast_purity() -> void:
	var baseline := MonthStateScript.make_fixture()
	var before := baseline.to_json_text()
	var plan := _open(baseline)
	_edit(plan, {"sample_a": 20, "sample_b": 5})
	var frozen := plan.freeze()
	var first := ForecastScript.project(baseline, frozen)
	var second := ForecastScript.project(baseline, frozen)
	_check(first.is_ok(), "forecast ok")
	_check(first.equals(second), "repeated forecasts are identical")
	_check_eq(first.get_known_values(), {
		"sample_a": 20, "sample_b": 5, "sample_c": 4, "sample_wide": FIXTURE_WIDE + 25,
	}, "forecast known values (wide value exact)")
	_check(not first.get_known_values().has("sample_roll_total"), "forecast omits random id")
	_check_eq(first.get_uncertain_ids(), ["sample_roll_total"] as Array[String], "forecast lists uncertain id")
	_check_eq(baseline.to_json_text(), before, "forecast does not mutate baseline")
	_check_eq(baseline.rng.get_draw_count(), 0, "forecast consumes no RNG")
	_check_eq(frozen.get_choices(), _choices(20, 5, 4), "forecast does not mutate plan")

	var known := first.get_known_values()
	known["sample_a"] = 0
	_check_eq(first.get_known_values()["sample_a"], 20, "forecast values returned as copy")

	var resolution := ResolverScript.resolve(baseline, frozen)
	_check(resolution.is_ok(), "resolve after forecast ok")
	var state := resolution.get_state()
	for id in first.get_known_values():
		_check_eq(state.fixture_values[id], first.get_known_values()[id], "forecast matches resolved '%s'" % id)


func _test_forecast_no_rng_leakage() -> void:
	var a := MonthStateScript.make_fixture()
	var b := MonthStateScript.make_fixture()
	for i in 5:
		b.rng.next_u32()
	var c := MonthStateScript.make_fixture()
	c.rng = RngScript.from_seed(7, 1)
	var choices := _choices(30, -10, 9)
	var fa := ForecastScript.project(a, _frozen_for(a, choices))
	var fb := ForecastScript.project(b, _frozen_for(b, choices))
	var fc := ForecastScript.project(c, _frozen_for(c, choices))
	_check(fa.is_ok() and fa.equals(fb) and fa.equals(fc), "forecast independent of RNG state and seed")
	_check_eq(b.rng.get_draw_count(), 5, "forecast leaves advanced RNG untouched")


func _test_forecast_rejects() -> void:
	var baseline := MonthStateScript.make_fixture()
	var wrong_month := FrozenPlanScript.create(baseline.run_id, 2, 0, _choices(1, 1, 1))
	_check(not ForecastScript.project(baseline, wrong_month).is_ok(), "forecast rejects plan for other month")
	_check(not ForecastScript.project(baseline, _frozen_for(baseline, {"sample_a": 1})).is_ok(), "forecast rejects incomplete choices")
	_check(not ForecastScript.project(null, _frozen_for(baseline, _choices(1, 1, 1))).is_ok(), "forecast rejects null baseline")
	var huge := MonthStateScript.make_fixture()
	huge.fixture_values["sample_wide"] = INT64_MAX - 10
	var overflow := ForecastScript.project(huge, _frozen_for(huge, _choices(20, 0, 0)))
	_check(not overflow.is_ok() and not overflow.get_errors().is_empty(), "forecast reports int64 overflow")
	_check(overflow.get_known_values().is_empty(), "failed forecast exposes no values")


# --- Resolver ---------------------------------------------------------------

func _test_resolve_golden() -> void:
	var baseline := MonthStateScript.make_fixture()
	var before := baseline.to_json_text()
	var plan := _open(baseline)
	_edit(plan, {"sample_a": 20, "sample_b": 5})
	var resolution := ResolverScript.resolve(baseline, plan.freeze())
	_check(resolution.is_ok(), "resolve ok")
	if not resolution.is_ok():
		printerr(resolution.get_errors())
		return
	var state := resolution.get_state()
	var outcome := resolution.get_outcome()
	_check_eq(baseline.to_json_text(), before, "resolve does not mutate baseline")
	_check_eq(state.month, 2, "month advanced once")
	_check_eq(state.generation, 1, "generation advanced once")
	_check_eq(state.run_id, baseline.run_id, "run id kept")
	# sample_c = 4 rolls of 1..6 from pcg32(42, 54): golden[0..3] % 6 + 1.
	_check_eq(outcome["rolls"], [4, 4, 3, 2], "golden rolls")
	_check_eq(outcome["roll_sum"], 13, "golden roll sum")
	_check_eq(outcome["draws_used"], 4, "draws used")
	_check_eq(state.rng.get_draw_count(), 4, "next baseline rng advanced by draws used")
	_check_eq(state.rng.next_u32(), PCG32_GOLDEN[4], "next baseline rng continues golden sequence")
	_check_eq(state.fixture_values["sample_roll_total"], 13, "roll total applied")
	_check_eq(state.fixture_values["sample_wide"], 9007199254741018, "wide value exact after resolve")
	_check_eq(state.fixture_values["sample_a"], 20, "choice carried into next baseline, not zeroed")
	_check_eq(state.fixture_values["sample_c"], 4, "unchanged choice carried")
	_check_eq(outcome["from_month"], 1, "outcome from_month")
	_check_eq(outcome["to_month"], 2, "outcome to_month")
	_check_eq(outcome["generation"], 1, "outcome generation")
	_check_eq(outcome["changes"], [
		{"id": "sample_a", "from": 10, "to": 20},
		{"id": "sample_b", "from": -3, "to": 5},
		{"id": "sample_roll_total", "from": 0, "to": 13},
		{"id": "sample_wide", "from": FIXTURE_WIDE, "to": 9007199254741018},
	], "outcome changes in stable id order")

	var errors: Array[String] = []
	var reloaded := MonthStateScript.from_json_text(resolution.get_state().to_json_text(), errors)
	_check(reloaded != null and reloaded.equals(resolution.get_state()), "resolved state serializes and reloads")

	var next_plan := _open(resolution.get_state())
	_check(next_plan != null and next_plan.get_value("sample_a") == 20, "next plan starts from resulting baseline")


func _test_resolve_deterministic_and_alias_safe() -> void:
	var baseline := MonthStateScript.make_fixture()
	var frozen := _frozen_for(baseline, _choices(55, -20, 9))
	var first := ResolverScript.resolve(baseline, frozen)
	var second := ResolverScript.resolve(baseline, frozen)
	_check(first.is_ok() and second.is_ok(), "both resolutions ok")
	_check(first.get_state().equals(second.get_state()), "same input -> same next state")
	_check_eq(first.get_outcome(), second.get_outcome(), "same input -> same outcome")
	_check_eq(baseline.rng.get_draw_count(), 0, "baseline rng untouched by repeated resolves")
	_check_eq(frozen.get_choices(), _choices(55, -20, 9), "frozen plan untouched by resolve")

	var state := first.get_state()
	state.fixture_values["sample_a"] = 0
	state.rng.next_u32()
	_check(first.get_state().equals(second.get_state()), "mutating returned state does not alter resolution")
	var outcome := first.get_outcome()
	outcome["rolls"].append(99)
	_check_eq(first.get_outcome(), second.get_outcome(), "mutating returned outcome does not alter resolution")


func _expect_resolve_rejected(baseline: MonthStateScript, frozen: FrozenPlanScript, label: String) -> Array[String]:
	var before := baseline.to_json_text() if baseline != null else ""
	var resolution := ResolverScript.resolve(baseline, frozen)
	_check(not resolution.is_ok() and not resolution.get_errors().is_empty(), "resolve rejects " + label)
	_check(resolution.get_state() == null and resolution.get_outcome().is_empty(), "rejected resolve exposes nothing: " + label)
	if baseline != null:
		_check_eq(baseline.to_json_text(), before, "rejected resolve leaves baseline unchanged: " + label)
	return resolution.get_errors()


func _test_resolve_rejects_malformed() -> void:
	var baseline := MonthStateScript.make_fixture()
	_expect_resolve_rejected(null, _frozen_for(baseline, _choices(1, 1, 1)), "null baseline")
	_expect_resolve_rejected(baseline, null, "null plan")
	_expect_resolve_rejected(baseline, _frozen_for(baseline, {"sample_a": 1, "sample_b": 1}), "missing id")
	var extra := _choices(1, 1, 1)
	extra["sample_wide"] = 0
	_expect_resolve_rejected(baseline, _frozen_for(baseline, extra), "derived id in choices")
	extra = _choices(1, 1, 1)
	extra["sample_x"] = 0
	_expect_resolve_rejected(baseline, _frozen_for(baseline, extra), "unknown id")
	_expect_resolve_rejected(baseline, _frozen_for(baseline, {"sample_a": 1.0, "sample_b": 1, "sample_c": 1}), "float value")
	_expect_resolve_rejected(baseline, _frozen_for(baseline, {"sample_a": "1", "sample_b": 1, "sample_c": 1}), "string value")
	_expect_resolve_rejected(baseline, _frozen_for(baseline, _choices(101, 1, 1)), "value above bound")
	_expect_resolve_rejected(baseline, _frozen_for(baseline, _choices(1, 1, -1)), "negative roll count")
	_expect_resolve_rejected(baseline, FrozenPlanScript.create("other-run", 1, 0, _choices(1, 1, 1)), "other run")
	_expect_resolve_rejected(baseline, FrozenPlanScript.create(baseline.run_id, 2, 0, _choices(1, 1, 1)), "other month")
	_expect_resolve_rejected(baseline, FrozenPlanScript.create(baseline.run_id, 1, 1, _choices(1, 1, 1)), "other generation")
	var invalid := MonthStateScript.make_fixture()
	invalid.fixture_values["Bad"] = 1
	_expect_resolve_rejected(invalid, _frozen_for(invalid, _choices(1, 1, 1)), "invalid baseline id")
	invalid = MonthStateScript.make_fixture()
	invalid.rng = null
	_expect_resolve_rejected(invalid, _frozen_for(invalid, _choices(1, 1, 1)), "baseline without rng")


func _test_resolve_overflow_and_exhaustion() -> void:
	var wide := MonthStateScript.make_fixture()
	wide.fixture_values["sample_wide"] = INT64_MAX - 10
	_expect_resolve_rejected(wide, _frozen_for(wide, _choices(20, 0, 0)), "wide value overflow")
	var ok := ResolverScript.resolve(wide, _frozen_for(wide, _choices(10, 0, 0)))
	_check(ok.is_ok() and ok.get_state().fixture_values["sample_wide"] == INT64_MAX, "wide value may reach int64 max exactly")

	var rolls := MonthStateScript.make_fixture()
	rolls.fixture_values["sample_roll_total"] = INT64_MAX - 5
	_expect_resolve_rejected(rolls, _frozen_for(rolls, _choices(1, 1, 4)), "roll total overflow")

	var month := MonthStateScript.make_fixture()
	month.month = INT64_MAX
	var errors := _expect_resolve_rejected(month, _frozen_for(month, _choices(1, 1, 0)), "exhausted month counter")
	_check(errors.has("resolve: month counter exhausted"), "month exhaustion reported")

	var generation := MonthStateScript.make_fixture()
	generation.generation = INT64_MAX
	errors = _expect_resolve_rejected(generation, _frozen_for(generation, _choices(1, 1, 0)), "exhausted generation counter")
	_check(errors.has("resolve: generation counter exhausted"), "generation exhaustion reported")

	var near := MonthStateScript.make_fixture()
	near.rng = _rng_with_draws(RngScript.MAX_DRAWS - 2)
	errors = _expect_resolve_rejected(near, _frozen_for(near, _choices(1, 1, 4)), "rng exhausted mid-resolve")
	_check(errors.has("resolve: rng draw counter exhausted"), "rng exhaustion reported")
	_check(not near.rng.has_overrun() and near.rng.get_draw_count() == RngScript.MAX_DRAWS - 2, "baseline rng untouched by failed resolve")

	var last := ResolverScript.resolve(near, _frozen_for(near, _choices(1, 1, 2)))
	_check(last.is_ok(), "resolve using the final permitted draws succeeds")
	if last.is_ok():
		var final_state := last.get_state()
		_check_eq(final_state.rng.remaining_draws(), 0, "no draws remain")
		_check(final_state.validate().is_empty(), "state at MAX_DRAWS still valid")
		_expect_resolve_rejected(final_state, _frozen_for(final_state, _choices(1, 1, 1)), "any draw after MAX_DRAWS")
		_check(ResolverScript.resolve(final_state, _frozen_for(final_state, _choices(1, 1, 0))).is_ok(), "month without draws still resolves at MAX_DRAWS")


# --- Replay -----------------------------------------------------------------

## Deterministic synthetic choices for a month (all within fixture bounds).
func _choices_for_month(month: int) -> Dictionary:
	return _choices((month * 37) % 101, (month * 13) % 101 - 50, month % 10)


## Runs count months from start through Plan -> freeze -> Resolver.
## Returns {"state": MonthState, "log": Array[String]} or {} on failure.
func _run_months(start: MonthStateScript, count: int) -> Dictionary:
	var state := start.duplicate_state()
	var outcome_log: Array[String] = []
	for i in count:
		var plan := _open(state)
		if plan == null or not _edit(plan, _choices_for_month(state.month)):
			return {}
		var resolution := ResolverScript.resolve(state, plan.freeze())
		if not resolution.is_ok():
			printerr("month %d failed: " % state.month, resolution.get_errors())
			return {}
		outcome_log.append(JSON.stringify(resolution.get_outcome()))
		state = resolution.get_state()
	return {"state": state, "log": outcome_log}


func _test_replay_100_months() -> void:
	var fixture := MonthStateScript.make_fixture()
	var first := _run_months(fixture, 100)
	var second := _run_months(fixture, 100)
	_check(not first.is_empty() and not second.is_empty(), "100-month replays complete")
	if first.is_empty() or second.is_empty():
		return
	var final_state: MonthStateScript = first["state"]
	_check_eq(final_state.to_json_text(), (second["state"] as MonthStateScript).to_json_text(), "replay final state identical")
	_check_eq(first["log"], second["log"], "replay outcome log identical")
	_check_eq(final_state.month, 101, "100 months advanced")
	_check_eq(final_state.generation, 100, "100 generations advanced")

	var expected_wide := FIXTURE_WIDE
	var expected_rolls := 0
	for month in range(1, 101):
		var choices := _choices_for_month(month)
		expected_wide += choices["sample_a"] + choices["sample_b"]
		expected_rolls += choices["sample_c"]
	_check_eq(final_state.fixture_values["sample_wide"], expected_wide, "wide value exact after 100 months")
	var roll_total := 0
	var roll_count := 0
	var draws := 0
	for line in first["log"]:
		var outcome: Dictionary = JSON.parse_string(line)
		roll_total += int(outcome["roll_sum"])
		roll_count += (outcome["rolls"] as Array).size()
		draws += int(outcome["draws_used"])
	_check_eq(roll_count, expected_rolls, "one roll per unit of sample_c")
	_check_eq(final_state.fixture_values["sample_roll_total"], roll_total, "roll total equals sum of outcomes")
	_check_eq(final_state.rng.get_draw_count(), draws, "rng draw count equals draws used")
	_check_eq(fixture.to_json_text(), MonthStateScript.make_fixture().to_json_text(), "replay did not mutate start state")

	# Save after 50 months (strict JSON round trip), restore and continue.
	var head := _run_months(fixture, 50)
	_check(not head.is_empty(), "first 50 months complete")
	if head.is_empty():
		return
	var errors: Array[String] = []
	var restored := MonthStateScript.from_json_text((head["state"] as MonthStateScript).to_json_text(), errors)
	_check(restored != null and errors.is_empty(), "month-51 state restores from JSON")
	if restored == null:
		return
	var tail := _run_months(restored, 50)
	_check(not tail.is_empty(), "last 50 months complete")
	if tail.is_empty():
		return
	_check_eq((tail["state"] as MonthStateScript).to_json_text(), final_state.to_json_text(), "restore + continue equals uninterrupted run")
	var joined: Array = (head["log"] as Array) + (tail["log"] as Array)
	_check_eq(joined, first["log"] as Array, "restore + continue outcome log equals uninterrupted run")

	# Golden digest, independently reproduced by a separate Python PCG32 replay.
	_check_eq(final_state.to_json_text().sha256_text(), REPLAY_100_SHA256, "100-month final state matches pinned golden digest")
