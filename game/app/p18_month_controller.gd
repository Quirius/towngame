extends "res://app/p16_month_controller.gd"
## One P18 slot (docs/P18_MILESTONE_CARDS.md): the P16 controller API
## (calendar, climate, politics, crises, policies, storage, cover, taxes,
## score, Chronicle, runs, records, Legacy profile, purchases, the Regional
## Market, production, the treasury and the run's fixed region with its
## reveal) over a P18 slot, plus the milestone cards: the pending offer, the
## atomic choice and reroll commits, the card ledger, the next milestone and
## the Seal gate while a card is waiting.
##
## Slots. user://towngame/p18/normal (P18 Normal: real P18 profile in
## user://towngame/p18/profile, records in user://towngame/p18/records) and
## user://towngame/p18/charter (the Guild Charter practice challenge: fixed run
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
## reroll is its own generation (P18Transaction.commit_card), named by the
## offer token, so a stale, repeated or foreign request is refused and a
## failed write leaves the previous state.
##
## No free reroll. A fresh Normal run cannot be abandoned before its first
## sealed month (P16 rule, kept), the hand is saved before it is shown and a
## cold reopen shows the same hand; a reroll is spent before the new hand is
## shown.
const P18Slot := preload("res://domain/p18_state.gd")
const P18Kind := preload("res://app/p18_run_kind.gd")
const P18Codec := preload("res://persistence/p18_generation_codec.gd")
const P18StoreCodec := preload("res://app/p18_store_codec.gd")
const P18PracticeStore := preload("res://app/p18_practice_store.gd")
const P18Book := preload("res://app/p18_record_book.gd")
const P18Profile := preload("res://app/p18_profile.gd")
const P18Tx := preload("res://app/p18_transaction.gd")
const P18MonthScript := preload("res://domain/p18_month.gd")
const P18Cards := preload("res://domain/p18_cards.gd")
const P18Prog := preload("res://domain/p18_progression.gd")
const P18P3 := preload("res://domain/p3_rules.gd")
const P18_ROOT := "user://towngame/p18"
const P18_KEYS := {"normal": "Normal", "guild_charter": "Guild Charter"}
const P18_RECORD_DIRS := {"normal": "records", "guild_charter": "charter_records"}
const P18_PROFILE_DIRS := {"normal": "profile", "guild_charter": "charter_profile"}

## Charter Year: run number (fixed region and hands), the goal and its window.
const CHARTER := "guild_charter"
const GuildFixture := preload("res://app/p18_guild_fixture.gd")
const CHARTER_SERIAL := GuildFixture.SERIAL
const CHARTER_CARDS := 12
const CHARTER_MONTHS := 0
const CHARTER_DEADLINE := GuildFixture.DEADLINE

var _p18_key := "normal"
var _p18_kind: P18Kind
var _p18_tx: P18Tx
var _card_errors: Array[String] = []
var _plan_carry: Dictionary = {}
var _carry_waiting: Dictionary = {}
var _store_codec: P18StoreCodec
var _guide_key := ""
var _guide: Dictionary = {}


func _init(key: String = "normal", root: String = P18_ROOT, io: StorageIOScript = null) -> void:
	super("normal", root, io)
	_p18_key = key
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
	_p18_kind = P18Kind.new("normal")
	if key == CHARTER:
		_p18_kind.fixed_serial = CHARTER_SERIAL
	_legacy_kind = _p18_kind
	_kind = _legacy_kind
	_store_codec = P18StoreCodec.new("normal")
	_slot_store = P18PracticeStore.new(_directory, io, _store_codec) if key == CHARTER else StoreScript.new(_directory, io, _store_codec)
	_p18_tx = P18Tx.new(_slot_store, _legacy_kind, io)
	_legacy_tx = _p18_tx
	_chronicle_tx = _legacy_tx
	_slot_tx = _legacy_tx
	_tx = _legacy_tx
	_records = P18Book.new(_root + "/" + str(P18_RECORD_DIRS.get(key, "records")), io)
	_profile = P18Profile.new(_root + "/" + str(P18_PROFILE_DIRS.get(key, "profile")), "normal" if normal else "challenge", io)


