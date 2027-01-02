extends "res://app/p20_month_controller.gd"
## One P21 slot (docs/P21_CHURCH.md): the P20 controller API (calendar,
## climate, politics, crises, policies, storage, cover, taxes, score,
## Chronicle, runs, records, Legacy profile, purchases, the Regional Market,
## production, the treasury, the region and its reveal, the milestone cards,
## the Ambition, the difficulty and the two achievements) over a P21 slot,
## plus the Church: the Church cards in the offers, the Church view, the
## voluntary subsidy commit and the Church month in every political view.
##
## Slots (Stage A). user://towngame/p21/normal (P21 Normal: a fresh P21
## profile in user://towngame/p21/profile, records in
## user://towngame/p21/records). The Holy Patronage practice comes with
## Stage B. The P1-P4 directories and the P5-P20 roots are refused before any
## storage access; nothing is migrated, read or written there, so P20 stays
## playable as it is.
##
## Finalization, books and gates are P20's (the P21 record is the P20 record;
## the award, the LP and the achievements are P20's), over the P21 files.
const P21Slot := preload("res://domain/p21_state.gd")
const P21Kind := preload("res://app/p21_run_kind.gd")
const P21StoreCodec := preload("res://app/p21_store_codec.gd")
const P21Book := preload("res://app/p21_record_book.gd")
const P21Profile := preload("res://app/p21_profile.gd")
const P21Tx := preload("res://app/p21_transaction.gd")
const P21MonthScript := preload("res://domain/p21_month.gd")
const ChurchRules := preload("res://domain/p21_church.gd")
const ChurchCards := preload("res://domain/p21_cards.gd")
const P21_ROOT := "user://towngame/p21"
const P21_KEYS := {"normal": "Normal"}
const P21_RECORD_DIRS := {"normal": "records"}
const P21_PROFILE_DIRS := {"normal": "profile"}

var _p21_key := "normal"
var _p21_kind: P21Kind
var _p21_tx: P21Tx
var _p21_store_codec: P21StoreCodec
var _church_errors: Array[String] = []


func _init(key: String = "normal", root: String = P21_ROOT, io: StorageIOScript = null) -> void:
	# The P20 constructor only builds objects (no storage access); every one of
	# them is replaced by its P21 counterpart below.
	super(key, root, io)
	_p21_key = key
	_p20_key = key
	_p19_key = key
	_p18_key = key
	_p12_key = "normal"
	_profile_key = "normal"
	_slot_key = "normal"
	_scenario = "normal"
	_root = root.trim_suffix("/")
	_directory = _root + "/" + key
	_p21_kind = P21Kind.new("normal")
	_p20_kind = _p21_kind
	_p19_kind = _p21_kind
	_p18_kind = _p21_kind
	_legacy_kind = _p21_kind
	_kind = _legacy_kind
	_p21_store_codec = P21StoreCodec.new("normal")
	_slot_store = StoreScript.new(_directory, io, _p21_store_codec)
	_p21_tx = P21Tx.new(_slot_store, _p21_kind, io)
	_p20_tx = _p21_tx
	_p19_tx = _p21_tx
	_p18_tx = _p21_tx
	_legacy_tx = _p21_tx
	_chronicle_tx = _legacy_tx
	_slot_tx = _legacy_tx
	_tx = _legacy_tx
	_records = P21Book.new(_root + "/" + str(P21_RECORD_DIRS.get(key, "records")), io)
	_profile = P21Profile.new(_root + "/" + str(P21_PROFILE_DIRS.get(key, "profile")), "normal", io)


static func p21_records_directory(root: String = P21_ROOT) -> String:
	return root.trim_suffix("/") + "/" + P21_RECORD_DIRS["normal"]


static func p21_profile_directory(root: String = P21_ROOT) -> String:
	return root.trim_suffix("/") + "/" + P21_PROFILE_DIRS["normal"]


func get_p21_key() -> String:
	return _p21_key


func _p21() -> P21Slot:
	return _legacy_slot() as P21Slot


func _valid_location() -> bool:
	if not P21_KEYS.has(_p21_key):
		return false
	var overlaps := false
	for other in [DEFAULT_DIRECTORY, P5ControllerScript.ROOT, P6ControllerScript.ROOT, P7_ROOT, P8_ROOT, P9_ROOT, P10_ROOT, P11_ROOT, P12_ROOT_DIR,
			P13_ROOT_DIR, P14_ROOT_DIR, P15_ROOT, P16_ROOT, "user://towngame/p17", P18_ROOT, P19_ROOT, P20_ROOT]:
		var taken := _normalized(other)
		for mine in [_normalized(_directory), _normalized(_root)]:
			if mine == taken or mine.begins_with(taken + "/") or taken.begins_with(mine + "/"):
				overlaps = true
	return not overlaps and is_allowed_directory(_directory) and _directory.begins_with("user://") and _directory == _directory.simplify_path()


