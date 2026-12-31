extends "res://app/p18_month_controller.gd"
## One P19 slot (docs/P19_AMBITIONS.md): the P18 controller API (calendar,
## climate, politics, crises, policies, storage, cover, taxes, score,
## Chronicle, runs, records, Legacy profile, purchases, the Regional Market,
## production, the treasury, the run's fixed region with its reveal, and the
## milestone cards) over a P19 slot, plus the run's Ambition: the decision
## after the reveal and before the first card, its derived progress, and its
## reward and unlock at the end of a scored Normal run.
##
## Slots. user://towngame/p19/normal (P19 Normal: real P19 profile in
## user://towngame/p19/profile, records in user://towngame/p19/records) and
## user://towngame/p19/ambition_trial (the Ambition Trial practice: fixed run
## number TRIAL_SERIAL, so the same region and the same hands every attempt;
## all Tier I open; no talents, no record, no Legacy Points, no unlock; its
## records and profile directories are never written). The P1-P4 directories
## and the P5-P18 roots are refused before any storage access; nothing is
## migrated, read or written there, so P18 stays playable as it is.
##
## Order of a founding. open() writes (or loads) the opening generation with
## the region, the opening hand and the pending Ambition. The region reveal
## comes first (Begin, P16); then the Ambition (one of the unlocked tiers or
## No Ambition), its own generation (P19Transaction.commit_ambition) named by
## its token, so a stale, repeated or foreign request is refused and a failed
## write leaves the choice open; only then can a card be chosen or rerolled
## and a month sealed. A fresh Normal run still cannot be abandoned before
## its first Seal (no free region or Ambition reroll).
##
## Finalization (Normal). An actual overthrow saves the terminal slot (the
## Seal), then the P19 record (with the Ambition derived from the terminal
## slot's history), then one award in the P19 profile (floor(score / 100) LP
## plus the completed Ambition's reward), exactly once per run id. The books
## are checked against each other on every load: every award must equal the
## award of its saved record; a record without an award (an interrupted
## finalization, or a profile that lost generations) is awarded again in run
## order from the record alone, so nothing is lost or earned twice.
const P19Slot := preload("res://domain/p19_state.gd")
const P19Kind := preload("res://app/p19_run_kind.gd")
const P19Codec := preload("res://persistence/p19_generation_codec.gd")
const P19StoreCodec := preload("res://app/p19_store_codec.gd")
const P19Book := preload("res://app/p19_record_book.gd")
const P19Profile := preload("res://app/p19_profile.gd")
const P19Tx := preload("res://app/p19_transaction.gd")
const P19MonthScript := preload("res://domain/p19_month.gd")
const Ambitions := preload("res://domain/p19_ambitions.gd")
const P19Geo := preload("res://domain/p16_geography.gd")
const P19_ROOT := "user://towngame/p19"
const P19_KEYS := {"normal": "Normal", "ambition_trial": "Ambition Trial"}
const P19_RECORD_DIRS := {"normal": "records", "ambition_trial": "trial_records"}
const P19_PROFILE_DIRS := {"normal": "profile", "ambition_trial": "trial_profile"}

## Ambition Trial: the run number (River crossroads, sheltered bend: the
## Guild Charter's run, so its genuine card history is a known route), and
## the town month by which the chosen Tier I must be complete (provisional).
const TRIAL := "ambition_trial"
const TRIAL_SERIAL := 18
const TRIAL_DEADLINE := 31
const TRIAL_RECOMMENDED := "thriving"

var _p19_key := "normal"
var _p19_kind: P19Kind
var _p19_tx: P19Tx
var _p19_store_codec: P19StoreCodec
var _ambition_errors: Array[String] = []
## Awards re-earned from records by the last book load (diagnostic).
var reconciled_awards := 0


