extends "res://app/p16_month_controller.gd"
## One P17 slot (docs/P17_MILESTONE_CARDS.md): the P16 controller API
## (calendar, climate, politics, crises, policies, storage, cover, taxes,
## score, Chronicle, runs, records, Legacy profile, purchases, the Regional
## Market, production, the treasury and the run's fixed region with its
## reveal) over a P17 slot, plus the milestone cards: the pending offer, the
## atomic choice and reroll commits, the card ledger, the next milestone and
## the Seal gate while a card is waiting.
##
## Slots. user://towngame/p17/normal (P17 Normal: real P17 profile in
## user://towngame/p17/profile, records in user://towngame/p17/records) and
## user://towngame/p17/charter (the Charter Year practice challenge: fixed run
## number CHARTER_SERIAL, so the same region and the same hands every
## attempt; no talents, no record, no Legacy Points; its records and profile
## directories are never written). The P1-P4 directories and the P5-P16
## roots are refused before any storage access; nothing is migrated, read or
## written there.
##
## Order of a month. open() writes (or loads) the opening generation with the
## region and the opening hand. The region reveal comes first (Begin, P16);
## only then can a card be chosen or rerolled, and the Seal is refused while
## any milestone card is waiting (no banked choice). Each choice and each
## reroll is its own generation (P17Transaction.commit_card), named by the
## offer token, so a stale, repeated or foreign request is refused and a
## failed write leaves the previous state.
##
## No free reroll. A fresh Normal run cannot be abandoned before its first
## sealed month (P16 rule, kept), the hand is saved before it is shown and a
## cold reopen shows the same hand; a reroll is spent before the new hand is
## shown.
const P17Slot := preload("res://domain/p17_state.gd")
const P17Kind := preload("res://app/p17_run_kind.gd")
const P17Codec := preload("res://persistence/p17_generation_codec.gd")
const P17Book := preload("res://app/p17_record_book.gd")
const P17Profile := preload("res://app/p17_profile.gd")
const P17Tx := preload("res://app/p17_transaction.gd")
const P17MonthScript := preload("res://domain/p17_month.gd")
const P17Cards := preload("res://domain/p17_cards.gd")
const P17Prog := preload("res://domain/p17_progression.gd")
const P17P3 := preload("res://domain/p3_rules.gd")
const P17_ROOT := "user://towngame/p17"
const P17_KEYS := {"normal": "Normal", "charter": "Charter Year"}
const P17_RECORD_DIRS := {"normal": "records", "charter": "charter_records"}
const P17_PROFILE_DIRS := {"normal": "profile", "charter": "charter_profile"}

## Charter Year: run number (fixed region and hands), the goal and its window.
const CHARTER := "charter"
const CHARTER_SERIAL := 17
const CHARTER_CARDS := 2
const CHARTER_MONTHS := 4
const CHARTER_DEADLINE := 8

var _p17_key := "normal"
var _p17_kind: P17Kind
var _p17_tx: P17Tx
var _card_errors: Array[String] = []
var _plan_carry: Dictionary = {}
var _carry_waiting: Dictionary = {}


func _init(key: String = "normal", root: String = P17_ROOT, io: StorageIOScript = null) -> void:
	super("normal", root, io)
	_p17_key = key
	var normal := key == "normal"
	_p16_key = "normal"
	_p15_key = "normal"
	_p14_key = "normal"
	_p13_key = "normal"
	# P12 decides practice (no record, no award) from this key.
	_p12_key = "normal" if normal else CHARTER
	_profile_key = "normal" if normal else "challenge"
	_slot_key = "normal"
	_scenario = "normal"
	_root = root.trim_suffix("/")
	_directory = _root + "/" + key
	_p17_kind = P17Kind.new("normal")
	if key == CHARTER:
		_p17_kind.fixed_serial = CHARTER_SERIAL
	_legacy_kind = _p17_kind
	_kind = _legacy_kind
	_slot_store = StoreScript.new(_directory, io, P17Codec.new("normal"))
	_p17_tx = P17Tx.new(_slot_store, _legacy_kind, io)
	_legacy_tx = _p17_tx
	_chronicle_tx = _legacy_tx
	_slot_tx = _legacy_tx
	_tx = _legacy_tx
	_records = P17Book.new(_root + "/" + str(P17_RECORD_DIRS.get(key, "records")), io)
	_profile = P17Profile.new(_root + "/" + str(P17_PROFILE_DIRS.get(key, "profile")), "normal" if normal else "challenge", io)


