extends "res://persistence/p18_profile_codec.gd"
## One canonical, checksummed version 19 file per generation of the fresh
## P19 Legacy profile ledger (user://towngame/p19/profile). Exactly the P18
## ledger (seven talents, awards once per run record, purchases of the next
## rank at its price) with the Ambitions in the award entries:
##   award     {..., lp = floor(score / 100) + ambition_lp, ambition (the
##             completed family or "none"), ambition_tier, ambition_lp =
##             REWARD_LP[tier - 1] (+1/+2/+3)}; the tier must be open when the
##             award is folded (Tier I always; tier t + 1 only after an
##             earlier award completed tier t of that family), so a tier can
##             never be earned without the ladder below it;
##   purchase, reset  {..., ambition "none", ambition_tier 0, ambition_lp 0}.
## The unlocked tiers are folded from the award entries alone (never stored
## apart from them); "unlocked" in the file must equal the fold. It never
## reads, migrates or changes a P11-P18 profile.
const Ambitions := preload("res://domain/p19_ambitions.gd")
const P19_VERSION := "19"
const P19_PROFILE_RUN_KIND := "p19_profile"
const P19_KEYS := ["format", "envelope_version", "run_id", "run_kind", "profile", "generation", "entries", "balance", "ranks", "unlocked",
	"payload_sha256"]


func _init(profile: String = "normal") -> void:
	super(profile)


static func p19_run_id_of(profile: String) -> String:
	return "p19-legacy-" + profile


static func p19_entry_schema() -> Dictionary:
	var schema := entry_schema()
	schema["ambition"] = "id"
	schema["ambition_lp"] = "nat"
	schema["ambition_tier"] = "nat"
	return schema


static func p19_entries_schema() -> Array:
	return [p19_entry_schema(), MAX_ENTRIES]


static func p19_new_book(profile: String) -> Book:
	var book := Book.new()
	book.run_id = p19_run_id_of(profile)
	book.profile = profile
	return book


static func _no_ambition(entry: Dictionary) -> Dictionary:
	entry["ambition"] = Ambitions.NONE
	entry["ambition_lp"] = 0
	entry["ambition_tier"] = 0
	return entry


## The award entry of a P19 run record after balance: the score LP and the
## Ambition reward of the record (P19Ambitions.award_fields).
static func p19_award_entry(record: Dictionary, balance: int) -> Dictionary:
	var fields := Ambitions.award_fields(record)
	var lp := Legacy.award_lp(record.score) + int(fields["ambition_lp"])
	return {"ambition": fields["ambition"], "ambition_lp": fields["ambition_lp"], "ambition_tier": fields["ambition_tier"], "balance": balance + lp,
		"cost": 0, "id": record.id, "kind": "award", "lp": lp, "rank": 0, "score": record.score, "serial": record.serial, "talent": "none"}


static func p19_purchase_entry(index: int, talent: String, rank: int, balance: int) -> Dictionary:
	return _no_ambition(purchase_entry(index, talent, rank, balance))


static func p19_reset_entry(index: int) -> Dictionary:
	return _no_ambition(reset_entry(index))


## Folds entries: P18's {balance, ranks, earned, spent, awards, errors} plus
## unlocked (four families) and ambition_lp (the Ambition share of earned).
static func p19_fold(entries: Array, profile: String) -> Dictionary:
	var state := {"ambition_lp": 0, "awards": 0, "balance": 0, "earned": 0, "errors": [], "ranks": Prog.empty_profile_ranks(), "spent": 0,
		"unlocked": Ambitions.all_tier_one()}
	var ids := {}
	var serial := 0
	for i in entries.size():
		var e: Dictionary = entries[i]
		var label := "entries[%d]" % i
		var problems: Array[String] = []
		Wire.to_wire(e, p19_entry_schema(), label, problems)
		if not problems.is_empty():
			state.errors.append(problems[0])
			return state
		if not KINDS.has(e.kind):
			state.errors.append(label + ": unknown kind")
			return state
		if e.kind != "award" and (e.ambition != Ambitions.NONE or e.ambition_tier != 0 or e.ambition_lp != 0):
			state.errors.append(label + ": only an award carries an Ambition")
			return state
		match e.kind:
			"award":
				if e.id != "normal_run_%06d" % e.serial or e.serial <= serial or ids.has(e.id) or e.talent != "none" or e.rank != 0 \
						or e.cost != 0 or e.score > Chronicle.TOTAL_MAX:
					state.errors.append(label + ": the award does not follow from its run")
					return state
				if e.ambition == Ambitions.NONE:
					if e.ambition_tier != 0 or e.ambition_lp != 0:
						state.errors.append(label + ": an award without an Ambition has no Ambition reward")
						return state
				elif not Ambitions.is_family(e.ambition) or e.ambition_tier < 1 or e.ambition_tier > int(state.unlocked[e.ambition]) \
						or e.ambition_lp != Ambitions.reward_lp(e.ambition, e.ambition_tier):
					state.errors.append(label + ": the Ambition tier was not unlocked or its reward does not match")
					return state
				if e.lp != Legacy.award_lp(e.score) + e.ambition_lp:
					state.errors.append(label + ": the award LP do not follow from the score and the Ambition")
					return state
				ids[e.id] = true
				serial = e.serial
				state.balance += e.lp
				state.earned += e.lp
				state.ambition_lp += e.ambition_lp
				state.awards += 1
				if e.ambition != Ambitions.NONE:
					state.unlocked = Ambitions.unlocks_after(state.unlocked, e.ambition, e.ambition_tier)
			"purchase":
				var talent: String = e.talent
				if not Prog.profile_talents().has(talent) or e.id != "purchase_%06d" % (i + 1) or e.serial != 0 or e.score != 0 or e.lp != 0 \
						or e.rank != int(state.ranks[talent]) + 1 or e.rank > Prog.max_rank_of(talent) or e.cost != Prog.cost_for(talent, e.rank):
					state.errors.append(label + ": the purchase is not the next rank at its price")
					return state
				if state.balance < e.cost:
					state.errors.append(label + ": the purchase is not covered by the balance")
					return state
				state.balance -= e.cost
				state.spent += e.cost
				state.ranks[talent] = e.rank
			"reset":
				if profile != "challenge" or e.id != "reset_%06d" % (i + 1) or e.serial != 0 or e.score != 0 or e.lp != 0 or e.rank != 0 \
						or e.cost != 0 or e.talent != "none":
					state.errors.append(label + ": only the practice profile can be reset")
					return state
				state.balance = 0
				state.ranks = Prog.empty_profile_ranks()
		if e.balance != state.balance:
			state.errors.append(label + ": the balance does not add up")
			return state
	return state


