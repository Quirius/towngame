extends "res://app/p19_month_controller.gd"
## One P20 slot (docs/P20_DIFFICULTY.md): the P19 controller API (calendar,
## climate, politics, crises, policies, storage, cover, taxes, score,
## Chronicle, runs, records, Legacy profile, purchases, the Regional Market,
## production, the treasury, the run's fixed region with its reveal, the
## milestone cards and the Ambition) over a P20 slot, plus the run's
## difficulty and the two Legacy achievements that open the Ambitions and
## Hard.
##
## Slots. user://towngame/p20/normal (P20 Normal: real P20 profile in
## user://towngame/p20/profile, records in user://towngame/p20/records) and
## user://towngame/p20/difficulty_trial (the Proving Ground practice: fixed
## run number TRIAL_SERIAL, both gates open, all Tier I; no talents, no
## record, no Legacy Points, no achievement; its records and profile
## directories are never written; older attempts are archived by the P18
## practice store, never deleted). The P1-P4 directories and the P5-P19 roots
## are refused before any storage access; nothing is migrated, read or
## written there, so P19 stays playable as it is.
##
## Founding. open() writes (or loads) the opening generation with the region,
## the opening hand and the founding gates of the verified profile. Then, in
## order, and each only when its gate was open at founding: the difficulty
## (Normal or Hard, its own generation, before the region reveal), the region
## reveal (Begin, P16), the Ambition (P19), then cards and Seals. A closed
## gate shows no screen: a fresh profile founds a Normal run without an
## Ambition at once. A founding snapshot above the verified profile is
## refused (fail closed).
##
## Finalization (Normal and Hard). An actual overthrow saves the terminal
## slot, then the P20 record (difficulty, base score, final score, Ambition),
## then one award (floor(final score / 100) LP plus the fixed Ambition
## reward), exactly once per run id. The books are checked against each other
## on every load (every award must equal the award of its saved record,
## difficulty included); records without awards are awarded again in run
## order, which also restores the achievements, since they are folded from
## the awards alone.
const P20Slot := preload("res://domain/p20_state.gd")
const P20Kind := preload("res://app/p20_run_kind.gd")
const P20StoreCodec := preload("res://app/p20_store_codec.gd")
const P20Book := preload("res://app/p20_record_book.gd")
const P20Profile := preload("res://app/p20_profile.gd")
const P20Tx := preload("res://app/p20_transaction.gd")
const P20MonthScript := preload("res://domain/p20_month.gd")
const DifficultyRules := preload("res://domain/p20_difficulty.gd")
const PressureRules := preload("res://domain/p20_pressure.gd")
const P20Climate := preload("res://domain/p6_climate.gd")
const P20Geo := preload("res://domain/p16_geography.gd")
const P20Legacy := preload("res://domain/p11_legacy.gd")
const P20_ROOT := "user://towngame/p20"
const P20_KEYS := {"normal": "Normal", "difficulty_trial": "Proving Ground"}
const P20_RECORD_DIRS := {"normal": "records", "difficulty_trial": "trial_records"}
const P20_PROFILE_DIRS := {"normal": "profile", "difficulty_trial": "trial_profile"}

## Proving Ground: run 18 (the Ambition Trial's and Guild Charter's run, so
## the genuine warm-up cards are a known route), Hard, any Tier I Ambition,
## secured before town month P20_TRIAL_DEADLINE (provisional; Stage C
## verifies the route on Hard).
const P20_TRIAL := "difficulty_trial"
const P20_TRIAL_SERIAL := 18
const P20_TRIAL_DEADLINE := 31
const P20_TRIAL_LEVEL := "hard"
const P20_TRIAL_RECOMMENDED := "thriving"

var _p20_key := "normal"
var _p20_kind: P20Kind
var _p20_tx: P20Tx
var _p20_store_codec: P20StoreCodec
var _difficulty_errors: Array[String] = []