static func p17_records_directory(root: String = P17_ROOT) -> String:
	return root.trim_suffix("/") + "/" + P17_RECORD_DIRS["normal"]


static func p17_profile_directory(root: String = P17_ROOT) -> String:
	return root.trim_suffix("/") + "/" + P17_PROFILE_DIRS["normal"]


func get_p17_key() -> String:
	return _p17_key


func is_charter() -> bool:
	return _p17_key == CHARTER


func _p17() -> P17Slot:
	return _legacy_slot() as P17Slot


func _valid_location() -> bool:
	if not P17_KEYS.has(_p17_key):
		return false
	var overlaps := false
	for other in [DEFAULT_DIRECTORY, P5ControllerScript.ROOT, P6ControllerScript.ROOT, P7_ROOT, P8_ROOT, P9_ROOT, P10_ROOT, P11_ROOT, P12_ROOT_DIR,
			P13_ROOT_DIR, P14_ROOT_DIR, P15_ROOT, P16_ROOT]:
		var taken := _normalized(other)
		for mine in [_normalized(_directory), _normalized(_root)]:
			if mine == taken or mine.begins_with(taken + "/") or taken.begins_with(mine + "/"):
				overlaps = true
	return not overlaps and is_allowed_directory(_directory) and _directory.begins_with("user://") and _directory == _directory.simplify_path()


# --- Books, ranks and runs ---------------------------------------------------------------

## The ranks the next run starts with: the P17 profile's four P11 ranks and
## three Progression ranks (Normal); none for the Charter Year.
func _set_run_ranks() -> void:
	if is_practice():
		_legacy_kind.talents = Legacy.empty_ranks()
		_p17_kind.progression = P17Prog.empty_ranks()
		return
	var split := P17Prog.split_profile_ranks(_profile.ranks())
	_legacy_kind.talents = split[0]
	_p17_kind.progression = split[1]


func _load_books() -> bool:
	var ok := super._load_books()
	if ok:
		_set_run_ranks()
	return ok


func open() -> bool:
	_opened = true
	_inspected = null
	_final_state = "none"
	_final_errors.clear()
	_record_state = "none"
	_record_errors.clear()
	_card_errors.clear()
	_plan_carry = {}
	_carry_waiting = {}
	if not _valid_location():
		_tx.fail_closed("Invalid settlement or save directory.")
		return false
	if not _load_books():
		_tx.fail_closed(_book_errors[0])
		return false
	_set_run_ranks()
	_kind.first_serial = CHARTER_SERIAL if is_practice() else _records.next_serial()
	var opened := _tx.open()
	if opened:
		_sync_record()
	return opened


func purchase_blocker(talent: String) -> String:
	if is_practice():
		return "Talents are bought on the Legacy screen of your P17 Normal settlement."
	return super.purchase_blocker(talent)


## The Charter Year restarts freely (practice, same hands); a fresh Normal
## run can never be left before its first sealed month (P16).
func region_restart_blocked() -> bool:
	return false if is_practice() else super.region_restart_blocked()


func start_new_run(expected_token: int, abandon: bool = false) -> bool:
	_card_errors.clear()
	return super.start_new_run(expected_token, abandon or is_practice())


## The run's Progression ranks (snapshot); {} without a run.
func get_progression() -> Dictionary:
	var slot := _p17()
	return slot.progression() if slot != null else {}


func get_profile_view() -> Dictionary:
	var view := super.get_profile_view()
	if not _books_ok:
		view["ranks"] = P17Prog.empty_profile_ranks()
	return view


# --- Cards ---------------------------------------------------------------------------------

func has_pending_offer() -> bool:
	var slot := _p17()
	return slot != null and not slot.is_finished() and not slot.pending_offer().is_empty()


## Why no card can be chosen or rerolled now ("" when it can).
func card_blocker() -> String:
	if is_busy():
		return "Saving; try again in a moment."
	if get_phase() != Phase.READY:
		return "Resolve the save problem first."
	if not has_pending_offer():
		return "No milestone card is waiting."
	if is_region_reveal_pending():
		return "Read your region and press Begin first."
	return ""


