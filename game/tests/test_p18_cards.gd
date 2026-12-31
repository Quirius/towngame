extends SceneTree
## P18 milestone cards, pure domain (domain/p18_cards.gd and
## domain/p18_progression.gd): the catalogue, the milestone thresholds, the
## tier gates, odds and caps, eligibility (one upgrade per building, single-use
## technologies, the reroll reserve), the claimed ledger and building
## targets, the deterministic draw (three distinct eligible cards, a basic
## card in every hand, rerolls avoiding seen cards, anti-starvation over long
## runs, bounded and never exclusive affinity weighting), the block lifecycle
## (opening offer, queue, loss and recovery, rerolls) and its replay refusing
## every tampered part. No month, no storage.
const Cards := preload("res://domain/p18_cards.gd")
const Prog := preload("res://domain/p18_progression.gd")
const Geo := preload("res://domain/p16_geography.gd")

const ORIGIN := 40

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_test_catalogue()
	_test_thresholds()
	_test_tiers()
	_test_eligibility()
	_test_apply()
	_test_draw()
	_test_rerolls()
	_test_anti_starvation()
	_test_weighting()
	_test_block_lifecycle()
	_test_block_tampering()
	_test_progression()
	print("test_p18_cards: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + label)


func _eq(actual: Variant, expected: Variant, label: String) -> void:
	_check(JSON.stringify(actual, "", true) == JSON.stringify(expected, "", true), "%s (expected %s, got %s)" % [label, expected, actual])


func _ledger(progression: Dictionary = {}) -> Dictionary:
	return Cards.empty_ledger(progression if not progression.is_empty() else Prog.empty_ranks())


func _region() -> Dictionary:
	return Geo.region("plains", "rich_soil")


func _test_catalogue() -> void:
	var ids := Cards.card_ids()
	var seen := {}
	for c in Cards.CATALOGUE:
		var id: String = c["id"]
		_check(not seen.has(id), id + ": unique id")
		seen[id] = true
		_check(Cards.TIERS.has(c["tier"]) and Cards.TYPES.has(c["type"]) and Cards.AFFINITIES.has(c["affinity"]), id + ": known tier, type, affinity")
		_check(Cards.LABELS.has(id), id + ": has a label")
		_check(int(c["weight"]) >= 1 and int(c["max"]) >= 0, id + ": weight and limit in range")
		if c["basic"]:
			_check(c["tier"] == "common" and int(c["max"]) == 0 and c["affinity"] != "civic", id + ": a basic card is a repeatable Common")
		match c["type"]:
			"building", "upgrade":
				_check(Cards.BUILDING_KINDS.has(c["kind"]), id + ": raises a known building counter")
				_check((c["type"] == "upgrade") == Cards.UPGRADE_BASES.has(c["kind"]), id + ": upgrades are the one-per-building kinds")
			"technology":
				_check(Cards.TECH_EFFECTS.has(id) and int(c["max"]) == 1 and Cards.TEXT.has(id), id + ": a single-use technology with effects and text")
			"reroll":
				_check(Cards.REROLL_AMOUNT.has(id) and int(c["max"]) >= 1, id + ": a limited reroll card")
			"fortune":
				_check(Cards.FORTUNE_ODDS.has(id) and int(c["max"]) == 1, id + ": a single tier-odds card")
	for id in Cards.TECH_EFFECTS:
		_check(Cards.card(id).get("type", "") == "technology", "%s: effects belong to a technology" % id)
	_check(not ids.has("scholars_hall") and not Cards.BUILDING_KINDS.has("scholars_hall"), "no Scholar's Hall card")
	_eq(Cards.basic_ids(), ["farm", "logging_camp", "quarry", "granary", "stockyard", "market", "cottages"], "seven basic cards")
	# Every non-civic affinity has a card in every tier (so no route is closed).
	for tier in Cards.TIERS:
		for aff in Cards.AFFINITIES:
			if aff == "civic":
				continue
			var found := false
			for c in Cards.CATALOGUE:
				found = found or (c["tier"] == tier and c["affinity"] == aff)
			_check(found, "%s has a %s card" % [aff, tier])
	for kind in ["farm", "logging_camp", "quarry", "granary", "stockyard", "market", "sawmill", "infirmary", "market_upgrade",
			"irrigation_works", "granary_upgrade"]:
		_check(ids.has(kind), kind + ": in the catalogue")


func _test_thresholds() -> void:
	_eq(Cards.thresholds(ORIGIN, 0, 20), [40, 50, 60, 70, 80, 90, 100, 112, 124, 136, 148, 160, 172, 184, 196, 208, 222, 236, 250, 264],
		"rank 0 milestones")
	_eq(Cards.thresholds(ORIGIN, 3, 12), [40, 47, 54, 61, 68, 75, 82, 89, 96, 103, 112, 121], "rank 3 milestones")
	_eq([Cards.base_spacing(99), Cards.base_spacing(100), Cards.base_spacing(199), Cards.base_spacing(200), Cards.base_spacing(300),
		Cards.base_spacing(400), Cards.base_spacing(500), Cards.base_spacing(5000)], [10, 12, 12, 14, 16, 18, 20, 20], "spacing widens to 20")
	_eq(Cards.spacing(50, 3), 7, "pace 3 below 100")
	_eq(Cards.spacing(50, 9), Cards.SPACING_MIN, "never below the minimum")
	_eq(Cards.threshold_at(16, ORIGIN, 0), 222, "threshold_at matches the sequence")
	var t := Cards.thresholds(ORIGIN, 0, 200)
	for i in range(1, t.size()):
		var gap: int = int(t[i]) - int(t[i - 1])
		_check(gap >= Cards.SPACING_MIN and gap <= Cards.SPACING_MAX, "gap %d in range" % i)


func _test_tiers() -> void:
	var ledger := _ledger()
	var none := Prog.empty_ranks()
	_eq(Cards.tier_odds(59, ledger, none), {"advanced": 0, "exceptional": 0}, "below the Advanced gate")
	_eq(Cards.tier_odds(60, ledger, none), {"advanced": 20, "exceptional": 0}, "Advanced from 60")
	_eq(Cards.tier_odds(120, ledger, none), {"advanced": 20, "exceptional": 6}, "Exceptional from 120")
	var fortune := {"fortune": 3, "pace": 0, "rerolls": 0}
	_eq(Cards.tier_odds(59, ledger, fortune), {"advanced": 0, "exceptional": 0}, "Fortune never bypasses a gate")
	_eq(Cards.tier_odds(120, ledger, fortune), {"advanced": 26, "exceptional": 9}, "Fortune rank 3")
	var patron: Dictionary = Cards.apply(ledger, "patronage")["ledger"]
	_eq(Cards.tier_odds(120, patron, fortune), {"advanced": 30, "exceptional": 11}, "Fortune and Patronage")
	_eq(Cards.tier_odds(100, patron, fortune), {"advanced": 30, "exceptional": 0}, "Patronage keeps the Exceptional gate")
	var huge := ledger.duplicate(true)
	huge["odds"] = {"advanced": 90, "exceptional": 90}
	_eq(Cards.tier_odds(500, huge, fortune), {"advanced": 35, "exceptional": 12}, "odds are capped")
	var odds := {"advanced": 20, "exceptional": 6}
	_eq([Cards.tier_of_roll(0, odds), Cards.tier_of_roll(5, odds), Cards.tier_of_roll(6, odds), Cards.tier_of_roll(25, odds),
		Cards.tier_of_roll(26, odds), Cards.tier_of_roll(99, odds)], ["exceptional", "exceptional", "advanced", "advanced", "common", "common"],
		"tier roll bands")


func _test_eligibility() -> void:
	var ledger := _ledger()
	_check(not Cards.blocker("market_upgrade", ledger, 100).is_empty(), "no Market upgrade without a Market")
	_check(not Cards.blocker("irrigation_works", ledger, 100).is_empty(), "no Irrigation works without a Farm")
	_check(Cards.blocker("farm", ledger, 40).is_empty(), "a Farm is always eligible")
	_check(not Cards.blocker("crop_rotation", ledger, 50).is_empty(), "an Advanced card is gated below 60")
	_check(Cards.blocker("crop_rotation", ledger, 60).is_empty(), "and eligible from 60")
	_check(not Cards.blocker("royal_charter", ledger, 119).is_empty(), "an Exceptional card is gated below 120")
	var farmed: Dictionary = Cards.apply(ledger, "farm")["ledger"]
	_check(Cards.blocker("irrigation_works", farmed, 60).is_empty(), "Irrigation works with a Farm")
	var irrigated: Dictionary = Cards.apply(farmed, "irrigation_works")["ledger"]
	_check(not Cards.blocker("irrigation_works", irrigated, 60).is_empty(), "one Irrigation works per Farm")
	var two: Dictionary = Cards.apply(irrigated, "farm")["ledger"]
	_check(Cards.blocker("irrigation_works", two, 60).is_empty(), "the second Farm can be irrigated")
	var tech: Dictionary = Cards.apply(ledger, "timber_framing")["ledger"]
	_check(not Cards.blocker("timber_framing", tech, 40).is_empty(), "a technology is claimed once")
	var mills := ledger
	for i in 3:
		mills = Cards.apply(mills, "sawmill")["ledger"]
	_check(not Cards.blocker("sawmill", mills, 40).is_empty(), "at most three Sawmills from cards")
	var surveyed: Dictionary = Cards.apply(Cards.apply(ledger, "surveyors")["ledger"], "surveyors")["ledger"]
	_check(not Cards.blocker("surveyors", surveyed, 40).is_empty(), "Surveyors' report twice per run")
	var full := ledger.duplicate(true)
	full["rerolls"] = Cards.REROLL_HELD_MAX
	_check(not Cards.blocker("surveyors", full, 40).is_empty(), "no reroll card while the reserve is full")
	full["rerolls"] = Cards.REROLL_HELD_MAX - 1
	_check(not Cards.blocker("royal_charter", full, 130).is_empty() and Cards.blocker("surveyors", full, 40).is_empty(),
		"a reroll card never overfills the reserve")
	_check(not Cards.blocker("unknown_card", ledger, 40).is_empty(), "unknown cards are never eligible")


func _test_apply() -> void:
	var ledger := _ledger()
	var a := Cards.apply(ledger, "farm")
	_eq([a["target"], a["ledger"]["built"]["farm"], a["ledger"]["claims"]["farm"], a["ledger"]["affinity"]["agriculture"]], [1, 1, 1, 1],
		"Farm #1")
	var b := Cards.apply(a["ledger"], "farm")
	_eq(b["target"], 2, "Farm #2")
	var c := Cards.apply(b["ledger"], "irrigation_works")
	_eq([c["target"], c["ledger"]["built"]["irrigation_works"]], [1, 1], "the first Farm is irrigated")
	_eq(Cards.apply(c["ledger"], "irrigation_works")["target"], 2, "then the second")
	_eq(Cards.apply(ledger, "cottages")["ledger"]["homes"], Cards.HOMES_PER_COTTAGE, "a Cottage row adds homes")
	var t: Dictionary = Cards.apply(Cards.apply(ledger, "timber_framing")["ledger"], "crop_rotation")["ledger"]
	_eq(t["technologies"], ["crop_rotation", "timber_framing"], "technologies are a sorted set")
	_eq(Cards.apply(ledger, "royal_charter")["ledger"]["rerolls"], int(ledger["rerolls"]) + 2, "Royal charter adds two rerolls")
	_eq(ledger["claims"]["farm"], 0, "apply never changes its input")
	_eq(_ledger({"fortune": 0, "pace": 0, "rerolls": 3})["rerolls"], 4, "starting rerolls with Second survey 3")


func _test_draw() -> void:
	var region := _region()
	var prog := Prog.empty_ranks()
	var basics := Cards.basic_ids()
	var ledger := _ledger()
	for serial in range(1, 41):
		for index in 12:
			var threshold := Cards.threshold_at(index, ORIGIN, 0)
			var hand := Cards.draw_hand(serial, index, 0, threshold, ledger, region, prog, [])
			var label := "run %d offer %d" % [serial, index]
			_check(hand.size() == Cards.HAND_SIZE, label + ": three cards")
			var distinct := {}
			var has_basic := false
			for id in hand:
				distinct[id] = true
				has_basic = has_basic or basics.has(id)
				_check(Cards.blocker(id, ledger, threshold).is_empty(), label + ": %s is eligible" % id)
			_check(distinct.size() == hand.size(), label + ": distinct cards")
			_check(has_basic, label + ": a basic card")
			_eq(hand, Cards.ordered(hand), label + ": catalogue order")
			_eq(Cards.draw_hand(serial, index, 0, threshold, ledger, region, prog, []), hand, label + ": the same draw again")
	_eq(Cards.draw_hand(0, 0, 0, 40, ledger, region, prog, []), [], "run 0 has no draw")
	_eq(Cards.draw_hand(1, Cards.HISTORY_MAX, 0, 40, ledger, region, prog, []), [], "beyond the offer limit")
	_eq(Cards.draw_hand(1, 0, Cards.HANDS_MAX, 40, ledger, region, prog, []), [], "beyond the hand limit")
	var seeds := {}
	for serial in [1, 2, 999999]:
		for index in [0, 1, Cards.HISTORY_MAX - 1]:
			for hand_no in Cards.HANDS_MAX:
				seeds[Cards.draw_seed(serial, index, hand_no)] = true
	_eq(seeds.size(), 3 * 3 * Cards.HANDS_MAX, "every run, offer and hand has its own seed")


func _test_rerolls() -> void:
	var region := _region()
	var prog := Prog.empty_ranks()
	var ledger := _ledger()
	for serial in range(1, 31):
		var seen := []
		for h in 4:
			var hand := Cards.draw_hand(serial, 0, h, ORIGIN, ledger, region, prog, seen)
			_check(hand.size() == 3, "run %d hand %d: three cards" % [serial, h])
			var basic := false
			for id in hand:
				basic = basic or Cards.basic_ids().has(id)
			_check(basic, "run %d hand %d: still a basic card" % [serial, h])
			if h <= 2:
				var overlap := 0
				for id in hand:
					if seen.has(id):
						overlap += 1
				# 12 eligible Commons at the opening: three hands never repeat a card.
				_check(overlap == 0, "run %d hand %d: no discarded card returns" % [serial, h])
			for id in hand:
				if not seen.has(id):
					seen.append(id)


func _test_anti_starvation() -> void:
	var basics := Cards.basic_ids()
	for region in Geo.all_regions():
		for serial in [1, 7, 42, 1250]:
			var prog := {"fortune": serial % 4, "pace": serial % 3, "rerolls": 0}
			var ledger := Cards.empty_ledger(prog)
			var ts := Cards.thresholds(ORIGIN, prog["pace"], Cards.HISTORY_MAX)
			var ok := true
			for index in Cards.HISTORY_MAX:
				var hand := Cards.draw_hand(serial, index, 0, ts[index], ledger, region, prog, [])
				var basic := false
				for id in hand:
					basic = basic or basics.has(id)
				if hand.size() != 3 or not basic:
					ok = false
					break
				ledger = Cards.apply(ledger, hand[(index * 7 + serial) % 3])["ledger"]
			_check(ok, "%s run %d: %d offers, each with three cards and a basic card" % [Geo.region_key(region), serial, Cards.HISTORY_MAX])


func _test_weighting() -> void:
	var ledger := _ledger()
	var plains := Cards.region_affinities(Geo.region("plains", "rich_soil"))
	_eq(plains, ["agriculture"], "Rich soil plains favour agriculture")
	_eq(Cards.region_affinities(Geo.region("uplands", "rocky_ridge")), ["forestry", "mining"], "Rocky ridge uplands")
	_eq(Cards.region_affinities(Geo.region("crossroads", "sheltered_bend")), ["trade_craft", "preparedness"], "Sheltered bend crossroads")
	var many := ledger.duplicate(true)
	for a in Cards.AFFINITIES:
		many["affinity"][a] = 100
	for c in Cards.CATALOGUE:
		var bonus := Cards.bonus_pct(c, many, plains)
		_check(bonus <= Cards.REGION_BONUS_PCT + Cards.PICK_BONUS_MAX, "%s: bounded weight bonus" % c["id"])
		if c["affinity"] == "civic":
			_check(bonus == 0, "%s: civic cards are never weighted" % c["id"])
	_eq(Cards.bonus_pct(Cards.card("farm"), many, plains), 50, "region and pick bonus at most +50%")
	# Never exclusive: every non-civic affinity still appears in every region.
	for region in Geo.all_regions():
		var counts := {}
		for serial in range(1, 301):
			for id in Cards.draw_hand(serial, 9, 0, 136, ledger, region, Prog.empty_ranks(), []):
				var aff: String = Cards.card(id)["affinity"]
				counts[aff] = int(counts.get(aff, 0)) + 1
		for aff in Cards.AFFINITIES:
			if aff != "civic":
				_check(int(counts.get(aff, 0)) > 0, "%s: %s cards still appear" % [Geo.region_key(region), aff])


func _test_block_lifecycle() -> void:
	var region := _region()
	var prog := Prog.empty_ranks()
	var block := Cards.open_block(5, region, prog, ORIGIN)
	var offer := Cards.pending(block)
	_eq([offer["index"], offer["threshold"], offer["month"], (offer["hands"] as Array).size()], [0, ORIGIN, 1, 1], "the opening offer")
	_eq(block["next_threshold"], 50, "the next milestone")
	_check(Cards.validate_block(block, 5, region, ORIGIN).is_empty(), "the opening block replays")
	_check(not Cards.validate_block(block, 6, region, ORIGIN).is_empty(), "another run's block does not replay")
	var errors: Array[String] = []
	_check(Cards.same(Cards.after_month(block, 5, region, 60, 2)["offer"], block["offer"]), "a pending offer is never replaced")
	var hand: Array = offer["hands"][0]
	var chosen := Cards.choose(block, 5, region, hand[0], 1, errors)
	_check(not chosen.is_empty(), "the opening card is chosen: %s" % [errors])
	block = chosen["block"]
	_check(Cards.pending(block).is_empty() and (block["history"] as Array).size() == 1, "one choice, nothing pending")
	_check(Cards.choose(block, 5, region, hand[0], 1, errors).is_empty(), "no second claim of the same offer")
	_eq(Cards.after_month(block, 5, region, 49, 2), _merged(block, {"peak": 49}), "below the milestone: only the peak")
	var b2 := Cards.after_month(block, 5, region, 75, 2)
	_eq([Cards.pending(b2)["threshold"], b2["queue"], b2["next_threshold"], b2["peak"]], [50, [60, 70], 80, 75], "three milestones queued in order")
	_check(Cards.validate_block(b2, 5, region, ORIGIN).is_empty(), "the queued block replays")
	errors.clear()
	var b3: Dictionary = Cards.choose(b2, 5, region, (Cards.pending(b2)["hands"][0] as Array)[1], 2, errors)["block"]
	_eq([Cards.pending(b3)["threshold"], Cards.pending(b3)["index"], b3["queue"]], [60, 2, [70]], "the next queued milestone is drawn at once")
	var b4: Dictionary = Cards.choose(b3, 5, region, (Cards.pending(b3)["hands"][0] as Array)[2], 2, errors)["block"]
	var b5: Dictionary = Cards.choose(b4, 5, region, (Cards.pending(b4)["hands"][0] as Array)[0], 2, errors)["block"]
	_check(Cards.pending(b5).is_empty() and (b5["history"] as Array).size() == 4 and errors.is_empty(), "the queue resolved in the same month")
	_check(Cards.validate_block(b5, 5, region, ORIGIN).is_empty(), "the resolved block replays")
	var lost := Cards.after_month(b5, 5, region, 30, 3)
	_check(Cards.pending(lost).is_empty() and int(lost["peak"]) == 75, "a loss keeps the peak and offers nothing")
	var back := Cards.after_month(lost, 5, region, 75, 4)
	_check(Cards.pending(back).is_empty(), "recovering to an earlier peak repeats nothing")
	var more := Cards.after_month(back, 5, region, 80, 5)
	_eq(Cards.pending(more)["threshold"], 80, "only a new milestone is offered")
	_eq(Cards.commits(b5), 4, "four choices, four commits")
	# Rerolls.
	errors.clear()
	var rolled := Cards.reroll(more, 5, region, errors)
	_check(not rolled.is_empty() and (Cards.pending(rolled)["hands"] as Array).size() == 2, "a reroll adds a hand: %s" % [errors])
	_eq(rolled["ledger"]["rerolls"], int(more["ledger"]["rerolls"]) - 1, "and spends one reroll")
	_check(Cards.validate_block(rolled, 5, region, ORIGIN).is_empty(), "the rerolled block replays")
	_eq(Cards.commits(rolled), 5, "a reroll is a commit")
	var old_hand: Array = Cards.pending(rolled)["hands"][0]
	_check(Cards.choose(rolled, 5, region, old_hand[0], 5, errors).is_empty() or (Cards.pending(rolled)["hands"][1] as Array).has(old_hand[0]),
		"a discarded hand cannot be claimed")
	if int(rolled["ledger"]["rerolls"]) == 0:
		_check(Cards.reroll(rolled, 5, region, errors).is_empty(), "no reroll without a reroll left")
	# Heavy rerolling stops at the hand limit.
	var rich := Cards.open_block(9, region, {"fortune": 0, "pace": 0, "rerolls": 3}, ORIGIN)
	for i in 6:
		var next := Cards.reroll(rich, 9, region, errors)
		if next.is_empty():
			break
		rich = next
	_check((Cards.pending(rich)["hands"] as Array).size() <= Cards.HANDS_MAX and int(rich["ledger"]["rerolls"]) == 0, "rerolls are finite")
	_check(Cards.validate_block(rich, 9, region, ORIGIN).is_empty(), "every rerolled hand replays")


func _merged(block: Dictionary, changes: Dictionary) -> Dictionary:
	var out: Dictionary = block.duplicate(true)
	for k in changes:
		out[k] = changes[k]
	return out


func _test_block_tampering() -> void:
	var region := _region()
	var errors: Array[String] = []
	var block := Cards.open_block(3, region, Prog.empty_ranks(), ORIGIN)
	var hand: Array = Cards.pending(block)["hands"][0]
	block = Cards.choose(block, 3, region, hand[0], 1, errors)["block"]
	block = Cards.after_month(block, 3, region, 52, 2)
	var cases := {}
	var swapped := block.duplicate(true)
	var h: Array = swapped["offer"][0]["hands"][0]
	for id in Cards.basic_ids():
		if not h.has(id):
			h[0] = id
			break
	cases["a swapped card in the hand"] = swapped
	var forged := block.duplicate(true)
	forged["history"][0]["chosen"] = "royal_charter"
	cases["a chosen card that was never offered"] = forged
	var richer := block.duplicate(true)
	richer["ledger"]["rerolls"] = int(richer["ledger"]["rerolls"]) + 1
	cases["an extra reroll"] = richer
	var tech := block.duplicate(true)
	(tech["ledger"]["technologies"] as Array).append("timber_framing")
	cases["a technology without a card"] = tech
	var building := block.duplicate(true)
	building["ledger"]["built"]["market"] = int(building["ledger"]["built"]["market"]) + 1
	cases["a building without a card"] = building
	var erased := block.duplicate(true)
	(erased["history"] as Array).clear()
	cases["an erased choice"] = erased
	var target := block.duplicate(true)
	target["history"][0]["target"] = int(target["history"][0]["target"]) + 5
	cases["a wrong building target"] = target
	var threshold := block.duplicate(true)
	threshold["offer"][0]["threshold"] = 60
	cases["a wrong milestone"] = threshold
	var nxt := block.duplicate(true)
	nxt["next_threshold"] = 70
	cases["a skipped milestone"] = nxt
	var peak := block.duplicate(true)
	peak["peak"] = 65
	cases["a peak beyond the next milestone"] = peak
	var queue := block.duplicate(true)
	queue["queue"] = [60]
	queue["next_threshold"] = 70
	cases["a queued milestone not reached"] = queue
	var month := block.duplicate(true)
	month["history"][0]["month"] = 2
	cases["an opening offer in month 2"] = month
	var prog := block.duplicate(true)
	prog["progression"]["rerolls"] = 3
	cases["another Progression snapshot"] = prog
	var rules := block.duplicate(true)
	rules["rules"] = "p18_cards_v0"
	cases["unknown rules"] = rules
	for name in cases:
		_check(not Cards.validate_block(cases[name], 3, region, ORIGIN).is_empty(), name + " is refused")
	_check(Cards.validate_block(block, 3, region, ORIGIN).is_empty(), "the untouched block still replays")


func _test_progression() -> void:
	_eq(Prog.RANK_COSTS, [5, 10, 20], "Progression prices double like P11's")
	_eq([Prog.cost_of(0), Prog.cost_of(1), Prog.cost_of(3), Prog.cost_of(4)], [-1, 5, 20, -1], "rank prices")
	_check(Prog.validate_ranks({"fortune": 3, "pace": 3, "rerolls": 3}).is_empty(), "rank 3 is valid")
	_check(not Prog.validate_ranks({"fortune": 4, "pace": 0, "rerolls": 0}).is_empty(), "rank 4 is refused")
	_check(not Prog.validate_ranks({"fortune": 0, "pace": 0}).is_empty(), "missing talents are refused")
	_eq(Prog.profile_talents(), ["food", "wood", "stone", "preparedness", "pace", "rerolls", "fortune"], "seven profile talents")
	_eq([Prog.max_rank_of("food"), Prog.max_rank_of("pace"), Prog.max_rank_of("none")], [5, 3, -1], "rank limits")
	_eq([Prog.cost_for("food", 5), Prog.cost_for("fortune", 2)], [80, 10], "profile prices")
	var split := Prog.split_profile_ranks({"food": 2, "preparedness": 1, "stone": 0, "wood": 4, "pace": 1, "rerolls": 2, "fortune": 3})
	_eq(split, [{"food": 2, "preparedness": 1, "stone": 0, "wood": 4}, {"fortune": 3, "pace": 1, "rerolls": 2}], "profile ranks split")
