class_name P21Cards
extends RefCounted
## P21 milestone cards: exactly the P18 catalogue, milestones, tiers, odds,
## weights, guarantee and draw (domain/p18_cards.gd, called unchanged for every
## P18 card), plus four Church institution cards (docs/P21_CHURCH.md). Every
## value is PROVISIONAL.
##
## Church cards (type institution, affinity civic: never region- or
## pick-weighted, never an economic primary point, never a specialization
## guarantee; claimed at most once each):
##   church         Common,      from 80 residents, weight 8; no Church yet.
##   almshouse      Advanced,    weight 6; a founded Church.
##   chapter_house  Advanced,    weight 6; a founded Church.
##   open_control   Exceptional, from 120 residents (the Exceptional gate),
##                  weight 2; an independent Church. Irreversible.
## They are never basic (slot 1 keeps the P18 anti-starvation guarantee) and
## never guaranteed: they only join the weighted pools of slots 2-3 of their
## tier when eligible, so many runs never meet Open Control.
##
## The card block has the P18 shape (P18Cards.block_schema) with its own rules
## id. The ledger stays P18's: a Church card adds one civic affinity point and
## consumes a delivered specialization promise like any other claim, but no P18
## claim counter; the Church claims are counted from the history itself
## (claims_of), so they cannot disagree with it.
##
## Parity. With no Church card eligible (any milestone below 80, or every
## Church card already claimed or blocked) the pools, the weights and every
## random call are P18's, so the hand is P18Cards.draw_hand's exactly:
## draw_hand(..., enabled = false) is the P18 draw, and the tests compare both
## over many seeds. The stream (P18Cards.STREAM) and seeds are P18's.
const P18 := preload("res://domain/p18_cards.gd")
const RNG := preload("res://domain/deterministic_rng.gd")
const Wire := preload("res://domain/p4_wire.gd")
const Spec := preload("res://domain/p18_specialization.gd")
const Prog := preload("res://domain/p18_progression.gd")

const RULES_ID := "p21_cards_v1"
const CHURCH_GATE := 80
const CIVIC := "civic"
const CHURCH_IDS: Array[String] = ["church", "almshouse", "chapter_house", "open_control"]
const CHURCH_CARDS := [
	{"id": "church", "tier": "common", "type": "institution", "kind": "none", "affinity": "civic", "weight": 8, "basic": false, "max": 1,
		"gate": 80, "requires": "none"},
	{"id": "almshouse", "tier": "advanced", "type": "institution", "kind": "none", "affinity": "civic", "weight": 6, "basic": false, "max": 1,
		"gate": 0, "requires": "church"},
	{"id": "chapter_house", "tier": "advanced", "type": "institution", "kind": "none", "affinity": "civic", "weight": 6, "basic": false, "max": 1,
		"gate": 0, "requires": "church"},
	{"id": "open_control", "tier": "exceptional", "type": "institution", "kind": "none", "affinity": "civic", "weight": 2, "basic": false, "max": 1,
		"gate": 0, "requires": "independent"},
]
const LABELS := {"church": "Parish church", "almshouse": "Almshouse", "chapter_house": "Chapter house", "open_control": "Open control of the Church"}
const TEXT := {
	"church": "Found an independent Church: its own tithes and treasury, charity in hardship, and support or opposition weighted by its credibility.",
	"almshouse": "The Church's charity relieves more of a hardship month (40 % instead of 25 %, up to 3 Unrest).",
	"chapter_house": "+5 Church credibility now and +10 to its ceiling.",
	"open_control": "Irreversible: the Church backs the Lord predictably but shares the Lord's failures; -20 credibility and -2 Legitimacy for two months.",
}


# --- Catalogue ---------------------------------------------------------------------

static func is_church(id: Variant) -> bool:
	return typeof(id) == TYPE_STRING and CHURCH_IDS.has(id)


static func card(id: String) -> Dictionary:
	for c in CHURCH_CARDS:
		if c["id"] == id:
			return c
	return P18.card(id)


static func is_card(id: Variant) -> bool:
	return is_church(id) or P18.is_card(id)


static func label(id: String) -> String:
	return str(LABELS[id]) if is_church(id) else str(P18.LABELS.get(id, ""))


## ids in catalogue order (the P18 catalogue, then the Church cards).
static func ordered(ids: Array) -> Array:
	var out := P18.ordered(ids)
	for c in CHURCH_CARDS:
		if ids.has(c["id"]):
			out.append(c["id"])
	return out


