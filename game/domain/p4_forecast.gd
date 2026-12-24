class_name P4Forecast
extends RefCounted
## Pure projection of a frozen P4 plan against its baseline.
##
## P4 has no hidden randomness, so the forecast is exact: simulate_month() is
## the one simulation used by both this forecast and P4Resolver (Seal). It
## never reads, copies or advances the RNG; inputs are not mutated and
## repeated calls with equal inputs return equal forecasts. Nothing is debited,
## no project is created, no action point is spent and nobody moves until the
## month is sealed. A commission that would be blocked at its allocation step
## is reported (record "commission", status "blocked", with blocked_by and the
## quantities), and the other choices are forecast as they would be sealed.

const StateScript := preload("res://domain/p4_month_state.gd")
const RulesScript := preload("res://domain/p4_rules.gd")
const FrozenPlanScript := preload("res://domain/frozen_plan.gd")

var _ok: bool = false
var _errors: Array[String] = []
var _month: int = 0
var _record: Dictionary = {}
var _inputs: Dictionary = {}
var _text: String = ""


## modifiers: optional climate modifiers (P4Rules.validate_modifiers); empty = P4.
static func project(baseline: StateScript, plan: FrozenPlanScript, modifiers: Dictionary = {}) -> P4Forecast:
	var forecast := P4Forecast.new()
	var errors: Array[String] = []
	var record := simulate_month(baseline, plan, errors, modifiers)
	if record.is_empty():
		forecast._errors = errors
		return forecast
	forecast._ok = true
	forecast._month = baseline.month
	forecast._record = record
	forecast._inputs = baseline.fixture_inputs.duplicate(true)
	forecast._text = RulesScript.record_text(record)
	return forecast


## Validates baseline and plan binding/choices and returns the month record
## (P4Rules.simulate), or {} after appending to errors.
static func simulate_month(baseline: StateScript, plan: FrozenPlanScript, errors: Array[String], modifiers: Dictionary = {}) -> Dictionary:
	if baseline == null or plan == null:
		errors.append("p4: baseline and plan are required")
		return {}
	var problems := baseline.validate()
	if not problems.is_empty():
		errors.append_array(problems)
		return {}
	if plan.get_run_id() != baseline.run_id or plan.get_month() != baseline.month or plan.get_generation() != baseline.generation:
		errors.append("p4: plan was not made from this baseline")
		return {}
	var choices := plan.get_choices()
	var project_ids := baseline.project_ids()
	problems = RulesScript.validate_choices(choices, project_ids)
	if not problems.is_empty():
		errors.append_array(problems)
		return {}
	return RulesScript.simulate(baseline.to_opening(), baseline.fixture_inputs, RulesScript.plan_from_choices(choices, project_ids), errors, modifiers)


func is_ok() -> bool:
	return _ok


func get_errors() -> Array[String]:
	return _errors.duplicate()


## Month being forecast; 0 when not ok.
func get_month() -> int:
	return _month


## Full month record (debug trace); copy; empty when not ok.
func get_record() -> Dictionary:
	return _record.duplicate(true)


## Compact view model (P4Rules.summarize) plus "month"; empty when not ok.
func get_summary() -> Dictionary:
	if not _ok:
		return {}
	var summary := RulesScript.summarize(_record, _inputs)
	summary["month"] = _month
	return summary


func get_closing_stocks() -> Dictionary:
	var closing := {}
	if _ok:
		for r in RulesScript.RESOURCE_IDS:
			closing[r] = _record["ledger"][r]["closing"]
	return closing


## Housing capacity after this month; -1 when not ok.
func get_housing_units() -> int:
	return _record["housing"]["units_after"] if _ok else -1


## Population of the next month (after migration); empty when not ok.
func get_next_population() -> Dictionary:
	return _record["migration"]["population_after"].duplicate() if _ok else {}


## Job assignments carried into the next month; empty when not ok.
func get_next_assignments() -> Dictionary:
	return _record["next_workforce"]["assigned_after"].duplicate() if _ok else {}


## Open projects carried into the next month; empty when not ok.
func get_next_projects() -> Array:
	return (_record["projects_after"] as Array).duplicate(true) if _ok else []


## Building counts after this month; empty when not ok.
func get_next_buildings() -> Dictionary:
	return (_record["buildings_after"] as Dictionary).duplicate() if _ok else {}


## Month results of the committed projects (P4Rules.project_result_schema())
## in id order; empty when not ok.
func get_project_results() -> Array:
	return (_record["projects"] as Array).duplicate(true) if _ok else []


## Month result of the planned commission (status "none" when there is none,
## "blocked" when it cannot be funded at its turn); empty when not ok.
func get_commission_result() -> Dictionary:
	return (_record["commission"] as Dictionary).duplicate(true) if _ok else {}


## {per_month, reserved, spent, unspent}; empty when not ok.
func get_action_points() -> Dictionary:
	return (_record["action_points"] as Dictionary).duplicate() if _ok else {}


func get_warnings() -> Array[String]:
	var none: Array[String] = []
	return RulesScript.describe_warnings(_record) if _ok else none


func get_events() -> Array[String]:
	var none: Array[String] = []
	return RulesScript.describe_events(_record, _inputs) if _ok else none


## Always empty: no P4 value depends on hidden randomness.
func get_uncertain_ids() -> Array[String]:
	var none: Array[String] = []
	return none


func equals(other: P4Forecast) -> bool:
	return other != null and _ok == other._ok and _errors == other._errors and _month == other._month and _text == other._text
