extends SceneTree
## P19 Ambitions, pure (domain/p19_ambitions.gd), no storage and no economy:
## the exact catalogue (four families, three tiers, +1/+2/+3 LP), the
## selection rules, the unlock ladder, every family's month rule and streak
## edges on synthetic Chronicle rows (exact thresholds, breaks, overthrown
## months, unsupplied trade gains, imports of each good, Planks, the tier in
## force at a Seal), completion secured through later decline, the fold
## carry equal to the unfolded derivation, progress tampering detected and
## the record and award fields.
const A := preload("res://domain/p19_ambitions.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_test_catalogue()
	_test_unlocks()
	_test_decide()
	_test_thriving()
	_test_local()
	_test_trade()
	_test_specialization()
	_test_higher_tiers()
	_test_secured()
	_test_fold_carry()
	_test_progress_errors()
	_test_block_errors()
	_test_records()
	print("test_p19_ambitions: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + label)


func _eq(actual: Variant, expected: Variant, label: String) -> void:
	_check(JSON.stringify(actual, "", true) == JSON.stringify(expected, "", true), "%s (expected %s, got %s)" % [label, expected, actual])


## A synthetic Chronicle row with exactly the fields the Ambitions read.
func _row(survived: bool = true, supplied: bool = true, population: int = 100, worked: int = 80, bought: Dictionary = {},
		planks_bought: int = 0, earned: int = 0, paid: int = 0) -> Dictionary:
	var b := {"food": 0, "stone": 0, "wood": 0}
	b.merge(bought, true)
	return {"population": population, "supplied": supplied, "survived": survived, "worked": worked,
		"trade": {"bought": b, "earned": earned, "paid": paid, "sold": {"food": 0, "stone": 0, "wood": 0}},
		"works": {"planks_bought": planks_bought, "plank_earned": 0, "plank_paid": 0}}


func _chosen(family: String, tier: int) -> Dictionary:
	var block := A.open_block({"local": 3, "specialization": 3, "thriving": 3, "trade": 3})
	block["status"] = "chosen"
	block["family"] = family
	block["tier"] = tier
	return block


func _run(block: Dictionary, rows: Array, history: Array = []) -> Dictionary:
	return A.progress_of(block, rows, 0, history)


func _rows(n: int, row: Dictionary) -> Array:
	var out := []
	for i in n:
		out.append(row.duplicate(true))
	return out


func _test_catalogue() -> void:
	_eq(A.FAMILIES, ["thriving", "local", "trade", "specialization"], "four distinct goals")
	_eq(A.REWARD_LP, [1, 2, 3], "+1/+2/+3 LP")
	_eq(A.TARGETS["thriving"], [{"months": 6, "residents": 60}, {"months": 9, "residents": 100}, {"months": 12, "residents": 150}], "thriving targets")
	_eq(A.TARGETS["local"], [{"months": 6, "worked": 30}, {"months": 9, "worked": 45}, {"months": 9, "worked": 65}], "local targets")
	_eq(A.TARGETS["trade"], [{"coin": 150}, {"coin": 200}, {"coin": 350}], "trade targets")
	_eq(A.TARGETS["specialization"], [{"months": 6, "tier": 1}, {"months": 6, "tier": 2}, {"months": 6, "tier": 3}], "specialization targets")
	for f in A.FAMILIES:
		for t in [1, 2, 3]:
			_eq(A.reward_lp(f, t), t, "%s %d reward" % [f, t])
			_check(not A.target_text(f, t).is_empty(), "%s %d has a target text" % [f, t])
			_check(not A.target_of(f, t).is_empty(), "%s %d has a target" % [f, t])
		_check(A.target_of(f, 0).is_empty() and A.target_of(f, 4).is_empty(), f + ": no tier 0 or 4")
		_check(A.LABELS.has(f) and A.TRADEOFFS.has(f) and A.SUMMARIES.has(f) and A.DEPENDS.has(f), f + ": label, trade-off, summary and dependencies")
	_eq(A.reward_lp("none", 1), 0, "no reward without an Ambition")
	_eq(A.reward_lp("thriving", 4), 0, "no tier IV")
	var options := A.options(A.all_tier_one())
	_eq(options.size(), 4, "four options")
	for o in options:
		_eq([o["tiers"][0]["unlocked"], o["tiers"][1]["unlocked"], o["tiers"][2]["unlocked"]], [true, false, false], o["family"] + ": only Tier I open at first")
	var ladder := A.options({"local": 1, "specialization": 1, "thriving": 3, "trade": 2})
	_eq([ladder[0]["tiers"][2]["unlocked"], ladder[2]["tiers"][1]["unlocked"], ladder[2]["tiers"][2]["unlocked"]], [true, true, false], "open tiers shown")


func _test_unlocks() -> void:
	_eq(A.normal_unlocked({}), A.all_tier_one(), "a missing snapshot is all Tier I")
	_eq(A.normal_unlocked({"thriving": 0}), {}, "tier 0 refused")
	_eq(A.normal_unlocked({"trade": 4}), {}, "tier 4 refused")
	var u := A.all_tier_one()
	u = A.unlocks_after(u, "thriving", 1)
	_eq(u["thriving"], 2, "completing I opens II")
	u = A.unlocks_after(u, "thriving", 1)
	_eq(u["thriving"], 2, "completing I again opens nothing more")
	u = A.unlocks_after(u, "thriving", 2)
	_eq(u["thriving"], 3, "completing II opens III")
	u = A.unlocks_after(u, "thriving", 3)
	_eq(u["thriving"], 3, "III is the highest tier")
	u = A.unlocks_after(u, "thriving", 1)
	_eq(u["thriving"], 3, "a lower completion never lowers an unlock")
	_eq([u["local"], u["trade"], u["specialization"]], [1, 1, 1], "other families unchanged")
	_eq(A.unlocks_after(u, "none", 1), u, "no Ambition unlocks nothing")


func _test_decide() -> void:
	var block := A.open_block(A.all_tier_one())
	_check(A.is_pending(block) and A.validate_block(block).is_empty(), "a pending opening block is valid")
	var errors: Array[String] = []
	var chosen := A.decide(block, "choose", "trade", 1, errors)
	_eq([chosen.get("status"), chosen.get("family"), chosen.get("tier")], ["chosen", "trade", 1], "choose trade I")
	_check(A.validate_block(chosen).is_empty(), "the chosen block is valid")
	errors.clear()
	_check(A.decide(block, "choose", "trade", 2, errors).is_empty() and not errors.is_empty(), "a locked tier is refused")
	errors.clear()
	_check(A.decide(block, "choose", "fame", 1, errors).is_empty(), "an unknown family is refused")
	errors.clear()
	_check(A.decide(block, "choose", "trade", 0, errors).is_empty(), "tier 0 is refused")
	errors.clear()
	_check(A.decide(block, "decline", "trade", 1, errors).is_empty(), "a decline naming an Ambition is refused")
	errors.clear()
	_check(A.decide(block, "maybe", "none", 0, errors).is_empty(), "an unknown action is refused")
	errors.clear()
	var declined := A.decide(block, "decline", "none", 0, errors)
	_eq(declined.get("status"), "declined", "No Ambition")
	errors.clear()
	_check(A.decide(chosen, "choose", "thriving", 1, errors).is_empty() and A.decide(declined, "choose", "thriving", 1, errors).is_empty(),
		"a decision is irrevocable")
	var open3 := A.open_block({"local": 1, "specialization": 1, "thriving": 3, "trade": 1})
	errors.clear()
	_eq(A.decide(open3, "choose", "thriving", 2, errors).get("tier"), 2, "a lower open tier may be chosen")
	errors.clear()
	_eq(A.decide(open3, "choose", "thriving", 3, errors).get("tier"), 3, "the highest open tier")


func _test_thriving() -> void:
	var b := _chosen("thriving", 1)
	var good := _row(true, true, 60)
	var p := _run(b, _rows(5, good))
	_eq([p["value"], p["complete_month"]], [5, 0], "five months are not six")
	p = _run(b, _rows(6, good))
	_eq([p["value"], p["best"], p["complete_month"], p["months"]], [6, 6, 6, 6], "six fully supplied months at exactly 60 residents")
	var rows := _rows(5, good)
	rows.append(_row(true, true, 59))
	rows.append_array(_rows(6, good))
	p = _run(b, rows)
	_eq([p["complete_month"], p["best"]], [12, 6], "59 residents breaks the streak; complete at month 12")
	rows = _rows(5, good)
	rows.append(_row(true, false, 80))
	rows.append_array(_rows(5, good))
	p = _run(b, rows)
	_eq([p["value"], p["best"], p["complete_month"]], [5, 5, 0], "an unsupplied month breaks the streak")
	rows = _rows(5, good)
	rows.append(_row(false, true, 80))
	p = _run(b, rows)
	_eq([p["value"], p["months"], p["complete_month"]], [5, 5, 0], "an overthrown month never counts")
	_eq(_run(A.open_block(A.all_tier_one()), _rows(12, good)), A.zero_progress(), "no progress while pending")
	var declined := A.open_block(A.all_tier_one())
	declined["status"] = "declined"
	_eq(_run(declined, _rows(12, good)), A.zero_progress(), "no progress without an Ambition")


func _test_local() -> void:
	var b := _chosen("local", 1)
	var good := _row(true, true, 40, 30)
	_eq(_run(b, _rows(6, good))["complete_month"], 6, "six supplied months, 30 workers, nothing bought")
	_eq(_run(b, _rows(6, _row(true, true, 40, 29)))["complete_month"], 0, "29 workers do not count")
	for good_id in ["food", "stone", "wood"]:
		var rows := _rows(5, good)
		rows.append(_row(true, true, 40, 50, {good_id: 1}))
		rows.append(good)
		_eq(_run(b, rows)["value"], 1, "importing one %s breaks the streak" % good_id)
	var planks := _rows(5, good)
	planks.append(_row(true, true, 40, 50, {}, 1))
	_eq(_run(b, planks)["value"], 0, "importing Planks breaks the streak")
	var exports := _rows(6, _row(true, true, 40, 30, {}, 0, 90, 0))
	_eq(_run(b, exports)["complete_month"], 6, "exports are allowed")
	_eq(_run(b, _rows(6, _row(true, false, 40, 30)))["complete_month"], 0, "an unsupplied month never qualifies")


func _test_trade() -> void:
	var b := _chosen("trade", 1)
	_eq(_run(b, _rows(5, _row(true, true, 40, 30, {}, 0, 40, 10)))["value"], 150, "5 x (40 - 10) = 150 Coin")
	_eq(_run(b, _rows(5, _row(true, true, 40, 30, {}, 0, 40, 10)))["complete_month"], 5, "exactly 150 completes")
	_eq(_run(b, _rows(5, _row(true, true, 40, 30, {}, 0, 39, 10)))["complete_month"], 0, "145 does not")
	var rows := _rows(3, _row(true, true, 40, 30, {}, 0, 40, 0))
	rows.append(_row(true, false, 40, 30, {}, 0, 500, 0))
	_eq([_run(b, rows)["value"], _run(b, rows)["complete_month"]], [120, 0], "a gain in a month that is not fully supplied adds nothing")
	rows.append(_row(true, true, 40, 30, {}, 0, 30, 0))
	_eq([_run(b, rows)["value"], _run(b, rows)["complete_month"]], [150, 5], "150 at month 5 completes")
	rows = [_row(true, false, 40, 30, {"food": 5}, 0, 0, 50)]
	_eq(_run(b, rows)["value"], -50, "a loss in an unsupplied month always counts")
	rows = [_row(true, true, 40, 30, {"wood": 10}, 0, 0, 80), _row(true, true, 40, 30, {}, 0, 60, 0)]
	var p := _run(b, rows)
	_eq([p["value"], p["best"]], [-20, 0], "importing to export again pays the import first (round trip loses)")
	rows = _rows(3, _row(true, true, 40, 30, {}, 0, 40, 0))
	rows.append(_row(false, true, 40, 30, {}, 0, 900, 0))
	_eq(_run(b, rows)["value"], 120, "the overthrown month's trade never counts")


func _history(months: Array, card: String = "farm") -> Array:
	var out := []
	for m in months:
		out.append({"chosen": card, "month": m})
	return out


func _test_specialization() -> void:
	var b := _chosen("specialization", 1)
	# Four Agricultural cards: three in month 1, the fourth in month 3.
	var history := _history([1, 1, 1, 3])
	var steps := A.spec_steps(history)
	_eq(steps, [[1, 0], [1, 0], [1, 0], [3, 1]], "tier I at the fourth Agricultural card")
	_eq([A.spec_tier_at(steps, 2), A.spec_tier_at(steps, 3), A.spec_tier_at(steps, 9)], [0, 1, 1], "the tier in force at a Seal")
	var good := _row(true, true, 40, 30)
	var p := _run(b, _rows(8, good), history)
	_eq([p["value"], p["complete_month"]], [6, 8], "months 3..8 at tier I complete tier I in month 8")
	p = _run(b, _rows(7, good), history)
	_eq([p["value"], p["complete_month"]], [5, 0], "five months at tier I")
	var mixed := _history([1, 1, 1], "farm")
	mixed.append_array(_history([2, 2, 2, 2], "logging_camp"))
	_eq(A.spec_tier_at(A.spec_steps(mixed), 2), 1, "the first identity to reach four is the Primary")
	var rows := _rows(4, good)
	rows.append(_row(true, false, 40, 30))
	rows.append_array(_rows(6, good))
	_eq(_run(b, rows, _history([1, 1, 1, 1]))["complete_month"], 11, "an unsupplied month restarts the streak")
	_eq(_run(_chosen("specialization", 2), _rows(12, good), _history([1, 1, 1, 1, 1, 1]))["value"], 0, "six cards are below tier II")
	var seven := _history([1, 1, 1, 1, 1, 1, 4])
	_eq(_run(_chosen("specialization", 2), _rows(12, good), seven)["complete_month"], 9, "tier II from month 4: complete at month 9")


func _test_higher_tiers() -> void:
	var t2 := _run(_chosen("thriving", 2), _rows(9, _row(true, true, 100)))
	_eq(t2["complete_month"], 9, "thriving II: 9 months at 100")
	_eq(_run(_chosen("thriving", 2), _rows(9, _row(true, true, 99)))["complete_month"], 0, "thriving II: 99 residents do not count")
	_eq(_run(_chosen("thriving", 3), _rows(12, _row(true, true, 150)))["complete_month"], 12, "thriving III: 12 months at 150")
	_eq(_run(_chosen("thriving", 3), _rows(11, _row(true, true, 150)))["complete_month"], 0, "thriving III: 11 months are not 12")
	_eq(_run(_chosen("local", 2), _rows(9, _row(true, true, 40, 45)))["complete_month"], 9, "local II: 9 months at 45 workers")
	_eq(_run(_chosen("local", 3), _rows(9, _row(true, true, 40, 65)))["complete_month"], 9, "local III: 9 months at 65 workers")
	_eq(_run(_chosen("local", 3), _rows(12, _row(true, true, 40, 64)))["complete_month"], 0, "local III: 64 workers do not count")
	_eq(_run(_chosen("local", 3), _rows(8, _row(true, true, 40, 65)))["complete_month"], 0, "local III: 8 months are not 9")
	_eq(_run(_chosen("trade", 2), _rows(4, _row(true, true, 40, 30, {}, 0, 50, 0)))["complete_month"], 4, "trade II: 200 Coin")
	_eq(_run(_chosen("trade", 3), _rows(7, _row(true, true, 40, 30, {}, 0, 50, 0)))["complete_month"], 7, "trade III: 350 Coin")
	_eq(_run(_chosen("trade", 3), _rows(6, _row(true, true, 40, 30, {}, 0, 50, 0)))["complete_month"], 0, "trade III: 300 Coin is not enough")
	var ten := _history([1, 1, 1, 1, 1, 1, 1, 1, 1, 2])
	_eq(_run(_chosen("specialization", 3), _rows(7, _row()), ten)["complete_month"], 7, "specialization III: 10 points from month 2, six months")


func _test_secured() -> void:
	var b := _chosen("thriving", 1)
	var rows := _rows(6, _row(true, true, 60))
	rows.append_array(_rows(10, _row(true, false, 10)))
	var p := _run(b, rows)
	_eq([p["complete_month"], p["value"], p["best"], p["months"]], [6, 6, 6, 6], "complete at month 6; later decline changes nothing")
	var trade := _chosen("trade", 1)
	rows = _rows(5, _row(true, true, 40, 30, {}, 0, 30, 0))
	rows.append_array(_rows(5, _row(true, true, 40, 30, {"food": 20}, 0, 0, 200)))
	p = _run(trade, rows)
	_eq([p["complete_month"], p["value"]], [5, 150], "a completed trade total is secured through later losses")
	var timeline := A.timeline(b, _rows(8, _row(true, true, 60)), 0, [])
	_eq(timeline.size(), 8, "one timeline entry per row")
	_eq([timeline[5]["complete"], timeline[6]["counts"], timeline[0]["qualifies"]], [true, false, true], "the timeline marks completion and stops counting")


func _test_fold_carry() -> void:
	for family in A.FAMILIES:
		var b := _chosen(family, 3)
		var rows := []
		for i in 300:
			var supplied := i % 23 != 7
			rows.append(_row(true, supplied, 120 + i % 40, 40 + i % 30, {"food": 1} if i % 31 == 0 else {}, 0, 7 + i % 5, 3))
		var history := _history([1, 1, 1, 1, 1, 1, 1, 1, 1, 50])
		var whole := A.progress_of(b, rows, 0, history)
		var folded := b.duplicate(true)
		for i in 60:
			folded = A.fold_carry(folded, rows[i], i + 1, history)
		_eq(A.progress_of(folded, rows.slice(60), 60, history), whole, family + ": carry of 60 folded rows + 240 rows = the whole history")
		_check(A.progress_errors(whole, family, 3, family).is_empty(), family + ": derived progress is consistent")


func _test_progress_errors() -> void:
	_check(not A.progress_errors({"best": 6, "complete_month": 0, "months": 6, "value": 6}, "thriving", 1, "p").is_empty(), "a met streak must be complete")
	_check(not A.progress_errors({"best": 5, "complete_month": 5, "months": 5, "value": 5}, "thriving", 1, "p").is_empty(), "complete below the target")
	_check(not A.progress_errors({"best": 3, "complete_month": 0, "months": 2, "value": 3}, "thriving", 1, "p").is_empty(), "a streak longer than its months")
	_check(not A.progress_errors({"best": 2, "complete_month": 0, "months": 5, "value": 3}, "thriving", 1, "p").is_empty(), "best below value")
	_check(not A.progress_errors({"best": 160, "complete_month": 0, "months": 5, "value": 160}, "trade", 1, "p").is_empty(), "a met total must be complete")
	_check(not A.progress_errors({"best": 200, "complete_month": 5, "months": 5, "value": 160}, "trade", 1, "p").is_empty(), "a trade completion is its first total")
	_check(A.progress_errors({"best": 0, "complete_month": 0, "months": 3, "value": -40}, "trade", 1, "p").is_empty(), "a negative total is allowed")
	_check(not A.progress_errors({"best": 1, "complete_month": 0, "months": 1, "value": 1}, "none", 0, "p").is_empty(), "progress without an Ambition")


func _test_block_errors() -> void:
	var b := _chosen("thriving", 1)
	_check(A.validate_block(b).is_empty(), "a chosen block validates")
	var locked := A.open_block(A.all_tier_one())
	locked["status"] = "chosen"
	locked["family"] = "thriving"
	locked["tier"] = 2
	_check(not A.validate_block(locked).is_empty(), "a chosen tier above the snapshot is refused")
	var named := A.open_block(A.all_tier_one())
	named["family"] = "trade"
	_check(not A.validate_block(named).is_empty(), "a pending block names no family")
	var carried := A.open_block(A.all_tier_one())
	carried["carry"]["months"] = 1
	_check(not A.validate_block(carried).is_empty(), "no carry while pending")
	var rules := _chosen("trade", 1)
	rules["rules"] = "p19_ambition_v0"
	_check(not A.validate_block(rules).is_empty(), "unknown rules refused")
	var status := _chosen("trade", 1)
	status["status"] = "done"
	_check(not A.validate_block(status).is_empty(), "unknown status refused")
	var extra := _chosen("trade", 1)
	extra["bonus"] = 1
	_check(not A.validate_block(extra).is_empty(), "exact keys only")


func _test_records() -> void:
	var b := _chosen("thriving", 2)
	var fields := A.record_fields(b, {"best": 9, "complete_month": 14, "months": 14, "value": 9})
	_eq(fields, {"ambition": "thriving", "ambition_complete": true, "ambition_month": 14, "ambition_tier": 2}, "record fields of a completed Ambition")
	var record := fields.duplicate()
	record["survived"] = 20
	_check(A.record_field_errors(record).is_empty(), "a completed record is consistent")
	_eq(A.award_fields(record), {"ambition": "thriving", "ambition_lp": 2, "ambition_tier": 2}, "+2 LP for tier II")
	record["survived"] = 13
	_check(not A.record_field_errors(record).is_empty(), "completed after the last survived month")
	var none := A.record_fields(A.open_block(A.all_tier_one()), A.zero_progress())
	_eq(none, {"ambition": "none", "ambition_complete": false, "ambition_month": 0, "ambition_tier": 0}, "no Ambition")
	none["survived"] = 3
	_eq(A.award_fields(none), {"ambition": "none", "ambition_lp": 0, "ambition_tier": 0}, "no reward")
	var open := A.record_fields(_chosen("trade", 1), {"best": 40, "complete_month": 0, "months": 9, "value": 12})
	open["survived"] = 9
	_eq(A.award_fields(open), {"ambition": "none", "ambition_lp": 0, "ambition_tier": 0}, "an incomplete Ambition earns nothing")
	_check(A.record_field_errors(open).is_empty(), "an incomplete Ambition record is consistent")
	var bad := open.duplicate()
	bad["ambition_month"] = 3
	_check(not A.record_field_errors(bad).is_empty(), "a month without completion")
	var tier := none.duplicate()
	tier["ambition_tier"] = 1
	_check(not A.record_field_errors(tier).is_empty(), "no Ambition has no tier")
