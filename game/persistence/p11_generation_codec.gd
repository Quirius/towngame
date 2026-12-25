extends "res://persistence/generation_codec.gd"
## One canonical, checksummed version 11 file per P11 slot generation
## (user://towngame/p11/<normal|challenge>). It nests the slot's complete
## canonical P10 Normal content ("p10", exactly the object the P10 codec
## writes, which itself nests the P9 Normal settlement) and adds the run's
## Legacy block (P11Legacy.block_schema()): the talent snapshot, the carried
## bonus fractions and the prepared start of the Legacy challenge.
##
## Decoding validates the nested P10 content with the unchanged P10 and P9
## codecs, told only two exact facts of this run: the Preparedness Food of the
## fixed opening and the Legacy modifier keys (talent ranks and the carry
## entering the last sealed month) the last month was resolved with. So the
## whole last month, its political roll, crisis generation, policy record,
## Chronicle row and score are recomputed exactly as in P10. Then the carry
## of the open month must be exactly P11Legacy.carry_after() of that month,
## and the block must fit the run (no carry at an opening, a prepared start
## only in the Legacy challenge without talents). A tampered, relabelled or
## inconsistent file fails; files of any other version or kind are
## unsupported (never read, migrated or replaced).
const LegacySlot := preload("res://domain/p11_state.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const ChronicleCodec := preload("res://persistence/p10_generation_codec.gd")
const Wire := preload("res://domain/p4_wire.gd")
const VERSION := "11"
const LEGACY_RUN_KIND := "p11_legacy"
const KEYS := ["format", "envelope_version", "run_kind", "scenario", "generation", "legacy", "p10", "payload_sha256"]

var _key: String
var _nested: ChronicleCodec


class Envelope:
	var state: LegacySlot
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

	func get_state() -> LegacySlot:
		return state.duplicate_state() as LegacySlot if state != null else null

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
	_nested = ChronicleCodec.new("normal")


func get_run_kind() -> String:
	return LEGACY_RUN_KIND


func _tell_nested(block: Dictionary) -> void:
	_nested.start_food = Legacy.start_food(block.talents)
	_nested.extra_modifiers = Legacy.modifiers(block.talents, block.carry_before)


func encode(state: Variant, outcome: Dictionary, errors: Array[String]) -> String:
	if not state is LegacySlot or state.profile != _key or not Legacy.PROFILES.has(_key) or state.slot_key != "normal":
		errors.append("Expected a matching P11 slot.")
		return ""
	var block: Dictionary = state.legacy_block()
	var problems := Legacy.block_errors(block, _key, state.sealed_months())
	if not problems.is_empty():
		errors.append_array(problems)
		return ""
	_tell_nested(block)
	var nested_text := _nested.encode(state, outcome, errors)
	if nested_text.is_empty():
		return ""
	var json := JSON.new()
	if json.parse(nested_text) != OK or not json.data is Dictionary:
		errors.append("Nested P10 content is not an object.")
		return ""
	var data := {
		"format": EnvelopeScript.FORMAT, "envelope_version": VERSION, "run_kind": LEGACY_RUN_KIND, "scenario": _key,
		"generation": str(state.generation), "p10": json.data,
		"legacy": Wire.to_wire(block, Legacy.block_schema(), "legacy", errors),
	}
	if not errors.is_empty():
		return ""
	var text := EnvelopeScript.seal_payload(data)
	var check: Envelope = decode(text)
	if not check.is_valid():
		errors.append_array(check.errors)
		return ""
	if JSON.stringify(check.state.legacy_block(), "", true) != JSON.stringify(block, "", true) or check.state.total != state.total \
			or check.state.status != state.status or check.state.serial != state.serial:
		errors.append("P11 round trip does not reproduce the slot.")
		return ""
	return text


func decode(text: String) -> Variant:
	var result := Envelope.new()
	result.text = text
	var json := JSON.new()
	if text.length() > EnvelopeScript.MAX_FILE_BYTES or json.parse(text) != OK or not json.data is Dictionary:
		return result.fail("Invalid P11 file.")
	var d: Dictionary = json.data
	if not d.get("format") is String or d.format != EnvelopeScript.FORMAT:
		return result.fail("Invalid generation format.")
	if not d.get("envelope_version") is String or d.envelope_version != VERSION or not d.get("run_kind") is String or d.run_kind != LEGACY_RUN_KIND:
		return result.fail("Unsupported generation version or kind.", true)
	if not Legacy.PROFILES.has(_key) or not d.get("scenario") is String or d.scenario != _key:
		return result.fail("Wrong scenario for this slot.", true)
	if not d.has_all(KEYS) or d.size() != KEYS.size() or EnvelopeScript.seal_payload(d) != text:
		return result.fail("Invalid P11 keys, canonical form or checksum.")
	if not d.p10 is Dictionary:
		return result.fail("Missing nested P10 content.")
	var block: Variant = Wire.from_wire(d.legacy, Legacy.block_schema(), "legacy", result.errors)
	var generation: Variant = Wire.from_wire(d.generation, "nat", "generation", result.errors)
	if block == null or generation == null:
		return result.fail("Invalid generation or Legacy block.")
	var ranks := Legacy.validate_ranks(block.talents)
	ranks.append_array(Legacy.validate_carry(block.carry_before, "carry_before"))
	if not ranks.is_empty():
		return result.fail(ranks[0])
	# The unchanged P10 codec (and through it the P9 codec) validates the whole
	# nested settlement with this run's opening Food and Legacy modifiers. A
	# nested file of any other version is invalid here, never a different save.
	_tell_nested(block)
	var inner: Variant = _nested.decode(JSON.stringify(d.p10, "", true))
	if not inner.is_valid():
		return result.fail("Nested P10 content: " + inner.get_errors()[0])
	var chronicle: Variant = inner.get_state()
	var outcome: Dictionary = inner.get_outcome()
	if chronicle.generation != generation or chronicle.slot_key != "normal":
		return result.fail("Generation does not match the nested settlement.")
	var sealed: int = chronicle.sealed_months()
	var problems := Legacy.block_errors(block, _key, sealed)
	if not problems.is_empty():
		return result.fail(problems[0])
	if sealed > 0:
		var expected := Legacy.carry_after(outcome.record, block.talents, block.carry_before)
		if expected.is_empty() or JSON.stringify(expected, "", true) != JSON.stringify(block.carry, "", true):
			return result.fail("Carried talent bonus does not follow from the sealed month.")
	result.state = LegacySlot.from_chronicle(chronicle, _key, block)
	result.outcome = outcome
	result.digest = d.payload_sha256
	return result
