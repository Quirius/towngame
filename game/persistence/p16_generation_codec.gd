extends "res://persistence/generation_codec.gd"
## One canonical, checksummed version 16 file per P16 slot generation
## (user://towngame/p16/<normal|geography>). It holds the slot ("state", the
## canonical P16State form: its town carries the region identity and the
## regional production carry, never a coefficient), and for a sealed month
## also the slot it was sealed from ("before") and the plan's choices (the
## P15 choices: P16 adds none).
##
## Decoding never trusts a saved result: the slot is decoded strictly
## (P16State.decode_p16, which validates every part and that the region is
## exactly the fixed region of the run: region_for_run(serial) for Normal,
## Wooded uplands · Dense forest for the challenge; the neutral test fixture
## is never accepted), and then
##   * an opening (no "before") must equal the fixed P16 opening of its run
##     number, opening generation and talent snapshot exactly (so the region
##     a player saw before the first month is the one that is loaded);
##   * a sealed month must follow from "before" by P16Month.resolve with the
##     saved choices, reproducing the slot byte for byte (regional output and
##     carry, trade, crisis severity, the treasury, the political roll,
##     crisis generation, policy record, talent carry, score, Chronicle row
##     and status); "before" itself must hold the fixed political and event
##     streams advanced exactly once per earlier sealed month (the region
##     draws nothing in a month), and a first month must start from the
##     fixed opening.
## Files of any other version or kind (P15 included) are unsupported (never
## read, migrated or replaced); a tampered or inconsistent P16 file fails.
const SlotScript := preload("res://domain/p16_state.gd")
const Month := preload("res://domain/p16_month.gd")
const CrisisRules := preload("res://domain/p12_crises.gd")
const Rules := preload("res://domain/p15_rules.gd")
const Policy := preload("res://domain/p9_policy.gd")
const Politics := preload("res://domain/p7_politics.gd")
const Wire := preload("res://domain/p4_wire.gd")
const RngScript := preload("res://domain/deterministic_rng.gd")
const VERSION := "16"
const P16_RUN_KIND := "p16_geography"
const KEYS := ["format", "envelope_version", "run_kind", "scenario", "generation", "state", "before", "choices", "payload_sha256"]

var _key: String


class Envelope:
	var state: Variant = null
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

	func get_state() -> Variant:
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
	_key = key


func get_run_kind() -> String:
	return P16_RUN_KIND


## Wire schema of a P16 plan's choices (exactly P15's) for the committed
## project ids.
static func choices_schema(project_ids: Array) -> Dictionary:
	var schema := {}
	for id in Rules.choice_ids(project_ids):
		var spec := Rules.parse_choice(id)
		var leaf := "nat"
		if spec[0] == "research":
			leaf = "id" if spec[1] == "focus" or spec[1] == "commission" else "nat"
		elif spec[0] == "trade":
			leaf = "id" if spec[2] == "side" or spec[2] == "priority" else "nat"
		elif spec[0] == "commission" or spec[0] == "project":
			match spec[1]:
				"kind", "priority":
					leaf = "id"
				"reserve", "cancel":
					leaf = "bool"
		schema[id] = leaf
	for family in Policy.FAMILIES:
		schema[Policy.choice_id(family)] = "id"
	return schema


static func fixed_opening(key: String, slot: Variant) -> Variant:
	return SlotScript.open_p16(key, slot.started, slot.serial, slot.talents)


static func streams_follow(slot: Variant) -> bool:
	var sealed: int = slot.sealed_months()
	var rng := RngScript.from_seed(SlotScript.POLITICAL_SEED, SlotScript.POLITICAL_STREAM)
	var events := RngScript.from_seed(CrisisRules.EVENT_SEED, CrisisRules.EVENT_STREAM)
	for i in sealed:
		Politics.draw_roll(rng)
		CrisisRules.skip_generation(events)
	return rng.equals(slot.rng) and events.equals(slot.events)


