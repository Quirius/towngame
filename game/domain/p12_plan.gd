class_name P12Plan
extends "res://domain/p9_plan.gd"
## Provisional plan of one P12 month: the P9 plan contract (atomic edits,
## undo, pending changes, Reset All, policy cooldown) over the P12 choices
## (P12Rules.choice_ids: jobs, cover requests, commission, projects,
## overrides) and the P12 limits (P12Rules.validate_plan): five kinds with
## tiered costs, cover at most the role's planned workers.
const P12R := preload("res://domain/p12_rules.gd")


## Returns null and appends to errors when the town or the policies are invalid.
static func open(town: StateScript, committed: Dictionary, eligible: Dictionary, index: int, errors: Array[String]) -> P12Plan:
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
	var plan := P12Plan.new()
	plan._baseline = town.duplicate_state()
	plan._project_ids = plan._baseline.project_ids()
	var ids := P12R.choice_ids(plan._project_ids)
	for family in Policy.FAMILIES:
		ids.append(Policy.choice_id(family))
	ids.sort()
	plan._choice_ids = ids
	plan._initial = P12R.baseline_choices(plan._baseline.assignments, plan._baseline.projects)
	for family in Policy.FAMILIES:
		plan._initial[Policy.choice_id(family)] = committed[family]
	plan._values = plan._initial.duplicate(true)
	plan._committed = committed.duplicate()
	plan._eligible = eligible.duplicate()
	plan._index = index
	return plan


func get_structured() -> Dictionary:
	return P12R.plan_from_choices(_values, _project_ids)


func get_job_capacity() -> Dictionary:
	return P12R.job_capacity(_baseline.fixture_inputs, _baseline.buildings)


## Choice id of the cover request of a role (job, project id or "commission").
static func cover_id(role: String) -> String:
	if P12R.JOB_IDS.has(role):
		return P12R.COVER_PREFIX + role
	if role == P12R.COMMISSION_STEP:
		return P12R.COMMISSION_PREFIX + "cover"
	return role + "_cover"


## Planned cover requests {role: n} (jobs, projects, the commission).
func get_covers() -> Dictionary:
	var out := {}
	for job in P12R.JOB_IDS:
		out[job] = _values[P12R.COVER_PREFIX + job]
	for pid in _project_ids:
		out[pid] = _values[pid + "_cover"]
	out[P12R.COMMISSION_STEP] = _values[P12R.COMMISSION_PREFIX + "cover"]
	return out


func get_pending_commission() -> Dictionary:
	if not has_pending_commission():
		return {}
	var kind: String = _values[P12R.COMMISSION_PREFIX + "kind"]
	var cost := P12R.next_cost(_baseline.to_opening(), _baseline.fixture_inputs, kind)
	return {
		"kind": kind, "label": "New " + str(P12R.KIND_LABELS[kind]), "id": P12R.project_id(_baseline.next_project_seq),
		"workers": _values[P12R.COMMISSION_PREFIX + "workers"], "priority": _values[P12R.COMMISSION_PREFIX + "priority"],
		"reserve": _values[P12R.COMMISSION_PREFIX + "reserve"], "cover": _values[P12R.COMMISSION_PREFIX + "cover"],
		"tier": cost["tier"], "work_units": cost["work_units"], "upfront_cost": cost["upfront"],
	}


## Catalogue in display order: P12Rules.kind_view (tier costs, growth,
## storage) plus pending, eligible and reasons.
func commission_options() -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	var opening := _baseline.to_opening()
	var pending := get_pending_commission()
	for kind in P12R.DISPLAY_KINDS:
		var view := P12R.kind_view(opening, _baseline.fixture_inputs, kind)
		var reasons := P12R.commission_blockers(opening, _baseline.fixture_inputs, kind)
		if not pending.is_empty():
			reasons.append("No action point left this month: %s is already planned (cancel it to choose another)." % pending["label"])
		view["pending"] = not pending.is_empty() and pending["kind"] == kind
		view["eligible"] = reasons.is_empty()
		view["reasons"] = reasons
		options.append(view)
	return options


func has_override() -> bool:
	for id in _choice_ids:
		if P12R.subpage_of(id) == P12R.SUBPAGE_PROTECTION and _values[id]:
			return true
	return false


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
		elif not P12R.is_valid_choice_value(id, edits[id]):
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


## "governance" restores the committed stances; the other subpages
## (P12Rules.subpage_ids, "cover" included) restore their baseline values.
func reset_subpage(subpage: String, errors: Array[String]) -> bool:
	var target := {}
	if subpage == Policy.SUBPAGE:
		for family in Policy.FAMILIES:
			target[Policy.choice_id(family)] = _initial[Policy.choice_id(family)]
		_record(target)
		return true
	if not P12R.subpage_ids().has(subpage):
		errors.append("plan: unknown subpage '%s'" % subpage)
		return false
	for id in _choice_ids:
		if not Policy.is_choice(id) and P12R.subpage_of(id) == subpage:
			target[id] = _initial[id]
	if subpage == P12R.SUBPAGE_COMMISSION:
		target[P12R.COMMISSION_PREFIX + "reserve"] = false
		target[P12R.COMMISSION_PREFIX + "cover"] = 0
	var candidate := _values.duplicate(true)
	for id in target:
		candidate[id] = target[id]
	var problems := _candidate_errors(candidate)
	if not problems.is_empty():
		errors.append_array(problems)
		return false
	_record(target)
	return true


func _candidate_errors(candidate: Dictionary) -> Array[String]:
	var problems: Array[String] = []
	var structured := P12R.plan_from_choices(candidate, _project_ids)
	for problem in P12R.validate_plan(_baseline.to_opening(), _baseline.fixture_inputs, structured):
		problems.append("plan: " + problem)
	return problems
