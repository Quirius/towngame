extends RefCounted
## In-memory P21 replay diagnostic candidate (docs/P21_CHURCH.md, Stage C1; no
## controller, no storage, no user data, no profile reward), played twice.
## Every slot is a real P21 (or P20) slot advanced only by the real resolvers;
## no hand is injected, no roll is chosen and no defeat is forced:
##   closed     a fresh profile's P21 Normal run CLOSED_SERIAL (both gates
##              closed) next to P20 run CLOSED_SERIAL closed, the Guild
##              warm-up preference over the cards both hands hold and the
##              suggested plan, to the natural end or RUN_CAP Seals: a hand
##              may differ only where a Church card is eligible; the month
##              record, score, milestones, streams and state (but the
##              identity, the card rules and the empty Church) are P20's; the
##              end record is P20's and round-trips the P21 records codec;
##   church     the Stage A genuine run CHURCH_SERIAL (test_p21_rules.gd: its
##              reroll chooser, subsidy 2, the suggested plan), fresh and
##              closed: the Church founded, the subsidy commit (stale, out of
##              range and unaffordable requests refused; a plan frozen before
##              it stale), every Seal checked, Open Control when the seeded
##              hands meet it (controlled, credibility -20, the two transition
##              Seals, never offered again, a second claim, forged
##              independence and a history without its entry refused), to the
##              natural end or RUN_CAP; its record, award and profile fold
##              through the P21 codecs;
##   hard       run HARD_SERIAL with both gates open, Hard, No Ambition, the
##              Church-first chooser (no rerolls), subsidy 4: the Hard
##              political month recomputed inline (P20 replay's rule) and the
##              Church on top of it;
##   patronage  the Holy Patronage path (P21PatronageFixture SERIAL/POLICY):
##              the packaged checkpoint equal to the slow deterministic
##              preparation (state, outcome and envelope bytes, and its cold
##              read through a fresh codec), then the guided route (the route's
##              cards, the suggested subsidy once affordable, the suggested
##              plan) with every generation encoded and play continued from
##              the decoded slot, until every practice objective is met, then
##              SECURED_MONTHS more Seals; it must agree with the fixture's own
##              simulate_route; no record, LP or reward exists.
## Every Seal (check_seal): the forecast record, political month and Church
## month equal to the Seal's; exactly one political roll (the duplicated
## stream's next number) and nine event draws; the Church-free political
## month (P15 projection, Hard inline); the risk P7's of the result, 0 below
## Unrest 80 and at most the 50 % cap; without a Church the month is that one;
## with a Church the month record equals the same slot's without its Church,
## the Church month recomputed from the documented formulas (tithe, subsidy,
## relief, support, Legitimacy, transition, credibility), the ledger and the
## Lord's coin. The digest of every line must match between the two replays
## and, once pinned after independent review, PINNED_SHA256 (empty:
## SELF-MATCH, never a self-made pin; Stage C2 pins it).
const S := preload("res://domain/p21_state.gd")
const M := preload("res://domain/p21_month.gd")
const K := preload("res://domain/p21_cards.gd")
const C := preload("res://domain/p21_church.gd")
const P20Slot := preload("res://domain/p20_state.gd")
const P20M := preload("res://domain/p20_month.gd")
const D := preload("res://domain/p20_difficulty.gd")
const A := preload("res://domain/p19_ambitions.gd")
const Cards := preload("res://domain/p18_cards.gd")
const Crises := preload("res://domain/p12_crises.gd")
const Politics := preload("res://domain/p7_politics.gd")
const PoliticsRules := preload("res://domain/p15_politics.gd")
const Tax := preload("res://domain/p12_policy.gd")
const Geo := preload("res://domain/p16_geography.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const Prog := preload("res://domain/p18_progression.gd")
const P3 := preload("res://domain/p3_rules.gd")
const Codec := preload("res://persistence/p21_generation_codec.gd")
const RecordsCodec := preload("res://persistence/p21_records_codec.gd")
const P20Records := preload("res://persistence/p20_records_codec.gd")
const ProfileCodec := preload("res://persistence/p21_profile_codec.gd")
const P20Profile := preload("res://persistence/p20_profile_codec.gd")
const P20Book := preload("res://app/p20_record_book.gd")
const Guild := preload("res://app/p18_guild_fixture.gd")
const F := preload("res://app/p21_patronage_fixture.gd")

const CLOSED_SERIAL := 1
## test_p21_rules.gd: the first run of its card-level search that meets Open
## Control, played there with this chooser and subsidy (restated so the
## diagnostic loads no test).
const CHURCH_SERIAL := 82
const CHURCH_SUBSIDY := 2
const HARD_SERIAL := 2
const HARD_SUBSIDY := 4
const CHURCH_ORDER := ["open_control", "church", "chapter_house", "almshouse", "cottages", "farm", "granary", "market", "logging_camp"]
const PREFERRED := ["cottages", "farm", "granary", "market", "logging_camp"]
const CONTROL_MIN := 120
const NO_CARD := "none"
const SECURED_MONTHS := 3
const ROUND_TRIP_EVERY := 6
const RUN_CAP := 144
const PINNED_SHA256 := "aceda98d6593c9fc25dce4e92fb494906747d0bb32104c02aad03b63bbdc869f"


static func _j(value: Variant) -> String:
	return JSON.stringify(value, "", true)


static func _without_roll(month: Dictionary) -> Dictionary:
	var out := month.duplicate(true)
	out.erase("roll")
	out.erase("overthrown")
	return out


static func _ids(view: Dictionary) -> Array:
	var out := []
	for face in view.get("cards", []):
		out.append(str(face["id"]))
	return out


## The slot decoded from its encoded generation (the cold reopen), or null
## with an error when the codec refuses it or the round trip differs.
static func _reopen(codec: Variant, state: Variant, outcome: Dictionary, label: String, errors: Array[String]) -> Variant:
	var problems: Array[String] = []
	var text: String = codec.encode(state, outcome, problems)
	if text.is_empty():
		errors.append("%s: encode failed: %s" % [label, problems[0] if not problems.is_empty() else "?"])
		return null
	var back: Variant = codec.decode(text)
	if not back.is_valid() or back.get_state().to_text() != state.to_text():
		errors.append("%s: the codec round trip differs" % label)
		return null
	return back.get_state()


## The state without the identity, the card rules id and the Church;
## reduced: the card block only as its choices, ledger and milestones.
static func _pending_draw_diff(main: Variant, follower: Variant) -> int:
	var a: Array = main.cards["offer"]
	var b: Array = follower.cards["offer"]
	if _j(a) == _j(b):
		return 0
	if a.size() != b.size() or a.size() != 1:
		return -1
	var x: Dictionary = a[0]
	var y: Dictionary = b[0]
	if _j([x["index"], x["month"], x["threshold"]]) != _j([y["index"], y["month"], y["threshold"]]):
		return -1
	var hx: Array = x["hands"]
	var hy: Array = y["hands"]
	if hx.size() != 1 or hy.size() != 1 or hx[0].is_empty() or hy[0].is_empty():
		return -1
	var claims := K.claims_of(main.cards["history"])
	var ledger: Dictionary = main.cards["ledger"]
	var threshold := int(x["threshold"])
	var eligible := false
	for id in K.CHURCH_IDS:
		eligible = eligible or K.blocker(id, ledger, threshold, claims).is_empty()
	if not eligible:
		return -1
	# Hands are catalogue-ordered, not draw-ordered. Reproduce both exact
	# seeded draws with only the Church pool switched on/off.
	var on := K.draw_hand(main.serial, int(x["index"]), 0, threshold, ledger, main.region(), main.cards["progression"], [], claims, true)
	var off := K.draw_hand(main.serial, int(x["index"]), 0, threshold, ledger, main.region(), main.cards["progression"], [], claims, false)
	return 1 if _j(hx[0]) == _j(on) and _j(hy[0]) == _j(off) else -1


static func _pair_norm(state: Variant, reduced: bool) -> String:
	var errors: Array[String] = []
	var d: Dictionary = state.to_dict_checked(errors)
	if d.is_empty():
		return "invalid"
	for key in ["format", "schema_version", "run_id", "church"]:
		d.erase(key)
	(d["town"] as Dictionary).erase("run_id")
	var cards: Dictionary = d["cards"]
	cards.erase("rules")
	if reduced:
		var chosen := []
		for e in cards["history"]:
			chosen.append([e["chosen"], e["month"], e["threshold"], e["target"]])
		d["cards"] = {"chosen": chosen, "ledger": cards["ledger"], "next_threshold": cards["next_threshold"], "peak": cards["peak"],
			"progression": cards["progression"], "queue": cards["queue"], "pending": (cards["offer"] as Array).size()}
	return _j(d)


# --- The month checks ------------------------------------------------------------------------

## The Church-free political month: P15's projection, then (Hard) the P20
## rule inline (+15 % of a rise, not past 79 from a safe target; -15 % of a
## loss), as the P20 replay recomputes it.
@warning_ignore("integer_division")
static func _church_free(level: String, projected: Dictionary) -> Dictionary:
	var out := _without_roll(projected)
	if level != D.HARD:
		return out
	var ua: int = int(projected["unrest_after"])
	var rise := maxi(0, ua - int(projected["unrest_before"]))
	var hu := mini(Politics.VALUE_MAX, ua + (rise * 15 + 50) / 100) if rise > 0 else ua
	if int(projected["target"]) < Politics.SAFE_BELOW:
		hu = mini(hu, maxi(ua, Politics.SAFE_BELOW - 1))
	var la: int = int(projected["legitimacy_after"])
	var loss := maxi(0, int(projected["legitimacy_before"]) + int(projected["legitimacy_gain"]) - la)
	var hl := maxi(0, la - ((loss * 15 + 50) / 100 if loss > 0 else 0))
	if hu != ua or hl != la:
		out["unrest_after"] = hu
		out["legitimacy_after"] = hl
		out["risk_bp"] = Politics.risk_bp(hu, hl)
	return out


## The Church month recomputed from the documented formulas
## (docs/P21_CHURCH.md "Tithe", "Subsidy", "Charity and politics",
## "Credibility") over the Church-free month shadow, with the provisional
## coefficients of P21Church.
@warning_ignore("integer_division")
static func _church_expect(block: Dictionary, record: Dictionary, policy_record: Dictionary, shadow: Dictionary) -> Dictionary:
	var stance := str(policy_record["plan"]["taxation"])
	var hardship: bool = not bool(shadow["fully_supplied"])
	var diverted: bool = int(shadow["diverted"]) > 0
	var indebted: bool = bool(record["treasury"]["indebted"])
	var failure: bool = hardship or diverted or indebted or int(Tax.TAX_BURDEN[stance]) > 0
	var hardship_bp := maxi(int(shadow["food_bp"]), maxi(int(shadow["heating_bp"]), int(shadow["housing_bp"])))
	var opening: int = int(block["treasury"])
	var means := (maxi(0, int(record["tax"]["working"])) * C.MEANS_WORK_PER_100 + maxi(0, int(record["tax"]["resting"])) * C.MEANS_IDLE_PER_100) / 100
	var residual := maxi(0, means - means * C.SUBSISTENCE_PCT / 100 - maxi(0, int(record["tax"]["income"])))
	var factor := maxi(0, 10000 - C.HARDSHIP_TITHE_SLOPE * maxi(0, hardship_bp))
	var tithe := maxi(0, mini(mini(C.TITHE_MAX, residual * C.TITHE_PCT / 100 * factor / 10000), C.TREASURY_MAX - opening))
	var planned: int = int(block["subsidy"])
	var subsidy := planned if planned > 0 and int(record["treasury"]["closing"]) >= planned and opening + tithe + planned <= C.TREASURY_MAX else 0
	var status := str(block["status"])
	var support := 0
	if status == C.CONTROLLED:
		support = 0 if failure else C.CONTROLLED_SUPPORT
	else:
		if not hardship and not diverted:
			support += C.SUPPORT_SUPPLIED
		if hardship:
			support -= C.SUPPORT_HARDSHIP
			if int(shadow["streak_before"]) >= 1:
				support -= C.SUPPORT_RECURRING
		support += int(C.SUPPORT_TAX[stance])
		if diverted:
			support -= C.SUPPORT_DIVERTED
		if indebted:
			support -= C.SUPPORT_DEBT
		support = clampi(support, -C.SUPPORT_MAX, C.SUPPORT_MAX)
	var u0: int = int(shadow["unrest_after"])
	var l0: int = int(shadow["legitimacy_after"])
	var rise := maxi(0, u0 - int(shadow["unrest_before"]))
	var loss := maxi(0, int(shadow["legitimacy_before"]) + int(shadow["legitimacy_gain"]) - l0)
	var want_u := 0
	var want_l := 0
	if hardship:
		var almshouse: bool = block["almshouse"]
		var pct := C.ALMSHOUSE_RELIEF_PCT if almshouse else C.RELIEF_PCT
		var cap := C.ALMSHOUSE_RELIEF_UNREST_MAX if almshouse else C.RELIEF_UNREST_MAX
		want_u = mini(cap, (rise * pct + 50) / 100) if rise > 0 else 0
		want_l = mini(C.RELIEF_LEGITIMACY_MAX, (loss * pct + 50) / 100) if loss > 0 else 0
	var points := (opening + tithe + subsidy) / C.CHARITY_COST
	var ru := mini(want_u, points)
	var rl := mini(want_l, points - ru)
	var legitimacy := mini(Politics.VALUE_MAX, l0 + rl)
	var credibility: int = int(block["credibility"])
	var weighted := absi(support) * credibility / 100
	if support < 0:
		weighted = -weighted
	if weighted > 0:
		legitimacy += mini(weighted, maxi(0, C.LEGITIMACY_CEILING - legitimacy))
	elif weighted < 0:
		legitimacy -= mini(-weighted, legitimacy)
	var transition := mini(C.TRANSITION_LEGITIMACY, legitimacy) if int(block["transition"]) > 0 else 0
	legitimacy -= transition
	var top := int(C.CREDIBILITY_CEILING[status]) + (C.CHAPTER_CEILING_BONUS if bool(block["chapter_house"]) else 0)
	var step := clampi((0 if hardship else 1) + (1 if ru + rl > 0 else 0) - (1 if want_u + want_l > ru + rl else 0)
		- (1 if status == C.CONTROLLED and failure else 0), -C.CREDIBILITY_STEP_MAX, C.CREDIBILITY_STEP_MAX)
	var c := credibility
	if step > 0 and c < top:
		c = mini(top, c + step)
	elif step < 0:
		c = maxi(0, c + step)
	elif c > top:
		c = maxi(top, c - C.CREDIBILITY_EROSION)
	return {"charity": (ru + rl) * C.CHARITY_COST, "credibility_after": c, "lord_failure": failure, "relief_legitimacy": rl, "relief_unrest": ru,
		"subsidy": subsidy, "support": support, "tithe": tithe, "transition_legitimacy": transition, "legitimacy": legitimacy, "unrest": u0 - ru}


## The independent checks of one Seal (before sealed with frozen into state
## and outcome): {church, failure, effect, transition, report fields}.
static func check_seal(before: Variant, frozen: Variant, state: Variant, outcome: Dictionary, label: String, errors: Array[String]) -> Dictionary:
	var record: Dictionary = outcome["record"]
	var report: Dictionary = outcome["church"]
	var politics: Dictionary = state.politics
	var policy: Dictionary = state.policy_record
	var level: String = before.applied_level()
	var forecast: Variant = M.project(before, frozen)
	var predicted: Dictionary = M.politics_of(before, forecast.get_record(), policy) if forecast.is_ok() else {}
	if not forecast.is_ok() or _j(forecast.get_record()) != _j(record) or predicted.is_empty() \
			or _j(_without_roll(predicted["month"])) != _j(_without_roll(politics)) or _j(predicted["church"]) != _j(report):
		errors.append(label + ": the forecast record, political month or Church month is not the Seal's")
	var expected: Variant = before.rng.duplicate_rng()
	var roll: int = expected.next_int_range(0, Politics.ROLL_MAX)
	if not state.rng.equals(expected) or int(politics["roll"]) != roll or state.events.get_draw_count() != before.events.get_draw_count() + Crises.GENERATION_CALLS:
		errors.append(label + ": not exactly one political roll and nine event draws")
	var shadow := _church_free(level, PoliticsRules.project_politics(before.political, record, policy))
	var u: int = int(politics["unrest_after"])
	var l: int = int(politics["legitimacy_after"])
	var risk: int = int(politics["risk_bp"])
	if risk > Politics.RISK_CAP_BP or risk != Politics.risk_bp(u, l) or (u < Politics.SAFE_BELOW and risk != 0) or bool(politics["overthrown"]) != (roll < risk):
		errors.append(label + ": the risk is not P7's of the month (0 below %d, at most %d bp) or the roll does not decide it" % [Politics.SAFE_BELOW,
			Politics.RISK_CAP_BP])
	var coin: int = int(state.town.stocks["coin"])
	var facts := {"church": false, "failure": false, "effect": 0, "transition": 0, "roll": roll, "risk": risk, "shadow_risk": int(shadow["risk_bp"])}
	if not before.church_founded():
		if not report.is_empty() or _j(_without_roll(politics)) != _j(shadow) or coin != int(record["treasury"]["closing"]):
			errors.append(label + ": without a Church the month is not the Church-free month")
		return facts
	var stripped: Variant = before.duplicate_state()
	stripped.church = C.empty_block()
	var problems: Array[String] = []
	if _j(P20M._simulate(stripped, frozen, level, problems)) != _j(record):
		errors.append(label + ": the month record depends on the Church")
	if report.is_empty() or not C.report_errors(report).is_empty():
		errors.append(label + ": the Church month is not a valid report")
		return facts
	var e := _church_expect(before.church, record, policy, shadow)
	for key in ["tithe", "subsidy", "charity", "relief_unrest", "relief_legitimacy", "support", "transition_legitimacy", "credibility_after", "lord_failure"]:
		if _j(report[key]) != _j(e[key]):
			errors.append(label + ": the Church's %s is %s, the documented rule gives %s" % [key, report[key], e[key]])
			break
	if u != int(e["unrest"]) or l != int(e["legitimacy"]):
		errors.append(label + ": the political month after the Church is not the documented one")
	var now := _without_roll(politics)
	for key in shadow:
		if not ["unrest_after", "legitimacy_after", "risk_bp"].has(key) and _j(shadow[key]) != _j(now.get(key)):
			errors.append(label + ": the Church changed %s" % key)
			break
	var opening: int = int(before.church["treasury"])
	var closing: int = opening + int(report["tithe"]) + int(report["subsidy"]) - int(report["charity"])
	var bt: Dictionary = before.church["totals"]
	var st: Dictionary = state.church["totals"]
	if int(report["opening"]) != opening or int(report["closing"]) != closing or int(state.church["treasury"]) != closing \
			or int(st["tithes"]) != int(bt["tithes"]) + int(report["tithe"]) or int(st["subsidies"]) != int(bt["subsidies"]) + int(report["subsidy"]) \
			or int(st["charity"]) != int(bt["charity"]) + int(report["charity"]):
		errors.append(label + ": the Church ledger does not add up")
	if coin != int(record["treasury"]["closing"]) - int(report["subsidy"]) or coin < 0:
		errors.append(label + ": the Lord's coin is not the closing less the subsidy paid")
	facts.merge({"church": true, "failure": bool(report["lord_failure"]), "effect": l - int(shadow["legitimacy_after"]),
		"transition": int(report["transition_legitimacy"])}, true)
	return facts


## A controlled Church just claimed (before: the slot before the claim).
static func _control_checks(before: Variant, slot: Variant, label: String, errors: Array[String]) -> void:
	if not slot.church_controlled() or int(slot.church["credibility"]) != maxi(0, int(before.church["credibility"]) - C.CONTROL_CREDIBILITY_LOSS) \
			or int(slot.church["transition"]) != C.TRANSITION_MONTHS or int(slot.church["controlled"]) != int(slot.town.month):
		errors.append(label + ": Open Control is not controlled, -%d credibility and a %d-month transition" % [C.CONTROL_CREDIBILITY_LOSS, C.TRANSITION_MONTHS])
	if K.blocker("open_control", slot.cards["ledger"], 400, slot.church_claims()).is_empty():
		errors.append(label + ": Open Control can be offered again")
	var refused: Array[String] = []
	if not C.after_card(slot.church, "open_control", int(slot.town.month), refused).is_empty():
		errors.append(label + ": a second Open Control claim was accepted by the Church rules")
	var forged: Variant = slot.duplicate_state()
	forged.church = (slot.church as Dictionary).duplicate(true)
	forged.church["status"] = C.INDEPENDENT
	forged.church["controlled"] = 0
	forged.church["transition"] = 0
	if forged.validate().is_empty():
		errors.append(label + ": a forged independent Church validates")
	var erased: Variant = slot.duplicate_state()
	erased.cards = (slot.cards as Dictionary).duplicate(true)
	var history: Array = erased.cards["history"]
	if not history.is_empty() and str(history.back()["chosen"]) == "open_control":
		history.pop_back()
	if erased.validate().is_empty():
		errors.append(label + ": a history without its Open Control entry validates")


# --- closed ------------------------------------------------------------------------------

static func _pick(ids: Array, preferred: String) -> String:
	if not preferred.is_empty() and ids.has(preferred):
		return preferred
	for id in PREFERRED:
		if ids.has(id):
			return id
	return str(ids[0])


static func play_closed(lines: Array, errors: Array[String]) -> Dictionary:
	var start := errors.size()
	var codec := Codec.new("normal")
	var slot: Variant = S.open_p21(0, CLOSED_SERIAL, Legacy.empty_ranks(), Prog.empty_ranks(), A.all_tier_one(), D.closed_gates())
	var twin: Variant = P20Slot.open_p20(0, CLOSED_SERIAL, Legacy.empty_ranks(), Prog.empty_ranks(), A.all_tier_one(), D.closed_gates())
	if slot == null or twin == null or not slot.validate().is_empty():
		errors.append("closed: the openings are invalid")
		return {}
	if slot.difficulty_pending() or slot.ambition_pending() or not M.difficulty_token(slot).is_empty() or not M.ambition_token(slot).is_empty() \
			or slot.church_founded() or slot.difficulty_level() != D.NORMAL or not M.church_token(slot).is_empty():
		errors.append("closed: a fresh P21 Normal opening offered a decision, a subsidy or a Church")
	if _pair_norm(slot, false) != _pair_norm(twin, false):
		errors.append("closed: the P21 opening is not P20's")
		return {}
	slot = _reopen(codec, slot, {}, "closed opening", errors)
	if slot == null:
		return {}
	lines.append(_j(["closed-open", slot.serial, Geo.region_key(slot.region()), slot.church, slot.to_text().sha256_text()]))
	var differed := 0
	for i in RUN_CAP:
		var guard := 0
		while not M.offer_view(slot).is_empty():
			guard += 1
			var a: Dictionary = Cards.pending(slot.cards)
			var b: Dictionary = Cards.pending(twin.cards)
			if guard > 12 or b.is_empty() or int(a["threshold"]) != int(b["threshold"]):
				errors.append("closed: the pair does not offer the same milestone in month %d" % slot.town.month)
				return {}
			var ha: Array = (a["hands"] as Array).back()
			var hb: Array = (b["hands"] as Array).back()
			var same: bool = _j(ha) == _j(hb)
			if not same:
				differed += 1
				var claims := K.claims_of(slot.cards["history"])
				var eligible := false
				for id in K.CHURCH_IDS:
					eligible = eligible or K.blocker(id, slot.cards["ledger"], int(a["threshold"]), claims).is_empty()
				if not eligible:
					errors.append("closed: a hand differs at %d where no Church card is eligible" % int(a["threshold"]))
					return {}
			var shared := []
			for id in ha:
				if hb.has(id):
					shared.append(id)
			if shared.is_empty():
				errors.append("closed: the hands share no card at %d" % int(a["threshold"]))
				return {}
			var index: int = (slot.cards["history"] as Array).size()
			var card := _pick(shared, Guild.WARMUP[index] if index < Guild.WARMUP.size() else "")
			var sa: Variant = M.choose(slot, M.offer_token(slot), card)
			var sb: Variant = P20M.choose(twin, P20M.offer_token(twin), card)
			if not sa.is_ok() or not sb.is_ok():
				errors.append("closed: card %s failed" % card)
				return {}
			slot = sa.get_state()
			if i < 2:
				slot = _reopen(codec, slot, sa.get_outcome(), "closed card %d" % slot.generation, errors)
				if slot == null:
					return {}
			twin = sb.get_state()
			lines.append(_j(["closed-card", slot.generation, slot.town.month, card, same, slot.to_text().sha256_text()]))
		if slot.is_finished() or twin.is_finished():
			break
		var plan: Variant = Guild.suggested_plan(slot)
		var plan20: Variant = Guild.suggested_plan(twin)
		if plan == null or plan20 == null or _j(plan.get_values()) != _j(plan20.get_values()):
			errors.append("closed: the suggested plans differ in month %d" % slot.town.month)
			return {}
		var frozen: Variant = plan.freeze()
		var step: Variant = M.resolve(slot, frozen)
		var s20: Variant = P20M.resolve(twin, plan20.freeze())
		if not step.is_ok() or not s20.is_ok():
			errors.append("closed: the Seal of month %d failed" % slot.town.month)
			return {}
		var o: Dictionary = step.get_outcome()
		var o20: Dictionary = s20.get_outcome()
		var label := "closed month %d" % slot.town.month
		if _j([o["record"], o["score"], o["cards"], o["difficulty"], o["ambition"]]) != _j([o20["record"], o20["score"], o20["cards"], o20["difficulty"], o20["ambition"]]) \
				or not (o["church"] as Dictionary).is_empty():
			errors.append(label + ": the record, score, milestones or reports are not P20's")
			return {}
		check_seal(slot, frozen, step.get_state(), o, label, errors)
		var next: Variant = step.get_state()
		var next20: Variant = s20.get_state()
		var pending_diff := _pending_draw_diff(next, next20)
		if pending_diff < 0:
			errors.append(label + ": pending draw cannot be reproduced by the Church-only pool change")
			return {}
		if _pair_norm(next, differed > 0 or pending_diff == 1) != _pair_norm(next20, differed > 0 or pending_diff == 1) \
				or _j([next.rng.to_dict(), next.events.to_dict(), next.total, next.status, next.final_score()]) != _j([next20.rng.to_dict(), next20.events.to_dict(),
					next20.total, next20.status, next20.final_score()]):
			errors.append(label + ": the state, streams or score differ from P20's")
			return {}
		slot = next
		twin = next20
		if i % ROUND_TRIP_EVERY == 0:
			slot = _reopen(codec, slot, o, "closed seal %d" % slot.generation, errors)
			if slot == null:
				return {}
		lines.append(_j(["closed-seal", slot.generation, slot.town.month, P3.population_total(slot.town.population), slot.cards["peak"], slot.total,
			slot.status, slot.political, slot.rng.to_dict(), slot.to_text().sha256_text(), twin.to_text().sha256_text()]))
	var record := {}
	if slot.is_finished():
		record = P20Book.record_of_p20(slot)
		if record.is_empty() or _j(record) != _j(P20Book.record_of_p20(twin)) or not P20Records.p20_record_errors(record).is_empty():
			errors.append("closed: the P21 record is not a valid P20 record of the same run")
		else:
			_books([record], "closed", lines, errors)
		lines.append(_j(["closed-record", record]))
	return {"status": slot.status, "capped": not slot.is_finished(), "months": slot.sealed_months(), "base_score": slot.total,
		"hands_differed": differed, "church": slot.church_founded(), "serial": slot.serial, "region": Geo.region_key(slot.region()),
		"identical": errors.size() == start}


## The records book of records and (Normal only) its award fold through the
## P21 codecs: both round-trip.
static func _books(records: Array, tag: String, lines: Array, errors: Array[String]) -> Dictionary:
	var rec_codec := RecordsCodec.new()
	var book: Variant = RecordsCodec.new_book()
	book.records = records.duplicate(true)
	book.generation = records.size()
	var problems: Array[String] = []
	var text: String = rec_codec.encode(book, {}, problems)
	var back: Variant = rec_codec.decode(text) if not text.is_empty() else null
	if back == null or not back.is_valid() or _j(back.get_state().records) != _j(records):
		errors.append("%s: the P21 records book does not round-trip" % tag)
		return {}
	var entries := []
	var balance := 0
	for r in records:
		var entry := P20Profile.p20_award_entry(r, balance)
		balance = int(entry["balance"])
		entries.append(entry)
	var fold := P20Profile.p20_fold(entries, "normal")
	var ptext := ""
	if (fold["errors"] as Array).is_empty():
		var ledger: Variant = ProfileCodec.p21_new_book("normal")
		ledger.entries = entries.duplicate(true)
		ledger.generation = entries.size()
		problems.clear()
		ptext = ProfileCodec.new("normal").encode(ledger, {}, problems)
		var pback: Variant = ProfileCodec.new("normal").decode(ptext) if not ptext.is_empty() else null
		if pback == null or not pback.is_valid():
			errors.append("%s: the P21 profile ledger does not round-trip" % tag)
	lines.append(_j([tag + "-books", text.sha256_text(), ptext.sha256_text(), fold["errors"], balance]))
	return {"balance": balance, "fold_errors": fold["errors"]}


# --- church and hard ----------------------------------------------------------------------

## The Church chooser (test_p21_rules.gd _decide when fish; otherwise the
## same order without rerolls).
static func _decide(slot: Variant, view: Dictionary, fish: bool) -> Array:
	var ids := _ids(view)
	var claims := K.claims_of(slot.cards["history"])
	if fish and int(claims["church"]) == 1 and int(claims["open_control"]) == 0 and int(view["threshold"]) >= CONTROL_MIN and not ids.has("open_control") \
			and bool(view.get("can_reroll", false)):
		return ["reroll", NO_CARD]
	for id in CHURCH_ORDER:
		if ids.has(id):
			return ["choose", str(id)]
	return ["choose", str(ids[0])]


## One Church route from slot (decisions made) to the natural end or RUN_CAP.
static func _route(tag: String, slot: Variant, fish: bool, subsidy: int, codec: Variant, lines: Array, errors: Array[String]) -> Dictionary:
	var start := errors.size()
	var out := {"founded_month": 0, "controlled_month": 0, "subsidy_month": 0, "church_months": 0, "charity_months": 0, "transition": [],
		"failure_months": 0, "effect_good": 0, "effect_fail": 0, "saved": 0, "doomed": 0}
	var refusals := false
	for i in RUN_CAP:
		var guard := 0
		while not M.offer_view(slot).is_empty():
			guard += 1
			if guard > 20:
				errors.append(tag + ": the offers do not end")
				return {}
			var view: Dictionary = M.offer_view(slot)
			var d := _decide(slot, view, fish)
			var before: Variant = slot
			var step: Variant = M.reroll(slot, view["token"]) if str(d[0]) == "reroll" else M.choose(slot, view["token"], str(d[1]))
			if not step.is_ok():
				errors.append("%s: card %s failed: %s" % [tag, d[1], step.get_errors()])
				return {}
			slot = _reopen(codec, step.get_state(), step.get_outcome(), "%s card %d" % [tag, step.get_state().generation], errors)
			if slot == null:
				return {}
			if str(d[1]) == "church":
				out["founded_month"] = slot.town.month
				if slot.church["status"] != C.INDEPENDENT or int(slot.church["credibility"]) != C.CREDIBILITY_START or int(slot.church["treasury"]) != 0:
					errors.append(tag + ": the founding is not an independent Church at credibility %d with no coin" % C.CREDIBILITY_START)
			elif str(d[1]) == "open_control":
				out["controlled_month"] = slot.town.month
				_control_checks(before, slot, tag + " Open Control", errors)
			lines.append(_j([tag + "-card", slot.generation, slot.town.month, d, slot.church["status"], slot.church["credibility"], slot.to_text().sha256_text()]))
		if slot.is_finished():
			break
		if slot.church_founded() and int(out["subsidy_month"]) == 0 and M.subsidy_blocker(slot, subsidy).is_empty():
			var token := M.church_token(slot)
			if not refusals:
				refusals = true
				var coin: int = int(slot.town.stocks["coin"])
				if M.set_subsidy(slot, M.subsidy_event({"generation": slot.generation + 1}, subsidy)).is_ok() \
						or M.set_subsidy(slot, M.subsidy_event(token, C.SUBSIDY_MAX + 1)).is_ok() \
						or (coin < C.SUBSIDY_MAX and M.set_subsidy(slot, M.subsidy_event(token, coin + 1)).is_ok()):
					errors.append(tag + ": a stale, out-of-range or unaffordable subsidy was accepted")
			var stale: Variant = Guild.suggested_plan(slot)
			var changed: Variant = M.set_subsidy(slot, M.subsidy_event(token, subsidy))
			if not changed.is_ok():
				errors.append("%s: the subsidy commit failed: %s" % [tag, changed.get_errors()])
				return {}
			var next: Variant = changed.get_state()
			if stale != null and M.resolve(next, stale.freeze()).is_ok():
				errors.append(tag + ": a plan frozen before the subsidy commit was accepted")
			if int(next.church["subsidy"]) != subsidy or next.generation != slot.generation + 1 or next.church_commits() != slot.church_commits() + 1 \
					or _j(next.town.stocks) != _j(slot.town.stocks) or next.rng.get_draw_count() != slot.rng.get_draw_count():
				errors.append(tag + ": the subsidy commit changed more than the standing subsidy and one generation")
			slot = _reopen(codec, next, changed.get_outcome(), "%s subsidy" % tag, errors)
			if slot == null:
				return {}
			out["subsidy_month"] = slot.town.month
			lines.append(_j([tag + "-subsidy", slot.generation, slot.town.month, subsidy, slot.to_text().sha256_text()]))
		var frozen: Variant = Guild.suggested_plan(slot).freeze()
		var step: Variant = M.resolve(slot, frozen)
		if not step.is_ok():
			errors.append("%s: the Seal of month %d failed: %s" % [tag, slot.town.month, step.get_errors()])
			return {}
		var state: Variant = step.get_state()
		var outcome: Dictionary = step.get_outcome()
		var label := "%s month %d" % [tag, slot.town.month]
		var facts := check_seal(slot, frozen, state, outcome, label, errors)
		var controlled: int = int(out["controlled_month"])
		if controlled > 0:
			if not state.church_controlled():
				errors.append(label + ": the controlled Church reverted")
			for o in state.cards["offer"]:
				for h in o["hands"]:
					if (h as Array).has("open_control"):
						errors.append(label + ": Open Control offered again")
			if (out["transition"] as Array).size() < C.TRANSITION_MONTHS + 1:
				(out["transition"] as Array).append([int(state.church["transition"]), int(facts["transition"])])
		if bool(facts["church"]):
			out["church_months"] += 1
			out["charity_months"] += 1 if int(outcome["church"]["charity"]) > 0 else 0
			out["failure_months"] += 1 if bool(facts["failure"]) else 0
			out["effect_fail" if bool(facts["failure"]) else "effect_good"] += int(facts["effect"])
			out["saved"] += 1 if int(facts["roll"]) < int(facts["shadow_risk"]) and int(facts["roll"]) >= int(facts["risk"]) else 0
			out["doomed"] += 1 if int(facts["roll"]) < int(facts["risk"]) and int(facts["roll"]) >= int(facts["shadow_risk"]) else 0
		slot = state
		if i % ROUND_TRIP_EVERY == 0 or (controlled > 0 and int(slot.town.month) <= controlled + C.TRANSITION_MONTHS + 1):
			slot = _reopen(codec, slot, outcome, "%s seal %d" % [tag, slot.generation], errors)
			if slot == null:
				return {}
		var rep: Dictionary = outcome["church"]
		lines.append(_j([tag + "-seal", slot.generation, slot.town.month, P3.population_total(slot.town.population), slot.political, slot.church["status"],
			slot.church["credibility"], slot.church["treasury"], rep.get("tithe", 0), rep.get("subsidy", 0), rep.get("charity", 0), rep.get("support", 0),
			rep.get("transition_legitimacy", 0), slot.town.stocks["coin"], slot.total, slot.final_score(), slot.status, slot.to_text().sha256_text()]))
	if int(out["controlled_month"]) > 0 and not slot.is_finished():
		var seen: Array = out["transition"]
		if seen.size() < C.TRANSITION_MONTHS or int(seen[0][0]) != C.TRANSITION_MONTHS - 1 or int(seen[C.TRANSITION_MONTHS - 1][0]) != 0 \
				or (seen.size() > C.TRANSITION_MONTHS and int(seen[C.TRANSITION_MONTHS][1]) != 0):
			errors.append(tag + ": the transition is not %d Seals" % C.TRANSITION_MONTHS)
	var problems: Array[String] = slot.validate()
	if not problems.is_empty():
		errors.append("%s: the final slot does not validate: %s" % [tag, problems[0]])
	var record := {}
	var books := {}
	if slot.is_finished():
		record = P20Book.record_of_p20(slot)
		if record.is_empty() or not P20Records.p20_record_errors(record).is_empty() or int(record["base_score"]) != int(slot.total) \
				or int(record["score"]) != D.final_score(slot.applied_level(), slot.total):
			errors.append(tag + ": the record is not the run's")
		else:
			books = _books([record], tag, lines, errors)
			if slot.is_hard() and (books.get("fold_errors", []) as Array).is_empty():
				errors.append(tag + ": a Hard award was folded into a profile that never opened Hard")
			elif not slot.is_hard() and not (books.get("fold_errors", ["?"]) as Array).is_empty():
				errors.append(tag + ": the Normal award was refused by the profile fold")
		lines.append(_j([tag + "-record", record]))
	out.merge({"status": slot.status, "capped": not slot.is_finished(), "months": slot.sealed_months(), "level": slot.applied_level(),
		"base_score": slot.total, "final_score": slot.final_score(), "lp": Legacy.award_lp(slot.final_score()) if slot.is_finished() else 0,
		"church": str(slot.church["status"]), "credibility": int(slot.church["credibility"]), "treasury": int(slot.church["treasury"]),
		"totals": slot.church["totals"], "serial": slot.serial, "region": Geo.region_key(slot.region()), "ok": errors.size() == start}, true)
	return out


static func play_church(lines: Array, errors: Array[String]) -> Dictionary:
	var codec := Codec.new("normal")
	var slot: Variant = S.open_p21(0, CHURCH_SERIAL, Legacy.empty_ranks(), Prog.empty_ranks(), A.all_tier_one(), D.closed_gates())
	if slot == null:
		errors.append("church: the opening is invalid")
		return {}
	slot = _reopen(codec, slot, {}, "church opening", errors)
	if slot == null:
		return {}
	lines.append(_j(["church-open", slot.serial, Geo.region_key(slot.region()), slot.to_text().sha256_text()]))
	return _route("church", slot, true, CHURCH_SUBSIDY, codec, lines, errors)


static func play_hard(lines: Array, errors: Array[String]) -> Dictionary:
	var codec := Codec.new("normal")
	var slot: Variant = S.open_p21(0, HARD_SERIAL, Legacy.empty_ranks(), Prog.empty_ranks(), A.all_tier_one(), D.open_gates())
	if slot == null or not slot.difficulty_pending():
		errors.append("hard: the open-gate opening is invalid or not pending")
		return {}
	slot = _reopen(codec, slot, {}, "hard opening", errors)
	if slot == null:
		return {}
	var chosen: Variant = M.select_difficulty(slot, M.difficulty_event(M.difficulty_token(slot), D.HARD))
	if not chosen.is_ok():
		errors.append("hard: choosing Hard failed")
		return {}
	slot = _reopen(codec, chosen.get_state(), chosen.get_outcome(), "hard decision", errors)
	if slot == null:
		return {}
	var decided: Variant = M.select_ambition(slot, M.decline_event(M.ambition_token(slot)))
	if not decided.is_ok():
		errors.append("hard: No Ambition failed")
		return {}
	slot = _reopen(codec, decided.get_state(), decided.get_outcome(), "hard ambition", errors)
	if slot == null or not slot.is_hard():
		errors.append("hard: the decided run is not Hard")
		return {}
	var rebuilt: Variant = M.rebuild_unsealed(slot)
	if rebuilt == null or rebuilt.to_text() != slot.to_text():
		errors.append("hard: the decided slot is not rebuilt from its opening")
	lines.append(_j(["hard-open", slot.serial, Geo.region_key(slot.region()), slot.difficulty, slot.to_text().sha256_text()]))
	return _route("hard", slot, false, HARD_SUBSIDY, codec, lines, errors)


# --- patronage ----------------------------------------------------------------------------

static func _read(path: String) -> String:
	return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""


## The Holy Patronage path (see the header). Lines "patronage-seal":
## [tag, generation, month sealed, population, status, credibility, opening,
## tithe, subsidy, charity, closing, Lord's closing, Lord's coin, Unrest
## relief, Legitimacy relief, support, support effect, transition, Unrest,
## Legitimacy, risk, roll, slot sha].
static func play_patronage(lines: Array, errors: Array[String]) -> Dictionary:
	var start := errors.size()
	if not F.has_route():
		errors.append("patronage: no route is set in the fixture")
		return {}
	var codec := Codec.new("normal")
	var opening: Variant = F.opening(0)
	if opening == null or not opening.validate().is_empty() or opening.difficulty_pending() or opening.ambition_pending() \
			or opening.difficulty_level() != D.NORMAL or str(opening.ambition["status"]) != "declined" or opening.church_founded() \
			or _j(opening.talents) != _j(Legacy.empty_ranks()) or _j(opening.cards["progression"]) != _j(Prog.empty_ranks()):
		errors.append("patronage: the practice opening is not a fresh Normal run with No Ambition, no Legacy and no Church")
		return {}
	var slow := F.prepare(opening)
	var text := _read(F.CHECKPOINT_PATH)
	var fast := F.prepare_from_checkpoint(opening, text)
	if slow.is_empty() or fast.is_empty() or not bool(fast.get("checkpoint_used", false)):
		errors.append("patronage: the slow preparation or the packaged checkpoint failed")
		return {}
	var state: Variant = fast["state"]
	var slow_state: Variant = slow["state"]
	var problems: Array[String] = []
	var packaged: Variant = Codec.new("normal").decode(text)
	if state.to_text() != slow_state.to_text() or _j(fast["outcome"]) != _j(slow["outcome"]) \
			or codec.encode(slow["state"], slow["outcome"], problems) != text or not packaged.is_valid() or packaged.get_state().to_text() != state.to_text():
		errors.append("patronage: the packaged checkpoint is not the real prepared Seal (state, outcome, bytes or cold read)")
		return {}
	var slot: Variant = _reopen(codec, state, fast["outcome"], "patronage checkpoint", errors)
	if slot == null:
		return {}
	var out := {"serial": slot.serial, "policy": F.POLICY, "region": Geo.region_key(slot.region()), "checkpoint_month": slot.town.month,
		"checkpoint_population": P3.population_total(slot.town.population), "checkpoint_sealed": slot.sealed_months(), "checkpoint_used": true,
		"founded_month": 0, "subsidy_set_month": 0, "first_subsidy_month": 0, "first_charity_month": 0, "controlled_month": 0, "complete_month": 0,
		"guided_seals": 0, "secured": 0, "hardship_months": 0, "transition": [], "failure_months": 0, "effect_good": 0, "effect_fail": 0}
	lines.append(_j(["patronage-checkpoint", slot.serial, F.POLICY, out["region"], slot.town.month, out["checkpoint_population"], slot.sealed_months(),
		slot.generation, text.sha256_text(), slot.to_text().sha256_text()]))
	var route := F.card_route()
	var subsidy_set := false
	var at_complete := {}
	var last_outcome: Dictionary = fast["outcome"]
	var seals := 0
	while seals < F.GUIDED_SEALS_MAX + SECURED_MONTHS:
		var guard := 0
		while not M.offer_view(slot).is_empty():
			guard += 1
			var view: Dictionary = M.offer_view(slot)
			var ids := _ids(view)
			var index: int = int(view["index"])
			var card := str(route[index]["card"]) if index < route.size() else F.pick(ids)
			if guard > 12 or not ids.has(card):
				errors.append("patronage: milestone %d does not show the card-level route's %s" % [index, card])
				return {}
			var before: Variant = slot
			var step: Variant = M.choose(slot, view["token"], card)
			if not step.is_ok():
				errors.append("patronage: card %s failed" % card)
				return {}
			last_outcome = step.get_outcome()
			slot = _reopen(codec, step.get_state(), last_outcome, "patronage card %d" % step.get_state().generation, errors)
			if slot == null:
				return {}
			if card == "church":
				out["founded_month"] = slot.town.month
			elif card == "open_control":
				out["controlled_month"] = slot.town.month
				_control_checks(before, slot, "patronage Open Control", errors)
			lines.append(_j(["patronage-card", slot.generation, slot.town.month, index, card, ids, slot.church["status"], slot.church["credibility"],
				slot.to_text().sha256_text()]))
		if int(out["complete_month"]) == 0 and slot.church_founded() and not subsidy_set and M.subsidy_blocker(slot, F.SUGGESTED_SUBSIDY).is_empty():
			var changed: Variant = M.set_subsidy(slot, M.subsidy_event(M.church_token(slot), F.SUGGESTED_SUBSIDY))
			if not changed.is_ok():
				errors.append("patronage: the suggested subsidy failed")
				return {}
			last_outcome = changed.get_outcome()
			slot = _reopen(codec, changed.get_state(), last_outcome, "patronage subsidy", errors)
			if slot == null:
				return {}
			subsidy_set = true
			out["subsidy_set_month"] = slot.town.month
			lines.append(_j(["patronage-subsidy", slot.generation, slot.town.month, F.SUGGESTED_SUBSIDY, slot.to_text().sha256_text()]))
		var plan: Variant = F.suggested_plan(slot)
		if plan == null:
			errors.append("patronage: no suggested plan in month %d" % slot.town.month)
			return {}
		var frozen: Variant = plan.freeze()
		var step: Variant = M.resolve(slot, frozen)
		if not step.is_ok():
			errors.append("patronage: the Seal of month %d failed" % slot.town.month)
			return {}
		var month: int = slot.town.month
		var next: Variant = step.get_state()
		var outcome: Dictionary = step.get_outcome()
		var label := "patronage month %d" % month
		var facts := check_seal(slot, frozen, next, outcome, label, errors)
		var report: Dictionary = outcome["church"]
		var politics: Dictionary = next.politics
		var controlled: int = int(out["controlled_month"])
		if controlled > 0:
			if not next.church_controlled():
				errors.append(label + ": the controlled Church reverted")
			if (out["transition"] as Array).size() < C.TRANSITION_MONTHS + 1:
				(out["transition"] as Array).append([int(next.church["transition"]), int(facts["transition"])])
		if not report.is_empty():
			out["hardship_months"] += 1 if bool(report["hardship"]) else 0
			if int(report["charity"]) > 0 and int(out["first_charity_month"]) == 0:
				out["first_charity_month"] = month
			if int(report["subsidy"]) > 0 and int(out["first_subsidy_month"]) == 0:
				out["first_subsidy_month"] = month
			out["failure_months"] += 1 if bool(facts["failure"]) else 0
			out["effect_fail" if bool(facts["failure"]) else "effect_good"] += int(facts["effect"])
		last_outcome = outcome
		slot = _reopen(codec, next, outcome, "patronage seal %d" % next.generation, errors)
		if slot == null:
			return {}
		seals += 1
		lines.append(_j(["patronage-seal", slot.generation, month, P3.population_total(slot.town.population), str(slot.church["status"]),
			int(slot.church["credibility"]), int(report.get("opening", 0)), int(report.get("tithe", 0)), int(report.get("subsidy", 0)),
			int(report.get("charity", 0)), int(report.get("closing", 0)), int(outcome["record"]["treasury"]["closing"]), int(slot.town.stocks["coin"]),
			int(report.get("relief_unrest", 0)), int(report.get("relief_legitimacy", 0)), int(report.get("support", 0)), int(report.get("support_legitimacy", 0)),
			int(report.get("transition_legitimacy", 0)), int(politics["unrest_after"]), int(politics["legitimacy_after"]), int(politics["risk_bp"]),
			int(politics["roll"]), slot.to_text().sha256_text()]))
		if slot.is_finished():
			errors.append("patronage: the town was overthrown in month %d" % month)
			break
		if int(out["complete_month"]) == 0:
			if bool(F.objectives_of(slot)["complete"]):
				out["complete_month"] = slot.town.month
				out["guided_seals"] = seals
				var totals: Dictionary = slot.church["totals"]
				var chosen := []
				for e in slot.cards["history"]:
					chosen.append(str(e["chosen"]))
				at_complete = {"charity_total": totals["charity"], "subsidy_total": totals["subsidies"], "tithe_total": totals["tithes"],
					"credibility": slot.church["credibility"], "church_treasury": slot.church["treasury"], "lord_coin": slot.town.stocks["coin"], "cards": chosen}
		else:
			out["secured"] += 1
			if int(out["secured"]) >= SECURED_MONTHS:
				break
	if int(out["complete_month"]) == 0 or int(out["secured"]) != SECURED_MONTHS or not slot.church_controlled() or int(slot.church["transition"]) != 0:
		errors.append("patronage: the guided route did not complete every objective and %d more Seals" % SECURED_MONTHS)
	var practice := F.simulate_route()
	var keys := ["guided_seals", "founded_month", "subsidy_set_month", "first_subsidy_month", "first_charity_month", "controlled_month", "complete_month",
		"checkpoint_month", "checkpoint_population"]
	var mismatch := []
	if not bool(practice["ok"]):
		mismatch.append("ok")
	for key in keys:
		if int(practice[key]) != int(out[key]):
			mismatch.append(key)
	for key in at_complete:
		if _j(practice[key]) != _j(at_complete[key]):
			mismatch.append(key)
	if not mismatch.is_empty():
		errors.append("patronage: the replay differs from the fixture's own simulate_route in %s" % _j(mismatch))
	var final_text: String = Codec.new("normal").encode(slot, last_outcome, problems)
	var cold: Variant = Codec.new("normal").decode(final_text) if not final_text.is_empty() else null
	if cold == null or not cold.is_valid() or cold.get_state().to_text() != slot.to_text():
		errors.append("patronage: the final generation does not read back cold")
	if slot.is_finished() or not P20Book.record_of_p20(slot).is_empty() or slot.is_hard() or _j(slot.talents) != _j(Legacy.empty_ranks()):
		errors.append("patronage: the practice produced a record, an award or a Legacy")
	lines.append(_j(["patronage-end", slot.generation, slot.town.month, slot.church, at_complete, final_text.sha256_text()]))
	out.merge({"status": "complete" if errors.size() == start else "failed", "church": str(slot.church["status"]), "credibility": int(slot.church["credibility"]),
		"treasury": int(slot.church["treasury"]), "lord_coin": int(slot.town.stocks["coin"]), "at_complete": at_complete, "practice_agrees": mismatch.is_empty(),
		"months": seals}, true)
	return out


# --- Replay -------------------------------------------------------------------------------

static func replay() -> Dictionary:
	var errors: Array[String] = []
	var lines := []
	var routes := {"closed": play_closed(lines, errors), "church": play_church(lines, errors), "hard": play_hard(lines, errors),
		"patronage": play_patronage(lines, errors)}
	var months := 0
	for key in routes:
		months += int((routes[key] as Dictionary).get("months", 0))
	return {"complete": errors.is_empty(), "months": months, "sha256": "\n".join(PackedStringArray(lines)).sha256_text(), "lines": lines.size(),
		"routes": routes, "errors": errors}


static func run() -> Dictionary:
	var first := replay()
	var second := replay()
	var agree: bool = first.complete and second.complete and first.sha256 == second.sha256
	var pinned := not PINNED_SHA256.is_empty()
	var errors: Array[String] = []
	errors.append_array(first.errors)
	if not agree and first.complete:
		errors.append("independent replays differ")
	var closed: bool = bool(first.routes["closed"].get("identical", false))
	var church: bool = bool(first.routes["church"].get("ok", false))
	var control: bool = int(first.routes["church"].get("controlled_month", 0)) > 0
	var hard: bool = bool(first.routes["hard"].get("ok", false))
	var patronage: bool = str(first.routes["patronage"].get("status", "")) == "complete"
	return {
		"ok": agree and closed and church and hard and patronage and (not pinned or first.sha256 == PINNED_SHA256), "complete": first.complete and second.complete,
		"agree": agree, "pinned": pinned, "closed": closed, "church": church, "control": control, "hard": hard, "patronage": patronage, "months": first.months,
		"lines": first.lines, "sha256": first.sha256, "expected": PINNED_SHA256, "routes": first.routes, "errors": errors,
	}


static func format_status(result: Dictionary) -> String:
	var digest: String = result.sha256
	if not result.complete:
		return "P21 church replay: FAIL (%s)" % ("; ".join(PackedStringArray(result.errors)) if not (result.errors as Array).is_empty() else "incomplete")
	if not result.agree:
		return "P21 church replay: FAIL (independent runs differ)"
	if not result.closed or not result.church or not result.hard or not result.patronage:
		return "P21 church replay: FAIL (closed parity, Church run, Hard or Holy Patronage route)"
	if not result.pinned:
		return "P21 church replay: SELF-MATCH (%s, not pinned)" % digest.left(8)
	if result.ok:
		return "P21 church replay: MATCH (%s)" % digest.left(8)
	return "P21 church replay: FAIL (%s, expected %s)" % [digest.left(8), (result.expected as String).left(8)]


static func summary(result: Dictionary) -> Dictionary:
	return {
		"run_kind": "p21_church", "ok": result.ok, "complete": result.complete, "agree": result.agree, "pinned": result.pinned, "closed": result.closed,
		"church": result.church, "control": result.control, "hard": result.hard, "patronage": result.patronage, "months": result.months,
		"lines": result.lines, "sha256": result.sha256, "expected": result.expected, "routes": result.routes, "errors": result.errors,
		"status": format_status(result),
	}