func encode(state: Variant, outcome: Dictionary, errors: Array[String]) -> String:
	if not state is SlotScript or state.scenario != _key:
		errors.append("Expected a matching P16 slot.")
		return ""
	if state.neutral_fixture:
		errors.append("The neutral test region is never saved.")
		return ""
	var state_dict: Dictionary = state.to_dict_checked(errors)
	if state_dict.is_empty():
		return ""
	var before: Variant = null
	var choices: Variant = null
	if not outcome.is_empty():
		if not outcome.has("before") or not outcome.has("choices") or not outcome["before"] is Dictionary:
			errors.append("The sealed month lacks the slot it was sealed from.")
			return ""
		before = outcome["before"]
		var before_errors: Array[String] = []
		var earlier := SlotScript.decode_p16(before, before_errors)
		if earlier == null:
			errors.append_array(before_errors)
			return ""
		choices = Wire.to_wire(outcome["choices"], choices_schema(earlier.town.project_ids()), "choices", errors)
		if typeof(choices) == TYPE_NIL:
			return ""
	var data := {
		"format": EnvelopeScript.FORMAT, "envelope_version": VERSION, "run_kind": P16_RUN_KIND, "scenario": _key,
		"generation": str(state.generation), "state": state_dict, "before": before, "choices": choices,
	}
	var text := EnvelopeScript.seal_payload(data)
	var check: Envelope = decode(text)
	if not check.is_valid():
		errors.append_array(check.errors)
		return ""
	if check.state.to_text() != state.to_text():
		errors.append("P16 round trip does not reproduce the slot.")
		return ""
	return text


func decode(text: String) -> Variant:
	var result := Envelope.new()
	result.text = text
	var json := JSON.new()
	if text.length() > EnvelopeScript.MAX_FILE_BYTES or json.parse(text) != OK or not json.data is Dictionary:
		return result.fail("Invalid P16 file.")
	var d: Dictionary = json.data
	if not d.get("format") is String or d.format != EnvelopeScript.FORMAT:
		return result.fail("Invalid generation format.")
	if not d.get("envelope_version") is String or d.envelope_version != VERSION or not d.get("run_kind") is String or d.run_kind != P16_RUN_KIND:
		return result.fail("Unsupported generation version or kind.", true)
	if not SlotScript.P16_SLOTS.has(_key) or not d.get("scenario") is String or d.scenario != _key:
		return result.fail("Wrong scenario for this slot.", true)
	if not d.has_all(KEYS) or d.size() != KEYS.size() or EnvelopeScript.seal_payload(d) != text:
		return result.fail("Invalid P16 keys, canonical form or checksum.")
	var generation: Variant = Wire.from_wire(d.generation, "nat", "generation", result.errors)
	if typeof(generation) == TYPE_NIL:
		return result.fail("Invalid generation.")
	var problems: Array[String] = []
	var state := SlotScript.decode_p16(d.state, problems)
	if state == null:
		return result.fail("Invalid P16 slot: " + (problems[0] if not problems.is_empty() else "unknown"))
	if state.scenario != _key or state.generation != generation:
		return result.fail("Slot identity or generation mismatch.")
	if not streams_follow(state):
		return result.fail("Random streams do not match the sealed months of this run.")
	if typeof(d.before) == TYPE_NIL:
		if typeof(d.choices) != TYPE_NIL or state.sealed_months() != 0:
			return result.fail("Invalid run opening.")
		if fixed_opening(_key, state).to_text() != state.to_text():
			return result.fail("The opening does not match the fixed P16 opening.")
		result.state = state
		result.outcome = {}
		result.digest = d.payload_sha256
		return result
	var earlier := SlotScript.decode_p16(d.before, problems)
	if earlier == null:
		return result.fail("Invalid slot before the Seal: " + (problems[0] if not problems.is_empty() else "unknown"))
	if earlier.scenario != _key or earlier.generation + 1 != generation or earlier.serial != state.serial or earlier.started != state.started:
		return result.fail("The sealed month does not follow its earlier slot.")
	if not streams_follow(earlier):
		return result.fail("Random streams before the Seal do not match this attempt.")
	if earlier.sealed_months() == 0 and fixed_opening(_key, earlier).to_text() != earlier.to_text():
		return result.fail("First month does not start from the fixed opening.")
	var choices: Variant = Wire.from_wire(d.choices, choices_schema(earlier.town.project_ids()), "choices", problems)
	if typeof(choices) == TYPE_NIL:
		return result.fail("Invalid plan choices.")
	var step := Month.resolve(earlier, Month.freeze(earlier, choices))
	if not step.is_ok():
		return result.fail("The saved plan cannot be sealed: " + step.get_errors()[0])
	if step.state.to_text() != state.to_text():
		return result.fail("The slot does not follow from its sealed month.")
	result.state = state
	result.outcome = step.get_outcome()
	result.digest = d.payload_sha256
	return result
