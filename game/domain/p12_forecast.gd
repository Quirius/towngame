class_name P12Forecast
extends "res://domain/p4_forecast.gd"
## Exact forecast of a P12 plan: the P12 month record of P12Month.simulate,
## the same simulation as the Seal, with nothing debited, claimed, drawn or
## saved. The P4Forecast getters read the P4 record keys the P12 record
## keeps; the summary, warnings and events are P12Rules'.
const P12R := preload("res://domain/p12_rules.gd")


static func from_record(month: int, record: Dictionary, inputs: Dictionary) -> P12Forecast:
	var forecast := P12Forecast.new()
	forecast._ok = true
	forecast._month = month
	forecast._record = record.duplicate(true)
	forecast._inputs = inputs.duplicate(true)
	forecast._text = P12R.record_text(record)
	return forecast


static func failure(errors: Array[String]) -> P12Forecast:
	var forecast := P12Forecast.new()
	forecast._errors = errors.duplicate()
	if forecast._errors.is_empty():
		forecast._errors.append("forecast: failed")
	return forecast


func get_summary() -> Dictionary:
	if not _ok:
		return {}
	var summary := P12R.summarize(_record, _inputs)
	summary["month"] = _month
	return summary


func get_warnings() -> Array[String]:
	var none: Array[String] = []
	return P12R.describe_warnings(_record) if _ok else none


func get_events() -> Array[String]:
	var none: Array[String] = []
	return P12R.describe_events(_record, _inputs) if _ok else none


## {food|stone|wood: {capacity, before_cap, lost}}; {} when not ok.
func get_storage() -> Dictionary:
	return (_record["storage"] as Dictionary).duplicate(true) if _ok else {}


func get_text() -> String:
	return _text
