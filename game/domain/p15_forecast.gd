class_name P15Forecast
extends "res://domain/p14_forecast.gd"
## Exact forecast of a P15 plan: the P15 month record of P15Month.simulate,
## the same simulation as the Seal, with nothing debited, claimed, drawn or
## saved. The P4-P14 getters read the record keys the P15 record keeps; the
## summary, warnings, events, the research and the treasury are P15Rules'.
const P15R := preload("res://domain/p15_rules.gd")


static func from_p15_record(month: int, record: Dictionary, inputs: Dictionary) -> P15Forecast:
	var forecast := P15Forecast.new()
	forecast._ok = true
	forecast._month = month
	forecast._record = record.duplicate(true)
	forecast._inputs = inputs.duplicate(true)
	forecast._text = P15R.record_text(record)
	return forecast


static func p15_failure(errors: Array[String]) -> P15Forecast:
	var forecast := P15Forecast.new()
	forecast._errors = errors.duplicate()
	if forecast._errors.is_empty():
		forecast._errors.append("forecast: failed")
	return forecast


func get_summary() -> Dictionary:
	if not _ok:
		return {}
	var summary := P15R.summarize(_record, _inputs)
	summary["month"] = _month
	return summary


func get_warnings() -> Array[String]:
	var none: Array[String] = []
	return P15R.describe_warnings(_record) if _ok else none


func get_events() -> Array[String]:
	var none: Array[String] = []
	return P15R.describe_events(_record, _inputs) if _ok else none


## The month's research block (plan, work, commission, institutions, scholars
## next month); {} when not ok.
func get_research() -> Dictionary:
	return (_record["research"] as Dictionary).duplicate(true) if _ok else {}


## The month's treasury block (signed opening and closing, research charges,
## debt depth, duration and pressure); {} when not ok.
func get_treasury() -> Dictionary:
	return (_record["treasury"] as Dictionary).duplicate(true) if _ok else {}