func _init(key: String = "normal", root: String = P19_ROOT, io: StorageIOScript = null) -> void:
	# The P18 constructor only builds objects (no storage access); every one of
	# them is replaced by its P19 counterpart below.
	super(key, root, io)
	_p19_key = key
	var normal := key == "normal"
	_p18_key = key
	_p12_key = "normal" if normal else TRIAL
	_profile_key = "normal" if normal else "challenge"
	_slot_key = "normal"
	_scenario = "normal"
	_root = root.trim_suffix("/")
	_directory = _root + "/" + key
	_p19_kind = P19Kind.new("normal")
	if key == TRIAL:
		_p19_kind.fixed_serial = TRIAL_SERIAL
	_p18_kind = _p19_kind
	_legacy_kind = _p19_kind
	_kind = _legacy_kind
	_p19_store_codec = P19StoreCodec.new("normal")
	_slot_store = P18PracticeStore.new(_directory, io, _p19_store_codec) if key == TRIAL else StoreScript.new(_directory, io, _p19_store_codec)
	_p19_tx = P19Tx.new(_slot_store, _p19_kind, io)
	_p18_tx = _p19_tx
	_legacy_tx = _p19_tx
	_chronicle_tx = _legacy_tx
	_slot_tx = _legacy_tx
	_tx = _legacy_tx
	_records = P19Book.new(_root + "/" + str(P19_RECORD_DIRS.get(key, "records")), io)
	_profile = P19Profile.new(_root + "/" + str(P19_PROFILE_DIRS.get(key, "profile")), "normal" if normal else "challenge", io)


static func p19_records_directory(root: String = P19_ROOT) -> String:
	return root.trim_suffix("/") + "/" + P19_RECORD_DIRS["normal"]


static func p19_profile_directory(root: String = P19_ROOT) -> String:
	return root.trim_suffix("/") + "/" + P19_PROFILE_DIRS["normal"]


func get_p19_key() -> String:
	return _p19_key


func is_trial() -> bool:
	return _p19_key == TRIAL


func _p19() -> P19Slot:
	return _legacy_slot() as P19Slot


func _valid_location() -> bool:
	if not P19_KEYS.has(_p19_key):
		return false
	var overlaps := false
	for other in [DEFAULT_DIRECTORY, P5ControllerScript.ROOT, P6ControllerScript.ROOT, P7_ROOT, P8_ROOT, P9_ROOT, P10_ROOT, P11_ROOT, P12_ROOT_DIR,
			P13_ROOT_DIR, P14_ROOT_DIR, P15_ROOT, P16_ROOT, "user://towngame/p17", P18_ROOT]:
		var taken := _normalized(other)
		for mine in [_normalized(_directory), _normalized(_root)]:
			if mine == taken or mine.begins_with(taken + "/") or taken.begins_with(mine + "/"):
				overlaps = true
	return not overlaps and is_allowed_directory(_directory) and _directory.begins_with("user://") and _directory == _directory.simplify_path()


# --- Books, ranks and runs ---------------------------------------------------------------

## The snapshot the next run starts with: the P19 profile's four P11 ranks,
## three Progression ranks and the unlocked Ambition tiers (Normal); none and
## all Tier I for the Ambition Trial.
func _set_run_ranks() -> void:
	super._set_run_ranks()
	_p19_kind.ambition_unlocks = Ambitions.all_tier_one() if is_practice() else (_profile as P19Profile).unlocked()


