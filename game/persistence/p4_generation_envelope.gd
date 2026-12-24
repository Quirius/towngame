class_name P4GenerationEnvelope
extends RefCounted
## One saved P4 generation file and its strict decoder.
##
## File text = canonical JSON (sorted keys, no indentation) of:
##   format            "towngame.generation" (shared with P1-P3)
##   envelope_version  "4"   (P1 files are "1", P2 "2", P3 "3")
##   run_kind          "p4_projects"
##   run_id, month, generation   header copies of the state's identity
##   state             complete P4MonthState.to_dict()
##   outcome           outcome of the resolution that produced this generation
##                     (P4Rules.outcome_schema()); null for generation 0
##   payload_sha256    SHA-256 (lowercase hex) of the canonical JSON of every
##                     other key (same scheme as GenerationEnvelope)
## Every integer is a decimal string; no JSON numbers anywhere.
##
## Classification: VALID, CORRUPT (ignored with a diagnostic) or UNSUPPORTED (a
## recognisable generation file this decoder must not load: any P1, P2 or P3
## file, other envelope versions, run kinds, P4 state schema or RNG versions;
## callers fail closed). The P1, P2 and P3 decoders already classify
## envelope_version "4" as unsupported, so no run kind can silently load or
## reset another. P4 never migrates older saves.
##
## A decoded outcome is verified by recomputing its month record with
## P4Rules.check_outcome(), so a well-sealed but inconsistent record is CORRUPT.

const StateScript := preload("res://domain/p4_month_state.gd")
const RulesScript := preload("res://domain/p4_rules.gd")
const WireScript := preload("res://domain/p4_wire.gd")
const RngScript := preload("res://domain/deterministic_rng.gd")
const MonthStateScript := preload("res://domain/month_state.gd")
const P1EnvelopeScript := preload("res://persistence/generation_envelope.gd")
const P2EnvelopeScript := preload("res://persistence/p2_generation_envelope.gd")
const P3EnvelopeScript := preload("res://persistence/p3_generation_envelope.gd")

const FORMAT := P1EnvelopeScript.FORMAT
const ENVELOPE_VERSION := 4
const RUN_KIND := RulesScript.RUN_KIND
const DIGEST_KEY := P1EnvelopeScript.DIGEST_KEY
const MAX_FILE_BYTES := P1EnvelopeScript.MAX_FILE_BYTES

enum Status { VALID, CORRUPT, UNSUPPORTED }

const _KEYS := ["envelope_version", "format", "generation", "month", "outcome", DIGEST_KEY, "run_id", "run_kind", "state"]

var _status: int = Status.CORRUPT
var _errors: Array[String] = []
var _state: StateScript = null
var _outcome: Dictionary = {}
var _digest: String = ""
var _text: String = ""


func get_status() -> int:
	return _status


func is_valid() -> bool:
	return _status == Status.VALID


func is_unsupported() -> bool:
	return _status == Status.UNSUPPORTED


func get_errors() -> Array[String]:
	return _errors.duplicate()


## Copy of the saved state; null unless valid.
func get_state() -> StateScript:
	return _state.duplicate_state() if _state != null else null


## Copy of the outcome (int values); empty for generation 0.
func get_outcome() -> Dictionary:
	return _outcome.duplicate(true)


func get_digest() -> String:
	return _digest


func get_text() -> String:
	return _text


