extends "res://persistence/generation_codec.gd"
## One canonical, checksummed version 9 file per P9 slot generation. It holds
## the P8 content (town, precommitted calendar, revealed climate, last
## outcome with its climate, objective before and after the Seal, political
## values, record and stream before and after, the open month's crises, the
## crisis record and the event stream before and after) plus the governing
## policies in force, each family's eligibility month, the policy memory and
## the policy record of the last sealed month, all in one atomic file.
##
## Decoding recomputes everything it can from the fixed slot opening:
##   * the policy record from its own stances, eligibility and memory before
##     the Seal and the planned stances, which must have been allowed;
##   * the month through the full P4 decoder with the climate, the crises
##     and the policies it was resolved with (P9Policy.modifiers);
##   * the political record from the saved month, the policy grievance and
##     the political stream exactly as P7 (one roll per earlier Seal);
##   * the event stream and crisis transition exactly as P8;
##   * the policies, eligibility and memory of the open month, the values
##     and the objective must follow from those records;
##   * the first sealed month must start from the fixed opening.
## A relabelled, rerolled, resealed or inconsistent file fails; files of any
## other version or kind are unsupported (never read, migrated or replaced).
const PolicySlot := preload("res://domain/p9_state.gd")
const P7Slot := preload("res://domain/p7_state.gd")
const Policy := preload("res://domain/p9_policy.gd")
const Crises := preload("res://domain/p8_crises.gd")
const Politics := preload("res://domain/p7_politics.gd")
const Climate := preload("res://domain/p6_climate.gd")
const Wire := preload("res://domain/p4_wire.gd")
const Rules := preload("res://domain/p4_rules.gd")
const RngScript := preload("res://domain/deterministic_rng.gd")
const P4Envelope := preload("res://persistence/p4_generation_envelope.gd")
const CrisisCodec := preload("res://persistence/p8_generation_codec.gd")
const VERSION := "9"
const POLICY_RUN_KIND := "p9_policies"
const KEYS := ["format", "envelope_version", "run_kind", "run_id", "scenario", "generation", "month", "calendar",
	"climate", "state", "outcome", "outcome_climate", "previous", "objective", "political", "politics", "rng",
	"rng_before", "crises", "crisis", "events", "events_before", "policy", "eligible", "memory", "policy_record",
	"payload_sha256"]
const OBJECTIVE_SCHEMA := {"met": "nat", "status": "id"}
const STATUSES := ["active", "complete", "overthrown"]

var _scenario: String
## P11 hooks, neutral by default so P9 and P10 files decode exactly as before:
## extra Food in the fixed opening (Legacy Preparedness) and the exact extra
## P4 modifier keys the last sealed month was resolved with (Legacy talents).
var start_food: int = 0
var extra_modifiers: Dictionary = {}


class Envelope:
	var state: PolicySlot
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

	func get_state() -> PolicySlot:
		return state.duplicate_state() as PolicySlot if state != null else null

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
	return POLICY_RUN_KIND