static func p18_records_directory(root: String = P18_ROOT) -> String:
	return root.trim_suffix("/") + "/" + P18_RECORD_DIRS["normal"]


static func p18_profile_directory(root: String = P18_ROOT) -> String:
	return root.trim_suffix("/") + "/" + P18_PROFILE_DIRS["normal"]


func get_p18_key() -> String:
	return _p18_key


func is_charter() -> bool:
	return _p18_key == CHARTER


func _p18() -> P18Slot:
	return _legacy_slot() as P18Slot


func _valid_location() -> bool:
	if not P18_KEYS.has(_p18_key):
		return false
	var overlaps := false
	for other in [DEFAULT_DIRECTORY, P5ControllerScript.ROOT, P6ControllerScript.ROOT, P7_ROOT, P8_ROOT, P9_ROOT, P10_ROOT, P11_ROOT, P12_ROOT_DIR,
			P13_ROOT_DIR, P14_ROOT_DIR, P15_ROOT, P16_ROOT, "user://towngame/p17"]:
		var taken := _normalized(other)
		for mine in [_normalized(_directory), _normalized(_root)]:
			if mine == taken or mine.begins_with(taken + "/") or taken.begins_with(mine + "/"):
				overlaps = true
	return not overlaps and is_allowed_directory(_directory) and _directory.begins_with("user://") and _directory == _directory.simplify_path()


# --- Books, ranks and runs ---------------------------------------------------------------

## The ranks the next run starts with: the P18 profile's four P11 ranks and
## three Progression ranks (Normal); none for the Guild Charter.
func _set_run_ranks() -> void:
	if is_practice():
		_legacy_kind.talents = Legacy.empty_ranks()
		_p18_kind.progression = P18Prog.empty_ranks()
		return
	var split := P18Prog.split_profile_ranks(_profile.ranks())
	_legacy_kind.talents = split[0]
	_p18_kind.progression = split[1]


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
		return _prepare_if_guild_opening()
	return opened


func purchase_blocker(talent: String) -> String:
	if is_practice():
		return "Talents are bought on the Legacy screen of your P18 Normal settlement."
	return super.purchase_blocker(talent)


## The Guild Charter restarts freely (practice, same hands); a fresh Normal
## run can never be left before its first sealed month (P16).
func region_restart_blocked() -> bool:
	return false if is_practice() else super.region_restart_blocked()


func start_new_run(expected_token: int, abandon: bool = false) -> bool:
	_card_errors.clear()
	var restarted := super.start_new_run(expected_token, abandon or is_practice())
	return _prepare_if_guild_opening() if restarted else false


## The run's Progression ranks (snapshot); {} without a run.
func get_progression() -> Dictionary:
	var slot := _p18()
	return slot.progression() if slot != null else {}


func get_profile_view() -> Dictionary:
	var view := super.get_profile_view()
	if not _books_ok:
		view["ranks"] = P18Prog.empty_profile_ranks()
	return view


# --- Cards ---------------------------------------------------------------------------------

func has_pending_offer() -> bool:
	var slot := _p18()
	return slot != null and not slot.is_finished() and not slot.pending_offer().is_empty()


## Why no card can be chosen or rerolled now ("" when it can).
func card_blocker() -> String:
	if is_busy():
		return "Saving; try again in a moment."
	if get_phase() != Phase.READY:
		return "Resolve the save problem first."
	if _guild_unprepared():
		return "Guild Charter is not prepared yet. Retry or reopen the challenge."
	if not has_pending_offer():
		return "No milestone card is waiting."
	if is_region_reveal_pending():
		return "Read your region and press Begin first."
	return ""


## The pending offer (P18Month.offer_view: card faces, odds, rerolls,
## can_reroll, queued, threshold, token) plus blocker; {} when none waits.
const Specialization := preload("res://domain/p18_specialization.gd")

