class_name GenerationEnvelope
extends RefCounted
## One saved generation file (P1 contract) and its strict decoder.
##
## File text = canonical JSON (sorted keys, no indentation) of:
##   format            "towngame.generation"
##   envelope_version  "1"
##   run_id, month, generation   header copies of the state's identity
##   state             complete MonthState.to_dict() (fixture values + RNG)
##   outcome           outcome summary of the resolution that produced this
##                     generation; null for the initial generation 0
##   payload_sha256    SHA-256 (lowercase hex) of the canonical JSON of every
##                     other key
## Every integer is a decimal string; no JSON numbers anywhere.
##
## decode() classifies a text as VALID, CORRUPT (ignore with a diagnostic) or
## UNSUPPORTED (a recognisable generation file of another envelope, schema or
## RNG version; callers must fail closed instead of falling back).

const MonthStateScript := preload("res://domain/month_state.gd")
const RulesScript := preload("res://domain/fixture_rules.gd")
const RngScript := preload("res://domain/deterministic_rng.gd")

const FORMAT := "towngame.generation"
const ENVELOPE_VERSION := 1
const DIGEST_KEY := "payload_sha256"
const MAX_FILE_BYTES := 1048576

enum Status { VALID, CORRUPT, UNSUPPORTED }

const _KEYS := ["format", "envelope_version", "run_id", "month", "generation", "state", "outcome", DIGEST_KEY]
const _OUTCOME_KEYS := ["from_month", "to_month", "generation", "rolls", "roll_sum", "draws_used", "changes"]
const _OUTCOME_INT_KEYS := ["from_month", "to_month", "generation", "roll_sum", "draws_used"]
const _CHANGE_KEYS := ["id", "from", "to"]

var _status: int = Status.CORRUPT
var _errors: Array[String] = []
var _state: MonthStateScript = null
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
func get_state() -> MonthStateScript:
	return _state.duplicate_state() if _state != null else null


## Copy of the outcome summary (int values); empty for generation 0.
func get_outcome() -> Dictionary:
	return _outcome.duplicate(true)


func get_digest() -> String:
	return _digest


func get_text() -> String:
	return _text


## Builds the canonical file text for a valid state and its resolver outcome
## (empty outcome for generation 0). The text is decoded again and compared
## with the inputs before it is returned. Returns "" and appends to errors on
## any problem, including a malformed or inconsistent outcome.
static func encode(state: MonthStateScript, outcome: Dictionary, errors: Array[String]) -> String:
	if state == null:
		errors.append("envelope: state is missing")
		return ""
	var problems := state.validate()
	if problems.is_empty():
		problems = RulesScript.validate_state(state)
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
		outcome_data = _outcome_to_dict(outcome, errors)
		if outcome_data == null:
			return ""
	var payload := {
		"format": FORMAT,
		"envelope_version": str(ENVELOPE_VERSION),
		"run_id": state.run_id,
		"month": str(state.month),
		"generation": str(state.generation),
		"state": state.to_dict(),
		"outcome": outcome_data,
	}
	var text := seal_payload(payload)
	var check := decode(text)
	if not check.is_valid():
		for problem in check.get_errors():
			errors.append("envelope: " + problem)
		return ""
	if not check._state.equals(state) or check._outcome != outcome:
		errors.append("envelope: round trip does not reproduce state and outcome")
		return ""
	return text


## Canonical file text for payload with its digest (re)computed. Exposed so
## tests can build well-sealed but semantically malformed files.
static func seal_payload(payload: Dictionary) -> String:
	var sealed := payload.duplicate(true)
	sealed.erase(DIGEST_KEY)
	sealed[DIGEST_KEY] = JSON.stringify(sealed, "", true).sha256_text()
	return JSON.stringify(sealed, "", true)


static func decode(text: String) -> GenerationEnvelope:
	var envelope := GenerationEnvelope.new()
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
	if version != str(ENVELOPE_VERSION):
		return envelope._fail(Status.UNSUPPORTED, "unsupported envelope_version '%s' (expected '%d')" % [version, ENVELOPE_VERSION])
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
	var state := MonthStateScript.from_dict(d["state"], errors)
	if state == null:
		return envelope._fail_all(errors)
	errors = RulesScript.validate_state(state)
	if not errors.is_empty():
		return envelope._fail_all(errors)
	if d["run_id"] != state.run_id or d["month"] != str(state.month) or d["generation"] != str(state.generation):
		return envelope._fail(Status.CORRUPT, "header identity does not match state")
	if not _month_matches_generation(state):
		return envelope._fail(Status.CORRUPT, "month must equal generation + 1")
	if state.generation == 0:
		if d["outcome"] != null:
			return envelope._fail(Status.CORRUPT, "initial generation cannot have an outcome")
	else:
		var outcome: Variant = _outcome_from_dict(d["outcome"], state, errors)
		if outcome == null:
			return envelope._fail_all(errors)
		envelope._outcome = outcome
	envelope._state = state
	envelope._status = Status.VALID
	return envelope


func _fail(status: int, message: String) -> GenerationEnvelope:
	_status = status
	_errors.append(message)
	_state = null
	_outcome = {}
	return self


func _fail_all(messages: Array[String]) -> GenerationEnvelope:
	if messages.is_empty():
		messages = ["invalid generation content"]
	_fail(Status.CORRUPT, messages[0])
	for i in range(1, messages.size()):
		_errors.append(messages[i])
	return self


static func _month_matches_generation(state: MonthStateScript) -> bool:
	return state.generation < MonthStateScript.INT64_MAX and state.month == state.generation + 1


