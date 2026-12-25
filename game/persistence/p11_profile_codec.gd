extends "res://persistence/generation_codec.gd"
## One canonical, checksummed version 11 file per generation of a Legacy
## profile ledger (user://towngame/p11/profile for the real Normal profile,
## user://towngame/p11/challenge_profile for the Legacy challenge's practice
## profile). Generation n holds exactly n immutable entries in the order they
## happened, plus the balance and ranks that follow from them:
##   award     the LP of one ended run, once per run id: id is the run's
##             record id, lp = P11Legacy.award_lp(score) (zero allowed);
##   purchase  one talent rank bought for its fixed price; id purchase_<n>;
##             the rank is exactly the next one and the balance covers it;
##   reset     the practice profile only: back to zero LP and ranks.
## Every entry carries the balance after it. Decoding folds the entries again
## and rejects any history, rank, balance or award that does not add up, a
## duplicated award, a reset in the real profile or a profile mix-up. Files
## of any other version or kind are unsupported (never read, migrated or
## replaced).
const Legacy := preload("res://domain/p11_legacy.gd")
const Chronicle := preload("res://domain/p10_chronicle.gd")
const Wire := preload("res://domain/p4_wire.gd")
const VERSION := "11"
const PROFILE_RUN_KIND := "p11_profile"
const MAX_ENTRIES := 2000
const KINDS := ["award", "purchase", "reset"]
const KEYS := ["format", "envelope_version", "run_kind", "run_id", "profile", "generation", "entries", "balance", "ranks",
	"payload_sha256"]

var _profile: String


## In-memory value of one profile generation.
class Book:
	var run_id: String = ""
	var profile: String = "normal"
	var generation: int = 0
	var entries: Array = []

	func duplicate_state() -> Book:
		var copy := Book.new()
		copy.run_id = run_id
		copy.profile = profile
		copy.generation = generation
		copy.entries = entries.duplicate(true)
		return copy


class Envelope:
	var state: Book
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

	func get_state() -> Book:
		return state.duplicate_state() if state != null else null

	func get_outcome() -> Dictionary:
		return {}

	func get_digest() -> String:
		return digest

	func get_errors() -> Array[String]:
		return errors.duplicate()

	func get_text() -> String:
		return text


func _init(profile: String) -> void:
	_profile = profile


static func run_id_of(profile: String) -> String:
	return "p11-legacy-" + profile


static func entry_schema() -> Dictionary:
	return {"balance": "nat", "cost": "nat", "id": "id", "kind": "id", "lp": "nat", "rank": "nat", "score": "nat", "serial": "nat",
		"talent": "id"}


static func entries_schema() -> Array:
	return [entry_schema(), MAX_ENTRIES]


static func new_book(profile: String) -> Book:
	var book := Book.new()
	book.run_id = run_id_of(profile)
	book.profile = profile
	return book


## The award entry of a run record (P10RecordsCodec.record_schema()) after
## balance; the lp is fixed by the rules.
static func award_entry(record: Dictionary, balance: int) -> Dictionary:
	var lp := Legacy.award_lp(record.score)
	return {"balance": balance + lp, "cost": 0, "id": record.id, "kind": "award", "lp": lp, "rank": 0, "score": record.score,
		"serial": record.serial, "talent": "none"}


## The purchase entry of the next rank of talent as entry number index + 1.
static func purchase_entry(index: int, talent: String, rank: int, balance: int) -> Dictionary:
	return {"balance": balance - Legacy.cost_of(rank), "cost": Legacy.cost_of(rank), "id": "purchase_%06d" % (index + 1), "kind": "purchase",
		"lp": 0, "rank": rank, "score": 0, "serial": 0, "talent": talent}


static func reset_entry(index: int) -> Dictionary:
	return {"balance": 0, "cost": 0, "id": "reset_%06d" % (index + 1), "kind": "reset", "lp": 0, "rank": 0, "score": 0, "serial": 0,
		"talent": "none"}


