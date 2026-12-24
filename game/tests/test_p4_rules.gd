extends SceneTree
## Headless P4 construction-project tests: state, wire format, plan and action
## point, commission eligibility/funding, project work, priorities and
## override, shared workforce and reductions, completion, cancellation, pause,
## forecast == seal, resolver rejects, bounds and the pure 100-month replay (no
## storage, no UI).
##
##   godot --headless --path . --script res://tests/test_p4_rules.gd
##
## Exit code 0 when every check passes, 1 otherwise. Every expected number is
## computed by hand from the documented rules (see comments), not taken from
## the implementation.

const StateScript := preload("res://domain/p4_month_state.gd")
const RulesScript := preload("res://domain/p4_rules.gd")
const WireScript := preload("res://domain/p4_wire.gd")
const PlanScript := preload("res://domain/p4_plan.gd")
const ForecastScript := preload("res://domain/p4_forecast.gd")
const ResolverScript := preload("res://domain/p4_resolver.gd")
const FrozenPlanScript := preload("res://domain/frozen_plan.gd")
const MonthStateScript := preload("res://domain/month_state.gd")
const P2StateScript := preload("res://domain/p2_month_state.gd")
const P3StateScript := preload("res://domain/p3_month_state.gd")
const P3RulesScript := preload("res://domain/p3_rules.gd")
const P2WireScript := preload("res://domain/p2_wire.gd")
const ReplayScript := preload("res://app/p4_replay_diagnostic.gd")

const INT64_MAX := 9223372036854775807

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_test_fixture_and_round_trip()
	_test_state_strict()
	_test_wire_lists()
	_test_project_ids()
	_test_plan_basics_and_action_point()
	_test_commission_eligibility()
	_test_plan_rejects()
	_test_commission_funded_and_progress_same_month()
	_test_blocked_commission_and_override()
	_test_blocked_by_competing_priority()
	_test_partial_stalled_and_reserved_workers()
	_test_completion_next_month()
	_test_pause_retains_progress()
	_test_cancel_and_ids_unique()
	_test_action_point_refresh_no_carry()
	_test_priority_ties_and_housing()
	_test_proportional_reduction()
	_test_forecast_matches_seal()
	_test_resolve_rejects()
	_test_integer_bounds()
	_test_month1_values()
	_test_summary_and_views()
	_test_replay_100_months()
	print("test_p4_rules: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


# --- Harness ------------------------------------------------------------------

func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + label)


func _check_eq(actual: Variant, expected: Variant, label: String) -> void:
	_checks += 1
	if typeof(actual) != typeof(expected) or actual != expected:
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
	var ok := plan.apply_edits(edits, errors)
	if not ok:
		printerr("edit rejected: ", errors)
	return ok


## Complete choices: the baseline values plus edits (not checked).
func _choices(baseline: StateScript, edits: Dictionary) -> Dictionary:
	var choices := RulesScript.baseline_choices(baseline.assignments, baseline.projects)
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


func _resolve(baseline: StateScript, edits: Dictionary) -> StateScript:
	var resolution := ResolverScript.resolve(baseline, _frozen(baseline, edits))
	if not resolution.is_ok():
		printerr("resolve failed: ", resolution.get_errors())
		return null
	return resolution.get_state()


func _ok(record: Dictionary, label: String) -> bool:
	_check(not record.is_empty(), label + ": month simulated")
	return not record.is_empty()


func _people(adults: int, children: int, elderly: int) -> Dictionary:
	return {"adults": adults, "children": children, "elderly": elderly}


func _commission(kind: String, workers: int, priority: String = "normal", reserve: bool = false) -> Dictionary:
	return {"commission_kind": kind, "commission_workers": workers, "commission_priority": priority, "commission_reserve": reserve}


func _merge(a: Dictionary, b: Dictionary) -> Dictionary:
	var out := a.duplicate()
	for key in b:
		out[key] = b[key]
	return out


## Fixture with the given stocks and people, nobody assigned, no background
## flow, no needs, ample housing without demand and no migration.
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


func _at(state: StateScript, month: int, streak: int = 0) -> StateScript:
	state.month = month
	state.generation = month - 1
	state.hardship_streak = streak
	return state


## Appends an open project numbered next_project_seq, commissioned in the month
## of its number (one per month); moves the state later when needed.
func _add_project(state: StateScript, kind: String, progress: int, workers: int, priority: String) -> String:
	var seq := state.next_project_seq
	var pid := RulesScript.project_id(seq)
	state.projects.append({"commissioned_month": seq, "id": pid, "kind": kind, "priority": priority, "progress": progress, "workers": workers})
	state.next_project_seq = seq + 1
	if state.month <= seq:
		state.month = seq + 1
		state.generation = state.month - 1
	return pid


## Month 10: farm #1 (progress 3, 2 workers, normal), one completed farm
## (project 2), quarry #3 (progress 0, 1 worker, high).
func _project_state() -> StateScript:
	var state := _at(StateScript.make_fixture(), 10)
	_add_project(state, "farm", 3, 2, "normal")
	state.next_project_seq = 3
	state.buildings["farm"] = 1
	_add_project(state, "quarry", 0, 1, "high")
	return state


func _ledger_ok(record: Dictionary) -> bool:
	for r in RulesScript.RESOURCE_IDS:
		var e: Dictionary = record["ledger"][r]
		var identity: int = e["opening"] + e["background_applied"] + e["production"] - e["household_topup"] \
			- e["project_upfront_paid"] - e["project_work_paid"] - e["housing_paid"]
		if e["closing"] < 0 or identity != e["closing"]:
			return false
	return true


# --- State --------------------------------------------------------------------

func _test_fixture_and_round_trip() -> void:
	var state := StateScript.make_fixture()
	_check(state.validate().is_empty(), "P4 fixture validates")
	var text := state.to_json_text()
	_check(text.contains("\"run_kind\":\"p4_projects\""), "state carries explicit run kind")
	_check(text.contains("\"format\":\"towngame.p4_month_state\""), "state carries P4 format")
	_check(text.contains("\"projects\":[]") and text.contains("\"next_project_seq\":\"1\""), "fixture has no projects and project number 1 next")
	_check(text.contains("\"buildings\":{\"farm\":\"0\",\"quarry\":\"0\"}"), "fixture has no buildings")
	_check(not text.contains("claim") and not text.contains("action_point") and not text.contains("reserve"), "no claims, stored AP or override in the state")
	var p3 := P3StateScript.make_fixture()
	_check_eq([_canon(state.stocks), _canon(state.population), _canon(state.assignments), state.housing_units],
		[_canon(p3.stocks), _canon(p3.population), _canon(p3.assignments), p3.housing_units], "same starter town as P3")
	var p4_inputs := state.fixture_inputs.duplicate(true)
	p4_inputs.erase("project_kinds")
	_check_eq(_canon(p4_inputs), _canon(p3.fixture_inputs), "P3 household/migration knobs unchanged")
	var farm: Dictionary = state.fixture_inputs["project_kinds"]["farm"]
	var quarry: Dictionary = state.fixture_inputs["project_kinds"]["quarry"]
	_check_eq(_canon(farm), _canon({"capacity_bonus": 6, "job": "food", "max_workers": 4, "unit_cost": {"coin": 0, "food": 0, "stone": 0, "wood": 1},
		"upfront_cost": {"coin": 10, "food": 0, "stone": 2, "wood": 6}, "work_units": 8}), "provisional farm data")
	_check_eq(_canon(quarry), _canon({"capacity_bonus": 5, "job": "stone", "max_workers": 5, "unit_cost": {"coin": 0, "food": 1, "stone": 0, "wood": 1},
		"upfront_cost": {"coin": 12, "food": 0, "stone": 0, "wood": 4}, "work_units": 10}), "provisional quarry data")

	var errors: Array[String] = []
	var reloaded := StateScript.from_json_text(text, errors)
	_check(reloaded != null and errors.is_empty() and reloaded.equals(state), "state JSON round trip")
	_check_eq(reloaded.to_json_text() if reloaded != null else "", text, "round trip is byte-identical")
	_check_eq(StateScript.make_fixture().to_json_text(), text, "fixture serialization is stable")

	var with_projects := _project_state()
	_check(with_projects.validate().is_empty(), "state with projects validates: %s" % [with_projects.validate()])
	errors = []
	var again := StateScript.from_json_text(with_projects.to_json_text(), errors)
	_check(again != null and again.equals(with_projects), "state with projects round trips: %s" % [errors])
	_check(with_projects.to_json_text().contains("\"id\":\"project_000001\"") and with_projects.to_json_text().contains("\"progress\":\"3\""), "projects serialized with stable ids and decimal strings")

	var copy := with_projects.duplicate_state()
	copy.projects[0]["progress"] = 7
	copy.buildings["farm"] = 0
	copy.fixture_inputs["project_kinds"]["farm"]["work_units"] = 1
	copy.rng.next_u32()
	_check(with_projects.validate().is_empty() and with_projects.projects[0]["progress"] == 3, "duplicate_state is a deep, independent copy")


