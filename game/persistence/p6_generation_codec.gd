extends "res://persistence/generation_codec.gd"
## One canonical, checksummed version 6 file per slot generation. The outer
## generation never rewinds; the nested town clock restarts only at the fixed
## opening. The file holds the town, the precommitted calendar, the revealed
## climate of the open month, the last outcome with the climate it was
## resolved with, and the objective before and after that Seal. Decoding
## recomputes the month with the P4 decoder and those exact modifiers, and
## recomputes every climate value from the calendar, so a saved generation is
## valid only if it is exactly what the rules produce.
const Slot := preload("res://domain/p6_state.gd")
const Climate := preload("res://domain/p6_climate.gd")
const Wire := preload("res://domain/p4_wire.gd")
const Rules := preload("res://domain/p4_rules.gd")
const P4Envelope := preload("res://persistence/p4_generation_envelope.gd")
const VERSION := "6"
const SEASON_RUN_KIND := "p6_seasonal"
const KEYS := ["format", "envelope_version", "run_kind", "run_id", "scenario", "generation", "month", "calendar",
	"climate", "state", "outcome", "outcome_climate", "previous", "objective", "payload_sha256"]
const OBJECTIVE_SCHEMA := {"met": "nat", "status": "id"}

var _scenario: String


class Envelope:
	var state: Slot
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

	func get_state() -> Slot:
		return state.duplicate_state() if state != null else null

	func get_outcome() -> Dictionary:
		return outcome.duplicate(true)

	func get_digest() -> String:
		return digest

	func get_errors() -> Array[String]:
		return errors.duplicate()

	func get_text() -> String:
		return text


func _init(key: String) -> void:
	_scenario = key


func get_run_kind() -> String:
	return SEASON_RUN_KIND


func encode(state: Variant, outcome: Dictionary, errors: Array[String]) -> String:
	if not state is Slot or state.scenario != _scenario or state.town == null:
		errors.append("Expected a matching P6 slot.")
		return ""
	var current: Dictionary = state.climate()
	var resolved: Dictionary = state.resolved_climate()
	if current.is_empty() or (not outcome.is_empty() and resolved.is_empty()):
		errors.append("Calendar month out of range.")
		return ""
	var data := {
		"format": EnvelopeScript.FORMAT, "envelope_version": VERSION, "run_kind": SEASON_RUN_KIND,
		"scenario": _scenario, "run_id": state.run_id, "generation": str(state.generation),
		"month": str(state.town.month), "state": state.town.to_dict(),
		"calendar": Wire.to_wire(state.calendar, Climate.calendar_schema(), "calendar", errors),
		"climate": Wire.to_wire(current, Climate.view_schema(), "climate", errors),
		"objective": Wire.to_wire(state.objective, OBJECTIVE_SCHEMA, "objective", errors),
		"previous": null if outcome.is_empty() else Wire.to_wire(state.previous, OBJECTIVE_SCHEMA, "previous", errors),
		"outcome": null if outcome.is_empty() else Wire.to_wire(outcome, Rules.outcome_schema(), "outcome", errors),
		"outcome_climate": null if outcome.is_empty() else Wire.to_wire(resolved, Climate.view_schema(), "outcome_climate", errors),
	}
	if not errors.is_empty():
		return ""
	var text := EnvelopeScript.seal_payload(data)
	var check: Envelope = decode(text)
	if not check.is_valid():
		errors.append_array(check.errors)
		return ""
	if not check.state.town.equals(state.town) or check.state.objective != state.objective:
		errors.append("P6 round trip does not reproduce the slot.")
		return ""
	return text


