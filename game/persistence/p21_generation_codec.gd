extends "res://persistence/p20_generation_codec.gd"
## One canonical, checksummed version 21 file per P21 slot generation
## (user://towngame/p21/normal). Six kinds of generation, told apart by which
## of "before", "choices", "card_event", "ambition_event", "difficulty_event"
## and "church_event" are present:
##   opening     no before: the slot must equal the fixed P21 opening of its
##               run number, opening generation, talents, Progression, tiers
##               and gate snapshot exactly (region, opening hand, no Church);
##   difficulty  before + difficulty_event: P21Month.select_difficulty;
##   ambition    before + ambition_event: P21Month.select_ambition;
##   seal        before + choices: P21Month.resolve with the saved choices (the
##               Church month and its subsidy included);
##   card commit before + card_event: P21Month.apply_event (a Church card and
##               its Church effect included);
##   subsidy     before + church_event: P21Month.set_subsidy;
## each replayed byte for byte. Every decoded slot (state and before) is
## strict P21State.decode_p21 (P21 card replay, the canonical Church); a slot
## with no sealed month must in addition be rebuilt exactly from its fixed
## opening (P21Month.rebuild_unsealed). P1-P20 files (P20 included) are
## unsupported here (never read, migrated or replaced), and a P21 file is
## unsupported for the P20 codec; a tampered or inconsistent P21 file fails.
const P21SlotScript := preload("res://domain/p21_state.gd")
const P21MonthScript := preload("res://domain/p21_month.gd")
const ChurchRules := preload("res://domain/p21_church.gd")
const P21_VERSION := "21"
const P21_RUN_KIND := "p21_church"
const P21_KEYS := ["format", "envelope_version", "run_kind", "scenario", "generation", "state", "before", "choices", "card_event", "ambition_event",
	"difficulty_event", "church_event", "payload_sha256"]
const P21_EVENTS := ["choices", "card_event", "ambition_event", "difficulty_event", "church_event"]


func _init(key: String = "normal") -> void:
	super(key)


func get_run_kind() -> String:
	return P21_RUN_KIND


static func p21_fixed_opening(slot: Variant) -> Variant:
	return P21SlotScript.open_p21(slot.started, slot.serial, slot.talents, slot.cards["progression"], slot.ambition["unlocked"], slot.founding_gates())


static func p21_unsealed_follows(slot: Variant) -> bool:
	if slot.sealed_months() != 0:
		return true
	var rebuilt: Variant = P21MonthScript.rebuild_unsealed(slot)
	return rebuilt != null and rebuilt.to_text() == slot.to_text()


## The fixed opening: nothing decided by a commit yet.
static func p21_is_opening(slot: Variant) -> bool:
	return slot.sealed_months() == 0 and slot.card_commits() == 0 and slot.ambition_commits() == 0 and slot.difficulty_commits() == 0 \
		and slot.church_commits() == 0 and not slot.church_founded()


func encode(state: Variant, outcome: Dictionary, errors: Array[String]) -> String:
	if not state is P21SlotScript or state.scenario != _key:
		errors.append("Expected a matching P21 slot.")
		return ""
	var state_dict: Dictionary = state.to_dict_checked(errors)
	if state_dict.is_empty():
		return ""
	var before: Variant = null
	var choices: Variant = null
	var card_event: Variant = null
	var ambition_event: Variant = null
	var difficulty_event: Variant = null
	var church_event: Variant = null
	if not outcome.is_empty():
		if not outcome.has("before") or not outcome["before"] is Dictionary:
			errors.append("The generation lacks the slot it follows from.")
			return ""
		before = outcome["before"]
		var before_errors: Array[String] = []
		var earlier := P21SlotScript.decode_p21(before, before_errors)
		if earlier == null:
			errors.append_array(before_errors)
			return ""
		if outcome.has("church_event"):
			church_event = Wire.to_wire(outcome["church_event"], ChurchRules.event_schema(), "church_event", errors)
			if typeof(church_event) == TYPE_NIL:
				return ""
		elif outcome.has("difficulty_event"):
			difficulty_event = Wire.to_wire(outcome["difficulty_event"], DifficultyRules.event_schema(), "difficulty_event", errors)
			if typeof(difficulty_event) == TYPE_NIL:
				return ""
		elif outcome.has("ambition_event"):
			ambition_event = Wire.to_wire(outcome["ambition_event"], Ambitions.event_schema(), "ambition_event", errors)
			if typeof(ambition_event) == TYPE_NIL:
				return ""
		elif outcome.has("card_event"):
			card_event = Wire.to_wire(outcome["card_event"], P21MonthScript.P18M.event_schema(), "card_event", errors)
			if typeof(card_event) == TYPE_NIL:
				return ""
		elif outcome.has("choices"):
			choices = Wire.to_wire(outcome["choices"], choices_schema(earlier.town.project_ids()), "choices", errors)
			if typeof(choices) == TYPE_NIL:
				return ""
		else:
			errors.append("The generation is neither a decision, a Seal, a card commit nor a subsidy commit.")
			return ""
	var data := {
		"format": EnvelopeScript.FORMAT, "envelope_version": P21_VERSION, "run_kind": P21_RUN_KIND, "scenario": _key,
		"generation": str(state.generation), "state": state_dict, "before": before, "choices": choices, "card_event": card_event,
		"ambition_event": ambition_event, "difficulty_event": difficulty_event, "church_event": church_event,
	}
	var text := EnvelopeScript.seal_payload(data)
	var check: Variant = decode(text)
	if not check.is_valid():
		errors.append_array(check.errors)
		return ""
	if check.state.to_text() != state.to_text():
		errors.append("P21 round trip does not reproduce the slot.")
		return ""
	return text


