class_name FrozenPlan
extends RefCounted
## Immutable snapshot of a plan's choices, bound to the baseline it was made
## from (run id, month, generation). Input to Forecast and Resolver.
##
## create() does not validate: Forecast/Resolver validate every snapshot, so
## malformed commands built by any caller are rejected at the boundary.

var _run_id: String = ""
var _month: int = 0
var _generation: int = 0
var _choices: Dictionary = {}


## Copies choices; later changes to the argument do not affect the snapshot.
static func create(run_id: String, month: int, generation: int, choices: Dictionary) -> FrozenPlan:
	var frozen := FrozenPlan.new()
	frozen._run_id = run_id
	frozen._month = month
	frozen._generation = generation
	frozen._choices = choices.duplicate(true)
	return frozen


func get_run_id() -> String:
	return _run_id


func get_month() -> int:
	return _month


func get_generation() -> int:
	return _generation


## Returns a copy; the snapshot itself cannot be changed through it.
func get_choices() -> Dictionary:
	return _choices.duplicate(true)