func get_offer_view() -> Dictionary:
	var slot := _p18()
	if slot == null or slot.is_finished():
		return {}
	var view := P18MonthScript.offer_view(slot)
	if view.is_empty():
		return view
	view["blocker"] = card_blocker()
	view["population"] = P18P3.population_total(slot.town.population)
	var ledger: Dictionary = slot.cards["ledger"]
	var spec: Dictionary = ledger["specialization"]
	view["specialization"] = spec.duplicate(true)
	var promised := P18Cards.guaranteed_card(ledger, int(view["threshold"]))
	for face in view["cards"]:
		var c := P18Cards.card(str(face["id"]))
		face["locks_identity"] = Specialization.would_lock(spec, ledger["affinity"], str(c["affinity"]))
		face["exclusive_tier"] = c.get("specialization", 0)
		face["hybrid"] = c.get("hybrid", [])
		face["guaranteed"] = c["id"] == promised
	return view


## Claims card_id from the offer named by token (get_offer_view().token).
## True only when the choice was saved and is shown.
func choose_card(token: Dictionary, card_id: String) -> bool:
	return _commit_card(token, P18MonthScript.choose_event(token, card_id))


## Spends one reroll on the offer named by token: a whole new hand, saved
## before it is shown.
func reroll_offer(token: Dictionary) -> bool:
	return _commit_card(token, P18MonthScript.reroll_event(token))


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
	var before: Variant = _p18()
	var run := [before.serial, before.started] if before != null else []
	var ok := _p18_tx.commit_card(int(token.get("generation", -1)), event)
	if not ok:
		_card_errors.assign(_p18_tx.get_errors())
		# A retry or reconcile may still expose this commit: keep the snapshot.
		_carry_waiting = {"edits": edits, "run": run} if get_phase() != Phase.READY else {}
		return false
	_carry_plan(edits, run)
	return true


func retry_save() -> bool:
	var saved := super.retry_save()
	_finish_waiting_carry(saved)
	return _prepare_if_guild_opening() if saved else false


func reconcile() -> bool:
	var exposed := super.reconcile()
	_finish_waiting_carry(exposed)
	return _prepare_if_guild_opening() if exposed else false


func discard_failed_save() -> bool:
	var discarded := super.discard_failed_save()
	if discarded:
		_carry_waiting = {}
	# The opening generation is not playable until the canonical Guild checkpoint
	# has been committed. A discard may leave the original opening on disk.
	return _prepare_if_guild_opening() if discarded else false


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
	var slot := _p18()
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
	return _p18_tx.get_card_outcome()


## The run's cards: {history [{index, threshold, month, id, label, tier,
## tier_label, type, affinity, affinity_label, target}], technologies
## [{id, label, text}], buildings, homes, rerolls, affinity counts, region
## affinities, peak, population, next threshold, queued, pending, odds at the
## next milestone (and its gates), progression}; {} without a slot.
func get_cards_view() -> Dictionary:
	var slot := _p18()
	if slot == null or slot.cards.is_empty():
		return {}
	var block: Dictionary = slot.cards
	var ledger: Dictionary = block["ledger"]
	var history := []
	var identity := Specialization.empty()
	var points := {}
	for a in P18Cards.AFFINITIES:
		points[a] = 0
	for e in block["history"]:
		var c := P18Cards.card(str(e["chosen"]))
		points[c["affinity"]] = int(points[c["affinity"]]) + 1
		var updated := Specialization.after_claim(identity, points, str(c["affinity"]), false)
		var recognized := ""
		if int(updated["tier"]) > int(identity["tier"]):
			recognized = "%s tier %d" % [P18Cards.AFFINITY_LABELS[updated["primary"]], updated["tier"]]
		identity = updated
		history.append({"recognition": recognized,"index": e["index"], "threshold": e["threshold"], "month": e["month"], "id": e["chosen"], "label": P18Cards.LABELS[e["chosen"]],
			"tier": c["tier"], "tier_label": P18Cards.TIER_LABELS[c["tier"]], "type": c["type"], "affinity": c["affinity"],
			"affinity_label": P18Cards.AFFINITY_LABELS[c["affinity"]], "target": e["target"], "hands": (e["hands"] as Array).size()})
	var techs := []
	for id in ledger["technologies"]:
		techs.append({"id": id, "label": P18Cards.LABELS[id], "text": str(P18Cards.TEXT.get(id, ""))})
	var pending := slot.pending_offer()
	var next_threshold: int = int(pending["threshold"]) if not pending.is_empty() else int(block["next_threshold"])
	var progression: Dictionary = block["progression"]
	return {
		"history": history, "technologies": techs, "buildings": (slot.town.buildings as Dictionary).duplicate(), "homes": ledger["homes"],
		"housing_units": slot.town.housing_units, "rerolls": ledger["rerolls"], "affinity": (ledger["affinity"] as Dictionary).duplicate(),
		"region_affinities": P18Cards.region_affinities(slot.region()), "peak": block["peak"],
		"population": P18P3.population_total(slot.town.population), "next_threshold": block["next_threshold"], "queued": (block["queue"] as Array).size(),
		"pending": not pending.is_empty(), "odds": P18Cards.tier_odds(next_threshold, ledger, progression), "odds_threshold": next_threshold,
		"gates": P18Cards.TIER_GATES.duplicate(), "caps": P18Cards.ODDS_CAP.duplicate(), "progression": progression.duplicate(),
		"claimed": history.size(), "commits": slot.card_commits(), "specialization": ledger["specialization"].duplicate(true),
	}


