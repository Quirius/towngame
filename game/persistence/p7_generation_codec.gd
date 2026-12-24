extends "res://persistence/generation_codec.gd"
## One canonical, checksummed version 7 file per P7 slot generation. It holds
## the P6 content (town, precommitted calendar, revealed climate, last outcome
## with its climate, objective before and after the Seal) plus the political
## values, the political record of the last sealed month and the political
## stream before and after that Seal, all in one atomic file.
##
## Decoding recomputes everything it can from the fixed slot opening:
##   * the month through the full P4 decoder with the calendar's modifiers;
##   * the stream before the Seal must be the fixed stream advanced by exactly
##     one bounded roll per earlier sealed month of this attempt, and the
##     stream after must be that plus one roll;
##   * the political record must equal P7Politics.resolve() of the values
##     before, the saved P4 record and the stream before (risk, roll, result);
##   * the values and the objective must follow from that record.
## A relabelled, rerolled, resealed or inconsistent file fails; files of any
## other version or kind are unsupported (never read, migrated or replaced).
const PoliticalSlot := preload("res://domain/p7_state.gd")
const Politics := preload("res://domain/p7_politics.gd")
const Climate := preload("res://domain/p6_climate.gd")
const Wire := preload("res://domain/p4_wire.gd")
const Rules := preload("res://domain/p4_rules.gd")
const RngScript := preload("res://domain/deterministic_rng.gd")
const P4Envelope := preload("res://persistence/p4_generation_envelope.gd")
const VERSION := "7"
const POLITICAL_RUN_KIND := "p7_political"
const KEYS := ["format", "envelope_version", "run_kind", "run_id", "scenario", "generation", "month", "calendar",
	"climate", "state", "outcome", "outcome_climate", "previous", "objective", "political", "politics", "rng",
	"rng_before", "payload_sha256"]
const OBJECTIVE_SCHEMA := {"met": "nat", "status": "id"}
const STATUSES := ["active", "complete", "overthrown"]

var _scenario: String


class Envelope:
	var state: PoliticalSlot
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

	func get_state() -> PoliticalSlot:
		return state.duplicate_state() as PoliticalSlot if state != null else null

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
	return POLITICAL_RUN_KIND


func encode(state: Variant, outcome: Dictionary, errors: Array[String]) -> String:
	if not state is PoliticalSlot or state.scenario != _scenario or state.town == null or state.rng == null:
		errors.append("Expected a matching P7 slot.")
		return ""
	var current: Dictionary = state.climate()
	var resolved: Dictionary = state.resolved_climate()
	if current.is_empty() or (not outcome.is_empty() and resolved.is_empty()):
		errors.append("Calendar month out of range.")
		return ""
	if outcome.is_empty() != state.politics.is_empty():
		errors.append("Political record does not match the outcome.")
		return ""
	var rng_before: Variant = null
	if not outcome.is_empty():
		rng_before = _rewound(state.rng)
		if rng_before == null:
			errors.append("Political stream has no previous roll.")
			return ""
	var data := {
		"format": EnvelopeScript.FORMAT, "envelope_version": VERSION, "run_kind": POLITICAL_RUN_KIND,
		"scenario": _scenario, "run_id": state.run_id, "generation": str(state.generation),
		"month": str(state.town.month), "state": state.town.to_dict(),
		"calendar": Wire.to_wire(state.calendar, Climate.calendar_schema(), "calendar", errors),
		"climate": Wire.to_wire(current, Climate.view_schema(), "climate", errors),
		"objective": Wire.to_wire(state.objective, OBJECTIVE_SCHEMA, "objective", errors),
		"political": Wire.to_wire(state.political, Politics.values_schema(), "political", errors),
		"rng": state.rng.to_dict(),
		"previous": null if outcome.is_empty() else Wire.to_wire(state.previous, OBJECTIVE_SCHEMA, "previous", errors),
		"outcome": null if outcome.is_empty() else Wire.to_wire(outcome, Rules.outcome_schema(), "outcome", errors),
		"outcome_climate": null if outcome.is_empty() else Wire.to_wire(resolved, Climate.view_schema(), "outcome_climate", errors),
		"politics": null if outcome.is_empty() else Wire.to_wire(state.politics, Politics.record_schema(), "politics", errors),
		"rng_before": rng_before,
	}
	if not errors.is_empty():
		return ""
	var text := EnvelopeScript.seal_payload(data)
	var check: Envelope = decode(text)
	if not check.is_valid():
		errors.append_array(check.errors)
		return ""
	if not check.state.town.equals(state.town) or check.state.objective != state.objective \
			or check.state.political != state.political or not check.state.rng.equals(state.rng) \
			or _canon(check.state.politics) != _canon(state.politics):
		errors.append("P7 round trip does not reproduce the slot.")
		return ""
	return text


