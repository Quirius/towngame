class_name P15Plan
extends "res://domain/p14_plan.gd"
## Provisional plan of one P15 month: the P14 plan contract (atomic edits,
## undo, pending changes, Reset All, policy cooldown, cover, standing orders)
## over the P15 choices (P15Rules.choice_ids: P14's choices plus the standing
## scholars, their cover, the research focus and the month's new discovery)
## and the P15 limits (P15Rules.validate_plan: twelve kinds, scholar places,
## discoveries, one action point shared by construction and research, the
## signed treasury). Scholars are a standing job like the P12 jobs; the focus
## is a standing choice (free); a new discovery reserves the month's action
## point. The "commission" subpage resets the focus and the new discovery
## with the new project.
const P15R := preload("res://domain/p15_rules.gd")


## Returns null and appends to errors when the town or the policies are invalid.
static func open_p15(town: StateScript, committed: Dictionary, eligible: Dictionary, index: int, errors: Array[String]) -> P15Plan:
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
	var plan := P15Plan.new()
	plan._baseline = town.duplicate_state()
	plan._project_ids = plan._baseline.project_ids()
	var ids := P15R.choice_ids(plan._project_ids)
	for family in Policy.FAMILIES:
		ids.append(Policy.choice_id(family))
	ids.sort()
	plan._choice_ids = ids
	var baseline: Variant = plan._baseline
	plan._initial = P15R.baseline_choices(baseline.assignments, baseline.projects, baseline.market_orders, baseline.works, baseline.research)
	for family in Policy.FAMILIES:
		plan._initial[Policy.choice_id(family)] = committed[family]
	plan._values = plan._initial.duplicate(true)
	plan._committed = committed.duplicate()
	plan._eligible = eligible.duplicate()
	plan._index = index
	return plan


func get_structured() -> Dictionary:
	return P15R.plan_from_choices(_values, _project_ids)


## Workers on jobs, the Sawmill, scholars, committed projects and the commission.
func get_assigned_total() -> int:
	return super.get_assigned_total() + int(_values[P15R.SCHOLARS_ID])


func get_scholars() -> int:
	return _values[P15R.SCHOLARS_ID]


func get_scholar_places() -> int:
	return P15R.scholar_places(_baseline.fixture_inputs, _baseline.buildings)


func get_research_focus() -> String:
	return _values[P15R.RESEARCH_FOCUS_ID]


func get_research_commission() -> String:
	return _values[P15R.RESEARCH_COMMISSION_ID]


func has_pending_research() -> bool:
	return _values[P15R.RESEARCH_COMMISSION_ID] != P15R.NO_DISCOVERY


func get_committed_research() -> Dictionary:
	var baseline: Variant = _baseline
	return (baseline.research as Dictionary).duplicate(true)


## Planned cover requests, the Sawmill and the scholars included.
func get_covers() -> Dictionary:
	var out := super.get_covers()
	out[P15R.SCHOLAR_ROLE] = _values[P15R.SCHOLAR_COVER_ID]
	return out


## The month's one action point, shared by a new project and a new discovery.
func get_action_points() -> Dictionary:
	var reserved := 1 if has_pending_commission() or has_pending_research() else 0
	return {"per_month": P15R.ACTION_POINTS_PER_MONTH, "reserved": reserved, "available": P15R.ACTION_POINTS_PER_MONTH - reserved}


func get_pending_commission() -> Dictionary:
	if not has_pending_commission():
		return {}
	var kind: String = _values[P15R.COMMISSION_PREFIX + "kind"]
	var opening := _baseline.to_opening()
	var cost := P15R.next_cost(opening, _baseline.fixture_inputs, kind)
	var planks := P15R.next_plank_cost(opening, _baseline.fixture_inputs, kind)
	return {
		"kind": kind, "label": "New " + str(P15R.KIND_LABELS[kind]), "id": P12R.project_id(_baseline.next_project_seq),
		"workers": _values[P15R.COMMISSION_PREFIX + "workers"], "priority": _values[P15R.COMMISSION_PREFIX + "priority"],
		"reserve": _values[P15R.COMMISSION_PREFIX + "reserve"], "cover": _values[P15R.COMMISSION_PREFIX + "cover"],
		"tier": cost["tier"], "work_units": cost["work_units"], "upfront_cost": cost["upfront"], "plank_upfront": planks["upfront"],
		"plank_unit": planks["unit"],
	}


