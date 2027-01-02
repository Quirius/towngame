extends "res://app/p20_profile.gd"
## The fresh P21 Legacy profile ledger (user://towngame/p21/profile,
## P21ProfileCodec): exactly the P20 protocol (awards with difficulty, base
## score and Ambition; purchases; the Ambition tiers and the two achievements
## folded from the awards) over the P21 profile files. A fresh P21 profile has
## both gates closed; it never reads, migrates or changes a P11-P20 profile.
const P21ProfileCodec := preload("res://persistence/p21_profile_codec.gd")


func _init(directory: String, profile: String, io: StorageIOScript = null) -> void:
	super(directory, profile, io)
	_store = StoreScript.new(directory, io, P21ProfileCodec.new(profile))


func reload() -> bool:
	_errors.clear()
	_book = null
	_folded = {}
	var recovery := _store.recover()
	if recovery.status == RecoveryResultScript.Status.FAILED:
		_errors.append_array(recovery.errors)
		return false
	_book = recovery.envelope.get_state() if recovery.status == RecoveryResultScript.Status.LOADED else P21ProfileCodec.p21_new_book(_profile)
	_folded = P21ProfileCodec.p20_fold(_book.entries, _profile)
	return true


func reset(_expected: int) -> int:
	_errors.assign(["The P21 profile cannot be reset."])
	return Result.REFUSED
