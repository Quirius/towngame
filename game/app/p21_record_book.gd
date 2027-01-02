extends "res://app/p20_record_book.gd"
## Persistent records of ended P21 Normal runs (user://towngame/p21/records,
## P21RecordsCodec): exactly the P20 record book (P20 records: difficulty,
## base score, final score and Ambition, derived from the terminal slot by
## record_of_p20) over the P21 records files. Only an actual overthrow of a P21
## Normal run is recorded; practice and abandoned runs never are.
const P21Codec := preload("res://persistence/p21_records_codec.gd")


func _init(directory: String, io: StorageIOScript = null) -> void:
	super(directory, io)
	_store = StoreScript.new(directory, io, P21Codec.new())


func reload() -> bool:
	_errors.clear()
	_book = null
	_loaded = false
	var recovery := _store.recover()
	if recovery.status == RecoveryResultScript.Status.FAILED:
		_errors.append_array(recovery.errors)
		return false
	_book = recovery.envelope.get_state() if recovery.status == RecoveryResultScript.Status.LOADED else P21Codec.new_book()
	_loaded = true
	return true
