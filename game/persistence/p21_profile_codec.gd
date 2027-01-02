extends "res://persistence/p20_profile_codec.gd"
## One canonical, checksummed version 21 file per generation of the fresh
## P21 Legacy profile ledger (user://towngame/p21/profile). The ledger is
## exactly P20's (seven talents, awards once per run record with the Ambition
## reward and the difficulty, purchases of the next rank at its price,
## Ambition tiers and the two achievements folded from the awards:
## P20ProfileCodec.p20_fold, unchanged); only the version, kind and identity
## (p21-legacy-<profile>) are P21's, so a fresh P21 profile starts with both
## gates closed and nothing of the P20 profile is read, migrated or changed.
const P21_VERSION := "21"
const P21_PROFILE_RUN_KIND := "p21_profile"


func _init(profile: String = "normal") -> void:
	super(profile)


static func p21_run_id_of(profile: String) -> String:
	return "p21-legacy-" + profile


static func p21_new_book(profile: String) -> Book:
	var book := Book.new()
	book.run_id = p21_run_id_of(profile)
	book.profile = profile
	return book


func get_run_kind() -> String:
	return P21_PROFILE_RUN_KIND


func encode(state: Variant, _outcome: Dictionary, errors: Array[String]) -> String:
	if not state is Book or state.profile != _profile or state.run_id != p21_run_id_of(_profile) or state.entries.size() != state.generation:
		errors.append("Expected a profile ledger with one entry per generation.")
		return ""
	var folded := p20_fold(state.entries, _profile)
	if not (folded.errors as Array).is_empty():
		errors.append(folded.errors[0])
		return ""
	var data := {
		"format": EnvelopeScript.FORMAT, "envelope_version": P21_VERSION, "run_kind": P21_PROFILE_RUN_KIND, "run_id": state.run_id,
		"profile": _profile, "generation": str(state.generation),
		"entries": Wire.to_wire(state.entries, p20_entries_schema(), "entries", errors),
		"balance": Wire.to_wire(folded.balance, "nat", "balance", errors),
		"ranks": Wire.to_wire(folded.ranks, Prog.profile_ranks_schema(), "ranks", errors),
		"unlocked": Wire.to_wire(folded.unlocked, Ambitions.unlocked_schema(), "unlocked", errors),
		"achievements": Wire.to_wire(folded.achievements, DifficultyRules.achievements_schema(), "achievements", errors),
	}
	if not errors.is_empty():
		return ""
	var text := EnvelopeScript.seal_payload(data)
	var check: Variant = decode(text)
	if not check.is_valid():
		errors.append_array(check.errors)
		return ""
	return text


func decode(text: String) -> Variant:
	var result := Envelope.new()
	result.text = text
	var json := JSON.new()
	if text.length() > EnvelopeScript.MAX_FILE_BYTES or json.parse(text) != OK or not json.data is Dictionary:
		return result.fail("Invalid P21 profile file.")
	var d: Dictionary = json.data
	if not d.get("format") is String or d.format != EnvelopeScript.FORMAT:
		return result.fail("Invalid generation format.")
	if not d.get("envelope_version") is String or d.envelope_version != P21_VERSION or not d.get("run_kind") is String \
			or d.run_kind != P21_PROFILE_RUN_KIND:
		return result.fail("Unsupported generation version or kind.", true)
	if not PROFILES.has(_profile) or not d.get("profile") is String or d.profile != _profile:
		return result.fail("Wrong profile for this ledger.", true)
	if not d.has_all(P20_KEYS) or d.size() != P20_KEYS.size() or EnvelopeScript.seal_payload(d) != text:
		return result.fail("Invalid profile keys, canonical form or checksum.")
	if not d.run_id is String or d.run_id != p21_run_id_of(_profile):
		return result.fail("Profile identity mismatch.")
	var generation: Variant = Wire.from_wire(d.generation, "nat", "generation", result.errors)
	var entries: Variant = Wire.from_wire(d.entries, p20_entries_schema(), "entries", result.errors)
	var balance: Variant = Wire.from_wire(d.balance, "nat", "balance", result.errors)
	var ranks: Variant = Wire.from_wire(d.ranks, Prog.profile_ranks_schema(), "ranks", result.errors)
	var unlocked: Variant = Wire.from_wire(d.unlocked, Ambitions.unlocked_schema(), "unlocked", result.errors)
	var achievements: Variant = Wire.from_wire(d.achievements, DifficultyRules.achievements_schema(), "achievements", result.errors)
	if generation == null or entries == null or balance == null or ranks == null or unlocked == null or achievements == null \
			or (entries as Array).size() != generation:
		return result.fail("Invalid profile generation, entries, balance, ranks, unlocked tiers or achievements.")
	var folded := p20_fold(entries, _profile)
	if not (folded.errors as Array).is_empty():
		return result.fail(folded.errors[0])
	if balance != folded.balance or JSON.stringify(ranks, "", true) != JSON.stringify(folded.ranks, "", true) \
			or JSON.stringify(unlocked, "", true) != JSON.stringify(folded.unlocked, "", true) \
			or JSON.stringify(achievements, "", true) != JSON.stringify(folded.achievements, "", true):
		return result.fail("The balance, ranks, unlocked tiers or achievements do not follow from the ledger.")
	var book := p21_new_book(_profile)
	book.generation = generation
	book.entries = entries
	result.state = book
	result.digest = d.payload_sha256
	return result
