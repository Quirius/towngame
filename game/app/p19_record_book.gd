extends "res://app/p18_record_book.gd"
## Persistent records of ended P19 Normal runs (user://towngame/p19/records,
## P19RecordsCodec): the P10 record book protocol (idempotent per run,
## immutable generations, uncertain writes settled by reading back) with the
## P18 record plus the run's Ambition (family, tier, completion and its
## month), derived from the terminal slot's canonical history. Only an actual
## overthrow of a P19 Normal run is recorded; the Ambition Trial and abandoned
## runs never are, so an abandoned run forfeits its Ambition reward and unlock.
const P19Codec := preload("res://persistence/p19_records_codec.gd")
const Ambitions := preload("res://domain/p19_ambitions.gd")
const Legacy := preload("res://domain/p11_legacy.gd")


func _init(directory: String, io: StorageIOScript = null) -> void:
	super(directory, io)
	_store = StoreScript.new(directory, io, P19Codec.new())


func reload() -> bool:
	_errors.clear()
	_book = null
	_loaded = false
	var recovery := _store.recover()
	if recovery.status == RecoveryResultScript.Status.FAILED:
		_errors.append_array(recovery.errors)
		return false
	_book = recovery.envelope.get_state() if recovery.status == RecoveryResultScript.Status.LOADED else P19Codec.new_book()
	_loaded = true
	return true


func append(record: Dictionary) -> int:
	if not reload():
		return Append.FAILED
	var problems := P19Codec.p19_record_errors(record)
	if not problems.is_empty():
		_errors.append_array(problems)
		return Append.CONFLICT
	var saved := find(record.id)
	if not saved.is_empty():
		if p19_canon(saved) == p19_canon(record):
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
		return Append.ADDED if p19_canon(find(record.id)) == p19_canon(record) else Append.CONFLICT
	_errors.append_array(errors)
	return Append.FAILED


static func p19_canon(record: Dictionary) -> String:
	return Wire.canonical_text(record, P19Codec.p19_record_schema())


## The immutable final record of an ended P19 Normal run (the P18 record and
## the Ambition of its derived progress); {} otherwise.
static func record_of_p19(state: Variant) -> Dictionary:
	if state == null or not state.has_method("ambition_progress"):
		return {}
	var record := record_of_p18(state)
	if record.is_empty():
		return {}
	record.merge(Ambitions.record_fields(state.ambition, state.ambition_progress()), true)
	return record


## The award a record earns ({lp, ambition, ambition_tier, ambition_lp}).
static func award_of(record: Dictionary) -> Dictionary:
	var fields := Ambitions.award_fields(record)
	fields["lp"] = Legacy.award_lp(int(record.get("score", 0))) + int(fields["ambition_lp"])
	return fields