func open() -> bool:
	_church_errors.clear()
	return super.open()


func start_new_run(expected_token: int, abandon: bool = false) -> bool:
	_church_errors.clear()
	return super.start_new_run(expected_token, abandon)


# --- Cards with the Church -------------------------------------------------------------

## P18's offer view over the P21 faces (P21Month.offer_view: church, rare and
## irreversible flags) plus blocker, population, specialization and the
## Church view.
func get_offer_view() -> Dictionary:
	var slot := _p21()
	if slot == null or slot.is_finished():
		return {}
	var view := P21MonthScript.offer_view(slot)
	if view.is_empty():
		return view
	view["blocker"] = card_blocker()
	view["population"] = P18P3.population_total(slot.town.population)
	var ledger: Dictionary = slot.cards["ledger"]
	var spec: Dictionary = ledger["specialization"]
	view["specialization"] = spec.duplicate(true)
	var promised := P18Cards.guaranteed_card(ledger, int(view["threshold"]))
	for face in view["cards"]:
		var c := ChurchCards.card(str(face["id"]))
		face["locks_identity"] = Specialization.would_lock(spec, ledger["affinity"], str(c["affinity"]))
		face["exclusive_tier"] = c.get("specialization", 0)
		face["hybrid"] = c.get("hybrid", [])
		face["guaranteed"] = c["id"] == promised
	view["church_status"] = str(slot.church["status"])
	return view


## P18's cards view with the Church cards in the history (their label, tier,
## type "institution" and the civic affinity) and the Church claims.
func get_cards_view() -> Dictionary:
	var slot := _p21()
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
		var id := str(e["chosen"])
		var c := ChurchCards.card(id)
		points[c["affinity"]] = int(points[c["affinity"]]) + 1
		var updated := Specialization.after_claim(identity, points, str(c["affinity"]), false)
		var recognized := ""
		if int(updated["tier"]) > int(identity["tier"]):
			recognized = "%s tier %d" % [P18Cards.AFFINITY_LABELS[updated["primary"]], updated["tier"]]
		identity = updated
		history.append({"recognition": recognized, "index": e["index"], "threshold": e["threshold"], "month": e["month"], "id": id,
			"label": ChurchCards.label(id), "tier": c["tier"], "tier_label": P18Cards.TIER_LABELS[c["tier"]], "type": c["type"], "affinity": c["affinity"],
			"affinity_label": P18Cards.AFFINITY_LABELS[c["affinity"]], "target": e["target"], "hands": (e["hands"] as Array).size(),
			"church": ChurchCards.is_church(id)})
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
		"church_claims": slot.church_claims(), "church_gate": ChurchCards.CHURCH_GATE,
	}


## The Ambition timeline over the card history without the Church entries.
func get_ambition_timeline() -> Array:
	var slot := _p21()
	if slot == null:
		return []
	return Ambitions.timeline(slot.ambition, slot.chronicle, int(slot.folded.get("months", 0)), ChurchCards.p18_history(slot.cards["history"]))


func _finish_waiting_carry(exposed: bool) -> void:
	if not exposed or _carry_waiting.is_empty():
		return
	var waiting := _carry_waiting
	_carry_waiting = {}
	if not get_card_outcome().is_empty() or not get_ambition_outcome().is_empty() or not get_difficulty_outcome().is_empty() \
			or not get_church_outcome().is_empty():
		_carry_plan(waiting["edits"], waiting["run"])


# --- Church ------------------------------------------------------------------------------

func has_church() -> bool:
	var slot := _p21()
	return slot != null and slot.church_founded()


## Why the subsidy cannot be changed now ("" when it can, for some amount).
func church_blocker() -> String:
	if is_busy():
		return "Saving; try again in a moment."
	if get_phase() != Phase.READY:
		return "Resolve the save problem first."
	var slot := _p21()
	if slot == null or not slot.church_founded():
		return "There is no Church to support yet."
	if slot.is_finished():
		return "This run has ended."
	if has_pending_difficulty() or has_pending_ambition():
		return "Decide the run's founding first."
	return ""


## Why the subsidy cannot be set to amount now ("" when it can).
func subsidy_blocker(amount: int) -> String:
	var reason := church_blocker()
	if not reason.is_empty():
		return reason
	return P21MonthScript.subsidy_blocker(_p21(), amount)


