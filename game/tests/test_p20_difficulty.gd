extends SceneTree
## P20 difficulty rules, headless and pure (domain/p20_difficulty.gd and
## domain/p20_pressure.gd): the effective World Pressure (Normal exact, Hard
## +25 % rounded down, monotonic, never applied twice), the Hard political
## extras and their edge cases (rounding, recovery untouched, the safe band
## below 80, Unrest and Legitimacy bounds, risk at most 50 %), the score
## factor (exact Normal, floor(x1.5) Hard, LP), the run block (pending only
## with Hard open, decisions, locked Hard refused) and the achievement gates
## (5 LP boundary, completion boundary, order, permanence). Writes nothing.
const D := preload("res://domain/p20_difficulty.gd")
const PR := preload("res://domain/p20_pressure.gd")
const Crises := preload("res://domain/p12_crises.gd")
const Politics := preload("res://domain/p7_politics.gd")
const Market := preload("res://domain/p13_market.gd")
const PlankMarket := preload("res://domain/p14_market.gd")
const Climate := preload("res://domain/p6_climate.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const Score := preload("res://domain/p12_score.gd")

## March 1250: World Pressure 0.
const ORIGIN := 1250 * 12 + 2

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_test_pressure()
	_test_pressure_readers()
	_test_politics_rounding()
	_test_politics_edges()
	_test_politics_grid()
	_test_score()
	_test_block()
	_test_achievements()
	print("test_p20_difficulty: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + label)


func _eq(actual: Variant, expected: Variant, label: String) -> void:
	_check(JSON.stringify(actual, "", true) == JSON.stringify(expected, "", true), "%s (expected %s, got %s)" % [label, expected, actual])


# --- World Pressure ---------------------------------------------------------------------

func _test_pressure() -> void:
	_eq([D.effective_pressure("hard", 0), D.effective_pressure("hard", 1), D.effective_pressure("hard", 3), D.effective_pressure("hard", 4),
		D.effective_pressure("hard", 7), D.effective_pressure("hard", 8), D.effective_pressure("hard", 12), D.effective_pressure("hard", 48),
		D.effective_pressure("hard", 96), D.effective_pressure("hard", 240)], [0, 1, 3, 5, 8, 10, 15, 60, 120, 300], "Hard pressure: p + floor(p / 4)")
	var monotonic := true
	var exact := true
	var bounded := true
	for p in range(0, 1201):
		exact = exact and D.effective_pressure("normal", p) == p and D.effective_pressure("pending", p) == p
		var h := D.effective_pressure("hard", p)
		bounded = bounded and h >= p and h - p == p / 4 and 4 * (h - p) <= p
		if p > 0:
			monotonic = monotonic and h >= D.effective_pressure("hard", p - 1)
	_check(exact, "Normal (and a pending run) is exactly the P12 pressure")
	_check(bounded, "Hard adds exactly floor(p / 4), never more than 25 %")
	_check(monotonic, "Hard pressure never decreases")
	_eq([D.effective_pressure("hard", -5), D.effective_pressure("normal", -5)], [0, 0], "no negative pressure")
	_eq([D.pressure_at("hard", ORIGIN), D.pressure_at("hard", ORIGIN + 40), D.pressure_at("normal", ORIGIN + 40), D.pressure_at("hard", ORIGIN - 3)],
		[0, 50, 40, 0], "from the month index: March 1250 is 0")
	# Never applied twice: the effective value is always taken from the base.
	var once := true
	for p in range(4, 200):
		once = once and D.pressure_at("hard", ORIGIN + p) != D.effective_pressure("hard", D.effective_pressure("hard", p))
	_check(once, "the effective pressure is never the factor applied twice")


func _test_pressure_readers() -> void:
	var start := ORIGIN + 40
	var drought := {"duration": 4, "high": 0, "kind": "drought", "low": 0, "severity": "severe", "started": start}
	var span_normal := Crises.duration_range("drought", Crises.pressure(start))
	var span_hard := Crises.duration_range("drought", 50)
	drought["low"] = span_normal[0]
	drought["high"] = span_normal[1]
	_eq(PR.crisis_effect_pct("normal", drought), Crises.crisis_effect_pct(drought), "Normal effect is P12's")
	_eq(PR.crisis_effect_pct("hard", drought), Crises.effect_pct("drought", "severe", 50), "Hard effect at the effective start pressure")
	_eq(PR.validate_active("normal", [drought], start + 1), Crises.validate_active([drought], start + 1), "Normal validation is P12's")
	var hard_drought := drought.duplicate()
	hard_drought["low"] = span_hard[0]
	hard_drought["high"] = span_hard[1]
	hard_drought["duration"] = span_hard[0]
	_check(PR.validate_active("hard", [hard_drought], start + 1).is_empty(), "a Hard crisis holds the Hard duration range")
	if span_hard != span_normal:
		_check(not PR.validate_active("normal", [hard_drought], start + 1).is_empty(), "and a Normal slot refuses it")
	var climate := {"food_output_pct": 100, "heating_need_pct": 100}
	_eq(PR.modifiers("normal", climate, [drought]), Crises.modifiers(climate, [drought]), "Normal modifiers are P12's")
	_eq(PR.modifiers("hard", climate, [hard_drought])["food_crisis_pct"], Crises.effect_pct("drought", "severe", 50), "Hard modifiers")
	var momentum := {"food": 12, "stone": -4, "wood": 0}
	for index in [start, start + 1, start + 6]:
		_eq(PR.quotes("normal", index, [drought], momentum), Market.quotes(index, [drought], momentum), "Normal quotes are P13's")
		_eq(PR.plank_quote("normal", index, [drought], 3), PlankMarket.quote(index, [drought], 3), "Normal plank quote is P14's")
	var season := Climate.season_kind(Climate.season_index(start))
	_eq(PR.quotes("hard", start, [hard_drought], momentum)["food"], Market.quote_of("food", season, Crises.effect_pct("drought", "severe", 50), 12),
		"Hard food quote from the Hard kept %")
	_eq(PR.quotes("hard", start, [], momentum), Market.quotes(start, [], momentum), "without a crisis Hard quotes are P13's")
	_eq(PR.kept_pct("hard", "stone", [hard_drought]), 100, "stone has no crisis of its own")


# --- Politics -------------------------------------------------------------------------------

func _month(u_before: int, u_after: int, target: int, l_before: int, gain: int, l_after: int) -> Dictionary:
	return {"legitimacy_after": l_after, "legitimacy_before": l_before, "legitimacy_gain": gain, "overthrown": false, "risk_bp": Politics.risk_bp(u_after, l_after),
		"roll": 0, "target": target, "unrest_after": u_after, "unrest_before": u_before}


func _test_politics_rounding() -> void:
	var extras := []
	for amount in range(0, 13):
		extras.append(D.extra_of("hard", amount))
	_eq(extras, [0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 2, 2, 2], "Hard extra: round half up of 15 % (4 -> 1, 10 -> 2)")
	_eq([D.extra_of("normal", 10), D.extra_of("pending", 10), D.extra_of("hard", -3)], [0, 0, 0], "no extra on Normal or for a non-increase")
	var normal := _month(40, 50, 60, 50, 0, 46)
	_eq(D.politics_of("normal", normal), {"legitimacy_extra": 0, "month": normal, "unrest_extra": 0}, "Normal politics are exactly P15's")
	var hard := D.politics_of("hard", normal)
	_eq([hard["month"]["unrest_after"], hard["month"]["legitimacy_after"], hard["unrest_extra"], hard["legitimacy_extra"]], [52, 45, 2, 1],
		"Hard: +2 Unrest on a 10 rise, -1 Legitimacy on a 4 loss")
	_eq((hard["month"] as Dictionary).keys().size(), normal.keys().size(), "no key added to the political record")


func _test_politics_edges() -> void:
	var recovery := _month(50, 44, 30, 40, 1, 41)
	_eq(D.politics_of("hard", recovery)["month"], recovery, "recovery is untouched (Unrest falls, Legitimacy +1)")
	var steady := _month(30, 30, 30, 60, 0, 60)
	_eq(D.politics_of("hard", steady)["month"], steady, "no passive punishment in a month without a rise or a loss")
	var taxed := _month(20, 20, 20, 50, 1, 49)
	_eq(D.politics_of("hard", taxed)["month"]["legitimacy_after"], 49, "Very high tax alone (net -1) adds nothing")
	var safe := _month(69, 79, 79, 50, 0, 50)
	var s := D.politics_of("hard", safe)
	_eq([s["month"]["unrest_after"], s["month"]["risk_bp"], s["unrest_extra"]], [79, 0, 0], "a target below 80 never enters the danger band")
	var edge := _month(68, 78, 79, 50, 0, 50)
	var e := D.politics_of("hard", edge)
	_eq([e["month"]["unrest_after"], e["unrest_extra"], e["month"]["risk_bp"]], [79, 1, 0], "the extra is cut at 79 below a safe target")
	var danger := _month(70, 80, 95, 30, 0, 30)
	var dg := D.politics_of("hard", danger)
	_eq([dg["month"]["unrest_after"], dg["month"]["risk_bp"]], [82, Politics.risk_bp(82, 30)], "a dangerous target: the extra applies, risk recomputed")
	var top := _month(95, 100, 100, 0, 0, 0)
	var t := D.politics_of("hard", top)
	_eq([t["month"]["unrest_after"], t["unrest_extra"], t["month"]["risk_bp"]], [100, 0, Politics.RISK_CAP_BP], "Unrest at most 100, risk at most 50 %")
	var bottom := _month(90, 100, 100, 3, 0, 0)
	var f := D.politics_of("hard", bottom)
	_eq([f["month"]["legitimacy_after"], f["legitimacy_extra"]], [0, 0], "Legitimacy never below 0")
	var deep := _month(90, 100, 100, 5, 0, 1)
	_eq(D.politics_of("hard", deep)["month"]["legitimacy_after"], 0, "a 4 loss from 5 leaves 0 (1 - 1)")


## Every combination on a grid: the Hard month is never kinder than the
## Normal one, never harsher than the rule, and keeps every bound.
func _test_politics_grid() -> void:
	var ok := true
	var count := 0
	for ub in range(0, 101, 3):
		for target in range(0, 101, 4):
			var ua := Politics.step_unrest(ub, target)
			for lb in [0, 1, 4, 20, 50, 99, 100]:
				for gain in [0, 1]:
					for loss in [0, 1, 2, 3, 4, 7, 10]:
						var la := clampi(lb + gain - loss, 0, 100)
						var m := _month(ub, ua, target, lb, gain, la)
						var h: Dictionary = D.politics_of("hard", m)
						var hm: Dictionary = h["month"]
						var hu: int = hm["unrest_after"]
						var hl: int = hm["legitimacy_after"]
						count += 1
						ok = ok and hu >= ua and hu <= 100 and hl <= la and hl >= 0
						ok = ok and int(hm["risk_bp"]) == Politics.risk_bp(hu, hl) and int(hm["risk_bp"]) <= Politics.RISK_CAP_BP
						ok = ok and (hu >= Politics.SAFE_BELOW or int(hm["risk_bp"]) == 0)
						if ua <= ub:
							ok = ok and hu == ua
						if target < Politics.SAFE_BELOW and ua < Politics.SAFE_BELOW:
							ok = ok and hu < Politics.SAFE_BELOW
						ok = ok and hu - ua <= D.extra_of("hard", maxi(0, ua - ub)) and la - hl <= D.extra_of("hard", maxi(0, lb + gain - la))
						if ua <= ub and lb + gain - la <= 0:
							ok = ok and hm == m
	_check(ok, "Hard politics keep every bound on %d grid months" % count)


# --- Score --------------------------------------------------------------------------------------

func _test_score() -> void:
	var normal := true
	for base in range(0, 2001):
		normal = normal and D.final_score("normal", base) == base and D.final_score("pending", base) == base
	_check(normal, "the Normal score is exactly the Chronicle total")
	_eq([D.final_score("hard", 0), D.final_score("hard", 1), D.final_score("hard", 99), D.final_score("hard", 100), D.final_score("hard", 333),
		D.final_score("hard", 334), D.final_score("hard", 1880)], [0, 1, 148, 150, 499, 501, 2820], "Hard: floor(x1.5)")
	_eq([D.score_bp("normal"), D.score_bp("hard")], [10000, 15000], "multipliers")
	_eq([Legacy.award_lp(D.final_score("hard", 333)), Legacy.award_lp(D.final_score("hard", 334)), Legacy.award_lp(D.final_score("normal", 499)),
		Legacy.award_lp(D.final_score("normal", 500))], [4, 5, 4, 5], "score LP boundaries")
	_eq(D.final_score("hard", Score.max_total()), Score.max_total() * 3 / 2, "the Hard maximum")


# --- Run block -------------------------------------------------------------------------------------

func _test_block() -> void:
	_eq(D.normal_gates({"hard": true}), {}, "Hard cannot be open without the Ambitions")
	_eq(D.normal_gates({}), D.closed_gates(), "missing gates are closed")
	var closed := D.open_block(D.closed_gates())
	var amb := D.open_block({"ambitions": true, "hard": false})
	var all := D.open_block(D.open_gates())
	_eq([closed["level"], amb["level"], all["level"]], ["normal", "normal", "pending"], "pending only when Hard is open")
	_eq([D.commits(closed), D.commits(amb), D.commits(all)], [0, 0, 0], "no commit at an opening")
	for b in [closed, amb, all]:
		_eq(D.validate_block(b), [], "the opening block is valid")
	var errors: Array[String] = []
	_eq(D.decide(closed, "choose", "hard", errors), {}, "a decided block takes no decision")
	errors.clear()
	var hard := D.decide(all, "choose", "hard", errors)
	_eq([hard.get("level"), D.commits(hard)], ["hard", 1], "Hard chosen: one commit")
	_eq(D.decide(hard, "choose", "normal", errors), {}, "irrevocable")
	errors.clear()
	_eq(D.decide(all, "choose", "nightmare", errors), {}, "no other level")
	errors.clear()
	_eq(D.decide(all, "pick", "hard", errors), {}, "unknown action")
	var forged := closed.duplicate(true)
	forged["level"] = "hard"
	_check(not D.validate_block(forged).is_empty(), "Hard in a run founded with Hard locked is refused")
	var impossible := all.duplicate(true)
	impossible["unlocked"]["ambitions"] = false
	_check(not D.validate_block(impossible).is_empty(), "Hard open without the Ambitions is refused")
	var pending_locked := closed.duplicate(true)
	pending_locked["level"] = "pending"
	_check(not D.validate_block(pending_locked).is_empty(), "pending without Hard open is refused")
	var wrong := all.duplicate(true)
	wrong["rules"] = "p20_difficulty_v0"
	_check(not D.validate_block(wrong).is_empty(), "unknown rules")
	_eq(D.options().size(), 2, "Normal and Hard offered")


# --- Achievements ------------------------------------------------------------------------------------

func _test_achievements() -> void:
	var a := D.no_achievements()
	_eq(D.award_blocker(a, "hard", "none"), "a Hard run before Hard was unlocked", "no Hard award first")
	_eq(D.award_blocker(a, "normal", "thriving"), "an Ambition before the Ambitions were unlocked", "no Ambition award first")
	_eq(D.award_blocker(a, "normal", "none"), "", "a plain Normal award")
	a = D.achievements_after(a, 1, 4, "none")
	_eq(a, D.no_achievements(), "4 LP from the score: nothing")
	a = D.achievements_after(a, 2, 5, "none")
	_eq([a["ambitions"], a["ambitions_by"], a["hard"]], [true, 2, false], "5 LP from the score: the Ambitions")
	_eq(D.award_blocker(a, "hard", "none"), "a Hard run before Hard was unlocked", "still no Hard")
	_eq(D.award_blocker(a, "normal", "trade"), "", "an Ambition award is allowed now")
	a = D.achievements_after(a, 3, 0, "none")
	_eq(a["hard"], false, "an incomplete or absent Ambition opens nothing")
	a = D.achievements_after(a, 4, 1, "trade")
	_eq([a["hard"], a["hard_by"]], [true, 4], "a completed Ambition opens Hard")
	a = D.achievements_after(a, 5, 0, "none")
	_eq([a["ambitions"], a["ambitions_by"], a["hard"], a["hard_by"]], [true, 2, true, 4], "permanent: later runs change nothing")
	var both := D.achievements_after(D.no_achievements(), 1, 9, "none")
	_eq(both["hard"], false, "one award cannot open both in a single step without an Ambition")
	var view := D.achievements_view(a)
	_eq([view.size(), view[0]["id"], view[0]["by"], view[1]["id"], view[1]["unlocked"]], [2, "ambitions", 2, "hard", true], "the Legacy Achievements view")
	_check(str(view[0]["requirement"]).contains("5 Legacy Points") and str(view[1]["requirement"]).contains("Tier I"), "requirements shown")