# --- Seal ----------------------------------------------------------------------------------

func _guild_unprepared() -> bool:
	var slot := _p18()
	return is_charter() and slot != null and slot.sealed_months() == 0


func can_seal() -> bool:
	return not _guild_unprepared() and super.can_seal() and not has_pending_offer() and (not is_charter() or get_charter_view().get("status", "") == "active")


## Refused while a milestone card is waiting (no banked choice) and after the
## Charter Year has ended.
func seal(expected_token: int) -> bool:
	if _guild_unprepared():
		_chronicle_tx.refuse(["Guild Charter is not prepared yet. Retry or reopen the challenge."] as Array[String])
		return false
	if has_pending_offer():
		_chronicle_tx.refuse(["Choose this milestone's card before sealing the month."] as Array[String])
		return false
	if is_charter() and get_charter_view().get("status", "") != "active":
		_chronicle_tx.refuse(["The Guild Charter has ended; restart it to play again."] as Array[String])
		return false
	return super.seal(expected_token)


# --- Charter Year --------------------------------------------------------------------------

## The Guild Charter goal from the saved slot: {claimed, months, met, short,
## goal_cards, goal_months, deadline, status (active, complete, failed,
## overthrown)}; {} outside the challenge.
func get_charter_view() -> Dictionary:
	var slot := _p18()
	if not is_charter() or slot == null:
		return {}
	var months: int = slot.sealed_months()
	var met := 0
	for row in slot.chronicle:
		if int(row["food_supplied"]) >= int(row["food_required"]) and int(row["heating_supplied"]) >= int(row["heating_required"]):
			met += 1
	var claimed: int = (slot.cards["history"] as Array).size()
	var short := months - met
	var ledger: Dictionary = slot.cards["ledger"]
	var spec: Dictionary = ledger["specialization"]
	var status := "active"
	if slot.is_finished():
		status = "overthrown"
	elif spec["primary"] != "none" and spec["primary"] != "agriculture":
		status = "failed"
	elif spec["primary"] == "agriculture" and int(spec["tier"]) >= 2 and int(ledger["claims"]["shelterbelts"]) == 1:
		status = "complete"
	elif slot.town.month >= CHARTER_DEADLINE:
		status = "failed"
	return {"claimed": claimed, "months": months, "met": met, "short": short, "goal_cards": CHARTER_CARDS, "goal_months": CHARTER_MONTHS,
		"deadline": CHARTER_DEADLINE, "status": status, "serial": slot.serial, "peak": slot.cards["peak"], "open_month": slot.town.month,
		"agriculture": ledger["affinity"]["agriculture"], "forestry": ledger["affinity"]["forestry"], "primary": spec["primary"], "tier": spec["tier"], "hybrid": int(ledger["claims"]["shelterbelts"]) == 1}


