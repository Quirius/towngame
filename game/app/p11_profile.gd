class_name P11Profile
extends RefCounted
## One Legacy profile ledger in its own generation store (P11ProfileCodec):
## the real Normal profile or the Legacy challenge's practice profile. A fresh
## (empty) store is a profile with 0 LP and no ranks; nothing is written until
## the first award or purchase, and nothing is ever imported from P10.
##
## Every change appends exactly one immutable entry in a new generation
## through the same atomic write protocol as a Seal:
##   claim(record)   the award of an ended run, idempotent by run id (the
##                   same award again is a no-op; a different award with the
##                   same id is refused);
##   purchase(t, g)  the next rank of talent t, only on top of generation g
##                   (a stale or repeated request is refused, so a retry can
##                   never spend twice);
##   reset(g)        practice profile only.
## After an uncertain or failed write the store is read again and decides:
## the change counts only when the read-back ledger holds it.
const StoreScript := preload("res://persistence/generation_store.gd")
const StorageIOScript := preload("res://persistence/storage_io.gd")
const WriteResultScript := preload("res://persistence/write_result.gd")
const RecoveryResultScript := preload("res://persistence/recovery_result.gd")
const ProfileCodec := preload("res://persistence/p11_profile_codec.gd")
const Legacy := preload("res://domain/p11_legacy.gd")

enum Result { ADDED, ALREADY, REFUSED, FAILED }

var _store: StoreScript
var _profile: String
var _book: Variant = null
var _folded: Dictionary = {}
var _errors: Array[String] = []


func _init(directory: String, profile: String, io: StorageIOScript = null) -> void:
	_profile = profile
	_store = StoreScript.new(directory, io, ProfileCodec.new(profile))


func get_directory() -> String:
	return _store.get_directory()


func get_profile() -> String:
	return _profile


## Reads the latest valid ledger generation (a fresh profile when there is none).
func reload() -> bool:
	_errors.clear()
	_book = null
	_folded = {}
	var recovery := _store.recover()
	if recovery.status == RecoveryResultScript.Status.FAILED:
		_errors.append_array(recovery.errors)
		return false
	_book = recovery.envelope.get_state() if recovery.status == RecoveryResultScript.Status.LOADED else ProfileCodec.new_book(_profile)
	_folded = ProfileCodec.fold(_book.entries, _profile)
	return true


func is_loaded() -> bool:
	return _book != null


func get_errors() -> Array[String]:
	return _errors.duplicate()


## Ledger generation (the token of the next purchase); -1 when not loaded.
func generation() -> int:
	return _book.generation if _book != null else -1


func balance() -> int:
	return int(_folded.get("balance", 0))


func ranks() -> Dictionary:
	return (_folded.get("ranks", Legacy.empty_ranks()) as Dictionary).duplicate()


func earned() -> int:
	return int(_folded.get("earned", 0))


func spent() -> int:
	return int(_folded.get("spent", 0))


## Entries in order (copies); [] when not loaded.
func entries() -> Array:
	return _book.entries.duplicate(true) if _book != null else []


## Award entries in order (copies).
func awards() -> Array:
	var out := []
	for entry in entries():
		if entry.kind == "award":
			out.append(entry)
	return out


func find_award(id: String) -> Dictionary:
	for entry in awards():
		if entry.id == id:
			return entry
	return {}


## Why the next rank of talent cannot be bought from this ledger ("" when it
## can; whether a run is active is decided by the controller).
func purchase_blocker(talent: String) -> String:
	if _book == null:
		return "The Legacy profile cannot be read right now."
	if not Legacy.TALENTS.has(talent):
		return "Unknown talent."
	var rank: int = ranks()[talent]
	if rank >= Legacy.MAX_RANK:
		return "Highest rank reached."
	var cost := Legacy.cost_of(rank + 1)
	if balance() < cost:
		return "Needs %d LP; you have %d." % [cost, balance()]
	return ""


## Records the award of an ended run (P10RecordsCodec record). ADDED and
## ALREADY mean the award is saved; REFUSED and FAILED that it is not.
func claim(record: Dictionary) -> int:
	if not reload():
		return Result.FAILED
	if record.is_empty():
		_errors.append("No final record to award.")
		return Result.REFUSED
	var saved := find_award(record.id)
	if not saved.is_empty():
		if saved.score == record.score and saved.serial == record.serial:
			return Result.ALREADY
		_errors.append("A different award for run %s already exists." % record.id)
		return Result.REFUSED
	var next: Variant = _book.duplicate_state()
	next.entries.append(ProfileCodec.award_entry(record, balance()))
	return _append(next, record.id)


## Buys the next rank of talent on top of ledger generation expected.
func purchase(talent: String, expected: int) -> int:
	if not reload():
		return Result.FAILED
	if expected != generation():
		_errors.append("The Legacy profile changed; check the new balance before buying.")
		return Result.REFUSED
	var reason := purchase_blocker(talent)
	if not reason.is_empty():
		_errors.append(reason)
		return Result.REFUSED
	var next: Variant = _book.duplicate_state()
	next.entries.append(ProfileCodec.purchase_entry(next.entries.size(), talent, int(ranks()[talent]) + 1, balance()))
	return _append(next, "purchase_%06d" % next.entries.size())


## Practice profile only: back to 0 LP and no ranks, on top of generation expected.
func reset(expected: int) -> int:
	if not reload():
		return Result.FAILED
	if _profile != "challenge":
		_errors.append("Only the practice profile can be reset.")
		return Result.REFUSED
	if expected != generation():
		_errors.append("The practice profile changed; try again.")
		return Result.REFUSED
	var next: Variant = _book.duplicate_state()
	next.entries.append(ProfileCodec.reset_entry(next.entries.size()))
	return _append(next, "reset_%06d" % next.entries.size())


## Writes next (one more entry than the loaded ledger) and settles any
## uncertainty by reading storage again: the change counts only when the
## ledger read back holds exactly that entry under id.
func _append(next: Variant, id: String) -> int:
	if next.entries.size() > ProfileCodec.MAX_ENTRIES:
		_errors.append("The Legacy profile is full.")
		return Result.REFUSED
	next.generation += 1
	var entry: Dictionary = next.entries.back()
	var write := _store.write_generation(next, {})
	if write.status == WriteResultScript.Status.COMMITTED:
		_book = next
		_folded = ProfileCodec.fold(_book.entries, _profile)
		return Result.ADDED
	var errors := write.errors.duplicate()
	if reload() and generation() == next.generation and JSON.stringify(_book.entries.back(), "", true) == JSON.stringify(entry, "", true) \
			and _book.entries.back().id == id:
		return Result.ADDED
	_errors.append_array(errors)
	return Result.FAILED
