class_name P5MonthController
extends "res://app/p4_month_controller.gd"

const Slot := preload("res://domain/p5_state.gd")
const SlotKind := preload("res://app/p5_run_kind.gd")
const SlotCodec := preload("res://persistence/p5_generation_codec.gd")
const SlotTransaction := preload("res://app/p5_transaction.gd")
const ROOT := "user://towngame/p5"
var _scenario: String
var _slot_tx: SlotTransaction


func _init(key: String = "normal", root: String = ROOT, io: StorageIOScript = null) -> void:
	_scenario = key
	_directory = root.trim_suffix("/") + "/" + key
	_slot_tx = SlotTransaction.new(StoreScript.new(_directory, io, SlotCodec.new(key)), SlotKind.new(key))
	_tx = _slot_tx


func open() -> bool:
	var path := _normalized(_directory)
	var legacy := _normalized(DEFAULT_DIRECTORY)
	if not Slot.TITLES.has(_scenario) or not is_allowed_directory(_directory) \
			or path == legacy or path.begins_with(legacy + "/") or legacy.begins_with(path + "/") \
			or not _directory.begins_with("user://") or _directory != _directory.simplify_path():
		_tx.fail_closed("Invalid scenario or save directory.")
		return false
	return _tx.open()


func get_scenario() -> String:
	return _scenario


func get_baseline() -> StateScript:
	var slot: Slot = _tx.get_baseline()
	return slot.town if slot != null else null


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