## The pending offer (P17Month.offer_view: card faces, odds, rerolls,
## can_reroll, queued, threshold, token) plus blocker; {} when none waits.
func get_offer_view() -> Dictionary:
	var slot := _p17()
	if slot == null or slot.is_finished():
		return {}
	var view := P17MonthScript.offer_view(slot)
	if view.is_empty():
		return view
	view["blocker"] = card_blocker()
	view["population"] = P17P3.population_total(slot.town.population)
	return view


## Claims card_id from the offer named by token (get_offer_view().token).
## True only when the choice was saved and is shown.
func choose_card(token: Dictionary, card_id: String) -> bool:
	return _commit_card(token, P17MonthScript.choose_event(token, card_id))


## Spends one reroll on the offer named by token: a whole new hand, saved
## before it is shown.
func reroll_offer(token: Dictionary) -> bool:
	return _commit_card(token, P17MonthScript.reroll_event(token))


## A card commit is a new generation with a fresh plan (the old plan is
## frozen to the old generation, so it can never be sealed). The unsealed
## edits of the open month are snapshotted first and, once the commit is
## saved and shown, applied again to the new plan through the ordinary
## guarded plan command (apply_edits), only within the same run; an edit the
## new town refuses is reported in get_plan_carry(), never dropped silently.
func _commit_card(token: Dictionary, event: Dictionary) -> bool:
	_card_errors.clear()
	_plan_carry = {}
	var reason := card_blocker()
	if not reason.is_empty():
		_card_errors.append(reason)
		return false
	var edits := {}
	for change in pending_changes():
		edits[change["id"]] = change["to"]
	var before: Variant = _p17()
	var run := [before.serial, before.started] if before != null else []
	var ok := _p17_tx.commit_card(int(token.get("generation", -1)), event)
	if not ok:
		_card_errors.assign(_p17_tx.get_errors())
		# A retry or reconcile may still expose this commit: keep the snapshot.
		_carry_waiting = {"edits": edits, "run": run} if get_phase() != Phase.READY else {}
		return false
	_carry_plan(edits, run)
	return true


func retry_save() -> bool:
	var saved := super.retry_save()
	_finish_waiting_carry(saved)
	return saved


func reconcile() -> bool:
	var exposed := super.reconcile()
	_finish_waiting_carry(exposed)
	return exposed


func discard_failed_save() -> bool:
	var discarded := super.discard_failed_save()
	if discarded:
		_carry_waiting = {}
	return discarded


func _finish_waiting_carry(exposed: bool) -> void:
	if not exposed or _carry_waiting.is_empty():
		return
	var waiting := _carry_waiting
	_carry_waiting = {}
	if not get_card_outcome().is_empty():
		_carry_plan(waiting["edits"], waiting["run"])


func _carry_plan(edits: Dictionary, run: Array) -> void:
	if edits.is_empty():
		return
	var kept: Array = []
	var left := edits.duplicate(true)
	var slot := _p17()
	if slot != null and run == [slot.serial, slot.started]:
		if apply_edits(left):
			kept = left.keys()
			left.clear()
		else:
			# One at a time, repeated while any is accepted (workforce edits
			# can depend on each other's order).
			var progress := true
			while progress and not left.is_empty():
				progress = false
				for id in left.keys():
					if apply_edits({id: left[id]}):
						kept.append(id)
						left.erase(id)
						progress = true
	kept.sort()
	var dropped: Array = left.keys()
	dropped.sort()
	_plan_carry = {"kept": kept, "dropped": dropped}


## The unsealed plan edits carried over the last card commit: {kept [ids],
## dropped [ids]} ({} when the plan held no edits). Dropped ids are back at
## the new town's defaults.
func get_plan_carry() -> Dictionary:
	return _plan_carry.duplicate(true)


func get_card_errors() -> Array[String]:
	return _card_errors.duplicate()


## The outcome of the last card commit ({} after a Seal or an opening).
func get_card_outcome() -> Dictionary:
	return _p17_tx.get_card_outcome()


