class_name P10MonthController
extends "res://app/p9_month_controller.gd"
## One P10 slot: the P9 controller API (calendar, climate, politics, crises,
## policies) over a P10 slot transaction, plus the run, its exact score, the
## Chronicle of its sealed months, the contingent score estimate of the
## current plan and, for Normal, the persistent records of ended runs.
## Nothing here draws from a stream; only an actual Seal does, and only an
## actual Seal adds score.
##
## Slots live in user://towngame/p10/<normal|scoring>; the Normal records in
## user://towngame/p10/records. The P1-P4 directories and the P5-P9 roots are
## refused before any storage access; nothing is migrated, read or written
## there. The Score challenge never reads or writes the records.
##
## Runs. Closing, Back or choosing another settlement never ends a run. A new
## run starts only through start_new_run(): an active Normal run must be
## abandoned explicitly (abandon = true; it earns no record), an ended Normal
## run first saves its record (idempotent; the new run is refused while the
## record cannot be saved), and the Score challenge restarts freely.
const ChronicleSlot := preload("res://domain/p10_state.gd")
const Chronicle := preload("res://domain/p10_chronicle.gd")
const ChronicleKind := preload("res://app/p10_run_kind.gd")
const ChronicleCodec := preload("res://persistence/p10_generation_codec.gd")
const ChronicleTransaction := preload("res://app/p10_transaction.gd")
const RecordBook := preload("res://app/p10_record_book.gd")
const P10_ROOT := "user://towngame/p10"
const RECORDS_DIR := "records"

var _slot_key: String
var _root: String
var _kind: ChronicleKind
var _chronicle_tx: ChronicleTransaction
var _records: RecordBook
## none (no ended Normal run open), saved, or pending (could not be saved yet).
var _record_state := "none"
var _record_errors: Array[String] = []


func _init(key: String = "normal", root: String = P10_ROOT, io: StorageIOScript = null) -> void:
	_slot_key = key
	_scenario = ChronicleSlot.NESTED.get(key, key)
	_root = root.trim_suffix("/")
	_directory = _root + "/" + key
	_kind = ChronicleKind.new(_scenario)
	_kind.slot_key = key
	_chronicle_tx = ChronicleTransaction.new(StoreScript.new(_directory, io, ChronicleCodec.new(key)), _kind)
	_slot_tx = _chronicle_tx
	_tx = _slot_tx
	_records = RecordBook.new(_root + "/" + RECORDS_DIR, io)


## Directory of the Normal run records under root.
static func records_directory(root: String = P10_ROOT) -> String:
	return root.trim_suffix("/") + "/" + RECORDS_DIR


func open() -> bool:
	var path := _normalized(_directory)
	var overlaps := false
	for other in [DEFAULT_DIRECTORY, P5ControllerScript.ROOT, P6ControllerScript.ROOT, P7_ROOT, P8_ROOT, P9_ROOT]:
		var taken := _normalized(other)
		for mine in [path, _normalized(_root)]:
			if mine == taken or mine.begins_with(taken + "/") or taken.begins_with(mine + "/"):
				overlaps = true
	if not ChronicleSlot.NESTED.has(_slot_key) or overlaps or not is_allowed_directory(_directory) \
			or not _directory.begins_with("user://") or _directory != _directory.simplify_path():
		_tx.fail_closed("Invalid scenario or save directory.")
		return false
	_record_state = "none"
	_record_errors.clear()
	if _slot_key == "normal":
		# A new Normal slot continues the run numbers of the records, so run ids
		# stay unique even if the slot itself was lost.
		if not _records.reload():
			_tx.fail_closed("The Normal run records cannot be read: " + "; ".join(PackedStringArray(_records.get_errors())))
			return false
		_kind.first_serial = _records.next_serial()
	var opened := _tx.open()
	if opened:
		_sync_record()
	return opened


func get_slot_key() -> String:
	return _slot_key


func _chronicle_slot() -> ChronicleSlot:
	return _tx.get_baseline() as ChronicleSlot


## Nested P9 objective with the P10 run status (active, overthrown and, for
## the Score challenge, complete or failed).
func get_objective() -> Dictionary:
	var slot := _chronicle_slot()
	if slot == null:
		return {}
	var objective := slot.objective.duplicate(true)
	objective.status = slot.status
	return objective


## The open run: {serial, name, started, status, total, months}; {} before open.
func get_run() -> Dictionary:
	var slot := _chronicle_slot()
	if slot == null:
		return {}
	return {"months": slot.sealed_months(), "name": slot.run_name(), "serial": slot.serial, "started": slot.started,
		"status": slot.status, "total": slot.total}