const STATE_MUTATIONS := [
	"extra key", "missing key", "numeric month", "projects not a list", "project numeric progress",
	"project extra field", "project bad id", "project ids unsorted", "project id at next number",
	"project unknown kind", "project complete", "project over max workers", "project commissioned this month",
	"project months not increasing", "project bad priority", "next number beyond months", "next number too small",
	"buildings above created", "buildings unknown kind", "workers above adults", "jobs above capacity",
	"kind unknown job", "kind zero work units", "kind missing", "inputs without project kinds", "claims stored",
	"action points stored", "run kind", "format", "schema", "rng missing", "negative stock", "streak above month",
	"bool as count", "float text",
]


func _mutate_state(label: String, d: Dictionary) -> void:
	match label:
		"extra key":
			d["note"] = "x"
		"missing key":
			d.erase("projects")
		"numeric month":
			d["month"] = 10
		"projects not a list":
			d["projects"] = {}
		"project numeric progress":
			d["projects"][0]["progress"] = 3
		"project extra field":
			d["projects"][0]["note"] = "x"
		"project bad id":
			d["projects"][0]["id"] = "project_1"
		"project ids unsorted":
			(d["projects"] as Array).reverse()
		"project id at next number":
			d["projects"][1]["id"] = "project_000004"
		"project unknown kind":
			d["projects"][0]["kind"] = "mine"
		"project complete":
			d["projects"][0]["progress"] = "8"
		"project over max workers":
			d["projects"][0]["workers"] = "5"
		"project commissioned this month":
			d["projects"][1]["commissioned_month"] = "10"
		"project months not increasing":
			d["projects"][1]["commissioned_month"] = "1"
		"project bad priority":
			d["projects"][0]["priority"] = "urgent"
		"next number beyond months":
			d["next_project_seq"] = "11"
		"next number too small":
			d["next_project_seq"] = "3"
		"buildings above created":
			d["buildings"]["farm"] = "2"
		"buildings unknown kind":
			d["buildings"]["mine"] = "0"
		"workers above adults":
			d["population"]["adults"] = "16"
		"jobs above capacity":
			d["fixture_inputs"]["job_capacity"]["food"] = "1"
		"kind unknown job":
			d["fixture_inputs"]["project_kinds"]["farm"]["job"] = "iron"
		"kind zero work units":
			d["fixture_inputs"]["project_kinds"]["quarry"]["work_units"] = "0"
		"kind missing":
			d["fixture_inputs"]["project_kinds"].erase("quarry")
		"inputs without project kinds":
			d["fixture_inputs"].erase("project_kinds")
		"claims stored":
			d["claims"] = {}
		"action points stored":
			d["action_points"] = "1"
		"run kind":
			d["run_kind"] = "p3_workforce"
		"format":
			d["format"] = "towngame.p3_month_state"
		"schema":
			d["schema_version"] = "2"
		"rng missing":
			d["rng"] = null
		"negative stock":
			d["stocks"]["wood"] = "-1"
		"streak above month":
			d["hardship_streak"] = "10"
		"bool as count":
			d["projects"][0]["workers"] = true
		"float text":
			d["projects"][0]["progress"] = "3.0"


func _test_state_strict() -> void:
	for label in STATE_MUTATIONS:
		var d := _project_state().to_dict()
		_mutate_state(label, d)
		var errors: Array[String] = []
		var parsed := StateScript.from_dict(JSON.parse_string(JSON.stringify(d)), errors)
		_check(parsed == null and not errors.is_empty(), "state rejects " + label)

	var errors: Array[String] = []
	_check(StateScript.from_dict(P3StateScript.make_fixture().to_dict(), errors) == null, "P3 state is not loaded as a P4 state")
	errors = []
	_check(StateScript.from_dict(P2StateScript.make_fixture().to_dict(), errors) == null, "P2 state is not loaded as a P4 state")
	errors = []
	_check(StateScript.from_dict(MonthStateScript.make_fixture().to_dict(), errors) == null, "P1 state is not loaded as a P4 state")
	errors = []
	_check(P3StateScript.from_dict(StateScript.make_fixture().to_dict(), errors) == null, "P4 state is not loaded as a P3 state")
	errors = []
	_check(P2StateScript.from_dict(StateScript.make_fixture().to_dict(), errors) == null, "P4 state is not loaded as a P2 state")

	var bad := _project_state()
	bad.projects[0]["workers"] = 2.0
	_check(not bad.validate().is_empty(), "float project workers invalid in memory")
	bad = _project_state()
	bad.population["adults"] = 16
	_check(_any_contains(bad.validate(), "adults available"), "jobs + project workers above adults invalid in memory")
	bad = StateScript.make_fixture()
	bad.next_project_seq = 2
	_check(_any_contains(bad.validate(), "one action point per month"), "a project before any sealed month is invalid (AP bound)")


func _test_wire_lists() -> void:
	var schema := [{"a": "nat"}, 2]
	var errors: Array[String] = []
	_check_eq(_canon(WireScript.to_wire([{"a": 1}, {"a": 2}], schema, "x", errors)), "[{\"a\":\"1\"},{\"a\":\"2\"}]", "list encodes in order")
	_check(WireScript.to_wire([{"a": 1}, {"a": 2}, {"a": 3}], schema, "x", errors) == null, "list above its maximum rejected")
	_check(WireScript.to_wire({"a": 1}, schema, "x", errors) == null, "dictionary is not a list")
	_check(WireScript.from_wire([{"a": 1}], schema, "x", errors) == null, "JSON number in a list rejected")
	errors = []
	_check_eq(WireScript.from_wire([{"a": "4"}], schema, "x", errors), [{"a": 4}], "list decodes")
	_check(WireScript.to_wire([], [{"a": "nat"}], "x", errors) == null, "malformed list schema rejected")


func _test_project_ids() -> void:
	_check_eq([RulesScript.project_id(1), RulesScript.project_id(42), RulesScript.project_id(RulesScript.PROJECT_SEQ_MAX)],
		["project_000001", "project_000042", "project_999999"], "project ids are zero-padded and sort by number")
	_check_eq([RulesScript.project_seq("project_000001"), RulesScript.project_seq("project_999999")], [1, 999999], "project numbers parse")
	for bad in ["project_000000", "project_00001", "project_1000000", "project_00000a", "Project_000001", "", 5, null]:
		_check_eq(RulesScript.project_seq(bad), -1, "invalid project id %s" % [bad])
	_check_eq(RulesScript.project_label("quarry", "project_000012"), "Quarry #12", "plain project label")


# --- Plan and action point ----------------------------------------------------