## Folds entries: {balance, ranks, earned, spent, awards (count), errors}.
## errors is empty when every entry adds up for profile.
static func fold(entries: Array, profile: String) -> Dictionary:
	var state := {"awards": 0, "balance": 0, "earned": 0, "errors": [], "ranks": Legacy.empty_ranks(), "spent": 0}
	var ids := {}
	var serial := 0
	for i in entries.size():
		var e: Dictionary = entries[i]
		var label := "entries[%d]" % i
		var problems: Array[String] = []
		Wire.to_wire(e, entry_schema(), label, problems)
		if not problems.is_empty():
			state.errors.append(problems[0])
			return state
		if not KINDS.has(e.kind):
			state.errors.append(label + ": unknown kind")
			return state
		match e.kind:
			"award":
				if e.id != "normal_run_%06d" % e.serial or e.serial <= serial or ids.has(e.id) or e.talent != "none" or e.rank != 0 \
						or e.cost != 0 or e.score > Chronicle.TOTAL_MAX or e.lp != Legacy.award_lp(e.score):
					state.errors.append(label + ": the award does not follow from its run")
					return state
				ids[e.id] = true
				serial = e.serial
				state.balance += e.lp
				state.earned += e.lp
				state.awards += 1
			"purchase":
				var talent: String = e.talent
				if not Legacy.TALENTS.has(talent) or e.id != "purchase_%06d" % (i + 1) or e.serial != 0 or e.score != 0 or e.lp != 0 \
						or e.rank != int(state.ranks[talent]) + 1 or e.rank > Legacy.MAX_RANK or e.cost != Legacy.cost_of(e.rank):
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
				state.ranks = Legacy.empty_ranks()
		if e.balance != state.balance:
			state.errors.append(label + ": the balance does not add up")
			return state
	return state


func get_run_kind() -> String:
	return PROFILE_RUN_KIND


func encode(state: Variant, _outcome: Dictionary, errors: Array[String]) -> String:
	if not state is Book or state.profile != _profile or state.run_id != run_id_of(_profile) or state.entries.size() != state.generation:
		errors.append("Expected a profile ledger with one entry per generation.")
		return ""
	var folded := fold(state.entries, _profile)
	if not (folded.errors as Array).is_empty():
		errors.append(folded.errors[0])
		return ""
	var data := {
		"format": EnvelopeScript.FORMAT, "envelope_version": VERSION, "run_kind": PROFILE_RUN_KIND, "run_id": state.run_id,
		"profile": _profile, "generation": str(state.generation),
		"entries": Wire.to_wire(state.entries, entries_schema(), "entries", errors),
		"balance": Wire.to_wire(folded.balance, "nat", "balance", errors),
		"ranks": Wire.to_wire(folded.ranks, Legacy.ranks_schema(), "ranks", errors),
	}
	if not errors.is_empty():
		return ""
	var text := EnvelopeScript.seal_payload(data)
	var check: Envelope = decode(text)
	if not check.is_valid():
		errors.append_array(check.errors)
		return ""
	return text


func decode(text: String) -> Variant:
	var result := Envelope.new()
	result.text = text
	var json := JSON.new()
	if text.length() > EnvelopeScript.MAX_FILE_BYTES or json.parse(text) != OK or not json.data is Dictionary:
		return result.fail("Invalid P11 profile file.")
	var d: Dictionary = json.data
	if not d.get("format") is String or d.format != EnvelopeScript.FORMAT:
		return result.fail("Invalid generation format.")
	if not d.get("envelope_version") is String or d.envelope_version != VERSION or not d.get("run_kind") is String or d.run_kind != PROFILE_RUN_KIND:
		return result.fail("Unsupported generation version or kind.", true)
	if not Legacy.PROFILES.has(_profile) or not d.get("profile") is String or d.profile != _profile:
		return result.fail("Wrong profile for this ledger.", true)
	if not d.has_all(KEYS) or d.size() != KEYS.size() or EnvelopeScript.seal_payload(d) != text:
		return result.fail("Invalid profile keys, canonical form or checksum.")
	if not d.run_id is String or d.run_id != run_id_of(_profile):
		return result.fail("Profile identity mismatch.")
	var generation: Variant = Wire.from_wire(d.generation, "nat", "generation", result.errors)
	var entries: Variant = Wire.from_wire(d.entries, entries_schema(), "entries", result.errors)
	var balance: Variant = Wire.from_wire(d.balance, "nat", "balance", result.errors)
	var ranks: Variant = Wire.from_wire(d.ranks, Legacy.ranks_schema(), "ranks", result.errors)
	if generation == null or entries == null or balance == null or ranks == null or (entries as Array).size() != generation:
		return result.fail("Invalid profile generation, entries, balance or ranks.")
	var folded := fold(entries, _profile)
	if not (folded.errors as Array).is_empty():
		return result.fail(folded.errors[0])
	if balance != folded.balance or JSON.stringify(ranks, "", true) != JSON.stringify(folded.ranks, "", true):
		return result.fail("The balance or ranks do not follow from the ledger.")
	var book := new_book(_profile)
	book.generation = generation
	book.entries = entries
	result.state = book
	result.digest = d.payload_sha256
	return result
