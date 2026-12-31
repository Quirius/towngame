extends RefCounted
## In-memory P19 replay diagnostic (no controller, no storage), played twice:
##   parity    P19 Normal run 1 with No Ambition next to P18 Normal run 1,
##             both NORMAL_MONTHS months by the P18 diagnostic's fixed card
##             policy (P18 replay pick, one reroll on the second offer) over
##             the default plans. Before the decision the Seal and the first
##             card are refused and a stale decision token is refused; after
##             it a repeated decision is refused. Every month the same hand,
##             month record, score, milestones, streams and every state field
##             but the identity and the decision's generation, and no
##             Ambition progress;
##   trial     the Ambition Trial's run (TRIAL_SERIAL) with Thriving
##             population I chosen, the genuine Guild warm-up card when it is
##             in hand (else the first of TRIAL_PREFER) and the suggested
##             practice plan before every Seal, until the Ambition is secured
##             (it must be before the Trial deadline), then SECURED_MONTHS
##             more Seals that must not change it. Each Seal's reported
##             progress is the slot's derived progress and one
##             P19Ambitions.step of the sealed month; the record fields earn
##             the Tier I reward.
## The decision, card commits of the first months and sampled Seals
## round-trip the P19 codec byte for byte. The digest of every line must
## match between the two replays and, once pinned after independent review,
## PINNED_SHA256 (empty until then: SELF-MATCH, never a self-made pin).
const P19Slot := preload("res://domain/p19_state.gd")
const P19M := preload("res://domain/p19_month.gd")
const P18Slot := preload("res://domain/p18_state.gd")
const P18M := preload("res://domain/p18_month.gd")
const A := preload("res://domain/p19_ambitions.gd")
const Codec := preload("res://persistence/p19_generation_codec.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const Prog := preload("res://domain/p18_progression.gd")
const P3 := preload("res://domain/p3_rules.gd")
const Guild := preload("res://app/p18_guild_fixture.gd")
const P18Replay := preload("res://app/p18_replay_diagnostic.gd")
const NORMAL_SERIAL := 1
const NORMAL_MONTHS := 18
## The Ambition Trial (P19MonthController.TRIAL_SERIAL, TRIAL_DEADLINE,
## TRIAL_RECOMMENDED; restated so the diagnostic loads no controller).
const TRIAL_SERIAL := 18
const TRIAL_DEADLINE := 31
const TRIAL_FAMILY := "thriving"
const TRIAL_PREFER := ["cottages", "farm", "granary", "market", "logging_camp"]
const SECURED_MONTHS := 2
const ROUND_TRIP_EVERY := 6
const NORMAL_PREFER := ["cottages", "farm"]
const PINNED_SHA256 := "988cfb0be44c25dab2879c15d928880135fbb0fdea1ffa1fe4e1d504a3c79ec2"


static func _j(value: Variant) -> String:
	return JSON.stringify(value, "", true)


static func _round_trip(codec: Variant, state: Variant, outcome: Dictionary, label: String, errors: Array[String]) -> void:
	var problems: Array[String] = []
	var text: String = codec.encode(state, outcome, problems)
	if text.is_empty():
		errors.append("%s: encode failed: %s" % [label, problems[0] if not problems.is_empty() else "?"])
		return
	var back: Variant = codec.decode(text)
	if not back.is_valid() or back.get_state().to_text() != state.to_text():
		errors.append("%s: the codec round trip differs" % label)


## The state without the identity and the generation counters.
static func _normal(state: Variant) -> String:
	var errors: Array[String] = []
	var d: Dictionary = state.to_dict_checked(errors)
	for key in ["ambition", "format", "schema_version", "run_id", "generation"]:
		d.erase(key)
	var town: Dictionary = d["town"]
	town.erase("run_id")
	town.erase("generation")
	for row in d["chronicle"]:
		row.erase("generation")
	return _j(d)


static func _hand(view: Dictionary) -> Array:
	var hand := []
	for face in view.get("cards", []):
		hand.append(face["id"])
	return hand


## The P19 opening of serial (fresh profile, all Tier I open), decided by
## event_of(token) with the pending gates and the decision's own refusals
## checked; null on failure.
static func _decided(serial: int, family: String, codec: Variant, lines: PackedStringArray, errors: Array[String]) -> Variant:
	var slot: Variant = P19Slot.open_p19(0, serial, Legacy.empty_ranks(), Prog.empty_ranks(), A.all_tier_one())
	if slot == null or not slot.validate().is_empty():
		errors.append("open %d: the P19 opening is invalid" % serial)
		return null
	_round_trip(codec, slot, {}, "opening %d" % serial, errors)
	var plan_errors: Array[String] = []
	var plan: Variant = P19M.open_plan(slot, plan_errors)
	if plan == null or P19M.resolve(slot, plan.freeze()).is_ok():
		errors.append("open %d: a Seal was accepted before the Ambition" % serial)
		return null
	var offer := P19M.offer_view(slot)
	if not offer.is_empty() and P19M.choose(slot, offer["token"], _hand(offer)[0]).is_ok():
		errors.append("open %d: a card was accepted before the Ambition" % serial)
		return null
	var token := P19M.ambition_token(slot)
	if P19M.select(slot, P19M.decline_event({"generation": int(token["generation"]) + 1})).is_ok():
		errors.append("open %d: a stale decision token was accepted" % serial)
		return null
	var event := P19M.decline_event(token) if family == A.NONE else P19M.choose_ambition_event(token, family, 1)
	var step: Variant = P19M.select(slot, event)
	if not step.is_ok():
		errors.append("open %d: decision failed: %s" % [serial, step.get_errors()[0]])
		return null
	var decided: Variant = step.get_state()
	if P19M.select(decided, event).is_ok() or P19M.select(decided, P19M.choose_ambition_event({"generation": decided.generation}, "trade", 1)).is_ok():
		errors.append("open %d: a repeated or second decision was accepted" % serial)
		return null
	if not offer.is_empty() and P19M.choose(decided, offer["token"], _hand(offer)[0]).is_ok():
		errors.append("open %d: the founding card token stayed valid after the decision" % serial)
		return null
	_round_trip(codec, decided, step.get_outcome(), "decision %d" % serial, errors)
	lines.append(_j(["decision", serial, decided.generation, decided.ambition, decided.to_text().sha256_text()]))
	return decided


## Resolves every waiting card of slot (and of twin, a P18 slot, when given)
## with the P18 replay policy; [slot, twin] after them, or [] on failure.
static func _cards(slot: Variant, twin: Variant, codec: Variant, check: bool, lines: PackedStringArray, errors: Array[String]) -> Array:
	var guard := 0
	while not slot.pending_offer().is_empty():
		guard += 1
		if guard > 40:
			errors.append("cards: the offers do not end")
			return []
		var view := P19M.offer_view(slot)
		var token: Dictionary = view["token"]
		var reroll: bool = int(view["index"]) == 1 and int(view["hand"]) == 0 and bool(view["can_reroll"])
		var card := "" if reroll else P18Replay.pick(_hand(view), NORMAL_PREFER)
		var step: Variant = P19M.reroll(slot, token) if reroll else P19M.choose(slot, token, card)
		if not step.is_ok():
			errors.append("cards: %s" % step.get_errors()[0])
			return []
		if P19M.reroll(step.get_state(), token).is_ok():
			errors.append("cards: a stale token was accepted")
			return []
		if twin != null:
			var v18 := P18M.offer_view(twin)
			if _j(_hand(v18)) != _j(_hand(view)) or int(v18["index"]) != int(view["index"]):
				errors.append("parity: the P18 hand differs at generation %d" % slot.generation)
				return []
			var s18: Variant = P18M.reroll(twin, v18["token"]) if reroll else P18M.choose(twin, v18["token"], card)
			if not s18.is_ok():
				errors.append("parity: the P18 card commit failed")
				return []
			twin = s18.get_state()
		if check:
			_round_trip(codec, step.get_state(), step.get_outcome(), "card %d" % slot.generation, errors)
		slot = step.get_state()
		lines.append(_j(["card", slot.generation, slot.cards["history"].back() if not (slot.cards["history"] as Array).is_empty() else {},
			slot.cards["ledger"], slot.to_text().sha256_text()]))
	return [slot, twin]


## P19 No Ambition next to P18; {status, months, cards, identical, ...}.
static func play_parity(lines: PackedStringArray, errors: Array[String]) -> Dictionary:
	var codec := Codec.new("normal")
	var slot: Variant = _decided(NORMAL_SERIAL, A.NONE, codec, lines, errors)
	var twin: Variant = P18Slot.open_p18(0, NORMAL_SERIAL, Legacy.empty_ranks(), Prog.empty_ranks())
	if slot == null or twin == null:
		return {}
	if _normal(slot) != _normal(twin):
		errors.append("parity: the decided opening differs from the P18 opening")
		return {}
	for i in NORMAL_MONTHS:
		var pair := _cards(slot, twin, codec, i < 2, lines, errors)
		if pair.is_empty():
			return {}
		slot = pair[0]
		twin = pair[1]
		if slot.is_finished():
			break
		var plan_errors: Array[String] = []
		var plan: Variant = P19M.open_plan(slot, plan_errors)
		var plan18: Variant = P18M.open_plan(twin, plan_errors)
		if plan == null or plan18 == null or _j(plan.get_values()) != _j(plan18.get_values()):
			errors.append("parity: the default plans differ in month %d" % slot.town.month)
			return {}
		var step: Variant = P19M.resolve(slot, plan.freeze())
		var s18: Variant = P18M.resolve(twin, plan18.freeze())
		if not step.is_ok() or not s18.is_ok():
			errors.append("parity: Seal of month %d failed" % slot.town.month)
			return {}
		var o: Dictionary = step.get_outcome()
		var o18: Dictionary = s18.get_outcome()
		if _j([o["record"], o["score"], o["cards"]]) != _j([o18["record"], o18["score"], o18["cards"]]):
			errors.append("parity: month %d record, score or milestones differ" % slot.town.month)
			return {}
		if _j(o["ambition"]) != _j({"after": A.zero_progress(), "before": A.zero_progress()}):
			errors.append("parity: No Ambition reported progress")
			return {}
		slot = step.get_state()
		twin = s18.get_state()
		if _normal(slot) != _normal(twin):
			errors.append("parity: the state differs after month %d" % slot.sealed_months())
			return {}
		if i % ROUND_TRIP_EVERY == 0:
			_round_trip(codec, slot, o, "seal %d" % slot.generation, errors)
		lines.append(_j(["seal", slot.generation, slot.town.month, P3.population_total(slot.town.population), slot.cards["peak"], slot.total, slot.status,
			slot.rng.to_dict(), slot.events.to_dict(), slot.to_text().sha256_text(), twin.to_text().sha256_text()]))
	return {"status": slot.status, "months": slot.sealed_months(), "cards": (slot.cards["history"] as Array).size(), "identical": errors.is_empty(),
		"population": P3.population_total(slot.town.population), "peak": slot.cards["peak"], "serial": slot.serial}


## The Ambition Trial route with Thriving population I; {status, family,
## tier, complete_month, seals, cards, award_lp, secured}.
static func play_trial(lines: PackedStringArray, errors: Array[String]) -> Dictionary:
	var codec := Codec.new("normal")
	var slot: Variant = _decided(TRIAL_SERIAL, TRIAL_FAMILY, codec, lines, errors)
	if slot == null:
		return {}
	var cards := []
	var done := 0
	var after_done := 0
	while not slot.is_finished() and slot.town.month < TRIAL_DEADLINE and after_done < SECURED_MONTHS:
		var guard := 0
		while not slot.pending_offer().is_empty():
			guard += 1
			var view := P19M.offer_view(slot)
			var index: int = (slot.cards["history"] as Array).size()
			var hand := _hand(view)
			var prefer: Array = [Guild.WARMUP[index]] if index < Guild.WARMUP.size() else []
			prefer.append_array(TRIAL_PREFER)
			var card := P18Replay.pick(hand, prefer)
			var step: Variant = P19M.choose(slot, view["token"], card)
			if guard > 20 or not step.is_ok():
				errors.append("trial: card %s failed" % card)
				return {}
			_round_trip(codec, step.get_state(), step.get_outcome(), "trial card %d" % slot.generation, errors)
			slot = step.get_state()
			cards.append("%d:%s" % [slot.cards["history"].back()["month"], card])
			lines.append(_j(["trial-card", slot.generation, card, slot.to_text().sha256_text()]))
		var plan: Variant = Guild.suggested_plan(slot)
		var step: Variant = P19M.resolve(slot, plan.freeze()) if plan != null else null
		if step == null or not step.is_ok():
			errors.append("trial: plan or Seal failed in month %d" % slot.town.month)
			return {}
		var before: Dictionary = slot.ambition_progress()
		var next: Variant = step.get_state()
		var reported: Dictionary = step.get_outcome()["ambition"]
		var month: int = int(next.folded.get("months", 0)) + (next.chronicle as Array).size()
		var fact := A.fact_of(next.chronicle.back(), month, A.spec_tier_at(A.spec_steps(next.cards["history"]), month))
		var stepped := A.step(before, TRIAL_FAMILY, 1, fact)
		if _j(reported["before"]) != _j(before) or _j(reported["after"]) != _j(next.ambition_progress()) or _j(stepped) != _j(next.ambition_progress()):
			errors.append("trial: the reported progress of month %d is not the derived progress" % month)
			return {}
		if done > 0 and int(stepped["complete_month"]) != done:
			errors.append("trial: a secured Ambition changed")
			return {}
		_round_trip(codec, next, step.get_outcome(), "trial seal %d" % next.generation, errors)
		slot = next
		if done > 0:
			after_done += 1
		done = int(stepped["complete_month"])
		lines.append(_j(["trial-seal", slot.generation, slot.town.month, P3.population_total(slot.town.population), stepped, slot.to_text().sha256_text()]))
	var progress: Dictionary = slot.ambition_progress()
	var fields := A.record_fields(slot.ambition, progress)
	var award := A.award_fields(fields)
	if done == 0 or done >= TRIAL_DEADLINE or after_done != SECURED_MONTHS or int(award["ambition_lp"]) != A.reward_lp(TRIAL_FAMILY, 1):
		errors.append("trial: Thriving population I was not secured before month %d" % TRIAL_DEADLINE)
	return {"status": "complete" if errors.is_empty() else "failed", "family": TRIAL_FAMILY, "tier": 1, "complete_month": done, "seals": slot.sealed_months(),
		"cards": cards, "award_lp": award["ambition_lp"], "secured": after_done, "serial": slot.serial}


static func replay() -> Dictionary:
	var errors: Array[String] = []
	var lines := PackedStringArray()
	var routes := {"parity": play_parity(lines, errors), "trial": play_trial(lines, errors)}
	var months := int(routes["parity"].get("months", 0)) + int(routes["trial"].get("seals", 0))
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
	var parity: bool = bool(first.routes["parity"].get("identical", false))
	var trial: bool = str(first.routes["trial"].get("status", "")) == "complete"
	return {
		"ok": agree and parity and trial and (not pinned or first.sha256 == PINNED_SHA256), "complete": first.complete and second.complete,
		"agree": agree, "pinned": pinned, "parity": parity, "trial": trial, "months": first.months, "sha256": first.sha256, "expected": PINNED_SHA256,
		"routes": first.routes, "errors": errors,
	}


static func format_status(result: Dictionary) -> String:
	var digest: String = result.sha256
	if not result.complete:
		return "P19 ambitions replay: FAIL (%s)" % ("; ".join(PackedStringArray(result.errors)) if not (result.errors as Array).is_empty() else "incomplete")
	if not result.agree:
		return "P19 ambitions replay: FAIL (independent runs differ)"
	if not result.parity or not result.trial:
		return "P19 ambitions replay: FAIL (parity or Trial route)"
	if not result.pinned:
		return "P19 ambitions replay: SELF-MATCH (%s, not pinned)" % digest.left(8)
	if result.ok:
		return "P19 ambitions replay: MATCH (%s)" % digest.left(8)
	return "P19 ambitions replay: FAIL (%s, expected %s)" % [digest.left(8), (result.expected as String).left(8)]


static func summary(result: Dictionary) -> Dictionary:
	return {
		"run_kind": "p19_ambitions", "ok": result.ok, "complete": result.complete, "agree": result.agree, "pinned": result.pinned,
		"parity": result.parity, "trial": result.trial, "months": result.months, "sha256": result.sha256, "expected": result.expected,
		"routes": result.routes, "errors": result.errors, "status": format_status(result),
	}
