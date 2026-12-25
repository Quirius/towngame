extends "res://persistence/generation_codec.gd"
## One canonical, checksummed version 10 file per P10 slot generation. It
## nests the slot's complete P9 version 9 content ("p9", exactly the object
## the P9 codec writes) and adds the run (number and opening generation), its
## status, its exact score total and its Chronicle (rows and folded months),
## all in one atomic file.
##
## Decoding first validates the nested P9 content with the unchanged P9
## codec of the nested settlement, which recomputes the whole last month, its
## political roll, crisis generation and policy record from the fixed
## opening. Then:
##   * the run must fit the slot generation, and the number of Chronicle
##     months must equal the months the nested settlement has sealed;
##   * the last row must be exactly P10Chronicle.row() of the nested month;
##   * every row must recompute its own score, follow the previous one (date,
##     generation, residents, stores, running total) and start from the
##     opening; only the last row may be an overthrow;
##   * the total and the status must follow from the rows, and the nested
##     P9 objective must agree with the status.
## A tampered, relabelled, reordered or inconsistent file fails; files of any
## other version or kind are unsupported (never read, migrated or replaced).
const ChronicleSlot := preload("res://domain/p10_state.gd")
const Chronicle := preload("res://domain/p10_chronicle.gd")
const Wire := preload("res://domain/p4_wire.gd")
const PolicyCodec := preload("res://persistence/p9_generation_codec.gd")
const VERSION := "10"
const CHRONICLE_RUN_KIND := "p10_chronicle"
const KEYS := ["format", "envelope_version", "run_kind", "scenario", "generation", "run", "status", "total", "folded",
	"chronicle", "p9", "payload_sha256"]
const RUN_SCHEMA := {"serial": "nat", "started": "nat"}

var _key: String
var _nested: PolicyCodec
## P11 hooks, neutral by default (P10 files decode exactly as before): passed
## to the nested P9 codec (see P9 codec start_food and extra_modifiers), and
## start_food is also part of the run's opening facts.
var start_food: int = 0
var extra_modifiers: Dictionary = {}


class Envelope:
	var state: ChronicleSlot
	var outcome: Dictionary = {}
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

	func get_state() -> ChronicleSlot:
		return state.duplicate_state() as ChronicleSlot if state != null else null

	func get_outcome() -> Dictionary:
		return outcome.duplicate(true)

	func get_digest() -> String:
		return digest

	func get_errors() -> Array[String]:
		return errors.duplicate()

	func get_text() -> String:
		return text


func _init(key: String) -> void:
	_key = key
	_nested = PolicyCodec.new(ChronicleSlot.NESTED.get(key, ""))


func get_run_kind() -> String:
	return CHRONICLE_RUN_KIND


func encode(state: Variant, outcome: Dictionary, errors: Array[String]) -> String:
	if not state is ChronicleSlot or state.slot_key != _key or not ChronicleSlot.NESTED.has(_key):
		errors.append("Expected a matching P10 slot.")
		return ""
	_nested.start_food = start_food
	_nested.extra_modifiers = extra_modifiers
	var nested_text := _nested.encode(state, outcome, errors)
	if nested_text.is_empty():
		return ""
	var json := JSON.new()
	if json.parse(nested_text) != OK or not json.data is Dictionary:
		errors.append("Nested P9 content is not an object.")
		return ""
	var data := {
		"format": EnvelopeScript.FORMAT, "envelope_version": VERSION, "run_kind": CHRONICLE_RUN_KIND, "scenario": _key,
		"generation": str(state.generation), "status": state.status, "p9": json.data,
		"run": Wire.to_wire({"serial": state.serial, "started": state.started}, RUN_SCHEMA, "run", errors),
		"total": Wire.to_wire(state.total, "nat", "total", errors),
		"folded": Wire.to_wire(state.folded, Chronicle.folded_schema(), "folded", errors),
		"chronicle": Wire.to_wire(state.chronicle, Chronicle.rows_schema(), "chronicle", errors),
	}
	if not errors.is_empty():
		return ""
	var text := EnvelopeScript.seal_payload(data)
	var check: Envelope = decode(text)
	if not check.is_valid():
		errors.append_array(check.errors)
		return ""
	if check.state.serial != state.serial or check.state.started != state.started or check.state.status != state.status \
			or check.state.total != state.total or _canon(check.state.folded) != _canon(state.folded) \
			or Chronicle.canonical(check.state.chronicle, Chronicle.rows_schema()) != Chronicle.canonical(state.chronicle, Chronicle.rows_schema()):
		errors.append("P10 round trip does not reproduce the slot.")
		return ""
	return text