## {church, almshouse, chapter_house, open_control}: how often each was chosen
## in history (0 or 1 in a valid run).
static func claims_of(history: Array) -> Dictionary:
	var out := {}
	for id in CHURCH_IDS:
		out[id] = 0
	for e in history:
		var chosen := str(e["chosen"])
		if out.has(chosen):
			out[chosen] = int(out[chosen]) + 1
	return out


## The month of the history entry that chose id (0 when none).
static func month_of(history: Array, id: String) -> int:
	for e in history:
		if str(e["chosen"]) == id:
			return int(e["month"])
	return 0


## history without the Church entries: what the P19 Ambition rules read (a
## civic claim never changes the specialization tier, so the derived progress
## is the same with or without them).
static func p18_history(history: Array) -> Array:
	var out := []
	for e in history:
		if not is_church(str(e["chosen"])):
			out.append(e)
	return out


# --- Eligibility --------------------------------------------------------------------

static func _church_blocker(c: Dictionary, threshold: int, claims: Dictionary) -> String:
	var id: String = c["id"]
	var gate := maxi(int(P18.TIER_GATES[c["tier"]]), int(c["gate"]))
	match str(c["requires"]):
		"church":
			if int(claims["church"]) < 1:
				return "%s needs a founded Church" % LABELS[id]
		"independent":
			if int(claims["church"]) < 1 or int(claims["open_control"]) > 0:
				return "%s needs an independent Church" % LABELS[id]
	if threshold < gate:
		return "%s is offered from %d residents" % [LABELS[id], gate]
	if int(claims[id]) >= int(c["max"]):
		return "%s can be claimed once per run" % LABELS[id]
	return ""


## Why card id cannot be offered with ledger at milestone threshold after the
## Church claims claims ("" = eligible). P18 cards: P18Cards.blocker.
static func blocker(id: String, ledger: Dictionary, threshold: int, claims: Dictionary) -> String:
	for c in CHURCH_CARDS:
		if c["id"] == id:
			return _church_blocker(c, threshold, claims)
	return P18.blocker(id, ledger, threshold)


# --- Draw ---------------------------------------------------------------------------

## P18Cards._pool, then (enabled) the eligible Church cards of tier.
static func _pool(basic_only: bool, tier: String, ledger: Dictionary, threshold: int, exclude: Array, claims: Dictionary, enabled: bool) -> Array:
	var out := []
	for c in P18.CATALOGUE:
		if basic_only and not c["basic"]:
			continue
		if not basic_only and c["tier"] != tier:
			continue
		if exclude.has(c["id"]) or not P18._blocker_of(c, ledger, threshold).is_empty():
			continue
		out.append(c)
	if enabled and not basic_only:
		for c in CHURCH_CARDS:
			if c["tier"] != tier or exclude.has(c["id"]) or not _church_blocker(c, threshold, claims).is_empty():
				continue
			out.append(c)
	return out


## P18Cards._weighted (P18Cards.weight_of: civic cards are never weighted).
static func _weighted(rng: Variant, pool: Array, ledger: Dictionary, affinities: Array) -> String:
	var total := 0
	for c in pool:
		total += P18.weight_of(c, ledger, affinities)
	var roll: int = rng.next_int_range(0, total - 1)
	for c in pool:
		roll -= P18.weight_of(c, ledger, affinities)
		if roll < 0:
			return str(c["id"])
	return str(pool.back()["id"])


## P18Cards.draw_hand step for step with the Church cards in the slot 2-3
## pools (enabled); [] when the arguments are out of range.
static func draw_hand(serial: int, index: int, hand_no: int, threshold: int, ledger: Dictionary, region: Dictionary, progression: Dictionary,
		seen: Array, claims: Dictionary, enabled: bool = true) -> Array:
	if serial < 1 or serial > P18.SERIAL_MAX or index < 0 or index >= P18.HISTORY_MAX or hand_no < 0 or hand_no >= P18.HANDS_MAX:
		return []
	var rng := RNG.from_seed(P18.draw_seed(serial, index, hand_no), P18.STREAM)
	if rng == null:
		return []
	var affinities := P18.region_affinities(region)
	var odds := P18.tier_odds(threshold, ledger, progression)
	var hand := []
	var basics := _pool(true, "", ledger, threshold, seen, claims, enabled)
	if basics.is_empty():
		basics = _pool(true, "", ledger, threshold, [], claims, enabled)
	if basics.is_empty():
		return []
	hand.append(_weighted(rng, basics, ledger, affinities))
	var guaranteed := P18.guaranteed_card(ledger, threshold)
	if not guaranteed.is_empty():
		hand.append(guaranteed)
	for s in range(hand.size(), P18.HAND_SIZE):
		var tier := P18.tier_of_roll(rng.next_int_range(0, 99), odds)
		var pick := ""
		for allow_seen in [false, true]:
			for t in P18.FALLBACK[tier]:
				var exclude: Array = hand.duplicate()
				if not allow_seen:
					exclude.append_array(seen)
				var pool := _pool(false, str(t), ledger, threshold, exclude, claims, enabled)
				if not pool.is_empty():
					pick = _weighted(rng, pool, ledger, affinities)
					break
			if not pick.is_empty():
				break
		if pick.is_empty():
			return []
		hand.append(pick)
	return ordered(hand)


