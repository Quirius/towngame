extends RefCounted
## Holy Patronage practice (docs/P21_CHURCH.md, Stage B): one fixed P21 run
## (SERIAL, both gates closed: Normal, no Ambition) whose genuine seeded hands,
## claimed by the fixed choice-only card policy POLICIES[POLICY], found the
## Parish church and later meet the rare Open Control card. Nothing is
## injected: every hand is the run's own P21Cards draw (no reroll, no forced
## or guaranteed card, the scored streams and rarity untouched), every month
## is a real P21Month Seal of the adaptive suggested plan (the Guild
## suggested-plan pattern, P18GuildFixture.suggested_plan).
##
## The route is a pure function of the run: the card-level route (card_route)
## replays the seeded hands milestone by milestone with the policy (a hand
## depends on the run, the milestone, the ledger and the Church claims, never
## on the economy), so it is also the practice guidance. Whether the economy
## actually reaches the milestones, gives a hardship month for charity and
## survives the transition is checked only by the real resolver
## (simulate_route; tests/run_p21_patronage_search.gd chooses SERIAL and
## POLICY with it; tests/test_p21_patronage.gd asserts it without a skip).
##
## Warm-up (prepare). From the actual fresh practice opening: the route's
## cards and the suggested plan through the real resolver until the first
## Seal after which the Church card's milestone is allocated; the player
## claims the remaining cards. The last Seal's outcome is kept so the ordinary
## P21 generation codec verifies the prepared state against its before and
## choices. The packaged checkpoint (prepare_from_checkpoint) is the same
## Seal's canonical envelope, byte-pinned; anything else falls back to the
## deterministic preparation. No file or real save is read or written here.
const Slot := preload("res://domain/p21_state.gd")
const Month := preload("res://domain/p21_month.gd")
const K := preload("res://domain/p21_cards.gd")
const P18 := preload("res://domain/p18_cards.gd")
const Church := preload("res://domain/p21_church.gd")
const Guild := preload("res://app/p18_guild_fixture.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const Prog := preload("res://domain/p18_progression.gd")
const Ambitions := preload("res://domain/p19_ambitions.gd")
const Difficulty := preload("res://domain/p20_difficulty.gd")
const Geo := preload("res://domain/p16_geography.gd")
const Codec := preload("res://persistence/p21_generation_codec.gd")
const P18Codec := preload("res://persistence/p18_generation_codec.gd")
const Wire := preload("res://domain/p4_wire.gd")
const P3 := preload("res://domain/p3_rules.gd")

## CANDIDATE, NOT YET CHOSEN: set both from the first "p21 patronage
## candidate" line of tests/run_p21_patronage_search.gd (0 = no route yet:
## the practice refuses to prepare and its tests fail, they never skip).
const SERIAL := 236
const POLICY := 2
## Choice-only card policies: the first of these in the shown hand, else the
## hand's first card (slot 1, the basic one). Open Control and the Church are
## only ever in a hand when they are eligible.
const POLICIES := [
	["open_control", "church", "almshouse", "cottages", "farm", "granary", "market", "logging_camp"],
	["open_control", "church", "cottages", "farm", "logging_camp", "granary", "market"],
	["open_control", "church", "almshouse", "farm", "logging_camp", "cottages", "granary", "rubble_footings", "market"],
]
## The suggested standing subsidy (one charity point a month, CHARITY_COST).
const SUGGESTED_SUBSIDY := 4
## Bounds of the route: milestones replayed at the card level, warm-up
## months, guided Seals after the checkpoint.
const ROUTE_INDEX_MAX := 24
const WARMUP_MONTHS_MAX := 72
const GUIDED_SEALS_MAX := 40

## Packaged checkpoint (tests/generate_p21_patronage_checkpoint.gd prints the
## three values; empty = not generated, the deterministic preparation runs).
const CHECKPOINT_PATH := "res://fixtures/p21_patronage_checkpoint.json"
const CHECKPOINT_SHA256 := "71f91e195cbfa2fdd8252c89cf41a8cb78859d5b35baedbb7120bd830b147dea"
const CHECKPOINT_BYTES := 151118
const CHECKPOINT_BEFORE_GENERATION := 42


static func has_route() -> bool:
	return SERIAL > 0 and POLICY >= 0 and POLICY < POLICIES.size()


## The fresh practice opening of serial at generation offset (the practice
## controller's: no talents, no Progression, Tier I, both gates closed).
static func opening(offset: int, serial: int = SERIAL) -> Variant:
	return Slot.open_p21(offset, serial, Legacy.empty_ranks(), Prog.empty_ranks(), Ambitions.all_tier_one(), Difficulty.closed_gates())


static func pick(hand: Array, policy: int = POLICY) -> String:
	for id in POLICIES[policy]:
		if hand.has(id):
			return str(id)
	return str(hand[0]) if not hand.is_empty() else ""


## The card-level route of serial under policy: [{index, threshold, hand,
## card}] for the first ROUTE_INDEX_MAX milestones ([] when a draw fails).
static func card_route(serial: int = SERIAL, policy: int = POLICY) -> Array:
	if serial < 1 or policy < 0 or policy >= POLICIES.size():
		return []
	var region := Geo.region_for_run(serial)
	var block := K.open_block(serial, region, Prog.empty_ranks(), Slot.opening_population())
	if block.is_empty():
		return []
	var errors: Array[String] = []
	var month := 1
	var out := []
	while out.size() < ROUTE_INDEX_MAX:
		var offer := P18.pending(block)
		if offer.is_empty():
			month += 1
			block = K.after_month(block, serial, region, int(block["next_threshold"]), month)
			if block.is_empty():
				return []
			continue
		var hand: Array = ((offer["hands"] as Array).back() as Array).duplicate()
		var card := pick(hand, policy)
		out.append({"card": card, "hand": hand, "index": int(offer["index"]), "threshold": int(offer["threshold"])})
		var chosen := K.choose(block, serial, region, card, month, errors)
		if chosen.is_empty():
			return []
		block = chosen["block"]
	return out


## {church, control}: the route indices of the two cards (-1 when absent);
## Open Control only counts after the Church.
static func marks(route: Array) -> Dictionary:
	var church := -1
	var control := -1
	for step in route:
		if step["card"] == "church" and church < 0:
			church = int(step["index"])
		elif step["card"] == "open_control" and church >= 0 and control < 0:
			control = int(step["index"])
	return {"church": church, "control": control}


static func suggested_plan(slot: Variant) -> Variant:
	return Guild.suggested_plan(slot)


## Claims every pending offer with the route's card ("" when done, else why
## not). Only milestones below stop_index are claimed.
static func _claim_route(state: Variant, route: Array, stop_index: int, out: Array) -> String:
	var guard := 0
	while not Month.offer_view(state).is_empty() and guard < ROUTE_INDEX_MAX:
		guard += 1
		var view: Dictionary = Month.offer_view(state)
		var index: int = int(view["index"])
		if index >= stop_index:
			break
		if index >= route.size():
			return "milestone %d is beyond the route" % index
		var card: String = route[index]["card"]
		var ids := []
		for face in view["cards"]:
			ids.append(face["id"])
		if not ids.has(card):
			return "milestone %d does not hold %s" % [index, card]
		var step: Variant = Month.choose(state, view["token"], card)
		if not step.is_ok():
			return "claim %s: %s" % [card, step.get_errors()]
		state = step.get_state()
	out.clear()
	out.append(state)
	return ""


## The warm-up of initial under the route: {state, outcome} or {} (see the
## header).
static func prepare_route(initial: Variant, serial: int, policy: int) -> Dictionary:
	if initial == null or not initial is Slot or initial.serial != serial or initial.sealed_months() != 0 \
			or not (initial.cards["history"] as Array).is_empty() or initial.church_founded():
		return {}
	var route := card_route(serial, policy)
	var church := int(marks(route)["church"])
	if church < 0:
		return {}
	var state: Variant = initial.duplicate_state()
	var outcome := {}
	var holder := []
	for m in WARMUP_MONTHS_MAX:
		if not _claim_route(state, route, church, holder).is_empty():
			return {}
		state = holder[0]
		var plan: Variant = suggested_plan(state)
		if plan == null:
			return {}
		var resolution: Variant = Month.resolve(state, plan.freeze())
		if not resolution.is_ok():
			return {}
		state = resolution.get_state()
		outcome = resolution.get_outcome()
		if state.is_finished():
			return {}
		if P18.allocated(state.cards) > church:
			break
	if P18.allocated(state.cards) <= church or not _is_checkpoint(state, route, church):
		return {}
	return {"state": state, "outcome": outcome}


static func _is_checkpoint(state: Variant, route: Array, church: int) -> bool:
	var history: Array = state.cards["history"]
	if history.size() > church or state.church_founded() or state.is_finished() or state.sealed_months() < 1 or Month.offer_view(state).is_empty() \
			or not state.validate().is_empty():
		return false
	for i in history.size():
		if str(history[i]["chosen"]) != str(route[i]["card"]) or (history[i]["hands"] as Array).size() != 1:
			return false
	return true


static func prepare(initial: Variant) -> Dictionary:
	if not has_route():
		return {}
	return prepare_route(initial, SERIAL, POLICY)


## The packaged checkpoint for initial (see the header): the raw byte pin
## first, then the opening, the earlier slot, its choices and the last Seal
## replayed by the real resolver; {} on any difference.
static func prepare_from_checkpoint(initial: Variant, text: String) -> Dictionary:
	if not has_route() or CHECKPOINT_BYTES <= 0 or CHECKPOINT_SHA256.is_empty():
		return {}
	if initial == null or not initial is Slot or initial.serial != SERIAL or initial.sealed_months() != 0 or not (initial.cards["history"] as Array).is_empty():
		return {}
	var offset: int = initial.started
	if offset < 0 or offset > 9223372036854775807 - CHECKPOINT_BEFORE_GENERATION - 1:
		return {}
	var fresh: Variant = opening(offset)
	if fresh == null or fresh.to_text() != initial.to_text():
		return {}
	if text.to_utf8_buffer().size() != CHECKPOINT_BYTES or text.sha256_text() != CHECKPOINT_SHA256:
		return {}
	var decoded: Variant = JSON.parse_string(text)
	if not decoded is Dictionary or decoded.get("envelope_version") != Codec.P21_VERSION or decoded.get("run_kind") != Codec.P21_RUN_KIND \
			or not decoded.get("before") is Dictionary:
		return {}
	var before: Dictionary = decoded["before"].duplicate(true)
	if before["generation"] != str(CHECKPOINT_BEFORE_GENERATION) or before["run"]["started"] != "0":
		return {}
	# Only the slot's absolute generation and the Chronicle's absolute Seal
	# tokens depend on the opening's generation; the rest is run-relative.
	before["generation"] = str(CHECKPOINT_BEFORE_GENERATION + offset)
	before["run"]["started"] = str(offset)
	for row in before["chronicle"]:
		row["generation"] = str(int(row["generation"]) + offset)
	var errors: Array[String] = []
	var earlier: Variant = Slot.decode_p21(before, errors)
	if earlier == null or not errors.is_empty() or earlier.serial != SERIAL or earlier.started != offset or not P18Codec.streams_follow(earlier):
		return {}
	var choices: Variant = Wire.from_wire(decoded["choices"], P18Codec.choices_schema(earlier.town.project_ids()), "choices", errors)
	if not choices is Dictionary or not errors.is_empty():
		return {}
	var resolution: Variant = Month.resolve(earlier, Month.freeze(earlier, choices))
	if not resolution.is_ok():
		return {}
	var state: Variant = resolution.get_state()
	var route := card_route()
	var church := int(marks(route)["church"])
	if church < 0 or P18.allocated(state.cards) <= church or P18.allocated(earlier.cards) > church or not _is_checkpoint(state, route, church):
		return {}
	return {"state": state, "outcome": resolution.get_outcome(), "checkpoint_used": true}


## Reads only the pinned packaged artifact; an absent, oversized, altered or
## incompatible resource goes through the deterministic preparation.
static func prepare_fast(initial: Variant, path: String = CHECKPOINT_PATH) -> Dictionary:
	if CHECKPOINT_BYTES > 0 and FileAccess.file_exists(path):
		var file := FileAccess.open(path, FileAccess.READ)
		if file != null:
			var text := file.get_as_text() if file.get_length() == CHECKPOINT_BYTES else ""
			file.close()
			var prepared := prepare_from_checkpoint(initial, text)
			if not prepared.is_empty():
				return prepared
	return prepare(initial)


## The practice goal of a slot as the controller judges it: {found, subsidy,
## charity, control, transition, complete}.
static func objectives_of(slot: Variant) -> Dictionary:
	var church: Dictionary = slot.church
	var totals: Dictionary = church["totals"]
	var controlled: bool = slot.church_controlled()
	var out := {"found": slot.church_founded(), "subsidy": int(totals["subsidies"]) > 0, "charity": int(totals["charity"]) > 0, "control": controlled,
		"transition": controlled and int(church["transition"]) == 0}
	out["complete"] = out["found"] and out["subsidy"] and out["charity"] and out["control"] and out["transition"]
	return out


## The whole guided route of serial/policy through the real resolver, exactly
## as the practice guides it: the warm-up (prepare_route), then each month the
## route's cards, the suggested subsidy once it is affordable after the
## founding, the suggested plan and the Seal, until every objective is met.
## {ok, reason, facts...}; with keep_states the checkpoint and final slots.
static func simulate_route(serial: int = SERIAL, policy: int = POLICY, keep_states: bool = false) -> Dictionary:
	var result := {"ok": false, "reason": "", "serial": serial, "policy": policy, "church_index": -1, "control_index": -1, "church_threshold": 0,
		"control_threshold": 0, "checkpoint_month": 0, "checkpoint_population": 0, "checkpoint_sealed": 0, "founded_month": 0, "subsidy_set_month": 0,
		"first_subsidy_month": 0, "first_charity_month": 0, "controlled_month": 0, "complete_month": 0, "guided_seals": 0, "charity_total": 0,
		"subsidy_total": 0, "tithe_total": 0, "hardship_months": 0, "credibility": 0, "church_treasury": 0, "lord_coin": 0, "cards": []}
	var route := card_route(serial, policy)
	var m := marks(route)
	result["church_index"] = m["church"]
	result["control_index"] = m["control"]
	if int(m["church"]) < 0 or int(m["control"]) < 0:
		result["reason"] = "the seeded hands never offer %s" % ("the Church" if int(m["church"]) < 0 else "Open Control after it")
		return result
	result["church_threshold"] = route[int(m["church"])]["threshold"]
	result["control_threshold"] = route[int(m["control"])]["threshold"]
	var prepared := prepare_route(opening(0, serial), serial, policy)
	if prepared.is_empty():
		result["reason"] = "the warm-up did not reach the Church milestone"
		return result
	var state: Variant = prepared["state"]
	result["checkpoint_month"] = state.town.month
	result["checkpoint_population"] = P3.population_total(state.town.population)
	result["checkpoint_sealed"] = state.sealed_months()
	if keep_states:
		result["checkpoint"] = state
		result["checkpoint_outcome"] = prepared["outcome"]
	var holder := []
	var subsidy_set := false
	for s in GUIDED_SEALS_MAX:
		var reason := _claim_route(state, route, ROUTE_INDEX_MAX, holder)
		if not reason.is_empty():
			result["reason"] = reason
			return result
		state = holder[0]
		if state.church_founded() and int(result["founded_month"]) == 0:
			result["founded_month"] = state.town.month
		if state.church_controlled() and int(result["controlled_month"]) == 0:
			result["controlled_month"] = state.town.month
		if state.church_founded() and not subsidy_set and Month.subsidy_blocker(state, SUGGESTED_SUBSIDY).is_empty():
			var changed: Variant = Month.set_subsidy(state, Month.subsidy_event(Month.church_token(state), SUGGESTED_SUBSIDY))
			if not changed.is_ok():
				result["reason"] = "subsidy: %s" % [changed.get_errors()]
				return result
			state = changed.get_state()
			subsidy_set = true
			result["subsidy_set_month"] = state.town.month
		var plan: Variant = suggested_plan(state)
		if plan == null:
			result["reason"] = "no suggested plan"
			return result
		var step: Variant = Month.resolve(state, plan.freeze())
		if not step.is_ok():
			result["reason"] = "Seal: %s" % [step.get_errors()]
			return result
		var report: Dictionary = step.get_outcome()["church"]
		var month: int = state.town.month
		state = step.get_state()
		result["guided_seals"] = int(result["guided_seals"]) + 1
		if not report.is_empty():
			if bool(report["hardship"]):
				result["hardship_months"] = int(result["hardship_months"]) + 1
			if int(report["charity"]) > 0 and int(result["first_charity_month"]) == 0:
				result["first_charity_month"] = month
			if int(report["subsidy"]) > 0 and int(result["first_subsidy_month"]) == 0:
				result["first_subsidy_month"] = month
		if state.is_finished():
			result["reason"] = "overthrown in month %d" % month
			break
		if bool(objectives_of(state)["complete"]):
			result["ok"] = true
			result["complete_month"] = state.town.month
			break
	var totals: Dictionary = state.church["totals"]
	result["charity_total"] = totals["charity"]
	result["subsidy_total"] = totals["subsidies"]
	result["tithe_total"] = totals["tithes"]
	result["credibility"] = state.church["credibility"]
	result["church_treasury"] = state.church["treasury"]
	result["lord_coin"] = state.town.stocks["coin"]
	var cards := []
	for e in state.cards["history"]:
		cards.append(str(e["chosen"]))
	result["cards"] = cards
	if not bool(result["ok"]) and str(result["reason"]).is_empty():
		var missing := []
		var obj := objectives_of(state)
		for key in ["found", "subsidy", "charity", "control", "transition"]:
			if not bool(obj[key]):
				missing.append(key)
		result["reason"] = "not complete within %d guided Seals (missing %s)" % [GUIDED_SEALS_MAX, ",".join(PackedStringArray(missing))]
	if keep_states:
		result["final"] = state
	return result