## Non-empty message when the state or RNG carries a recognisable but
## unsupported version marker.
static func _unsupported_inner_version(state_data: Variant) -> String:
	if typeof(state_data) != TYPE_DICTIONARY:
		return ""
	var schema: Variant = state_data.get("schema_version")
	if typeof(schema) == TYPE_STRING and schema != str(MonthStateScript.SCHEMA_VERSION):
		return "unsupported month_state schema_version '%s'" % schema
	var rng_data: Variant = state_data.get("rng")
	if typeof(rng_data) == TYPE_DICTIONARY:
		var algorithm: Variant = rng_data.get("algorithm")
		if typeof(algorithm) == TYPE_STRING and algorithm != RngScript.ALGORITHM:
			return "unsupported rng algorithm '%s'" % algorithm
		var rng_version: Variant = rng_data.get("version")
		if typeof(rng_version) == TYPE_STRING and rng_version != str(RngScript.VERSION):
			return "unsupported rng version '%s'" % rng_version
	return ""


## Resolver outcome (int values) -> serialized form (decimal strings).
static func _outcome_to_dict(outcome: Dictionary, errors: Array[String]) -> Variant:
	if not _has_exact_keys(outcome, _OUTCOME_KEYS):
		errors.append("outcome: unexpected or missing keys")
		return null
	var data := {}
	for key in _OUTCOME_INT_KEYS:
		if typeof(outcome[key]) != TYPE_INT:
			errors.append("outcome: '%s' must be an int" % key)
			return null
		data[key] = str(outcome[key])
	if typeof(outcome["rolls"]) != TYPE_ARRAY or typeof(outcome["changes"]) != TYPE_ARRAY:
		errors.append("outcome: rolls and changes must be arrays")
		return null
	var rolls := []
	for roll in outcome["rolls"]:
		if typeof(roll) != TYPE_INT:
			errors.append("outcome: rolls must be ints")
			return null
		rolls.append(str(roll))
	var changes := []
	for change in outcome["changes"]:
		if typeof(change) != TYPE_DICTIONARY or not _has_exact_keys(change, _CHANGE_KEYS):
			errors.append("outcome: malformed change entry")
			return null
		if typeof(change["id"]) != TYPE_STRING or typeof(change["from"]) != TYPE_INT or typeof(change["to"]) != TYPE_INT:
			errors.append("outcome: malformed change entry")
			return null
		changes.append({"id": change["id"], "from": str(change["from"]), "to": str(change["to"])})
	data["rolls"] = rolls
	data["changes"] = changes
	return data


## Serialized outcome -> int values, checked against the generation's state.
static func _outcome_from_dict(data: Variant, state: MonthStateScript, errors: Array[String]) -> Variant:
	if typeof(data) != TYPE_DICTIONARY or not _has_exact_keys(data, _OUTCOME_KEYS):
		errors.append("outcome: unexpected or missing keys")
		return null
	var d: Dictionary = data
	var ints := {}
	for key in _OUTCOME_INT_KEYS:
		var parsed := MonthStateScript.parse_int64(d[key])
		if parsed.is_empty():
			errors.append("outcome: '%s' must be a 64-bit decimal string" % key)
			return null
		ints[key] = parsed[0]
	if typeof(d["rolls"]) != TYPE_ARRAY or typeof(d["changes"]) != TYPE_ARRAY:
		errors.append("outcome: rolls and changes must be arrays")
		return null

	var rolls: Array[int] = []
	var roll_sum := 0
	for item in d["rolls"]:
		var roll := MonthStateScript.parse_int64(item)
		if roll.is_empty() or roll[0] < RulesScript.ROLL_MIN or roll[0] > RulesScript.ROLL_MAX:
			errors.append("outcome: roll outside %d..%d" % [RulesScript.ROLL_MIN, RulesScript.ROLL_MAX])
			return null
		rolls.append(roll[0])
		roll_sum += roll[0]

	var required := RulesScript.required_ids()
	var changes: Array[Dictionary] = []
	var previous_id := ""
	for item in d["changes"]:
		if typeof(item) != TYPE_DICTIONARY or not _has_exact_keys(item, _CHANGE_KEYS):
			errors.append("outcome: malformed change entry")
			return null
		var id: Variant = item["id"]
		if typeof(id) != TYPE_STRING or not required.has(id):
			errors.append("outcome: change for unknown id")
			return null
		if id <= previous_id:
			errors.append("outcome: changes not in strictly increasing id order")
			return null
		var from := MonthStateScript.parse_int64(item["from"])
		var to := MonthStateScript.parse_int64(item["to"])
		if from.is_empty() or to.is_empty() or from[0] == to[0]:
			errors.append("outcome: malformed change values for '%s'" % id)
			return null
		if to[0] != state.fixture_values[id]:
			errors.append("outcome: change for '%s' does not match saved state" % id)
			return null
		changes.append({"id": id, "from": from[0], "to": to[0]})
		previous_id = id

	if ints["to_month"] != state.month or ints["from_month"] != state.month - 1 or ints["generation"] != state.generation:
		errors.append("outcome: month/generation do not match saved state")
		return null
	if ints["roll_sum"] != roll_sum:
		errors.append("outcome: roll_sum does not match rolls")
		return null
	if rolls.size() != state.fixture_values[RulesScript.ROLL_COUNT_ID]:
		errors.append("outcome: roll count does not match '%s'" % RulesScript.ROLL_COUNT_ID)
		return null
	if ints["draws_used"] < rolls.size() or ints["draws_used"] > state.rng.get_draw_count():
		errors.append("outcome: draws_used inconsistent with rolls and rng")
		return null
	return {
		"from_month": ints["from_month"],
		"to_month": ints["to_month"],
		"generation": ints["generation"],
		"rolls": rolls,
		"roll_sum": roll_sum,
		"draws_used": ints["draws_used"],
		"changes": changes,
	}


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