func encode(state: Variant, outcome: Dictionary, errors: Array[String]) -> String:
	if not state is PolicySlot or state.scenario != _scenario or state.town == null or state.rng == null or state.events == null:
		errors.append("Expected a matching P9 slot.")
		return ""
	var current: Dictionary = state.climate()
	var resolved: Dictionary = state.resolved_climate()
	if current.is_empty() or (not outcome.is_empty() and resolved.is_empty()):
		errors.append("Calendar month out of range.")
		return ""
	if outcome.is_empty() != state.politics.is_empty() or outcome.is_empty() != state.crisis.is_empty() \
			or outcome.is_empty() != state.policy_record.is_empty():
		errors.append("Political, crisis or policy record does not match the outcome.")
		return ""
	var rng_before: Variant = null
	var events_before: Variant = null
	if not outcome.is_empty():
		rng_before = CrisisCodec._rewound(state.rng)
		events_before = CrisisCodec._rewound_events(state.events)
		if rng_before == null or events_before == null:
			errors.append("A random stream has no previous Seal.")
			return ""
	var data := {
		"format": EnvelopeScript.FORMAT, "envelope_version": VERSION, "run_kind": POLICY_RUN_KIND,
		"scenario": _scenario, "run_id": state.run_id, "generation": str(state.generation),
		"month": str(state.town.month), "state": state.town.to_dict(),
		"calendar": Wire.to_wire(state.calendar, Climate.calendar_schema(), "calendar", errors),
		"climate": Wire.to_wire(current, Climate.view_schema(), "climate", errors),
		"objective": Wire.to_wire(state.objective, OBJECTIVE_SCHEMA, "objective", errors),
		"political": Wire.to_wire(state.political, Politics.values_schema(), "political", errors),
		"rng": state.rng.to_dict(),
		"crises": Wire.to_wire(state.crises, Crises.crises_schema(), "crises", errors),
		"events": state.events.to_dict(),
		"policy": Wire.to_wire(state.policy, Policy.stances_schema(), "policy", errors),
		"eligible": Wire.to_wire(state.eligible, Policy.eligible_schema(), "eligible", errors),
		"memory": Wire.to_wire(state.memory, Policy.memory_schema(), "memory", errors),
		"previous": null if outcome.is_empty() else Wire.to_wire(state.previous, OBJECTIVE_SCHEMA, "previous", errors),
		"outcome": null if outcome.is_empty() else Wire.to_wire(outcome, Rules.outcome_schema(), "outcome", errors),
		"outcome_climate": null if outcome.is_empty() else Wire.to_wire(resolved, Climate.view_schema(), "outcome_climate", errors),
		"politics": null if outcome.is_empty() else Wire.to_wire(state.politics, Politics.record_schema(), "politics", errors),
		"crisis": null if outcome.is_empty() else Wire.to_wire(state.crisis, Crises.record_schema(), "crisis", errors),
		"policy_record": null if outcome.is_empty() else Wire.to_wire(state.policy_record, Policy.record_schema(), "policy_record", errors),
		"rng_before": rng_before,
		"events_before": events_before,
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
			or _canon(check.state.politics) != _canon(state.politics) or _canon(check.state.crises) != _canon(state.crises) \
			or _canon(check.state.crisis) != _canon(state.crisis) or not check.state.events.equals(state.events) \
			or _canon(check.state.policy) != _canon(state.policy) or _canon(check.state.eligible) != _canon(state.eligible) \
			or _canon(check.state.memory) != _canon(state.memory) or _canon(check.state.policy_record) != _canon(state.policy_record):
		errors.append("P9 round trip does not reproduce the slot.")
		return ""
	return text


func decode(text: String) -> Variant:
	var result := Envelope.new()
	result.text = text
	var json := JSON.new()
	if text.length() > EnvelopeScript.MAX_FILE_BYTES or json.parse(text) != OK or not json.data is Dictionary:
		return result.fail("Invalid P9 file.")
	var d: Dictionary = json.data
	if not d.get("format") is String or d.format != EnvelopeScript.FORMAT:
		return result.fail("Invalid generation format.")
	if not d.get("envelope_version") is String or d.envelope_version != VERSION or not d.get("run_kind") is String or d.run_kind != POLICY_RUN_KIND:
		return result.fail("Unsupported generation version or kind.", true)
	if not PolicySlot.POLICY_SETTLEMENTS.has(_scenario) or not d.get("scenario") is String or d.scenario != _scenario:
		return result.fail("Wrong scenario for this slot.", true)
	if not d.has_all(KEYS) or d.size() != KEYS.size() or EnvelopeScript.seal_payload(d) != text:
		return result.fail("Invalid P9 keys, canonical form or checksum.")
	var token: Variant = Wire.from_wire(d.generation, "nat", "generation", result.errors)
	var month: Variant = Wire.from_wire(d.month, "nat", "month", result.errors)
	var objective: Variant = Wire.from_wire(d.objective, OBJECTIVE_SCHEMA, "objective", result.errors)
	var calendar: Variant = Wire.from_wire(d.calendar, Climate.calendar_schema(), "calendar", result.errors)
	var political: Variant = Wire.from_wire(d.political, Politics.values_schema(), "political", result.errors)
	var crises: Variant = Wire.from_wire(d.crises, Crises.crises_schema(), "crises", result.errors)
	var policy: Variant = Wire.from_wire(d.policy, Policy.stances_schema(), "policy", result.errors)
	var eligible: Variant = Wire.from_wire(d.eligible, Policy.eligible_schema(), "eligible", result.errors)
	var memory: Variant = Wire.from_wire(d.memory, Policy.memory_schema(), "memory", result.errors)
	if token == null or month == null or objective == null or calendar == null or political == null or crises == null \
			or policy == null or eligible == null or memory == null or not d.state is Dictionary:
		return result.fail("Invalid generation, month, objective, calendar, political values, crises, policies or town.")
	if not Politics.validate_values(political).is_empty() or not STATUSES.has(objective.status):
		return result.fail("Political values or objective out of range.")
	var slot := PolicySlot.establish(_scenario, token)
	if start_food > 0:
		slot.town.stocks["food"] += start_food
	if not d.run_id is String or not d.state.get("run_id") is String or not d.state.get("month") is String:
		return result.fail("Invalid identity fields.")
	if d.run_id != slot.run_id or d.state.run_id != slot.run_id or d.month != d.state.month:
		return result.fail("Scenario identity mismatch.")
	if Wire.canonical_text(calendar, Climate.calendar_schema()) != Wire.canonical_text(slot.calendar, Climate.calendar_schema()) \
			or not Climate.validate_calendar(calendar).is_empty():
		return result.fail("Calendar does not match this slot.")
	var unsupported := P4Envelope._unsupported_inner_version(d.state)
	for stream in [d.rng, d.rng_before, d.events, d.events_before]:
		if unsupported.is_empty():
			unsupported = CrisisCodec._unsupported_rng(stream)
	if not unsupported.is_empty():
		return result.fail(unsupported, true)
	var rng_errors: Array[String] = []
	var rng := RngScript.from_dict(d.rng, rng_errors)
	var events := RngScript.from_dict(d.events, rng_errors)
	if rng == null or rng.to_dict() != d.rng or events == null or events.to_dict() != d.events:
		return result.fail("Invalid political or event stream.")
	if month < 1 or Climate.view(slot.calendar, month).is_empty():
		return result.fail("Calendar month out of range.")
	if not _same(d.climate, Climate.view(slot.calendar, month)):
		return result.fail("Revealed climate does not match the calendar.")
	var index := Climate.month_index(slot.calendar, month)
	if not Crises.validate_active(crises, index).is_empty():
		return result.fail("Crises of the open month are invalid.")
	if not Policy.validate_stances(policy).is_empty() or not Policy.validate_memory(memory).is_empty() \
			or not Policy.validate_eligible(eligible, index, slot.calendar.origin).is_empty():
		return result.fail("Policies, eligibility or policy memory of the open month are invalid.")
	if d.outcome == null:
		if d.previous != null or d.outcome_climate != null or d.politics != null or d.rng_before != null \
				or d.crisis != null or d.events_before != null or d.policy_record != null or d.state != slot.town.to_dict() \
				or objective != slot.objective or political != slot.political or not rng.equals(slot.rng) \
				or not events.equals(slot.events) or _canon(crises) != _canon(slot.crises) or _canon(policy) != _canon(slot.policy) \
				or _canon(eligible) != _canon(slot.eligible) or _canon(memory) != _canon(slot.memory):
			return result.fail("Invalid opening or restart.")
	else:
		if month < 2 or d.politics == null or d.rng_before == null or d.previous == null or d.crisis == null \
				or d.events_before == null or d.policy_record == null:
			return result.fail("Invalid scenario timeline.")
		var resolved := Climate.view(slot.calendar, month - 1)
		if not _same(d.outcome_climate, resolved):
			return result.fail("Resolved climate does not match the calendar.")
		var saved_crisis: Variant = Wire.from_wire(d.crisis, Crises.record_schema(), "crisis", result.errors)
		if saved_crisis == null:
			return result.fail("Invalid crisis record.")
		var resolved_index := Climate.month_index(slot.calendar, month - 1)
		var active: Array = saved_crisis.active
		if saved_crisis.index != resolved_index or not Crises.validate_active(active, resolved_index).is_empty():
			return result.fail("Crises of the sealed month are invalid.")
		# Policy record: its own state before the Seal must be valid, the plan
		# must have been allowed, and it must recompute exactly.
		var saved_policy: Variant = Wire.from_wire(d.policy_record, Policy.record_schema(), "policy_record", result.errors)
		if saved_policy == null or saved_policy.index != resolved_index:
			return result.fail("Invalid policy record.")
		var memory_before := Policy.memory_before(saved_policy)
		if not Policy.validate_stances(saved_policy.before).is_empty() or not Policy.validate_memory(memory_before).is_empty() \
				or not Policy.validate_eligible(saved_policy.eligible_before, resolved_index, slot.calendar.origin).is_empty() \
				or not Policy.plan_errors(saved_policy.before, saved_policy.eligible_before, resolved_index, saved_policy.plan).is_empty():
			return result.fail("Policies before the Seal are invalid or the planned change was not allowed.")
		var expected_policy := Policy.transition(saved_policy.before, saved_policy.eligible_before, memory_before, saved_policy.plan, resolved_index)
		if _canon(expected_policy) != _canon(saved_policy):
			return result.fail("Policy record does not follow from its own stances and memory.")
		# The complete P4 decoder recomputes the month with these exact modifiers.
		var modifiers := Policy.modifiers(Crises.modifiers(Climate.modifiers(resolved), active), saved_policy.plan)
		if not extra_modifiers.is_empty():
			modifiers.merge(extra_modifiers)
		var inner := P4Envelope.decode(P4Envelope.seal_payload({
			"format": d.format, "envelope_version": str(P4Envelope.ENVELOPE_VERSION),
			"run_kind": P4Envelope.RUN_KIND, "run_id": d.run_id, "month": d.month,
			"generation": d.state.get("generation"), "state": d.state, "outcome": d.outcome,
		}), modifiers)
		if not inner.is_valid():
			return result.fail(inner.get_errors()[0], inner.is_unsupported())
		var town := inner.get_state()
		var outcome := inner.get_outcome()
		var elapsed := town.month - slot.town.month
		if elapsed < 1 or elapsed > token or town.fixture_inputs != slot.town.fixture_inputs or not town.rng.equals(slot.town.rng):
			return result.fail("Invalid scenario timeline or rules.")
		if elapsed == 1 and (outcome.record.opening != slot.town.to_opening() or _canon(active) != _canon(slot.crises)
				or _canon(saved_policy.before) != _canon(slot.policy) or _canon(saved_policy.eligible_before) != _canon(slot.eligible)
				or _canon(memory_before) != _canon(slot.memory)):
			return result.fail("First month does not start from the fixed opening.")
		# Political stream: the fixed stream advanced by one roll per earlier sealed month.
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
		var expected := Policy.resolve_politics(values_before, outcome.record, expected_policy.grievance, replayed)
		if _canon(expected) != _canon(saved):
			return result.fail("Political record does not match the saved month, policies and stream.")
		if not replayed.equals(rng):
			return result.fail("Political stream after the Seal does not match one roll.")
		if political != Politics.values_after(expected):
			return result.fail("Political values do not match the saved month.")
		# Policies of the open month: the sealed stances, eligibility and memory after.
		if _canon(policy) != _canon(saved_policy.plan) or _canon(eligible) != _canon(saved_policy.eligible_after) \
				or _canon(memory) != _canon(Policy.memory_after(saved_policy)):
			return result.fail("Policies of the open month do not follow from the sealed month.")
		# Event stream: the fixed stream advanced by one generation per earlier sealed month.
		var events_start := RngScript.from_dict(d.events_before, rng_errors)
		var expected_events := slot.events.duplicate_rng()
		for i in elapsed - 1:
			Crises.skip_generation(expected_events)
		if events_start == null or events_start.to_dict() != d.events_before or not events_start.equals(expected_events):
			return result.fail("Event stream before the Seal does not match this attempt.")
		var replayed_events := events_start.duplicate_rng()
		var turn := Crises.transition(active, resolved_index, town, replayed_events, PolicySlot.allows_policy_crises(_scenario))
		if _canon(turn.record) != _canon(saved_crisis):
			return result.fail("Crisis record does not match the saved month and stream.")
		if _canon(turn.crises) != _canon(crises):
			return result.fail("Crises of the open month do not follow from the sealed month.")
		if not replayed_events.equals(events):
			return result.fail("Event stream after the Seal does not match one generation.")
		var previous: Variant = Wire.from_wire(d.previous, OBJECTIVE_SCHEMA, "previous", result.errors)
		if previous == null or previous.status != "active" or previous.met > P7Slot.SAFE_MONTHS or previous.met > elapsed - 1 \
				or (_scenario != "governance" and previous.met != 0) or (elapsed == 1 and previous != slot.objective):
			return result.fail("Invalid previous objective.")
		if objective != PolicySlot.advance_policy_objective(_scenario, previous, expected, active, turn.crises, town.stocks["coin"]):
			return result.fail("Objective does not match the saved month.")
		slot.town = town
		slot.previous = previous
		slot.objective = objective
		slot.political = political
		slot.politics = expected
		slot.rng = rng
		slot.crisis = turn.record
		slot.events = events
		slot.policy_record = expected_policy
		result.outcome = outcome
	slot.crises = crises
	slot.policy = policy
	slot.eligible = eligible
	slot.memory = memory
	result.state = slot
	result.digest = d.payload_sha256
	return result


static func _canon(value: Variant) -> String:
	return JSON.stringify(value, "", true)


## Saved wire value equals the recomputed climate view exactly.
static func _same(saved: Variant, view: Dictionary) -> bool:
	var canonical := Wire.canonical_text(view, Climate.view_schema())
	return not canonical.is_empty() and JSON.stringify(saved, "", true) == canonical
