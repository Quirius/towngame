extends RefCounted
## In-memory P17 replay diagnostic (no controller, no storage): a P17 Normal
## run of run number 1 and the Charter Year route, played twice by a fixed
## card policy over the default plans, every card commit and Seal checked
## (Seal refused while a card waits, a stale token refused, the codec round
## trip of sampled generations byte for byte). The digest of every line must
## match between the two replays and the independently verified digest.
const SlotScript := preload("res://domain/p17_state.gd")
const Month := preload("res://domain/p17_month.gd")
const Cards := preload("res://domain/p17_cards.gd")
const Codec := preload("res://persistence/p17_generation_codec.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const Prog := preload("res://domain/p17_progression.gd")
const P3 := preload("res://domain/p3_rules.gd")
const CHARTER_SERIAL := 17
const NORMAL_MONTHS := 18
const CHARTER_MONTHS := 8
const ROUND_TRIP_EVERY := 6
const PINNED_SHA256 := "825aaa8b95c426c222040b48c446f72f319ed75be8c2a3da525fe3625bdaad3a"


## The card the fixed policy claims from hand: the first of prefer that is
## offered, else the first card of the hand (catalogue order).
static func pick(hand: Array, prefer: Array) -> String:
	for id in prefer:
		if hand.has(id):
			return str(id)
	return str(hand[0])


static func _round_trip(codec: Variant, state: Variant, outcome: Dictionary, label: String, errors: Array[String]) -> void:
	var problems: Array[String] = []
	var text: String = codec.encode(state, outcome, problems)
	if text.is_empty():
		errors.append("%s: encode failed: %s" % [label, problems[0] if not problems.is_empty() else "?"])
		return
	var back: Variant = codec.decode(text)
	if not back.is_valid() or back.get_state().to_text() != state.to_text():
		errors.append("%s: the codec round trip differs" % label)


## Resolves every waiting card of slot by policy prefer (one reroll on the
## second offer when one is held); the slot after them, or null.
static func resolve_cards(slot: Variant, prefer: Array, codec: Variant, check: bool, lines: PackedStringArray, errors: Array[String]) -> Variant:
	var guard := 0
	while not slot.pending_offer().is_empty():
		guard += 1
		if guard > 40:
			errors.append("cards: the offers do not end")
			return null
		var view := Month.offer_view(slot)
		var token: Dictionary = view["token"]
		var step: Variant = null
		if int(view["index"]) == 1 and int(view["hand"]) == 0 and bool(view["can_reroll"]):
			step = Month.reroll(slot, token)
		else:
			var hand := []
			for face in view["cards"]:
				hand.append(face["id"])
			step = Month.choose(slot, token, pick(hand, prefer))
		if not step.is_ok():
			errors.append("cards: %s" % step.get_errors()[0])
			return null
		var stale: Variant = Month.reroll(step.get_state(), token)
		if stale.is_ok():
			errors.append("cards: a stale token was accepted")
			return null
		if check:
			_round_trip(codec, step.get_state(), step.get_outcome(), "card %d" % slot.generation, errors)
		slot = step.get_state()
		lines.append(JSON.stringify(["card", slot.generation, slot.cards["history"].back() if not (slot.cards["history"] as Array).is_empty() else {},
			slot.cards["ledger"], slot.town.buildings, slot.town.housing_units], "", true))
	return slot


## Plays months of slot over the default plans; {status, months, cards,
## population, peak, met}.
static func play(slot: Variant, months: int, prefer: Array, lines: PackedStringArray, errors: Array[String]) -> Dictionary:
	var codec := Codec.new("normal")
	var met := 0
	for i in months:
		slot = resolve_cards(slot, prefer, codec, i < 2, lines, errors)
		if slot == null or slot.is_finished():
			break
		var plan_errors: Array[String] = []
		var plan: Variant = Month.open_plan(slot, plan_errors)
		if plan == null:
			errors.append("plan: %s" % (plan_errors[0] if not plan_errors.is_empty() else "?"))
			return {}
		var step: Variant = Month.resolve(slot, plan.freeze())
		if not step.is_ok():
			errors.append("seal month %d: %s" % [slot.town.month, step.get_errors()[0]])
			return {}
		var next: Variant = step.get_state()
		if not next.pending_offer().is_empty() and Month.resolve(next, Month.freeze(next, plan.freeze().get_choices())).is_ok():
			errors.append("a Seal was accepted while a card was waiting")
			return {}
		if i % ROUND_TRIP_EVERY == 0:
			_round_trip(codec, next, step.get_outcome(), "seal %d" % next.generation, errors)
		var record: Dictionary = step.get_outcome()["record"]
		if int(record["needs"]["food"]["unmet"]) == 0 and int(record["needs"]["heating"]["unmet"]) == 0:
			met += 1
		slot = next
		lines.append(JSON.stringify(["seal", slot.generation, slot.town.month, P3.population_total(slot.town.population), slot.cards["peak"],
			slot.cards["queue"], slot.total, slot.status, slot.rng.to_dict(), slot.events.to_dict()], "", true))
	if slot == null:
		return {}
	return {"status": slot.status, "months": slot.sealed_months(), "cards": (slot.cards["history"] as Array).size(), "met": met,
		"population": P3.population_total(slot.town.population), "peak": slot.cards["peak"], "serial": slot.serial}


static func replay() -> Dictionary:
	var errors: Array[String] = []
	var lines := PackedStringArray()
	var routes := {
		"normal": play(SlotScript.open_p17(0, 1, Legacy.empty_ranks(), Prog.empty_ranks()), NORMAL_MONTHS, ["cottages", "farm"], lines, errors),
		"charter": play(SlotScript.open_p17(0, CHARTER_SERIAL, Legacy.empty_ranks(), Prog.empty_ranks()), CHARTER_MONTHS, ["cottages", "farm", "granary"],
			lines, errors),
	}
	var months := int(routes["normal"].get("months", 0)) + int(routes["charter"].get("months", 0))
	return {"complete": errors.is_empty(), "months": months, "sha256": "\n".join(lines).sha256_text(), "routes": routes, "errors": errors}


static func run() -> Dictionary:
	var first := replay()
	var second := replay()
	var agree: bool = first.complete and second.complete and first.sha256 == second.sha256
	var pinned := not PINNED_SHA256.is_empty()
	var errors: Array[String] = []
	errors.append_array(first.errors)
	if not agree and first.complete:
		errors.append("independent replays differ")
	return {
		"ok": agree and (not pinned or first.sha256 == PINNED_SHA256), "complete": first.complete and second.complete, "agree": agree,
		"pinned": pinned, "months": first.months, "sha256": first.sha256, "expected": PINNED_SHA256, "routes": first.routes, "errors": errors,
	}


static func format_status(result: Dictionary) -> String:
	var digest: String = result.sha256
	if not result.complete:
		return "P17 cards replay: FAIL (%s)" % ("; ".join(PackedStringArray(result.errors)) if not (result.errors as Array).is_empty() else "incomplete")
	if not result.agree:
		return "P17 cards replay: FAIL (independent runs differ)"
	if not result.pinned:
		return "P17 cards replay: SELF-MATCH (%s, not pinned)" % digest.left(8)
	if result.ok:
		return "P17 cards replay: MATCH (%s)" % digest.left(8)
	return "P17 cards replay: FAIL (%s, expected %s)" % [digest.left(8), (result.expected as String).left(8)]


static func summary(result: Dictionary) -> Dictionary:
	return {
		"run_kind": "p17_cards", "ok": result.ok, "complete": result.complete, "agree": result.agree, "pinned": result.pinned,
		"months": result.months, "sha256": result.sha256, "expected": result.expected, "routes": result.routes, "errors": result.errors,
		"status": format_status(result),
	}
