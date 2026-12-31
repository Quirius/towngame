extends SceneTree
const C := preload("res://domain/p18_cards.gd")
const P := preload("res://domain/p18_progression.gd")
const G := preload("res://domain/p16_geography.gd")
const S := preload("res://domain/p18_specialization.gd")
const BASE := {"agriculture":"farm", "forestry":"logging_camp", "mining":"quarry", "trade_craft":"market"}
var checks := 0
var failures := 0
func ck(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + label)

func _initialize() -> void:
	var prog := P.empty_ranks()
	var region := G.region("plains", "rich_soil")
	ck(C.CATALOGUE.size() == 48, "exactly 48 total cards")
	var ex := 0
	var hy := 0
	for c in C.CATALOGUE:
		if c.has("specialization"):
			ex += 1
		if c.has("hybrid"):
			hy += 1
			ck(c["hybrid"].has(c["affinity"]), "hybrid contributes only one constituent affinity")
	ck(ex == 12 and hy == 6, "12 exclusive plus 6 hybrid")
	for a in S.IDENTITIES:
		var ledger := C.empty_ledger(prog)
		for i in range(4):
			ledger = C.apply(ledger, BASE[a])["ledger"]
		ck(ledger["specialization"]["primary"] == a, "first lock via actual card ledger")
		for rank in range(1, 4):
			var id := C.guaranteed_card(ledger, 150)
			ck(not id.is_empty() and C.card(id).get("specialization", 0) == rank, "new tier promised")
			for hand_no in range(C.HANDS_MAX):
				var hand := C.draw_hand(17, 15, hand_no, 150, ledger, region, prog, [id] if hand_no > 0 else [])
				ck(hand.size() == 3 and hand.has(id), "guarantee persists on reroll")
				var basic := false
				for h in hand:
					basic = basic or C.basic_ids().has(h)
					ck(C.blocker(h, ledger, 150).is_empty(), "every card eligible")
				ck(basic and hand[0] != hand[1] and hand[0] != hand[2] and hand[1] != hand[2], "3 distinct with basic")
			if rank == 3:
				ck(C.guaranteed_card(ledger, 119).is_empty(), "population gate preserved")
			ledger = C.apply(ledger, id, true)["ledger"]
			ck(ledger["specialization"]["guarantee"] == 0, "choice consumes promise")
			ck(not C.blocker(id, ledger, 150).is_empty(), "one time tech")
			if rank < 3:
				for i in range(2):
					ledger = C.apply(ledger, BASE[a])["ledger"]
		for b in S.IDENTITIES:
			if a == b:
				continue
			var secondary := ledger.duplicate(true)
			for i in range(3):
				secondary = C.apply(secondary, BASE[b])["ledger"]
			var pair_cards := 0
			for c in C.CATALOGUE:
				if c.has("hybrid") and c["hybrid"].has(a) and c["hybrid"].has(b):
					pair_cards += 1
					ck(C.blocker(c["id"], secondary, 150).is_empty(), "hybrid eligible")
					var before := int(secondary["affinity"][c["affinity"]])
					var after: Dictionary = C.apply(secondary, c["id"])["ledger"]
					ck(int(after["affinity"][c["affinity"]]) == before + 1 and after["specialization"]["primary"] == a, "hybrid grants one point, no second lock")
			ck(pair_cards == 1, "one hybrid per pair")
	# Actual canonical block path including multiple queued offers, repeated rerolls,
	# recognition and guaranteed cards. Tampering the primary fails replay.
	var real_count := 0
	for serial in range(1, 30):
		var block := C.open_block(serial, region, prog, 40)
		var err: Array[String] = []
		var pick := str(C.pending(block)["hands"][0][0])
		block = C.choose(block, serial, region, pick, 1, err)["block"]
		block = C.after_month(block, serial, region, 400, 2)
		while not C.pending(block).is_empty():
			var offer := C.pending(block)
			var hand: Array = offer["hands"].back()
			var promise := C.guaranteed_card(block["ledger"], int(offer["threshold"]))
			if not promise.is_empty():
				ck(hand.has(promise), "real pending promise present")
				if int(block["ledger"]["rerolls"]) > 0:
					block = C.reroll(block, serial, region, err)
					hand = C.pending(block)["hands"].back()
					ck(hand.has(promise), "real reroll retains promise")
				pick = promise
			else:
				pick = str(hand[0])
				for h in hand:
					if C.card(h)["affinity"] == "agriculture":
						pick = str(h)
						break
			block = C.choose(block, serial, region, pick, 2, err)["block"]
		ck(err.is_empty() and C.validate_block(block, serial, region, 40).is_empty(), "canonical real block replays")
		if block["ledger"]["specialization"]["primary"] != S.NONE:
			real_count += 1
			var forged := block.duplicate(true)
			forged["ledger"]["specialization"]["primary"] = "none"
			ck(not C.validate_block(forged, serial, region, 40).is_empty(), "primary forgery rejected")
			forged = block.duplicate(true)
			forged["ledger"]["specialization"]["tier"] = 0
			ck(not C.validate_block(forged, serial, region, 40).is_empty(), "tier forgery rejected")
	ck(real_count >= 20, "most long card sequences develop identity")
	print("P18 specialization canonical identities: %d" % real_count)
	print("P18 specialization cards: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