## The run's cards: {history [{index, threshold, month, id, label, tier,
## tier_label, type, affinity, affinity_label, target}], technologies
## [{id, label, text}], buildings, homes, rerolls, affinity counts, region
## affinities, peak, population, next threshold, queued, pending, odds at the
## next milestone (and its gates), progression}; {} without a slot.
func get_cards_view() -> Dictionary:
	var slot := _p17()
	if slot == null or slot.cards.is_empty():
		return {}
	var block: Dictionary = slot.cards
	var ledger: Dictionary = block["ledger"]
	var history := []
	for e in block["history"]:
		var c := P17Cards.card(str(e["chosen"]))
		history.append({"index": e["index"], "threshold": e["threshold"], "month": e["month"], "id": e["chosen"], "label": P17Cards.LABELS[e["chosen"]],
			"tier": c["tier"], "tier_label": P17Cards.TIER_LABELS[c["tier"]], "type": c["type"], "affinity": c["affinity"],
			"affinity_label": P17Cards.AFFINITY_LABELS[c["affinity"]], "target": e["target"], "hands": (e["hands"] as Array).size()})
	var techs := []
	for id in ledger["technologies"]:
		techs.append({"id": id, "label": P17Cards.LABELS[id], "text": str(P17Cards.TEXT.get(id, ""))})
	var pending := slot.pending_offer()
	var next_threshold: int = int(pending["threshold"]) if not pending.is_empty() else int(block["next_threshold"])
	var progression: Dictionary = block["progression"]
	return {
		"history": history, "technologies": techs, "buildings": (slot.town.buildings as Dictionary).duplicate(), "homes": ledger["homes"],
		"housing_units": slot.town.housing_units, "rerolls": ledger["rerolls"], "affinity": (ledger["affinity"] as Dictionary).duplicate(),
		"region_affinities": P17Cards.region_affinities(slot.region()), "peak": block["peak"],
		"population": P17P3.population_total(slot.town.population), "next_threshold": block["next_threshold"], "queued": (block["queue"] as Array).size(),
		"pending": not pending.is_empty(), "odds": P17Cards.tier_odds(next_threshold, ledger, progression), "odds_threshold": next_threshold,
		"gates": P17Cards.TIER_GATES.duplicate(), "caps": P17Cards.ODDS_CAP.duplicate(), "progression": progression.duplicate(),
		"claimed": history.size(), "commits": slot.card_commits(),
	}


# --- Seal ----------------------------------------------------------------------------------

func can_seal() -> bool:
	return super.can_seal() and not has_pending_offer() and (not is_charter() or get_charter_view().get("status", "") == "active")


## Refused while a milestone card is waiting (no banked choice) and after the
## Charter Year has ended.
func seal(expected_token: int) -> bool:
	if has_pending_offer():
		_chronicle_tx.refuse(["Choose this milestone's card before sealing the month."] as Array[String])
		return false
	if is_charter() and get_charter_view().get("status", "") != "active":
		_chronicle_tx.refuse(["The Charter Year has ended; restart it to play again."] as Array[String])
		return false
	return super.seal(expected_token)


# --- Charter Year --------------------------------------------------------------------------

## The Charter Year goal from the saved slot: {claimed, months, met, short,
## goal_cards, goal_months, deadline, status (active, complete, failed,
## overthrown)}; {} outside the challenge.
func get_charter_view() -> Dictionary:
	var slot := _p17()
	if not is_charter() or slot == null:
		return {}
	var months: int = slot.sealed_months()
	var met := 0
	for row in slot.chronicle:
		if int(row["food_supplied"]) >= int(row["food_required"]) and int(row["heating_supplied"]) >= int(row["heating_required"]):
			met += 1
	var claimed: int = (slot.cards["history"] as Array).size()
	var short := months - met
	var status := "active"
	if slot.is_finished():
		status = "overthrown"
	elif short > 0:
		status = "failed"
	elif claimed >= CHARTER_CARDS and met >= CHARTER_MONTHS:
		status = "complete"
	elif months >= CHARTER_DEADLINE:
		status = "failed"
	return {"claimed": claimed, "months": months, "met": met, "short": short, "goal_cards": CHARTER_CARDS, "goal_months": CHARTER_MONTHS,
		"deadline": CHARTER_DEADLINE, "status": status, "serial": slot.serial, "peak": slot.cards["peak"]}
