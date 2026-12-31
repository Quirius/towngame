extends "res://persistence/p10_records_codec.gd"
## One canonical, checksummed version 18 file per generation of the P18
## Normal run records (user://towngame/p18/records): the P10 record shape and
## book rules with the P12 score rule set (P18 scores exactly as P12-P16; no
## card, region or affinity adds score). P10-P16 record files are never read
## here, and P18 records never there. The Charter Year practice challenge
## never writes a record.
const ScoreRules := preload("res://domain/p12_score.gd")
const P18_VERSION := "18"
const P18_RECORDS_RUN_KIND := "p18_records"
const P18_RECORDS_RUN_ID := "p18-records"


## Problems of one P18 record (empty = consistent).
static func p18_record_errors(record: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	if typeof(Wire.to_wire(record, record_schema(), "record", errors)) == TYPE_NIL:
		return errors
	if record.slot != "normal" or record.reason != "overthrown" or record.rules != ScoreRules.RULES_ID \
			or record.id != "normal_run_%06d" % record.serial or record.serial < 1:
		errors.append("record: wrong slot, reason, rules or id")
	elif record.months < 1 or record.survived != record.months - 1 or record.end_index != record.start_index + record.months - 1 \
			or record.final_generation < record.started_generation + record.months:
		# A P18 generation also advances once per card commit, so the final
		# generation is at least (not exactly) one per sealed month later.
		errors.append("record: months, dates or generations do not fit")
	elif record.score > ScoreRules.max_total() or record.best_points > record.score or record.shortage_months > record.months \
			or record.best_index < record.start_index or record.best_index > record.end_index:
		errors.append("record: score values out of range")
	return errors


func get_run_kind() -> String:
	return P18_RECORDS_RUN_KIND


func encode(state: Variant, _outcome: Dictionary, errors: Array[String]) -> String:
	if not state is Book or state.records.size() != state.generation:
		errors.append("Expected a records book with one record per generation.")
		return ""
	var data := {
		"format": EnvelopeScript.FORMAT, "envelope_version": P18_VERSION, "run_kind": P18_RECORDS_RUN_KIND, "run_id": P18_RECORDS_RUN_ID,
		"generation": str(state.generation), "records": Wire.to_wire(state.records, records_schema(), "records", errors),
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
		return result.fail("Invalid P18 records file.")
	var d: Dictionary = json.data
	if not d.get("format") is String or d.format != EnvelopeScript.FORMAT:
		return result.fail("Invalid generation format.")
	if not d.get("envelope_version") is String or d.envelope_version != P18_VERSION or not d.get("run_kind") is String \
			or d.run_kind != P18_RECORDS_RUN_KIND:
		return result.fail("Unsupported generation version or kind.", true)
	if not d.has_all(KEYS) or d.size() != KEYS.size() or EnvelopeScript.seal_payload(d) != text:
		return result.fail("Invalid records keys, canonical form or checksum.")
	if not d.run_id is String or d.run_id != P18_RECORDS_RUN_ID:
		return result.fail("Records identity mismatch.")
	var generation: Variant = Wire.from_wire(d.generation, "nat", "generation", result.errors)
	var records: Variant = Wire.from_wire(d.records, records_schema(), "records", result.errors)
	if typeof(generation) == TYPE_NIL or typeof(records) == TYPE_NIL or (records as Array).size() != generation:
		return result.fail("Invalid records generation or list.")
	var ids := {}
	var serial := 0
	for record in records:
		var problems := p18_record_errors(record)
		if not problems.is_empty():
			return result.fail(problems[0])
		if ids.has(record.id) or record.serial <= serial:
			return result.fail("Records are duplicated or out of order.")
		ids[record.id] = true
		serial = record.serial
	var book := Book.new()
	book.run_id = P18_RECORDS_RUN_ID
	book.generation = generation
	book.records = records
	result.state = book
	result.digest = d.payload_sha256
	return result