func decode(text: String) -> Variant:
	var result := Envelope.new()
	result.text = text
	var json := JSON.new()
	if text.length() > EnvelopeScript.MAX_FILE_BYTES or json.parse(text) != OK or not json.data is Dictionary:
		return result.fail("Invalid P6 file.")
	var d: Dictionary = json.data
	if not d.get("format") is String or d.format != EnvelopeScript.FORMAT:
		return result.fail("Invalid generation format.")
	if not d.get("envelope_version") is String or d.envelope_version != VERSION or not d.get("run_kind") is String or d.run_kind != SEASON_RUN_KIND:
		return result.fail("Unsupported generation version or kind.", true)
	if not Slot.TITLES.has(_scenario) or not d.get("scenario") is String or d.scenario != _scenario:
		return result.fail("Wrong scenario for this slot.", true)
	if not d.has_all(KEYS) or d.size() != KEYS.size() or EnvelopeScript.seal_payload(d) != text:
		return result.fail("Invalid P6 keys, canonical form or checksum.")
	var token: Variant = Wire.from_wire(d.generation, "nat", "generation", result.errors)
	var month: Variant = Wire.from_wire(d.month, "nat", "month", result.errors)
	var objective: Variant = Wire.from_wire(d.objective, OBJECTIVE_SCHEMA, "objective", result.errors)
	var calendar: Variant = Wire.from_wire(d.calendar, Climate.calendar_schema(), "calendar", result.errors)
	if token == null or month == null or objective == null or calendar == null or not d.state is Dictionary:
		return result.fail("Invalid generation, month, objective, calendar or town.")
	var slot := Slot.opening(_scenario, token)
	if not d.run_id is String or not d.state.get("run_id") is String or not d.state.get("month") is String:
		return result.fail("Invalid identity fields.")
	if d.run_id != slot.run_id or d.state.run_id != slot.run_id or d.month != d.state.month:
		return result.fail("Scenario identity mismatch.")
	if Wire.canonical_text(calendar, Climate.calendar_schema()) != Wire.canonical_text(slot.calendar, Climate.calendar_schema()) \
			or not Climate.validate_calendar(calendar).is_empty():
		return result.fail("Calendar does not match this slot.")
	var unsupported := P4Envelope._unsupported_inner_version(d.state)
	if not unsupported.is_empty():
		return result.fail(unsupported, true)
	if month < 1 or Climate.view(slot.calendar, month).is_empty():
		return result.fail("Calendar month out of range.")
	if not _same(d.climate, Climate.view(slot.calendar, month)):
		return result.fail("Revealed climate does not match the calendar.")
	if d.outcome == null:
		if d.previous != null or d.outcome_climate != null or d.state != slot.town.to_dict() or objective != slot.objective:
			return result.fail("Invalid opening or restart.")
	else:
		if month < 2:
			return result.fail("Invalid scenario timeline.")
		var resolved := Climate.view(slot.calendar, month - 1)
		if not _same(d.outcome_climate, resolved):
			return result.fail("Resolved climate does not match the calendar.")
		# The complete P4 decoder recomputes the month with these exact modifiers.
		var inner := P4Envelope.decode(P4Envelope.seal_payload({
			"format": d.format, "envelope_version": str(P4Envelope.ENVELOPE_VERSION),
			"run_kind": P4Envelope.RUN_KIND, "run_id": d.run_id, "month": d.month,
			"generation": d.state.get("generation"), "state": d.state, "outcome": d.outcome,
		}), Climate.modifiers(resolved))
		if not inner.is_valid():
			return result.fail(inner.get_errors()[0], inner.is_unsupported())
		var town := inner.get_state()
		var outcome := inner.get_outcome()
		var elapsed := town.month - slot.town.month
		if elapsed < 1 or elapsed > token or town.fixture_inputs != slot.town.fixture_inputs or not town.rng.equals(slot.town.rng):
			return result.fail("Invalid scenario timeline or rules.")
		if elapsed == 1 and outcome.record.opening != slot.town.to_opening():
			return result.fail("First month does not start from the fixed opening.")
		var previous: Variant = Wire.from_wire(d.previous, OBJECTIVE_SCHEMA, "previous", result.errors)
		var expected := {"met": Slot.winter_months_between(_scenario, slot.calendar, slot.town.month, town.month - 2), "status": "active"}
		if previous == null or previous != expected:
			return result.fail("Invalid previous objective.")
		if objective != Slot.advance(_scenario, previous, outcome.record, resolved):
			return result.fail("Objective does not match the saved outcome.")
		slot.town = town
		slot.previous = previous
		slot.objective = objective
		result.outcome = outcome
	result.state = slot
	result.digest = d.payload_sha256
	return result


## Saved wire value equals the recomputed climate view exactly.
static func _same(saved: Variant, view: Dictionary) -> bool:
	var canonical := Wire.canonical_text(view, Climate.view_schema())
	return not canonical.is_empty() and JSON.stringify(saved, "", true) == canonical
