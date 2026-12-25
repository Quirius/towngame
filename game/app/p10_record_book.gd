class_name P10RecordBook
extends RefCounted
## Persistent records of ended Normal runs, in their own generation store
## (user://towngame/p10/records, P10RecordsCodec). A record is earned only by
## an actual overthrow of a Normal run, at most once per run: append() is
## idempotent for the same run and refuses a different record with an id
## that already exists. Every append writes a new immutable generation that
## extends the previous list exactly, through the same atomic write protocol
## as a Seal; an uncertain write is settled by reading storage again, so
## retrying after any failure can never duplicate a record. The Score
## challenge and abandoned runs never write here.
##
## This is the stable input for P11 (Legacy): each record carries its id,
## run number, rule set, reason, final score, months sealed and survived,
## dates, peaks, development and event counts (P10RecordsCodec.record_schema()).
const StoreScript := preload("res://persistence/generation_store.gd")
const StorageIOScript := preload("res://persistence/storage_io.gd")
const WriteResultScript := preload("res://persistence/write_result.gd")
const RecoveryResultScript := preload("res://persistence/recovery_result.gd")
const RecordsCodec := preload("res://persistence/p10_records_codec.gd")
const Chronicle := preload("res://domain/p10_chronicle.gd")
const Wire := preload("res://domain/p4_wire.gd")

enum Append { ADDED, ALREADY, CONFLICT, FAILED }

var _store: StoreScript
var _book: Variant = null
var _errors: Array[String] = []
var _loaded := false


func _init(directory: String, io: StorageIOScript = null) -> void:
	_store = StoreScript.new(directory, io, RecordsCodec.new())


func get_directory() -> String:
	return _store.get_directory()


## Reads the latest valid records generation (an empty book when there is none).
func reload() -> bool:
	_errors.clear()
	_book = null
	_loaded = false
	var recovery := _store.recover()
	if recovery.status == RecoveryResultScript.Status.FAILED:
		_errors.append_array(recovery.errors)
		return false
	_book = recovery.envelope.get_state() if recovery.status == RecoveryResultScript.Status.LOADED else RecordsCodec.new_book()
	_loaded = true
	return true


func is_loaded() -> bool:
	return _loaded


func get_errors() -> Array[String]:
	return _errors.duplicate()


## Records in the order they were earned (copies); [] when not loaded.
func get_records() -> Array:
	return _book.records.duplicate(true) if _book != null else []


func find(id: String) -> Dictionary:
	if _book == null:
		return {}
	for record in _book.records:
		if record.id == id:
			return record.duplicate(true)
	return {}


func best() -> Dictionary:
	var top := {}
	for record in get_records():
		if top.is_empty() or record.score > top.score:
			top = record
	return top


## The next unused Normal run number (1 for an empty book).
func next_serial() -> int:
	var serial := 0
	for record in get_records():
		serial = maxi(serial, record.serial)
	return serial + 1


## Adds record unless the same run is already recorded. ADDED and ALREADY
## mean the record is saved; CONFLICT and FAILED mean it is not.
func append(record: Dictionary) -> int:
	if not reload():
		return Append.FAILED
	var problems := RecordsCodec.record_errors(record)
	if not problems.is_empty():
		_errors.append_array(problems)
		return Append.CONFLICT
	var saved := find(record.id)
	if not saved.is_empty():
		if _canon(saved) == _canon(record):
			return Append.ALREADY
		_errors.append("A different record with id %s already exists." % record.id)
		return Append.CONFLICT
	if _book.records.size() >= RecordsCodec.MAX_RECORDS:
		_errors.append("The record book is full.")
		return Append.FAILED
	var next: Variant = _book.duplicate_state()
	next.generation += 1
	next.records.append(record.duplicate(true))
	var write := _store.write_generation(next, {})
	if write.status == WriteResultScript.Status.COMMITTED:
		_book = next
		return Append.ADDED
	_errors.append_array(write.errors)
	# An uncertain or failed write: storage decides; the next append retries.
	var errors := _errors.duplicate()
	if reload() and not find(record.id).is_empty():
		return Append.ADDED if _canon(find(record.id)) == _canon(record) else Append.CONFLICT
	_errors.append_array(errors)
	return Append.FAILED


static func _canon(record: Dictionary) -> String:
	return Wire.canonical_text(record, RecordsCodec.record_schema())


## The immutable final record of an ended Normal run (state: its terminal
## P10 slot); {} for any other run.
static func record_of(state: Variant) -> Dictionary:
	if state == null or state.slot_key != "normal" or state.status != "overthrown":
		return {}
	var s := Chronicle.summary(state.chronicle, state.folded)
	return {
		"best_index": s.best_index, "best_points": s.best_points, "completed": s.completed, "crises": s.crises,
		"end_index": s.last_index, "final_generation": state.generation, "final_population": s.final_population,
		"id": state.run_name(), "months": s.months, "peak_development": s.peak_development, "peak_population": s.peak_population,
		"policy_changes": s.policy_changes, "reason": "overthrown", "rules": Chronicle.RULES_ID, "score": state.total,
		"serial": state.serial, "shortage_months": s.shortage_months, "slot": "normal", "start_index": s.first_index,
		"started_generation": state.started, "survived": s.survived,
	}
