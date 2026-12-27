class_name P13Forecast
extends "res://domain/p12_forecast.gd"
## Exact forecast of a P13 plan: the P13 month record of P13Month.simulate,
## the same simulation as the Seal, with nothing debited, claimed, drawn or
## saved. The P4/P12 getters read the record keys the P13 record keeps; the
## summary, warnings, events and the market are P13Rules'.
const P13R := preload("res://domain/p13_rules.gd")


static func from_p13_record(month: int, record: Dictionary, inputs: Dictionary) -> P13Forecast:
	var forecast := P13Forecast.new()
	forecast._ok = true
	forecast._month = month
	forecast._record = record.duplicate(true)
	forecast._inputs = inputs.duplicate(true)
	forecast._text = P13R.record_text(record)
	return forecast


static func p13_failure(errors: Array[String]) -> P13Forecast:
	var forecast := P13Forecast.new()
	forecast._errors = errors.duplicate()
	if forecast._errors.is_empty():
		forecast._errors.append("forecast: failed")
	return forecast


func get_summary() -> Dictionary:
	if not _ok:
		return {}
	var summary := P13R.summarize(_record, _inputs)
	summary["month"] = _month
	return summary


func get_warnings() -> Array[String]:
	var none: Array[String] = []
	return P13R.describe_warnings(_record) if _ok else none


func get_events() -> Array[String]:
	var none: Array[String] = []
	return P13R.describe_events(_record, _inputs) if _ok else none


## The month's market block (capacity, quotes, every order's wanted, filled,
## Coin and reasons); {} when not ok.
func get_market() -> Dictionary:
	return (_record["market"] as Dictionary).duplicate(true) if _ok else {}