# --- Ledger -------------------------------------------------------------------------

## {ledger, target} after claiming id: P18Cards.apply for a P18 card; a Church
## card adds one civic point (and a delivered promise is consumed), target 0.
static func apply(ledger: Dictionary, id: String, guarantee_delivered: bool = false) -> Dictionary:
	if not is_church(id):
		return P18.apply(ledger, id, guarantee_delivered)
	var out: Dictionary = ledger.duplicate(true)
	out["affinity"][CIVIC] = int(out["affinity"][CIVIC]) + 1
	out["specialization"] = Spec.after_claim(out["specialization"], out["affinity"], CIVIC, guarantee_delivered)
	return {"ledger": out, "target": 0}


# --- The card block -----------------------------------------------------------------

static func _new_offer(serial: int, region: Dictionary, block: Dictionary, index: int, threshold: int, month: int) -> Dictionary:
	var hand := draw_hand(serial, index, 0, threshold, block["ledger"], region, block["progression"], [], claims_of(block["history"]))
	if hand.is_empty():
		return {}
	return {"hands": [hand], "index": index, "month": month, "threshold": threshold}


## P18Cards.open_block with the P21 rules (the opening milestone is below the
## Church gate, so its hand is P18's).
static func open_block(serial: int, region: Dictionary, progression: Dictionary, origin: int) -> Dictionary:
	var block := {"history": [], "ledger": P18.empty_ledger(progression), "next_threshold": origin + P18.spacing(origin, int(progression.get("pace", 0))),
		"offer": [], "peak": origin, "progression": progression.duplicate(), "queue": [], "rules": RULES_ID}
	var offer := _new_offer(serial, region, block, 0, origin, 1)
	if offer.is_empty():
		return {}
	block["offer"] = [offer]
	return block


## P18Cards.after_month with the P21 draw.
static func after_month(block: Dictionary, serial: int, region: Dictionary, population_after: int, month: int) -> Dictionary:
	var out: Dictionary = block.duplicate(true)
	out["peak"] = maxi(int(out["peak"]), population_after)
	var pace: int = out["progression"]["pace"]
	var count := P18.allocated(out)
	var queue: Array = out["queue"]
	while count < P18.HISTORY_MAX and int(out["next_threshold"]) <= int(out["peak"]):
		var t: int = out["next_threshold"]
		queue.append(t)
		out["next_threshold"] = t + P18.spacing(t, pace)
		count += 1
	if (out["offer"] as Array).is_empty() and not queue.is_empty():
		var t: int = queue.pop_front()
		var offer := _new_offer(serial, region, out, (out["history"] as Array).size(), t, month)
		if offer.is_empty():
			return {}
		out["offer"] = [offer]
	return out


## P18Cards.choose with the Church cards and the P21 draw: {block, entry}.
static func choose(block: Dictionary, serial: int, region: Dictionary, card_id: String, month: int, errors: Array[String]) -> Dictionary:
	var offer := P18.pending(block)
	if offer.is_empty():
		errors.append("cards: no milestone card is waiting")
		return {}
	var hand: Array = (offer["hands"] as Array).back()
	if not hand.has(card_id):
		errors.append("cards: '%s' is not in the current hand" % card_id)
		return {}
	var reason := blocker(card_id, block["ledger"], offer["threshold"], claims_of(block["history"]))
	if not reason.is_empty():
		errors.append("cards: " + reason)
		return {}
	var guaranteed := P18.guaranteed_card(block["ledger"], int(offer["threshold"]))
	var applied := apply(block["ledger"], card_id, not guaranteed.is_empty() and hand.has(guaranteed))
	var out: Dictionary = block.duplicate(true)
	var entry: Dictionary = offer.duplicate(true)
	entry["chosen"] = card_id
	entry["target"] = applied["target"]
	out["ledger"] = applied["ledger"]
	(out["history"] as Array).append(entry)
	out["offer"] = []
	var queue: Array = out["queue"]
	if not queue.is_empty():
		var t: int = queue.pop_front()
		var next := _new_offer(serial, region, out, (out["history"] as Array).size(), t, month)
		if next.is_empty():
			errors.append("cards: the next offer cannot be drawn")
			return {}
		out["offer"] = [next]
	return {"block": out, "entry": entry}


