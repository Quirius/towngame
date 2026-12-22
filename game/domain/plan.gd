class_name Plan
extends RefCounted
## Provisional plan for one month (P1 contract).
##
## Holds a private copy of the committed baseline, so callers can neither
## mutate the baseline through the plan nor the plan through their baseline.
## The plan never touches the baseline RNG.
##
## Every accepted command that changes at least one value is one undoable
## transaction (edits, atomic multi-edits, Reset Subpage, Reset All). Commands
## that change nothing are accepted but not recorded. Pending changes are the
## net difference from the baseline, not the action history.

const MonthStateScript := preload("res://domain/month_state.gd")
const RulesScript := preload("res://domain/fixture_rules.gd")
const FrozenPlanScript := preload("res://domain/frozen_plan.gd")

## Oldest transactions are dropped beyond this depth; pending changes are
## unaffected because they are computed against the baseline.
const MAX_UNDO := 256

var _baseline: MonthStateScript = null
var _values: Dictionary[String, int] = {}
## Each transaction: id -> PackedInt64Array([before, after]).
var _undo: Array[Dictionary] = []


## Returns null and appends to errors when the baseline is invalid.
static func from_baseline(baseline: MonthStateScript, errors: Array[String]) -> Plan:
	if baseline == null:
		errors.append("plan: baseline is missing")
		return null
	var problems := baseline.validate()
	if problems.is_empty():
		problems = RulesScript.validate_state(baseline)
	if not problems.is_empty():
		for problem in problems:
			errors.append("plan: " + problem)
		return null
	var plan := Plan.new()
	plan._baseline = baseline.duplicate_state()
	for id in RulesScript.editable_ids():
		plan._values[id] = plan._baseline.fixture_values[id]
	return plan


## Copy of the baseline this plan was opened from.
func get_baseline() -> MonthStateScript:
	return _baseline.duplicate_state()


## Current provisional value of an editable id (0 for unknown ids).
func get_value(id: String) -> int:
	return _values.get(id, 0)


## Copy of all provisional editable values.
func get_values() -> Dictionary[String, int]:
	var copy: Dictionary[String, int] = {}
	for id in RulesScript.editable_ids():
		copy[id] = _values[id]
	return copy


func get_undo_depth() -> int:
	return _undo.size()


func can_undo() -> bool:
	return not _undo.is_empty()


func apply_edit(id: String, value: int, errors: Array[String]) -> bool:
	return apply_edits({id: value}, errors)


## Applies all edits as one transaction, or none of them when any id/value is
## invalid. Returns false (and appends to errors) only for rejected commands.
func apply_edits(edits: Dictionary, errors: Array[String]) -> bool:
	if edits.is_empty():
		errors.append("plan: empty edit command")
		return false
	var problems: Array[String] = []
	for id in edits:
		if not RulesScript.is_editable(id):
			problems.append("plan: unknown id '%s'" % [id])
		elif not RulesScript.is_valid_value(id, edits[id]):
			problems.append("plan: invalid value for '%s'" % id)
	if not problems.is_empty():
		errors.append_array(problems)
		return false
	var target: Dictionary[String, int] = {}
	for id in edits:
		target[id] = edits[id]
	_record(target)
	return true


## Restores the ids of one subpage to the baseline as one transaction.
func reset_subpage(subpage: String, errors: Array[String]) -> bool:
	if not RulesScript.subpage_ids().has(subpage):
		errors.append("plan: unknown subpage '%s'" % subpage)
		return false
	var target: Dictionary[String, int] = {}
	for id in RulesScript.ids_on_subpage(subpage):
		target[id] = _baseline.fixture_values[id]
	_record(target)
	return true


## Restores every editable id to the baseline as one (undoable) transaction.
func reset_all() -> void:
	var target: Dictionary[String, int] = {}
	for id in RulesScript.editable_ids():
		target[id] = _baseline.fixture_values[id]
	_record(target)


## Reverts the most recent recorded transaction. False when nothing to undo.
func undo() -> bool:
	if _undo.is_empty():
		return false
	var transaction: Dictionary = _undo.pop_back()
	for id in transaction:
		_values[id] = transaction[id][0]
	return true


## Net changes from the baseline in stable id order: {id, from, to}.
func pending_changes() -> Array[Dictionary]:
	var changes: Array[Dictionary] = []
	for id in RulesScript.editable_ids():
		var from: int = _baseline.fixture_values[id]
		if _values[id] != from:
			changes.append({"id": id, "from": from, "to": _values[id]})
	return changes


func has_pending_changes() -> bool:
	return not pending_changes().is_empty()


## Snapshot of the current choices bound to this plan's baseline.
func freeze() -> FrozenPlanScript:
	return FrozenPlanScript.create(_baseline.run_id, _baseline.month, _baseline.generation, get_values())


func _record(target: Dictionary[String, int]) -> bool:
	var transaction := {}
	for id in RulesScript.editable_ids():
		if target.has(id) and target[id] != _values[id]:
			transaction[id] = PackedInt64Array([_values[id], target[id]])
	if transaction.is_empty():
		return false
	for id in transaction:
		_values[id] = target[id]
	_undo.append(transaction)
	if _undo.size() > MAX_UNDO:
		_undo.pop_front()
	return true
