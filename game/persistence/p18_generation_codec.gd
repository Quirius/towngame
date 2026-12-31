extends "res://persistence/generation_codec.gd"
## One canonical, checksummed version 18 file per P18 slot generation
## (user://towngame/p18/normal). Three kinds of generation, told apart by
## which of "before", "choices" and "card_event" are present:
##   opening     no before: the slot must equal the fixed P18 opening of its
##               run number, opening generation, talent and Progression
##               snapshot exactly (region and opening hand included, so what
##               the player saw first is what is loaded);
##   seal        before + choices: the slot must follow from "before" by
##               P18Month.resolve with the saved choices, byte for byte
##               (the P16 month, the political roll, crises, score, Chronicle
##               row and the milestone queue and first offer it draws);
##   card commit before + card_event: the slot must follow from "before" by
##               P18Month.apply_event, byte for byte (the claimed card and its
##               town effect, or the rerolled hand).
## The month snapshot ("before" of a seal) and the post-seal card commits are
## separate generations, so a Seal always re-resolves from the exact slot it
## was sealed from and a card commit never rewrites a sealed record.
## Every decoded slot (state and before) is strict P18State.decode_p18: the
## card block is replayed from the run (every hand redrawn, every choice
## re-applied, thresholds, queue, peak and offer months re-derived from the
## Chronicle) and checked against the town (buildings, founded buildings,
## inputs). A slot with no sealed month must in addition be rebuilt exactly
## from the fixed opening by replaying its card history
## (P18Month.rebuild_unsealed), so the opening offer cannot be swapped.
## Files of any other version or kind (P16 included) are unsupported (never
## read, migrated or replaced); a tampered or inconsistent P18 file fails.
const SlotScript := preload("res://domain/p18_state.gd")
const Month := preload("res://domain/p18_month.gd")
const P16Codec := preload("res://persistence/p16_generation_codec.gd")
const Wire := preload("res://domain/p4_wire.gd")
const VERSION := "18"
const P18_RUN_KIND := "p18_cards"
const SLOT_KEYS := ["normal"]
const KEYS := ["format", "envelope_version", "run_kind", "scenario", "generation", "state", "before", "choices", "card_event", "payload_sha256"]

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


func _init(key: String = "normal") -> void:
	_key = key


func get_run_kind() -> String:
	return P18_RUN_KIND


## Wire schema of a P18 plan's choices: exactly P16's (P15's) for the
## committed project ids (P18 towns hold none).
static func choices_schema(project_ids: Array) -> Dictionary:
	return P16Codec.choices_schema(project_ids)


static func fixed_opening(slot: Variant) -> Variant:
	return SlotScript.open_p18(slot.started, slot.serial, slot.talents, slot.cards["progression"])


## The political and event streams advanced exactly once per sealed month
## (card commits draw from neither).
static func streams_follow(slot: Variant) -> bool:
	return P16Codec.streams_follow(slot)


## A slot without a sealed month must be its fixed opening plus its card
## history replayed (the opening hand, rerolls and choice).
static func unsealed_follows(slot: Variant) -> bool:
	if slot.sealed_months() != 0:
		return true
	var rebuilt: Variant = Month.rebuild_unsealed(slot)
	return rebuilt != null and rebuilt.to_text() == slot.to_text()


func encode(state: Variant, outcome: Dictionary, errors: Array[String]) -> String:
	if not state is SlotScript or state.scenario != _key:
		errors.append("Expected a matching P18 slot.")
		return ""
	var state_dict: Dictionary = state.to_dict_checked(errors)
	if state_dict.is_empty():
		return ""
	var before: Variant = null
	var choices: Variant = null
	var card_event: Variant = null
	if not outcome.is_empty():
		if not outcome.has("before") or not outcome["before"] is Dictionary:
			errors.append("The generation lacks the slot it follows from.")
			return ""
		before = outcome["before"]
		var before_errors: Array[String] = []
		var earlier := SlotScript.decode_p18(before, before_errors)
		if earlier == null:
			errors.append_array(before_errors)
			return ""
		if outcome.has("card_event"):
			card_event = Wire.to_wire(outcome["card_event"], Month.event_schema(), "card_event", errors)
			if typeof(card_event) == TYPE_NIL:
				return ""
		elif outcome.has("choices"):
			choices = Wire.to_wire(outcome["choices"], choices_schema(earlier.town.project_ids()), "choices", errors)
			if typeof(choices) == TYPE_NIL:
				return ""
		else:
			errors.append("The generation is neither a Seal nor a card commit.")
			return ""
	var data := {
		"format": EnvelopeScript.FORMAT, "envelope_version": VERSION, "run_kind": P18_RUN_KIND, "scenario": _key,
		"generation": str(state.generation), "state": state_dict, "before": before, "choices": choices, "card_event": card_event,
	}
	var text := EnvelopeScript.seal_payload(data)
	var check: Envelope = decode(text)
	if not check.is_valid():
		errors.append_array(check.errors)
		return ""
	if check.state.to_text() != state.to_text():
		errors.append("P18 round trip does not reproduce the slot.")
		return ""
	return text


