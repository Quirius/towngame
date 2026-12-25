class_name P9MonthController
extends "res://app/p8_month_controller.gd"
## One P9 governing slot: the P8 controller API (calendar, climate, politics,
## crises, objective, restart) over a P9 slot transaction, plus the governing
## policies: the committed stances, the planned stances, each family's next
## eligible month, the policy memory, the exact effects and political
## projection of the current plan, the same projection with the committed
## stances for comparison, and the policy record of the last sealed month.
## Nothing here draws from a stream; only an actual Seal does.
##
## Slots live in user://towngame/p9/<scenario>. The P1-P4 directories and the
## P5, P6, P7 and P8 roots are refused before any storage access; nothing is
## migrated, read or written there.
const PolicySlot := preload("res://domain/p9_state.gd")
const Policy := preload("res://domain/p9_policy.gd")
const PolicyKind := preload("res://app/p9_run_kind.gd")
const PolicyCodec := preload("res://persistence/p9_generation_codec.gd")
const PolicyTransaction := preload("res://app/p9_transaction.gd")
const PlanSnapshot := preload("res://domain/frozen_plan.gd")
const P9_ROOT := "user://towngame/p9"


func _init(key: String = "normal", root: String = P9_ROOT, io: StorageIOScript = null) -> void:
	_scenario = key
	_directory = root.trim_suffix("/") + "/" + key
	_slot_tx = PolicyTransaction.new(StoreScript.new(_directory, io, PolicyCodec.new(key)), PolicyKind.new(key))
	_tx = _slot_tx


func open() -> bool:
	var path := _normalized(_directory)
	var overlaps := false
	for other in [DEFAULT_DIRECTORY, P5ControllerScript.ROOT, P6ControllerScript.ROOT, P7_ROOT, P8_ROOT]:
		var taken := _normalized(other)
		if path == taken or path.begins_with(taken + "/") or taken.begins_with(path + "/"):
			overlaps = true
	if not PolicySlot.POLICY_SETTLEMENTS.has(_scenario) or overlaps or not is_allowed_directory(_directory) \
			or not _directory.begins_with("user://") or _directory != _directory.simplify_path():
		_tx.fail_closed("Invalid scenario or save directory.")
		return false
	return _tx.open()


func _policy_slot() -> PolicySlot:
	return _tx.get_baseline() as PolicySlot


## Committed (in force) stances {immigration, rationing, taxation}; {} before open.
func get_policies() -> Dictionary:
	var slot := _policy_slot()
	return slot.policy.duplicate() if slot != null else {}


## Planned stances of the open month; {} without a plan.
func get_planned_policies() -> Dictionary:
	var plan: Variant = _tx.peek_plan()
	return plan.get_policies() if plan != null else {}


## Saved eligibility month index per family; {} before open.
func get_policy_eligibility() -> Dictionary:
	var slot := _policy_slot()
	return slot.eligible.duplicate() if slot != null else {}


## Policy memory at this opening (expectation and shock per graded family).
func get_policy_memory() -> Dictionary:
	var slot := _policy_slot()
	return slot.memory.duplicate(true) if slot != null else {}


## One P9Policy.family_view per family in display order; [] before open.
func get_policy_views() -> Array:
	var slot := _policy_slot()
	var planned := get_planned_policies()
	if slot == null:
		return []
	if planned.is_empty():
		planned = slot.policy
	var out := []
	for family in Policy.FAMILIES:
		out.append(Policy.family_view(family, slot.policy, planned, slot.eligible, slot.month_index()))
	return out


## Plans one family's stance (rejected while it is cooling down, unless it is
## the committed stance).
func set_policy(family: String, stance: String) -> bool:
	return apply_edits({Policy.choice_id(family): stance})


## Plans several families as one transaction ({family: stance}).
func set_policies(stances: Dictionary) -> bool:
	var edits := {}
	for family in stances:
		edits[Policy.choice_id(str(family))] = stances[family]
	return apply_edits(edits)


## Restores every committed stance in the plan.
func revert_policies() -> bool:
	return reset_subpage(Policy.SUBPAGE)