func _test_plan_basics_and_action_point() -> void:
	_check_eq(RulesScript.choice_ids([]), ["assign_food", "assign_stone", "assign_wood", "commission_kind", "commission_priority",
		"commission_reserve", "commission_workers"] as Array[String], "P4 choice ids without projects")
	_check_eq(RulesScript.choice_ids(["project_000001"]), ["assign_food", "assign_stone", "assign_wood", "commission_kind",
		"commission_priority", "commission_reserve", "commission_workers", "project_000001_cancel", "project_000001_priority",
		"project_000001_reserve", "project_000001_workers"] as Array[String], "project choice ids")
	_check_eq(RulesScript.subpage_ids(), ["commission", "projects", "protection", "workforce"] as Array[String], "P4 subpages")
	_check_eq([RulesScript.subpage_of("commission_reserve"), RulesScript.subpage_of("project_000001_reserve"), RulesScript.subpage_of("project_000001_cancel"),
		RulesScript.subpage_of("commission_kind"), RulesScript.subpage_of("assign_wood")], ["protection", "protection", "projects", "commission", "workforce"], "subpage of each choice")

	var baseline := StateScript.make_fixture()
	var plan := _open(baseline)
	if plan == null:
		_check(false, "plan opens on P4 fixture")
		return
	_check_eq(_canon(plan.get_values()), _canon({"assign_food": 8, "assign_stone": 2, "assign_wood": 4, "commission_kind": "none",
		"commission_priority": "normal", "commission_reserve": false, "commission_workers": 0}), "plan starts at standing assignments, no commission")
	_check_eq(_canon(plan.get_action_points()), _canon({"per_month": 1, "reserved": 0, "available": 1}), "one action point available")
	_check(not plan.has_pending_commission() and plan.get_pending_commission().is_empty() and not plan.has_pending_changes(), "new plan is clean")
	_check_eq([plan.get_workforce(), plan.get_assigned_total(), plan.get_unassigned()], [24, 14, 10], "workforce 24, 14 assigned, 10 unassigned")

	_check(_edit(plan, _commission("farm", 2)), "commission farm accepted")
	_check_eq(_canon(plan.get_action_points()), _canon({"per_month": 1, "reserved": 1, "available": 0}), "commission reserves the action point")
	_check_eq(plan.get_unassigned(), 8, "commission workers come from the shared workforce")
	_check_eq(_canon(plan.get_pending_commission()), _canon({"kind": "farm", "label": "New Farm", "id": "project_000001", "workers": 2, "priority": "normal", "reserve": false}),
		"pending commission visible with the number it would get")
	_check_eq(plan.pending_changes(), [{"id": "commission_kind", "from": "none", "to": "farm"}, {"id": "commission_workers", "from": 0, "to": 2}], "pending commission changes")
	_check(_edit(plan, {"commission_kind": "none", "commission_workers": 0}), "cancel the pending proposal")
	_check_eq(_canon(plan.get_action_points()), _canon({"per_month": 1, "reserved": 0, "available": 1}), "cancelling the proposal restores the action point")
	_check(plan.undo() and plan.has_pending_commission(), "undo brings the proposal back")
	var errors: Array[String] = []
	_check(plan.reset_subpage("commission", errors) and not plan.has_pending_commission(), "reset commission subpage")
	_check(plan.undo() and _edit(plan, {"commission_reserve": true}) and plan.has_override(), "commission override")
	_check(plan.reset_subpage("commission", errors) and not plan.has_override() and not plan.has_pending_commission(), "resetting the commission also drops its override")
	plan.reset_all()
	_check(not plan.has_pending_changes(), "reset all clears pending")
	_check(plan.get_baseline().equals(baseline), "baseline unchanged by edits/resets/undo")
	_check_eq(baseline.to_json_text(), StateScript.make_fixture().to_json_text(), "plan editing never changes the committed state")

	var with_projects := _project_state()
	var project_plan := _open(with_projects)
	_check_eq([project_plan.get_value("project_000001_workers"), project_plan.get_value("project_000003_priority"), project_plan.get_value("project_000001_cancel")],
		[2, "high", false], "project choices start at the committed workers and priority")
	_check_eq(project_plan.get_assigned_total(), 17, "committed project workers count in the shared workforce")
	_check_eq(_canon(project_plan.get_job_capacity()), _canon({"food": 36, "stone": 30, "wood": 40}), "completed farm adds 6 food places")
	_check(_edit(project_plan, {"project_000001_workers": 0}), "pause by assigning zero workers")
	_check_eq(project_plan.get_unassigned(), 9, "paused workers are free in the plan")
	_check(project_plan.reset_subpage("projects", errors) and project_plan.get_value("project_000001_workers") == 2, "reset projects subpage")
	_check(project_plan.undo() and project_plan.get_value("project_000001_workers") == 0, "undo the reset")
	_check(_edit(project_plan, {"assign_food": 17}), "give the freed workers to food (24 of 24 assigned)")
	var before_reset := _canon(project_plan.get_values())
	errors = []
	_check(not project_plan.reset_subpage("projects", errors) and _any_contains(errors, "adults available"), "resetting projects is refused when it would overassign")
	_check_eq(_canon(project_plan.get_values()), before_reset, "refused reset changes nothing")


func _expect_edit_rejected(plan: PlanScript, edits: Dictionary, label: String, fragment: String = "") -> void:
	var before := _canon(plan.get_values())
	var depth := plan.get_undo_depth()
	var errors: Array[String] = []
	_check(not plan.apply_edits(edits, errors) and not errors.is_empty(), "edit rejected: " + label)
	if not fragment.is_empty():
		_check(_any_contains(errors, fragment), "rejection explains '%s': %s (%s)" % [fragment, label, errors])
	_check_eq(_canon(plan.get_values()), before, "rejected edit changes nothing: " + label)
	_check_eq(plan.get_undo_depth(), depth, "rejected edit not recorded: " + label)


func _test_commission_eligibility() -> void:
	# Farm needs coin 10, stone 2, wood 6 up front; 5 wood in store. Wood
	# workers would produce 8 wood this month, but projected production never
	# counts (no borrowing).
	var state := _bare_state({"coin": 20, "stone": 5, "wood": 5}, _people(10, 0, 0))
	state.assignments = {"food": 0, "stone": 0, "wood": 4}
	var plan := _open(state)
	_expect_edit_rejected(plan, _commission("farm", 0), "farm with 5 of 6 wood at the opening", "Farm needs 6 wood up front; only 5 in store")
	_check(not plan.has_pending_commission() and plan.get_action_points()["available"] == 1, "rejected request keeps the action point")
	var options := plan.commission_options()
	_check_eq([options[0]["kind"], options[0]["eligible"], options[1]["kind"], options[1]["eligible"]], ["farm", false, "quarry", true], "catalogue availability from the opening stock")
	_check(_any_contains(options[0]["reasons"] as Array[String], "only 5 in store"), "catalogue explains why farm is unavailable")
	_check_eq(_canon(options[0]["total_cost"]), _canon({"coin": 10, "food": 0, "stone": 2, "wood": 14}), "farm total cost = upfront + 8 units * 1 wood")
	_check_eq(_canon(options[1]["total_cost"]), _canon({"coin": 12, "food": 10, "stone": 0, "wood": 14}), "quarry total cost = upfront + 10 units * (food 1, wood 1)")
	_check(_edit(plan, _commission("quarry", 0)), "quarry (4 wood up front) accepted")
	options = plan.commission_options()
	_check(not options[0]["eligible"] and not options[1]["eligible"] and options[1]["pending"], "with a proposal pending nothing else can be chosen")
	_check(_any_contains(options[0]["reasons"] as Array[String], "No action point left"), "catalogue explains the reserved action point")
	_check(_edit(plan, {"commission_kind": "none"}), "drop the proposal")

	var poor := _bare_state({"coin": 9, "stone": 2, "wood": 6}, _people(10, 0, 0))
	_expect_edit_rejected(_open(poor), _commission("farm", 0), "farm without coin", "needs 10 coin")

	# Limits: 32 open projects; project numbers exhausted.
	var full := _bare_state({"coin": 100, "stone": 100, "wood": 100}, _people(10, 0, 0))
	for i in RulesScript.MAX_ACTIVE_PROJECTS:
		_add_project(full, "farm", 0, 0, "normal")
	_check(full.validate().is_empty(), "32 open projects are valid")
	_expect_edit_rejected(_open(full), _commission("quarry", 0), "33rd open project", "at most 32 projects")
	var too_many := full.duplicate_state()
	_add_project(too_many, "farm", 0, 0, "normal")
	_check(not too_many.validate().is_empty(), "33 open projects are not a valid state")
	var exhausted := _at(_bare_state({"coin": 100, "stone": 100, "wood": 100}, _people(10, 0, 0)), RulesScript.PROJECT_SEQ_MAX + 2)
	exhausted.next_project_seq = RulesScript.PROJECT_SEQ_MAX + 1
	_check(exhausted.validate().is_empty(), "all project numbers used is a valid state")
	_expect_edit_rejected(_open(exhausted), _commission("farm", 0), "no project numbers left", "no project numbers are left")


func _test_plan_rejects() -> void:
	var plan := _open(_project_state())
	_expect_edit_rejected(plan, {}, "empty command")
	_expect_edit_rejected(plan, {"assign_iron": 1}, "unknown job")
	_expect_edit_rejected(plan, {"project_000002_workers": 1}, "completed project is not editable")
	_expect_edit_rejected(plan, {"project_000009_workers": 1}, "unknown project")
	_expect_edit_rejected(plan, {"project_000001_progress": 5}, "progress is not editable")
	_expect_edit_rejected(plan, {"buildings": 2}, "buildings are not editable")
	_expect_edit_rejected(plan, {"action_points": 2}, "action points are not editable")
	_expect_edit_rejected(plan, {"commission_kind": "mine"}, "unknown kind")
	_expect_edit_rejected(plan, {"commission_kind": 1}, "numeric kind")
	_expect_edit_rejected(plan, {"project_000001_workers": 2.0}, "float workers")
	_expect_edit_rejected(plan, {"project_000001_workers": -1}, "negative workers")
	_expect_edit_rejected(plan, {"project_000001_workers": "2"}, "string workers")
	_expect_edit_rejected(plan, {"project_000001_priority": "urgent"}, "unknown priority")
	_expect_edit_rejected(plan, {"project_000001_cancel": 1}, "int cancel")
	_expect_edit_rejected(plan, {"project_000001_workers": 5}, "farm above 4 workers", "at most 4 can work on it")
	_expect_edit_rejected(plan, _commission("quarry", 6), "quarry above 5 workers", "at most 5 can work on it")
	_expect_edit_rejected(plan, {"commission_workers": 1}, "workers without a commission", "none is chosen")
	_expect_edit_rejected(plan, {"commission_reserve": true}, "override without a commission", "none is chosen")
	_expect_edit_rejected(plan, {"project_000001_cancel": true}, "cancel while workers stay assigned", "keeps no workers")
	_expect_edit_rejected(plan, {"project_000001_cancel": true, "project_000001_workers": 0, "project_000001_reserve": true}, "cancel with override", "keeps no workers and no override")
	# 24 adults: jobs 14 + projects 3 = 17; 7 free.
	_check(_edit(plan, _commission("farm", 4)), "commission with 4 of the 7 free workers")
	_expect_edit_rejected(plan, {"assign_food": 12}, "jobs above the shared workforce", "only 24 adults available")
	_expect_edit_rejected(plan, {"project_000003_workers": 5}, "project above the shared workforce", "adults available")
	_check(_edit(plan, {"assign_food": 11}), "exactly every adult assigned (11 + 2 + 4 + 2 + 1 + 4)")
	_check_eq(plan.get_unassigned(), 0, "no adult unassigned at the boundary")
	_expect_edit_rejected(plan, {"assign_food": 37}, "food above 36 places", "only 36 places")


