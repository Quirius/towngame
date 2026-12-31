extends "res://app/p19_profile.gd"
## The fresh P20 Legacy profile ledger (user://towngame/p20/profile,
## P20ProfileCodec): exactly the P11/P18/P19 protocol (one immutable entry per
## generation, awards idempotent by run id, purchases only on top of the
## generation shown, uncertain writes settled by reading back) over the seven
## P18 talents, with each award carrying the run's difficulty, base score,
## completed Ambition and reward. The Ambition tiers and the two achievements
## (Ambitions, Hard) are folded from the award entries only: free, permanent
## and never bought. It never reads, migrates or changes a P11-P19 profile.
const P20ProfileCodec := preload("res://persistence/p20_profile_codec.gd")
const DifficultyRules := preload("res://domain/p20_difficulty.gd")


func _init(directory: String, profile: String, io: StorageIOScript = null) -> void:
	super(directory, profile, io)
	_store = StoreScript.new(directory, io, P20ProfileCodec.new(profile))


func reload() -> bool:
	_errors.clear()
	_book = null
	_folded = {}
	var recovery := _store.recover()
	if recovery.status == RecoveryResultScript.Status.FAILED:
		_errors.append_array(recovery.errors)
		return false
	_book = recovery.envelope.get_state() if recovery.status == RecoveryResultScript.Status.LOADED else P20ProfileCodec.p20_new_book(_profile)
	_folded = P20ProfileCodec.p20_fold(_book.entries, _profile)
	return true


## {ambitions, ambitions_by, hard, hard_by} folded from the awards.
func achievements() -> Dictionary:
	return (_folded.get("achievements", DifficultyRules.no_achievements()) as Dictionary).duplicate()


## The gates the next run is founded with ({ambitions, hard}).
func gates() -> Dictionary:
	return DifficultyRules.gates_of(achievements())


## Records the award of an ended run (P20RecordsCodec record): the score LP
## of its final score and the record's Ambition reward in one entry, with its
## difficulty and base score. ADDED and ALREADY mean it is saved; a different
## award under the same id is REFUSED.
func claim(record: Dictionary) -> int:
	if not reload():
		return Result.FAILED
	if record.is_empty():
		_errors.append("No final record to award.")
		return Result.REFUSED
	var entry := P20ProfileCodec.p20_award_entry(record, balance())
	var saved := find_award(record.id)
	if not saved.is_empty():
		var same := true
		for key in ["score", "serial", "lp", "ambition", "ambition_tier", "ambition_lp", "difficulty", "base_score"]:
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
	next.entries.append(P20ProfileCodec.p20_purchase_entry(next.entries.size(), talent, int(ranks()[talent]) + 1, balance()))
	return _append(next, "purchase_%06d" % next.entries.size())


func reset(_expected: int) -> int:
	_errors.assign(["The P20 profile cannot be reset."])
	return Result.REFUSED


func _append(next: Variant, id: String) -> int:
	if next.entries.size() > P20ProfileCodec.MAX_ENTRIES:
		_errors.append("The Legacy profile is full.")
		return Result.REFUSED
	next.generation += 1
	var entry: Dictionary = next.entries.back()
	var write := _store.write_generation(next, {})
	if write.status == WriteResultScript.Status.COMMITTED:
		_book = next
		_folded = P20ProfileCodec.p20_fold(_book.entries, _profile)
		return Result.ADDED
	var errors := write.errors.duplicate()
	if reload() and generation() == next.generation and JSON.stringify(_book.entries.back(), "", true) == JSON.stringify(entry, "", true) \
			and _book.entries.back().id == id:
		return Result.ADDED
	_errors.append_array(errors)
	return Result.FAILED