## Pending policy changes {id, from, to} in stable id order.
func policy_changes() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for change in pending_changes():
		if Policy.is_choice(change["id"]):
			out.append(change)
	return out


## The policy record the Seal of the current plan would make (expectations,
## shocks, grievance, eligibility after); {} without a plan or at an end.
func get_policy_forecast() -> Dictionary:
	if is_terminal():
		return {}
	return PolicyKind.project_policy(_policy_slot(), get_planned_policies())


## Exact policy effects of the current plan (P9Policy.effects of the
## forecast); {} without a valid forecast or at an end.
func get_policy_effects() -> Dictionary:
	var forecast := get_forecast()
	var slot := _policy_slot()
	if forecast == null or not forecast.is_ok() or slot == null:
		return {}
	return Policy.effects(forecast.get_record(), get_planned_policies(), slot.town.fixture_inputs, CrisisKind.month_modifiers(slot))


## Exact political projection of the current plan, policy grievance included.
func get_political_forecast() -> Dictionary:
	if is_terminal():
		return {}
	return PolicyKind.project_policy_politics(_policy_slot(), get_forecast(), get_planned_policies())


## Hardship target, taxation and rationing grievance and the target of the
## current plan; {} without a forecast.
func get_political_breakdown() -> Dictionary:
	var forecast := get_forecast()
	var policy := get_policy_forecast()
	var slot := _policy_slot()
	if forecast == null or not forecast.is_ok() or policy.is_empty() or slot == null:
		return {}
	return Policy.breakdown(slot.political, forecast.get_record(), policy)


## The same plan with the committed stances instead of the planned ones:
## {politics, effects, policy}; {} without a plan or at an end.
func get_committed_comparison() -> Dictionary:
	var plan: Variant = _tx.peek_plan()
	var slot := _policy_slot()
	if plan == null or slot == null or is_terminal():
		return {}
	var values: Dictionary = plan.get_values()
	for family in Policy.FAMILIES:
		values[Policy.choice_id(family)] = slot.policy[family]
	var town := slot.town
	var frozen := PlanSnapshot.create(town.run_id, town.month, town.generation, values)
	var forecast: Variant = PolicyKind.new(_scenario).project(slot, frozen)
	if forecast == null or not forecast.is_ok():
		return {}
	var policy := PolicyKind.project_policy(slot, slot.policy)
	return {
		"effects": Policy.effects(forecast.get_record(), slot.policy, town.fixture_inputs, CrisisKind.month_modifiers(slot)),
		"policy": policy, "politics": PolicyKind.project_policy_politics(slot, forecast, slot.policy),
	}


## P4 modifiers of the current plan, policies included (Debug only).
func get_policy_modifiers() -> Dictionary:
	var slot := _policy_slot()
	return PolicyKind.policy_modifiers(slot, get_planned_policies()) if slot != null else {}


## Policy record of the last sealed month; {} at an opening.
func get_last_policy() -> Dictionary:
	var slot := _policy_slot()
	return slot.policy_record.duplicate(true) if slot != null else {}


## Exact policy effects of the last sealed month, from its saved record, the
## stances it was sealed with and the climate and crises it was resolved with.
func get_last_policy_effects() -> Dictionary:
	var slot := _policy_slot()
	var outcome := get_last_outcome()
	var climate := get_last_climate()
	if slot == null or outcome.is_empty() or climate.is_empty() or slot.policy_record.is_empty():
		return {}
	var modifiers := Crises.modifiers(Climate.modifiers(climate), slot.crisis.active)
	return Policy.effects(outcome["record"], slot.policy_record.plan, slot.town.fixture_inputs, modifiers)


## Pressure pieces of the last sealed month; {} at an opening.
func get_last_political_breakdown() -> Dictionary:
	var slot := _policy_slot()
	var outcome := get_last_outcome()
	if slot == null or outcome.is_empty() or slot.policy_record.is_empty() or slot.politics.is_empty():
		return {}
	var before := {"legitimacy": slot.politics.legitimacy_before, "unrest": slot.politics.unrest_before}
	return Policy.breakdown(before, outcome["record"], slot.policy_record)
