extends "res://persistence/p18_generation_codec.gd"
## One canonical, checksummed version 19 file per P19 slot generation
## (user://towngame/p19/<normal|ambition_trial>). Four kinds of generation,
## told apart by which of "before", "choices", "card_event" and
## "ambition_event" are present:
##   opening     no before: the slot must equal the fixed P19 opening of its
##               run number, opening generation, talents, Progression and
##               unlock snapshot exactly (region, opening hand and the pending
##               Ambition included);
##   decision    before + ambition_event: the slot must follow from "before"
##               by P19Month.select, byte for byte;
##   seal        before + choices: P19Month.resolve with the saved choices;
##   card commit before + card_event: P19Month.apply_event.
## Every decoded slot (state and before) is strict P19State.decode_p19 (the
## P18 card replay, the Chronicle and score checks, the Ambition block and its
## derived progress); a slot with no sealed month must in addition be rebuilt
## exactly from its fixed opening by replaying the decision and its card
## history (P19Month.rebuild_unsealed). P1-P18 files (P18 included) are
## unsupported here (never read, migrated or replaced), and a P19 file is
## unsupported for the P18 codec; a tampered or inconsistent P19 file fails.
const P19SlotScript := preload("res://domain/p19_state.gd")
const P19MonthScript := preload("res://domain/p19_month.gd")
const Ambitions := preload("res://domain/p19_ambitions.gd")
const P18CodecBase := preload("res://persistence/p18_generation_codec.gd")
const P19_VERSION := "19"
const P19_RUN_KIND := "p19_ambitions"
const P19_KEYS := ["format", "envelope_version", "run_kind", "scenario", "generation", "state", "before", "choices", "card_event", "ambition_event",
	"payload_sha256"]


func _init(key: String = "normal") -> void:
	super(key)


func get_run_kind() -> String:
	return P19_RUN_KIND


static func p19_fixed_opening(slot: Variant) -> Variant:
	return P19SlotScript.open_p19(slot.started, slot.serial, slot.talents, slot.cards["progression"], slot.ambition["unlocked"])


static func p19_unsealed_follows(slot: Variant) -> bool:
	if slot.sealed_months() != 0:
		return true
	var rebuilt: Variant = P19MonthScript.rebuild_unsealed(slot)
	return rebuilt != null and rebuilt.to_text() == slot.to_text()


func encode(state: Variant, outcome: Dictionary, errors: Array[String]) -> String:
	if not state is P19SlotScript or state.scenario != _key:
		errors.append("Expected a matching P19 slot.")
		return ""
	var state_dict: Dictionary = state.to_dict_checked(errors)
	if state_dict.is_empty():
		return ""
	var before: Variant = null
	var choices: Variant = null
	var card_event: Variant = null
	var ambition_event: Variant = null
	if not outcome.is_empty():
		if not outcome.has("before") or not outcome["before"] is Dictionary:
			errors.append("The generation lacks the slot it follows from.")
			return ""
		before = outcome["before"]
		var before_errors: Array[String] = []
		var earlier := P19SlotScript.decode_p19(before, before_errors)
		if earlier == null:
			errors.append_array(before_errors)
			return ""
		if outcome.has("ambition_event"):
			ambition_event = Wire.to_wire(outcome["ambition_event"], Ambitions.event_schema(), "ambition_event", errors)
			if typeof(ambition_event) == TYPE_NIL:
				return ""
		elif outcome.has("card_event"):
			card_event = Wire.to_wire(outcome["card_event"], P19MonthScript.P18M.event_schema(), "card_event", errors)
			if typeof(card_event) == TYPE_NIL:
				return ""
		elif outcome.has("choices"):
			choices = Wire.to_wire(outcome["choices"], choices_schema(earlier.town.project_ids()), "choices", errors)
			if typeof(choices) == TYPE_NIL:
				return ""
		else:
			errors.append("The generation is neither a decision, a Seal nor a card commit.")
			return ""
	var data := {
		"format": EnvelopeScript.FORMAT, "envelope_version": P19_VERSION, "run_kind": P19_RUN_KIND, "scenario": _key,
		"generation": str(state.generation), "state": state_dict, "before": before, "choices": choices, "card_event": card_event,
		"ambition_event": ambition_event,
	}
	var text := EnvelopeScript.seal_payload(data)
	var check: Variant = decode(text)
	if not check.is_valid():
		errors.append_array(check.errors)
		return ""
	if check.state.to_text() != state.to_text():
		errors.append("P19 round trip does not reproduce the slot.")
		return ""
	return text


