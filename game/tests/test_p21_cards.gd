extends SceneTree
## P21 milestone cards, headless and pure (domain/p21_cards.gd): the four
## Church cards (civic, never basic, once each), their eligibility (the
## founding from 80 residents; the Almshouse and the Chapter house only after
## it; Open Control only for an independent Church from 120), the copied draw
## against P18Cards.draw_hand (identical whenever no Church card is eligible,
## over many seeds, milestones, regions and ledgers), the legitimate new draws
## where one is, the rarity of the founding and of Open Control over
## thousands of seeded hands, the ledger (a Church card adds a civic point and
## nothing else), the card block lifecycle through genuine draws and choices,
## and tampering. Writes nothing.
const K := preload("res://domain/p21_cards.gd")
const P18 := preload("res://domain/p18_cards.gd")
const Prog := preload("res://domain/p18_progression.gd")
const Geo := preload("res://domain/p16_geography.gd")

const ORIGIN := 40

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_test_catalogue()
	_test_eligibility()
	_test_parity()
	_test_new_draws()
	_test_rarity()
	_test_ledger()
	_test_block_lifecycle()
	print("test_p21_cards: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + label)


func _eq(actual: Variant, expected: Variant, label: String) -> void:
	_check(JSON.stringify(actual, "", true) == JSON.stringify(expected, "", true), "%s (expected %s, got %s)" % [label, expected, actual])


func _claims(church: int = 0, almshouse: int = 0, chapter: int = 0, control: int = 0) -> Dictionary:
	return {"almshouse": almshouse, "chapter_house": chapter, "church": church, "open_control": control}


## A P18 ledger after claiming ids in order.
func _ledger(ids: Array) -> Dictionary:
	var ledger := P18.empty_ledger(Prog.empty_ranks())
	for id in ids:
		ledger = P18.apply(ledger, str(id))["ledger"]
	return ledger


# --- Catalogue ---------------------------------------------------------------------------

func _test_catalogue() -> void:
	_eq(K.CHURCH_IDS, ["church", "almshouse", "chapter_house", "open_control"], "four Church cards")
	_eq(P18.CATALOGUE.size(), 48, "the P18 catalogue is unchanged")
	for c in K.CHURCH_CARDS:
		_check(c["affinity"] == "civic" and not c["basic"] and int(c["max"]) == 1 and c["type"] == "institution", "%s: civic, not basic, once" % c["id"])
		_check(not P18.is_card(c["id"]), "%s is not a P18 card" % c["id"])
		_check(not c.has("specialization") and not c.has("hybrid"), "%s is never an exclusive or a hybrid" % c["id"])
	_eq([K.card("church")["tier"], K.card("almshouse")["tier"], K.card("chapter_house")["tier"], K.card("open_control")["tier"]],
		["common", "advanced", "advanced", "exceptional"], "the tiers")
	_eq(K.ordered(["open_control", "farm", "church", "market"]), ["farm", "market", "church", "open_control"], "catalogue order: P18 first")
	_eq(P18.bonus_pct(K.card("church"), _ledger([]), ["agriculture", "preparedness", "trade_craft"]), 0, "civic cards are never weighted")
	var history := [{"chosen": "farm", "month": 1}, {"chosen": "church", "month": 6}, {"chosen": "almshouse", "month": 8}]
	_eq(K.claims_of(history), _claims(1, 1, 0, 0), "claims counted from the history")
	_eq(K.month_of(history, "church"), 6, "the founding month")
	_eq(K.p18_history(history).size(), 1, "the history the Ambition reads has no Church entry")


# --- Eligibility ---------------------------------------------------------------------------

func _test_eligibility() -> void:
	var l := _ledger([])
	_check(not K.blocker("church", l, 70, _claims()).is_empty(), "no Church below 80 residents")
	_eq(K.blocker("church", l, 80, _claims()), "", "the Church from 80 residents")
	_check(not K.blocker("church", l, 90, _claims(1)).is_empty(), "never a second Church")
	for id in ["almshouse", "chapter_house"]:
		_check(not K.blocker(id, l, 200, _claims()).is_empty(), "%s needs a founded Church" % id)
		_eq(K.blocker(id, l, 80, _claims(1)), "", "%s after the founding" % id)
		_check(not K.blocker(id, l, 200, _claims(1, 1, 1)).is_empty(), "%s once" % id)
	_check(not K.blocker("open_control", l, 200, _claims()).is_empty(), "no Open Control without a Church")
	_check(not K.blocker("open_control", l, 110, _claims(1)).is_empty(), "no Open Control below the Exceptional gate")
	_eq(K.blocker("open_control", l, 120, _claims(1)), "", "Open Control of an independent Church from 120")
	_check(not K.blocker("open_control", l, 300, _claims(1, 0, 0, 1)).is_empty(), "Open Control is never taken twice")
	_eq(K.blocker("farm", l, 40, _claims()), P18.blocker("farm", l, 40), "P18 cards keep their P18 blocker")
	_check(not K.blocker("pilgrimage", l, 300, _claims(1)).is_empty(), "no other card")


# --- Parity with P18 ---------------------------------------------------------------------------

func _test_parity() -> void:
	var ledgers := [_ledger([]), _ledger(["farm", "granary", "market", "irrigation_works", "sawmill"]),
		_ledger(["farm", "farm", "granary", "farm", "field_boundaries"]), _ledger(["surveyors", "patronage", "quarry", "logging_camp", "toll_charter"])]
	var thresholds := P18.thresholds(ORIGIN, 0, 30)
	var off_same := true
	var low_same := true
	var blocked_same := true
	var compared := 0
	for serial in range(1, 41):
		var region := Geo.region_for_run(serial)
		for li in ledgers.size():
			var ledger: Dictionary = ledgers[li]
			for index in [0, 3, 7, 12, 19, 26]:
				var t: int = thresholds[index]
				for hand in 3:
					var p18 := P18.draw_hand(serial, index, hand, t, ledger, region, Prog.empty_ranks(), [])
					off_same = off_same and P18.same(K.draw_hand(serial, index, hand, t, ledger, region, Prog.empty_ranks(), [], _claims(), false), p18)
					if t < K.CHURCH_GATE:
						low_same = low_same and P18.same(K.draw_hand(serial, index, hand, t, ledger, region, Prog.empty_ranks(), [], _claims()), p18)
					blocked_same = blocked_same and P18.same(K.draw_hand(serial, index, hand, t, ledger, region, Prog.empty_ranks(), [], _claims(1, 1, 1, 1)), p18)
					compared += 1
	print("test_p21_cards: parity hands=%d" % compared)
	_check(off_same, "with the Church cards disabled the draw is P18's (%d hands)" % compared)
	_check(low_same, "below 80 residents the draw is P18's")
	_check(blocked_same, "with every Church card claimed the draw is P18's at every milestone")
	var seen_same := true
	for serial in range(1, 21):
		var region := Geo.region_for_run(serial)
		var seen := ["farm", "market", "cottages", "sawmill"]
		seen_same = seen_same and P18.same(K.draw_hand(serial, 5, 2, 90, _ledger([]), region, Prog.empty_ranks(), seen, _claims(), false),
			P18.draw_hand(serial, 5, 2, 90, _ledger([]), region, Prog.empty_ranks(), seen))
	_check(seen_same, "rerolled hands avoid seen cards exactly as P18's")
	for serial in range(1, 51):
		var region := Geo.region_for_run(serial)
		var mine := K.open_block(serial, region, Prog.empty_ranks(), ORIGIN)
		var theirs := P18.open_block(serial, region, Prog.empty_ranks(), ORIGIN)
		mine["rules"] = P18.RULES_ID
		if not P18.same(mine, theirs):
			_check(false, "the opening block of run %d is P18's" % serial)
			return
	_check(true, "the opening blocks of runs 1-50 are P18's but for the rules id")


# --- Legitimate new draws ------------------------------------------------------------------------

func _test_new_draws() -> void:
	var differ := 0
	var church_hands := 0
	var basic_ok := true
	var eligible_ok := true
	var distinct_ok := true
	for serial in range(1, 301):
		var region := Geo.region_for_run(serial)
		var hand := K.draw_hand(serial, 4, 0, 80, _ledger([]), region, Prog.empty_ranks(), [], _claims())
		var p18 := P18.draw_hand(serial, 4, 0, 80, _ledger([]), region, Prog.empty_ranks(), [])
		if not P18.same(hand, p18):
			differ += 1
		if hand.has("church"):
			church_hands += 1
		var basic := false
		for id in hand:
			basic = basic or (P18.is_card(id) and bool(P18.card(id)["basic"]))
			eligible_ok = eligible_ok and K.blocker(str(id), _ledger([]), 80, _claims()).is_empty()
		basic_ok = basic_ok and basic and hand.size() == 3
		var unique := {}
		for id in hand:
			unique[id] = true
		distinct_ok = distinct_ok and unique.size() == 3
		eligible_ok = eligible_ok and not hand.has("almshouse") and not hand.has("chapter_house") and not hand.has("open_control")
	print("test_p21_cards: at 80 residents %d/300 hands differ from P18, %d hold the Church" % [differ, church_hands])
	_check(differ > 0 and church_hands > 0, "the founding card is a genuine new draw where it is eligible")
	_check(church_hands <= differ, "every hand with the Church differs from P18's")
	_check(basic_ok, "every hand keeps its basic card (the anti-starvation slot)")
	_check(distinct_ok, "three distinct cards")
	_check(eligible_ok, "no ineligible Church card is ever drawn")


# --- Rarity --------------------------------------------------------------------------------------

func _test_rarity() -> void:
	var hands := 0
	var church := 0
	var control := 0
	var follow := 0
	for serial in range(1, 1001):
		var region := Geo.region_for_run(serial)
		for index in [9, 10, 11]:
			hands += 1
			if K.draw_hand(serial, index, 0, 100, _ledger([]), region, Prog.empty_ranks(), [], _claims()).has("church"):
				church += 1
			var later := K.draw_hand(serial, index, 0, 160, _ledger([]), region, Prog.empty_ranks(), [], _claims(1))
			if later.has("open_control"):
				control += 1
			if later.has("almshouse") or later.has("chapter_house"):
				follow += 1
	print("test_p21_cards: rarity hands=%d church=%d follow_ups=%d open_control=%d" % [hands, church, follow, control])
	_check(church * 100 >= hands * 3 and church * 100 <= hands * 25, "the founding card is offered in 3-25 %% of hands at 100 residents (%d/%d)" % [church, hands])
	_check(follow > control, "the follow-up institutions are commoner than Open Control")
	_check(control > 0, "Open Control can be met (%d/%d)" % [control, hands])
	_check(control * 100 < hands * 2, "Open Control is rare: under 2 %% of hands (%d/%d)" % [control, hands])
	var share := K.pool_share_bp("open_control", "exceptional", _ledger([]), 160, _claims(1), Geo.region_for_run(1))
	_check(share > 0 and share < 1000, "Open Control holds under 10 %% of the Exceptional pool (%d bp)" % share)
	_eq(K.pool_share_bp("open_control", "exceptional", _ledger([]), 160, _claims(1, 0, 0, 1), Geo.region_for_run(1)), 0, "and none once taken")
	_eq(K.pool_share_bp("church", "common", _ledger([]), 70, _claims(), Geo.region_for_run(1)), 0, "no founding share below 80")


# --- Ledger ----------------------------------------------------------------------------------------

func _test_ledger() -> void:
	var before := _ledger(["farm", "granary"])
	var after := K.apply(before, "church")
	var expected := before.duplicate(true)
	expected["affinity"]["civic"] = int(expected["affinity"]["civic"]) + 1
	_eq(after["ledger"], expected, "a Church card adds one civic point and nothing else")
	_eq(after["target"], 0, "no building")
	_eq(K.apply(before, "farm"), P18.apply(before, "farm"), "a P18 card is P18's")
	var promised := before.duplicate(true)
	promised["specialization"] = {"guarantee": 1, "primary": "agriculture", "tier": 1}
	_eq(K.apply(promised, "chapter_house", true)["ledger"]["specialization"], {"guarantee": 0, "primary": "agriculture", "tier": 1},
		"a delivered promise is consumed by any claim, a Church card included")
	_eq(K.apply(promised, "chapter_house", false)["ledger"]["specialization"], promised["specialization"], "a civic point never advances a primary")


# --- Block lifecycle --------------------------------------------------------------------------------

## A card block grown through genuine draws: the population climbs by step
## each month and each offer takes the first preferred card (the Church cards
## first, Open Control when it shows), rerolling once for Open Control.
func _grow(serial: int, step: int, months: int) -> Dictionary:
	var region := Geo.region_for_run(serial)
	var block := K.open_block(serial, region, Prog.empty_ranks(), ORIGIN)
	var population := ORIGIN
	var errors: Array[String] = []
	for month in range(1, months + 1):
		if month > 1:
			population += step
			block = K.after_month(block, serial, region, population, month)
		var guard := 0
		while not P18.pending(block).is_empty() and guard < 20:
			guard += 1
			var offer := P18.pending(block)
			var hand: Array = (offer["hands"] as Array).back()
			var claims := K.claims_of(block["history"])
			if int(claims["church"]) == 1 and int(claims["open_control"]) == 0 and int(offer["threshold"]) >= 120 and not hand.has("open_control") \
					and int(block["ledger"]["rerolls"]) > 0 and (offer["hands"] as Array).size() < P18.HANDS_MAX:
				var rerolled := K.reroll(block, serial, region, errors)
				if not rerolled.is_empty():
					block = rerolled
					continue
			var pick := str(hand[0])
			for id in ["open_control", "church", "chapter_house", "almshouse", "surveyors", "farm", "cottages"]:
				if hand.has(id):
					pick = id
					break
			var chosen := K.choose(block, serial, region, pick, month, errors)
			if chosen.is_empty():
				return {}
			block = chosen["block"]
	return block


func _test_block_lifecycle() -> void:
	var found := {}
	var valid := true
	var order_ok := true
	for serial in range(1, 31):
		var region := Geo.region_for_run(serial)
		var block := _grow(serial, 6, 50)
		if block.is_empty():
			_check(false, "run %d grows" % serial)
			continue
		valid = valid and K.validate_block(block, serial, region, ORIGIN).is_empty()
		var claims := K.claims_of(block["history"])
		for id in K.CHURCH_IDS:
			if int(claims[id]) > 0:
				found[id] = int(found.get(id, 0)) + 1
			order_ok = order_ok and int(claims[id]) <= 1
		var founded_at := -1
		for i in (block["history"] as Array).size():
			var id := str(block["history"][i]["chosen"])
			if id == "church":
				founded_at = i
				order_ok = order_ok and int(block["history"][i]["threshold"]) >= K.CHURCH_GATE
			elif K.is_church(id):
				order_ok = order_ok and founded_at >= 0 and founded_at < i
			if id == "open_control":
				order_ok = order_ok and int(block["history"][i]["threshold"]) >= 120
		if not found.has("tamper") and int(claims["church"]) == 1:
			found["tamper"] = 1
			_test_tamper(block, serial, region)
	print("test_p21_cards: genuine blocks found %s" % [found])
	_check(valid, "every grown block replays")
	_check(order_ok, "each Church card once, the founding first, from its milestone")
	_check(int(found.get("church", 0)) > 0, "a genuine run founds a Church")
	_check(int(found.get("chapter_house", 0)) + int(found.get("almshouse", 0)) > 0, "and claims a follow-up institution")


func _test_tamper(block: Dictionary, serial: int, region: Dictionary) -> void:
	var index := -1
	for i in (block["history"] as Array).size():
		if str(block["history"][i]["chosen"]) == "church":
			index = i
	var cases := {
		"rules": func(b: Dictionary) -> void: b["rules"] = P18.RULES_ID,
		"civic": func(b: Dictionary) -> void: b["ledger"]["affinity"]["civic"] = int(b["ledger"]["affinity"]["civic"]) + 1,
		"claim counter": func(b: Dictionary) -> void: b["ledger"]["claims"]["farm"] = int(b["ledger"]["claims"]["farm"]) + 1,
		"control first": func(b: Dictionary) -> void: b["history"][index]["chosen"] = "open_control",
		"almshouse first": func(b: Dictionary) -> void: b["history"][index]["chosen"] = "almshouse",
		"unknown": func(b: Dictionary) -> void: b["history"][index]["chosen"] = "pilgrimage",
	}
	for case_name in cases:
		var forged := block.duplicate(true)
		(cases[case_name] as Callable).call(forged)
		_check(not K.validate_block(forged, serial, region, ORIGIN).is_empty(), "a tampered block (%s) is refused" % case_name)
	_check(not P18.validate_block(block, serial, region, ORIGIN).is_empty(), "a P21 block is not a P18 block")
