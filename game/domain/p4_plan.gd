class_name P4Plan
extends RefCounted
## Provisional plan for one P4 month: same contract as P3Plan (P1 Plan).
##
## Holds a private copy of the committed baseline and never touches its RNG.
## Every accepted command that changes at least one value is one undoable
## transaction (edits, atomic multi-edits, Reset Subpage, Reset All); commands
## that change nothing are accepted but not recorded. Pending changes are the
## net difference from the baseline values (P4Rules.baseline_choices).
##
## Choices (see P4Rules): job assignments ("workforce"), the single pending
## commission ("commission"), committed project workers/priority/cancel
## ("projects") and per-month overrides ("protection"). The choice id set is
## fixed by the baseline's committed projects.
##
## Hard limits: a command is rejected as a whole, and the plan is unchanged,
## when the resulting plan would break any P4Rules.validate_plan() limit
## (capacity, max workers, the shared workforce, cancel consistency, or a
## commission the opening stock cannot fully pay up front). Nothing is
## clamped. Every recorded state is valid, so undo and Reset All stay valid.
##
## Action point: the plan reserves the month's AP while commission_kind is not
## "none"; setting it back to "none" (cancelling the proposal) returns it. The
## AP is only spent by a Seal that funds the project.

const StateScript := preload("res://domain/p4_month_state.gd")
const RulesScript := preload("res://domain/p4_rules.gd")
const FrozenPlanScript := preload("res://domain/frozen_plan.gd")

## Oldest transactions are dropped beyond this depth; pending changes are
## unaffected because they are computed against the baseline.
const MAX_UNDO := 256

var _baseline: StateScript = null
var _project_ids: Array[String] = []
var _choice_ids: Array[String] = []
var _initial: Dictionary = {}
var _values: Dictionary = {}
## Each transaction: id -> [before, after].
var _undo: Array[Dictionary] = []


## Returns null and appends to errors when the baseline is invalid.
static func from_baseline(baseline: StateScript, errors: Array[String]) -> P4Plan:
	if baseline == null:
		errors.append("plan: baseline is missing")
		return null
	var problems := baseline.validate()
	if not problems.is_empty():
		for problem in problems:
			errors.append("plan: " + problem)
		return null
	var plan := P4Plan.new()
	plan._baseline = baseline.duplicate_state()
	plan._project_ids = plan._baseline.project_ids()
	plan._choice_ids = RulesScript.choice_ids(plan._project_ids)
	plan._initial = RulesScript.baseline_choices(plan._baseline.assignments, plan._baseline.projects)
	plan._values = plan._initial.duplicate(true)
	return plan


## Copy of the baseline this plan was opened from.
func get_baseline() -> StateScript:
	return _baseline.duplicate_state()


## Sorted choice ids of this month.
func get_choice_ids() -> Array[String]:
	return _choice_ids.duplicate()


## Committed project ids (ascending) this plan can edit.
func get_project_ids() -> Array[String]:
	return _project_ids.duplicate()


## Current provisional value of a choice id (null for unknown ids).
func get_value(id: String) -> Variant:
	return _values.get(id)


func get_values() -> Dictionary:
	return _values.duplicate(true)


func get_baseline_values() -> Dictionary:
	return _initial.duplicate(true)


## Structured plan (P4Rules.plan_schema()) of the current values.
func get_structured() -> Dictionary:
	return RulesScript.plan_from_choices(_values, _project_ids)


## Adults available for jobs, projects and housing this month.
func get_workforce() -> int:
	return _baseline.population[RulesScript.WORKING_GROUP]


## Job capacity this month (base + completed buildings; opening values).
func get_job_capacity() -> Dictionary:
	return RulesScript.effective_capacity(_baseline.fixture_inputs, _baseline.buildings)


## Workers planned on jobs, committed projects and the pending commission.
func get_assigned_total() -> int:
	var total := 0
	for job in RulesScript.JOB_IDS:
		total += _values[RulesScript.ASSIGN_PREFIX + job]
	for pid in _project_ids:
		total += _values[pid + "_workers"]
	if has_pending_commission():
		total += _values[RulesScript.COMMISSION_PREFIX + "workers"]
	return total


## Workers assigned to nothing in the current plan (housing may use them).
func get_unassigned() -> int:
	return get_workforce() - get_assigned_total()


func has_pending_commission() -> bool:
	return _values[RulesScript.COMMISSION_PREFIX + "kind"] != RulesScript.NO_KIND


## {} when no commission is planned, else {kind, label, id (the number it
## gets if funded), workers, priority, reserve}.
func get_pending_commission() -> Dictionary:
	if not has_pending_commission():
		return {}
	var kind: String = _values[RulesScript.COMMISSION_PREFIX + "kind"]
	return {
		"kind": kind, "label": "New " + RulesScript.KIND_LABELS[kind],
		"id": RulesScript.project_id(_baseline.next_project_seq),
		"workers": _values[RulesScript.COMMISSION_PREFIX + "workers"],
		"priority": _values[RulesScript.COMMISSION_PREFIX + "priority"],
		"reserve": _values[RulesScript.COMMISSION_PREFIX + "reserve"],
	}


