class_name P11MonthController
extends "res://app/p10_month_controller.gd"
## One P11 slot: the P10 controller API (calendar, climate, politics, crises,
## policies, score, Chronicle, records) over a P11 slot transaction, plus the
## Legacy profile it belongs to: the run's talent snapshot and carried bonus,
## the exact talent bonus of the current plan, the end-of-run award, and the
## purchases between runs.
##
## Slots (user://towngame/p11/<normal|challenge>), their run records
## (records, challenge_records) and their profiles (profile,
## challenge_profile) live under user://towngame/p11. The Legacy challenge's
## practice slot, records and profile never touch the real ones. The P1-P4
## directories and the P5-P10 roots are refused before any storage access;
## nothing is migrated, imported, read or written there, so P10 records earn
## no Legacy.
##
## Finalization. An actual overthrow saves the terminal slot first (the Seal),
## then the run's record (P10RecordBook, idempotent), then its award in the
## profile (P11Profile.claim, idempotent by run id). Opening or inspecting an
## ended run repeats the missing steps, so an interrupted award is earned
## exactly once on reopen. Until both are saved, no new run starts and nothing
## can be bought.
##
## Runs. Closing, Back or another menu never ends a run. A new run starts only
## through start_new_run() (an active run must be abandoned explicitly: no
## record, no LP) with the profile's ranks at that moment; the Legacy
## challenge also restarts from its prepared start with a fresh practice
## profile (restart_challenge).
const LegacySlot := preload("res://domain/p11_state.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const LegacyKind := preload("res://app/p11_run_kind.gd")
const LegacyCodec := preload("res://persistence/p11_generation_codec.gd")
const LegacyTransaction := preload("res://app/p11_transaction.gd")
const Profile := preload("res://app/p11_profile.gd")
const Challenge := preload("res://app/p11_legacy_challenge.gd")
const RecoveryScript := preload("res://persistence/recovery_result.gd")
const WriteScript := preload("res://persistence/write_result.gd")
const P11_ROOT := "user://towngame/p11"
const RECORD_DIRS := {"normal": "records", "challenge": "challenge_records"}
const PROFILE_DIRS := {"normal": "profile", "challenge": "challenge_profile"}

var _profile_key: String
var _legacy_kind: LegacyKind
var _legacy_tx: LegacyTransaction
var _slot_store: StoreScript
var _profile: Profile
## Whether open() (true) or inspect() (false) loaded this controller.
var _opened := false
var _inspected: LegacySlot = null
var _inspect_status := "unread"
## none (no ended run), saved (record and award saved) or pending.
var _final_state := "none"
var _final_errors: Array[String] = []
var _books_ok := false
var _book_errors: Array[String] = []
var _purchase_errors: Array[String] = []


func _init(key: String = "normal", root: String = P11_ROOT, io: StorageIOScript = null) -> void:
	_profile_key = key
	_slot_key = "normal"
	_scenario = "normal"
	_root = root.trim_suffix("/")
	_directory = _root + "/" + key
	_legacy_kind = LegacyKind.new("normal")
	_legacy_kind.slot_key = "normal"
	_legacy_kind.profile = key
	_kind = _legacy_kind
	_slot_store = StoreScript.new(_directory, io, LegacyCodec.new(key))
	_legacy_tx = LegacyTransaction.new(_slot_store, _legacy_kind)
	_chronicle_tx = _legacy_tx
	_slot_tx = _legacy_tx
	_tx = _legacy_tx
	_records = RecordBook.new(_root + "/" + RECORD_DIRS.get(key, "records"), io)
	_profile = Profile.new(_root + "/" + PROFILE_DIRS.get(key, "profile"), key, io)


static func records_directory_of(key: String, root: String = P11_ROOT) -> String:
	return root.trim_suffix("/") + "/" + RECORD_DIRS[key]


static func profile_directory_of(key: String, root: String = P11_ROOT) -> String:
	return root.trim_suffix("/") + "/" + PROFILE_DIRS[key]


func _valid_location() -> bool:
	if not Legacy.PROFILES.has(_profile_key):
		return false
	var overlaps := false
	for other in [DEFAULT_DIRECTORY, P5ControllerScript.ROOT, P6ControllerScript.ROOT, P7_ROOT, P8_ROOT, P9_ROOT, P10_ROOT]:
		var taken := _normalized(other)
		for mine in [_normalized(_directory), _normalized(_root)]:
			if mine == taken or mine.begins_with(taken + "/") or taken.begins_with(mine + "/"):
				overlaps = true
	return not overlaps and is_allowed_directory(_directory) and _directory.begins_with("user://") and _directory == _directory.simplify_path()


## Reads the records and the profile and checks them against each other:
## every award must be the award of a saved record of this slot.
func _load_books() -> bool:
	_book_errors.clear()
	_books_ok = false
	if not _records.reload():
		_book_errors.append("The run records cannot be read: " + "; ".join(PackedStringArray(_records.get_errors())))
		return false
	if not _profile.reload():
		_book_errors.append("The Legacy profile cannot be read: " + "; ".join(PackedStringArray(_profile.get_errors())))
		return false
	for award in _profile.awards():
		var record := _records.find(award.id)
		if record.is_empty() or record.score != award.score or record.serial != award.serial:
			_book_errors.append("The Legacy profile holds an award without its run record (%s)." % award.id)
			return false
	_books_ok = true
	return true


func open() -> bool:
	_opened = true
	_inspected = null
	_final_state = "none"
	_final_errors.clear()
	_record_state = "none"
	_record_errors.clear()
	if not _valid_location():
		_tx.fail_closed("Invalid settlement or save directory.")
		return false
	if not _load_books():
		_tx.fail_closed(_book_errors[0])
		return false
	_kind.first_serial = _records.next_serial()
	_legacy_kind.talents = _profile.ranks()
	if _profile_key == "challenge" and not _prepare_empty_challenge():
		return false
	var opened := _tx.open()
	if opened:
		_sync_record()
	return opened


## The first opening of the Legacy challenge is its prepared start (written
## once as the slot's first generation); every later opening loads the slot.
func _prepare_empty_challenge() -> bool:
	var recovery := _slot_store.recover()
	if recovery.status != RecoveryScript.Status.EMPTY:
		return true
	var kind := LegacyKind.new("normal")
	kind.slot_key = "normal"
	kind.profile = "challenge"
	var prepared := Challenge.prepare(kind, 0, _kind.first_serial)
	if not prepared.has("state"):
		_tx.fail_closed("The Legacy challenge cannot be prepared: " + "; ".join(PackedStringArray(prepared.get("errors", []))))
		return false
	var write := _slot_store.write_generation(prepared.state, prepared.outcome)
	if write.status != WriteScript.Status.COMMITTED:
		var errors: Array[String] = ["The Legacy challenge could not be saved; reopen to retry."]
		errors.append_array(write.errors)
		_tx.fail_closed("; ".join(PackedStringArray(errors)))
		return false
	return true


## Reads this profile's slot, records and profile without opening a run (the
## Legacy screen): an empty slot stays empty, so no run is created. An ended
## run is finalized (record, then award) exactly as on open.
func inspect() -> bool:
	_opened = false
	_inspected = null
	_inspect_status = "unavailable"
	_final_state = "none"
	_final_errors.clear()
	if not _valid_location():
		_book_errors.assign(["Invalid settlement or save directory."])
		return false
	if not _load_books():
		return false
	var recovery := _slot_store.recover()
	if recovery.status == RecoveryScript.Status.FAILED:
		_book_errors.assign(["The settlement cannot be read: " + "; ".join(PackedStringArray(recovery.errors))])
		return false
	if recovery.status == RecoveryScript.Status.EMPTY:
		_inspect_status = "none"
		return true
	_inspected = recovery.envelope.get_state()
	_inspect_status = "ended" if _inspected.is_finished() else "active"
	_finalize(_inspected)
	return true


func get_profile_key() -> String:
	return _profile_key


func is_practice() -> bool:
	return _profile_key == "challenge"


func _legacy_slot() -> LegacySlot:
	if _opened:
		return _tx.get_baseline() as LegacySlot
	return _inspected.duplicate_state() as LegacySlot if _inspected != null else null


## none (no run yet), active, ended or unavailable.
func get_slot_status() -> String:
	if not _opened:
		return _inspect_status if _books_ok else "unavailable"
	var slot := _legacy_slot()
	if slot == null or get_phase() == Phase.FAILED_CLOSED:
		return "unavailable"
	return "ended" if slot.is_finished() else "active"


func get_book_errors() -> Array[String]:
	return _book_errors.duplicate()


# --- Legacy of the run -------------------------------------------------------------

## The run's talent ranks (snapshot); {} without a run.
func get_talents() -> Dictionary:
	var slot := _legacy_slot()
	return slot.talents.duplicate() if slot != null else {}


func get_carry() -> Dictionary:
	var slot := _legacy_slot()
	return slot.carry.duplicate() if slot != null else {}


## The talent bonus of the current plan if it is sealed
## (P11Legacy.month_bonus of the exact forecast); {} without a forecast. Only
## an actual Seal commits the carry.
func get_bonus_estimate() -> Dictionary:
	var slot := _legacy_slot()
	var forecast := get_forecast()
	if slot == null or forecast == null or not forecast.is_ok() or is_terminal():
		return {}
	return Legacy.month_bonus(forecast.get_record(), slot.talents, slot.carry)


## The talent bonus of the last sealed month; {} at an opening.
func get_last_bonus() -> Dictionary:
	var slot := _legacy_slot()
	var outcome := get_last_outcome()
	if slot == null or outcome.is_empty():
		return {}
	return Legacy.month_bonus(outcome.record, slot.talents, slot.carry_before)


## True while the Legacy challenge waits for the Seal of its prepared plan.
func is_prepared_turn() -> bool:
	var slot := _legacy_slot()
	return slot != null and slot.is_prepared_turn()


# --- Profile and award ---------------------------------------------------------------

## {profile, balance, ranks, generation, earned, spent, awards}; balance -1
## when the profile cannot be read.
func get_profile_view() -> Dictionary:
	if not _books_ok:
		return {"awards": [], "balance": -1, "earned": 0, "generation": -1, "profile": _profile_key, "ranks": Legacy.empty_ranks(), "spent": 0}
	return {"awards": _profile.awards(), "balance": _profile.balance(), "earned": _profile.earned(), "generation": _profile.generation(),
		"profile": _profile_key, "ranks": _profile.ranks(), "spent": _profile.spent()}


## The award of the open (ended) run; {} when none is saved.
func get_award() -> Dictionary:
	var slot := _legacy_slot()
	if slot == null or not slot.is_finished() or not _books_ok:
		return {}
	return _profile.find_award(slot.run_name())


## The run's LP if it ended now: floor(final score / 100); -1 while active.
func get_award_preview() -> int:
	var slot := _legacy_slot()
	return Legacy.award_lp(slot.total) if slot != null and slot.is_finished() else -1


## none, saved or pending (record or award not saved yet).
func get_final_state() -> String:
	return _final_state


func get_final_errors() -> Array[String]:
	return _final_errors.duplicate()


func get_records() -> Array:
	return _records.get_records()


func get_best_record() -> Dictionary:
	return _records.best()


## Saves the record and the award of an ended run again (idempotent).
func retry_record() -> bool:
	if _opened:
		_sync_record()
	elif _inspected != null:
		_finalize(_inspected)
	return _final_state == "saved"


func _sync_record() -> void:
	if not _opened:
		return
	var slot := _legacy_slot()
	if slot == null or get_phase() != Phase.READY:
		_final_state = "none"
		_record_state = "none"
		return
	_finalize(slot)


func _finalize(slot: LegacySlot) -> void:
	_final_errors.clear()
	_record_errors.clear()
	if slot == null or not slot.is_finished():
		_final_state = "none"
		_record_state = "none"
		return
	var record := RecordBook.record_of(slot)
	var appended := _records.append(record)
	if appended != RecordBook.Append.ADDED and appended != RecordBook.Append.ALREADY:
		_final_state = "pending"
		_record_state = "pending"
		_record_errors = _records.get_errors()
		_final_errors = _records.get_errors()
		return
	_record_state = "saved"
	var claimed := _profile.claim(record)
	if claimed == Profile.Result.ADDED or claimed == Profile.Result.ALREADY:
		_final_state = "saved"
		_books_ok = true
	else:
		_final_state = "pending"
		_final_errors = _profile.get_errors()


## Why the next rank of talent cannot be bought now ("" when it can).
## Purchases happen only between runs: never during an active run, nor before
## an ended run's award is saved.
func purchase_blocker(talent: String) -> String:
	if is_busy():
		return "Saving; try again in a moment."
	if not _books_ok:
		return "The Legacy profile cannot be read right now."
	match get_slot_status():
		"active":
			return "Talents are bought between settlements. Your current settlement is still running; its talents stay as they started."
		"unavailable":
			return "The settlement cannot be read right now."
	if _final_state == "pending":
		return "Save this run's Legacy Points first."
	return _profile.purchase_blocker(talent)


## Buys the next rank of talent on top of profile generation expected (the
## generation shown); a stale or repeated request buys nothing.
func purchase(talent: String, expected: int) -> bool:
	_purchase_errors.clear()
	var reason := purchase_blocker(talent)
	if not reason.is_empty():
		_purchase_errors.append(reason)
		return false
	var result := _profile.purchase(talent, expected)
	if result == Profile.Result.ADDED:
		return true
	_purchase_errors = _profile.get_errors()
	if not _profile.is_loaded():
		_books_ok = false
	return false


func get_purchase_errors() -> Array[String]:
	return _purchase_errors.duplicate()


# --- Runs ------------------------------------------------------------------------------

func start_new_run(expected_token: int, abandon: bool = false) -> bool:
	var slot := _legacy_slot()
	if not _opened or slot == null or get_phase() != Phase.READY or is_busy():
		return false
	if slot.is_finished():
		_sync_record()
		if _final_state != "saved":
			var reasons: Array[String] = ["This run's record and Legacy Points are not saved yet; retry before starting the next settlement."]
			reasons.append_array(_final_errors)
			_chronicle_tx.refuse(reasons)
			return false
	elif not abandon:
		var reasons: Array[String] = ["An active run can only be left by confirming that it is abandoned."]
		_chronicle_tx.refuse(reasons)
		return false
	if not _load_books():
		_chronicle_tx.refuse(_book_errors)
		return false
	# The new run's snapshot: the profile's ranks right now.
	_legacy_kind.talents = _profile.ranks()
	var started := _chronicle_tx.begin_run(expected_token)
	if started:
		_final_state = "none"
		_record_state = "none"
		_final_errors.clear()
		_record_errors.clear()
	return started


## Legacy challenge only: a fresh practice profile and the prepared start
## again (the current attempt is discarded; it earns nothing more).
func restart_challenge(expected_token: int) -> bool:
	var slot := _legacy_slot()
	if _profile_key != "challenge" or not _opened or slot == null or get_phase() != Phase.READY or is_busy() \
			or expected_token != get_seal_token():
		return false
	if slot.is_finished():
		_sync_record()
		if _final_state != "saved":
			var reasons: Array[String] = ["This attempt's Legacy Points are not saved yet; retry before restarting."]
			reasons.append_array(_final_errors)
			_chronicle_tx.refuse(reasons)
			return false
	var kind := LegacyKind.new("normal")
	kind.slot_key = "normal"
	kind.profile = "challenge"
	var prepared := Challenge.prepare(kind, expected_token + 1, slot.serial + 1)
	if not prepared.has("state"):
		var reasons: Array[String] = ["The Legacy challenge cannot be prepared."]
		_chronicle_tx.refuse(reasons)
		return false
	if not _load_books() or _profile.reset(_profile.generation()) != Profile.Result.ADDED:
		var reasons: Array[String] = ["The practice profile could not be reset; try again."]
		reasons.append_array(_profile.get_errors())
		_chronicle_tx.refuse(reasons)
		return false
	_legacy_kind.talents = Legacy.empty_ranks()
	var started := _legacy_tx.begin_prepared(expected_token, prepared.state, prepared.outcome)
	if started:
		_final_state = "none"
		_record_state = "none"
	return started


## The committed-stance comparison with this run's talents (P9 builds it with
## a plain P9 kind).
func get_committed_comparison() -> Dictionary:
	var plan: Variant = _tx.peek_plan()
	var slot := _legacy_slot()
	if plan == null or slot == null or is_terminal():
		return {}
	var values: Dictionary = plan.get_values()
	for family in Policy.FAMILIES:
		values[Policy.choice_id(family)] = slot.policy[family]
	var town := slot.town
	var frozen := PlanSnapshot.create(town.run_id, town.month, town.generation, values)
	var forecast: Variant = _legacy_kind.project(slot, frozen)
	if forecast == null or not forecast.is_ok():
		return {}
	var policy := PolicyKind.project_policy(slot, slot.policy)
	return {
		"effects": Policy.effects(forecast.get_record(), slot.policy, town.fixture_inputs, CrisisKind.month_modifiers(slot)),
		"policy": policy, "politics": PolicyKind.project_policy_politics(slot, forecast, slot.policy),
	}


## P4 modifiers of the current plan, policies and talents included (Debug only).
func get_policy_modifiers() -> Dictionary:
	var slot := _legacy_slot()
	return _legacy_kind.month_modifiers_for(slot, get_planned_policies()) if slot != null else {}
