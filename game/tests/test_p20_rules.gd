extends SceneTree
## P20 slot and resolver, headless and in memory (domain/p20_state.gd,
## domain/p20_month.gd): the three founding shapes (gates closed, Ambitions
## only, everything open), the decision order (difficulty, Ambition, cards,
## Seals; stale, repeated, locked and late requests refused; generations),
## paired Normal parity with P19 (state, records, hands, score and streams
## every month), the copied Seal at "normal" against P19's byte for byte, a
## Hard run checked against independent formulas (effective pressure in
## every row and crisis record, crisis chance, severity, duration and
## effect, the political extras, risk at most 50 %, the same draws, the
## x1.5 score), tampering refused, and the genuine Tier I route that opens
## Hard. Writes nothing.
const S := preload("res://domain/p20_state.gd")
const M := preload("res://domain/p20_month.gd")
const D := preload("res://domain/p20_difficulty.gd")
const PR := preload("res://domain/p20_pressure.gd")
const P19S := preload("res://domain/p19_state.gd")
const P19M := preload("res://domain/p19_month.gd")
const A := preload("res://domain/p19_ambitions.gd")
const Crises := preload("res://domain/p12_crises.gd")
const Politics := preload("res://domain/p7_politics.gd")
const PoliticsRules := preload("res://domain/p15_politics.gd")
const Climate := preload("res://domain/p6_climate.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const Prog := preload("res://domain/p18_progression.gd")
const Guild := preload("res://app/p18_guild_fixture.gd")
const Book := preload("res://app/p20_record_book.gd")

const PREFERRED := ["cottages", "farm", "granary", "market", "logging_camp"]
const AMBITIONS_ONLY := {"ambitions": true, "hard": false}

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_test_openings()
	_test_decisions()
	_test_normal_parity()
	_test_closed_parity()
	_test_copied_seal()
	_test_hard_run()
	_test_forced_unrest()
	_test_tamper()
	_test_genuine_tier_one()
	print("test_p20_rules: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + label)


func _eq(actual: Variant, expected: Variant, label: String) -> void:
	_check(JSON.stringify(actual, "", true) == JSON.stringify(expected, "", true), "%s (expected %s, got %s)" % [label, expected, actual])


func _open(serial: int, gates: Dictionary, token: int = 0) -> Variant:
	return S.open_p20(token, serial, Legacy.empty_ranks(), Prog.empty_ranks(), A.all_tier_one(), gates)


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


## Every pending card of slot claimed with the Guild warm-up preference
## (Month: P19M or M).
func _claim(slot: Variant, month: Variant) -> Variant:
	var guard := 0
	while not month.offer_view(slot).is_empty() and guard < 12:
		guard += 1
		var v: Dictionary = month.offer_view(slot)
		var index: int = (slot.cards["history"] as Array).size()
		var step: Variant = month.choose(slot, v["token"], _pick(v, Guild.WARMUP[index] if index < Guild.WARMUP.size() else ""))
		if not step.is_ok():
			_check(false, "claim a card: %s" % [step.get_errors()])
			return slot
		slot = step.get_state()
	return slot


func _decided(slot: Variant, level: String, family: String = "none", tier: int = 0) -> Variant:
	if slot.difficulty_pending():
		var d: Variant = M.select_difficulty(slot, M.difficulty_event(M.difficulty_token(slot), level))
		if not d.is_ok():
			_check(false, "choose %s: %s" % [level, d.get_errors()])
			return slot
		slot = d.get_state()
	if slot.ambition_pending():
		var token := M.ambition_token(slot)
		var event := M.decline_event(token) if family == "none" else M.choose_ambition_event(token, family, tier)
		var a: Variant = M.select_ambition(slot, event)
		if not a.is_ok():
			_check(false, "decide the Ambition: %s" % [a.get_errors()])
			return slot
		slot = a.get_state()
	return slot


## The state dictionary without the P19/P20 identity (and, when asked, the
## generations, which differ by the decisions a founding offers).
func _norm(slot: Variant, drop_generations: bool) -> Dictionary:
	var errors: Array[String] = []
	var d: Dictionary = slot.to_dict_checked(errors)
	for key in ["format", "schema_version", "run_id", "difficulty"]:
		d.erase(key)
	var town: Dictionary = d.get("town", {})
	town.erase("run_id")
	if drop_generations:
		d.erase("generation")
		town.erase("generation")
		for row in d.get("chronicle", []):
			row.erase("generation")
	return d


# --- Openings -----------------------------------------------------------------------------

func _test_openings() -> void:
	var closed: Variant = _open(1, D.closed_gates())
	var amb: Variant = _open(1, AMBITIONS_ONLY)
	var all: Variant = _open(1, D.open_gates())
	for s in [closed, amb, all]:
		_check(s != null and s.validate().is_empty(), "a valid opening")
	if closed == null or amb == null or all == null:
		return
	_eq([closed.difficulty_level(), closed.difficulty_pending(), closed.ambition_pending(), closed.ambition["status"], closed.generation],
		["normal", false, false, "declined", 0], "gates closed: Normal, no Ambition, nothing to decide")
	_eq([amb.difficulty_level(), amb.difficulty_pending(), amb.ambition_pending()], ["normal", false, true], "Ambitions only: the Ambition is offered")
	_eq([all.difficulty_level(), all.difficulty_pending(), all.ambition_pending()], ["pending", true, true], "everything open: difficulty first")
	var p19: Variant = P19S.open_p19(0, 1, Legacy.empty_ranks(), Prog.empty_ranks(), A.all_tier_one())
	_eq(_norm(amb, false).keys(), _norm(p19, false).keys(), "the P20 slot is the P19 slot plus its difficulty block")
	_eq(JSON.stringify(_norm(amb, false), "", true), JSON.stringify(_norm(p19, false), "", true), "the same region, hand and opening as P19")
	var errors: Array[String] = []
	for s in [closed, amb, all]:
		var d: Dictionary = s.to_dict_checked(errors)
		_eq(d["format"], "towngame.p20_slot", "own format")
		var back := S.decode_p20(d, errors)
		_check(back != null and back.to_text() == s.to_text(), "strict round trip")
	_check(P19S.decode_p19(all.to_dict_checked(errors), errors) == null, "a P20 slot is not a P19 slot")
	_check(_open(1, {"ambitions": false, "hard": true}) == null, "Hard without the Ambitions cannot be founded")
	_check(S.open_p20(0, 1, Legacy.empty_ranks(), Prog.empty_ranks(), {"local": 1, "specialization": 1, "thriving": 2, "trade": 1}, D.closed_gates()) == null,
		"tiers above I without the Ambitions cannot be founded")
	_eq(closed.final_score(), 0, "no score at an opening")
	_eq(M.difficulty_token(closed), {}, "no difficulty choice with Hard locked")
	_eq(M.ambition_token(closed), {}, "no Ambition choice with the Ambitions locked")
	_eq(M.ambition_token(all), {}, "no Ambition choice before the difficulty")


# --- Decisions ---------------------------------------------------------------------------------

func _test_decisions() -> void:
	var slot: Variant = _open(1, D.open_gates())
	var plan: Variant = Guild.suggested_plan(slot)
	_check(not M.resolve(slot, plan.freeze()).is_ok(), "no Seal before the difficulty")
	var offer := M.offer_view(slot)
	_check(not M.choose(slot, offer["token"], _ids(offer)[0]).is_ok(), "no card before the difficulty")
	_check(not M.select_ambition(slot, P19M.decline_event({"generation": slot.generation})).is_ok(), "no Ambition before the difficulty")
	_check(not M.select_difficulty(slot, M.difficulty_event({"generation": slot.generation + 1}, "hard")).is_ok(), "a stale token is refused")
	_check(not M.select_difficulty(slot, M.difficulty_event({}, "hard")).is_ok(), "a missing token is refused")
	_check(not M.select_difficulty(slot, M.difficulty_event(M.difficulty_token(slot), "extreme")).is_ok(), "an unknown level is refused")
	var chosen: Variant = M.select_difficulty(slot, M.difficulty_event(M.difficulty_token(slot), "hard"))
	_check(chosen.is_ok(), "Hard chosen")
	var hard: Variant = chosen.get_state()
	_eq([hard.difficulty_level(), hard.generation, hard.town.generation, hard.difficulty_commits()], ["hard", 1, 1, 1], "one generation")
	_check(chosen.get_outcome().has("difficulty_event") and chosen.get_outcome().has("before"), "the decision outcome")
	_check(not M.select_difficulty(hard, M.difficulty_event({"generation": hard.generation}, "normal")).is_ok(), "irrevocable")
	_check(not M.resolve(hard, plan.freeze()).is_ok(), "a plan frozen before the decision is stale")
	_check(not M.resolve(hard, Guild.suggested_plan(hard).freeze()).is_ok(), "the Ambition still comes before the Seal")
	_eq(_ids(M.offer_view(hard)), _ids(offer), "the decision draws no card")
	_eq([hard.rng.get_draw_count(), hard.events.get_draw_count()], [slot.rng.get_draw_count(), slot.events.get_draw_count()], "and no random number")
	var decided: Variant = _decided(hard, "hard", "thriving", 1)
	_eq([decided.generation, decided.ambition_commits(), decided.difficulty_commits()], [2, 1, 1], "two decisions, two generations")
	_check(decided.validate().is_empty(), "valid after both decisions")
	var locked: Variant = _open(1, AMBITIONS_ONLY)
	var refused: Variant = M.select_difficulty(locked, M.difficulty_event({"generation": 0}, "hard"))
	_check(not refused.is_ok() and str(refused.get_errors()[0]).contains("locked"), "Hard is refused when it was locked at founding")
	_check(not M.select_difficulty(locked, M.difficulty_event({"generation": 0}, "normal")).is_ok(), "no difficulty commit at all with Hard locked")
	var none: Variant = _open(1, D.closed_gates())
	var no_amb: Variant = M.select_ambition(none, P19M.choose_ambition_event({"generation": 0}, "thriving", 1))
	_check(not no_amb.is_ok() and str(no_amb.get_errors()[0]).contains("locked"), "an Ambition is refused when the Ambitions were locked")
	none = _claim(none, M)
	var sealed: Variant = M.resolve(none, Guild.suggested_plan(none).freeze())
	_check(sealed.is_ok(), "a closed-gate run seals at once after its card")
	var after: Variant = sealed.get_state()
	_eq([after.generation, after.sealed_months()], [none.generation + 1, 1], "one generation per Seal")
	_eq(sealed.get_outcome()["difficulty"]["level"], "normal", "the report names the difficulty")
	var rebuilt: Variant = M.rebuild_unsealed(decided)
	_check(rebuilt != null and rebuilt.to_text() == decided.to_text(), "an unsealed slot is rebuilt from its opening and decisions")


# --- Normal parity with P19 -------------------------------------------------------------------------

## P20 Normal (Ambitions open, Hard locked, No Ambition) next to P19 (No
## Ambition) in lockstep: the same generations, so only the identity and the
## difficulty block differ.
func _test_normal_parity() -> void:
	for serial in [1, 7]:
		var p19: Variant = P19S.open_p19(0, serial, Legacy.empty_ranks(), Prog.empty_ranks(), A.all_tier_one())
		p19 = P19M.select(p19, P19M.decline_event(P19M.ambition_token(p19))).get_state()
		var p20: Variant = _decided(_open(serial, AMBITIONS_ONLY), "normal")
		var same := true
		var months := 0
		for month in 48:
			p19 = _claim(p19, P19M)
			p20 = _claim(p20, M)
			if p19.is_finished() or p20.is_finished():
				same = same and p19.is_finished() == p20.is_finished()
				break
			var plan19: Variant = Guild.suggested_plan(p19)
			var plan20: Variant = Guild.suggested_plan(p20)
			same = same and JSON.stringify(plan19.get_values(), "", true) == JSON.stringify(plan20.get_values(), "", true)
			var a: Variant = P19M.resolve(p19, plan19.freeze())
			var b: Variant = M.resolve(p20, plan20.freeze())
			if not a.is_ok() or not b.is_ok():
				_check(false, "parity Seals: %s %s" % [a.get_errors(), b.get_errors()])
				return
			var oa: Dictionary = a.get_outcome()
			var ob: Dictionary = b.get_outcome()
			same = same and JSON.stringify(oa["record"], "", true) == JSON.stringify(ob["record"], "", true)
			same = same and JSON.stringify(oa["score"], "", true) == JSON.stringify(ob["score"], "", true)
			same = same and JSON.stringify(oa["cards"], "", true) == JSON.stringify(ob["cards"], "", true)
			p19 = a.get_state()
			p20 = b.get_state()
			same = same and JSON.stringify(_norm(p19, false), "", true) == JSON.stringify(_norm(p20, false), "", true)
			same = same and p20.final_score() == p19.total and int(ob["difficulty"]["unrest_extra"]) == 0
			months += 1
		_check(same, "run %d: P20 Normal is P19 every month (%d months)" % [serial, months])
		_eq([p20.rng.get_draw_count(), p20.events.get_draw_count()], [p19.rng.get_draw_count(), p19.events.get_draw_count()], "the same streams")
		if p19.is_finished() and p20.is_finished():
			var r19 := preload("res://app/p19_record_book.gd").record_of_p19(p19)
			var r20 := Book.record_of_p20(p20)
			_eq(Book.P20Codec.p19_part(r20), r19, "the P20 record is the P19 record plus the difficulty")


## A fresh profile's run (gates closed: no decision at all) against P19 with
## No Ambition: the same game, one generation earlier.
func _test_closed_parity() -> void:
	var p19: Variant = P19S.open_p19(0, 1, Legacy.empty_ranks(), Prog.empty_ranks(), A.all_tier_one())
	p19 = P19M.select(p19, P19M.decline_event(P19M.ambition_token(p19))).get_state()
	var p20: Variant = _open(1, D.closed_gates())
	var same := true
	for month in 24:
		p19 = _claim(p19, P19M)
		p20 = _claim(p20, M)
		if p19.is_finished() or p20.is_finished():
			break
		var a: Variant = P19M.resolve(p19, Guild.suggested_plan(p19).freeze())
		var b: Variant = M.resolve(p20, Guild.suggested_plan(p20).freeze())
		if not a.is_ok() or not b.is_ok():
			_check(false, "closed parity Seals")
			return
		same = same and JSON.stringify(a.get_outcome()["record"], "", true) == JSON.stringify(b.get_outcome()["record"], "", true)
		p19 = a.get_state()
		p20 = b.get_state()
		same = same and JSON.stringify(_norm(p19, true), "", true) == JSON.stringify(_norm(p20, true), "", true)
		same = same and int(p20.generation) + 1 == int(p19.generation)
	_check(same, "a fresh P20 run is P19 with No Ambition, one decision fewer")
	var all: Variant = _decided(_open(1, D.open_gates()), "normal")
	var twin: Variant = P19S.open_p19(0, 1, Legacy.empty_ranks(), Prog.empty_ranks(), A.all_tier_one())
	twin = P19M.select(twin, P19M.decline_event(P19M.ambition_token(twin))).get_state()
	for month in 12:
		all = _claim(all, M)
		twin = _claim(twin, P19M)
		if all.is_finished() or twin.is_finished():
			break
		all = M.resolve(all, Guild.suggested_plan(all).freeze()).get_state()
		twin = P19M.resolve(twin, Guild.suggested_plan(twin).freeze()).get_state()
	_eq(JSON.stringify(_norm(all, true), "", true), JSON.stringify(_norm(twin, true), "", true), "Normal chosen with Hard open is P19 too")


# --- The copied Seal -----------------------------------------------------------------------------------

## P20Month._seal and _simulate at "normal" are P19's byte for byte (state
## text, outcome and record) on a long Normal run, crises included.
func _test_copied_seal() -> void:
	var slot: Variant = _decided(_open(3, AMBITIONS_ONLY), "normal")
	var same := true
	var crises := 0
	var months := 0
	for month in 72:
		slot = _claim(slot, M)
		if slot.is_finished():
			break
		var frozen: Variant = Guild.suggested_plan(slot).freeze()
		var errors: Array[String] = []
		var mine := M._simulate(slot, frozen, "normal", errors)
		var theirs := P19M.simulate(slot, frozen, errors)
		same = same and JSON.stringify(mine, "", true) == JSON.stringify(theirs, "", true)
		var a: Variant = M._seal(slot, frozen, "normal")
		var b: Variant = M.resolve(slot, frozen)
		if not a.is_ok() or not b.is_ok():
			_check(false, "copied Seal: %s %s" % [a.get_errors(), b.get_errors()])
			return
		same = same and a.get_state().to_text() == b.get_state().to_text()
		same = same and JSON.stringify(a.get_outcome(), "", true) == JSON.stringify(b.get_outcome(), "", true)
		slot = b.get_state()
		crises += (slot.crises as Array).size()
		months += 1
	print("test_p20_rules: copied seal months=%d crisis_months=%d" % [months, crises])
	_check(same, "the copied Seal at Normal is P19's for %d months" % months)


# --- Hard ------------------------------------------------------------------------------------------------

func _p(index: int) -> int:
	return maxi(0, index - (1250 * 12 + 2))


func _hard_p(index: int) -> int:
	return _p(index) + _p(index) / 4


func _test_hard_run() -> void:
	var slot: Variant = _decided(_open(1, D.open_gates()), "hard")
	var twin: Variant = _decided(_open(1, D.open_gates()), "normal")
	var rows_ok := true
	var crisis_ok := true
	var politics_ok := true
	var streams_ok := true
	var score_ok := true
	var effect_ok := true
	var spawned := 0
	var extras := 0
	var months := 0
	for month in 96:
		slot = _claim(slot, M)
		if slot.is_finished():
			break
		var before: Variant = slot
		var frozen: Variant = Guild.suggested_plan(before).freeze()
		var step: Variant = M.resolve(before, frozen)
		if not step.is_ok():
			_check(false, "Hard Seal: %s" % [step.get_errors()])
			return
		var state: Variant = step.get_state()
		var outcome: Dictionary = step.get_outcome()
		var index: int = before.month_index()
		var row: Dictionary = state.chronicle.back()
		rows_ok = rows_ok and int(row["pressure"]) == _hard_p(index) and int(state.crisis["pressure_next"]) == _hard_p(index + 1)
		var world := _hard_p(index + 1)
		var season := Climate.season_kind(Climate.season_index(index + 1))
		for entry in state.crisis["generation"]:
			if entry["reason"] == Crises.REASON_OPEN:
				crisis_ok = crisis_ok and int(entry["chance_bp"]) == Crises.chance_bp(entry["kind"], world, season, int(entry["vulnerability_pct"]))
			if entry["spawned"]:
				spawned += 1
				var span := Crises.duration_range(entry["kind"], world)
				crisis_ok = crisis_ok and entry["severity"] == Crises.severity_for(world, int(entry["severity_roll"])) \
					and int(entry["duration"]) >= int(span[0]) and int(entry["duration"]) <= int(span[1])
		for c in state.crises:
			effect_ok = effect_ok and PR.crisis_effect_pct("hard", c) == Crises.effect_pct(c["kind"], c["severity"], _hard_p(int(c["started"])))
		# The political month: P15's projection, then the Hard rule inline.
		var projected := PoliticsRules.project_politics(before.political, outcome["record"], state.policy_record)
		var ub: int = projected["unrest_before"]
		var ua: int = projected["unrest_after"]
		var rise := maxi(0, ua - ub)
		var hu := mini(100, ua + (rise * 15 + 50) / 100) if rise > 0 else ua
		if int(projected["target"]) < 80:
			hu = mini(hu, maxi(ua, 79))
		var loss := maxi(0, int(projected["legitimacy_before"]) + int(projected["legitimacy_gain"]) - int(projected["legitimacy_after"]))
		var hl := maxi(0, int(projected["legitimacy_after"]) - ((loss * 15 + 50) / 100 if loss > 0 else 0))
		var politics: Dictionary = state.politics
		politics_ok = politics_ok and int(politics["unrest_after"]) == hu and int(politics["legitimacy_after"]) == hl \
			and int(politics["risk_bp"]) == Politics.risk_bp(hu, hl) and int(politics["risk_bp"]) <= Politics.RISK_CAP_BP \
			and bool(politics["overthrown"]) == (int(politics["roll"]) < int(politics["risk_bp"]))
		politics_ok = politics_ok and int(outcome["difficulty"]["unrest_extra"]) == hu - ua
		if hu != ua or hl != int(projected["legitimacy_after"]):
			extras += 1
		streams_ok = streams_ok and state.rng.get_draw_count() == before.rng.get_draw_count() + 1 \
			and state.events.get_draw_count() == before.events.get_draw_count() + Crises.GENERATION_CALLS
		score_ok = score_ok and state.final_score() == int(state.total) * 3 / 2 and int(outcome["difficulty"]["final_score"]) == state.final_score()
		score_ok = score_ok and int(outcome["difficulty"]["score_bp"]) == 15000 and int(outcome["difficulty"]["effective"]) == _hard_p(index)
		slot = state
		months += 1
	for month in 6:
		twin = _claim(twin, M)
		if twin.is_finished():
			break
		twin = M.resolve(twin, Guild.suggested_plan(twin).freeze()).get_state()
	print("test_p20_rules: hard run months=%d spawned=%d political_extras=%d total=%d final=%d status=%s" % [months, spawned, extras, slot.total,
		slot.final_score(), slot.status])
	_check(months >= 12, "the Hard run plays at least a year")
	_check(rows_ok, "every Hard row and crisis record holds the effective pressure")
	_check(crisis_ok, "Hard crisis chance, severity and duration at the effective pressure")
	_check(effect_ok, "Hard crisis effects fixed at the effective start pressure")
	_check(politics_ok, "the Hard political month is P15's plus the Hard rule, one roll")
	_check(streams_ok, "Hard draws exactly as many numbers as Normal")
	_check(score_ok, "the Hard score is floor(total x 1.5)")
	_check(slot.validate().is_empty(), "the Hard slot stays valid")
	if twin.chronicle.size() >= 5 and slot.chronicle.size() >= 5:
		_eq([int(twin.chronicle[4]["pressure"]), int(slot.chronicle[4]["pressure"])], [4, 5], "month 5: Normal 4, Hard 5")


## Unrest 100 and Legitimacy 0 every month on Hard: the risk never passes
## 50 %, no month is a certain loss, and the overthrow comes from the roll.
func _test_forced_unrest() -> void:
	var slot: Variant = _decided(_open(2, D.open_gates()), "hard")
	var capped := true
	var ended := false
	for month in 40:
		slot = _claim(slot, M)
		var base: Variant = slot.duplicate_state()
		base.political = {"legitimacy": 0, "unrest": 100}
		var step: Variant = M.resolve(base, Guild.suggested_plan(base).freeze())
		if not step.is_ok():
			_check(false, "forced Seal: %s" % [step.get_errors()])
			return
		slot = step.get_state()
		capped = capped and int(slot.politics["risk_bp"]) <= Politics.RISK_CAP_BP
		if slot.is_finished():
			ended = true
			capped = capped and int(slot.politics["roll"]) < int(slot.politics["risk_bp"])
			break
	_check(capped, "Hard risk at most 50 %, an overthrow only below the roll")
	_check(ended, "a forced Hard run ends by overthrow")
	if ended:
		var record := Book.record_of_p20(slot)
		_eq([record["difficulty"], record["base_score"], record["score"]], ["hard", slot.total, slot.total * 3 / 2], "the Hard record")
		_check(Book.P20Codec.p20_record_errors(record).is_empty(), "a valid Hard record")
		var award := Book.p20_award_of(record)
		_eq(award["lp"], Legacy.award_lp(slot.total * 3 / 2), "Hard LP from the final score (no Ambition)")


# --- Tampering ---------------------------------------------------------------------------------------------

func _test_tamper() -> void:
	var slot: Variant = _decided(_open(1, D.open_gates()), "hard", "thriving", 1)
	for month in 8:
		slot = _claim(slot, M)
		slot = M.resolve(slot, Guild.suggested_plan(slot).freeze()).get_state()
	_check(slot.validate().is_empty() and slot.sealed_months() == 8, "eight Hard months")
	var as_normal: Variant = slot.duplicate_state()
	as_normal.difficulty["level"] = "normal"
	_check(not as_normal.validate().is_empty(), "a Hard history relabelled Normal is refused")
	var unlocked: Variant = slot.duplicate_state()
	unlocked.difficulty["unlocked"]["hard"] = false
	_check(not unlocked.validate().is_empty(), "Hard without its founding gate is refused")
	var pending: Variant = slot.duplicate_state()
	pending.difficulty["level"] = "pending"
	_check(not pending.validate().is_empty(), "a pending difficulty after Seals is refused")
	var no_amb: Variant = slot.duplicate_state()
	no_amb.difficulty["unlocked"] = D.closed_gates()
	_check(not no_amb.validate().is_empty(), "a Hard run without its founding gates is refused")
	var chosen: Variant = _decided(_open(1, AMBITIONS_ONLY), "normal", "thriving", 1)
	_check(chosen.validate().is_empty(), "an Ambition chosen with the Ambitions open")
	var ungated: Variant = chosen.duplicate_state()
	ungated.difficulty["unlocked"] = D.closed_gates()
	_check(not ungated.validate().is_empty(), "a chosen Ambition without its founding gate is refused")
	var row: Variant = slot.duplicate_state()
	row.chronicle[row.chronicle.size() - 1]["pressure"] = 0
	_check(not row.validate().is_empty(), "a row with another pressure is refused")
	var rec: Variant = slot.duplicate_state()
	rec.crisis["pressure_next"] = int(rec.crisis["pressure_next"]) + 1
	_check(not rec.validate().is_empty(), "a crisis record with another pressure is refused")
	var normal: Variant = _decided(_open(1, AMBITIONS_ONLY), "normal")
	for month in 8:
		normal = _claim(normal, M)
		normal = M.resolve(normal, Guild.suggested_plan(normal).freeze()).get_state()
	var as_hard: Variant = normal.duplicate_state()
	as_hard.difficulty["level"] = "hard"
	_check(not as_hard.validate().is_empty(), "Hard in a run founded with Hard locked is refused")
	var gated: Variant = normal.duplicate_state()
	gated.difficulty["unlocked"]["hard"] = true
	_check(not gated.validate().is_empty(), "a Normal run that never chose cannot claim Hard was open (generations)")


# --- Genuine Tier I --------------------------------------------------------------------------------------------

## Run 1 with Thriving population I (P19's calibration sentinel route) on a
## P20 slot with the Ambitions open: secured on the same month as P19, and
## its record opens Hard.
func _test_genuine_tier_one() -> void:
	var slot: Variant = _decided(_open(1, AMBITIONS_ONLY), "normal", "thriving", 1)
	var twin: Variant = P19S.open_p19(0, 1, Legacy.empty_ranks(), Prog.empty_ranks(), A.all_tier_one())
	twin = P19M.select(twin, P19M.choose_ambition_event(P19M.ambition_token(twin), "thriving", 1)).get_state()
	for month in 40:
		slot = _claim(slot, M)
		twin = _claim(twin, P19M)
		if int(slot.ambition_progress()["complete_month"]) > 0 or slot.is_finished():
			break
		slot = M.resolve(slot, Guild.suggested_plan(slot).freeze()).get_state()
		twin = P19M.resolve(twin, Guild.suggested_plan(twin).freeze()).get_state()
	var done := int(slot.ambition_progress()["complete_month"])
	_eq(done, int(twin.ambition_progress()["complete_month"]), "secured on P19's month")
	_check(done > 0, "Thriving population I secured on the genuine route (sentinel)")
	for month in 40:
		if slot.is_finished():
			break
		slot = _claim(slot, M)
		var base: Variant = slot.duplicate_state()
		base.political = {"legitimacy": 0, "unrest": 100}
		slot = M.resolve(base, Guild.suggested_plan(base).freeze()).get_state()
	_check(slot.is_finished(), "then overthrown")
	var record := Book.record_of_p20(slot)
	_eq([record.get("difficulty"), record.get("ambition"), record.get("ambition_complete"), record.get("score")], ["normal", "thriving", done > 0, slot.total],
		"the Normal record keeps the completed Ambition and the exact score")
	var after := D.achievements_after({"ambitions": true, "ambitions_by": 1, "hard": false, "hard_by": 0}, 2, Legacy.award_lp(record["score"]),
		A.award_fields(record)["ambition"])
	_eq(after["hard"], done > 0, "a completed Tier I opens Hard")
