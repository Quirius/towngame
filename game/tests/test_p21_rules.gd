extends SceneTree
## P21 slot and resolver, headless and in memory (domain/p21_state.gd,
## domain/p21_month.gd):
##   the opening (P20's but for the identity, the card rules and the empty
##   Church);
##   paired parity with P20 for runs that never found a Church, Normal and
##   Hard: with the same card choices the economy, politics, crises, streams,
##   score and Chronicle are P20's every month, and an offer differs only
##   where a Church card is eligible;
##   a genuine Church run (its serial found by a pure card-level search of
##   the seeded hands, then played through the real resolver with the same
##   choices): every Seal's Church month, the forecast equal to the Seal, the
##   one political roll, the Lord's treasury, the subsidy commit (stale,
##   unaffordable and late requests refused; plans made before it stale), and
##   Open Control with its transition and irreversibility when the seeded
##   hands reach it before the town falls;
##   tampering refused. Writes nothing.
const S := preload("res://domain/p21_state.gd")
const M := preload("res://domain/p21_month.gd")
const K := preload("res://domain/p21_cards.gd")
const C := preload("res://domain/p21_church.gd")
const P20S := preload("res://domain/p20_state.gd")
const P20M := preload("res://domain/p20_month.gd")
const P18 := preload("res://domain/p18_cards.gd")
const P18M := preload("res://domain/p18_month.gd")
const D := preload("res://domain/p20_difficulty.gd")
const A := preload("res://domain/p19_ambitions.gd")
const Politics := preload("res://domain/p7_politics.gd")
const PoliticsRules := preload("res://domain/p15_politics.gd")
const Policy := preload("res://domain/p9_policy.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const Prog := preload("res://domain/p18_progression.gd")
const Geo := preload("res://domain/p16_geography.gd")
const Guild := preload("res://app/p18_guild_fixture.gd")

const PREFERRED := ["cottages", "farm", "granary", "market", "logging_camp"]
const CHURCH_ORDER := ["open_control", "church", "chapter_house", "almshouse", "cottages", "farm", "granary", "market", "logging_camp"]
const SEARCH_SERIALS := 200
const SEARCH_INDEX_MAX := 12
const CONTROL_MIN := 120

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_test_openings()
	_test_parity(1, D.closed_gates(), "normal", 60)
	_test_parity(5, D.closed_gates(), "normal", 60)
	_test_parity(2, D.open_gates(), "hard", 48)
	_test_church_run()
	_test_refusals()
	print("test_p21_rules: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + label)


func _eq(actual: Variant, expected: Variant, label: String) -> void:
	_check(JSON.stringify(actual, "", true) == JSON.stringify(expected, "", true), "%s (expected %s, got %s)" % [label, expected, actual])


func _j(value: Variant) -> String:
	return JSON.stringify(value, "", true)


func _open(serial: int, gates: Dictionary) -> Variant:
	return S.open_p21(0, serial, Legacy.empty_ranks(), Prog.empty_ranks(), A.all_tier_one(), gates)


func _open20(serial: int, gates: Dictionary) -> Variant:
	return P20S.open_p20(0, serial, Legacy.empty_ranks(), Prog.empty_ranks(), A.all_tier_one(), gates)


## The founding decisions of slot (month: M or P20M).
func _decided(slot: Variant, month: Variant, level: String) -> Variant:
	if slot.difficulty_pending():
		slot = month.select_difficulty(slot, month.difficulty_event(month.difficulty_token(slot), level)).get_state()
	if slot.ambition_pending():
		slot = month.select_ambition(slot, month.decline_event(month.ambition_token(slot))).get_state()
	return slot


## The P20-comparable part of a slot: no identity, no Church, no card block.
func _norm(slot: Variant) -> Dictionary:
	var errors: Array[String] = []
	var d: Dictionary = slot.to_dict_checked(errors)
	for key in ["format", "schema_version", "run_id", "church", "cards"]:
		d.erase(key)
	(d["town"] as Dictionary).erase("run_id")
	return d


func _pick(hand: Array) -> String:
	for id in PREFERRED:
		if hand.has(id):
			return id
	return str(hand[0])


## The Church chooser on a card block: ["reroll"] or ["choose", id]. A pure
## function of the block, so the card-level search and the real run make the
## same decisions on the same seeded hands.
func _decide(block: Dictionary) -> Array:
	var offer := P18.pending(block)
	var hand: Array = (offer["hands"] as Array).back()
	var claims := K.claims_of(block["history"])
	if int(claims["church"]) == 1 and int(claims["open_control"]) == 0 and int(offer["threshold"]) >= CONTROL_MIN and not hand.has("open_control") \
			and int(block["ledger"]["rerolls"]) > 0 and (offer["hands"] as Array).size() < P18.HANDS_MAX:
		return ["reroll"]
	for id in CHURCH_ORDER:
		if hand.has(id):
			return ["choose", id]
	return ["choose", str(hand[0])]


# --- Opening -----------------------------------------------------------------------------------

func _test_openings() -> void:
	for gates in [D.closed_gates(), {"ambitions": true, "hard": false}, D.open_gates()]:
		var mine: Variant = _open(3, gates)
		var theirs: Variant = _open20(3, gates)
		_check(mine != null and mine.validate().is_empty(), "a valid P21 opening")
		if mine == null or theirs == null:
			return
		_eq(_j(_norm(mine)), _j(_norm(theirs)), "the P21 opening is P20's (region, hand, decisions pending)")
		_eq(mine.cards["offer"], theirs.cards["offer"], "the same opening hand")
		_eq([mine.cards["rules"], mine.church], [K.RULES_ID, C.empty_block()], "the P21 card rules and no Church")
		var errors: Array[String] = []
		var d: Dictionary = mine.to_dict_checked(errors)
		_eq([d["format"], d["run_id"]], ["towngame.p21_slot", "p21-normal"], "own format and run id")
		var back := S.decode_p21(d, errors)
		_check(back != null and back.to_text() == mine.to_text(), "strict round trip")
		_check(P20S.decode_p20(d, errors) == null, "a P21 slot is not a P20 slot")
		var p20d: Dictionary = theirs.to_dict_checked(errors)
		_check(S.decode_p21(p20d, errors) == null, "a P20 slot is not a P21 slot")
		var rebuilt: Variant = M.rebuild_unsealed(mine)
		_check(rebuilt != null and rebuilt.to_text() == mine.to_text(), "the opening rebuilds")
	var none: Variant = _open(3, D.closed_gates())
	_eq(M.church_token(none), {}, "no subsidy without a Church")
	_check(not M.set_subsidy(none, M.subsidy_event({"generation": none.generation}, 3)).is_ok(), "the subsidy is refused before a founding")


# --- Paired parity with P20 --------------------------------------------------------------------

## P21 and P20 in lockstep with the same P18 card choices: everything but the
## card block equal every month; hands may differ only at a milestone where a
## Church card is eligible.
func _test_parity(serial: int, gates: Dictionary, level: String, months: int) -> void:
	var mine: Variant = _decided(_open(serial, gates), M, level)
	var theirs: Variant = _decided(_open20(serial, gates), P20M, level)
	var same := true
	var hands_ok := true
	var differ := 0
	var sealed := 0
	var region := Geo.region_for_run(serial)
	for month in months:
		var guard := 0
		while not M.offer_view(mine).is_empty() and guard < 12:
			guard += 1
			var a: Dictionary = P18.pending(mine.cards)
			var b: Dictionary = P18.pending(theirs.cards)
			if b.is_empty() or int(a["threshold"]) != int(b["threshold"]):
				_check(false, "run %d: the same milestone is offered in both" % serial)
				return
			var ha: Array = (a["hands"] as Array).back()
			var hb: Array = (b["hands"] as Array).back()
			if _j(ha) != _j(hb):
				differ += 1
				var claims := K.claims_of(mine.cards["history"])
				hands_ok = hands_ok and int(a["threshold"]) >= K.CHURCH_GATE \
					and K.pool_share_bp("church", "common", mine.cards["ledger"], int(a["threshold"]), claims, region) > 0
			# The same card in both: one both hands hold (slot 1, the basic
			# card, is drawn first from the same stream and pool, so there is
			# always one).
			var shared := []
			for id in ha:
				if hb.has(id):
					shared.append(id)
			if shared.is_empty():
				_check(false, "run %d: the hands share their basic card at milestone %d" % [serial, a["threshold"]])
				return
			var pick := _pick(shared)
			var sa: Variant = M.choose(mine, M.offer_token(mine), pick)
			var sb: Variant = P20M.choose(theirs, P20M.offer_token(theirs), pick)
			if not sa.is_ok() or not sb.is_ok():
				_check(false, "parity card: %s %s" % [sa.get_errors(), sb.get_errors()])
				return
			mine = sa.get_state()
			theirs = sb.get_state()
		if mine.is_finished() or theirs.is_finished():
			same = same and mine.is_finished() == theirs.is_finished()
			break
		var plan_a: Variant = Guild.suggested_plan(mine)
		var plan_b: Variant = Guild.suggested_plan(theirs)
		same = same and _j(plan_a.get_values()) == _j(plan_b.get_values())
		var ra: Variant = M.resolve(mine, plan_a.freeze())
		var rb: Variant = P20M.resolve(theirs, plan_b.freeze())
		if not ra.is_ok() or not rb.is_ok():
			_check(false, "parity Seals: %s %s" % [ra.get_errors(), rb.get_errors()])
			return
		var oa: Dictionary = ra.get_outcome()
		var ob: Dictionary = rb.get_outcome()
		for key in ["record", "score", "difficulty", "ambition"]:
			same = same and _j(oa[key]) == _j(ob[key])
		same = same and _j(oa["church"]) == _j({})
		mine = ra.get_state()
		theirs = rb.get_state()
		same = same and _j(_norm(mine)) == _j(_norm(theirs))
		same = same and _j(mine.cards["ledger"]) == _j(theirs.cards["ledger"]) and int(mine.cards["peak"]) == int(theirs.cards["peak"])
		same = same and mine.rng.get_draw_count() == theirs.rng.get_draw_count() and mine.events.get_draw_count() == theirs.events.get_draw_count()
		same = same and mine.final_score() == theirs.final_score()
		sealed += 1
	print("test_p21_rules: parity run %d %s months=%d differing_hands=%d" % [serial, level, sealed, differ])
	_check(same, "run %d (%s): without a Church the run is P20's every month (%d months)" % [serial, level, sealed])
	_check(hands_ok, "run %d: a hand differs only where a Church card is eligible (%d hands)" % [serial, differ])


# --- A genuine Church run ----------------------------------------------------------------------

## The seeded hands of run serial with the Church chooser, milestone by
## milestone (the economy never enters a draw): {founded, control (offer
## index, -1 when not met)}.
func _search(serial: int) -> Dictionary:
	var region := Geo.region_for_run(serial)
	var block := K.open_block(serial, region, Prog.empty_ranks(), S.opening_population())
	var errors: Array[String] = []
	var month := 1
	var founded := -1
	while (block["history"] as Array).size() < SEARCH_INDEX_MAX:
		if P18.pending(block).is_empty():
			month += 1
			block = K.after_month(block, serial, region, int(block["next_threshold"]), month)
			if block.is_empty():
				return {}
			continue
		var d := _decide(block)
		if d[0] == "reroll":
			block = K.reroll(block, serial, region, errors)
		else:
			var index: int = (block["history"] as Array).size()
			var chosen := K.choose(block, serial, region, str(d[1]), month, errors)
			if chosen.is_empty():
				return {}
			block = chosen["block"]
			if d[1] == "church":
				founded = index
			if d[1] == "open_control":
				return {"control": index, "founded": founded}
		if block.is_empty():
			return {}
	return {"control": -1, "founded": founded}


func _claim_church(slot: Variant) -> Variant:
	var guard := 0
	while not M.offer_view(slot).is_empty() and guard < 20:
		guard += 1
		var d := _decide(slot.cards)
		var step: Variant = M.reroll(slot, M.offer_token(slot)) if d[0] == "reroll" else M.choose(slot, M.offer_token(slot), str(d[1]))
		if not step.is_ok():
			_check(false, "a Church run card: %s" % [step.get_errors()])
			return slot
		slot = step.get_state()
	return slot


func _test_church_run() -> void:
	var serial := 0
	var founded_any := 0
	for s in range(1, SEARCH_SERIALS + 1):
		var found := _search(s)
		if found.is_empty():
			_check(false, "the card-level search of run %d" % s)
			return
		if founded_any == 0 and int(found["founded"]) >= 0:
			founded_any = s
		if int(found["control"]) >= 0:
			serial = s
			print("test_p21_rules: card-level search run=%d founded_offer=%d control_offer=%d" % [s, found["founded"], found["control"]])
			break
	if serial == 0:
		print("test_p21_rules: no Open Control within %d offers of runs 1-%d (rare by design); Church run %d" % [SEARCH_INDEX_MAX, SEARCH_SERIALS, founded_any])
		serial = founded_any
	_check(serial > 0, "a seeded run founds a Church")
	if serial == 0:
		return
	var slot: Variant = _open(serial, D.closed_gates())
	var seals := 0
	var church_months := 0
	var forecast_ok := true
	var roll_ok := true
	var treasury_ok := true
	var politics_ok := true
	var report_ok := true
	var subsidy_tested := false
	var controlled_at := 0
	var transition_seen := 0
	var after_control_ok := true
	var tampered := false
	for month in 120:
		slot = _claim_church(slot)
		if slot.is_finished():
			break
		if slot.church_controlled() and controlled_at == 0:
			controlled_at = slot.town.month
			_eq([slot.church["status"], slot.church["transition"]], ["controlled", C.TRANSITION_MONTHS], "Open Control: controlled, the transition ahead")
			_check(not K.blocker("open_control", slot.cards["ledger"], 400, slot.church_claims()).is_empty(), "Open Control can never be offered again")
		if slot.church_founded() and not subsidy_tested and slot.sealed_months() > 0 and int(slot.town.stocks["coin"]) >= 2:
			subsidy_tested = true
			_test_subsidy(slot)
			var token := M.church_token(slot)
			var changed: Variant = M.set_subsidy(slot, M.subsidy_event(token, 2))
			if changed.is_ok():
				slot = changed.get_state()
		if slot.church_founded() and not tampered and slot.sealed_months() > 0 and not C.last_of(slot.church).is_empty():
			tampered = true
			_test_tamper(slot)
		var frozen: Variant = Guild.suggested_plan(slot).freeze()
		var stances: Dictionary = P18M.split(frozen)[1]
		var policy := Policy.transition(slot.policy, slot.eligible, slot.memory, stances, slot.month_index())
		var forecast: Variant = M.project(slot, frozen)
		var predicted := M.politics_of(slot, forecast.get_record(), policy) if forecast.is_ok() else {}
		var expected_rng: Variant = slot.rng.duplicate_rng()
		expected_rng.next_int_range(0, Politics.ROLL_MAX)
		var step: Variant = M.resolve(slot, frozen)
		if not step.is_ok():
			_check(false, "a Church run Seal: %s" % [step.get_errors()])
			return
		var outcome: Dictionary = step.get_outcome()
		var state: Variant = step.get_state()
		var record: Dictionary = outcome["record"]
		var month_now: Dictionary = (state.politics as Dictionary).duplicate()
		month_now.erase("roll")
		month_now.erase("overthrown")
		var month_then: Dictionary = (predicted.get("month", {}) as Dictionary).duplicate()
		month_then.erase("roll")
		month_then.erase("overthrown")
		forecast_ok = forecast_ok and not predicted.is_empty() and _j(month_now) == _j(month_then) and _j(predicted["church"]) == _j(outcome["church"]) \
			and _j(forecast.get_record()) == _j(record)
		roll_ok = roll_ok and state.rng.equals(expected_rng)
		var report: Dictionary = outcome["church"]
		var hardened: Dictionary = D.politics_of(slot.applied_level(), PoliticsRules.project_politics(slot.political, record, policy))["month"]
		if slot.church_founded():
			church_months += 1
			report_ok = report_ok and not report.is_empty() and C.report_errors(report).is_empty() and int(report["opening"]) == int(slot.church["treasury"])
			var coin_after := int(state.town.stocks["coin"])
			treasury_ok = treasury_ok and coin_after == int(record["treasury"]["closing"]) - int(report["subsidy"]) \
				and (int(report["subsidy"]) == 0 or coin_after >= 0)
			politics_ok = politics_ok and int(state.politics["unrest_after"]) <= int(hardened["unrest_after"]) \
				and int(state.politics["unrest_after"]) >= mini(int(hardened["unrest_before"]), int(hardened["unrest_after"])) \
				and int(state.politics["risk_bp"]) == Politics.risk_bp(int(state.politics["unrest_after"]), int(state.politics["legitimacy_after"]))
			if int(report["transition_legitimacy"]) > 0:
				transition_seen += 1
		else:
			report_ok = report_ok and report.is_empty()
			politics_ok = politics_ok and _j(month_now) == _j(_without_roll(hardened))
			treasury_ok = treasury_ok and int(state.town.stocks["coin"]) == int(record["treasury"]["closing"])
		if controlled_at > 0:
			after_control_ok = after_control_ok and state.church_controlled()
			for o in state.cards["offer"]:
				for h in o["hands"]:
					after_control_ok = after_control_ok and not (h as Array).has("open_control")
		slot = state
		seals += 1
		if controlled_at > 0 and int(slot.town.month) > controlled_at + 4:
			break
	print("test_p21_rules: church run %d seals=%d church_months=%d controlled_at=%d transition_months=%d status=%s credibility=%d treasury=%d" % [
		serial, seals, church_months, controlled_at, transition_seen, slot.church["status"], slot.church["credibility"], slot.church["treasury"]])
	_check(church_months > 0, "the run seals months with its Church")
	_check(forecast_ok, "the forecast political month and Church month equal the Seal's every month")
	_check(roll_ok, "exactly one political roll per Seal")
	_check(report_ok, "every Church month is a valid report from the Church's own treasury")
	_check(treasury_ok, "the Lord's treasury is the closing less the subsidy paid, never in debt")
	_check(politics_ok, "the Church never raises Unrest; the risk is P7's of the result; no Church, no change")
	_check(subsidy_tested, "the subsidy commit was exercised")
	if controlled_at > 0:
		_check(after_control_ok, "Open Control is irreversible and never offered again")
		_check(transition_seen == C.TRANSITION_MONTHS or slot.is_finished(), "the transition lasts %d months" % C.TRANSITION_MONTHS)
	else:
		print("test_p21_rules: Open Control not reached through the real resolver in run %d (conditional checks skipped)" % serial)


func _without_roll(month: Dictionary) -> Dictionary:
	var out := month.duplicate()
	out.erase("roll")
	out.erase("overthrown")
	return out


## The subsidy commit on a slot with a Church and coin.
func _test_subsidy(slot: Variant) -> void:
	var token := M.church_token(slot)
	_eq(token, {"generation": slot.generation}, "the subsidy token is the slot generation")
	_check(not M.set_subsidy(slot, M.subsidy_event({"generation": slot.generation + 1}, 2)).is_ok(), "a stale subsidy change is refused")
	_check(not M.set_subsidy(slot, M.subsidy_event(token, C.SUBSIDY_MAX + 1)).is_ok(), "above the bound is refused")
	_check(not M.set_subsidy(slot, M.subsidy_event(token, int(slot.church["subsidy"]))).is_ok(), "no unchanged commit")
	var coin := int(slot.town.stocks["coin"])
	if coin < C.SUBSIDY_MAX:
		_check(not M.set_subsidy(slot, M.subsidy_event(token, coin + 1)).is_ok(), "an unaffordable subsidy is refused")
	var old_plan: Variant = Guild.suggested_plan(slot).freeze()
	var step: Variant = M.set_subsidy(slot, M.subsidy_event(token, 2))
	_check(step.is_ok(), "a subsidy of 2: %s" % [step.get_errors()])
	if not step.is_ok():
		return
	var after: Variant = step.get_state()
	_eq([after.generation, after.town.generation, after.church_commits(), after.church["subsidy"]],
		[slot.generation + 1, slot.town.generation + 1, slot.church_commits() + 1, 2], "one generation, the standing subsidy")
	_eq([after.rng.get_draw_count(), after.events.get_draw_count(), after.town.stocks["coin"]], [slot.rng.get_draw_count(), slot.events.get_draw_count(),
		slot.town.stocks["coin"]], "no draw and no coin moves at the commit")
	_check(not M.resolve(after, old_plan).is_ok(), "a plan frozen before the commit is stale")
	_check(not M.set_subsidy(after, M.subsidy_event(token, 3)).is_ok(), "the old token is spent")
	_check(after.validate().is_empty(), "the slot after the commit is valid")


## Forged Church states are refused by the slot itself.
func _test_tamper(slot: Variant) -> void:
	_check(slot.validate().is_empty(), "the genuine Church slot")
	for case_name in ["treasury", "status", "credibility", "founded", "lord coin", "almshouse", "commits", "last month"]:
		var forged: Variant = slot.duplicate_state()
		var church: Dictionary = forged.church
		match case_name:
			"treasury":
				church["treasury"] = int(church["treasury"]) + 5
				church["totals"]["tithes"] = int(church["totals"]["tithes"]) + 5
			"status":
				church["status"] = "controlled" if str(church["status"]) == "independent" else "independent"
			"credibility":
				church["credibility"] = int(church["credibility"]) + (3 if int(church["credibility"]) < 90 else -3)
			"founded":
				church["founded"] = int(church["founded"]) + 1
			"lord coin":
				forged.town.stocks["coin"] = int(forged.town.stocks["coin"]) + 3
			"almshouse":
				church["almshouse"] = not bool(church["almshouse"])
			"commits":
				church["commits"] = int(church["commits"]) + 1
			"last month":
				church["last"][0]["month"] = int(church["last"][0]["month"]) - 1
		_check(not forged.validate().is_empty(), "a forged Church slot (%s) is refused" % case_name)
	_check(M.rebuild_unsealed(slot) == null, "a sealed slot is not rebuilt from its opening")


# --- Refusals -----------------------------------------------------------------------------------

func _test_refusals() -> void:
	var pending: Variant = _open(4, D.open_gates())
	_check(not M.resolve(pending, Guild.suggested_plan(pending).freeze()).is_ok(), "no Seal while the difficulty is pending")
	var offer := M.offer_view(pending)
	_check(not M.choose(pending, offer["token"], str(offer["cards"][0]["id"])).is_ok(), "no card while the difficulty is pending")
	_eq(M.church_token(pending), {}, "no Church token while the founding is open")
	var hard: Variant = _decided(pending, M, "hard")
	_check(hard.validate().is_empty() and hard.is_hard(), "Hard chosen through P20's decision on a P21 slot")
	var fresh: Variant = _open(4, D.closed_gates())
	var view := M.offer_view(fresh)
	_check(not M.choose(fresh, view["token"], "church").is_ok(), "the Church is not in the opening hand (below 80)")
	_check(not M.choose(fresh, view["token"], "open_control").is_ok(), "no Open Control at the opening")
