extends "res://app/p11_profile.gd"
## The fresh P18 Legacy profile ledger (user://towngame/p18/profile,
## P18ProfileCodec): exactly the P11Profile protocol (one immutable entry per
## generation, awards idempotent by run id, purchases only on top of the
## generation shown, uncertain writes settled by reading back) over seven
## talents: the four P11 talents (ranks 0..5, 5/10/20/40/80 LP) and the three
## P18 Progression talents (ranks 0..3, 5/10/20 LP). It never reads, migrates
## or changes a P11-P16 profile. A subclass only so the P11-P16 controller
## (typed on P11Profile) drives it unchanged.
const P18ProfileCodec := preload("res://persistence/p18_profile_codec.gd")
const Prog := preload("res://domain/p18_progression.gd")


func _init(directory: String, profile: String, io: StorageIOScript = null) -> void:
	super(directory, profile, io)
	_store = StoreScript.new(directory, io, P18ProfileCodec.new(profile))


func reload() -> bool:
	_errors.clear()
	_book = null
	_folded = {}
	var recovery := _store.recover()
	if recovery.status == RecoveryResultScript.Status.FAILED:
		_errors.append_array(recovery.errors)
		return false
	_book = recovery.envelope.get_state() if recovery.status == RecoveryResultScript.Status.LOADED else P18ProfileCodec.new_book(_profile)
	_folded = P18ProfileCodec.fold(_book.entries, _profile)
	return true


## All seven ranks (the four P11 talents and the three Progression talents).
func ranks() -> Dictionary:
	return (_folded.get("ranks", Prog.empty_profile_ranks()) as Dictionary).duplicate()


## [the four P11 ranks, the three Progression ranks] of this ledger.
func split_ranks() -> Array:
	return Prog.split_profile_ranks(ranks())


func purchase_blocker(talent: String) -> String:
	if _book == null:
		return "The Legacy profile cannot be read right now."
	if not Prog.profile_talents().has(talent):
		return "Unknown talent."
	var rank: int = int(ranks().get(talent, 0))
	if rank >= Prog.max_rank_of(talent):
		return "Highest rank reached."
	var cost := Prog.cost_for(talent, rank + 1)
	if balance() < cost:
		return "Needs %d LP; you have %d." % [cost, balance()]
	return ""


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
	next.entries.append(P18ProfileCodec.award_entry(record, balance()))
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
	next.entries.append(P18ProfileCodec.purchase_entry(next.entries.size(), talent, int(ranks()[talent]) + 1, balance()))
	return _append(next, "purchase_%06d" % next.entries.size())


## No P18 profile is ever reset (the Charter Year challenge has no profile).
func reset(_expected: int) -> int:
	_errors.assign(["The P18 profile cannot be reset."])
	return Result.REFUSED


func _append(next: Variant, id: String) -> int:
	if next.entries.size() > P18ProfileCodec.MAX_ENTRIES:
		_errors.append("The Legacy profile is full.")
		return Result.REFUSED
	next.generation += 1
	var entry: Dictionary = next.entries.back()
	var write := _store.write_generation(next, {})
	if write.status == WriteResultScript.Status.COMMITTED:
		_book = next
		_folded = P18ProfileCodec.fold(_book.entries, _profile)
		return Result.ADDED
	var errors := write.errors.duplicate()
	if reload() and generation() == next.generation and JSON.stringify(_book.entries.back(), "", true) == JSON.stringify(entry, "", true) \
			and _book.entries.back().id == id:
		return Result.ADDED
	_errors.append_array(errors)
	return Result.FAILED
