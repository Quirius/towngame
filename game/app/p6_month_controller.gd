class_name P6MonthController
extends "res://app/p4_month_controller.gd"
## One P6 seasonal slot: the P4 controller API over a P6 slot transaction.
## The open month's date and exact weather are known before any plan exists
## and are identical in the forecast, the Seal and the saved generation.
## Slots live in user://towngame/p6/<scenario>. The P1-P4 directories and the
## P5 slot root are refused before any storage access; nothing is migrated.
const Slot := preload("res://domain/p6_state.gd")
const Climate := preload("res://domain/p6_climate.gd")
const SlotKind := preload("res://app/p6_run_kind.gd")
const SlotCodec := preload("res://persistence/p6_generation_codec.gd")
const SlotTransaction := preload("res://app/p6_transaction.gd")
const P5ControllerScript := preload("res://app/p5_month_controller.gd")
const ROOT := "user://towngame/p6"
var _scenario: String
var _slot_tx: SlotTransaction


func _init(key: String = "normal", root: String = ROOT, io: StorageIOScript = null) -> void:
	_scenario = key
	_directory = root.trim_suffix("/") + "/" + key
	_slot_tx = SlotTransaction.new(StoreScript.new(_directory, io, SlotCodec.new(key)), SlotKind.new(key))
	_tx = _slot_tx


func open() -> bool:
	var path := _normalized(_directory)
	var overlaps := false
	for other in [DEFAULT_DIRECTORY, P5ControllerScript.ROOT]:
		var taken := _normalized(other)
		if path == taken or path.begins_with(taken + "/") or taken.begins_with(path + "/"):
			overlaps = true
	if not Slot.TITLES.has(_scenario) or overlaps or not is_allowed_directory(_directory) \
			or not _directory.begins_with("user://") or _directory != _directory.simplify_path():
		_tx.fail_closed("Invalid scenario or save directory.")
		return false
	return _tx.open()


func get_scenario() -> String:
	return _scenario


func get_baseline() -> StateScript:
	var slot: Slot = _tx.get_baseline()
	return slot.town if slot != null else null


## Copy of the precommitted calendar; {} before open.
func get_calendar() -> Dictionary:
	var slot: Slot = _tx.get_baseline()
	return slot.calendar if slot != null else {}


## Exact climate of the open month (P6Climate.view); {} before open.
func get_climate() -> Dictionary:
	var slot: Slot = _tx.get_baseline()
	return slot.climate() if slot != null else {}


## Climate the last sealed month was resolved with; {} at an opening.
func get_last_climate() -> Dictionary:
	var slot: Slot = _tx.get_baseline()
	return slot.resolved_climate() if slot != null and not get_last_outcome().is_empty() else {}


func get_forecast() -> ForecastScript:
	return null if is_terminal() else super.get_forecast()


func get_objective() -> Dictionary:
	var slot: Slot = _tx.get_baseline()
	return slot.objective if slot != null else {}


func is_terminal() -> bool:
	return _slot_tx.is_terminal()


func restarting() -> bool:
	return _slot_tx.restarting()


func restart_confirmed(expected_token: int) -> bool:
	return _slot_tx.restart_confirmed(expected_token)
