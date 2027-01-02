extends "res://app/p21_month_controller.gd"
## The Holy Patronage practice slot (docs/P21_CHURCH.md, Stage B):
## user://towngame/p21/holy_patronage. The P21 controller over one fixed run
## (P21PatronageFixture.SERIAL; both gates closed: Normal, no Ambition, no
## difficulty screen), warmed to the Church milestone by the genuine route
## and saved as an ordinary P21 Seal generation; the P18 practice store keeps
## the latest generations and archives older attempts (never deletes them).
## No talents, no Progression, no record, no Legacy Points, no achievement:
## the practice records and profile directories are never written, and the
## real P21 profile is never read for it.
##
## A separate class, so the Stage A P21 controller (and its refusal of this
## key) is unchanged; the Normal slot never reaches this code.
##
## Goal (get_patronage_view): found the Parish church, pay a voluntary
## subsidy at a Seal, let the Church's charity ease a hardship month, claim
## Open Control when the seeded hands offer it, then seal its two transition
## months. The card choice stays the player's: the suggested card is the
## route's card when it is in the shown hand; another choice or a reroll is
## valid but leaves the verified route (Restart returns to it). Completed or
## overthrown attempts stop the Seal until Restart.
const PatronageFixture := preload("res://app/p21_patronage_fixture.gd")
const PatronageTx := preload("res://app/p21_patronage_transaction.gd")
const P18PracticeStoreScript := preload("res://app/p18_practice_store.gd")
const PatronageDifficulty := preload("res://domain/p20_difficulty.gd")
const PATRONAGE := "holy_patronage"
const PATRONAGE_KEYS := {"holy_patronage": "Holy Patronage"}
const PATRONAGE_RECORD_DIR := "patronage_records"
const PATRONAGE_PROFILE_DIR := "patronage_profile"

var _patronage_tx: PatronageTx
var _guide_cache_key := ""
var _guide_cache: Dictionary = {}
var _route_cache: Array = []


func _init(key: String = PATRONAGE, root: String = P21_ROOT, io: StorageIOScript = null) -> void:
	# The P21 constructor only builds objects (no storage access); the store,
	# transaction, books and keys are replaced by the practice ones below.
	super(key, root, io)
	_p21_key = key
	_p20_key = key
	_p19_key = key
	_p18_key = key
	# P12 decides practice (no record, no award) from this key.
	_p12_key = PATRONAGE
	_profile_key = "challenge"
	_p21_kind.fixed_serial = PatronageFixture.SERIAL
	_slot_store = P18PracticeStoreScript.new(_directory, io, _p21_store_codec)
	_patronage_tx = PatronageTx.new(_slot_store, _p21_kind, io)
	_p21_tx = _patronage_tx
	_p20_tx = _p21_tx
	_p19_tx = _p21_tx
	_p18_tx = _p21_tx
	_legacy_tx = _p21_tx
	_chronicle_tx = _legacy_tx
	_slot_tx = _legacy_tx
	_tx = _legacy_tx
	_records = P21Book.new(_root + "/" + PATRONAGE_RECORD_DIR, io)
	_profile = P21Profile.new(_root + "/" + PATRONAGE_PROFILE_DIR, "challenge", io)


func is_patronage() -> bool:
	return _p21_key == PATRONAGE


func _valid_location() -> bool:
	if not PATRONAGE_KEYS.has(_p21_key):
		return false
	var overlaps := false
	for other in [DEFAULT_DIRECTORY, P5ControllerScript.ROOT, P6ControllerScript.ROOT, P7_ROOT, P8_ROOT, P9_ROOT, P10_ROOT, P11_ROOT, P12_ROOT_DIR,
			P13_ROOT_DIR, P14_ROOT_DIR, P15_ROOT, P16_ROOT, "user://towngame/p17", P18_ROOT, P19_ROOT, P20_ROOT]:
		var taken := _normalized(other)
		for mine in [_normalized(_directory), _normalized(_root)]:
			if mine == taken or mine.begins_with(taken + "/") or taken.begins_with(mine + "/"):
				overlaps = true
	return not overlaps and is_allowed_directory(_directory) and _directory.begins_with("user://") and _directory == _directory.simplify_path()