func _prepare_if_guild_opening() -> bool:
	var state := _p18()
	if not is_charter() or state == null or state.sealed_months() != 0:
		return true
	return _p18_tx.prepare_guild(_p18_tx.get_seal_token())

## The Guild Charter restart is offered (practice only, saved state usable);
## the restart itself is restart_challenge(token), which Normal refuses.
func can_restart_challenge() -> bool:
	return is_charter() and _opened and _p18() != null and get_phase() == Phase.READY and not is_busy()


# --- Guild Charter guidance ----------------------------------------------------------------

## Agricultural points of identity tier II (P18Specialization.THRESHOLDS[1]).
const GUIDE_TIER_POINTS := 7
## Guidance follows the verified route only: deviations remain playable, but
## no speculative search is run on the UI thread.

## The Guild Charter's practice guidance ({} outside it or before the
## checkpoint is prepared): {status, agriculture, needed (Agricultural points
## still missing for tier II), hybrid, months_left (Seals before the
## deadline), on_route (every card since the checkpoint was the scripted
## one), deviation (what left the route, "" when on it), reachable, route
## [{index, threshold, action (choose or reroll), card, label}] (the steps
## that complete the goal from the saved cards: the scripted route while on
## it, otherwise no verified route is claimed), next (route[0] or {}),
## in_hand (next names a card of the shown hand)}.
##
## Read-only. Each later hand is the run's own draw (P18Cards.draw_hand with
## the seed of the run, milestone and hand, from the ledger the steps leave),
## so the steps hold exactly when they are followed; plan changes and Seals
## move only when a milestone is reached, never its cards. Nothing is drawn
## into the slot, saved or changed. Kept per saved generation.
func get_charter_guide() -> Dictionary:
	var view := get_charter_view()
	var slot := _p18()
	if view.is_empty() or slot == null or _guild_unprepared():
		return {}
	var key := "%d:%d:%d" % [slot.serial, slot.started, slot.generation]
	if key != _guide_key:
		_guide = _make_guide(slot, view)
		_guide_key = key
	return _guide.duplicate(true)


func _make_guide(slot: P18Slot, view: Dictionary) -> Dictionary:
	var guide := {"status": view["status"], "agriculture": int(view["agriculture"]), "needed": maxi(0, GUIDE_TIER_POINTS - int(view["agriculture"])),
		"hybrid": bool(view["hybrid"]), "months_left": maxi(0, CHARTER_DEADLINE - int(view["open_month"])), "on_route": false, "deviation": "",
		"reachable": false, "route": [], "next": {}, "in_hand": false}
	if view["status"] != "active":
		return guide
	var history: Array = slot.cards["history"]
	var start := GuildFixture.WARMUP.size()
	var on_route := history.size() >= start
	var scripted: Array = []
	for k in range(start, history.size()):
		var step := k - start
		var chosen := str(history[k]["chosen"])
		if step >= GuildFixture.ROUTE.size() or chosen != GuildFixture.ROUTE[step]:
			on_route = false
			guide["deviation"] = "At %d residents %s was claimed instead of %s." % [int(history[k]["threshold"]), P18Cards.LABELS[chosen],
				P18Cards.LABELS[GuildFixture.ROUTE[mini(step, GuildFixture.ROUTE.size() - 1)]]]
			break
	var route: Array = []
	if on_route:
		scripted = GuildFixture.ROUTE.slice(history.size() - start)
		route = _guide_follow(slot, scripted)
		if route.is_empty():
			on_route = false
			var pending := slot.pending_offer()
			if not pending.is_empty() and (pending["hands"] as Array).size() > 1 and not ((pending["hands"] as Array).back() as Array).has(scripted[0]):
				guide["deviation"] = "The reroll replaced the hand that held %s." % P18Cards.LABELS[scripted[0]]
			else:
				guide["deviation"] = "A reroll changed the later hands: the scripted cards are no longer all offered."
	# A deviation may still complete the real goal; a verified scripted route
	# is not guaranteed from that different hand. Keep Restart available.
	guide["on_route"] = on_route
	guide["route"] = route
	guide["reachable"] = not route.is_empty()
	if not route.is_empty():
		var next: Dictionary = route[0]
		guide["next"] = next
		var pending := slot.pending_offer()
		guide["in_hand"] = next["action"] == "choose" and not pending.is_empty() and int(pending["index"]) == int(next["index"]) \
				and ((pending["hands"] as Array).back() as Array).has(next["card"])
	return guide