func _init(key: String = "normal", root: String = P20_ROOT, io: StorageIOScript = null) -> void:
	# The P19 constructor only builds objects (no storage access); every one of
	# them is replaced by its P20 counterpart below.
	super(key, root, io)
	_p20_key = key
	var normal := key == "normal"
	_p19_key = key
	_p18_key = key
	_p12_key = "normal" if normal else P20_TRIAL
	_profile_key = "normal" if normal else "challenge"
	_slot_key = "normal"
	_scenario = "normal"
	_root = root.trim_suffix("/")
	_directory = _root + "/" + key
	_p20_kind = P20Kind.new("normal")
	if key == P20_TRIAL:
		_p20_kind.fixed_serial = P20_TRIAL_SERIAL
	_p19_kind = _p20_kind
	_p18_kind = _p20_kind
	_legacy_kind = _p20_kind
	_kind = _legacy_kind
	_p20_store_codec = P20StoreCodec.new("normal")
	_slot_store = P18PracticeStore.new(_directory, io, _p20_store_codec) if key == P20_TRIAL else StoreScript.new(_directory, io, _p20_store_codec)
	_p20_tx = P20Tx.new(_slot_store, _p20_kind, io)
	_p19_tx = _p20_tx
	_p18_tx = _p20_tx
	_legacy_tx = _p20_tx
	_chronicle_tx = _legacy_tx
	_slot_tx = _legacy_tx
	_tx = _legacy_tx
	_records = P20Book.new(_root + "/" + str(P20_RECORD_DIRS.get(key, "records")), io)
	_profile = P20Profile.new(_root + "/" + str(P20_PROFILE_DIRS.get(key, "profile")), "normal" if normal else "challenge", io)


static func p20_records_directory(root: String = P20_ROOT) -> String:
	return root.trim_suffix("/") + "/" + P20_RECORD_DIRS["normal"]


static func p20_profile_directory(root: String = P20_ROOT) -> String:
	return root.trim_suffix("/") + "/" + P20_PROFILE_DIRS["normal"]


func get_p20_key() -> String:
	return _p20_key


func is_trial() -> bool:
	return _p20_key == P20_TRIAL


func _p20() -> P20Slot:
	return _legacy_slot() as P20Slot


func _valid_location() -> bool:
	if not P20_KEYS.has(_p20_key):
		return false
	var overlaps := false
	for other in [DEFAULT_DIRECTORY, P5ControllerScript.ROOT, P6ControllerScript.ROOT, P7_ROOT, P8_ROOT, P9_ROOT, P10_ROOT, P11_ROOT, P12_ROOT_DIR,
			P13_ROOT_DIR, P14_ROOT_DIR, P15_ROOT, P16_ROOT, "user://towngame/p17", P18_ROOT, P19_ROOT]:
		var taken := _normalized(other)
		for mine in [_normalized(_directory), _normalized(_root)]:
			if mine == taken or mine.begins_with(taken + "/") or taken.begins_with(mine + "/"):
				overlaps = true
	return not overlaps and is_allowed_directory(_directory) and _directory.begins_with("user://") and _directory == _directory.simplify_path()


# --- Books, ranks and runs ---------------------------------------------------------------

## The snapshot the next run starts with: P19's (ranks, Progression, Ambition
## tiers) plus the gates of the verified P20 profile; everything open for the
## Proving Ground.
func _set_run_ranks() -> void:
	super._set_run_ranks()
	_p20_kind.gates = DifficultyRules.open_gates() if is_practice() else (_profile as P20Profile).gates()


## P19's settlement of the books with the P20 award (difficulty and base
## score included): every award must be the award of its saved record;
## records without an award, all later than the last award, are awarded in
## run order (the profile fold refuses one that uses a gate not yet opened).
## Anything else is refused (fail closed).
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
		var expected := P20Book.p20_award_of(record) if not record.is_empty() else {}
		var same := not record.is_empty()
		if same:
			for key in ["score", "lp", "ambition", "ambition_tier", "ambition_lp", "difficulty", "base_score"]:
				if str(expected[key]) != str(award[key]):
					same = false
			same = same and int(record.serial) == int(award.serial)
		if not same:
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


