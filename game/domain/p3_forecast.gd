class_name P3Forecast
extends RefCounted
## Pure projection of a frozen P3 plan against its baseline.
##
## P3 has no hidden randomness, so the forecast is exact: simulate_month() is
## the one simulation used by both this forecast and P3Resolver (Seal). It
## never reads, copies or advances the RNG; inputs are not mutated and
## repeated calls with equal inputs return equal forecasts. Nothing is debited
## and nobody moves until the month is sealed.

const StateScript := preload("res://domain/p3_month_state.gd")
const RulesScript := preload("res://domain/p3_rules.gd")
const FrozenPlanScript := preload("res://domain/frozen_plan.gd")

var _ok: bool = false
var _errors: Array[String] = []
var _month: int = 0
var _record: Dictionary = {}
var _text: String = ""


static func project(baseline: StateScript, plan: FrozenPlanScript) -> P3Forecast:
	var forecast := P3Forecast.new()
	var errors: Array[String] = []
	var record := simulate_month(baseline, plan, errors)
	if record.is_empty():
		forecast._errors = errors
		return forecast
	forecast._ok = true
	forecast._month = baseline.month
	forecast._record = record
	forecast._text = RulesScript.record_text(record)
	return forecast


## Validates baseline and plan binding/choices and returns the month record
## (P3Rules.simulate), or {} after appending to errors.
static func simulate_month(baseline: StateScript, plan: FrozenPlanScript, errors: Array[String]) -> Dictionary:
	if baseline == null or plan == null:
		errors.append("p3: baseline and plan are required")
		return {}
	var problems := baseline.validate()
	if not problems.is_empty():
		errors.append_array(problems)
		return {}
	if plan.get_run_id() != baseline.run_id or plan.get_month() != baseline.month or plan.get_generation() != baseline.generation:
		errors.append("p3: plan was not made from this baseline")
		return {}
	var choices := plan.get_choices()
	problems = RulesScript.validate_choices(choices)
	if not problems.is_empty():
		errors.append_array(problems)
		return {}
	return RulesScript.simulate(baseline.stocks, baseline.housing_units, baseline.population, baseline.hardship_streak,
		baseline.fixture_inputs, RulesScript.assignments_from_choices(choices), RulesScript.claims_from_choices(choices),
		RulesScript.reserves_from_choices(choices), errors)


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


## Compact view model (P3Rules.summarize) plus "month"; empty when not ok.
func get_summary() -> Dictionary:
	if not _ok:
		return {}
	var summary := RulesScript.summarize(_record)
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


## Assignments carried into the next month; empty when not ok.
func get_next_assignments() -> Dictionary:
	return _record["next_workforce"]["assigned_after"].duplicate() if _ok else {}


func get_warnings() -> Array[String]:
	var none: Array[String] = []
	return RulesScript.describe_warnings(_record) if _ok else none


## Always empty: no P3 value depends on hidden randomness.
func get_uncertain_ids() -> Array[String]:
	var none: Array[String] = []
	return none


func equals(other: P3Forecast) -> bool:
	return other != null and _ok == other._ok and _errors == other._errors and _month == other._month and _text == other._text
