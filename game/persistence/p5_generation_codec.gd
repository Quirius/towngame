extends "res://persistence/generation_codec.gd"
## One canonical, checksummed file per generation. The outer generation never
## rewinds. The nested town clock may restart at a predefined opening.
const Slot := preload("res://domain/p5_state.gd")
const Wire := preload("res://domain/p4_wire.gd")
const Rules := preload("res://domain/p4_rules.gd")
const P4Envelope := preload("res://persistence/p4_generation_envelope.gd")
const KEYS := ["format", "envelope_version", "run_kind", "run_id", "scenario", "generation",
	"month", "state", "outcome", "previous", "objective", "payload_sha256"]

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
	return "p5_playable"


func _schema() -> Dictionary:
	var targets := {}
	for id in Slot.start(_scenario).objective.targets:
		targets[id] = "id"
	return {"status": "id", "streak": "nat", "targets": targets}


func encode(state: Variant, outcome: Dictionary, errors: Array[String]) -> String:
	if not state is Slot or state.scenario != _scenario or state.town == null:
		errors.append("Expected a matching P5 slot.")
		return ""
	var schema := _schema()
	var data := {
		"format": EnvelopeScript.FORMAT, "envelope_version": "5", "run_kind": get_run_kind(),
		"scenario": _scenario, "run_id": state.run_id, "generation": str(state.generation),
		"month": str(state.town.month), "state": state.town.to_dict(),
		"objective": Wire.to_wire(state.objective, schema, "objective", errors),
		"previous": null if state.previous.is_empty() else Wire.to_wire(state.previous, schema, "previous", errors),
		"outcome": null if outcome.is_empty() else Wire.to_wire(outcome, Rules.outcome_schema(), "outcome", errors),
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
		return result.fail("Invalid P5 file.")
	var d: Dictionary = json.data
	if not d.get("format") is String or d.format != EnvelopeScript.FORMAT:
		return result.fail("Invalid generation format.")
	if not d.get("envelope_version") is String or d.envelope_version != "5" or not d.get("run_kind") is String or d.run_kind != get_run_kind():
		return result.fail("Unsupported generation version or kind.", true)
	if not Slot.TITLES.has(_scenario) or not d.get("scenario") is String or d.scenario != _scenario:
		return result.fail("Wrong scenario for this slot.", true)
	if not d.has_all(KEYS) or d.size() != KEYS.size() or EnvelopeScript.seal_payload(d) != text:
		return result.fail("Invalid P5 keys, canonical form or checksum.")
	var token: Variant = Wire.from_wire(d.generation, "nat", "generation", result.errors)
	var schema := _schema()
	var objective: Variant = Wire.from_wire(d.objective, schema, "objective", result.errors)
	if token == null or objective == null or not d.state is Dictionary:
		return result.fail("Invalid generation, objective or town.")
	var slot := Slot.start(_scenario, token)
	if not d.run_id is String or not d.state.get("run_id") is String or not d.month is String or not d.state.get("month") is String:
		return result.fail("Invalid identity fields.")
	if d.run_id != slot.run_id or d.state.run_id != slot.run_id or d.month != d.state.month:
		return result.fail("Scenario identity mismatch.")
	var unsupported := P4Envelope._unsupported_inner_version(d.state)
	if not unsupported.is_empty():
		return result.fail(unsupported, true)
	if d.outcome == null:
		if d.previous != null or d.state != slot.town.to_dict() or objective != slot.objective:
			return result.fail("Invalid opening or restart.")
	else:
		# Reuse the complete P4 decoder, including deterministic outcome replay.
		var inner := P4Envelope.decode(P4Envelope.seal_payload({
			"format": d.format, "envelope_version": str(P4Envelope.ENVELOPE_VERSION),
			"run_kind": P4Envelope.RUN_KIND, "run_id": d.run_id, "month": d.month,
			"generation": d.state.get("generation"), "state": d.state, "outcome": d.outcome,
		}))
		if not inner.is_valid():
			return result.fail(inner.get_errors()[0], inner.is_unsupported())
		var town := inner.get_state()
		var outcome := inner.get_outcome()
		var elapsed := town.month - slot.town.month
		if elapsed < 1 or elapsed > token or town.fixture_inputs != slot.town.fixture_inputs or not town.rng.equals(slot.town.rng):
			return result.fail("Invalid scenario timeline or rules.")
		var previous: Variant = Wire.from_wire(d.previous, schema, "previous", result.errors)
		if previous == null or not _valid_before(slot, previous, outcome.record.opening, elapsed - 1):
			return result.fail("Invalid previous objective.")
		if objective != Slot.advance(_scenario, previous, outcome.record):
			return result.fail("Objective does not match the saved outcome.")
		slot.town = town
		slot.previous = previous
		slot.objective = objective
		result.outcome = outcome
	result.state = slot
	result.digest = d.payload_sha256
	return result


func _valid_before(start: Slot, before: Dictionary, opening: Dictionary, elapsed: int) -> bool:
	if elapsed == 0:
		return before == start.objective and opening == start.town.to_opening()
	if before.status != "active" or before.streak > mini(3, elapsed):
		return false
	if _scenario != "heating" and before.streak != 0:
		return false
	if _scenario == "construction" and opening.hardship_streak > 0:
		return false
	if _scenario == "heating" and opening.hardship_streak > 0 and before.streak != 0:
		return false
	for target in start.town.projects:
		var found := false
		for project in opening.projects:
			if project.id == target.id:
				if project.kind != target.kind or project.commissioned_month != target.commissioned_month:
					return false
				found = true
		if found:
			if before.targets[target.id] != "open":
				return false
		elif before.targets[target.id] != "completed" or opening.buildings[target.kind] < 1:
			return false
	if _scenario != "normal" and not before.targets.values().has("open"):
		return _scenario == "heating" and before.streak < 3
	return true
