extends SceneTree
## P21 Church rules, headless and pure (domain/p21_church.gd): the empty
## block, the four card effects and their refusals (no follow-up before the
## founding, no second card, Open Control only from an independent Church,
## irreversible), the tithe of fixed means (tax and hardship cut it, idle
## adults give less), the subsidy plan and its payment (all or nothing, never
## into debt, never buying support), the charity relief (bounded, paid from
## the Church's own funds), the support and its credibility weighting (the
## Legitimacy ceiling, the safe band and the P7 risk), the transition, the
## credibility steps and ceilings, the ledger over 400 synthetic months, the
## saved month and block refusing forged values, and a like-for-like
## comparison in which neither status dominates. Writes nothing.
const C := preload("res://domain/p21_church.gd")
const Politics := preload("res://domain/p7_politics.gd")

const CASES := 400

var _checks := 0
var _failures := 0
var _x := 0


func _initialize() -> void:
	_test_blocks()
	_test_cards()
	_test_tithe()
	_test_subsidy()
	_test_support()
	_test_charity()
	_test_transition_and_credibility()
	_test_synthetic_months()
	_test_forgery()
	_test_no_dominant_choice()
	print("test_p21_church: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + label)


func _eq(actual: Variant, expected: Variant, label: String) -> void:
	_check(JSON.stringify(actual, "", true) == JSON.stringify(expected, "", true), "%s (expected %s, got %s)" % [label, expected, actual])


func _next() -> int:
	_x = (_x * 1103515245 + 12345) % 2147483648
	return _x


## A founded block: independent (or controlled through the card), with
## credibility, an opening treasury (as tithes) and a subsidy.
func _block(status: String, credibility: int, treasury: int = 0, subsidy: int = 0, almshouse: bool = false, chapter: bool = false) -> Dictionary:
	var errors: Array[String] = []
	var b := C.after_card(C.empty_block(), "church", 5, errors)
	if almshouse:
		b = C.after_card(b, "almshouse", 5, errors)
	if chapter:
		b = C.after_card(b, "chapter_house", 5, errors)
	if status == C.CONTROLLED:
		b = C.after_card(b, "open_control", 6, errors)
		b["transition"] = 0
	b["credibility"] = credibility
	b["treasury"] = treasury
	b["totals"] = {"charity": 0, "subsidies": 0, "tithes": treasury}
	b["subsidy"] = subsidy
	b["commits"] = 1 if subsidy > 0 else 0
	return b


func _facts(working: int, resting: int, tax: int, hardship: bool = false, hardship_bp: int = 0, stance: String = "normal", lord_closing: int = 100,
		recurring: bool = false, diverted: bool = false, indebted: bool = false) -> Dictionary:
	var failure: bool = hardship or diverted or indebted or ["high", "very_high"].has(stance)
	return {"diverted": diverted, "hardship": hardship, "hardship_bp": hardship_bp, "indebted": indebted, "lord_closing": lord_closing,
		"lord_failure": failure, "recurring": recurring, "resting": resting, "stance": stance, "tax": tax, "working": working}


## A political month without the roll (only the keys the Church reads and
## writes, plus the risk).
func _month(ub: int, ua: int, lb: int, gain: int, la: int, target: int = 0) -> Dictionary:
	return {"legitimacy_after": la, "legitimacy_before": lb, "legitimacy_gain": gain, "overthrown": false, "risk_bp": Politics.risk_bp(ua, la),
		"roll": 0, "target": target, "unrest_after": ua, "unrest_before": ub}


# --- Blocks -------------------------------------------------------------------------------

func _test_blocks() -> void:
	var empty := C.empty_block()
	_eq(C.validate_block(empty), [], "the empty block is valid")
	_check(not C.is_founded(empty), "no Church at the opening")
	var month := _month(20, 25, 60, 0, 58)
	var turn := C.turn(empty, {}, {}, month, 3)
	_eq(turn["month"], month, "without a Church the political month is unchanged")
	_eq(turn["report"], {}, "and there is no Church month")
	_eq(turn["block"], empty, "and nothing is stored")
	var forged := empty.duplicate(true)
	forged["treasury"] = 5
	forged["totals"]["tithes"] = 5
	_check(not C.validate_block(forged).is_empty(), "no treasury without a Church")
	var bad_rules := empty.duplicate(true)
	bad_rules["rules"] = "p21_church_v0"
	_check(not C.validate_block(bad_rules).is_empty(), "foreign rules are refused")
	var extra := empty.duplicate(true)
	extra["faith"] = 0
	_check(not C.validate_block(extra).is_empty(), "no extra key (no Faith or Piety value)")


# --- Card effects ---------------------------------------------------------------------------

func _test_cards() -> void:
	var errors: Array[String] = []
	for id in ["almshouse", "chapter_house", "open_control"]:
		errors.clear()
		_check(C.after_card(C.empty_block(), id, 4, errors).is_empty() and not errors.is_empty(), "%s is refused before the founding" % id)
	errors.clear()
	var founded := C.after_card(C.empty_block(), "church", 9, errors)
	_eq([founded["status"], founded["founded"], founded["credibility"], founded["treasury"]], ["independent", 9, C.CREDIBILITY_START, 0],
		"the Church card founds an independent Church")
	_eq(C.validate_block(founded), [], "a founded Church is valid")
	_check(C.after_card(founded, "church", 10, errors).is_empty(), "a second Church is refused")
	var alms := C.after_card(founded, "almshouse", 10, errors)
	_check(bool(alms["almshouse"]), "the Almshouse")
	_check(C.after_card(alms, "almshouse", 11, errors).is_empty(), "a second Almshouse is refused")
	var chapter := C.after_card(founded, "chapter_house", 10, errors)
	_eq([chapter["chapter_house"], chapter["credibility"]], [true, C.CREDIBILITY_START + C.CHAPTER_CREDIBILITY_GAIN], "the Chapter house: +5 credibility")
	_eq(C.ceiling(chapter), 90, "and +10 to the ceiling")
	_check(C.after_card(chapter, "chapter_house", 11, errors).is_empty(), "a second Chapter house is refused")
	var control := C.after_card(founded, "open_control", 12, errors)
	_eq([control["status"], control["controlled"], control["credibility"], control["transition"]],
		["controlled", 12, C.CREDIBILITY_START - C.CONTROL_CREDIBILITY_LOSS, C.TRANSITION_MONTHS], "Open Control: controlled, -20 credibility, the transition")
	_eq(C.validate_block(control), [], "a controlled Church is valid")
	for id in C.STATUSES + ["church", "almshouse", "chapter_house", "open_control"]:
		var after := C.after_card(control, str(id), 13, errors)
		_check(after.is_empty() or str(after["status"]) == C.CONTROLLED, "no card returns a controlled Church to independence (%s)" % id)
	_check(C.after_card(control, "open_control", 13, errors).is_empty(), "Open Control is never taken twice")
	var low := founded.duplicate(true)
	low["credibility"] = 10
	_eq(C.after_card(low, "open_control", 12, errors)["credibility"], 0, "credibility never below 0")
	var top := founded.duplicate(true)
	top["credibility"] = 88
	_eq(C.after_card(top, "chapter_house", 12, errors)["credibility"], 90, "the Chapter house gain stops at its ceiling")
	_check(C.after_card(founded, "pilgrimage", 12, errors).is_empty(), "no other Church card exists")


# --- Tithe -----------------------------------------------------------------------------------

func _test_tithe() -> void:
	var t := C.tithe_of(50, 10, 10, 0, 0)
	_eq([t["means"], t["subsistence"], t["residual"], t["tithe"]], [42, 16, 16, 4], "50 working, 10 idle, 10 Coin of tax: a tithe of 4")
	_eq(C.tithe_of(50, 10, 15, 0, 0)["tithe"], 2, "a heavier tax leaves less to tithe")
	_eq(C.tithe_of(50, 10, 40, 0, 0)["tithe"], 0, "nothing is tithed when the tax takes the residual")
	_eq(C.tithe_of(50, 10, 10, 1000, 0)["tithe"], 2, "hardship (10 % unmet) cuts the tithe (factor 60 %)")
	_eq(C.tithe_of(50, 10, 10, 2500, 0)["tithe"], 0, "no tithe from 25 % unmet")
	_eq(C.tithe_of(50, 10, 10, 0, 998)["tithe"], 1, "the treasury never exceeds its bound")
	_eq(C.tithe_of(50, 10, 10, 0, 999)["tithe"], 0, "a full treasury takes nothing")
	_eq(C.tithe_of(400, 100, 100, 0, 0)["tithe"], 26, "a larger town")
	_eq(C.tithe_of(1000, 0, 200, 0, 0)["tithe"], C.TITHE_MAX, "at most TITHE_MAX a month")
	_check(int(C.tithe_of(0, 60, 0, 0, 0)["tithe"]) < int(C.tithe_of(60, 0, 0, 0, 0)["tithe"]), "idle adults give less than working adults")
	_eq(C.tithe_of(0, 0, 0, 0, 0)["tithe"], 0, "no people, no tithe")


# --- Subsidy ----------------------------------------------------------------------------------

func _test_subsidy() -> void:
	var errors: Array[String] = []
	_check(not C.subsidy_blocker(C.empty_block(), 5, 100).is_empty(), "no subsidy without a Church")
	var b := _block(C.INDEPENDENT, 50)
	_check(not C.subsidy_blocker(b, C.SUBSIDY_MAX + 1, 100).is_empty(), "at most SUBSIDY_MAX")
	_check(not C.subsidy_blocker(b, 0, 100).is_empty(), "an unchanged subsidy is no commit")
	_check(not C.subsidy_blocker(b, 8, 7).is_empty(), "not more than the treasury holds")
	_check(not C.subsidy_blocker(b, 8, -3).is_empty(), "never from a treasury in debt")
	var standing := C.set_subsidy(b, 8, 8, errors)
	_eq([standing["subsidy"], standing["commits"]], [8, 1], "the standing subsidy and one commit")
	_eq(C.set_subsidy(standing, 0, -5, errors)["subsidy"], 0, "stopping the subsidy is always allowed")
	var paid := C.turn_with(standing, _facts(50, 10, 10, false, 0, "normal", 30), _month(20, 20, 59, 1, 60), 7)
	var r: Dictionary = paid["report"]
	_eq([r["subsidy"], r["subsidy_status"], r["closing"]], [8, "paid", 4 + 8], "paid from the Lord's closing")
	var short := C.turn_with(standing, _facts(50, 10, 10, false, 0, "normal", 7), _month(20, 20, 59, 1, 60), 7)
	_eq([short["report"]["subsidy"], short["report"]["subsidy_status"]], [0, "unaffordable"], "nothing when the closing does not cover it")
	var debt := C.turn_with(standing, _facts(50, 10, 10, false, 0, "normal", -20, false, false, true), _month(20, 20, 59, 1, 60), 7)
	_eq(debt["report"]["subsidy"], 0, "nothing from a treasury in debt")
	var full := _block(C.INDEPENDENT, 50, 995, 8)
	_eq(C.turn_with(full, _facts(50, 10, 10, false, 0, "normal", 30), _month(20, 20, 59, 1, 60), 7)["report"]["subsidy_status"], "full",
		"nothing when the Church treasury has no room")
	# The subsidy never buys support: the same month with and without it.
	for stance in ["low", "normal", "very_high"]:
		var none := C.turn_with(_block(C.INDEPENDENT, 70), _facts(50, 10, 10, false, 0, stance, 100), _month(20, 20, 50, 1, 51), 7)
		var rich := C.turn_with(_block(C.INDEPENDENT, 70, 0, 20), _facts(50, 10, 10, false, 0, stance, 100), _month(20, 20, 50, 1, 51), 7)
		_eq([rich["report"]["support"], rich["report"]["support_legitimacy"], rich["month"]], [none["report"]["support"],
			none["report"]["support_legitimacy"], none["month"]], "a subsidy does not change the support (%s tax)" % stance)


# --- Support ----------------------------------------------------------------------------------

func _support(status: String, credibility: int, facts: Dictionary) -> Array:
	var turn := C.turn_with(_block(status, credibility), facts, _month(20, 20, 40, 0, 40), 7)
	return [turn["report"]["support"], turn["report"]["support_legitimacy"]]


func _test_support() -> void:
	_eq(_support(C.INDEPENDENT, 50, _facts(50, 10, 10)), [1, 0], "independent, supplied, normal tax: +1, below one point at 50")
	_eq(_support(C.INDEPENDENT, 50, _facts(50, 10, 10, false, 0, "low")), [2, 1], "independent, low tax: +2 -> +1 Legitimacy")
	_eq(_support(C.INDEPENDENT, 100, _facts(50, 10, 10, false, 0, "low")), [2, 2], "in full proportion to credibility")
	_eq(_support(C.INDEPENDENT, 50, _facts(50, 10, 15, true, 500, "high")), [-2, -1], "hardship and a high tax: opposition")
	_eq(_support(C.INDEPENDENT, 80, _facts(50, 10, 20, true, 500, "very_high", 100, true, true, true)), [-3, -2], "at most -3 support")
	_eq(_support(C.INDEPENDENT, 0, _facts(50, 10, 20, true, 500, "very_high", 100, true, true, true)), [-3, 0], "no credibility, no weight")
	_eq(_support(C.CONTROLLED, 60, _facts(50, 10, 10)), [2, 1], "controlled: +2 in a good month")
	_eq(_support(C.CONTROLLED, 30, _facts(50, 10, 10)), [2, 0], "weighted by its lower credibility")
	_eq(_support(C.CONTROLLED, 60, _facts(50, 10, 10, true, 500)), [0, 0], "controlled shares the Lord's failure: no support")
	_eq(_support(C.CONTROLLED, 60, _facts(50, 10, 15, false, 0, "high")), [0, 0], "a burdensome tax is a failure too")
	# The Legitimacy ceiling: no passive farm.
	var high := C.turn_with(_block(C.INDEPENDENT, 100), _facts(50, 10, 10, false, 0, "low"), _month(20, 20, 59, 1, 60), 7)
	_eq(high["month"]["legitimacy_after"], 60, "support never lifts Legitimacy above 60")
	var near := C.turn_with(_block(C.INDEPENDENT, 100), _facts(50, 10, 10, false, 0, "low"), _month(20, 20, 58, 1, 59), 7)
	_eq(near["month"]["legitimacy_after"], 60, "and only up to it")
	var bottom := C.turn_with(_block(C.INDEPENDENT, 100), _facts(50, 10, 20, true, 500, "very_high", 100, true, true, true), _month(70, 75, 2, 0, 1), 7)
	_check(int(bottom["month"]["legitimacy_after"]) >= 0, "opposition never below 0")


# --- Charity -------------------------------------------------------------------------------

func _test_charity() -> void:
	var hard := _facts(50, 10, 10, true, 1000)
	var t := C.turn_with(_block(C.INDEPENDENT, 50, 20), hard, _month(40, 50, 50, 0, 47), 7)
	var r: Dictionary = t["report"]
	_eq([r["wanted_unrest"], r["wanted_legitimacy"], r["relief_unrest"], r["relief_legitimacy"], r["charity"]], [2, 1, 2, 1, 12],
		"rise 10, loss 3: 2 Unrest and 1 Legitimacy relief for 12 Coin")
	_eq([t["month"]["unrest_after"], t["month"]["legitimacy_after"]], [48, 48], "the month softened (support 0 at 50)")
	_eq(r["closing"], 20 + int(r["tithe"]) - 12, "paid from the Church's own funds")
	var alms := C.turn_with(_block(C.INDEPENDENT, 50, 20, 0, true), hard, _month(40, 50, 50, 0, 47), 7)
	_eq([alms["report"]["wanted_unrest"], alms["report"]["relief_unrest"]], [3, 3], "the Almshouse: up to 3 Unrest")
	var poor := C.turn_with(_block(C.INDEPENDENT, 50, 5), _facts(50, 10, 10, true, 2500), _month(40, 50, 50, 0, 47), 7)
	_eq([poor["report"]["relief_unrest"], poor["report"]["relief_legitimacy"], poor["report"]["charity"], poor["report"]["closing"]], [1, 0, 4, 1],
		"short funds: Unrest relief first, never into debt")
	_eq(poor["report"]["credibility_after"], 50, "partial help: +1 for charity, -1 for the unanswered need")
	var good := C.turn_with(_block(C.INDEPENDENT, 50, 100), _facts(50, 10, 10), _month(40, 36, 50, 1, 51), 7)
	_eq([good["report"]["charity"], good["report"]["wanted_unrest"]], [0, 0], "no charity without hardship")
	var small := C.turn_with(_block(C.INDEPENDENT, 50, 100), hard, _month(40, 41, 50, 0, 50), 7)
	_eq([small["report"]["relief_unrest"], small["month"]["unrest_after"]], [0, 41], "a rise of 1 is too small to relieve")
	var falling := C.turn_with(_block(C.INDEPENDENT, 50, 100), hard, _month(60, 54, 50, 0, 49), 7)
	_check(int(falling["month"]["unrest_after"]) == 54 and int(falling["report"]["relief_unrest"]) == 0, "nothing to soften when Unrest falls")


# --- Transition and credibility ------------------------------------------------------------------

func _test_transition_and_credibility() -> void:
	var errors: Array[String] = []
	var control := C.after_card(_block(C.INDEPENDENT, 70), "open_control", 8, errors)
	var month := _month(20, 20, 40, 0, 40)
	var one := C.turn_with(control, _facts(50, 10, 10), month, 8)
	_eq([one["report"]["transition_legitimacy"], one["block"]["transition"]], [2, 1], "the first transition month: -2 Legitimacy")
	var two := C.turn_with(one["block"], _facts(50, 10, 10), month, 9)
	_eq([two["report"]["transition_legitimacy"], two["block"]["transition"]], [2, 0], "the second: -2")
	var three := C.turn_with(two["block"], _facts(50, 10, 10), month, 10)
	_eq(three["report"]["transition_legitimacy"], 0, "then the transition is over")
	var b := _block(C.INDEPENDENT, 79)
	_eq(C.turn_with(b, _facts(50, 10, 10), month, 7)["block"]["credibility"], 80, "credibility recovers up to its ceiling")
	_eq(C.turn_with(_block(C.INDEPENDENT, 80), _facts(50, 10, 10), month, 7)["block"]["credibility"], 80, "and no further")
	var above := _block(C.CONTROLLED, 75)
	_eq(C.turn_with(above, _facts(50, 10, 10), month, 7)["block"]["credibility"], 74, "above the controlled ceiling it erodes 1 a month")
	_eq(C.turn_with(_block(C.CONTROLLED, 60, 100), _facts(50, 10, 10, true, 500), _month(40, 50, 50, 0, 47), 7)["block"]["credibility"], 60,
		"controlled in hardship with charity: +1 -1")
	_eq(C.turn_with(_block(C.CONTROLLED, 60, 0), _facts(50, 10, 10, true, 2600), _month(40, 50, 50, 0, 47), 7)["block"]["credibility"], 58,
		"controlled, hardship and no funds: -2")
	_eq(C.turn_with(_block(C.INDEPENDENT, 85, 0, 0, false, true), _facts(50, 10, 10), month, 7)["block"]["credibility"], 86,
		"the Chapter house ceiling is 90")


# --- Synthetic months -------------------------------------------------------------------------

func _test_synthetic_months() -> void:
	var ledger_ok := true
	var bounds_ok := true
	var risk_ok := true
	var safe_ok := true
	var saved_ok := true
	var ceiling_ok := true
	var stances := ["very_low", "low", "normal", "high", "very_high"]
	for c in CASES:
		_x = 21000 + c
		var status: String = C.INDEPENDENT if _next() % 2 == 0 else C.CONTROLLED
		var b := _block(status, _next() % 101, _next() % 300, _next() % 21, _next() % 2 == 0, _next() % 2 == 0)
		if status == C.CONTROLLED:
			b["transition"] = _next() % 3
		var ub := _next() % 101
		var target := _next() % 101
		var ua := Politics.step_unrest(ub, target)
		var lb := _next() % 101
		var hardship := _next() % 2 == 0
		var gain := 0 if hardship else 1
		var la := clampi(lb + gain - (_next() % 8 if hardship else 0), 0, 100)
		var facts := _facts(_next() % 200, _next() % 60, _next() % 50, hardship, (_next() % 3000) if hardship else 0, str(stances[_next() % 5]),
			(_next() % 80) - 20, hardship and _next() % 2 == 0, _next() % 5 == 0, _next() % 5 == 0)
		var month := _month(ub, ua, lb, gain, la, target)
		var t := C.turn_with(b, facts, month, 30)
		var r: Dictionary = t["report"]
		var out: Dictionary = t["month"]
		var next: Dictionary = t["block"]
		ledger_ok = ledger_ok and int(r["opening"]) + int(r["tithe"]) + int(r["subsidy"]) - int(r["charity"]) == int(r["closing"]) \
			and int(r["closing"]) >= 0 and int(r["closing"]) <= C.TREASURY_MAX and int(next["treasury"]) == int(r["closing"]) \
			and int(next["treasury"]) == int(next["totals"]["tithes"]) + int(next["totals"]["subsidies"]) - int(next["totals"]["charity"])
		ledger_ok = ledger_ok and (int(r["subsidy"]) == 0 or int(facts["lord_closing"]) >= int(r["subsidy"]))
		bounds_ok = bounds_ok and int(out["unrest_after"]) <= ua and int(out["unrest_after"]) >= mini(ub, ua) \
			and int(out["legitimacy_after"]) >= 0 and int(out["legitimacy_after"]) <= 100 \
			and int(out["legitimacy_after"]) - la <= C.RELIEF_LEGITIMACY_MAX + C.SUPPORT_MAX \
			and la - int(out["legitimacy_after"]) <= C.SUPPORT_MAX + C.TRANSITION_LEGITIMACY
		risk_ok = risk_ok and int(out["risk_bp"]) == Politics.risk_bp(int(out["unrest_after"]), int(out["legitimacy_after"])) \
			and int(out["risk_bp"]) <= Politics.RISK_CAP_BP
		safe_ok = safe_ok and (ua >= Politics.SAFE_BELOW or int(out["risk_bp"]) == 0)
		saved_ok = saved_ok and C.report_errors(r).is_empty() and C.validate_block(next).is_empty()
		if int(r["support_legitimacy"]) > 0:
			ceiling_ok = ceiling_ok and int(out["legitimacy_after"]) + int(r["transition_legitimacy"]) <= C.LEGITIMACY_CEILING
		_eq(out.keys().size(), month.keys().size(), "no key added to the political month (case %d)" % c)
	_check(ledger_ok, "opening + tithe + subsidy - charity = closing, never negative, never over the bound, the totals agree")
	_check(bounds_ok, "the Church never raises Unrest and moves Legitimacy within its bounds")
	_check(risk_ok, "the risk is P7's of the result, at most 50 %")
	_check(safe_ok, "no risk below Unrest 80")
	_check(saved_ok, "every saved month and block is valid")
	_check(ceiling_ok, "positive support never lifts Legitimacy above 60")


# --- Forgery -----------------------------------------------------------------------------------

func _test_forgery() -> void:
	var t := C.turn_with(_block(C.INDEPENDENT, 50, 20, 5), _facts(50, 10, 10, true, 1000, "normal", 30), _month(40, 50, 50, 0, 47), 7)
	var block: Dictionary = t["block"]
	_eq(C.validate_block(block), [], "the genuine block")
	var cases := {
		"treasury": func(b: Dictionary) -> void: b["treasury"] = int(b["treasury"]) + 10,
		"totals": func(b: Dictionary) -> void: b["totals"]["tithes"] = int(b["totals"]["tithes"]) + 10,
		"tithe": func(b: Dictionary) -> void: b["last"][0]["tithe"] = int(b["last"][0]["tithe"]) + 1,
		"charity": func(b: Dictionary) -> void: b["last"][0]["charity"] = int(b["last"][0]["charity"]) + 4,
		"subsidy": func(b: Dictionary) -> void: b["last"][0]["subsidy"] = 0,
		"status": func(b: Dictionary) -> void: b["status"] = "none",
		"transition": func(b: Dictionary) -> void: b["transition"] = 1,
		"control month": func(b: Dictionary) -> void: b["controlled"] = 7,
		"credibility": func(b: Dictionary) -> void: b["credibility"] = 101,
		"means": func(b: Dictionary) -> void: b["last"][0]["means"] = int(b["last"][0]["means"]) + 5,
		"relief": func(b: Dictionary) -> void: b["last"][0]["relief_unrest"] = 3,
	}
	for case_name in cases:
		var forged := block.duplicate(true)
		(cases[case_name] as Callable).call(forged)
		_check(not C.validate_block(forged).is_empty(), "a forged %s is refused" % case_name)


# --- Neither status dominates -------------------------------------------------------------------------

## The Church's total Legitimacy effect over months of the same synthetic
## month (from the founding, with Open Control taken at once for controlled).
func _total(status: String, facts: Dictionary, month: Dictionary, months: int) -> int:
	var errors: Array[String] = []
	var b := _block(C.INDEPENDENT, 70, 200)
	if status == C.CONTROLLED:
		b = C.after_card(b, "open_control", 5, errors)
	var total := 0
	for m in months:
		var t := C.turn_with(b, facts, month, 6 + m)
		total += int(t["month"]["legitimacy_after"]) - int(month["legitimacy_after"])
		b = t["block"]
	return total


func _test_no_dominant_choice() -> void:
	var good := _facts(50, 10, 8, false, 0, "low")
	var good_month := _month(20, 20, 49, 1, 50)
	var bad := _facts(50, 10, 15, true, 1000, "high", 100, true)
	var bad_month := _month(60, 65, 50, 0, 48, 70)
	var ind_good := _total(C.INDEPENDENT, good, good_month, 24)
	var con_good := _total(C.CONTROLLED, good, good_month, 24)
	var ind_bad := _total(C.INDEPENDENT, bad, bad_month, 24)
	var con_bad := _total(C.CONTROLLED, bad, bad_month, 24)
	print("test_p21_church: comparison good independent=%d controlled=%d bad independent=%d controlled=%d" % [ind_good, con_good, ind_bad, con_bad])
	_eq([ind_good, con_good, ind_bad, con_bad], [24, 20, -24, 20], "the like-for-like totals")
	_check(ind_good > con_good, "good government: the independent Church backs the Lord more")
	_check(con_bad > ind_bad, "failing government: the controlled Church does not oppose")