## Reads the records and the profile and settles them against each other:
## every award must be the award of its saved record (score, run, Ambition
## and LP); records without an award, all later than the last award, are
## awarded in run order. Anything else is refused (fail closed).
func _load_books() -> bool:
	if is_practice():
		return super._load_books()
	_book_errors.clear()
	_books_ok = false
	reconciled_awards = 0
	if not _records.reload():
		_book_errors.append("The run records cannot be read: " + "; ".join(PackedStringArray(_records.get_errors())))
		return false
	if not _profile.reload():
		_book_errors.append("The Legacy profile cannot be read: " + "; ".join(PackedStringArray(_profile.get_errors())))
		return false
	var last := 0
	for award in _profile.awards():
		var record := _records.find(award.id)
		var expected := P19Book.award_of(record) if not record.is_empty() else {}
		if record.is_empty() or record.score != award.score or record.serial != award.serial or int(expected["lp"]) != int(award.lp) \
				or expected["ambition"] != award.ambition or int(expected["ambition_tier"]) != int(award.ambition_tier) \
				or int(expected["ambition_lp"]) != int(award.ambition_lp):
			_book_errors.append("The Legacy profile holds an award that is not the award of its run record (%s)." % award.id)
			return false
		last = maxi(last, int(award.serial))
	for record in _records.get_records():
		if not _profile.find_award(record.id).is_empty():
			continue
		if int(record.serial) < last:
			_book_errors.append("The Legacy profile is missing the award of an earlier run (%s)." % record.id)
			return false
		var claimed := _profile.claim(record)
		if claimed != Profile.Result.ADDED and claimed != Profile.Result.ALREADY:
			_book_errors.append("The award of run %s could not be saved: %s" % [record.id, "; ".join(PackedStringArray(_profile.get_errors()))])
			return false
		reconciled_awards += 1
		last = int(record.serial)
	_books_ok = true
	_set_run_ranks()
	return true


## Opens the slot (P18 order) and then checks the run's founding unlock
## snapshot against the verified books: unlocks only ever grow, so a run can
## never hold a tier the profile has not opened (the Trial: Tier I only). A
## slot that does is refused (fail closed), never awarded.
func open() -> bool:
	_ambition_errors.clear()
	var opened := super.open()
	if opened and not _snapshot_ok(_p19()):
		_tx.fail_closed("The run's Ambition tiers are not the ones the Legacy profile opened.")
		return false
	return opened


func _snapshot_ok(slot: P19Slot) -> bool:
	if slot == null:
		return true
	var allowed: Dictionary = Ambitions.all_tier_one() if is_practice() else (_profile as P19Profile).unlocked()
	for f in Ambitions.FAMILIES:
		if int(slot.ambition["unlocked"][f]) > int(allowed[f]):
			return false
	return true


func purchase_blocker(talent: String) -> String:
	if is_practice():
		return "Talents are bought on the Legacy screen of your P19 Normal settlement."
	return super.purchase_blocker(talent)


func start_new_run(expected_token: int, abandon: bool = false) -> bool:
	_ambition_errors.clear()
	return super.start_new_run(expected_token, abandon)


func _finalize(slot: LegacySlot) -> void:
	_final_errors.clear()
	_record_errors.clear()
	if slot == null or not slot.is_finished():
		_final_state = "none"
		_record_state = "none"
		return
	if is_practice():
		# Practice: nothing to record, award or unlock.
		_final_state = "saved"
		_record_state = "saved"
		return
	var record := P19Book.record_of_p19(slot)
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


## The run's LP if it ended now: floor(final score / 100) plus the completed
## Ambition's reward; -1 while active or in practice.
func get_award_preview() -> int:
	var slot := _p19()
	if is_practice() or slot == null or not slot.is_finished():
		return -1
	var record := P19Book.record_of_p19(slot)
	return int(P19Book.award_of(record)["lp"]) if not record.is_empty() else -1


func get_profile_view() -> Dictionary:
	var view := super.get_profile_view()
	var profile := _profile as P19Profile
	var ok := _books_ok and not is_practice()
	view["ambition_unlocks"] = profile.unlocked() if ok else Ambitions.all_tier_one()
	view["ambition_lp"] = profile.ambition_lp() if ok else 0
	view["reconciled_awards"] = reconciled_awards
	return view


# --- Ambition ----------------------------------------------------------------------------

func has_pending_ambition() -> bool:
	var slot := _p19()
	return slot != null and not slot.is_finished() and slot.ambition_pending()


