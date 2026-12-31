extends SceneTree
## P19 slot and resolver over the real P18 economy (domain/p19_state.gd,
## p19_month.gd), no storage: the opening (the exact P18 opening plus the
## pending Ambition and the unlock snapshot), the decision (token, stale and
## repeated requests, locked tiers, irrevocable, before the first card and the
## first Seal, no card draw, no random stream, no stock and no forecast
## change, a plan frozen before it stale), exact P18 parity of whole runs with
## No Ambition and with a chosen Ambition on three run numbers (every state
## field but the identity and the decision's generation, every month record,
## score and hand), the derived progress equal to the step-by-step progress of
## each Seal's report, an overthrown month never counted, and the Ambition
## Trial's genuine route (run 18, the Guild warm-up cards and the suggested
## plan) completing Tier I before its deadline.
const P19Slot := preload("res://domain/p19_state.gd")
const P19M := preload("res://domain/p19_month.gd")
const P18Slot := preload("res://domain/p18_state.gd")
const P18M := preload("res://domain/p18_month.gd")
const A := preload("res://domain/p19_ambitions.gd")
const Prog := preload("res://domain/p18_progression.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const Guild := preload("res://app/p18_guild_fixture.gd")
const Trial := preload("res://app/p19_month_controller.gd")

const PREFERRED := ["cottages", "farm", "granary", "market", "logging_camp"]
const PARITY_MONTHS := 40

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_test_opening()
	_test_decision()
	_test_gates()
	for serial in [1, 7, 18]:
		_test_parity(serial, "decline")
		_test_parity(serial, "thriving")
	_test_overthrow()
	_test_trial_route()
	print("test_p19_rules: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + label)


func _eq(actual: Variant, expected: Variant, label: String) -> void:
	_check(JSON.stringify(actual, "", true) == JSON.stringify(expected, "", true), "%s (expected %s, got %s)" % [label, expected, actual])


func _open(serial: int = 1, unlocked: Dictionary = {}) -> Variant:
	return P19Slot.open_p19(0, serial, Legacy.empty_ranks(), Prog.empty_ranks(), unlocked if not unlocked.is_empty() else A.all_tier_one())


func _decide(slot: Variant, family: String, tier: int = 1) -> Variant:
	var token := P19M.ambition_token(slot)
	var event := P19M.decline_event(token) if family == "decline" else P19M.choose_ambition_event(token, family, tier)
	var step: Variant = P19M.select(slot, event)
	_check(step.is_ok(), "decide %s: %s" % [family, step.get_errors()])
	return step.get_state() if step.is_ok() else slot


func _ids(view: Dictionary) -> Array:
	var out := []
	for face in view.get("cards", []):
		out.append(face["id"])
	return out


func _pick(view: Dictionary, preferred: String = "") -> String:
	var ids := _ids(view)
	if not preferred.is_empty() and ids.has(preferred):
		return preferred
	for id in PREFERRED:
		if ids.has(id):
			return id
	return ids[0]


## The state dict without the identity and the generation counters (the only
## fields an Ambition decision may change besides the ambition block).
func _normal(state: Variant) -> Dictionary:
	var errors: Array[String] = []
	var d: Dictionary = state.to_dict_checked(errors)
	for key in ["ambition", "format", "schema_version", "run_id", "generation"]:
		d.erase(key)
	var town: Dictionary = d["town"]
	town.erase("run_id")
	town.erase("generation")
	for row in d["chronicle"]:
		row.erase("generation")
	return d


func _test_opening() -> void:
	var slot: Variant = _open(1)
	_check(slot != null and slot.validate().is_empty(), "the P19 opening is valid: %s" % [slot.validate() if slot != null else []])
	var p18: Variant = P18Slot.open_p18(0, 1, Legacy.empty_ranks(), Prog.empty_ranks())
	_eq(_normal(slot), _normal(p18), "the P19 opening is exactly the P18 opening (region, hand, town, streams)")
	_eq([slot.run_id, slot.town.run_id, slot.generation, slot.town.generation], ["p19-normal", "p19-normal", 0, 0], "its own identity, no commit yet")
	_check(slot.ambition_pending() and slot.ambition_commits() == 0, "the Ambition is pending at the founding")
	_eq(slot.ambition_unlocked(), A.all_tier_one(), "the founding unlock snapshot")
	_eq(slot.ambition_progress(), A.zero_progress(), "no progress")
	_eq(_open(1).to_text(), slot.to_text(), "the same run opens the same slot")
	_check(P19Slot.open_p19(0, 1, Legacy.empty_ranks(), Prog.empty_ranks(), {"thriving": 4}) == null, "an out-of-range snapshot opens nothing")
	var ladder: Variant = _open(1, {"local": 1, "specialization": 2, "thriving": 3, "trade": 1})
	_eq(ladder.ambition_unlocked()["thriving"], 3, "a higher snapshot")
	var p18_text: String = p18.to_text()
	_check(P19Slot.decode_p19(JSON.parse_string(p18_text), [] as Array[String]) == null, "a P18 slot is not a P19 slot")


func _test_decision() -> void:
	var slot: Variant = _open(1)
	var token := P19M.ambition_token(slot)
	_eq(token, {"generation": 0}, "the decision token names the founding generation")
	_check(not P19M.select(slot, P19M.choose_ambition_event({"generation": 1}, "thriving", 1)).is_ok(), "a stale token is refused")
	_check(not P19M.select(slot, P19M.choose_ambition_event({}, "thriving", 1)).is_ok(), "a missing token is refused")
	_check(not P19M.select(slot, P19M.choose_ambition_event(token, "thriving", 2)).is_ok(), "a locked tier is refused")
	_check(not P19M.select(slot, P19M.choose_ambition_event(token, "glory", 1)).is_ok(), "an unknown Ambition is refused")
	_check(not P19M.select(slot, {"action": "choose", "family": "trade", "generation": 0}).is_ok(), "a malformed event is refused")
	var errors: Array[String] = []
	var before_offer: Dictionary = P19M.offer_view(slot)
	var plan: Variant = P19M.open_plan(slot, errors)
	var frozen: Variant = plan.freeze()
	var forecast_before: Variant = P19M.project(slot, frozen)
	var step: Variant = P19M.select(slot, P19M.choose_ambition_event(token, "trade", 1))
	_check(step.is_ok(), "choose trade I: %s" % [step.get_errors()])
	var decided: Variant = step.get_state()
	var outcome: Dictionary = step.get_outcome()
	_eq([outcome.get("ambition_event", {}).get("family"), outcome.get("generation")], ["trade", 1], "the decision outcome")
	_check(outcome.has("before") and not outcome.has("record") and not outcome.has("choices"), "a decision holds no month record")
	_eq([decided.generation, decided.town.generation, decided.ambition_commits()], [1, 1, 1], "one commit: slot and town generation +1")
	_eq(_normal(decided), _normal(slot), "nothing but the Ambition changes")
	_eq(decided.cards, slot.cards, "no card drawn or changed")
	_eq([decided.rng.to_dict(), decided.events.to_dict()], [slot.rng.to_dict(), slot.events.to_dict()], "no random stream advanced")
	_eq(P19M.offer_view(decided)["cards"], before_offer["cards"], "the same opening hand")
	_check(not P19M.resolve(decided, frozen).is_ok(), "a plan frozen before the decision is stale")
	var fresh: Variant = P19M.open_plan(decided, errors).freeze()
	_eq(P19M.project(decided, fresh).get_record(), forecast_before.get_record(), "the same forecast after the decision")
	_check(decided.validate().is_empty(), "the decided slot validates")
	_check(P19M.ambition_token(decided).is_empty(), "no decision token once decided")
	_check(not P19M.select(decided, P19M.choose_ambition_event({"generation": 1}, "thriving", 1)).is_ok(), "irrevocable: a second choice is refused")
	_check(not P19M.select(decided, P19M.decline_event({"generation": 1})).is_ok(), "irrevocable: no later decline")
	var rebuilt: Variant = P19M.rebuild_unsealed(decided)
	_check(rebuilt != null and rebuilt.to_text() == decided.to_text(), "the decided opening rebuilds exactly")
	var declined: Variant = _decide(_open(1), "decline")
	_eq([declined.ambition["status"], declined.ambition["family"], declined.ambition["tier"]], ["declined", "none", 0], "No Ambition")
	_check(not P19M.select(declined, P19M.choose_ambition_event({"generation": 1}, "trade", 1)).is_ok(), "No Ambition is irrevocable")
	# Tampering the decided slot in memory: the validation refuses it.
	var forged: Variant = decided.duplicate_state()
	forged.ambition["tier"] = 2
	_check(not forged.validate().is_empty(), "a tier above the snapshot is refused")
	forged = decided.duplicate_state()
	forged.generation = 0
	forged.town.generation = 0
	_check(not forged.validate().is_empty(), "a decision without its generation is refused")
	forged = slot.duplicate_state()
	forged.ambition["status"] = "chosen"
	forged.ambition["family"] = "trade"
	forged.ambition["tier"] = 1
	_check(not forged.validate().is_empty(), "a decision that is not its own commit is refused")


func _test_gates() -> void:
	var slot: Variant = _open(2)
	var view: Dictionary = P19M.offer_view(slot)
	_check(not view.is_empty(), "the opening offer is shown with the reveal")
	var card: Variant = P19M.choose(slot, view["token"], _ids(view)[0])
	_check(not card.is_ok() and str(card.get_errors()[0]).contains("Ambition"), "no card before the decision")
	_check(not P19M.reroll(slot, view["token"]).is_ok(), "no reroll before the decision")
	var errors: Array[String] = []
	var plan: Variant = P19M.open_plan(slot, errors).freeze()
	var sealed: Variant = P19M.resolve(slot, plan)
	_check(not sealed.is_ok() and str(sealed.get_errors()[0]).contains("Ambition"), "no Seal before the decision")
	var decided: Variant = _decide(slot, "local")
	var offer: Dictionary = P19M.offer_view(decided)
	_check(P19M.choose(decided, view["token"], _ids(view)[0]).is_ok() == false, "the founding card token is stale after the decision")
	var chosen: Variant = P19M.choose(decided, offer["token"], _ids(offer)[0])
	_check(chosen.is_ok(), "the card after the decision")
	var after: Variant = chosen.get_state()
	_check(not P19M.select(after, P19M.choose_ambition_event({"generation": after.generation}, "trade", 1)).is_ok(), "no decision after a card")
	var rebuilt: Variant = P19M.rebuild_unsealed(after)
	_check(rebuilt != null and rebuilt.to_text() == after.to_text(), "decision then card rebuild exactly")


## The whole run of serial with mode (decline or a chosen Ambition) next to
## the P18 run with the same cards and plans.
func _test_parity(serial: int, mode: String) -> void:
	var p18: Variant = P18Slot.open_p18(0, serial, Legacy.empty_ranks(), Prog.empty_ranks())
	var p19: Variant = _decide(_open(serial), mode)
	var label := "run %d %s" % [serial, mode]
	var family := "" if mode == "decline" else mode
	var progress := A.zero_progress()
	var completed := 0
	for month in PARITY_MONTHS:
		var guard := 0
		while not P18M.offer_view(p18).is_empty() and guard < 10:
			guard += 1
			var v18: Dictionary = P18M.offer_view(p18)
			var v19: Dictionary = P19M.offer_view(p19)
			_eq(_ids(v19), _ids(v18), "%s month %d: the same hand" % [label, month + 1])
			var pick := _pick(v18)
			var s18: Variant = P18M.choose(p18, v18["token"], pick)
			var s19: Variant = P19M.choose(p19, v19["token"], pick)
			if not s18.is_ok() or not s19.is_ok():
				_check(false, "%s: claim %s" % [label, pick])
				return
			p18 = s18.get_state()
			p19 = s19.get_state()
		_check(P19M.offer_view(p19).is_empty(), "%s month %d: no offer left in P19 either" % [label, month + 1])
		var plan18: Variant = Guild.suggested_plan(p18)
		var plan19: Variant = Guild.suggested_plan(p19)
		_eq(plan19.get_values(), plan18.get_values(), "%s month %d: the same suggested plan" % [label, month + 1])
		var r18: Variant = P18M.resolve(p18, plan18.freeze())
		var r19: Variant = P19M.resolve(p19, plan19.freeze())
		if not r18.is_ok() or not r19.is_ok():
			_check(r18.is_ok() == r19.is_ok(), "%s month %d: both Seals agree (%s / %s)" % [label, month + 1, r18.get_errors(), r19.get_errors()])
			return
		var o18: Dictionary = r18.get_outcome()
		var o19: Dictionary = r19.get_outcome()
		_eq(o19["record"], o18["record"], "%s month %d: the same month record" % [label, month + 1])
		_eq([o19["score"], o19["cards"]], [o18["score"], o18["cards"]], "%s month %d: the same score and milestones" % [label, month + 1])
		p18 = r18.get_state()
		p19 = r19.get_state()
		_eq(_normal(p19), _normal(p18), "%s month %d: the same slot" % [label, month + 1])
		_eq([p19.generation, p19.town.generation], [p18.generation + 1, p18.town.generation + 1], "%s month %d: one decision generation" % [label, month + 1])
		var stepped: Dictionary = o19["ambition"]["after"]
		_eq(stepped, p19.ambition_progress(), "%s month %d: the report's progress is the derived progress" % [label, month + 1])
		_eq(o19["ambition"]["before"], progress, "%s month %d: the progress before the Seal" % [label, month + 1])
		if not family.is_empty():
			var row: Dictionary = p19.chronicle.back()
			var fact := A.fact_of(row, p19.sealed_months(), A.spec_tier_at(A.spec_steps(p19.cards["history"]), p19.sealed_months()))
			_eq(stepped, A.step(progress, family, 1, fact), "%s month %d: one step of the month" % [label, month + 1])
			_check(int(stepped["months"]) >= int(progress["months"]), "%s month %d: progress never goes back" % [label, month + 1])
			if completed > 0:
				_eq(int(stepped["complete_month"]), completed, "%s: completion is secured" % label)
			completed = int(stepped["complete_month"])
		else:
			_eq(stepped, A.zero_progress(), "%s: no progress without an Ambition" % label)
		progress = stepped
		_check(p19.validate().is_empty(), "%s month %d: the slot validates" % [label, month + 1])
		var w: Dictionary = p19.chronicle.back()["works"]
		var t: Dictionary = p19.chronicle.back()["trade"]
		_check(int(w["plank_earned"]) <= int(t["earned"]) and int(w["plank_paid"]) <= int(t["paid"]),
			"%s month %d: Plank Coin is part of the Market totals (net trade counts it once)" % [label, month + 1])
		if p19.is_finished():
			break
	print("test_p19_rules: %s sealed %d months, peak %d, progress %s" % [label, p19.sealed_months(), p19.cards["peak"], JSON.stringify(progress)])


func _test_overthrow() -> void:
	var slot: Variant = _decide(_open(1), "thriving")
	var offer := P19M.offer_view(slot)
	slot = P19M.choose(slot, offer["token"], _pick(offer)).get_state()
	for attempt in 40:
		while not P19M.offer_view(slot).is_empty():
			var v := P19M.offer_view(slot)
			slot = P19M.choose(slot, v["token"], _pick(v)).get_state()
		var forced: Variant = slot.duplicate_state()
		forced.political = {"legitimacy": 0, "unrest": 100}
		if not forced.validate().is_empty():
			_check(false, "a forced political state validates")
			return
		var step: Variant = P19M.resolve(forced, Guild.suggested_plan(forced).freeze())
		if not step.is_ok():
			_check(false, "forced Seal: %s" % [step.get_errors()])
			return
		var after: Variant = step.get_state()
		if after.is_finished():
			_eq(after.ambition_progress(), forced.ambition_progress(), "an overthrown month adds no progress")
			_check(not P19M.choose(after, P19M.offer_token(after), "farm").is_ok(), "no card in a finished run")
			_check(P19M.ambition_token(after).is_empty(), "no decision in a finished run")
			return
		slot = after
	_check(false, "no overthrow within 40 forced months")


## The Ambition Trial's route for each Tier I: run 18 (Guild Charter's run),
## the genuine Guild warm-up cards in order (then the preferred card), the
## suggested plan before every Seal; reported for calibration, Thriving
## population asserted (the Trial's recommended Ambition).
func _test_trial_route() -> void:
	for family in A.FAMILIES:
		var slot: Variant = _decide(_open(Trial.TRIAL_SERIAL), family)
		var cards := []
		while not slot.is_finished() and int(slot.ambition_progress()["complete_month"]) == 0 and slot.town.month < Trial.TRIAL_DEADLINE:
			while not P19M.offer_view(slot).is_empty():
				var v := P19M.offer_view(slot)
				var index: int = (slot.cards["history"] as Array).size()
				var pick := _pick(v, Guild.WARMUP[index] if index < Guild.WARMUP.size() else "")
				cards.append(pick)
				slot = P19M.choose(slot, v["token"], pick).get_state()
			var step: Variant = P19M.resolve(slot, Guild.suggested_plan(slot).freeze())
			if not step.is_ok():
				_check(false, "trial %s Seal: %s" % [family, step.get_errors()])
				break
			slot = step.get_state()
		var p: Dictionary = slot.ambition_progress()
		print("p19 trial route family=%s complete_month=%d seals=%d best=%d cards=%s finished=%s" % [family, p["complete_month"], slot.sealed_months(),
			p["best"], ",".join(PackedStringArray(cards)), slot.is_finished()])
		if family == Trial.TRIAL_RECOMMENDED:
			_check(int(p["complete_month"]) > 0 and int(p["complete_month"]) < Trial.TRIAL_DEADLINE,
				"the recommended Trial Ambition completes before month %d on the genuine route" % Trial.TRIAL_DEADLINE)