# --- Funding and work ---------------------------------------------------------

func _test_commission_funded_and_progress_same_month() -> void:
	# coin 10, stone 2, wood 10; farm with 3 workers: upfront 10/2/6 leaves
	# wood 4; 3 units of 1 wood are funded -> wood 1, progress 3.
	var state := _bare_state({"coin": 10, "stone": 2, "wood": 10}, _people(10, 0, 0))
	var rec := _record(state, _commission("farm", 3))
	if not _ok(rec, "funded commission"):
		return
	var c: Dictionary = rec["commission"]
	_check_eq(rec["allocation_order"], ["need_food", "need_heating", "housing", "commission"], "normal commission after housing")
	_check_eq([c["status"], c["id"], c["new"], c["work_wanted"], c["work_done"], c["progress_after"], c["blocked_by"]],
		["progressed", "project_000001", true, 3, 3, 3, []], "funded and progressing in its commissioning month")
	_check_eq(_canon(c["upfront"]["wood"]), _canon({"available": 10, "needed": 6, "paid": 6}), "upfront wood paid in full")
	_check_eq(_canon(c["materials"]["wood"]), _canon({"available": 4, "needed": 3, "paid": 3}), "work paid from what is left after the upfront")
	var wood: Dictionary = rec["ledger"]["wood"]
	_check_eq([wood["opening"], wood["project_upfront_paid"], wood["project_work_paid"], wood["closing"]], [10, 6, 3, 1], "wood ledger: upfront and work each debited once")
	_check_eq([rec["ledger"]["coin"]["closing"], rec["ledger"]["stone"]["closing"]], [0, 0], "coin and stone upfront debited")
	_check(_ledger_ok(rec), "ledger identity with project upfront and work")
	_check_eq(_canon(rec["action_points"]), _canon({"per_month": 1, "reserved": 1, "spent": 1, "unspent": 0}), "action point spent once by the funded commission")
	_check_eq([rec["workforce"]["project_workers"], rec["workforce"]["project_workers_working"], rec["workforce"]["idle"]], [3, 3, 7], "3 project workers working, 7 idle")
	_check_eq(rec["next_project_seq_after"], 2, "project number used")
	_check_eq(_canon(rec["projects_after"]), _canon([{"commissioned_month": 1, "id": "project_000001", "kind": "farm", "priority": "normal", "progress": 3, "workers": 3}]), "new project carried with progress and workers")

	var next := _resolve(state, _commission("farm", 3))
	if next == null:
		_check(false, "funded commission resolves")
		return
	_check_eq([next.month, next.next_project_seq, next.stocks["wood"], next.projects.size()], [2, 2, 1, 1], "sealed: one project, number 2 next, wood 1")
	var next_plan := _open(next)
	_check_eq(_canon(next_plan.get_action_points()), _canon({"per_month": 1, "reserved": 0, "available": 1}), "next month: the action point refreshes")
	_check_eq([next_plan.get_value("project_000001_workers"), next_plan.get_unassigned()], [3, 7], "project workers persist into the next month")

	# Month 2: 1 wood left; one wood worker produces 2 more -> 3 units funded.
	var rec2 := _record(next, {"assign_wood": 1})
	if _ok(rec2, "production funds progressive work"):
		var p: Dictionary = rec2["projects"][0]
		_check_eq([p["status"], p["work_done"], p["progress_after"], rec2["ledger"]["wood"]["closing"]], ["progressed", 3, 6, 0], "this month's production pays work after the upfront")
	var rec3 := _record(next, {})
	if _ok(rec3, "material-limited progress"):
		var p: Dictionary = rec3["projects"][0]
		_check_eq([p["work_wanted"], p["work_done"], p["limited_by"], p["progress_after"]], [3, 1, ["wood"], 4], "only whole funded units progress")


func _test_blocked_commission_and_override() -> void:
	# 60 people need 6 wood heating; 6 wood in store. A farm (6 wood up front)
	# is eligible at the opening but its turn comes after household protection.
	var state := _bare_state({"coin": 10, "stone": 2, "wood": 6}, _people(20, 20, 20))
	state.fixture_inputs["need_per_100_people"]["heating"] = 10
	var edits := _merge(_commission("farm", 2), {"assign_food": 2})
	var rec := _record(state, edits)
	if not _ok(rec, "blocked commission"):
		return
	var c: Dictionary = rec["commission"]
	_check_eq([c["status"], c["blocked_by"], c["work_done"], c["workers"]], ["blocked", ["wood"], 0, 2], "blocked by wood at its turn")
	_check_eq(_canon(c["upfront"]["wood"]), _canon({"available": 0, "needed": 6, "paid": 0}), "nothing paid; 0 wood left at its turn")
	_check_eq([rec["needs"]["heating"]["supplied"], rec["needs"]["heating"]["unmet"]], [6, 0], "households protected first")
	_check_eq([rec["ledger"]["coin"]["closing"], rec["ledger"]["stone"]["closing"], rec["ledger"]["wood"]["project_upfront_paid"]], [10, 2, 0], "no partial payment")
	_check_eq(_canon(rec["action_points"]), _canon({"per_month": 1, "reserved": 1, "spent": 0, "unspent": 1}), "no action point spent")
	_check_eq([rec["next_project_seq_after"], rec["projects_after"]], [1, []], "no project created, no number used")
	_check_eq([rec["workforce"]["assigned_total"], rec["workforce"]["project_workers"], rec["workforce"]["project_workers_unused"], rec["workforce"]["idle"]], [2, 2, 2, 16],
		"blocked commission's workers stay unused this month (no implicit transfer)")
	_check_eq([rec["next_workforce"]["released"], rec["next_workforce"]["idle"]], [2, 18], "and are idle next month")
	var warnings := RulesScript.describe_warnings(rec)
	_check(_any_contains(warnings, "New Farm cannot start this month: it needs 6 wood up front but only 0 wood are left at its turn. Nothing is charged and the action point is kept."), "forecast says why it fails: %s" % [warnings])
	_check(_any_contains(warnings, "its 2 planned workers stay unused"), "unused workers explained")
	var next := _resolve(state, edits)
	if next == null:
		_check(false, "other choices still seal")
		return
	_check_eq([next.projects.size(), next.next_project_seq, next.assignments["food"], next.stocks["food"], next.stocks["coin"]], [0, 1, 2, 4, 10],
		"legitimate choices sealed, commission not charged")
	_check_eq(_open(next).get_action_points()["available"], 1, "next month: one action point (blocked commission spent nothing)")

	# Deliberate override: the new project's upfront comes before households.
	var override := _record(state, _merge(edits, {"commission_reserve": true}))
	if not _ok(override, "override commission"):
		return
	_check_eq(override["allocation_order"], ["commission", "need_food", "need_heating", "housing"], "override puts the commission first")
	_check_eq([override["commission"]["status"], override["commission"]["limited_by"], override["ledger"]["wood"]["project_upfront_paid"]], ["stalled", ["wood"], 6], "override: funded, no wood left for work")
	_check_eq([override["needs"]["heating"]["supplied"], override["needs"]["heating"]["unmet"], override["needs"]["heating"]["diverted_by_override"]], [0, 6, 6], "visible household hardship")
	_check(override["migration"]["hardship"], "override hardship counts toward the streak")
	_check_eq(override["override_projects"], ["commission"], "override listed")
	_check(_any_contains(RulesScript.describe_warnings(override), "Heating: households are short 6 of 6 wood this month. 6 of it goes to projects put ahead of households"), "override hardship quantified")
	var after := _resolve(state, _merge(edits, {"commission_reserve": true}))
	if after != null:
		var after_plan := _open(after)
		_check(not after_plan.has_override() and after_plan.get_value("project_000001_reserve") == false, "override is never inherited")
		_check(not after.to_json_text().contains("reserve"), "override not stored")


