class_name P7MonthController
extends "res://app/p6_month_controller.gd"
## One P7 political slot: the P6 controller API (calendar, climate, objective,
## restart) over a P7 slot transaction, plus Unrest, Legitimacy, the exact
## political projection of the current plan and the political record of the
## last sealed month. The projection never draws from the political stream;
## only an actual Seal draws its single roll.
##
## Slots live in user://towngame/p7/<scenario>. The P1-P4 directories, the P5
## root and the P6 root are refused before any storage access; nothing is
## migrated, read or written there.
const PoliticalSlot := preload("res://domain/p7_state.gd")
const Politics := preload("res://domain/p7_politics.gd")
const PoliticalKind := preload("res://app/p7_run_kind.gd")
const PoliticalCodec := preload("res://persistence/p7_generation_codec.gd")
const PoliticalTransaction := preload("res://app/p7_transaction.gd")
const P6ControllerScript := preload("res://app/p6_month_controller.gd")
const P7_ROOT := "user://towngame/p7"


func _init(key: String = "normal", root: String = P7_ROOT, io: StorageIOScript = null) -> void:
	_scenario = key
	_directory = root.trim_suffix("/") + "/" + key
	_slot_tx = PoliticalTransaction.new(StoreScript.new(_directory, io, PoliticalCodec.new(key)), PoliticalKind.new(key))
	_tx = _slot_tx


func open() -> bool:
	var path := _normalized(_directory)
	var overlaps := false
	for other in [DEFAULT_DIRECTORY, P5ControllerScript.ROOT, P6ControllerScript.ROOT]:
		var taken := _normalized(other)
		if path == taken or path.begins_with(taken + "/") or taken.begins_with(path + "/"):
			overlaps = true
	if not PoliticalSlot.SLOTS.has(_scenario) or overlaps or not is_allowed_directory(_directory) \
			or not _directory.begins_with("user://") or _directory != _directory.simplify_path():
		_tx.fail_closed("Invalid scenario or save directory.")
		return false
	return _tx.open()


## Committed Unrest and Legitimacy {unrest, legitimacy}; {} before open.
func get_political() -> Dictionary:
	var slot: PoliticalSlot = _tx.get_baseline()
	return slot.political.duplicate() if slot != null else {}


## Exact political projection of the current plan (P7Politics.project: values
## after, pressure, reasons and risk); {} without a valid forecast or at an end.
func get_political_forecast() -> Dictionary:
	if is_terminal():
		return {}
	return PoliticalKind.project_politics(_tx.get_baseline(), get_forecast())


## Political record of the last sealed month (with its risk, roll and result);
## {} at an opening.
func get_last_politics() -> Dictionary:
	var slot: PoliticalSlot = _tx.get_baseline()
	return slot.politics.duplicate(true) if slot != null else {}


## Bounded political rolls drawn in this attempt (Debug only).
func get_political_draws() -> int:
	var slot: PoliticalSlot = _tx.get_baseline()
	return slot.rng.get_draw_count() if slot != null else -1
