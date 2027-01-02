extends "res://persistence/p20_records_codec.gd"
## One canonical, checksummed version 21 file per generation of the P21
## Normal run records (user://towngame/p21/records). Each record is exactly a
## P20 record (the P19 record with the run's difficulty, base score and final
## score; P20RecordsCodec.p20_record_errors), so the score, LP and Ambition
## rules are P20's; only the version, kind and identity are P21's. P10-P20
## record files are never read here, and P21 records never there. Practice
## never writes a record.
const P21_VERSION := "21"
const P21_RECORDS_RUN_KIND := "p21_records"
const P21_RECORDS_RUN_ID := "p21-records"


func get_run_kind() -> String:
	return P21_RECORDS_RUN_KIND


func encode(state: Variant, _outcome: Dictionary, errors: Array[String]) -> String:
	if not state is Book or state.records.size() != state.generation:
		errors.append("Expected a records book with one record per generation.")
		return ""
	var data := {
		"format": EnvelopeScript.FORMAT, "envelope_version": P21_VERSION, "run_kind": P21_RECORDS_RUN_KIND, "run_id": P21_RECORDS_RUN_ID,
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
		return result.fail("Invalid P21 records file.")
	var d: Dictionary = json.data
	if not d.get("format") is String or d.format != EnvelopeScript.FORMAT:
		return result.fail("Invalid generation format.")
	if not d.get("envelope_version") is String or d.envelope_version != P21_VERSION or not d.get("run_kind") is String \
			or d.run_kind != P21_RECORDS_RUN_KIND:
		return result.fail("Unsupported generation version or kind.", true)
	if not d.has_all(KEYS) or d.size() != KEYS.size() or EnvelopeScript.seal_payload(d) != text:
		return result.fail("Invalid records keys, canonical form or checksum.")
	if not d.run_id is String or d.run_id != P21_RECORDS_RUN_ID:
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
	book.run_id = P21_RECORDS_RUN_ID
	book.generation = generation
	book.records = records
	result.state = book
	result.digest = d.payload_sha256
	return result
