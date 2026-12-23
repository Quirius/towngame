class_name P2Forecast
extends RefCounted
## Pure projection of a frozen P2 plan against its baseline.
##
## P2 has no hidden randomness, so the forecast is exact: allocate_month() is
## the one allocation used by both this forecast and P2Resolver (Seal). It
## never reads, copies or advances the RNG; inputs are not mutated and repeated
## calls with equal inputs return equal forecasts. Nothing is debited until the
## month is sealed.

const StateScript := preload("res://domain/p2_month_state.gd")
const RulesScript := preload("res://domain/p2_rules.gd")
const FrozenPlanScript := preload("res://domain/frozen_plan.gd")

var _ok: bool = false
var _errors: Array[String] = []
var _allocation: Dictionary = {}
var _text: String = ""


static func project(baseline: StateScript, plan: FrozenPlanScript) -> P2Forecast:
	var forecast := P2Forecast.new()
	var errors: Array[String] = []
	var allocation := allocate_month(baseline, plan, errors)
	if allocation.is_empty():
		forecast._errors = errors
		return forecast
	forecast._ok = true
	forecast._allocation = allocation
	forecast._text = RulesScript.allocation_text(allocation)
	return forecast


## Validates baseline and plan binding/choices and returns the month's
## allocation record (P2Rules.allocate), or {} after appending to errors.
static func allocate_month(baseline: StateScript, plan: FrozenPlanScript, errors: Array[String]) -> Dictionary:
	if baseline == null or plan == null:
		errors.append("p2: baseline and plan are required")
		return {}
	var problems := baseline.validate()
	if not problems.is_empty():
		errors.append_array(problems)
		return {}
	if plan.get_run_id() != baseline.run_id or plan.get_month() != baseline.month or plan.get_generation() != baseline.generation:
		errors.append("p2: plan was not made from this baseline")
		return {}
	var choices := plan.get_choices()
	problems = RulesScript.validate_choices(choices)
	if not problems.is_empty():
		errors.append_array(problems)
		return {}
	return RulesScript.allocate(baseline.stocks, baseline.housing_units, baseline.households, baseline.fixture_inputs,
		RulesScript.claims_from_choices(choices), RulesScript.reserves_from_choices(choices), errors)


func is_ok() -> bool:
	return _ok


func get_errors() -> Array[String]:
	return _errors.duplicate()


## Full allocation record (ledger, needs, claims, housing, order); copy.
func get_allocation() -> Dictionary:
	return _allocation.duplicate(true)


## Projected closing stock per resource; empty when not ok.
func get_closing_stocks() -> Dictionary[String, int]:
	var closing: Dictionary[String, int] = {}
	if _ok:
		for r in RulesScript.RESOURCE_IDS:
			closing[r] = _allocation["ledger"][r]["closing"]
	return closing


## Projected housing capacity after this month; -1 when not ok.
func get_housing_units() -> int:
	return _allocation["housing"]["units_after"] if _ok else -1


## Quantified shortages (P2Rules.describe_shortages); empty when not ok.
func get_shortages() -> Array[String]:
	var none: Array[String] = []
	return RulesScript.describe_shortages(_allocation) if _ok else none


## Always empty: no P2 value depends on hidden randomness.
func get_uncertain_ids() -> Array[String]:
	var none: Array[String] = []
	return none


func equals(other: P2Forecast) -> bool:
	return other != null and _ok == other._ok and _errors == other._errors and _text == other._text