## P18Cards.reroll with the P21 draw.
static func reroll(block: Dictionary, serial: int, region: Dictionary, errors: Array[String]) -> Dictionary:
	var offer := P18.pending(block)
	if offer.is_empty():
		errors.append("cards: no milestone card is waiting")
		return {}
	if int(block["ledger"]["rerolls"]) < 1:
		errors.append("cards: no reroll is left")
		return {}
	var hands: Array = offer["hands"]
	if hands.size() >= P18.HANDS_MAX:
		errors.append("cards: this offer cannot be rerolled again")
		return {}
	var out: Dictionary = block.duplicate(true)
	out["ledger"]["rerolls"] = int(out["ledger"]["rerolls"]) - 1
	var seen := []
	for h in hands:
		for id in h:
			if not seen.has(id):
				seen.append(id)
	var hand := draw_hand(serial, offer["index"], hands.size(), offer["threshold"], out["ledger"], region, out["progression"], seen,
		claims_of(block["history"]))
	if hand.is_empty():
		errors.append("cards: the new hand cannot be drawn")
		return {}
	(out["offer"][0]["hands"] as Array).append(hand)
	return out


# --- Validation by replay -----------------------------------------------------------

static func _replay_hands(offer: Dictionary, index: int, threshold: int, serial: int, region: Dictionary, progression: Dictionary,
		ledger: Dictionary, claims: Dictionary, label: String, errors: Array[String]) -> Array:
	if int(offer["index"]) != index or int(offer["threshold"]) != threshold:
		errors.append("%s: offer %d belongs to threshold %d" % [label, index, threshold])
		return []
	var hands: Array = offer["hands"]
	if hands.is_empty():
		errors.append("%s: an offer has at least one hand" % label)
		return []
	var now: Dictionary = ledger.duplicate(true)
	var seen := []
	for h in hands.size():
		if h > 0:
			if int(now["rerolls"]) < 1:
				errors.append("%s: a reroll without a reroll left" % label)
				return []
			now["rerolls"] = int(now["rerolls"]) - 1
		var expected := draw_hand(serial, index, h, threshold, now, region, progression, seen, claims)
		if expected.is_empty() or not P18.same(expected, hands[h]):
			errors.append("%s: hand %d is not the run's draw" % [label, h])
			return []
		for id in hands[h]:
			if not seen.has(id):
				seen.append(id)
	return [now]