## The month's action point as planned: {per_month, reserved, available}.
## reserved is 1 while a commission is planned; it is spent only when the
## Seal funds it.
func get_action_points() -> Dictionary:
	var reserved := 1 if has_pending_commission() else 0
	return {
		"per_month": RulesScript.ACTION_POINTS_PER_MONTH, "reserved": reserved,
		"available": RulesScript.ACTION_POINTS_PER_MONTH - reserved,
	}


## Commission catalogue for this month: P4Rules.kind_view() of every kind plus
## "pending" (this kind is the planned commission), "eligible" (it can be
## chosen now) and plain "reasons" when it cannot (opening stock short of the
## upfront bundle, project limits, or the action point already reserved).
func commission_options() -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	var opening := _baseline.to_opening()
	var pending := get_pending_commission()
	for kind in RulesScript.PROJECT_KIND_IDS:
		var view := RulesScript.kind_view(_baseline.fixture_inputs, kind)
		var reasons := RulesScript.commission_blockers(opening, _baseline.fixture_inputs, kind)
		if not pending.is_empty():
			reasons.append("No action point left this month: %s is already planned (cancel it to choose another)." % pending["label"])
		view["pending"] = not pending.is_empty() and pending["kind"] == kind
		view["eligible"] = reasons.is_empty()
		view["reasons"] = reasons
		options.append(view)
	return options


func get_undo_depth() -> int:
	return _undo.size()


func can_undo() -> bool:
	return not _undo.is_empty()


func has_override() -> bool:
	for id in _choice_ids:
		if RulesScript.subpage_of(id) == RulesScript.SUBPAGE_PROTECTION and _values[id]:
			return true
	return false


func apply_edit(id: String, value: Variant, errors: Array[String]) -> bool:
	return apply_edits({id: value}, errors)


## Applies all edits as one transaction, or none of them when any id/value is
## invalid or the resulting plan breaks a limit. Returns false (and appends
## to errors) only for rejected commands.
func apply_edits(edits: Dictionary, errors: Array[String]) -> bool:
	if edits.is_empty():
		errors.append("plan: empty edit command")
		return false
	var problems: Array[String] = []
	for id in edits:
		if typeof(id) != TYPE_STRING or not _choice_ids.has(id):
			problems.append("plan: unknown id '%s'" % [id])
		elif not RulesScript.is_valid_choice_value(id, edits[id]):
			problems.append("plan: invalid value for '%s'" % id)
	if problems.is_empty():
		var candidate := _values.duplicate(true)
		for id in edits:
			candidate[id] = edits[id]
		problems = _candidate_errors(candidate)
	if not problems.is_empty():
		errors.append_array(problems)
		return false
	_record(edits)
	return true


## Restores the ids of one subpage to the baseline as one transaction.
## Resetting "commission" also drops the commission's override. Rejected
## (plan unchanged) when the result would break a limit, e.g. restoring
## project workers that have since been given to jobs.
func reset_subpage(subpage: String, errors: Array[String]) -> bool:
	if not RulesScript.subpage_ids().has(subpage):
		errors.append("plan: unknown subpage '%s'" % subpage)
		return false
	var target := {}
	for id in _choice_ids:
		if RulesScript.subpage_of(id) == subpage:
			target[id] = _initial[id]
	if subpage == RulesScript.SUBPAGE_COMMISSION:
		target[RulesScript.COMMISSION_PREFIX + "reserve"] = false
	var candidate := _values.duplicate(true)
	for id in target:
		candidate[id] = target[id]
	var problems := _candidate_errors(candidate)
	if not problems.is_empty():
		errors.append_array(problems)
		return false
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
	for id in _choice_ids:
		if _values[id] != _initial[id]:
			changes.append({"id": id, "from": _initial[id], "to": _values[id]})
	return changes


func has_pending_changes() -> bool:
	return not pending_changes().is_empty()


func freeze() -> FrozenPlanScript:
	return FrozenPlanScript.create(_baseline.run_id, _baseline.month, _baseline.generation, _values)


func _candidate_errors(candidate: Dictionary) -> Array[String]:
	var problems: Array[String] = []
	var structured := RulesScript.plan_from_choices(candidate, _project_ids)
	for problem in RulesScript.validate_plan(_baseline.to_opening(), _baseline.fixture_inputs, structured):
		problems.append("plan: " + problem)
	return problems


func _record(target: Dictionary) -> bool:
	var transaction := {}
	for id in _choice_ids:
		if target.has(id) and (typeof(target[id]) != typeof(_values[id]) or target[id] != _values[id]):
			transaction[id] = [_values[id], target[id]]
	if transaction.is_empty():
		return false
	for id in transaction:
		_values[id] = target[id]
	_undo.append(transaction)
	if _undo.size() > MAX_UNDO:
		_undo.pop_front()
	return true