func decode(text: String) -> Variant:
	var result := Envelope.new()
	result.text = text
	var json := JSON.new()
	if text.length() > EnvelopeScript.MAX_FILE_BYTES or json.parse(text) != OK or not json.data is Dictionary:
		return result.fail("Invalid P18 file.")
	var d: Dictionary = json.data
	if not d.get("format") is String or d.format != EnvelopeScript.FORMAT:
		return result.fail("Invalid generation format.")
	if not d.get("envelope_version") is String or d.envelope_version != VERSION or not d.get("run_kind") is String or d.run_kind != P18_RUN_KIND:
		return result.fail("Unsupported generation version or kind.", true)
	if not SLOT_KEYS.has(_key) or not d.get("scenario") is String or d.scenario != _key:
		return result.fail("Wrong scenario for this slot.", true)
	if not d.has_all(KEYS) or d.size() != KEYS.size() or EnvelopeScript.seal_payload(d) != text:
		return result.fail("Invalid P18 keys, canonical form or checksum.")
	var generation: Variant = Wire.from_wire(d.generation, "nat", "generation", result.errors)
	if typeof(generation) == TYPE_NIL:
		return result.fail("Invalid generation.")
	var problems: Array[String] = []
	var state := SlotScript.decode_p18(d.state, problems)
	if state == null:
		return result.fail("Invalid P18 slot: " + (problems[0] if not problems.is_empty() else "unknown"))
	if state.scenario != _key or state.generation != generation:
		return result.fail("Slot identity or generation mismatch.")
	if not streams_follow(state):
		return result.fail("Random streams do not match the sealed months of this run.")
	if not unsealed_follows(state):
		return result.fail("The slot does not follow from the fixed opening and its card history.")
	if typeof(d.before) == TYPE_NIL:
		if typeof(d.choices) != TYPE_NIL or typeof(d.card_event) != TYPE_NIL or state.sealed_months() != 0 or state.card_commits() != 0:
			return result.fail("Invalid run opening.")
		var opening: Variant = fixed_opening(state)
		if opening == null or opening.to_text() != state.to_text():
			return result.fail("The opening does not match the fixed P18 opening.")
		result.state = state
		result.outcome = {}
		result.digest = d.payload_sha256
		return result
	if (typeof(d.choices) == TYPE_NIL) == (typeof(d.card_event) == TYPE_NIL):
		return result.fail("A generation is either a Seal or a card commit.")
	var earlier := SlotScript.decode_p18(d.before, problems)
	if earlier == null:
		return result.fail("Invalid slot before this generation: " + (problems[0] if not problems.is_empty() else "unknown"))
	if earlier.scenario != _key or earlier.generation + 1 != generation or earlier.serial != state.serial or earlier.started != state.started:
		return result.fail("The generation does not follow its earlier slot.")
	if not streams_follow(earlier):
		return result.fail("Random streams before this generation do not match the run.")
	if not unsealed_follows(earlier):
		return result.fail("The earlier slot does not follow from the fixed opening and its card history.")
	var step: Variant = null
	if typeof(d.card_event) != TYPE_NIL:
		var event: Variant = Wire.from_wire(d.card_event, Month.event_schema(), "card_event", problems)
		if typeof(event) == TYPE_NIL:
			return result.fail("Invalid card event.")
		step = Month.apply_event(earlier, event)
		if not step.is_ok():
			return result.fail("The saved card commit cannot be applied: " + step.get_errors()[0])
	else:
		var choices: Variant = Wire.from_wire(d.choices, choices_schema(earlier.town.project_ids()), "choices", problems)
		if typeof(choices) == TYPE_NIL:
			return result.fail("Invalid plan choices.")
		step = Month.resolve(earlier, Month.freeze(earlier, choices))
		if not step.is_ok():
			return result.fail("The saved plan cannot be sealed: " + step.get_errors()[0])
	if step.state.to_text() != state.to_text():
		return result.fail("The slot does not follow from its earlier slot.")
	result.state = state
	result.outcome = step.get_outcome()
	result.digest = d.payload_sha256
	return result
