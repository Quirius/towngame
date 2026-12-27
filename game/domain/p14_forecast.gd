class_name P14Forecast
extends "res://domain/p13_forecast.gd"
## Exact forecast of a P14 plan: the P14 month record of P14Month.simulate,
## the same simulation as the Seal, with nothing debited, claimed, drawn or
## saved. The P4/P12/P13 getters read the record keys the P14 record keeps;
## the summary, warnings, events and the works are P14Rules'.
const P14R := preload("res://domain/p14_rules.gd")


static func from_p14_record(month: int, record: Dictionary, inputs: Dictionary) -> P14Forecast:
	var forecast := P14Forecast.new()
	forecast._ok = true
	forecast._month = month
	forecast._record = record.duplicate(true)
	forecast._inputs = inputs.duplicate(true)
	forecast._text = P14R.record_text(record)
	return forecast


static func p14_failure(errors: Array[String]) -> P14Forecast:
	var forecast := P14Forecast.new()
	forecast._errors = errors.duplicate()
	if forecast._errors.is_empty():
		forecast._errors.append("forecast: failed")
	return forecast


func get_summary() -> Dictionary:
	if not _ok:
		return {}
	var summary := P14R.summarize(_record, _inputs)
	summary["month"] = _month
	return summary


func get_warnings() -> Array[String]:
	var none: Array[String] = []
	return P14R.describe_warnings(_record) if _ok else none


func get_events() -> Array[String]:
	var none: Array[String] = []
	return P14R.describe_events(_record, _inputs) if _ok else none


## The month's works block (mill, Planks ledger, Plank entry and quote, Plank
## storage, upgrades); {} when not ok.
func get_works() -> Dictionary:
	return (_record["works"] as Dictionary).duplicate(true) if _ok else {}