func get_run_kind() -> String:
	return P19_PROFILE_RUN_KIND


func encode(state: Variant, _outcome: Dictionary, errors: Array[String]) -> String:
	if not state is Book or state.profile != _profile or state.run_id != p19_run_id_of(_profile) or state.entries.size() != state.generation:
		errors.append("Expected a profile ledger with one entry per generation.")
		return ""
	var folded := p19_fold(state.entries, _profile)
	if not (folded.errors as Array).is_empty():
		errors.append(folded.errors[0])
		return ""
	var data := {
		"format": EnvelopeScript.FORMAT, "envelope_version": P19_VERSION, "run_kind": P19_PROFILE_RUN_KIND, "run_id": state.run_id,
		"profile": _profile, "generation": str(state.generation),
		"entries": Wire.to_wire(state.entries, p19_entries_schema(), "entries", errors),
		"balance": Wire.to_wire(folded.balance, "nat", "balance", errors),
		"ranks": Wire.to_wire(folded.ranks, Prog.profile_ranks_schema(), "ranks", errors),
		"unlocked": Wire.to_wire(folded.unlocked, Ambitions.unlocked_schema(), "unlocked", errors),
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
		return result.fail("Invalid P19 profile file.")
	var d: Dictionary = json.data
	if not d.get("format") is String or d.format != EnvelopeScript.FORMAT:
		return result.fail("Invalid generation format.")
	if not d.get("envelope_version") is String or d.envelope_version != P19_VERSION or not d.get("run_kind") is String \
			or d.run_kind != P19_PROFILE_RUN_KIND:
		return result.fail("Unsupported generation version or kind.", true)
	if not PROFILES.has(_profile) or not d.get("profile") is String or d.profile != _profile:
		return result.fail("Wrong profile for this ledger.", true)
	if not d.has_all(P19_KEYS) or d.size() != P19_KEYS.size() or EnvelopeScript.seal_payload(d) != text:
		return result.fail("Invalid profile keys, canonical form or checksum.")
	if not d.run_id is String or d.run_id != p19_run_id_of(_profile):
		return result.fail("Profile identity mismatch.")
	var generation: Variant = Wire.from_wire(d.generation, "nat", "generation", result.errors)
	var entries: Variant = Wire.from_wire(d.entries, p19_entries_schema(), "entries", result.errors)
	var balance: Variant = Wire.from_wire(d.balance, "nat", "balance", result.errors)
	var ranks: Variant = Wire.from_wire(d.ranks, Prog.profile_ranks_schema(), "ranks", result.errors)
	var unlocked: Variant = Wire.from_wire(d.unlocked, Ambitions.unlocked_schema(), "unlocked", result.errors)
	if generation == null or entries == null or balance == null or ranks == null or unlocked == null or (entries as Array).size() != generation:
		return result.fail("Invalid profile generation, entries, balance, ranks or unlocked tiers.")
	var folded := p19_fold(entries, _profile)
	if not (folded.errors as Array).is_empty():
		return result.fail(folded.errors[0])
	if balance != folded.balance or JSON.stringify(ranks, "", true) != JSON.stringify(folded.ranks, "", true) \
			or JSON.stringify(unlocked, "", true) != JSON.stringify(folded.unlocked, "", true):
		return result.fail("The balance, ranks or unlocked tiers do not follow from the ledger.")
	var book := p19_new_book(_profile)
	book.generation = generation
	book.entries = entries
	result.state = book
	result.digest = d.payload_sha256
	return result
