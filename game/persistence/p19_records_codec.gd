extends "res://persistence/p18_records_codec.gd"
## One canonical, checksummed version 19 file per generation of the P19
## Normal run records (user://towngame/p19/records): the P18 record (P10
## shape, P12 score rule set, final generation at least one per sealed month
## later) plus the run's Ambition: {ambition (family or "none"),
## ambition_tier, ambition_complete, ambition_month (the town month whose
## Seal completed it, 0 when not complete)}. An Ambition adds no score. P10-P18
## record files are never read here, and P19 records never there. The
## Ambition Trial practice challenge never writes a record.
const Ambitions := preload("res://domain/p19_ambitions.gd")
const P19_VERSION := "19"
const P19_RECORDS_RUN_KIND := "p19_records"
const P19_RECORDS_RUN_ID := "p19-records"
const AMBITION_KEYS := ["ambition", "ambition_complete", "ambition_month", "ambition_tier"]


static func p19_record_schema() -> Dictionary:
	var schema := record_schema()
	schema["ambition"] = "id"
	schema["ambition_complete"] = "bool"
	schema["ambition_month"] = "nat"
	schema["ambition_tier"] = "nat"
	return schema


static func p19_records_schema() -> Array:
	return [p19_record_schema(), MAX_RECORDS]


## The P18 part of a P19 record (the ambition keys removed).
static func p18_part(record: Dictionary) -> Dictionary:
	var out := record.duplicate(true)
	for key in AMBITION_KEYS:
		out.erase(key)
	return out


## Problems of one P19 record (empty = consistent).
static func p19_record_errors(record: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	if typeof(Wire.to_wire(record, p19_record_schema(), "record", errors)) == TYPE_NIL:
		return errors
	errors.append_array(p18_record_errors(p18_part(record)))
	if errors.is_empty():
		errors.append_array(Ambitions.record_field_errors(record))
	return errors


func get_run_kind() -> String:
	return P19_RECORDS_RUN_KIND


func encode(state: Variant, _outcome: Dictionary, errors: Array[String]) -> String:
	if not state is Book or state.records.size() != state.generation:
		errors.append("Expected a records book with one record per generation.")
		return ""
	var data := {
		"format": EnvelopeScript.FORMAT, "envelope_version": P19_VERSION, "run_kind": P19_RECORDS_RUN_KIND, "run_id": P19_RECORDS_RUN_ID,
		"generation": str(state.generation), "records": Wire.to_wire(state.records, p19_records_schema(), "records", errors),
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
		return result.fail("Invalid P19 records file.")
	var d: Dictionary = json.data
	if not d.get("format") is String or d.format != EnvelopeScript.FORMAT:
		return result.fail("Invalid generation format.")
	if not d.get("envelope_version") is String or d.envelope_version != P19_VERSION or not d.get("run_kind") is String \
			or d.run_kind != P19_RECORDS_RUN_KIND:
		return result.fail("Unsupported generation version or kind.", true)
	if not d.has_all(KEYS) or d.size() != KEYS.size() or EnvelopeScript.seal_payload(d) != text:
		return result.fail("Invalid records keys, canonical form or checksum.")
	if not d.run_id is String or d.run_id != P19_RECORDS_RUN_ID:
		return result.fail("Records identity mismatch.")
	var generation: Variant = Wire.from_wire(d.generation, "nat", "generation", result.errors)
	var records: Variant = Wire.from_wire(d.records, p19_records_schema(), "records", result.errors)
	if typeof(generation) == TYPE_NIL or typeof(records) == TYPE_NIL or (records as Array).size() != generation:
		return result.fail("Invalid records generation or list.")
	var ids := {}
	var serial := 0
	for record in records:
		var problems := p19_record_errors(record)
		if not problems.is_empty():
			return result.fail(problems[0])
		if ids.has(record.id) or record.serial <= serial:
			return result.fail("Records are duplicated or out of order.")
		ids[record.id] = true
		serial = record.serial
	var book := Book.new()
	book.run_id = P19_RECORDS_RUN_ID
	book.generation = generation
	book.records = records
	result.state = book
	result.digest = d.payload_sha256
	return result