## Exact score of the open run (only sealed months count); -1 before open.
func get_score() -> int:
	var slot := _chronicle_slot()
	return slot.total if slot != null else -1


## Chronicle rows of the open run in order (copies); [] at an opening.
func get_chronicle() -> Array:
	var slot := _chronicle_slot()
	return slot.chronicle.duplicate(true) if slot != null else []


func get_folded() -> Dictionary:
	var slot := _chronicle_slot()
	return slot.folded.duplicate(true) if slot != null else Chronicle.empty_folded()


## Chronicle row of the last sealed month; {} at an opening.
func get_last_row() -> Dictionary:
	var slot := _chronicle_slot()
	return (slot.chronicle.back() as Dictionary).duplicate(true) if slot != null and not slot.chronicle.is_empty() else {}


## Summary of the open run (P10Chronicle.summary).
func get_run_summary() -> Dictionary:
	var slot := _chronicle_slot()
	return Chronicle.summary(slot.chronicle, slot.folded) if slot != null else {}


## Points the current plan earns if its Seal survives (P10Chronicle.estimate
## of the exact forecast); {} without a valid forecast or at an end. It is
## never added to the score before an actual Seal.
func get_score_estimate() -> Dictionary:
	var forecast := get_forecast()
	var slot := _chronicle_slot()
	if forecast == null or not forecast.is_ok() or slot == null or is_terminal():
		return {}
	return Chronicle.estimate(forecast.get_record(), slot.town.fixture_inputs, slot.month_index())


## Score challenge progress {target, min_survived, window, sealed, survived,
## total, status}; {} for Normal.
func get_challenge() -> Dictionary:
	var slot := _chronicle_slot()
	if slot == null or _slot_key != "scoring":
		return {}
	var summary := Chronicle.summary(slot.chronicle, slot.folded)
	return {"min_survived": Chronicle.CHALLENGE_MIN_SURVIVED, "sealed": summary.months, "status": slot.status,
		"survived": summary.survived, "target": Chronicle.CHALLENGE_TARGET, "total": slot.total, "window": Chronicle.CHALLENGE_WINDOW}


# --- Records ----------------------------------------------------------------------

## Records of ended Normal runs (read at open; [] for the Score challenge).
func get_records() -> Array:
	return _records.get_records() if _slot_key == "normal" else []


func get_best_record() -> Dictionary:
	return _records.best() if _slot_key == "normal" else {}


## Record of the open run: none, saved or pending.
func get_record_state() -> String:
	return _record_state


func get_record_errors() -> Array[String]:
	return _record_errors.duplicate()


## Saves the record of an ended Normal run again (idempotent).
func retry_record() -> bool:
	_sync_record()
	return _record_state == "saved"


func _sync_record() -> void:
	_record_errors.clear()
	var slot := _chronicle_slot()
	if slot == null or _slot_key != "normal" or slot.status != "overthrown" or get_phase() != Phase.READY:
		_record_state = "none"
		return
	var result := _records.append(RecordBook.record_of(slot))
	if result == RecordBook.Append.ADDED or result == RecordBook.Append.ALREADY:
		_record_state = "saved"
	else:
		_record_state = "pending"
		_record_errors = _records.get_errors()


# --- Commit and runs -----------------------------------------------------------------

func seal(expected_token: int) -> bool:
	var sealed := super.seal(expected_token)
	if sealed:
		_sync_record()
	return sealed


func retry_save() -> bool:
	var saved := super.retry_save()
	if saved:
		_sync_record()
	return saved


func reconcile() -> bool:
	var exposed := super.reconcile()
	if exposed:
		_sync_record()
	return exposed


## The generic restart never abandons an active Normal run.
func restart_confirmed(expected_token: int) -> bool:
	return start_new_run(expected_token, false)


## Starts the next run of this slot in its next generation (see the header).
func start_new_run(expected_token: int, abandon: bool = false) -> bool:
	var slot := _chronicle_slot()
	if slot == null or get_phase() != Phase.READY or is_busy():
		return false
	if _slot_key == "normal":
		if slot.is_finished():
			_sync_record()
			if _record_state != "saved":
				var reasons: Array[String] = ["The record of this run is not saved yet; retry before starting a new run."]
				reasons.append_array(_record_errors)
				_chronicle_tx.refuse(reasons)
				return false
		elif not abandon:
			var reasons: Array[String] = ["An active run can only be left by confirming that it is abandoned."]
			_chronicle_tx.refuse(reasons)
			return false
	var started := _chronicle_tx.begin_run(expected_token)
	if started:
		_record_state = "none"
		_record_errors.clear()
	return started
