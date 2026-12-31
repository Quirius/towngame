extends "res://app/p18_profile.gd"
## The fresh P19 Legacy profile ledger (user://towngame/p19/profile,
## P19ProfileCodec): exactly the P11/P18 protocol (one immutable entry per
## generation, awards idempotent by run id, purchases only on top of the
## generation shown, uncertain writes settled by reading back) over the seven
## P18 talents, with each award carrying the run's completed Ambition and its
## reward. The unlocked Ambition tiers are folded from the award entries only.
## It never reads, migrates or changes a P11-P18 profile.
const P19ProfileCodec := preload("res://persistence/p19_profile_codec.gd")
const Ambitions := preload("res://domain/p19_ambitions.gd")


func _init(directory: String, profile: String, io: StorageIOScript = null) -> void:
	super(directory, profile, io)
	_store = StoreScript.new(directory, io, P19ProfileCodec.new(profile))


func reload() -> bool:
	_errors.clear()
	_book = null
	_folded = {}
	var recovery := _store.recover()
	if recovery.status == RecoveryResultScript.Status.FAILED:
		_errors.append_array(recovery.errors)
		return false
	_book = recovery.envelope.get_state() if recovery.status == RecoveryResultScript.Status.LOADED else P19ProfileCodec.p19_new_book(_profile)
	_folded = P19ProfileCodec.p19_fold(_book.entries, _profile)
	return true


## The tiers open for the next run (folded from the awards; all Tier I for a
## fresh profile).
func unlocked() -> Dictionary:
	return (_folded.get("unlocked", Ambitions.all_tier_one()) as Dictionary).duplicate()


## LP earned from Ambitions (part of earned()).
func ambition_lp() -> int:
	return int(_folded.get("ambition_lp", 0))


## Records the award of an ended run (P19RecordsCodec record): the score LP
## and the record's Ambition reward in one entry. ADDED and ALREADY mean it
## is saved; a different award under the same id is REFUSED.
func claim(record: Dictionary) -> int:
	if not reload():
		return Result.FAILED
	if record.is_empty():
		_errors.append("No final record to award.")
		return Result.REFUSED
	var entry := P19ProfileCodec.p19_award_entry(record, balance())
	var saved := find_award(record.id)
	if not saved.is_empty():
		var same := true
		for key in ["score", "serial", "lp", "ambition", "ambition_tier", "ambition_lp"]:
			if saved[key] != entry[key]:
				same = false
		if same:
			return Result.ALREADY
		_errors.append("A different award for run %s already exists." % record.id)
		return Result.REFUSED
	var next: Variant = _book.duplicate_state()
	next.entries.append(entry)
	return _append(next, record.id)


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
	next.entries.append(P19ProfileCodec.p19_purchase_entry(next.entries.size(), talent, int(ranks()[talent]) + 1, balance()))
	return _append(next, "purchase_%06d" % next.entries.size())


func reset(_expected: int) -> int:
	_errors.assign(["The P19 profile cannot be reset."])
	return Result.REFUSED


func _append(next: Variant, id: String) -> int:
	if next.entries.size() > P19ProfileCodec.MAX_ENTRIES:
		_errors.append("The Legacy profile is full.")
		return Result.REFUSED
	next.generation += 1
	var entry: Dictionary = next.entries.back()
	var write := _store.write_generation(next, {})
	if write.status == WriteResultScript.Status.COMMITTED:
		_book = next
		_folded = P19ProfileCodec.p19_fold(_book.entries, _profile)
		return Result.ADDED
	var errors := write.errors.duplicate()
	if reload() and generation() == next.generation and JSON.stringify(_book.entries.back(), "", true) == JSON.stringify(entry, "", true) \
			and _book.entries.back().id == id:
		return Result.ADDED
	_errors.append_array(errors)
	return Result.FAILED