func decode(text: String) -> Variant:
	var result := Envelope.new()
	result.text = text
	var json := JSON.new()
	if text.length() > EnvelopeScript.MAX_FILE_BYTES or json.parse(text) != OK or not json.data is Dictionary:
		return result.fail("Invalid P10 file.")
	var d: Dictionary = json.data
	if not d.get("format") is String or d.format != EnvelopeScript.FORMAT:
		return result.fail("Invalid generation format.")
	if not d.get("envelope_version") is String or d.envelope_version != VERSION or not d.get("run_kind") is String or d.run_kind != CHRONICLE_RUN_KIND:
		return result.fail("Unsupported generation version or kind.", true)
	if not ChronicleSlot.NESTED.has(_key) or not d.get("scenario") is String or d.scenario != _key:
		return result.fail("Wrong scenario for this slot.", true)
	if not d.has_all(KEYS) or d.size() != KEYS.size() or EnvelopeScript.seal_payload(d) != text:
		return result.fail("Invalid P10 keys, canonical form or checksum.")
	if not d.p9 is Dictionary:
		return result.fail("Missing nested P9 content.")
	# The unchanged P9 codec validates the whole nested settlement. A nested
	# file of any other version is invalid here, never a different save.
	_nested.start_food = start_food
	_nested.extra_modifiers = extra_modifiers
	var inner: Variant = _nested.decode(JSON.stringify(d.p9, "", true))
	if not inner.is_valid():
		return result.fail("Nested P9 content: " + inner.get_errors()[0])
	var nested: Variant = inner.get_state()
	var outcome: Dictionary = inner.get_outcome()
	var generation: Variant = Wire.from_wire(d.generation, "nat", "generation", result.errors)
	var run: Variant = Wire.from_wire(d.run, RUN_SCHEMA, "run", result.errors)
	var total: Variant = Wire.from_wire(d.total, "nat", "total", result.errors)
	var folded: Variant = Wire.from_wire(d.folded, Chronicle.folded_schema(), "folded", result.errors)
	var rows: Variant = Wire.from_wire(d.chronicle, Chronicle.rows_schema(), "chronicle", result.errors)
	if generation == null or run == null or total == null or folded == null or rows == null or not d.status is String:
		return result.fail("Invalid generation, run, total, folded months, status or chronicle.")
	if generation != nested.generation:
		return result.fail("Generation does not match the nested settlement.")
	if run.serial < 1 or run.serial > ChronicleSlot.SERIAL_MAX or run.started > generation:
		return result.fail("Invalid run.")
	if not (Chronicle.STATUSES[_key] as Array).has(d.status) or total > Chronicle.TOTAL_MAX:
		return result.fail("Status or total out of range.")
	var slot := ChronicleSlot.wrap(nested, _key, run.serial, run.started)
	var months: int = (rows as Array).size() + int(folded.months)
	var elapsed: int = nested.town.month - 1
	if months != elapsed or generation - run.started != elapsed:
		return result.fail("Chronicle months do not match the sealed months of this run.")
	var facts := slot.opening_facts()
	if start_food > 0:
		facts.stocks["food"] += start_food
	var problems := Chronicle.validate(rows, folded, facts)
	if not problems.is_empty():
		return result.fail(problems[0])
	if elapsed == 0:
		if total != 0 or d.status != "active" or not outcome.is_empty():
			return result.fail("Invalid run opening.")
	else:
		var previous_total: int = folded.points if (rows as Array).size() == 1 else int((rows as Array)[-2].total)
		var expected := Chronicle.row(nested, outcome, previous_total)
		if expected.is_empty() or Chronicle.canonical(expected, Chronicle.row_schema()) != Chronicle.canonical((rows as Array).back(), Chronicle.row_schema()):
			return result.fail("Last chronicle month does not match the sealed month.")
		if total != (rows as Array).back().total:
			return result.fail("Total does not match the chronicle.")
	var status := Chronicle.status_of(_key, rows, folded)
	if d.status != status:
		return result.fail("Status does not follow from the chronicle.")
	if (status == "overthrown") != (nested.objective.status == "overthrown"):
		return result.fail("Status does not match the nested settlement.")
	if status == "active" and nested.objective.status != "active":
		return result.fail("An active run inside an ended settlement.")
	slot.status = status
	slot.total = total
	slot.chronicle = rows
	slot.folded = folded
	result.state = slot
	result.outcome = outcome
	result.digest = d.payload_sha256
	return result


static func _canon(value: Variant) -> String:
	return JSON.stringify(value, "", true)