## P19's check of the founding tiers, plus the founding gates: a run can
## never hold a gate the verified profile has not opened.
func _snapshot_ok(slot: P19Slot) -> bool:
	if slot == null:
		return true
	if not super._snapshot_ok(slot):
		return false
	var p20 := slot as P20Slot
	if p20 == null:
		return false
	var allowed: Dictionary = DifficultyRules.open_gates() if is_practice() else (_profile as P20Profile).gates()
	var founded := p20.founding_gates()
	for g in DifficultyRules.GATES:
		if bool(founded[g]) and not bool(allowed[g]):
			return false
	return true


func open() -> bool:
	_difficulty_errors.clear()
	return super.open()


func purchase_blocker(talent: String) -> String:
	if is_practice():
		return "Talents are bought on the Legacy screen of your P20 Normal settlement."
	return super.purchase_blocker(talent)


func start_new_run(expected_token: int, abandon: bool = false) -> bool:
	_difficulty_errors.clear()
	return super.start_new_run(expected_token, abandon)


func _finalize(slot: LegacySlot) -> void:
	_final_errors.clear()
	_record_errors.clear()
	if slot == null or not slot.is_finished():
		_final_state = "none"
		_record_state = "none"
		return
	if is_practice():
		# Practice: nothing to record, award, unlock or achieve.
		_final_state = "saved"
		_record_state = "saved"
		return
	var record := P20Book.record_of_p20(slot)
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
	var slot := _p20()
	if is_practice() or slot == null or not slot.is_finished():
		return -1
	var record := P20Book.record_of_p20(slot)
	return int(P20Book.p20_award_of(record)["lp"]) if not record.is_empty() else -1


## P19's profile view plus the achievements ({ambitions, ambitions_by, hard,
## hard_by}) and the Legacy Achievements list (each gate's requirement and
## state).
func get_profile_view() -> Dictionary:
	var view := super.get_profile_view()
	var ok := _books_ok and not is_practice()
	var achieved: Dictionary = (_profile as P20Profile).achievements() if ok else DifficultyRules.no_achievements()
	view["achievements"] = achieved
	view["achievement_list"] = DifficultyRules.achievements_view(achieved)
	return view


## P12's score view with the difficulty: total stays the Chronicle (base)
## total; final, score_bp and lp are the run's at its difficulty.
func get_score_view() -> Dictionary:
	var view := super.get_score_view()
	var slot := _p20()
	if slot == null or view.is_empty():
		return view
	view["base_total"] = slot.total
	view["final"] = slot.final_score()
	view["difficulty"] = slot.applied_level()
	view["score_bp"] = DifficultyRules.score_bp(slot.applied_level())
	view["lp"] = P20Legacy.award_lp(slot.final_score())
	return view


## The run's final score (the Chronicle total at its difficulty); -1 before
## open.
func get_final_score() -> int:
	var slot := _p20()
	return slot.final_score() if slot != null else -1


# --- Difficulty --------------------------------------------------------------------------

func has_pending_difficulty() -> bool:
	var slot := _p20()
	return slot != null and not slot.is_finished() and slot.difficulty_pending()


## Why the difficulty cannot be decided now ("" when it can).
func difficulty_blocker() -> String:
	if is_busy():
		return "Saving; try again in a moment."
	if get_phase() != Phase.READY:
		return "Resolve the save problem first."
	var slot := _p20()
	if slot != null and not slot.hard_open():
		return "Hard is locked; this run is Normal."
	if not has_pending_difficulty():
		return "This run's difficulty is already decided."
	return ""