func _test_blocked_by_competing_priority() -> void:
	# Farm #1 (4 workers) and a new quarry (coin 12, wood 4 up front); 7 wood.
	var state := _at(_bare_state({"coin": 12, "food": 10, "wood": 7}, _people(10, 0, 0)), 10)
	_add_project(state, "farm", 0, 4, "high")
	_check(state.validate().is_empty(), "competing state valid")
	var rec := _record(state, _commission("quarry", 0))
	if not _ok(rec, "high farm first"):
		return
	_check_eq(rec["allocation_order"], ["need_food", "need_heating", "project_000001", "housing", "commission"], "high project before housing and the normal commission")
	_check_eq([rec["projects"][0]["work_done"], rec["commission"]["status"], rec["commission"]["blocked_by"]], [4, "blocked", ["wood"]], "high farm takes 4 wood; quarry blocked with 3 left")
	_check_eq([rec["ledger"]["coin"]["closing"], rec["ledger"]["wood"]["closing"], rec["action_points"]["spent"]], [12, 3, 0], "blocked quarry charged nothing")

	var low := _record(state, _merge(_commission("quarry", 0), {"project_000001_priority": "low"}))
	if not _ok(low, "low farm after"):
		return
	_check_eq(low["allocation_order"], ["need_food", "need_heating", "housing", "commission", "project_000001"], "low project after the normal commission")
	_check_eq([low["commission"]["status"], low["commission"]["new"], low["ledger"]["wood"]["project_upfront_paid"]], ["paused", true, 4], "quarry funded first (no workers yet)")
	var farm: Dictionary = low["projects"][0]
	_check_eq([farm["work_wanted"], farm["work_done"], farm["limited_by"], farm["status"]], [4, 3, ["wood"], "progressed"], "partial funding: 3 of 4 units")
	_check_eq(_canon(farm["materials"]["wood"]), _canon({"available": 3, "needed": 4, "paid": 3}), "whole units only, no partial payment")
	_check(_any_contains(RulesScript.describe_warnings(low), "Farm #1: only 3 of 4 work units can be paid for; not enough wood."), "partial funding explained")
	_check(_ledger_ok(low), "ledger identity with upfront and work")


func _test_partial_stalled_and_reserved_workers() -> void:
	var state := _at(_bare_state({"wood": 2}, _people(4, 0, 0)), 10)
	_add_project(state, "farm", 0, 4, "normal")
	var rec := _record(state, {})
	if _ok(rec, "partial"):
		var p: Dictionary = rec["projects"][0]
		_check_eq([p["work_wanted"], p["work_done"], p["progress_after"], p["status"]], [4, 2, 2, "progressed"], "2 wood fund 2 of 4 units")

	state.stocks["wood"] = 0
	state.housing_units = 0
	rec = _record(state, {})
	if not _ok(rec, "stalled"):
		return
	var p: Dictionary = rec["projects"][0]
	_check_eq([p["status"], p["work_done"], p["progress_after"]], ["stalled", 0, 0], "no wood: stalled, nothing paid")
	_check(_any_contains(RulesScript.describe_warnings(rec), "Farm #1: 4 workers wait; not enough wood for any work this month."), "stall explained")
	_check_eq([rec["workforce"]["project_workers_unused"], rec["workforce"]["housing_workers"], rec["workforce"]["idle"]], [4, 0, 0], "stalled workers stay reserved; housing gets none")
	_check((rec["housing"]["limited_by"] as Array).has("workers"), "housing limited by free workers, not given the stalled ones")
	var next := _resolve(state, {})
	if next != null:
		_check_eq([next.projects[0]["workers"], next.projects[0]["progress"]], [4, 0], "stalled workers persist; no auto-transfer")


func _test_completion_next_month() -> void:
	# Quarry at 8 of 10 with 5 workers: 2 units funded (food 2, wood 2), done.
	var state := _at(_bare_state({"food": 10, "wood": 10}, _people(40, 0, 0)), 10)
	state.assignments = {"food": 0, "stone": 30, "wood": 0}
	_add_project(state, "quarry", 8, 5, "normal")
	_check(state.validate().is_empty(), "completion state valid")
	var plan := _open(state)
	_expect_edit_rejected(plan, {"assign_stone": 31}, "capacity bonus is not available in the completing month", "only 30 places")
	var rec := _record(state, {})
	if not _ok(rec, "completion"):
		return
	var q: Dictionary = rec["projects"][0]
	_check_eq([q["work_wanted"], q["work_done"], q["progress_after"], q["status"]], [2, 2, 10, "completed"], "only the remaining 2 units are worked")
	_check_eq([rec["ledger"]["food"]["project_work_paid"], rec["ledger"]["wood"]["project_work_paid"]], [2, 2], "no payment beyond completion")
	_check_eq([rec["workforce"]["project_workers_working"], rec["workforce"]["project_workers_unused"]], [2, 3], "3 workers had nothing left to do")
	_check_eq([rec["workforce"]["output"]["stone"], rec["workforce"]["capacity"]["stone"]], [30, 30], "this month's production uses the opening capacity")
	_check_eq([_canon(rec["buildings_after"]), rec["capacity_next"]["stone"], rec["projects_after"]], [_canon({"farm": 0, "quarry": 1}), 35, []], "building counted; +5 stone places next month")
	_check_eq([rec["next_workforce"]["released"], rec["next_workforce"]["idle"], rec["next_workforce"]["assigned_after"]["stone"]], [5, 10, 30], "workers released; new places start unstaffed")
	_check(_any_contains(RulesScript.describe_events(rec, state.fixture_inputs), "Quarry #1 is finished: 5 more stone job places from next month."), "completion event")
	var next := _resolve(state, {})
	if next == null:
		_check(false, "completion resolves")
		return
	_check_eq([next.buildings["quarry"], next.projects.size(), next.assignments["stone"]], [1, 0, 30], "completed building persists")
	var next_plan := _open(next)
	_check_eq([next_plan.get_job_capacity()["stone"], next_plan.get_unassigned()], [35, 10], "next month: 35 stone places, released workers idle")
	_check(_edit(next_plan, {"assign_stone": 35}), "the new places can be staffed next month")
	_expect_edit_rejected(next_plan, {"assign_stone": 36}, "beyond the new capacity", "only 35 places")
	var record2 := _record(next, {"assign_stone": 35})
	if _ok(record2, "month after completion"):
		_check_eq(record2["workforce"]["output"]["stone"], 35, "bonus capacity produces from the next month")


func _test_pause_retains_progress() -> void:
	var state := _at(_bare_state({"wood": 10}, _people(4, 0, 0)), 10)
	var pid := _add_project(state, "farm", 5, 2, "normal")
	var rec := _record(state, {pid + "_workers": 0})
	if not _ok(rec, "paused"):
		return
	_check_eq([rec["projects"][0]["status"], rec["projects"][0]["progress_after"], rec["ledger"]["wood"]["closing"]], ["paused", 5, 10], "paused: progress kept, nothing paid")
	var current: StateScript = _resolve(state, {pid + "_workers": 0})
	for i in 3:
		if current == null:
			break
		current = _resolve(current, {})
	if current == null:
		_check(false, "paused months resolve")
		return
	_check_eq([current.projects[0]["progress"], current.projects[0]["workers"], current.month], [5, 0, 14], "progress retained over paused months")
	var done := _record(current, {pid + "_workers": 3})
	if _ok(done, "resumed"):
		_check_eq([done["projects"][0]["status"], done["projects"][0]["progress_after"]], ["completed", 8], "resumed project completes")