## Builds the canonical file text for a valid state and its resolver outcome
## (empty outcome for generation 0), decodes it again and compares with the
## inputs. Returns "" and appends to errors on any problem.
static func encode(state: StateScript, outcome: Dictionary, errors: Array[String]) -> String:
	if state == null:
		errors.append("envelope: state is missing")
		return ""
	var problems := state.validate()
	if problems.is_empty() and not _month_matches_generation(state):
		problems.append("month must equal generation + 1")
	if not problems.is_empty():
		for problem in problems:
			errors.append("envelope: " + problem)
		return ""
	var outcome_data: Variant = null
	if state.generation == 0:
		if not outcome.is_empty():
			errors.append("envelope: initial generation cannot have an outcome")
			return ""
	else:
		outcome_data = WireScript.to_wire(outcome, RulesScript.outcome_schema(), "outcome", errors)
		if typeof(outcome_data) == TYPE_NIL:
			return ""
	var payload := {
		"envelope_version": str(ENVELOPE_VERSION),
		"format": FORMAT,
		"generation": str(state.generation),
		"month": str(state.month),
		"outcome": outcome_data,
		"run_id": state.run_id,
		"run_kind": RUN_KIND,
		"state": state.to_dict(),
	}
	var text := P1EnvelopeScript.seal_payload(payload)
	if text.length() > MAX_FILE_BYTES:
		errors.append("envelope: generation file would exceed %d bytes" % MAX_FILE_BYTES)
		return ""
	var check := decode(text)
	if not check.is_valid():
		for problem in check.get_errors():
			errors.append("envelope: " + problem)
		return ""
	if not check._state.equals(state) or _outcome_text(check._outcome) != _outcome_text(outcome):
		errors.append("envelope: round trip does not reproduce state and outcome")
		return ""
	return text


## Canonical file text for payload with its digest (re)computed (tests build
## well-sealed but semantically malformed files with it).
static func seal_payload(payload: Dictionary) -> String:
	return P1EnvelopeScript.seal_payload(payload)


## modifiers: climate modifiers the saved month was resolved with (P6 only;
## empty for every P4 file, which is the historical decoder exactly).
static func decode(text: String, modifiers: Dictionary = {}) -> P4GenerationEnvelope:
	var envelope := P4GenerationEnvelope.new()
	envelope._text = text
	if text.length() > MAX_FILE_BYTES:
		return envelope._fail(Status.CORRUPT, "file too large")
	var json := JSON.new()
	if json.parse(text) != OK:
		return envelope._fail(Status.CORRUPT, "not valid JSON")
	if typeof(json.data) != TYPE_DICTIONARY:
		return envelope._fail(Status.CORRUPT, "not a JSON object")
	var d: Dictionary = json.data
	if typeof(d.get("format")) != TYPE_STRING or d["format"] != FORMAT:
		return envelope._fail(Status.CORRUPT, "not a TownGame generation file")
	var version: Variant = d.get("envelope_version")
	if typeof(version) != TYPE_STRING:
		return envelope._fail(Status.CORRUPT, "envelope_version missing")
	if version == str(P1EnvelopeScript.ENVELOPE_VERSION):
		return envelope._fail(Status.UNSUPPORTED, "P1 generation file (envelope_version '%s'); P4 runs never read or migrate P1 saves" % version)
	if version == str(P2EnvelopeScript.ENVELOPE_VERSION):
		return envelope._fail(Status.UNSUPPORTED, "P2 generation file (envelope_version '%s'); P4 runs never read or migrate P2 saves" % version)
	if version == str(P3EnvelopeScript.ENVELOPE_VERSION):
		return envelope._fail(Status.UNSUPPORTED, "P3 generation file (envelope_version '%s'); P4 runs never read or migrate P3 saves" % version)
	if version != str(ENVELOPE_VERSION):
		return envelope._fail(Status.UNSUPPORTED, "unsupported envelope_version '%s' (expected '%d')" % [version, ENVELOPE_VERSION])
	var run_kind: Variant = d.get("run_kind")
	if typeof(run_kind) != TYPE_STRING:
		return envelope._fail(Status.CORRUPT, "run_kind missing")
	if run_kind != RUN_KIND:
		return envelope._fail(Status.UNSUPPORTED, "unsupported run_kind '%s' (expected '%s')" % [run_kind, RUN_KIND])
	if not _has_exact_keys(d, _KEYS):
		return envelope._fail(Status.CORRUPT, "unexpected or missing envelope keys")
	var digest: Variant = d[DIGEST_KEY]
	if not _is_sha256_hex(digest):
		return envelope._fail(Status.CORRUPT, "malformed payload digest")
	var payload := d.duplicate(true)
	payload.erase(DIGEST_KEY)
	if JSON.stringify(payload, "", true).sha256_text() != digest:
		return envelope._fail(Status.CORRUPT, "payload digest mismatch")
	envelope._digest = digest

	var unsupported := _unsupported_inner_version(d["state"])
	if not unsupported.is_empty():
		return envelope._fail(Status.UNSUPPORTED, unsupported)
	var errors: Array[String] = []
	var state := StateScript.from_dict(d["state"], errors)
	if state == null:
		return envelope._fail_all(errors)
	if d["run_id"] != state.run_id or d["month"] != str(state.month) or d["generation"] != str(state.generation):
		return envelope._fail(Status.CORRUPT, "header identity does not match state")
	if not _month_matches_generation(state):
		return envelope._fail(Status.CORRUPT, "month must equal generation + 1")
	if state.generation == 0:
		if d["outcome"] != null:
			return envelope._fail(Status.CORRUPT, "initial generation cannot have an outcome")
	else:
		var outcome: Variant = WireScript.from_wire(d["outcome"], RulesScript.outcome_schema(), "outcome", errors)
		if typeof(outcome) == TYPE_NIL:
			return envelope._fail_all(errors)
		errors = RulesScript.check_outcome(outcome, state, modifiers)
		if not errors.is_empty():
			return envelope._fail_all(errors)
		envelope._outcome = outcome
	envelope._state = state
	envelope._status = Status.VALID
	return envelope