## Why the Ambition cannot be decided now ("" when it can).
func ambition_blocker() -> String:
	if is_busy():
		return "Saving; try again in a moment."
	if get_phase() != Phase.READY:
		return "Resolve the save problem first."
	if not has_pending_ambition():
		return "This run's Ambition is already decided."
	if is_region_reveal_pending():
		return "Read your region and press Begin first."
	return ""


## The Ambition of the run: P19Ambitions.view (status, family, tier, target,
## reward, derived progress, remaining) plus, while pending, the options of
## the founding unlock snapshot, the token and the blocker; the region view
## (the same targets and rewards in every region; its pros and cons are the
## trade-offs) and the run's region affinities. {} without a slot.
func get_ambition_view() -> Dictionary:
	var slot := _p19()
	if slot == null:
		return {}
	var view := Ambitions.view(slot.ambition, slot.ambition_progress())
	view["pending"] = has_pending_ambition()
	view["practice"] = is_practice()
	view["region"] = P19Geo.view(slot.region())
	view["region_affinities"] = P18Cards.region_affinities(slot.region())
	view["months_sealed"] = slot.sealed_months()
	if view["pending"]:
		view["options"] = Ambitions.options(slot.ambition_unlocked())
		view["token"] = P19MonthScript.ambition_token(slot)
		view["blocker"] = ambition_blocker()
	return view


## The derived per-month Ambition timeline of the visible Chronicle rows (for
## the Chronicle view; [] without a chosen Ambition).
func get_ambition_timeline() -> Array:
	var slot := _p19()
	if slot == null:
		return []
	return Ambitions.timeline(slot.ambition, slot.chronicle, int(slot.folded.get("months", 0)), slot.cards["history"])


## Chooses tier of family for this run (irrevocable). True only when the
## decision was saved and is shown.
func choose_ambition(token: Dictionary, family: String, tier: int) -> bool:
	return _commit_ambition(token, P19MonthScript.choose_ambition_event(token, family, tier))


## No Ambition for this run (irrevocable).
func decline_ambition(token: Dictionary) -> bool:
	return _commit_ambition(token, P19MonthScript.decline_event(token))


## Like a card commit: a new generation with a fresh plan; unsealed edits are
## carried over through the guarded plan command (get_plan_carry()).
func _commit_ambition(token: Dictionary, event: Dictionary) -> bool:
	_ambition_errors.clear()
	_plan_carry = {}
	var reason := ambition_blocker()
	if not reason.is_empty():
		_ambition_errors.append(reason)
		return false
	var edits := {}
	for change in pending_changes():
		edits[change["id"]] = change["to"]
	var before: Variant = _p19()
	var run := [before.serial, before.started] if before != null else []
	var ok := _p19_tx.commit_ambition(int(token.get("generation", -1)), event)
	if not ok:
		_ambition_errors.assign(_p19_tx.get_errors())
		_carry_waiting = {"edits": edits, "run": run} if get_phase() != Phase.READY else {}
		return false
	_carry_plan(edits, run)
	return true


func _finish_waiting_carry(exposed: bool) -> void:
	if not exposed or _carry_waiting.is_empty():
		return
	var waiting := _carry_waiting
	_carry_waiting = {}
	if not get_card_outcome().is_empty() or not get_ambition_outcome().is_empty():
		_carry_plan(waiting["edits"], waiting["run"])


func get_ambition_errors() -> Array[String]:
	return _ambition_errors.duplicate()


## The outcome of the decision commit that produced the baseline ({} after
## anything else).
func get_ambition_outcome() -> Dictionary:
	return _p19_tx.get_ambition_outcome()


## The Ambition comes before the first milestone card.
func card_blocker() -> String:
	var reason := super.card_blocker()
	if not reason.is_empty():
		return reason
	if has_pending_ambition():
		return "Choose this run's Ambition (or No Ambition) first."
	return ""