func decode(text: String) -> Variant:
	var result: Variant = P18CodecBase.Envelope.new()
	result.text = text
	var json := JSON.new()
	if text.length() > EnvelopeScript.MAX_FILE_BYTES or json.parse(text) != OK or not json.data is Dictionary:
		return result.fail("Invalid P19 file.")
	var d: Dictionary = json.data
	if not d.get("format") is String or d.format != EnvelopeScript.FORMAT:
		return result.fail("Invalid generation format.")
	if not d.get("envelope_version") is String or d.envelope_version != P19_VERSION or not d.get("run_kind") is String or d.run_kind != P19_RUN_KIND:
		return result.fail("Unsupported generation version or kind.", true)
	if not ["normal"].has(_key) or not d.get("scenario") is String or d.scenario != _key:
		return result.fail("Wrong scenario for this slot.", true)
	if not d.has_all(P19_KEYS) or d.size() != P19_KEYS.size() or EnvelopeScript.seal_payload(d) != text:
		return result.fail("Invalid P19 keys, canonical form or checksum.")
	var generation: Variant = Wire.from_wire(d.generation, "nat", "generation", result.errors)
	if typeof(generation) == TYPE_NIL:
		return result.fail("Invalid generation.")
	var problems: Array[String] = []
	var state := P19SlotScript.decode_p19(d.state, problems)
	if state == null:
		return result.fail("Invalid P19 slot: " + (problems[0] if not problems.is_empty() else "unknown"))
	if state.scenario != _key or state.generation != generation:
		return result.fail("Slot identity or generation mismatch.")
	if not streams_follow(state):
		return result.fail("Random streams do not match the sealed months of this run.")
	if not p19_unsealed_follows(state):
		return result.fail("The slot does not follow from the fixed opening, its Ambition and its card history.")
	var kinds := 0
	for key in ["choices", "card_event", "ambition_event"]:
		if typeof(d[key]) != TYPE_NIL:
			kinds += 1
	if typeof(d.before) == TYPE_NIL:
		if kinds != 0 or state.sealed_months() != 0 or state.card_commits() != 0 or not state.ambition_pending():
			return result.fail("Invalid run opening.")
		var opening: Variant = p19_fixed_opening(state)
		if opening == null or opening.to_text() != state.to_text():
			return result.fail("The opening does not match the fixed P19 opening.")
		result.state = state
		result.outcome = {}
		result.digest = d.payload_sha256
		return result
	if kinds != 1:
		return result.fail("A generation is exactly one of a decision, a Seal or a card commit.")
	var earlier := P19SlotScript.decode_p19(d.before, problems)
	if earlier == null:
		return result.fail("Invalid slot before this generation: " + (problems[0] if not problems.is_empty() else "unknown"))
	if earlier.scenario != _key or earlier.generation + 1 != generation or earlier.serial != state.serial or earlier.started != state.started:
		return result.fail("The generation does not follow its earlier slot.")
	if not streams_follow(earlier):
		return result.fail("Random streams before this generation do not match the run.")
	if not p19_unsealed_follows(earlier):
		return result.fail("The earlier slot does not follow from the fixed opening, its Ambition and its card history.")
	var step: Variant = null
	if typeof(d.ambition_event) != TYPE_NIL:
		var event: Variant = Wire.from_wire(d.ambition_event, Ambitions.event_schema(), "ambition_event", problems)
		if typeof(event) == TYPE_NIL:
			return result.fail("Invalid Ambition decision.")
		step = P19MonthScript.select(earlier, event)
		if not step.is_ok():
			return result.fail("The saved Ambition decision cannot be applied: " + step.get_errors()[0])
	elif typeof(d.card_event) != TYPE_NIL:
		var event: Variant = Wire.from_wire(d.card_event, P19MonthScript.P18M.event_schema(), "card_event", problems)
		if typeof(event) == TYPE_NIL:
			return result.fail("Invalid card event.")
		step = P19MonthScript.apply_event(earlier, event)
		if not step.is_ok():
			return result.fail("The saved card commit cannot be applied: " + step.get_errors()[0])
	else:
		var choices: Variant = Wire.from_wire(d.choices, choices_schema(earlier.town.project_ids()), "choices", problems)
		if typeof(choices) == TYPE_NIL:
			return result.fail("Invalid plan choices.")
		step = P19MonthScript.resolve(earlier, P19MonthScript.freeze(earlier, choices))
		if not step.is_ok():
			return result.fail("The saved plan cannot be sealed: " + step.get_errors()[0])
	if step.state.to_text() != state.to_text():
		return result.fail("The slot does not follow from its earlier slot.")
	result.state = state
	result.outcome = step.get_outcome()
	result.digest = d.payload_sha256
	return result
