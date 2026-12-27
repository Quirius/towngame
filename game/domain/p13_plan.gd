class_name P13Plan
extends "res://domain/p12_plan.gd"
## Provisional plan of one P13 month: the P12 plan contract (atomic edits,
## undo, pending changes, Reset All, policy cooldown, cover) over the P13
## choices (P13Rules.choice_ids: P12's choices plus the fifteen trade order
## fields) and the P13 limits (P13Rules.validate_plan: six kinds, orders in
## range). Order edits are free (no action point) and open from the
## committed standing orders; the "market" subpage resets them.
const P13R := preload("res://domain/p13_rules.gd")
const MarketRules := preload("res://domain/p13_market.gd")


## Returns null and appends to errors when the town or the policies are invalid.
static func open_p13(town: StateScript, committed: Dictionary, eligible: Dictionary, index: int, errors: Array[String]) -> P13Plan:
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
	var plan := P13Plan.new()
	plan._baseline = town.duplicate_state()
	plan._project_ids = plan._baseline.project_ids()
	var ids := P13R.choice_ids(plan._project_ids)
	for family in Policy.FAMILIES:
		ids.append(Policy.choice_id(family))
	ids.sort()
	plan._choice_ids = ids
	var baseline: Variant = plan._baseline
	plan._initial = P13R.baseline_choices(baseline.assignments, baseline.projects, baseline.market_orders)
	for family in Policy.FAMILIES:
		plan._initial[Policy.choice_id(family)] = committed[family]
	plan._values = plan._initial.duplicate(true)
	plan._committed = committed.duplicate()
	plan._eligible = eligible.duplicate()
	plan._index = index
	return plan


func get_structured() -> Dictionary:
	return P13R.plan_from_choices(_values, _project_ids)


func get_job_capacity() -> Dictionary:
	return P13R.job_capacity(_baseline.fixture_inputs, _baseline.buildings)


## Planned orders {good: {limit, price, priority, reserve, side}}.
func get_orders() -> Dictionary:
	return MarketRules.orders_from_choices(_values)


func get_committed_orders() -> Dictionary:
	var baseline: Variant = _baseline
	return (baseline.market_orders as Dictionary).duplicate(true)


func get_pending_commission() -> Dictionary:
	if not has_pending_commission():
		return {}
	var kind: String = _values[P13R.COMMISSION_PREFIX + "kind"]
	var cost := P13R.next_cost(_baseline.to_opening(), _baseline.fixture_inputs, kind)
	return {
		"kind": kind, "label": "New " + str(P13R.KIND_LABELS[kind]), "id": P12R.project_id(_baseline.next_project_seq),
		"workers": _values[P13R.COMMISSION_PREFIX + "workers"], "priority": _values[P13R.COMMISSION_PREFIX + "priority"],
		"reserve": _values[P13R.COMMISSION_PREFIX + "reserve"], "cover": _values[P13R.COMMISSION_PREFIX + "cover"],
		"tier": cost["tier"], "work_units": cost["work_units"], "upfront_cost": cost["upfront"],
	}


## Catalogue in display order (six kinds): P13Rules.kind_view plus pending,
## eligible and reasons.
func commission_options() -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	var opening := _baseline.to_opening()
	var pending := get_pending_commission()
	for kind in P13R.DISPLAY_KINDS:
		var view := P13R.kind_view(opening, _baseline.fixture_inputs, kind)
		var reasons := P13R.commission_blockers(opening, _baseline.fixture_inputs, kind)
		if not pending.is_empty():
			reasons.append("No action point left this month: %s is already planned (cancel it to choose another)." % pending["label"])
		view["pending"] = not pending.is_empty() and pending["kind"] == kind
		view["eligible"] = reasons.is_empty()
		view["reasons"] = reasons
		options.append(view)
	return options


func has_override() -> bool:
	for id in _choice_ids:
		if P13R.subpage_of(id) == P13R.SUBPAGE_PROTECTION and _values[id]:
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
		elif not P13R.is_valid_choice_value(id, edits[id]):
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


## "governance" restores the committed stances; "market" the committed
## orders; the other subpages (P13Rules.subpage_ids) their baseline values.
func reset_subpage(subpage: String, errors: Array[String]) -> bool:
	var target := {}
	if subpage == Policy.SUBPAGE:
		for family in Policy.FAMILIES:
			target[Policy.choice_id(family)] = _initial[Policy.choice_id(family)]
		_record(target)
		return true
	if not P13R.subpage_ids().has(subpage):
		errors.append("plan: unknown subpage '%s'" % subpage)
		return false
	for id in _choice_ids:
		if not Policy.is_choice(id) and P13R.subpage_of(id) == subpage:
			target[id] = _initial[id]
	if subpage == P13R.SUBPAGE_COMMISSION:
		target[P13R.COMMISSION_PREFIX + "reserve"] = false
		target[P13R.COMMISSION_PREFIX + "cover"] = 0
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
	var structured := P13R.plan_from_choices(candidate, _project_ids)
	for problem in P13R.validate_plan(_baseline.to_opening(), _baseline.fixture_inputs, structured):
		problems.append("plan: " + problem)
	return problems