## The difficulty of the run: {level (normal, hard or pending), applied,
## label, pending, hard_open, ambitions_open, practice, pressure (effective),
## base_pressure, score_bp, base_total, final_score}, plus while pending the
## options (Normal and Hard), the token and the blocker. A run founded with
## Hard locked is never pending, so its choice is never shown. {} without a
## slot.
func get_difficulty_view() -> Dictionary:
	var slot := _p20()
	if slot == null:
		return {}
	var view := {"level": slot.difficulty_level(), "applied": slot.applied_level(), "label": str(DifficultyRules.LABELS.get(slot.applied_level(), "")),
		"pending": has_pending_difficulty(), "hard_open": slot.hard_open(), "ambitions_open": slot.ambitions_open(), "practice": is_practice(),
		"pressure": slot.world_pressure(), "base_pressure": P12CrisisRules.pressure(slot.month_index()),
		"score_bp": DifficultyRules.score_bp(slot.applied_level()), "base_total": slot.total, "final_score": slot.final_score()}
	if view["pending"]:
		view["options"] = DifficultyRules.options()
		view["token"] = P20MonthScript.difficulty_token(slot)
		view["blocker"] = difficulty_blocker()
	return view


## Chooses the run's difficulty (irrevocable). True only when the decision
## was saved and is shown.
func choose_difficulty(token: Dictionary, level: String) -> bool:
	return _commit_difficulty(token, P20MonthScript.difficulty_event(token, level))


## Like a card or Ambition commit: a new generation with a fresh plan;
## unsealed edits are carried over through the guarded plan command.
func _commit_difficulty(token: Dictionary, event: Dictionary) -> bool:
	_difficulty_errors.clear()
	_plan_carry = {}
	var reason := difficulty_blocker()
	if reason.is_empty() and str(event.get("level", "")) == DifficultyRules.HARD and not is_practice() \
			and not bool((_profile as P20Profile).gates().get("hard", false)):
		reason = "Hard is locked."
	if not reason.is_empty():
		_difficulty_errors.append(reason)
		return false
	var edits := {}
	for change in pending_changes():
		edits[change["id"]] = change["to"]
	var before: Variant = _p20()
	var run := [before.serial, before.started] if before != null else []
	var ok := _p20_tx.commit_difficulty(int(token.get("generation", -1)), event)
	if not ok:
		_difficulty_errors.assign(_p20_tx.get_errors())
		_carry_waiting = {"edits": edits, "run": run} if get_phase() != Phase.READY else {}
		return false
	_carry_plan(edits, run)
	return true


func get_difficulty_errors() -> Array[String]:
	return _difficulty_errors.duplicate()


## The outcome of the difficulty commit that produced the baseline ({} after
## anything else).
func get_difficulty_outcome() -> Dictionary:
	return _p20_tx.get_difficulty_outcome()


func _finish_waiting_carry(exposed: bool) -> void:
	if not exposed or _carry_waiting.is_empty():
		return
	var waiting := _carry_waiting
	_carry_waiting = {}
	if not get_card_outcome().is_empty() or not get_ambition_outcome().is_empty() or not get_difficulty_outcome().is_empty():
		_carry_plan(waiting["edits"], waiting["run"])


## The region is revealed after the difficulty.
func acknowledge_region() -> bool:
	if has_pending_difficulty():
		return false
	return super.acknowledge_region()


# --- Ambition with the gates ---------------------------------------------------------------

func ambition_blocker() -> String:
	if is_busy():
		return "Saving; try again in a moment."
	if get_phase() != Phase.READY:
		return "Resolve the save problem first."
	var slot := _p20()
	if slot != null and not slot.ambitions_open():
		return "Ambitions are locked for this run."
	if has_pending_difficulty():
		return "Choose this run's difficulty first."
	return super.ambition_blocker()


