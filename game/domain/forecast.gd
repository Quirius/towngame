class_name Forecast
extends RefCounted
## Pure projection of a frozen plan against a baseline (P1 contract).
##
## Uses only known deterministic effects from FixtureRules. It never reads,
## copies, advances or reports the RNG, and omits every id whose next value
## depends on hidden randomness (listed in uncertain ids instead). Inputs are
## not mutated; repeated calls with equal inputs return equal forecasts.

const MonthStateScript := preload("res://domain/month_state.gd")
const RulesScript := preload("res://domain/fixture_rules.gd")
const FrozenPlanScript := preload("res://domain/frozen_plan.gd")

var _ok: bool = false
var _errors: Array[String] = []
var _known: Dictionary[String, int] = {}
var _uncertain: Array[String] = []


static func project(baseline: MonthStateScript, plan: FrozenPlanScript) -> Forecast:
	var forecast := Forecast.new()
	if baseline == null or plan == null:
		forecast._errors.append("forecast: baseline and plan are required")
		return forecast
	var errors := RulesScript.validate_state(baseline)
	if errors.is_empty() and (plan.get_run_id() != baseline.run_id or plan.get_month() != baseline.month or plan.get_generation() != baseline.generation):
		errors.append("forecast: plan was not made from this baseline")
	var raw_choices := plan.get_choices()
	if errors.is_empty():
		errors = RulesScript.validate_choices(raw_choices)
	if errors.is_empty():
		var choices := RulesScript.to_typed_choices(raw_choices)
		forecast._known = RulesScript.project_known(baseline.fixture_values, choices, errors)
	if not errors.is_empty():
		forecast._errors = errors
		forecast._known.clear()
		return forecast
	forecast._ok = true
	forecast._uncertain = RulesScript.uncertain_ids()
	return forecast


func is_ok() -> bool:
	return _ok


func get_errors() -> Array[String]:
	return _errors.duplicate()


## Projected next values of known ids (copy).
func get_known_values() -> Dictionary[String, int]:
	var copy: Dictionary[String, int] = {}
	for id in _known:
		copy[id] = _known[id]
	return copy


## Ids deliberately not projected because they depend on hidden randomness.
func get_uncertain_ids() -> Array[String]:
	return _uncertain.duplicate()


func equals(other: Forecast) -> bool:
	return other != null and _ok == other._ok and _errors == other._errors \
		and _known == other._known and _uncertain == other._uncertain