## Practice ranks (none), all Tier I, and both gates closed: the run is
## Normal with no Ambition, exactly the route's opening.
func _set_run_ranks() -> void:
	super._set_run_ranks()
	_p21_kind.gates = PatronageDifficulty.closed_gates()


func purchase_blocker(_talent: String) -> String:
	return "Talents are bought on the Legacy screen of your P21 Normal settlement."


# --- Preparation -----------------------------------------------------------------------

func _patronage_unprepared() -> bool:
	var slot := _p21()
	return slot != null and not slot.is_finished() and slot.sealed_months() == 0


func _prepare_if_patronage_opening() -> bool:
	var slot := _p21()
	if slot == null or slot.sealed_months() != 0 or slot.is_finished() or get_phase() != Phase.READY:
		return true
	return _patronage_tx.prepare_patronage(_patronage_tx.get_seal_token())


func open() -> bool:
	var opened := super.open()
	return _prepare_if_patronage_opening() if opened else false


func start_new_run(expected_token: int, abandon: bool = false) -> bool:
	var restarted := super.start_new_run(expected_token, abandon or is_practice())
	return _prepare_if_patronage_opening() if restarted else false


func retry_save() -> bool:
	var saved := super.retry_save()
	return _prepare_if_patronage_opening() if saved else false


func reconcile() -> bool:
	var exposed := super.reconcile()
	return _prepare_if_patronage_opening() if exposed else false


func discard_failed_save() -> bool:
	var discarded := super.discard_failed_save()
	return _prepare_if_patronage_opening() if discarded else false


## Diagnostics of the last preparation: {checkpoint_uses, prepare_ms}.
func get_patronage_stats() -> Dictionary:
	return {"checkpoint_uses": _patronage_tx.patronage_checkpoint_uses, "prepare_ms": _patronage_tx.patronage_prepare_ms}


func can_restart_challenge() -> bool:
	return _opened and _p21() != null and get_phase() == Phase.READY and not is_busy()


# --- Gates -------------------------------------------------------------------------------

func card_blocker() -> String:
	if not is_busy() and get_phase() == Phase.READY and _patronage_unprepared():
		return "Holy Patronage is not prepared yet. Retry or reopen the challenge."
	return super.card_blocker()


## unprepared, active, complete or overthrown ("" without a slot).
func _status_of(slot: P21Slot) -> String:
	if slot == null:
		return ""
	if slot.is_finished():
		return "overthrown"
	if slot.sealed_months() == 0:
		return "unprepared"
	if bool(PatronageFixture.objectives_of(slot)["complete"]):
		return "complete"
	return "active"


func church_blocker() -> String:
	var reason := super.church_blocker()
	if reason.is_empty() and _status_of(_p21()) != "active":
		return "The Holy Patronage has ended; restart it to play again."
	return reason


func can_seal() -> bool:
	return not _patronage_unprepared() and super.can_seal() and _status_of(_p21()) == "active"


func seal(expected_token: int) -> bool:
	if _patronage_unprepared():
		_chronicle_tx.refuse(["Holy Patronage is not prepared yet. Retry or reopen the challenge."] as Array[String])
		return false
	var status := _status_of(_p21())
	if status != "active":
		_chronicle_tx.refuse(["The Holy Patronage is %s; restart it to play again." % ("complete" if status == "complete" else "over")] as Array[String])
		return false
	return super.seal(expected_token)


# --- The practice goal and guidance ------------------------------------------------------------

func _route() -> Array:
	if _route_cache.is_empty() and PatronageFixture.has_route():
		_route_cache = PatronageFixture.card_route()
	return _route_cache


## The practice view ({} outside a prepared slot): {status (unprepared,
## active, complete, overthrown), serial, open_month, objectives [{id, label,
## done}], on_route, deviation, next {index, threshold, card, label, in_hand}
## (the route's card of the pending milestone), church_threshold,
## control_threshold (the route's milestones), subsidy {suggested, current,
## blocker}, plan (the suggested plan can be prepared now)}. Read-only and
## kept per saved generation.
func get_patronage_view() -> Dictionary:
	var slot := _p21()
	if slot == null:
		return {}
	var key := "%d:%d:%d:%d" % [slot.serial, slot.started, slot.generation, get_phase()]
	if key == _guide_cache_key:
		return _guide_cache.duplicate(true)
	_guide_cache = _make_patronage_view(slot)
	_guide_cache_key = key
	return _guide_cache.duplicate(true)