func _test_cancel_and_ids_unique() -> void:
	var state := _at(_bare_state({"coin": 20, "stone": 5, "wood": 10}, _people(6, 0, 0)), 10)
	var pid := _add_project(state, "farm", 5, 3, "normal")
	var plan := _open(state)
	_check(_edit(plan, {pid + "_cancel": true, pid + "_workers": 0}), "cancel frees the workers in the plan")
	_check_eq(plan.get_unassigned(), 6, "cancelled project's workers are free at once")
	_check(_edit(plan, {"assign_food": 3}), "freed workers reassigned in the same plan")
	_check(_edit(plan, {pid + "_cancel": false}) and plan.get_value(pid + "_workers") == 0, "cancellation is reversible (project stays paused)")
	_check(plan.undo() and plan.get_value(pid + "_cancel"), "undo restores the cancellation")
	var frozen := plan.freeze()
	var forecast := ForecastScript.project(state, frozen)
	if not forecast.is_ok():
		_check(false, "cancel forecast ok: %s" % [forecast.get_errors()])
		return
	var rec := forecast.get_record()
	_check_eq([rec["projects"][0]["status"], rec["projects"][0]["progress_before"], rec["projects"][0]["progress_after"]], ["cancelled", 5, 0], "progress discarded")
	_check_eq([rec["ledger"]["wood"]["closing"], rec["ledger"]["wood"]["project_work_paid"]], [10, 0], "cancelled project charges nothing more")
	_check(not (rec["allocation_order"] as Array).has(pid), "cancelled project takes no allocation step")
	_check_eq(rec["projects_after"], [], "cancelled project removed")
	var summary := forecast.get_summary()
	_check_eq(_canon(summary["projects"][0]["spent_to_date"]), _canon({"coin": 10, "food": 0, "stone": 2, "wood": 11}), "sunk cost: upfront + 5 units of wood")
	_check(_any_contains(forecast.get_events(), "Farm #1 is cancelled: 5 of 8 work units are discarded"), "cancellation event")
	var resolution := ResolverScript.resolve(state, frozen)
	if not resolution.is_ok():
		_check(false, "cancel resolves")
		return
	var next := resolution.get_state()
	_check_eq([next.projects.size(), next.buildings["farm"], next.next_project_seq, next.assignments["food"]], [0, 0, 2, 3], "removed; no building; number not reused")
	var reopened := _record(next, _commission("farm", 0))
	if _ok(reopened, "new project after cancel"):
		_check_eq(reopened["commission"]["id"], "project_000002", "a new project gets a new number after a cancellation")


func _test_action_point_refresh_no_carry() -> void:
	var state := StateScript.make_fixture()
	var month2 := _resolve(state, {})
	if month2 == null:
		_check(false, "quiet month resolves")
		return
	_check_eq(_canon(_open(month2).get_action_points()), _canon({"per_month": 1, "reserved": 0, "available": 1}), "unused action point does not carry over")
	var month3 := _resolve(month2, _commission("farm", 2))
	if month3 == null:
		_check(false, "commission month resolves")
		return
	_check_eq([month3.projects.size(), _open(month3).get_action_points()["available"]], [1, 1], "after spending, the next month has one action point again")
	_check(not month3.to_json_text().contains("action"), "action points are not saved")
	var record := _record(month3, _commission("quarry", 0))
	_check(not record.is_empty() and record["action_points"]["spent"] == 1, "free actions plus one commission in the same month")
	_check(not RulesScript.validate_choices(_merge(_choices(month3, {}), {"commission_kind_2": "farm"}), month3.project_ids()).is_empty(), "no second commission slot exists")
	var twice := month3.duplicate_state()
	twice.next_project_seq = 4
	_check(not twice.validate().is_empty(), "two projects from one month's action point is an invalid state")


func _priority_state(coin: int) -> StateScript:
	# 12 adults in 3 homes: housing wants 1 unit (4 wood, 2 stone, 3 workers);
	# farms #1 and #2 each want 2 units of 1 wood; 6 wood in store.
	var state := _bare_state({"coin": coin, "stone": 10, "wood": 6}, _people(12, 0, 0))
	state.housing_units = 3
	_at(state, 10)
	_add_project(state, "farm", 0, 2, "normal")
	_add_project(state, "farm", 0, 2, "normal")
	return state


func _test_priority_ties_and_housing() -> void:
	var state := _priority_state(0)
	_check(state.validate().is_empty(), "priority state valid")
	var rec := _record(state, {})
	if not _ok(rec, "both normal"):
		return
	_check_eq(rec["allocation_order"], ["need_food", "need_heating", "housing", "project_000001", "project_000002"], "housing before normal projects; oldest first")
	_check_eq([rec["housing"]["built"], rec["projects"][0]["work_done"], rec["projects"][1]["status"]], [1, 2, "stalled"], "housing 4, farm #1 2, farm #2 nothing")

	rec = _record(state, {"project_000001_priority": "low"})
	_check_eq([rec["allocation_order"].back(), rec["housing"]["built"], rec["projects"][1]["work_done"], rec["projects"][0]["status"]], ["project_000001", 1, 2, "stalled"], "low project follows housing and normal projects")
	rec = _record(state, {"project_000002_priority": "high"})
	_check_eq([rec["allocation_order"], rec["projects"][1]["work_done"], rec["housing"]["built"], rec["projects"][0]["status"]],
		[["need_food", "need_heating", "project_000002", "housing", "project_000001"], 2, 1, "stalled"], "high project precedes housing")
	rec = _record(state, {"project_000001_priority": "high", "project_000002_priority": "high"})
	_check_eq([rec["projects"][0]["work_done"], rec["projects"][1]["work_done"], rec["housing"]["built"], rec["housing"]["limited_by"], rec["ledger"]["wood"]["housing_paid"]],
		[2, 2, 0, ["wood"], 0], "two high projects starve housing, which charges nothing")
	rec = _record(state, {"project_000001_reserve": true, "project_000002_reserve": true, "project_000002_priority": "high"})
	_check_eq(rec["allocation_order"], ["project_000002", "project_000001", "need_food", "need_heating", "housing"], "overrides first, by priority then age")
	_check_eq(rec["override_projects"], ["project_000001", "project_000002"], "override list")

	var rich := _priority_state(10)
	rec = _record(rich, _commission("farm", 0))
	if _ok(rec, "existing vs new at the same priority"):
		_check_eq(rec["allocation_order"], ["need_food", "need_heating", "housing", "project_000001", "project_000002", "commission"], "the new commission is the newest in its rank")
		_check(_ledger_ok(rec), "ledger identity with priorities")


func _reduction_state(emigration: int) -> StateScript:
	# 12 adults, homes for 8, second hard month: jobs food 2, stone 2; farm #1
	# 4 workers.
	var state := _bare_state({"food": 1000, "stone": 1000, "wood": 1000}, _people(12, 0, 0))
	state.housing_units = 2
	state.fixture_inputs["need_per_100_people"] = {"food": 30, "heating": 10}
	state.fixture_inputs["housing_max_units_per_month"] = 0
	state.fixture_inputs["immigration_max_per_month"] = 3
	state.fixture_inputs["emigration_max_per_month"] = emigration
	_at(state, 4, 1)
	state.assignments = {"food": 2, "stone": 2, "wood": 0}
	_add_project(state, "farm", 0, 4, "normal")
	return state


func _test_proportional_reduction() -> void:
	var rec := _record(_reduction_state(4), {})
	if not _ok(rec, "idle absorbs"):
		return
	_check_eq([rec["migration"]["emigrants"], rec["next_workforce"]["reduced_total"], rec["next_workforce"]["project_reductions"][0]["reduced"]], [4, 0, 0], "4 leave: the 4 idle adults absorb it")

	rec = _record(_reduction_state(6), {})
	if not _ok(rec, "shared reduction"):
		return
	# 8 assigned, 6 adults remain: cut 2 over food 2, stone 2, wood 0,
	# farm 4: floors 0/0/0/1, remainders 4/4/0/0 -> food (tie by slot order).
	_check_eq([rec["migration"]["emigrants"], rec["next_workforce"]["available"], rec["next_workforce"]["reduced_total"], rec["next_workforce"]["idle"]], [6, 6, 2, 0], "6 leave: 2 assigned places removed")
	_check_eq(_canon(rec["next_workforce"]["reduced"]), _canon({"food": 1, "stone": 0, "wood": 0}), "job share of the reduction")
	_check_eq(_canon(rec["next_workforce"]["project_reductions"]), _canon([{"id": "project_000001", "reduced": 1, "workers_after": 3, "workers_before": 4}]), "project share of the reduction")
	_check_eq(rec["projects_after"][0]["workers"], 3, "project carried with reduced workers")
	_check_eq(rec["projects"][0]["work_done"], 4, "this month's work is not reduced retroactively")
	_check(_any_contains(RulesScript.describe_warnings(rec), "Workers: 2 fewer assigned workers next month (Food 1, Farm #1 1) because fewer adults remain."), "reduction explained")
	_check_eq(_canon(P3RulesScript.apportion({"food": 2, "stone": 2, "wood": 0, "project_000001": 4}, ["food", "stone", "wood", "project_000001"], 2)),
		_canon({"food": 1, "stone": 0, "wood": 0, "project_000001": 1}), "the unchanged P3 largest-remainder rule gives the same split")
	var next := _resolve(_reduction_state(6), {})
	if next != null:
		_check(next.validate().is_empty(), "reduced baseline valid")
		_check_eq([next.population["adults"], next.assignments["food"], next.projects[0]["workers"]], [6, 1, 3], "reduced workforce committed")
		_check_eq(_open(next).get_unassigned(), 0, "next plan opens fully assigned")