# --- Seal ----------------------------------------------------------------------------------

func can_seal() -> bool:
	return super.can_seal() and not has_pending_ambition() and (not is_trial() or get_trial_view().get("status", "") == "active")


func seal(expected_token: int) -> bool:
	if has_pending_ambition():
		_chronicle_tx.refuse(["Choose this run's Ambition (or No Ambition) before sealing the month."] as Array[String])
		return false
	if is_trial() and get_trial_view().get("status", "") != "active":
		_chronicle_tx.refuse(["The Ambition Trial has ended; restart it to play again."] as Array[String])
		return false
	return super.seal(expected_token)


# --- Ambition Trial (practice) ---------------------------------------------------------------

## The Trial goal from the saved slot: {status (active, complete, failed,
## overthrown), family, tier, open_month, deadline, months_left, progress,
## recommended}; {} outside the Trial. Complete when the chosen Tier I is
## complete; failed when No Ambition was chosen or the deadline passed first.
func get_trial_view() -> Dictionary:
	var slot := _p19()
	if not is_trial() or slot == null:
		return {}
	var progress := slot.ambition_progress()
	var status := "active"
	if slot.is_finished():
		status = "overthrown"
	elif int(progress["complete_month"]) > 0:
		status = "complete"
	elif str(slot.ambition["status"]) == "declined":
		status = "failed"
	elif slot.town.month >= TRIAL_DEADLINE:
		status = "failed"
	return {"status": status, "family": slot.ambition["family"], "tier": slot.ambition["tier"], "open_month": slot.town.month,
		"deadline": TRIAL_DEADLINE, "months_left": maxi(0, TRIAL_DEADLINE - int(slot.town.month)), "progress": progress,
		"recommended": TRIAL_RECOMMENDED, "serial": slot.serial, "pending": slot.ambition_pending()}


## Practice restart (same region and hands, the Ambition open again).
func can_restart_challenge() -> bool:
	return is_trial() and _opened and _p19() != null and get_phase() == Phase.READY and not is_busy()


## The Trial's suggested card: the next card of the run's genuine Guild
## warm-up history (GuildFixture.WARMUP) when it is in the shown hand, else
## "" (any choice stays valid). {} outside the Trial.
func get_trial_card_hint() -> Dictionary:
	var slot := _p19()
	if not is_trial() or slot == null or slot.ambition_pending():
		return {}
	var pending := slot.pending_offer()
	var index: int = (slot.cards["history"] as Array).size()
	var hint := ""
	if not pending.is_empty() and index < GuildFixture.WARMUP.size() and ((pending["hands"] as Array).back() as Array).has(GuildFixture.WARMUP[index]):
		hint = GuildFixture.WARMUP[index]
	return {"index": index, "card": hint, "label": str(P18Cards.LABELS.get(hint, "")) if not hint.is_empty() else ""}


## Practice-only suggested plan (P18 GuildFixture.suggested_plan, the genuine
## adaptive plan). Uses the ordinary guarded edits; never seals, never decides
## the Ambition, never chooses a card and never touches a Normal run.
func apply_trial_suggestion() -> bool:
	if not is_trial() or has_pending_ambition() or has_pending_offer() or not can_seal():
		return false
	var target: Variant = GuildFixture.suggested_plan(_p19())
	var live: Variant = _tx.peek_plan()
	if target == null or live == null:
		return false
	var edits := {}
	var current: Dictionary = live.get_values()
	var values: Dictionary = target.get_values()
	for key in values:
		if current.get(key) != values[key]:
			edits[key] = values[key]
	return edits.is_empty() or apply_edits(edits)


## Stage-B interface instrumentation: the P19 store codec's memo hits.
func get_view_stats() -> Dictionary:
	var stats := _p19_tx.get_view_stats()
	stats["memo_hits"] = _p19_store_codec.memo_hits
	return stats
