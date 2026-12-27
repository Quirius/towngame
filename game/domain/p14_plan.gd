class_name P14Plan
extends "res://domain/p13_plan.gd"
## Provisional plan of one P14 month: the P13 plan contract (atomic edits,
## undo, pending changes, Reset All, policy cooldown, cover, standing orders)
## over the P14 choices (P14Rules.choice_ids: P13's choices plus the Plank
## order, the standing Sawmill workers, their cover and the milling reserve)
## and the P14 limits (P14Rules.validate_plan: eight kinds, Sawmill places,
## one upgrade per finished Market). Sawmill workers are a standing job like
## the P12 jobs; the milling reserve and the Plank order are standing choices
## like the trade orders (free, no action point; the "market" subpage resets
## them with the orders).
const P14R := preload("res://domain/p14_rules.gd")
const PlankMarket := preload("res://domain/p14_market.gd")


## Returns null and appends to errors when the town or the policies are invalid.
static func open_p14(town: StateScript, committed: Dictionary, eligible: Dictionary, index: int, errors: Array[String]) -> P14Plan:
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
	var plan := P14Plan.new()
	plan._baseline = town.duplicate_state()
	plan._project_ids = plan._baseline.project_ids()
	var ids := P14R.choice_ids(plan._project_ids)
	for family in Policy.FAMILIES:
		ids.append(Policy.choice_id(family))
	ids.sort()
	plan._choice_ids = ids
	var baseline: Variant = plan._baseline
	plan._initial = P14R.baseline_choices(baseline.assignments, baseline.projects, baseline.market_orders, baseline.works)
	for family in Policy.FAMILIES:
		plan._initial[Policy.choice_id(family)] = committed[family]
	plan._values = plan._initial.duplicate(true)
	plan._committed = committed.duplicate()
	plan._eligible = eligible.duplicate()
	plan._index = index
	return plan


func get_structured() -> Dictionary:
	return P14R.plan_from_choices(_values, _project_ids)


func get_job_capacity() -> Dictionary:
	return P14R.job_capacity(_baseline.fixture_inputs, _baseline.buildings)


## Workers on jobs, the Sawmill, committed projects and the commission.
func get_assigned_total() -> int:
	return super.get_assigned_total() + int(_values[P14R.MILL_WORKERS_ID])


func get_mill_workers() -> int:
	return _values[P14R.MILL_WORKERS_ID]


func get_mill_reserve() -> int:
	return _values[P14R.MILL_RESERVE_ID]


func get_mill_places() -> int:
	return P14R.mill_places(_baseline.fixture_inputs, _baseline.buildings)


## The planned Plank order {limit, price, priority, reserve, side}.
func get_plank_order() -> Dictionary:
	return PlankMarket.order_from_choices(_values)


func get_committed_works() -> Dictionary:
	var baseline: Variant = _baseline
	return (baseline.works as Dictionary).duplicate(true)


## Planned cover requests, the Sawmill included.
func get_covers() -> Dictionary:
	var out := super.get_covers()
	out[P14R.MILL_ROLE] = _values[P14R.MILL_COVER_ID]
	return out


func get_pending_commission() -> Dictionary:
	if not has_pending_commission():
		return {}
	var kind: String = _values[P14R.COMMISSION_PREFIX + "kind"]
	var opening := _baseline.to_opening()
	var cost := P14R.next_cost(opening, _baseline.fixture_inputs, kind)
	var planks := P14R.next_plank_cost(opening, _baseline.fixture_inputs, kind)
	return {
		"kind": kind, "label": "New " + str(P14R.KIND_LABELS[kind]), "id": P12R.project_id(_baseline.next_project_seq),
		"workers": _values[P14R.COMMISSION_PREFIX + "workers"], "priority": _values[P14R.COMMISSION_PREFIX + "priority"],
		"reserve": _values[P14R.COMMISSION_PREFIX + "reserve"], "cover": _values[P14R.COMMISSION_PREFIX + "cover"],
		"tier": cost["tier"], "work_units": cost["work_units"], "upfront_cost": cost["upfront"], "plank_upfront": planks["upfront"],
		"plank_unit": planks["unit"],
	}


## Catalogue in display order (eight kinds): P14Rules.kind_view plus pending,
## eligible and reasons.
func commission_options() -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	var opening := _baseline.to_opening()
	var pending := get_pending_commission()
	for kind in P14R.DISPLAY_KINDS:
		var view := P14R.kind_view(opening, _baseline.fixture_inputs, kind)
		var reasons := P14R.commission_blockers(opening, _baseline.fixture_inputs, kind)
		if not pending.is_empty():
			reasons.append("No action point left this month: %s is already planned (cancel it to choose another)." % pending["label"])
		view["pending"] = not pending.is_empty() and pending["kind"] == kind
		view["eligible"] = reasons.is_empty()
		view["reasons"] = reasons
		options.append(view)
	return options


func has_override() -> bool:
	for id in _choice_ids:
		if P14R.subpage_of(id) == P14R.SUBPAGE_PROTECTION and _values[id]:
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
		elif not P14R.is_valid_choice_value(id, edits[id]):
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
## orders and milling reserve; the other subpages their baseline values.
func reset_subpage(subpage: String, errors: Array[String]) -> bool:
	var target := {}
	if subpage == Policy.SUBPAGE:
		for family in Policy.FAMILIES:
			target[Policy.choice_id(family)] = _initial[Policy.choice_id(family)]
		_record(target)
		return true
	if not P14R.subpage_ids().has(subpage):
		errors.append("plan: unknown subpage '%s'" % subpage)
		return false
	for id in _choice_ids:
		if not Policy.is_choice(id) and P14R.subpage_of(id) == subpage:
			target[id] = _initial[id]
	if subpage == P14R.SUBPAGE_COMMISSION:
		target[P14R.COMMISSION_PREFIX + "reserve"] = false
		target[P14R.COMMISSION_PREFIX + "cover"] = 0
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
	var structured := P14R.plan_from_choices(candidate, _project_ids)
	for problem in P14R.validate_plan(_baseline.to_opening(), _baseline.fixture_inputs, structured):
		problems.append("plan: " + problem)
	return problems