func decode(text: String) -> Variant:
	var result := Envelope.new()
	result.text = text
	var json := JSON.new()
	if text.length() > EnvelopeScript.MAX_FILE_BYTES or json.parse(text) != OK or not json.data is Dictionary:
		return result.fail("Invalid P7 file.")
	var d: Dictionary = json.data
	if not d.get("format") is String or d.format != EnvelopeScript.FORMAT:
		return result.fail("Invalid generation format.")
	if not d.get("envelope_version") is String or d.envelope_version != VERSION or not d.get("run_kind") is String or d.run_kind != POLITICAL_RUN_KIND:
		return result.fail("Unsupported generation version or kind.", true)
	if not PoliticalSlot.SLOTS.has(_scenario) or not d.get("scenario") is String or d.scenario != _scenario:
		return result.fail("Wrong scenario for this slot.", true)
	if not d.has_all(KEYS) or d.size() != KEYS.size() or EnvelopeScript.seal_payload(d) != text:
		return result.fail("Invalid P7 keys, canonical form or checksum.")
	var token: Variant = Wire.from_wire(d.generation, "nat", "generation", result.errors)
	var month: Variant = Wire.from_wire(d.month, "nat", "month", result.errors)
	var objective: Variant = Wire.from_wire(d.objective, OBJECTIVE_SCHEMA, "objective", result.errors)
	var calendar: Variant = Wire.from_wire(d.calendar, Climate.calendar_schema(), "calendar", result.errors)
	var political: Variant = Wire.from_wire(d.political, Politics.values_schema(), "political", result.errors)
	if token == null or month == null or objective == null or calendar == null or political == null or not d.state is Dictionary:
		return result.fail("Invalid generation, month, objective, calendar, political values or town.")
	if not Politics.validate_values(political).is_empty() or not STATUSES.has(objective.status):
		return result.fail("Political values or objective out of range.")
	var slot := PoliticalSlot.start(_scenario, token)
	if not d.run_id is String or not d.state.get("run_id") is String or not d.state.get("month") is String:
		return result.fail("Invalid identity fields.")
	if d.run_id != slot.run_id or d.state.run_id != slot.run_id or d.month != d.state.month:
		return result.fail("Scenario identity mismatch.")
	if Wire.canonical_text(calendar, Climate.calendar_schema()) != Wire.canonical_text(slot.calendar, Climate.calendar_schema()) \
			or not Climate.validate_calendar(calendar).is_empty():
		return result.fail("Calendar does not match this slot.")
	var unsupported := P4Envelope._unsupported_inner_version(d.state)
	if unsupported.is_empty():
		unsupported = _unsupported_rng(d.rng)
	if unsupported.is_empty():
		unsupported = _unsupported_rng(d.rng_before)
	if not unsupported.is_empty():
		return result.fail(unsupported, true)
	var rng_errors: Array[String] = []
	var rng := RngScript.from_dict(d.rng, rng_errors)
	if rng == null or rng.to_dict() != d.rng:
		return result.fail("Invalid political stream.")
	if month < 1 or Climate.view(slot.calendar, month).is_empty():
		return result.fail("Calendar month out of range.")
	if not _same(d.climate, Climate.view(slot.calendar, month)):
		return result.fail("Revealed climate does not match the calendar.")
	if d.outcome == null:
		if d.previous != null or d.outcome_climate != null or d.politics != null or d.rng_before != null \
				or d.state != slot.town.to_dict() or objective != slot.objective or political != slot.political \
				or not rng.equals(slot.rng):
			return result.fail("Invalid opening or restart.")
	else:
		if month < 2 or d.politics == null or d.rng_before == null or d.previous == null:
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
		# Stream: the fixed stream advanced by one roll per earlier sealed month.
		var before := RngScript.from_dict(d.rng_before, rng_errors)
		var expected_before := slot.rng.duplicate_rng()
		for i in elapsed - 1:
			Politics.draw_roll(expected_before)
		if before == null or before.to_dict() != d.rng_before or not before.equals(expected_before):
			return result.fail("Political stream before the Seal does not match this attempt.")
		var saved: Variant = Wire.from_wire(d.politics, Politics.record_schema(), "politics", result.errors)
		if saved == null:
			return result.fail("Invalid political record.")
		var values_before := {"legitimacy": saved.legitimacy_before, "unrest": saved.unrest_before}
		if not Politics.validate_values(values_before).is_empty() or (elapsed == 1 and values_before != slot.political):
			return result.fail("Political values before the Seal are invalid.")
		var replayed := before.duplicate_rng()
		var expected := Politics.resolve(values_before, outcome.record, replayed)
		if _canon(expected) != _canon(saved):
			return result.fail("Political record does not match the saved month and stream.")
		if not replayed.equals(rng):
			return result.fail("Political stream after the Seal does not match one roll.")
		if political != Politics.values_after(expected):
			return result.fail("Political values do not match the saved month.")
		var previous: Variant = Wire.from_wire(d.previous, OBJECTIVE_SCHEMA, "previous", result.errors)
		if previous == null or previous.status != "active" or previous.met >= PoliticalSlot.SAFE_MONTHS or previous.met > elapsed - 1 \
				or (_scenario != "crisis" and previous.met != 0) or (elapsed == 1 and previous != slot.objective):
			return result.fail("Invalid previous objective.")
		if objective != PoliticalSlot.advance_objective(_scenario, previous, expected):
			return result.fail("Objective does not match the saved month.")
		slot.town = town
		slot.previous = previous
		slot.objective = objective
		slot.political = political
		slot.politics = expected
		slot.rng = rng
		result.outcome = outcome
	result.state = slot
	result.digest = d.payload_sha256
	return result


