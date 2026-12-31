extends "res://persistence/p19_records_codec.gd"
## One canonical, checksummed version 20 file per generation of the P20
## Normal run records (user://towngame/p20/records): the P19 record (P10
## shape, P12 score rule set, the run's Ambition) plus the run's difficulty:
## {difficulty (normal|hard), base_score (the Chronicle total), score =
## DifficultyRules.final_score(difficulty, base_score)}. The P18/P19 checks
## (score bounds, best month) apply to the base score. P10-P19 record files
## are never read here, and P20 records never there. The practice challenge
## never writes a record.
const DifficultyRules := preload("res://domain/p20_difficulty.gd")
const P20_VERSION := "20"
const P20_RECORDS_RUN_KIND := "p20_records"
const P20_RECORDS_RUN_ID := "p20-records"
const DIFFICULTY_KEYS := ["base_score", "difficulty"]


static func p20_record_schema() -> Dictionary:
	var schema := p19_record_schema()
	schema["base_score"] = "nat"
	schema["difficulty"] = "id"
	return schema


static func p20_records_schema() -> Array:
	return [p20_record_schema(), MAX_RECORDS]


## The P19 part of a P20 record: the difficulty keys removed and the score
## at its base (the P19 checks see the Chronicle total).
static func p19_part(record: Dictionary) -> Dictionary:
	var out := record.duplicate(true)
	out["score"] = out.get("base_score", 0)
	for key in DIFFICULTY_KEYS:
		out.erase(key)
	return out


## Problems of one P20 record (empty = consistent).
static func p20_record_errors(record: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	if typeof(Wire.to_wire(record, p20_record_schema(), "record", errors)) == TYPE_NIL:
		return errors
	if not DifficultyRules.is_level(record.difficulty):
		errors.append("record: unknown difficulty")
		return errors
	if record.score != DifficultyRules.final_score(record.difficulty, record.base_score):
		errors.append("record: the score is not the base score at its difficulty")
		return errors
	errors.append_array(p19_record_errors(p19_part(record)))
	return errors


func get_run_kind() -> String:
	return P20_RECORDS_RUN_KIND


func encode(state: Variant, _outcome: Dictionary, errors: Array[String]) -> String:
	if not state is Book or state.records.size() != state.generation:
		errors.append("Expected a records book with one record per generation.")
		return ""
	var data := {
		"format": EnvelopeScript.FORMAT, "envelope_version": P20_VERSION, "run_kind": P20_RECORDS_RUN_KIND, "run_id": P20_RECORDS_RUN_ID,
		"generation": str(state.generation), "records": Wire.to_wire(state.records, p20_records_schema(), "records", errors),
	}
	if not errors.is_empty():
		return ""
	var text := EnvelopeScript.seal_payload(data)
	var check: Variant = decode(text)
	if not check.is_valid():
		errors.append_array(check.get_errors())
		return ""
	return text


func decode(text: String) -> Variant:
	var result := Envelope.new()
	result.text = text
	var json := JSON.new()
	if text.length() > EnvelopeScript.MAX_FILE_BYTES or json.parse(text) != OK or not json.data is Dictionary:
		return result.fail("Invalid P20 records file.")
	var d: Dictionary = json.data
	if not d.get("format") is String or d.format != EnvelopeScript.FORMAT:
		return result.fail("Invalid generation format.")
	if not d.get("envelope_version") is String or d.envelope_version != P20_VERSION or not d.get("run_kind") is String \
			or d.run_kind != P20_RECORDS_RUN_KIND:
		return result.fail("Unsupported generation version or kind.", true)
	if not d.has_all(KEYS) or d.size() != KEYS.size() or EnvelopeScript.seal_payload(d) != text:
		return result.fail("Invalid records keys, canonical form or checksum.")
	if not d.run_id is String or d.run_id != P20_RECORDS_RUN_ID:
		return result.fail("Records identity mismatch.")
	var generation: Variant = Wire.from_wire(d.generation, "nat", "generation", result.errors)
	var records: Variant = Wire.from_wire(d.records, p20_records_schema(), "records", result.errors)
	if typeof(generation) == TYPE_NIL or typeof(records) == TYPE_NIL or (records as Array).size() != generation:
		return result.fail("Invalid records generation or list.")
	var ids := {}
	var serial := 0
	for record in records:
		var problems := p20_record_errors(record)
		if not problems.is_empty():
			return result.fail(problems[0])
		if ids.has(record.id) or record.serial <= serial:
			return result.fail("Records are duplicated or out of order.")
		ids[record.id] = true
		serial = record.serial
	var book := Book.new()
	book.run_id = P20_RECORDS_RUN_ID
	book.generation = generation
	book.records = records
	result.state = book
	result.digest = d.payload_sha256
	return result