## P19's Ambition view plus locked (the run was founded with the Ambitions
## closed: no choice is shown) and the P20 token (none while the difficulty
## is pending).
func get_ambition_view() -> Dictionary:
	var view := super.get_ambition_view()
	var slot := _p20()
	if slot == null or view.is_empty():
		return view
	view["locked"] = not slot.ambitions_open()
	if bool(view.get("pending", false)):
		view["token"] = P20MonthScript.ambition_token(slot)
	return view


func card_blocker() -> String:
	if not is_busy() and get_phase() == Phase.READY and has_pending_difficulty():
		return "Choose this run's difficulty first."
	return super.card_blocker()


# --- Seal ----------------------------------------------------------------------------------

func can_seal() -> bool:
	return super.can_seal() and not has_pending_difficulty()


func seal(expected_token: int) -> bool:
	if has_pending_difficulty():
		_chronicle_tx.refuse(["Choose this run's difficulty before sealing the month."] as Array[String])
		return false
	if is_trial() and not has_pending_ambition() and get_trial_view().get("status", "") != "active":
		_chronicle_tx.refuse(["The Proving Ground has ended; restart it to play again."] as Array[String])
		return false
	return super.seal(expected_token)


# --- Views at the run's difficulty ------------------------------------------------------------

func get_world_pressure() -> Dictionary:
	var slot := _p20()
	if slot == null:
		return {}
	var view := PressureRules.outlook(slot.applied_level(), slot.month_index(), slot.town, P16Slot.allows_new_crises_p16("normal"))
	view["base_pressure"] = P12CrisisRules.pressure(slot.month_index())
	view["difficulty"] = slot.applied_level()
	return view


func get_crisis_views() -> Array:
	var slot := _p20()
	return PressureRules.views(slot.applied_level(), slot.crises, slot.month_index()) if slot != null else []


func get_last_crisis_views() -> Array:
	var slot := _p20()
	if slot == null or slot.crisis.is_empty():
		return []
	return PressureRules.views(slot.applied_level(), slot.crisis["active"], slot.crisis["index"])


func _last_crisis_modifiers() -> Dictionary:
	var slot := _p20()
	var climate := get_last_climate()
	if slot == null or climate.is_empty() or slot.crisis.is_empty():
		return {}
	var base := PressureRules.modifiers(slot.applied_level(), P20Climate.modifiers(climate), slot.crisis["active"])
	return P20Geo.scale_crisis(slot.region(), base) if not base.is_empty() else base


func get_market_view() -> Dictionary:
	var view := super.get_market_view()
	var slot := _p20()
	if slot == null or view.is_empty() or view.get("forecast", false):
		return view
	var quotes: Dictionary = P20MonthScript.quotes_for(slot)
	quotes[P16R.PLANKS] = P20MonthScript.plank_quote_for(slot)
	view["quotes"] = quotes
	return view


## The forecast political month at the run's difficulty, with the Hard
## extras (hard_unrest, hard_legitimacy; 0 on Normal).
func get_political_forecast() -> Dictionary:
	if is_terminal():
		return {}
	var forecast := get_forecast()
	var policy := get_policy_forecast()
	var slot := _p20()
	if forecast == null or not forecast.is_ok() or policy.is_empty() or slot == null:
		return {}
	var hardened := P20MonthScript.politics_of(slot, forecast.get_record(), policy)
	if hardened.is_empty():
		return {}
	var month: Dictionary = hardened["month"]
	month["hard_unrest"] = hardened["unrest_extra"]
	month["hard_legitimacy"] = hardened["legitimacy_extra"]
	return month


func get_political_breakdown() -> Dictionary:
	var view := super.get_political_breakdown()
	var hardened := get_political_forecast()
	if view.is_empty() or hardened.is_empty():
		return view
	view["difficulty"] = _p20().applied_level()
	view["hard_unrest"] = hardened["hard_unrest"]
	view["hard_legitimacy"] = hardened["hard_legitimacy"]
	return view