func _fail(status: int, message: String) -> P4GenerationEnvelope:
	_status = status
	_errors.append(message)
	_state = null
	_outcome = {}
	return self


func _fail_all(messages: Array[String]) -> P4GenerationEnvelope:
	if messages.is_empty():
		messages = ["invalid generation content"]
	_fail(Status.CORRUPT, messages[0])
	for i in range(1, messages.size()):
		_errors.append(messages[i])
	return self


static func _month_matches_generation(state: StateScript) -> bool:
	return state.generation < MonthStateScript.INT64_MAX and state.month == state.generation + 1


## Canonical outcome text for round-trip comparison ("" for generation 0).
static func _outcome_text(outcome: Dictionary) -> String:
	if outcome.is_empty():
		return ""
	return WireScript.canonical_text(outcome, RulesScript.outcome_schema())


## Non-empty message when the state or RNG carries a recognisable but
## unsupported format, version or run kind marker.
static func _unsupported_inner_version(state_data: Variant) -> String:
	if typeof(state_data) != TYPE_DICTIONARY:
		return ""
	var format: Variant = state_data.get("format")
	if typeof(format) == TYPE_STRING and format != StateScript.FORMAT:
		return "unsupported state format '%s'" % format
	var schema: Variant = state_data.get("schema_version")
	if typeof(schema) == TYPE_STRING and schema != str(StateScript.SCHEMA_VERSION):
		return "unsupported p4_month_state schema_version '%s'" % schema
	var run_kind: Variant = state_data.get("run_kind")
	if typeof(run_kind) == TYPE_STRING and run_kind != RUN_KIND:
		return "unsupported state run_kind '%s'" % run_kind
	var rng_data: Variant = state_data.get("rng")
	if typeof(rng_data) == TYPE_DICTIONARY:
		var algorithm: Variant = rng_data.get("algorithm")
		if typeof(algorithm) == TYPE_STRING and algorithm != RngScript.ALGORITHM:
			return "unsupported rng algorithm '%s'" % algorithm
		var rng_version: Variant = rng_data.get("version")
		if typeof(rng_version) == TYPE_STRING and rng_version != str(RngScript.VERSION):
			return "unsupported rng version '%s'" % rng_version
	return ""


static func _has_exact_keys(d: Dictionary, keys: Array) -> bool:
	if d.size() != keys.size():
		return false
	for key in keys:
		if not d.has(key):
			return false
	return true


static func _is_sha256_hex(value: Variant) -> bool:
	if typeof(value) != TYPE_STRING:
		return false
	var s: String = value
	if s.length() != 64:
		return false
	for i in s.length():
		var c := s.unicode_at(i)
		if not ((c >= 48 and c <= 57) or (c >= 97 and c <= 102)):
			return false
	return true
