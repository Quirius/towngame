class_name P8MonthController
extends "res://app/p7_month_controller.gd"
## One P8 crisis slot: the P7 controller API (calendar, climate, politics,
## objective, restart) over a P8 slot transaction, plus the crises committed
## for the open month, the broad world-pressure outlook, the exact crisis
## effects of the current plan and the crisis record of the last sealed month.
## Nothing here draws from a stream; only an actual Seal does.
##
## Slots live in user://towngame/p8/<scenario>. The P1-P4 directories and the
## P5, P6 and P7 roots are refused before any storage access; nothing is
## migrated, read or written there.
const CrisisSlot := preload("res://domain/p8_state.gd")
const Crises := preload("res://domain/p8_crises.gd")
const CrisisKind := preload("res://app/p8_run_kind.gd")
const CrisisCodec := preload("res://persistence/p8_generation_codec.gd")
const CrisisTransaction := preload("res://app/p8_transaction.gd")
const P8_ROOT := "user://towngame/p8"


func _init(key: String = "normal", root: String = P8_ROOT, io: StorageIOScript = null) -> void:
	_scenario = key
	_directory = root.trim_suffix("/") + "/" + key
	_slot_tx = CrisisTransaction.new(StoreScript.new(_directory, io, CrisisCodec.new(key)), CrisisKind.new(key))
	_tx = _slot_tx


func open() -> bool:
	var path := _normalized(_directory)
	var overlaps := false
	for other in [DEFAULT_DIRECTORY, P5ControllerScript.ROOT, P6ControllerScript.ROOT, P7_ROOT]:
		var taken := _normalized(other)
		if path == taken or path.begins_with(taken + "/") or taken.begins_with(path + "/"):
			overlaps = true
	if not CrisisSlot.SETTLEMENTS.has(_scenario) or overlaps or not is_allowed_directory(_directory) \
			or not _directory.begins_with("user://") or _directory != _directory.simplify_path():
		_tx.fail_closed("Invalid scenario or save directory.")
		return false
	return _tx.open()


func _slot() -> CrisisSlot:
	return _tx.get_baseline() as CrisisSlot


## Player view of the crises committed for the open month (P8Crises.views:
## kind, severity, effect and the remaining-months range; never the hidden
## duration); [] before open.
func get_crisis_views() -> Array:
	var slot := _slot()
	return Crises.views(slot.crises, slot.month_index()) if slot != null else []


## Number of crises active in the open month; -1 before open.
func get_crisis_count() -> int:
	var slot := _slot()
	return slot.crises.size() if slot != null else -1


## Broad world-pressure outlook of the open month (P8Crises.outlook); {} before open.
func get_world_pressure() -> Dictionary:
	var slot := _slot()
	return Crises.outlook(slot.month_index(), slot.town, CrisisSlot.allows_new_crises(_scenario)) if slot != null else {}


## P4 modifiers of the open month (climate and crises); {} before open.
func get_month_modifiers() -> Dictionary:
	var slot := _slot()
	return CrisisKind.month_modifiers(slot) if slot != null else {}


## Exact crisis effects of the current plan (P8Crises.effects of the
## forecast); {} without a valid forecast or at an end.
func get_crisis_effects() -> Dictionary:
	var forecast := get_forecast()
	var slot := _slot()
	if forecast == null or not forecast.is_ok() or slot == null:
		return {}
	return Crises.effects(forecast.get_record(), CrisisKind.month_modifiers(slot), slot.town.fixture_inputs)


## Crisis record of the last sealed month; {} at an opening.
func get_last_crisis() -> Dictionary:
	var slot := _slot()
	return slot.crisis.duplicate(true) if slot != null else {}


## Exact crisis effects of the last sealed month, from its saved record and
## the climate and crises it was resolved with; {} at an opening.
func get_last_crisis_effects() -> Dictionary:
	var slot := _slot()
	var outcome := get_last_outcome()
	var climate := get_last_climate()
	if slot == null or outcome.is_empty() or climate.is_empty() or slot.crisis.is_empty():
		return {}
	var modifiers := Crises.modifiers(Climate.modifiers(climate), slot.crisis.active)
	return Crises.effects(outcome["record"], modifiers, slot.town.fixture_inputs)


## Player view of the crises the last sealed month was resolved with.
func get_last_crisis_views() -> Array:
	var slot := _slot()
	if slot == null or slot.crisis.is_empty():
		return []
	return Crises.views(slot.crisis.active, slot.crisis.index)


## Exact output of job with workers instead of its planned value, every other
## choice as planned (the slider preview); -1 without a plan.
func preview_job_output(job: String, workers: int) -> int:
	var plan: PlanScript = _tx.peek_plan()
	var slot := _slot()
	if plan == null or slot == null:
		return -1
	var modifiers := CrisisKind.month_modifiers(slot)
	if modifiers.is_empty():
		return -1
	var values := plan.get_values()
	values[RulesScript.ASSIGN_PREFIX + job] = workers
	var structured := RulesScript.plan_from_choices(values, plan.get_project_ids())
	var opening := slot.town.to_opening()
	var shares := RulesScript.absent_shares(opening, structured,
		RulesScript.absent_count(slot.town.population[RulesScript.WORKING_GROUP], modifiers["absent_pct"]))
	var absent: int = shares[job] if not shares.is_empty() else 0
	var made := RulesScript.job_output(job, maxi(0, workers - absent), slot.town.fixture_inputs, modifiers)
	return made[0] if not made.is_empty() else -1


## Event values drawn in this attempt (Debug only).
func get_event_draws() -> int:
	var slot := _slot()
	return slot.events.get_draw_count() if slot != null else -1