func _make_patronage_view(slot: P21Slot) -> Dictionary:
	var route := _route()
	var marks := PatronageFixture.marks(route)
	var done := PatronageFixture.objectives_of(slot)
	var status := _status_of(slot)
	var objectives := [
		{"id": "found", "label": "Found the Parish church", "done": done["found"]},
		{"id": "subsidy", "label": "Pay a voluntary subsidy at a Seal", "done": done["subsidy"]},
		{"id": "charity", "label": "Church charity eases a hardship month", "done": done["charity"]},
		{"id": "control", "label": "Claim Open Control when it is offered", "done": done["control"]},
		{"id": "transition", "label": "Seal its two transition months", "done": done["transition"]},
	]
	var history: Array = slot.cards["history"]
	var on_route := not route.is_empty()
	var deviation := ""
	for i in history.size():
		if i >= route.size():
			break
		var chosen := str(history[i]["chosen"])
		if (history[i]["hands"] as Array).size() > 1:
			on_route = false
			deviation = "A reroll at %d residents left the verified route." % int(history[i]["threshold"])
			break
		if chosen != str(route[i]["card"]):
			on_route = false
			deviation = "At %d residents %s was claimed instead of %s." % [int(history[i]["threshold"]), ChurchCards.label(chosen), ChurchCards.label(str(route[i]["card"]))]
			break
	var next := {}
	var pending := slot.pending_offer()
	if on_route and not pending.is_empty():
		var hands: Array = pending["hands"]
		var index := int(pending["index"])
		if hands.size() > 1:
			on_route = false
			deviation = "A reroll at %d residents left the verified route." % int(pending["threshold"])
		elif index < route.size():
			var card := str(route[index]["card"])
			next = {"index": index, "threshold": int(pending["threshold"]), "card": card, "label": ChurchCards.label(card),
				"in_hand": (hands.back() as Array).has(card)}
	var subsidy := {"suggested": PatronageFixture.SUGGESTED_SUBSIDY, "current": int(slot.church["subsidy"]), "blocker": ""}
	if slot.church_founded() and int(slot.church["subsidy"]) != PatronageFixture.SUGGESTED_SUBSIDY:
		var reason := church_blocker()
		subsidy["blocker"] = reason if not reason.is_empty() else P21MonthScript.subsidy_blocker(slot, PatronageFixture.SUGGESTED_SUBSIDY)
	return {"status": status, "serial": slot.serial, "open_month": slot.town.month, "objectives": objectives, "on_route": on_route, "deviation": deviation,
		"next": next, "church_threshold": int(route[int(marks["church"])]["threshold"]) if int(marks["church"]) >= 0 else 0,
		"control_threshold": int(route[int(marks["control"])]["threshold"]) if int(marks["control"]) >= 0 else 0, "subsidy": subsidy,
		"founded": slot.church_founded(), "controlled": slot.church_controlled(), "transition": int(slot.church["transition"]),
		"plan": status == "active" and pending.is_empty() and slot.sealed_months() > 0}


## Practice-only suggested plan (the adaptive plan of the route) through the
## ordinary guarded edits; never seals, never chooses a card, never sets the
## subsidy.
func apply_patronage_suggestion() -> bool:
	if has_pending_offer() or not can_seal():
		return false
	var target: Variant = PatronageFixture.suggested_plan(_p21())
	var live: Variant = _tx.peek_plan()
	if target == null or live == null:
		return false
	var edits := {}
	var current: Dictionary = live.get_values()
	var values: Dictionary = target.get_values()
	for k in values:
		if current.get(k) != values[k]:
			edits[k] = values[k]
	return edits.is_empty() or apply_edits(edits)


## Sets the route's suggested standing subsidy through the ordinary subsidy
## commit (the player's own choice; any other amount stays valid).
func apply_suggested_subsidy() -> bool:
	var view := get_church_view()
	return set_church_subsidy(view.get("token", {}), PatronageFixture.SUGGESTED_SUBSIDY)
