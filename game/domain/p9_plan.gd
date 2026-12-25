class_name P9Plan
extends "res://domain/p4_plan.gd"
## Provisional plan of one P9 month: the unchanged P4 plan (jobs, projects,
## commission, overrides) plus one choice per policy family
## (P9Policy.choice_id: policy_immigration, policy_rationing, policy_taxation)
## whose baseline value is the committed stance.
##
## Policy edits follow the P4 plan contract: every command is atomic (a
## multi-edit mixing jobs and policies is accepted or rejected as a whole),
## recorded for Undo and counted in the pending changes; Reset All and the
## "governance" subpage reset restore the committed stances. A family may be
## planned to a different stance only when it is available in this month
## (P9Policy.choice_errors); planning it back to the committed stance is always
## allowed and repeated edits change nothing. Nothing is locked or saved
## before the Seal.

const Policy := preload("res://domain/p9_policy.gd")

var _committed: Dictionary = {}
var _eligible: Dictionary = {}
var _index: int = 0


## Returns null and appends to errors when the town or the policy state is
## invalid. index: the open month index.
static func from_slot(town: StateScript, committed: Dictionary, eligible: Dictionary, index: int, errors: Array[String]) -> P9Plan:
	if town == null:
		errors.append("plan: baseline is missing")
		return null
	var problems := town.validate()
	problems.append_array(Policy.validate_stances(committed))
	if problems.is_empty():
		problems.append_array(Policy.validate_eligible(eligible, index, 0))
	if not problems.is_empty():
		for problem in problems:
			errors.append("plan: " + problem)
		return null
	var plan := P9Plan.new()
	plan._baseline = town.duplicate_state()
	plan._project_ids = plan._baseline.project_ids()
	var ids := RulesScript.choice_ids(plan._project_ids)
	for family in Policy.FAMILIES:
		ids.append(Policy.choice_id(family))
	ids.sort()
	plan._choice_ids = ids
	plan._initial = RulesScript.baseline_choices(plan._baseline.assignments, plan._baseline.projects)
	for family in Policy.FAMILIES:
		plan._initial[Policy.choice_id(family)] = committed[family]
	plan._values = plan._initial.duplicate(true)
	plan._committed = committed.duplicate()
	plan._eligible = eligible.duplicate()
	plan._index = index
	return plan


## Planned stances {immigration, rationing, taxation}.
func get_policies() -> Dictionary:
	var out := {}
	for family in Policy.FAMILIES:
		out[family] = _values[Policy.choice_id(family)]
	return out


func get_committed_policies() -> Dictionary:
	return _committed.duplicate()


func get_eligibility() -> Dictionary:
	return _eligible.duplicate()


func get_month_index() -> int:
	return _index


func apply_edits(edits: Dictionary, errors: Array[String]) -> bool:
	if edits.is_empty():
		errors.append("plan: empty edit command")
		return false
	var problems: Array[String] = []
	for id in edits:
		if typeof(id) != TYPE_STRING or not _choice_ids.has(id):
			problems.append("plan: unknown id '%s'" % [id])
		elif Policy.is_choice(id):
			problems.append_array(Policy.choice_errors(Policy.family_of(id), edits[id], _committed, _eligible, _index))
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


## Subpage "governance" restores every committed stance; the P4 subpages
## are unchanged.
func reset_subpage(subpage: String, errors: Array[String]) -> bool:
	if subpage != Policy.SUBPAGE:
		return super.reset_subpage(subpage, errors)
	var target := {}
	for family in Policy.FAMILIES:
		target[Policy.choice_id(family)] = _initial[Policy.choice_id(family)]
	_record(target)
	return true