func get_last_political_breakdown() -> Dictionary:
	var view := super.get_last_political_breakdown()
	var report: Dictionary = get_last_outcome().get("difficulty", {})
	if view.is_empty():
		return view
	view["difficulty"] = str(report.get("level", DifficultyRules.NORMAL))
	view["hard_unrest"] = int(report.get("unrest_extra", 0))
	view["hard_legitimacy"] = int(report.get("legitimacy_extra", 0))
	return view


func get_committed_comparison() -> Dictionary:
	var plan: Variant = _tx.peek_plan()
	var slot := _p20()
	if plan == null or slot == null or is_terminal():
		return {}
	var values: Dictionary = plan.get_values()
	for family in Policy.FAMILIES:
		values[Policy.choice_id(family)] = slot.policy[family]
	var frozen := P20MonthScript.freeze(slot, values)
	var forecast: Variant = P20MonthScript.project(slot, frozen)
	if forecast == null or not forecast.is_ok():
		return {}
	var policy := PolicyKind.project_policy(slot, slot.policy)
	var hardened := P20MonthScript.politics_of(slot, forecast.get_record(), policy) if not policy.is_empty() else {}
	return {
		"effects": P12Tax.effects(forecast.get_record(), slot.policy, slot.town.fixture_inputs, slot.crisis_modifiers()), "policy": policy,
		"politics": hardened.get("month", {}),
	}


# --- Proving Ground (practice) -----------------------------------------------------------------

## The practice goal from the saved slot: {status (active, complete, failed,
## overthrown), reason, level, family, tier, open_month, deadline,
## months_left, progress, recommended, serial, difficulty_pending, pending,
## objectives [{id, label, done}], gates (how the real gates are earned)};
## {} outside the practice. Complete when the run is Hard and its chosen
## Tier I is complete; failed when Normal or No Ambition was chosen or the
## deadline passed first.
func get_trial_view() -> Dictionary:
	var slot := _p20()
	if not is_trial() or slot == null:
		return {}
	var progress := slot.ambition_progress()
	var complete := int(progress["complete_month"]) > 0
	var status := "active"
	var reason := ""
	if slot.is_finished():
		status = "overthrown"
		reason = "The town overthrew its Lord."
	elif not slot.difficulty_pending() and not slot.is_hard():
		status = "failed"
		reason = "The Proving Ground is played on Hard."
	elif complete and slot.is_hard():
		status = "complete"
	elif str(slot.ambition["status"]) == "declined":
		status = "failed"
		reason = "The Proving Ground needs an Ambition."
	elif slot.town.month >= P20_TRIAL_DEADLINE:
		status = "failed"
		reason = "The Ambition was not secured before month %d." % P20_TRIAL_DEADLINE
	var objectives := [
		{"id": "hard", "label": "Choose Hard.", "done": slot.is_hard()},
		{"id": "ambition", "label": "Choose a Tier I Ambition (Thriving population I is the suggested route).", "done": Ambitions.is_chosen(slot.ambition)},
		{"id": "secure", "label": "Secure it before month %d." % P20_TRIAL_DEADLINE, "done": complete and slot.is_hard()},
	]
	return {"status": status, "reason": reason, "level": slot.difficulty_level(), "family": slot.ambition["family"], "tier": slot.ambition["tier"],
		"open_month": slot.town.month, "deadline": P20_TRIAL_DEADLINE, "months_left": maxi(0, P20_TRIAL_DEADLINE - int(slot.town.month)),
		"progress": progress, "recommended": P20_TRIAL_RECOMMENDED, "recommended_level": P20_TRIAL_LEVEL, "serial": slot.serial,
		"difficulty_pending": slot.difficulty_pending(), "pending": slot.ambition_pending(), "objectives": objectives,
		"gates": DifficultyRules.achievements_view(DifficultyRules.no_achievements())}


## Stage-B interface instrumentation: the P20 store codec's memo hits.
func get_view_stats() -> Dictionary:
	var stats := _p20_tx.get_view_stats()
	stats["memo_hits"] = _p20_store_codec.memo_hits
	return stats
