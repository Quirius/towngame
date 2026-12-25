extends "res://persistence/generation_codec.gd"
## One canonical, checksummed version 10 file per generation of the Normal run
## records (user://towngame/p10/records). Generation n holds exactly n final
## run records in the order they were earned; each record is the immutable
## summary of one Normal run that ended in an actual overthrow
## (P10RecordBook.record_schema()). Ids are unique, run numbers increase, and
## every record must be internally consistent. Abandoned runs and the Score
## challenge never appear here. Files of any other version or kind are
## unsupported (never read, migrated or replaced).
const Wire := preload("res://domain/p4_wire.gd")
const Chronicle := preload("res://domain/p10_chronicle.gd")
const VERSION := "10"
const RECORDS_RUN_KIND := "p10_records"
const RECORDS_RUN_ID := "p10-records"
const MAX_RECORDS := 1000
const KEYS := ["format", "envelope_version", "run_kind", "run_id", "generation", "records", "payload_sha256"]


## In-memory value of one records generation.
class Book:
	var run_id: String = "p10-records"
	var generation: int = 0
	var records: Array = []

	func duplicate_state() -> Book:
		var copy := Book.new()
		copy.generation = generation
		copy.records = records.duplicate(true)
		return copy


class Envelope:
	var state: Book
	var errors: Array[String] = []
	var unsupported := false
	var digest := ""
	var text := ""

	func fail(reason: String, incompatible: bool = false) -> Envelope:
		errors.append(reason)
		unsupported = incompatible
		state = null
		return self

	func is_valid() -> bool:
		return state != null

	func is_unsupported() -> bool:
		return unsupported

	func get_state() -> Book:
		return state.duplicate_state() if state != null else null

	func get_outcome() -> Dictionary:
		return {}

	func get_digest() -> String:
		return digest

	func get_errors() -> Array[String]:
		return errors.duplicate()

	func get_text() -> String:
		return text


## Immutable summary of one ended Normal run (the stable P11 input).
static func record_schema() -> Dictionary:
	return {
		"best_index": "nat", "best_points": "nat", "completed": "nat", "crises": "nat", "end_index": "nat",
		"final_generation": "nat", "final_population": "nat", "id": "id", "months": "nat", "peak_development": "nat",
		"peak_population": "nat", "policy_changes": "nat", "reason": "id", "rules": "id", "score": "nat", "serial": "nat",
		"shortage_months": "nat", "slot": "id", "start_index": "nat", "started_generation": "nat", "survived": "nat",
	}


static func records_schema() -> Array:
	return [record_schema(), MAX_RECORDS]


static func new_book() -> Book:
	return Book.new()


## Problems of one record (empty = consistent).
static func record_errors(record: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	if typeof(Wire.to_wire(record, record_schema(), "record", errors)) == TYPE_NIL:
		return errors
	if record.slot != "normal" or record.reason != "overthrown" or record.rules != Chronicle.RULES_ID \
			or record.id != "normal_run_%06d" % record.serial or record.serial < 1:
		errors.append("record: wrong slot, reason, rules or id")
	elif record.months < 1 or record.survived != record.months - 1 or record.end_index != record.start_index + record.months - 1 \
			or record.final_generation != record.started_generation + record.months:
		errors.append("record: months, dates or generations do not fit")
	elif record.score > Chronicle.TOTAL_MAX or record.best_points > record.score or record.shortage_months > record.months \
			or record.best_index < record.start_index or record.best_index > record.end_index:
		errors.append("record: score values out of range")
	return errors


func get_run_kind() -> String:
	return RECORDS_RUN_KIND


func encode(state: Variant, _outcome: Dictionary, errors: Array[String]) -> String:
	if not state is Book or state.records.size() != state.generation:
		errors.append("Expected a records book with one record per generation.")
		return ""
	var data := {
		"format": EnvelopeScript.FORMAT, "envelope_version": VERSION, "run_kind": RECORDS_RUN_KIND, "run_id": RECORDS_RUN_ID,
		"generation": str(state.generation), "records": Wire.to_wire(state.records, records_schema(), "records", errors),
	}
	if not errors.is_empty():
		return ""
	var text := EnvelopeScript.seal_payload(data)
	var check: Envelope = decode(text)
	if not check.is_valid():
		errors.append_array(check.errors)
		return ""
	return text


func decode(text: String) -> Variant:
	var result := Envelope.new()
	result.text = text
	var json := JSON.new()
	if text.length() > EnvelopeScript.MAX_FILE_BYTES or json.parse(text) != OK or not json.data is Dictionary:
		return result.fail("Invalid P10 records file.")
	var d: Dictionary = json.data
	if not d.get("format") is String or d.format != EnvelopeScript.FORMAT:
		return result.fail("Invalid generation format.")
	if not d.get("envelope_version") is String or d.envelope_version != VERSION or not d.get("run_kind") is String or d.run_kind != RECORDS_RUN_KIND:
		return result.fail("Unsupported generation version or kind.", true)
	if not d.has_all(KEYS) or d.size() != KEYS.size() or EnvelopeScript.seal_payload(d) != text:
		return result.fail("Invalid records keys, canonical form or checksum.")
	if not d.run_id is String or d.run_id != RECORDS_RUN_ID:
		return result.fail("Records identity mismatch.")
	var generation: Variant = Wire.from_wire(d.generation, "nat", "generation", result.errors)
	var records: Variant = Wire.from_wire(d.records, records_schema(), "records", result.errors)
	if generation == null or records == null or (records as Array).size() != generation:
		return result.fail("Invalid records generation or list.")
	var ids := {}
	var serial := 0
	for record in records:
		var problems := record_errors(record)
		if not problems.is_empty():
			return result.fail(problems[0])
		if ids.has(record.id) or record.serial <= serial:
			return result.fail("Records are duplicated or out of order.")
		ids[record.id] = true
		serial = record.serial
	var book := Book.new()
	book.generation = generation
	book.records = records
	result.state = book
	result.digest = d.payload_sha256
	return result
