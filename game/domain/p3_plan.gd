class_name P3Plan
extends RefCounted
## Provisional plan for one P3 month: same contract as P2Plan (P1 Plan).
##
## Holds a private copy of the committed baseline and never touches its RNG.
## Every accepted command that changes at least one value is one undoable
## transaction (edits, atomic multi-edits, Reset Subpage, Reset All); commands
## that change nothing are accepted but not recorded. Pending changes are the
## net difference from the baseline values (P3Rules.baseline_choices).
##
## Choices (see P3Rules): job assignments (subpage "workforce") and sample
## claim settings (subpage "claims") persist into the next baseline when
## sealed; the override flags (subpage "protection") always start false.
##
## Workforce hard limit: a command is rejected as a whole when the resulting
## assignments would exceed a job's capacity or the adults available this
## month; nothing is clamped. Use one multi-edit to move workers between jobs.
## Every recorded state satisfies the limit, so undo and resets stay valid.

const StateScript := preload("res://domain/p3_month_state.gd")
const RulesScript := preload("res://domain/p3_rules.gd")
const FrozenPlanScript := preload("res://domain/frozen_plan.gd")

## Oldest transactions are dropped beyond this depth; pending changes are
## unaffected because they are computed against the baseline.
const MAX_UNDO := 256

var _baseline: StateScript = null
var _initial: Dictionary = {}
var _values: Dictionary = {}
## Each transaction: id -> [before, after].
var _undo: Array[Dictionary] = []


## Returns null and appends to errors when the baseline is invalid.
static func from_baseline(baseline: StateScript, errors: Array[String]) -> P3Plan:
	if baseline == null:
		errors.append("plan: baseline is missing")
		return null
	var problems := baseline.validate()
	if not problems.is_empty():
		for problem in problems:
			errors.append("plan: " + problem)
		return null
	var plan := P3Plan.new()
	plan._baseline = baseline.duplicate_state()
	plan._initial = RulesScript.baseline_choices(plan._baseline.assignments, plan._baseline.claims)
	plan._values = plan._initial.duplicate(true)
	return plan


## Copy of the baseline this plan was opened from.
func get_baseline() -> StateScript:
	return _baseline.duplicate_state()


## Current provisional value of a choice id (null for unknown ids).
func get_value(id: String) -> Variant:
	return _values.get(id)


func get_values() -> Dictionary:
	return _values.duplicate(true)


func get_baseline_values() -> Dictionary:
	return _initial.duplicate(true)


## Adults available for jobs and housing this month.
func get_workforce() -> int:
	return _baseline.population[RulesScript.WORKING_GROUP]


## Workers not assigned to a job in the current plan (housing may use them).
func get_unassigned() -> int:
	var assigned := 0
	for job in RulesScript.JOB_IDS:
		assigned += _values[RulesScript.ASSIGN_PREFIX + job]
	return get_workforce() - assigned


func get_undo_depth() -> int:
	return _undo.size()


func can_undo() -> bool:
	return not _undo.is_empty()


func has_override() -> bool:
	for id in RulesScript.ids_on_subpage(RulesScript.SUBPAGE_PROTECTION):
		if _values[id]:
			return true
	return false


func apply_edit(id: String, value: Variant, errors: Array[String]) -> bool:
	return apply_edits({id: value}, errors)


## Applies all edits as one transaction, or none of them when any id/value is
## invalid or the resulting assignments break the workforce limit. Returns
## false (and appends to errors) only for rejected commands.
func apply_edits(edits: Dictionary, errors: Array[String]) -> bool:
	if edits.is_empty():
		errors.append("plan: empty edit command")
		return false
	var problems: Array[String] = []
	for id in edits:
		if not RulesScript.is_choice(id):
			problems.append("plan: unknown id '%s'" % [id])
		elif not RulesScript.is_valid_choice(id, edits[id]):
			problems.append("plan: invalid value for '%s'" % id)
	if problems.is_empty():
		var candidate := _values.duplicate(true)
		for id in edits:
			candidate[id] = edits[id]
		for problem in RulesScript.check_assignments(RulesScript.assignments_from_choices(candidate), get_workforce(),
				_baseline.fixture_inputs["job_capacity"]):
			problems.append("plan: " + problem)
	if not problems.is_empty():
		errors.append_array(problems)
		return false
	_record(edits)
	return true


## Restores the ids of one subpage to the baseline as one transaction.
func reset_subpage(subpage: String, errors: Array[String]) -> bool:
	if not RulesScript.subpage_ids().has(subpage):
		errors.append("plan: unknown subpage '%s'" % subpage)
		return false
	var target := {}
	for id in RulesScript.ids_on_subpage(subpage):
		target[id] = _initial[id]
	_record(target)
	return true


func reset_all() -> void:
	_record(_initial)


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
	for id in RulesScript.choice_ids():
		if _values[id] != _initial[id]:
			changes.append({"id": id, "from": _initial[id], "to": _values[id]})
	return changes


func has_pending_changes() -> bool:
	return not pending_changes().is_empty()


func freeze() -> FrozenPlanScript:
	return FrozenPlanScript.create(_baseline.run_id, _baseline.month, _baseline.generation, _values)


func _record(target: Dictionary) -> bool:
	var transaction := {}
	for id in RulesScript.choice_ids():
		if target.has(id) and target[id] != _values[id]:
			transaction[id] = [_values[id], target[id]]
	if transaction.is_empty():
		return false
	for id in transaction:
		_values[id] = target[id]
	_undo.append(transaction)
	if _undo.size() > MAX_UNDO:
		_undo.pop_front()
	return true
