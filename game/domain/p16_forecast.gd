class_name P16Forecast
extends "res://domain/p15_forecast.gd"
## Exact forecast of a P16 plan: the P16 month record of P16Month.simulate,
## the same simulation as the Seal, with nothing debited, claimed, drawn or
## saved. The P4-P15 getters read the record keys the P16 record keeps; the
## summary, warnings and events add the month's geography block.
const P16R := preload("res://domain/p16_rules.gd")


static func from_p16_record(month: int, record: Dictionary, inputs: Dictionary) -> P16Forecast:
	var forecast := P16Forecast.new()
	forecast._ok = true
	forecast._month = month
	forecast._record = record.duplicate(true)
	forecast._inputs = inputs.duplicate(true)
	forecast._text = P16R.record_text(record)
	return forecast


static func p16_failure(errors: Array[String]) -> P16Forecast:
	var forecast := P16Forecast.new()
	forecast._errors = errors.duplicate()
	if forecast._errors.is_empty():
		forecast._errors.append("forecast: failed")
	return forecast


func get_summary() -> Dictionary:
	if not _ok:
		return {}
	var summary := P16R.summarize(_record, _inputs)
	summary["month"] = _month
	return summary


func get_warnings() -> Array[String]:
	var none: Array[String] = []
	return P16R.describe_warnings(_record) if _ok else none


func get_events() -> Array[String]:
	var none: Array[String] = []
	return P16R.describe_events(_record, _inputs) if _ok else none


## The month's geography block (production yield and carry, trade capacity
## and availability, crisis severity); {} when not ok.
func get_geography() -> Dictionary:
	return (_record["geography"] as Dictionary).duplicate(true) if _ok else {}