## The Church: P21Church.view (status, label, founded, controlled,
## credibility and its ceiling, treasury, subsidy and its bounds, Almshouse,
## Chapter house, transition, totals, last month, irreversible) plus claims,
## lord_coin, token and blocker, and forecast (the open month's Church month
## under the current plan, {} without a Church or forecast). {} without a slot.
func get_church_view() -> Dictionary:
	var slot := _p21()
	if slot == null:
		return {}
	var view := ChurchRules.view(slot.church)
	view["claims"] = slot.church_claims()
	view["lord_coin"] = int(slot.town.stocks["coin"])
	view["token"] = P21MonthScript.church_token(slot)
	view["blocker"] = church_blocker()
	view["forecast"] = {}
	if slot.church_founded() and not slot.is_finished():
		view["forecast"] = (get_political_forecast().get("church", {}) as Dictionary).duplicate(true)
	return view


## Sets the standing monthly subsidy (0..SUBSIDY_MAX Coin). True only when the
## change was saved and is shown.
func set_church_subsidy(token: Dictionary, amount: int) -> bool:
	return _commit_church(token, P21MonthScript.subsidy_event(token, amount))


## Like a card or decision commit: a new generation with a fresh plan;
## unsealed edits are carried over through the guarded plan command.
func _commit_church(token: Dictionary, event: Dictionary) -> bool:
	_church_errors.clear()
	_plan_carry = {}
	var reason := subsidy_blocker(int(event.get("amount", -1)))
	if not reason.is_empty():
		_church_errors.append(reason)
		return false
	var edits := {}
	for change in pending_changes():
		edits[change["id"]] = change["to"]
	var before: Variant = _p21()
	var run := [before.serial, before.started] if before != null else []
	var ok := _p21_tx.commit_church(int(token.get("generation", -1)), event)
	if not ok:
		_church_errors.assign(_p21_tx.get_errors())
		_carry_waiting = {"edits": edits, "run": run} if get_phase() != Phase.READY else {}
		return false
	_carry_plan(edits, run)
	return true


func get_church_errors() -> Array[String]:
	return _church_errors.duplicate()


## The outcome of the subsidy change that produced the baseline ({} after
## anything else).
func get_church_outcome() -> Dictionary:
	return _p21_tx.get_church_outcome()


# --- Political views with the Church -------------------------------------------------------

## The forecast political month at the run's difficulty with its Church month
## (P21Month.politics_of, exactly what the Seal computes before its roll):
## P20's keys plus church (the Church month's report; {} without a Church).
func get_political_forecast() -> Dictionary:
	if is_terminal():
		return {}
	var forecast := get_forecast()
	var policy := get_policy_forecast()
	var slot := _p21()
	if forecast == null or not forecast.is_ok() or policy.is_empty() or slot == null:
		return {}
	var turned := P21MonthScript.politics_of(slot, forecast.get_record(), policy)
	if turned.is_empty():
		return {}
	var month: Dictionary = turned["month"]
	month["hard_unrest"] = turned["unrest_extra"]
	month["hard_legitimacy"] = turned["legitimacy_extra"]
	month["church"] = turned["church"]
	return month


func get_political_breakdown() -> Dictionary:
	var view := super.get_political_breakdown()
	var forecast := get_political_forecast()
	if view.is_empty() or forecast.is_empty():
		return view
	view["church"] = forecast["church"]
	return view


func get_last_political_breakdown() -> Dictionary:
	var view := super.get_last_political_breakdown()
	if view.is_empty():
		return view
	view["church"] = (get_last_outcome().get("church", {}) as Dictionary).duplicate(true)
	return view


func get_committed_comparison() -> Dictionary:
	var plan: Variant = _tx.peek_plan()
	var slot := _p21()
	if plan == null or slot == null or is_terminal():
		return {}
	var values: Dictionary = plan.get_values()
	for family in Policy.FAMILIES:
		values[Policy.choice_id(family)] = slot.policy[family]
	var frozen := P21MonthScript.freeze(slot, values)
	var forecast: Variant = P21MonthScript.project(slot, frozen)
	if forecast == null or not forecast.is_ok():
		return {}
	var policy := PolicyKind.project_policy(slot, slot.policy)
	var turned := P21MonthScript.politics_of(slot, forecast.get_record(), policy) if not policy.is_empty() else {}
	return {
		"effects": P12Tax.effects(forecast.get_record(), slot.policy, slot.town.fixture_inputs, slot.crisis_modifiers()), "policy": policy,
		"politics": turned.get("month", {}), "church": turned.get("church", {}),
	}


## Stage-B interface instrumentation: the P21 store codec's memo hits.
func get_view_stats() -> Dictionary:
	var stats := _p21_tx.get_view_stats()
	stats["memo_hits"] = _p21_store_codec.memo_hits
	return stats