## Catalogue in display order (twelve kinds): P15Rules.kind_view plus
## pending, eligible and reasons (the shared action point included).
func commission_options() -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	var opening := _baseline.to_opening()
	var pending := get_pending_commission()
	var discovery := get_research_commission()
	for kind in P15R.DISPLAY_KINDS:
		var view := P15R.kind_view(opening, _baseline.fixture_inputs, kind)
		var reasons := P15R.commission_blockers(opening, _baseline.fixture_inputs, kind)
		if not pending.is_empty():
			reasons.append("No action point left this month: %s is already planned (cancel it to choose another)." % pending["label"])
		elif discovery != P15R.NO_DISCOVERY:
			reasons.append("No action point left this month: the %s research is planned (cancel it to build instead)." % P15R.DISCOVERY_LABELS[discovery])
		view["pending"] = not pending.is_empty() and pending["kind"] == kind
		view["eligible"] = reasons.is_empty()
		view["reasons"] = reasons
		options.append(view)
	return options


## The three discoveries in display order: P15Rules.discovery_view plus
## planned (commissioned this month), focus (this month's focus), eligible
## (can be commissioned now) and reasons (the shared action point included).
func research_options() -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	var opening := _baseline.to_opening()
	var pending := get_pending_commission()
	var discovery := get_research_commission()
	for id in P15R.DISPLAY_DISCOVERIES:
		var view := P15R.discovery_view(opening, _baseline.fixture_inputs, id)
		var reasons: Array = (view["blockers"] as Array).duplicate()
		if not pending.is_empty():
			reasons.append("No action point left this month: %s is already planned." % pending["label"])
		elif discovery != P15R.NO_DISCOVERY and discovery != id:
			reasons.append("No action point left this month: the %s research is planned." % P15R.DISCOVERY_LABELS[discovery])
		view["planned"] = discovery == id
		view["focus"] = get_research_focus() == id
		view["eligible"] = reasons.is_empty() and discovery != id
		view["reasons"] = reasons
		view["resumable"] = view["state"] == "paused" or view["state"] == "active"
		options.append(view)
	return options


func has_override() -> bool:
	for id in _choice_ids:
		if P15R.subpage_of(id) == P15R.SUBPAGE_PROTECTION and _values[id]:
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
		elif not P15R.is_valid_choice_value(id, edits[id]):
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
## orders and milling reserve; "commission" the new project, the new
## discovery and the committed focus; the other subpages their baseline values.
func reset_subpage(subpage: String, errors: Array[String]) -> bool:
	var target := {}
	if subpage == Policy.SUBPAGE:
		for family in Policy.FAMILIES:
			target[Policy.choice_id(family)] = _initial[Policy.choice_id(family)]
		_record(target)
		return true
	if not P15R.subpage_ids().has(subpage):
		errors.append("plan: unknown subpage '%s'" % subpage)
		return false
	for id in _choice_ids:
		if not Policy.is_choice(id) and P15R.subpage_of(id) == subpage:
			target[id] = _initial[id]
	if subpage == P15R.SUBPAGE_COMMISSION:
		target[P15R.COMMISSION_PREFIX + "reserve"] = false
		target[P15R.COMMISSION_PREFIX + "cover"] = 0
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
	var structured := P15R.plan_from_choices(candidate, _project_ids)
	for problem in P15R.validate_plan(_baseline.to_opening(), _baseline.fixture_inputs, structured):
		problems.append("plan: " + problem)
	return problems
