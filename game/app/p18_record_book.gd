extends "res://app/p10_record_book.gd"
## Persistent records of ended P18 Normal runs (user://towngame/p18/records,
## P18RecordsCodec): the P10 record book protocol (idempotent per run,
## immutable generations, uncertain writes settled by reading back) with the
## P12 score rule set. Only an actual overthrow of a P18 Normal run is
## recorded; the Charter Year challenge and abandoned runs never are.
const P18Codec := preload("res://persistence/p18_records_codec.gd")
const ScoreRules := preload("res://domain/p12_score.gd")


func _init(directory: String, io: StorageIOScript = null) -> void:
	super(directory, io)
	_store = StoreScript.new(directory, io, P18Codec.new())


func reload() -> bool:
	_errors.clear()
	_book = null
	_loaded = false
	var recovery := _store.recover()
	if recovery.status == RecoveryResultScript.Status.FAILED:
		_errors.append_array(recovery.errors)
		return false
	_book = recovery.envelope.get_state() if recovery.status == RecoveryResultScript.Status.LOADED else P18Codec.new_book()
	_loaded = true
	return true


func append(record: Dictionary) -> int:
	if not reload():
		return Append.FAILED
	var problems := P18Codec.p18_record_errors(record)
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
	var errors := _errors.duplicate()
	if reload() and not find(record.id).is_empty():
		return Append.ADDED if _canon(find(record.id)) == _canon(record) else Append.CONFLICT
	_errors.append_array(errors)
	return Append.FAILED


## The immutable final record of an ended P18 Normal run; {} otherwise.
static func record_of_p18(state: Variant) -> Dictionary:
	if state == null or state.scenario != "normal" or state.status != "overthrown":
		return {}
	var record := record_of(state)
	if record.is_empty():
		return {}
	record["rules"] = ScoreRules.RULES_ID
	return record