func decode(text: String) -> Variant:
	var result: Variant = P18CodecBase.Envelope.new()
	result.text = text
	var json := JSON.new()
	if text.length() > EnvelopeScript.MAX_FILE_BYTES or json.parse(text) != OK or not json.data is Dictionary:
		return result.fail("Invalid P21 file.")
	var d: Dictionary = json.data
	if not d.get("format") is String or d.format != EnvelopeScript.FORMAT:
		return result.fail("Invalid generation format.")
	if not d.get("envelope_version") is String or d.envelope_version != P21_VERSION or not d.get("run_kind") is String or d.run_kind != P21_RUN_KIND:
		return result.fail("Unsupported generation version or kind.", true)
	if not ["normal"].has(_key) or not d.get("scenario") is String or d.scenario != _key:
		return result.fail("Wrong scenario for this slot.", true)
	if not d.has_all(P21_KEYS) or d.size() != P21_KEYS.size() or EnvelopeScript.seal_payload(d) != text:
		return result.fail("Invalid P21 keys, canonical form or checksum.")
	var generation: Variant = Wire.from_wire(d.generation, "nat", "generation", result.errors)
	if typeof(generation) == TYPE_NIL:
		return result.fail("Invalid generation.")
	var problems: Array[String] = []
	var state := P21SlotScript.decode_p21(d.state, problems)
	if state == null:
		return result.fail("Invalid P21 slot: " + (problems[0] if not problems.is_empty() else "unknown"))
	if state.scenario != _key or state.generation != generation:
		return result.fail("Slot identity or generation mismatch.")
	if not streams_follow(state):
		return result.fail("Random streams do not match the sealed months of this run.")
	if not p21_unsealed_follows(state):
		return result.fail("The slot does not follow from the fixed opening, its decisions and its card history.")
	var kinds := 0
	for key in P21_EVENTS:
		if typeof(d[key]) != TYPE_NIL:
			kinds += 1
	if typeof(d.before) == TYPE_NIL:
		if kinds != 0 or not p21_is_opening(state):
			return result.fail("Invalid run opening.")
		var opening: Variant = p21_fixed_opening(state)
		if opening == null or opening.to_text() != state.to_text():
			return result.fail("The opening does not match the fixed P21 opening.")
		result.state = state
		result.outcome = {}
		result.digest = d.payload_sha256
		return result
	if kinds != 1:
		return result.fail("A generation is exactly one of a decision, a Seal, a card commit or a subsidy commit.")
	var earlier := P21SlotScript.decode_p21(d.before, problems)
	if earlier == null:
		return result.fail("Invalid slot before this generation: " + (problems[0] if not problems.is_empty() else "unknown"))
	if earlier.scenario != _key or earlier.generation + 1 != generation or earlier.serial != state.serial or earlier.started != state.started:
		return result.fail("The generation does not follow its earlier slot.")
	if not streams_follow(earlier):
		return result.fail("Random streams before this generation do not match the run.")
	if not p21_unsealed_follows(earlier):
		return result.fail("The earlier slot does not follow from the fixed opening, its decisions and its card history.")
	var step: Variant = null
	if typeof(d.church_event) != TYPE_NIL:
		var event: Variant = Wire.from_wire(d.church_event, ChurchRules.event_schema(), "church_event", problems)
		if typeof(event) == TYPE_NIL:
			return result.fail("Invalid Church subsidy change.")
		step = P21MonthScript.set_subsidy(earlier, event)
		if not step.is_ok():
			return result.fail("The saved subsidy change cannot be applied: " + step.get_errors()[0])
	elif typeof(d.difficulty_event) != TYPE_NIL:
		var event: Variant = Wire.from_wire(d.difficulty_event, DifficultyRules.event_schema(), "difficulty_event", problems)
		if typeof(event) == TYPE_NIL:
			return result.fail("Invalid difficulty decision.")
		step = P21MonthScript.select_difficulty(earlier, event)
		if not step.is_ok():
			return result.fail("The saved difficulty cannot be applied: " + step.get_errors()[0])
	elif typeof(d.ambition_event) != TYPE_NIL:
		var event: Variant = Wire.from_wire(d.ambition_event, Ambitions.event_schema(), "ambition_event", problems)
		if typeof(event) == TYPE_NIL:
			return result.fail("Invalid Ambition decision.")
		step = P21MonthScript.select_ambition(earlier, event)
		if not step.is_ok():
			return result.fail("The saved Ambition decision cannot be applied: " + step.get_errors()[0])
	elif typeof(d.card_event) != TYPE_NIL:
		var event: Variant = Wire.from_wire(d.card_event, P21MonthScript.P18M.event_schema(), "card_event", problems)
		if typeof(event) == TYPE_NIL:
			return result.fail("Invalid card event.")
		step = P21MonthScript.apply_event(earlier, event)
		if not step.is_ok():
			return result.fail("The saved card commit cannot be applied: " + step.get_errors()[0])
	else:
		var choices: Variant = Wire.from_wire(d.choices, choices_schema(earlier.town.project_ids()), "choices", problems)
		if typeof(choices) == TYPE_NIL:
			return result.fail("Invalid plan choices.")
		step = P21MonthScript.resolve(earlier, P21MonthScript.freeze(earlier, choices))
		if not step.is_ok():
			return result.fail("The saved plan cannot be sealed: " + step.get_errors()[0])
	if step.state.to_text() != state.to_text():
		return result.fail("The slot does not follow from its earlier slot.")
	result.state = state
	result.outcome = step.get_outcome()
	result.digest = d.payload_sha256
	return result