# --- Forecast / resolve -------------------------------------------------------

func _test_forecast_matches_seal() -> void:
	var baseline := _project_state()
	var before := baseline.to_json_text()
	var plan := _open(baseline)
	_edit(plan, _merge(_commission("quarry", 3, "low"), {"project_000001_priority": "high", "project_000003_reserve": true, "assign_food": 6}))
	var frozen := plan.freeze()
	var first := ForecastScript.project(baseline, frozen)
	var second := ForecastScript.project(baseline, frozen)
	_check(first.is_ok() and first.equals(second), "repeated forecasts identical: %s" % [first.get_errors()])
	_check(first.get_uncertain_ids().is_empty(), "P4 forecast has no uncertain values")
	_check_eq(baseline.to_json_text(), before, "forecast does not mutate baseline")
	_check_eq(baseline.rng.get_draw_count(), 0, "forecast consumes no RNG")
	var resolution := ResolverScript.resolve(baseline, frozen)
	_check(resolution.is_ok(), "resolve ok")
	if not resolution.is_ok():
		return
	var outcome := resolution.get_outcome()
	_check_eq(RulesScript.record_text(outcome["record"]), RulesScript.record_text(first.get_record()), "forecast record equals sealed record")
	_check(not RulesScript.record_text(outcome["record"]).is_empty(), "record matches its schema")
	var next := resolution.get_state()
	_check_eq(_canon(first.get_closing_stocks()), _canon(next.stocks), "forecast closing equals sealed stocks")
	_check_eq(_canon(first.get_next_projects()), _canon(next.projects), "forecast projects equal sealed projects")
	_check_eq(_canon(first.get_next_buildings()), _canon(next.buildings), "forecast buildings equal sealed buildings")
	_check_eq(_canon(first.get_next_assignments()), _canon(next.assignments), "forecast assignments equal sealed assignments")
	_check_eq(_canon(first.get_next_population()), _canon(next.population), "forecast population equals sealed population")
	_check_eq(first.get_action_points()["spent"], next.next_project_seq - baseline.next_project_seq, "forecast AP spent equals the projects created")
	_check(next.rng.equals(baseline.rng) and outcome["draws_used"] == 0, "seal preserves the RNG")
	_check_eq([next.month, next.generation], [11, 10], "month and generation advance once")
	_check_eq(baseline.to_json_text(), before, "resolve does not mutate baseline")
	var again := ResolverScript.resolve(baseline, frozen)
	_check(again.get_state().equals(next) and _canon(again.get_outcome()) == _canon(outcome), "same input -> same resolution")
	_check(RulesScript.check_outcome(outcome, next).is_empty(), "outcome verifies against its state")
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
	var baseline := _project_state()
	var good := _choices(baseline, {})
	_expect_resolve_rejected(null, _frozen(baseline, {}), "null baseline")
	_expect_resolve_rejected(baseline, null, "null plan")
	var missing := good.duplicate()
	missing.erase("project_000001_workers")
	_expect_resolve_rejected(baseline, FrozenPlanScript.create(baseline.run_id, 10, 9, missing), "missing choice")
	var extra := good.duplicate()
	extra["project_000002_workers"] = 1
	_expect_resolve_rejected(baseline, FrozenPlanScript.create(baseline.run_id, 10, 9, extra), "choice for a completed project")
	extra = good.duplicate()
	extra["buildings"] = 3
	_expect_resolve_rejected(baseline, FrozenPlanScript.create(baseline.run_id, 10, 9, extra), "buildings smuggled into choices")
	_expect_resolve_rejected(baseline, _frozen(baseline, {"project_000001_workers": 2.0}), "float workers")
	_expect_resolve_rejected(baseline, _frozen(baseline, {"project_000001_workers": 5}), "farm above max workers")
	_expect_resolve_rejected(baseline, _frozen(baseline, {"project_000001_cancel": true}), "cancel with workers")
	_expect_resolve_rejected(baseline, _frozen(baseline, {"assign_food": 20}), "jobs + projects above adults")
	_expect_resolve_rejected(baseline, _frozen(baseline, _commission("none", 1)), "workers without a commission")
	var poor := _project_state()
	poor.stocks["coin"] = 9
	_expect_resolve_rejected(poor, _frozen(poor, _commission("farm", 0)), "ineligible commission smuggled into a frozen plan")
	_expect_resolve_rejected(baseline, FrozenPlanScript.create("other-run", 10, 9, good), "other run")
	_expect_resolve_rejected(baseline, FrozenPlanScript.create(baseline.run_id, 11, 9, good), "other month")
	_expect_resolve_rejected(baseline, FrozenPlanScript.create(baseline.run_id, 10, 8, good), "other generation")
	var invalid := _project_state()
	invalid.projects[0]["progress"] = 8
	_expect_resolve_rejected(invalid, _frozen(invalid, {}), "baseline with a complete open project")
	invalid = _project_state()
	invalid.rng = null
	_expect_resolve_rejected(invalid, FrozenPlanScript.create(invalid.run_id, 10, 9, good), "baseline without rng")
	var exhausted := StateScript.make_fixture()
	exhausted.month = INT64_MAX
	_expect_resolve_rejected(exhausted, _frozen(exhausted, {}), "exhausted month counter", false)


func _test_integer_bounds() -> void:
	var edge := _bare_state({"food": RulesScript.STOCK_MAX - 2}, _people(10, 0, 0))
	var at_max := ResolverScript.resolve(edge, _frozen(edge, {"assign_food": 1}))
	_check(at_max.is_ok() and at_max.get_state().stocks["food"] == RulesScript.STOCK_MAX, "production may reach the stock limit exactly")
	var over := ForecastScript.project(edge, _frozen(edge, {"assign_food": 2}))
	_check(not over.is_ok() and _any_contains(over.get_errors(), "stock limit"), "production above the stock limit is refused, not clamped")
	var wide := _project_state()
	wide.stocks["coin"] = RulesScript.STOCK_MAX
	var errors: Array[String] = []
	var reloaded := StateScript.from_json_text(wide.to_json_text(), errors)
	_check(reloaded != null and reloaded.stocks["coin"] == RulesScript.STOCK_MAX, "largest stock survives serialization exactly")
	var big := _bare_state({"coin": 100, "stone": 100, "wood": RulesScript.STOCK_MAX}, _people(10, 0, 0))
	big.fixture_inputs["project_kinds"]["farm"]["unit_cost"]["wood"] = RulesScript.UNIT_COST_MAX
	big.fixture_inputs["project_kinds"]["farm"]["work_units"] = RulesScript.WORK_UNITS_MAX
	var rec := _record(big, _commission("farm", 4))
	if _ok(rec, "largest unit costs"):
		_check_eq(rec["commission"]["materials"]["wood"]["paid"], 4 * RulesScript.UNIT_COST_MAX, "large work costs exact")
	var heavy_inputs := StateScript.make_fixture()
	heavy_inputs.fixture_inputs["project_kinds"]["farm"]["unit_cost"]["wood"] = RulesScript.UNIT_COST_MAX + 1
	_check(not heavy_inputs.validate().is_empty(), "unit cost above the bound rejected")
	heavy_inputs = StateScript.make_fixture()
	heavy_inputs.fixture_inputs["project_kinds"]["quarry"]["max_workers"] = 0
	_check(not heavy_inputs.validate().is_empty(), "zero max workers rejected")


# --- Month 1 / views ----------------------------------------------------------

func _test_month1_values() -> void:
	var baseline := StateScript.make_fixture()
	var choices := ReplayScript.choices_for_month(1, baseline)
	_check_eq(_canon(choices), _canon({"assign_food": 7, "assign_stone": 2, "assign_wood": 4, "commission_kind": "farm",
		"commission_priority": "high", "commission_reserve": false, "commission_workers": 3}), "month 1 replay choices")
	var resolution := ResolverScript.resolve(baseline, FrozenPlanScript.create(baseline.run_id, 1, 0, choices))
	_check(resolution.is_ok(), "month 1 resolves")
	if not resolution.is_ok():
		return
	var next := resolution.get_state()
	# Production food 14, stone 2, wood 8; coin +3. Needs food 12, heating 4
	# wood. High farm: upfront coin 10, stone 2, wood 6, then 3 units (3 wood).
	# Housing 1 unit: wood 4, stone 2, 3 of the 8 free workers.
	_check_eq(_canon(next.stocks), _canon({"coin": 33, "food": 62, "stone": 22, "wood": 21}), "month 1 closing stocks")
	_check_eq([next.housing_units, next.hardship_streak, next.next_project_seq], [11, 0, 2], "month 1 housing, streak, project number")
	_check_eq(_canon(next.population), _canon(_people(27, 10, 6)), "month 1: 3 adults arrive for 4 spare places")
	_check_eq(_canon(next.projects), _canon([{"commissioned_month": 1, "id": "project_000001", "kind": "farm", "priority": "high", "progress": 3, "workers": 3}]), "month 1 project")
	var record: Dictionary = resolution.get_outcome()["record"]
	_check_eq(record["allocation_order"], ["need_food", "need_heating", "commission", "housing"], "month 1 order: needs, high commission, housing")
	_check_eq([record["workforce"]["assigned_total"], record["workforce"]["project_workers"], record["workforce"]["housing_workers"], record["workforce"]["idle"]], [13, 3, 3, 5], "month 1 workforce")