func _guide_threshold(slot: P18Slot, index: int) -> int:
	return P18Cards.threshold_at(index, P18Slot.opening_population(), int(slot.cards["progression"]["pace"]))


## The ledger after claiming id from hand at threshold, exactly as
## P18Cards.choose applies it (a promised card in the hand is delivered).
func _guide_claim(ledger: Dictionary, hand: Array, id: String, threshold: int) -> Dictionary:
	var promised := P18Cards.guaranteed_card(ledger, threshold)
	return P18Cards.apply(ledger, id, not promised.is_empty() and hand.has(promised))["ledger"]


## The goal as get_charter_view() judges it ("complete").
func _guide_done(ledger: Dictionary) -> bool:
	var spec: Dictionary = ledger["specialization"]
	return spec["primary"] == "agriculture" and int(spec["tier"]) >= 2 and int(ledger["claims"]["shelterbelts"]) == 1


func _guide_step(index: int, threshold: int, action: String, id: String) -> Dictionary:
	return {"index": index, "threshold": threshold, "action": action, "card": id, "label": str(P18Cards.LABELS.get(id, "")) if not id.is_empty() else ""}


## The shown hand of the pending offer at index, else the run's first draw
## of milestone index from ledger.
func _guide_hand(slot: P18Slot, ledger: Dictionary, index: int) -> Array:
	var pending := slot.pending_offer()
	if not pending.is_empty() and int(pending["index"]) == index:
		return ((pending["hands"] as Array).back() as Array).duplicate()
	return P18Cards.draw_hand(slot.serial, index, 0, _guide_threshold(slot, index), ledger, slot.region(), slot.cards["progression"], [])


## The steps of cards claimed one per milestone from the next one on, or []
## when one of them is not in its hand or the goal is not met at the end.
func _guide_follow(slot: P18Slot, cards: Array) -> Array:
	var ledger: Dictionary = (slot.cards["ledger"] as Dictionary).duplicate(true)
	var index: int = (slot.cards["history"] as Array).size()
	var steps := []
	for id in cards:
		var t := _guide_threshold(slot, index)
		var hand := _guide_hand(slot, ledger, index)
		if not hand.has(id) or not P18Cards.blocker(str(id), ledger, t).is_empty():
			return []
		ledger = _guide_claim(ledger, hand, str(id), t)
		steps.append(_guide_step(index, t, "choose", str(id)))
		index += 1
	return steps if _guide_done(ledger) else []


# --- View snapshot and instrumentation (P18 interface) -------------------------------------

## The P18 interface brackets each refresh with begin_view()/end_view(): every
## read in between shares one copy of the saved state (P18Transaction).
func begin_view() -> void:
	_p18_tx.begin_view()


func end_view() -> void:
	_p18_tx.end_view()


## Tests: compare each shared view copy with its source at end_view().
func set_view_check(enabled: bool) -> void:
	_p18_tx.view_check = enabled


## P18Transaction.get_view_stats() plus memo_hits (store decodes answered by
## P18StoreCodec's memo).
func get_view_stats() -> Dictionary:
	var stats := _p18_tx.get_view_stats()
	stats["memo_hits"] = _store_codec.memo_hits
	return stats


## Practice-only recommended plan. Uses normal guarded edits; never seals,
## changes a card choice or changes the actual Normal run.
func apply_guild_suggestion() -> bool:
	if not is_charter() or has_pending_offer() or not can_seal():
		return false
	var target: Variant = GuildFixture.suggested_plan(_p18())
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
