class_name Resolution
extends RefCounted
## Result of Resolver.resolve(): either a valid next baseline plus outcome
## summary, or errors with no state. Getters return copies (alias safety).

const MonthStateScript := preload("res://domain/month_state.gd")

var _ok: bool = false
var _errors: Array[String] = []
var _state: MonthStateScript = null
var _outcome: Dictionary = {}


static func failed(errors: Array[String]) -> Resolution:
	var resolution := Resolution.new()
	resolution._errors = errors.duplicate()
	if resolution._errors.is_empty():
		resolution._errors.append("resolve: failed")
	return resolution


static func succeeded(state: MonthStateScript, outcome: Dictionary) -> Resolution:
	var resolution := Resolution.new()
	resolution._ok = true
	resolution._state = state.duplicate_state()
	resolution._outcome = outcome.duplicate(true)
	return resolution


func is_ok() -> bool:
	return _ok


func get_errors() -> Array[String]:
	return _errors.duplicate()


## Copy of the resolved next baseline; null when resolution failed.
func get_state() -> MonthStateScript:
	return _state.duplicate_state() if _state != null else null


## Copy of the outcome summary; empty when resolution failed.
func get_outcome() -> Dictionary:
	return _outcome.duplicate(true)