func _test_summary_and_views() -> void:
	var baseline := StateScript.make_fixture()
	var forecast := ForecastScript.project(baseline, _frozen(baseline, _commission("farm", 2)))
	var s := forecast.get_summary()
	if s.is_empty():
		_check(false, "fixture summary available")
		return
	_check_eq(P2WireScript.sorted_keys(s), ["action_points", "buildings", "capacity", "commission", "events", "housing", "migration", "month", "needs",
		"next_month", "overrides", "population", "projects", "stocks", "warnings", "workforce"], "summary sections")
	# Needs 12 food, 4 wood; housing (normal) first: wood 4, stone 2; then the
	# farm: upfront coin 10, stone 2, wood 6 and 2 units of wood.
	_check_eq([s["stocks"]["wood"]["opening"], s["stocks"]["wood"]["production"], s["stocks"]["wood"]["household_topup"], s["stocks"]["wood"]["housing"],
		s["stocks"]["wood"]["project_upfront"], s["stocks"]["wood"]["project_work"], s["stocks"]["wood"]["projects"], s["stocks"]["wood"]["closing"]],
		[30, 8, 4, 4, 6, 2, 8, 22], "summary wood flows")
	var c: Dictionary = s["commission"]
	_check_eq([c["label"], c["status"], c["new"], c["work_done"], c["remaining_units"]], ["Farm #1", "progressed", true, 2, 6], "commission view")
	_check_eq(_canon(c["paid_this_month"]), _canon({"coin": 10, "food": 0, "stone": 2, "wood": 8}), "paid this month: upfront + work")
	_check_eq(_canon(c["spent_to_date"]), _canon({"coin": 10, "food": 0, "stone": 2, "wood": 8}), "spent to date")
	_check_eq(_canon(c["remaining_materials"]), _canon({"coin": 0, "food": 0, "stone": 0, "wood": 6}), "still needed to finish")
	_check_eq(_canon(c["capacity_bonus"]), _canon({"job": "food", "places": 6}), "completion bonus shown")
	_check_eq(_canon(s["action_points"]), _canon({"per_month": 1, "reserved": 1, "spent": 1, "unspent": 0}), "summary action points")
	_check(s["warnings"].is_empty(), "quiet commission month has no warnings: %s" % [s["warnings"]])
	_check_eq(s["events"], ["Farm #1 starts this month; 10 coin, 2 stone, 6 wood paid up front (one action point)."] as Array[String], "commission event")
	_check_eq(s["projects"], [], "no committed projects yet")
	var none := ForecastScript.project(baseline, _frozen(baseline, {})).get_summary()
	_check(none["commission"].is_empty() and none["events"].is_empty(), "no commission: empty view")

	var blocked_state := _bare_state({"coin": 10, "stone": 2, "wood": 6}, _people(20, 20, 20))
	blocked_state.fixture_inputs["need_per_100_people"]["heating"] = 10
	var blocked := ForecastScript.project(blocked_state, _frozen(blocked_state, _commission("farm", 0))).get_summary()
	_check_eq([blocked["commission"]["label"], blocked["commission"]["status"], blocked["commission"]["blocked_by"]], ["New Farm", "blocked", ["wood"]], "blocked commission view")
	_check_eq(_canon(blocked["commission"]["spent_to_date"]), _canon({"coin": 0, "food": 0, "stone": 0, "wood": 0}), "blocked: nothing spent")
	_check_eq(_canon(blocked["commission"]["remaining_materials"]), _canon({"coin": 10, "food": 0, "stone": 2, "wood": 14}), "blocked: the whole cost remains")


# --- Replay -------------------------------------------------------------------

func _run_months(start: StateScript, first_month: int, count: int) -> Dictionary:
	var state := start.duplicate_state()
	var outcome_log: Array[String] = []
	var records := []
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
		outcome_log.append(WireScript.canonical_text(outcome, RulesScript.outcome_schema()))
		records.append(outcome["record"])
		state = resolution.get_state()
	_check_eq(state.month, first_month + count, "replay advanced %d months" % count)
	return {"state": state, "log": outcome_log, "records": records}


func _test_replay_100_months() -> void:
	var fixture := StateScript.make_fixture()
	var first := _run_months(fixture, 1, 100)
	var second := _run_months(fixture, 1, 100)
	_check(not first.is_empty() and not second.is_empty(), "100-month P4 replays complete")
	if first.is_empty() or second.is_empty():
		return
	var final_state: StateScript = first["state"]
	_check_eq(final_state.to_json_text(), (second["state"] as StateScript).to_json_text(), "replay final state identical")
	_check_eq(first["log"], second["log"], "replay outcome log identical")
	_check(final_state.rng.equals(fixture.rng), "RNG unchanged after 100 months")
	_check_eq(fixture.to_json_text(), StateScript.make_fixture().to_json_text(), "replay did not mutate start state")

	var invariants_ok := true
	var plain_ok := true
	var ap_ok := true
	for record in first["records"]:
		var r: Dictionary = record
		if not _ledger_ok(r):
			invariants_ok = false
		var w: Dictionary = r["workforce"]
		if w["assigned_total"] + w["project_workers"] + w["housing_workers"] + w["idle"] != w["available"] or w["idle"] < 0 or w["project_workers_working"] > w["project_workers"]:
			invariants_ok = false
		for job in RulesScript.JOB_IDS:
			if w["assigned"][job] > w["capacity"][job]:
				invariants_ok = false
		var nw: Dictionary = r["next_workforce"]
		if nw["idle"] < 0 or nw["available"] != r["migration"]["population_after"]["adults"]:
			invariants_ok = false
		var ap: Dictionary = r["action_points"]
		if ap["spent"] > ap["reserved"] or ap["reserved"] > 1 or ap["spent"] != r["next_project_seq_after"] - r["opening"]["next_project_seq"]:
			ap_ok = false
		for line in RulesScript.describe_warnings(r) + RulesScript.describe_events(r, fixture.fixture_inputs):
			if line.contains("_") or line.contains("ledger") or line.contains("allocation") or line.contains("simulation"):
				plain_ok = false
	_check(invariants_ok, "ledger identity, labor conservation, capacity and non-negative values in every month")
	_check(ap_ok, "at most one action point a month, spent only by a created project")
	_check(plain_ok, "warnings and events are plain language (no ids or internal terms)")
	var counts := ReplayScript.coverage(first["records"])
	print("P4 replay coverage: %s" % [counts])
	for key in ["commissioned", "completed", "cancelled", "paused", "unmet_needs", "emigration", "overrides", "high_projects", "low_projects"]:
		_check(counts[key] > 0, "replay exercises %s (%d)" % [key, counts[key]])
	_check(counts["project_reductions"] + counts["job_reductions"] > 0, "replay exercises workforce shrink (%d job, %d project)" % [counts["job_reductions"], counts["project_reductions"]])
	_check(counts["stalled"] + counts["partly_funded"] + counts["blocked"] > 0, "replay exercises material shortage (%d stalled, %d partial, %d blocked)" % [counts["stalled"], counts["partly_funded"], counts["blocked"]])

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
	_check(diagnostic["complete"], "diagnostic replays 100 months: %s" % [diagnostic["errors"]])
	_check_eq(diagnostic["sha256"], final_state.to_json_text().sha256_text(), "diagnostic digest equals test replay")
	_check_eq(_canon(diagnostic["coverage"]), _canon(counts), "diagnostic coverage equals test replay")
	print("P4 100-month final state: " + final_state.to_json_text())
	print("P4 100-month digest: " + final_state.to_json_text().sha256_text())
	if ReplayScript.PINNED_SHA256.is_empty():
		print("P4 golden digest NOT PINNED: compare with python -I tests/reference/p4_replay_reference.py before pinning")
	else:
		_check(diagnostic["ok"], "P4 golden replay matches the pinned digest")
