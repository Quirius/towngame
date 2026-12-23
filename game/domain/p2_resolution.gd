class_name P2Resolution
extends RefCounted
## Result of P2Resolver.resolve(): either a valid next baseline plus outcome
## summary, or errors with no state. Getters return copies (alias safety).

const StateScript := preload("res://domain/p2_month_state.gd")

var _ok: bool = false
var _errors: Array[String] = []
var _state: StateScript = null
var _outcome: Dictionary = {}


static func failed(errors: Array[String]) -> P2Resolution:
	var resolution := P2Resolution.new()
	resolution._errors = errors.duplicate()
	if resolution._errors.is_empty():
		resolution._errors.append("resolve: failed")
	return resolution


static func succeeded(state: StateScript, outcome: Dictionary) -> P2Resolution:
	var resolution := P2Resolution.new()
	resolution._ok = true
	resolution._state = state.duplicate_state()
	resolution._outcome = outcome.duplicate(true)
	return resolution


func is_ok() -> bool:
	return _ok


func get_errors() -> Array[String]:
	return _errors.duplicate()


## Copy of the resolved next baseline; null when resolution failed.
func get_state() -> StateScript:
	return _state.duplicate_state() if _state != null else null


## Copy of the outcome summary; empty when resolution failed.
func get_outcome() -> Dictionary:
	return _outcome.duplicate(true)
