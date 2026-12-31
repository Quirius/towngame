extends "res://app/p19_record_book.gd"
## Persistent records of ended P20 Normal runs (user://towngame/p20/records,
## P20RecordsCodec): the P10 record book protocol (idempotent per run,
## immutable generations, uncertain writes settled by reading back) with the
## P19 record (the run's Ambition) plus its difficulty, base score and final
## score, all derived from the terminal slot. Only an actual overthrow of a
## P20 Normal run is recorded; the practice trial and abandoned runs never
## are, so an abandoned run forfeits its score, reward and achievements.
const P20Codec := preload("res://persistence/p20_records_codec.gd")
const DifficultyRules := preload("res://domain/p20_difficulty.gd")


func _init(directory: String, io: StorageIOScript = null) -> void:
	super(directory, io)
	_store = StoreScript.new(directory, io, P20Codec.new())


func reload() -> bool:
	_errors.clear()
	_book = null
	_loaded = false
	var recovery := _store.recover()
	if recovery.status == RecoveryResultScript.Status.FAILED:
		_errors.append_array(recovery.errors)
		return false
	_book = recovery.envelope.get_state() if recovery.status == RecoveryResultScript.Status.LOADED else P20Codec.new_book()
	_loaded = true
	return true


func append(record: Dictionary) -> int:
	if not reload():
		return Append.FAILED
	var problems := P20Codec.p20_record_errors(record)
	if not problems.is_empty():
		_errors.append_array(problems)
		return Append.CONFLICT
	var saved := find(record.id)
	if not saved.is_empty():
		if p20_canon(saved) == p20_canon(record):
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
		return Append.ADDED if p20_canon(find(record.id)) == p20_canon(record) else Append.CONFLICT
	_errors.append_array(errors)
	return Append.FAILED


static func p20_canon(record: Dictionary) -> String:
	return Wire.canonical_text(record, P20Codec.p20_record_schema())


## The immutable final record of an ended P20 Normal run (the P19 record with
## its base score, difficulty and final score); {} otherwise.
static func record_of_p20(state: Variant) -> Dictionary:
	if state == null or not state.has_method("final_score"):
		return {}
	var record := record_of_p19(state)
	if record.is_empty():
		return {}
	record["base_score"] = state.total
	record["difficulty"] = state.applied_level()
	record["score"] = state.final_score()
	return record


## The award a record earns ({lp, ambition, ambition_tier, ambition_lp,
## difficulty, base_score, score}): floor(final score / 100) plus the fixed
## Ambition reward (never multiplied).
static func p20_award_of(record: Dictionary) -> Dictionary:
	var fields := award_of(record)
	fields["base_score"] = int(record.get("base_score", 0))
	fields["difficulty"] = str(record.get("difficulty", DifficultyRules.NORMAL))
	fields["score"] = int(record.get("score", 0))
	return fields