## The stream one bounded roll earlier: replayed from the fixed seed. null when
## the stream has not drawn.
static func _rewound(rng: RngScript) -> Variant:
	if rng.get_draw_count() < 1:
		return null
	var probe := RngScript.from_seed(PoliticalSlot.POLITICAL_SEED, PoliticalSlot.POLITICAL_STREAM)
	var previous := probe.duplicate_rng()
	while probe.get_draw_count() < rng.get_draw_count():
		previous = probe.duplicate_rng()
		Politics.draw_roll(probe)
	return previous.to_dict() if probe.equals(rng) else null


## Unsupported political stream algorithm or version (a stream from a future
## generator is never reinterpreted).
static func _unsupported_rng(data: Variant) -> String:
	if typeof(data) != TYPE_DICTIONARY:
		return ""
	var algorithm: Variant = data.get("algorithm")
	if typeof(algorithm) == TYPE_STRING and algorithm != RngScript.ALGORITHM:
		return "unsupported political rng algorithm '%s'" % algorithm
	var version: Variant = data.get("version")
	if typeof(version) == TYPE_STRING and version != str(RngScript.VERSION):
		return "unsupported political rng version '%s'" % version
	return ""


static func _canon(value: Variant) -> String:
	return JSON.stringify(value, "", true)


## Saved wire value equals the recomputed climate view exactly.
static func _same(saved: Variant, view: Dictionary) -> bool:
	var canonical := Wire.canonical_text(view, Climate.view_schema())
	return not canonical.is_empty() and JSON.stringify(saved, "", true) == canonical