## P18Cards.validate_block with the P21 rules: every hand redrawn with the
## Church claims of the history before it, every choice re-applied (a Church
## card only when it was eligible then: no follow-up before the founding, no
## Open Control of a controlled Church, none twice), the ledger, thresholds,
## queue, peak and months.
static func validate_block(block: Variant, serial: int, region: Dictionary, origin: int) -> Array[String]:
	var errors: Array[String] = []
	if typeof(Wire.to_wire(block, P18.block_schema(), "cards", errors)) == TYPE_NIL:
		return errors
	if block["rules"] != RULES_ID:
		errors.append("cards: unknown rules '%s'" % block["rules"])
		return errors
	errors.append_array(Prog.validate_ranks(block["progression"]))
	if not errors.is_empty():
		return errors
	var progression: Dictionary = block["progression"]
	var history: Array = block["history"]
	var offers: Array = block["offer"]
	var queue: Array = block["queue"]
	var count := P18.allocated(block)
	if count < 1 or count > P18.HISTORY_MAX:
		errors.append("cards: %d milestones allocated (1..%d)" % [count, P18.HISTORY_MAX])
		return errors
	if offers.is_empty() and not queue.is_empty():
		errors.append("cards: a queued milestone without a pending offer")
		return errors
	var ts := P18.thresholds(origin, int(progression["pace"]), count + 1)
	var ledger := P18.empty_ledger(progression)
	var claims := claims_of([])
	var last_month := 0
	for i in history.size():
		var e: Dictionary = history[i]
		var label := "cards.history[%d]" % i
		var month: int = e["month"]
		if (i == 0 and month != 1) or (i > 0 and (month < 2 or month < last_month)):
			errors.append(label + ": offered in the wrong month")
			return errors
		last_month = month
		var replay := _replay_hands(e, i, ts[i], serial, region, progression, ledger, claims, label, errors)
		if replay.is_empty():
			return errors
		ledger = replay[0]
		var chosen: String = e["chosen"]
		var hand: Array = (e["hands"] as Array).back()
		if not hand.has(chosen) or not is_card(chosen) or not blocker(chosen, ledger, ts[i], claims).is_empty():
			errors.append(label + ": the chosen card was not offered")
			return errors
		var guaranteed := P18.guaranteed_card(ledger, int(ts[i]))
		var applied := apply(ledger, chosen, not guaranteed.is_empty() and hand.has(guaranteed))
		if int(applied["target"]) != int(e["target"]):
			errors.append(label + ": the card's building is not the next one")
			return errors
		ledger = applied["ledger"]
		if claims.has(chosen):
			claims[chosen] = int(claims[chosen]) + 1
	if not offers.is_empty():
		var o: Dictionary = offers[0]
		var index := history.size()
		var month: int = o["month"]
		if (index == 0 and month != 1) or (index > 0 and (month < 2 or month < last_month)):
			errors.append("cards.offer: offered in the wrong month")
			return errors
		var replay := _replay_hands(o, index, ts[index], serial, region, progression, ledger, claims, "cards.offer", errors)
		if replay.is_empty():
			return errors
		ledger = replay[0]
	for j in queue.size():
		if int(queue[j]) != int(ts[history.size() + offers.size() + j]):
			errors.append("cards.queue: milestones out of order")
			return errors
	if int(block["next_threshold"]) != int(ts[count]):
		errors.append("cards.next_threshold: not the next milestone")
		return errors
	var peak: int = block["peak"]
	if peak < origin or (count >= 2 and int(ts[count - 1]) > peak) or (peak >= int(block["next_threshold"]) and count < P18.HISTORY_MAX):
		errors.append("cards.peak: %d does not fit the milestones reached" % peak)
		return errors
	if not P18.same(ledger, block["ledger"]):
		errors.append("cards.ledger: does not follow from the choices")
	return errors


# --- Views --------------------------------------------------------------------------

static func describe(id: String, inputs: Dictionary, ledger: Dictionary) -> String:
	return str(TEXT[id]) if is_church(id) else P18.describe(id, inputs, ledger)


## P18Cards.offer_view with the Church faces (church true, rare for Open
## Control, irreversible for Open Control).
static func offer_view(block: Dictionary, inputs: Dictionary, region: Dictionary) -> Dictionary:
	var offer := P18.pending(block)
	if offer.is_empty():
		return {}
	var ledger: Dictionary = block["ledger"]
	var affinities := P18.region_affinities(region)
	var faces := []
	for id in (offer["hands"] as Array).back():
		var c := card(id)
		faces.append({"affinity": c["affinity"], "affinity_label": P18.AFFINITY_LABELS[c["affinity"]], "basic": c["basic"], "id": id,
			"label": label(id), "region_favoured": affinities.has(c["affinity"]), "text": describe(id, inputs, ledger), "tier": c["tier"],
			"tier_label": P18.TIER_LABELS[c["tier"]], "type": c["type"], "church": is_church(id), "irreversible": id == "open_control",
			"rare": id == "open_control"})
	var hands: Array = offer["hands"]
	return {"cards": faces, "hand": hands.size() - 1, "index": offer["index"], "month": offer["month"], "odds": P18.tier_odds(offer["threshold"], ledger,
		block["progression"]), "queued": (block["queue"] as Array).size(), "can_reroll": int(ledger["rerolls"]) >= 1 and hands.size() < P18.HANDS_MAX,
		"rerolls": ledger["rerolls"], "threshold": offer["threshold"]}


## The share (in basis points, floor) of the slot 2-3 pool weight of tier
## that card id holds with ledger at threshold after claims (0 when
## ineligible): the rarity view the tests, the reference and Stage C read.
@warning_ignore("integer_division")
static func pool_share_bp(id: String, tier: String, ledger: Dictionary, threshold: int, claims: Dictionary, region: Dictionary) -> int:
	var affinities := P18.region_affinities(region)
	var pool := _pool(false, tier, ledger, threshold, [], claims, true)
	var total := 0
	var mine := 0
	for c in pool:
		var w := P18.weight_of(c, ledger, affinities)
		total += w
		if c["id"] == id:
			mine = w
	return 0 if total == 0 else mine * 10000 / total
