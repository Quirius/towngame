extends SceneTree
## Prints, from the real P18 functions, the lines of the independent Python
## reference tests/reference/p18_cards_reference.py: the milestone
## thresholds (P18Cards.thresholds), the tier odds (P18Cards.tier_odds with
## P18Cards.apply of Patronage) and the scripted card run of runs 1-24 in
## their P16 regions (P16Geography.region_for_run, P18Cards.draw_hand,
## P18Cards.apply): the same literals and script as the reference, every
## line compared by the orchestrator. The last line is the SHA-256 of the
## lines before it.
const Cards := preload("res://domain/p18_cards.gd")
const Geo := preload("res://domain/p16_geography.gd")

## The same literals as the Python reference: [fortune, pace, rerolls].
const PROGRESSIONS := [[0, 0, 0], [3, 3, 3], [1, 2, 0]]
const ORIGIN := 40


func _join(values: Array, sep: String = ",") -> String:
	var parts := PackedStringArray()
	for v in values:
		parts.append(str(v))
	return sep.join(parts)


func _initialize() -> void:
	var lines := PackedStringArray()
	for pace in 4:
		lines.append("thresholds pace=%d %s" % [pace, _join(Cards.thresholds(ORIGIN, pace, 40))])
	for threshold in [40, 59, 60, 119, 120, 500]:
		for fortune in 4:
			for patron in [0, 1]:
				var ledger := Cards.empty_ledger({"fortune": 0, "pace": 0, "rerolls": 0})
				if patron == 1:
					ledger = Cards.apply(ledger, "patronage")["ledger"]
				var odds := Cards.tier_odds(threshold, ledger, {"fortune": fortune, "pace": 0, "rerolls": 0})
				lines.append("odds threshold=%d fortune=%d patronage=%d advanced=%d exceptional=%d" % [threshold, fortune, patron, odds["advanced"],
					odds["exceptional"]])
	for serial in range(1, 25):
		var region := Geo.region_for_run(serial)
		for p in PROGRESSIONS:
			var prog := {"fortune": p[0], "pace": p[1], "rerolls": p[2]}
			var ledger := Cards.empty_ledger(prog)
			var ts := Cards.thresholds(ORIGIN, p[1], 30)
			var tag := "%d%d%d" % [p[0], p[1], p[2]]
			for index in 30:
				var odds := Cards.tier_odds(ts[index], ledger, prog)
				var hands := [Cards.draw_hand(serial, index, 0, ts[index], ledger, region, prog, [])]
				if (serial + index) % 4 == 0 and int(ledger["rerolls"]) > 0:
					ledger["rerolls"] = int(ledger["rerolls"]) - 1
					hands.append(Cards.draw_hand(serial, index, 1, ts[index], ledger, region, prog, hands[0]))
				var last: Array = hands.back()
				var chosen: String = last[(3 * serial + index) % 3]
				var promise := Cards.guaranteed_card(ledger, ts[index])
				var applied := Cards.apply(ledger, chosen, not promise.is_empty() and last.has(promise))
				ledger = applied["ledger"]
				var hand_text := PackedStringArray()
				for h in hands:
					hand_text.append(_join(h))
				lines.append("offer run=%d region=%s:%s prog=%s index=%d threshold=%d odds=%d/%d hands=%s chosen=%s target=%d rerolls=%d spec=%s/%d/%d" % [
					serial, region["archetype"], region["trait"], tag, index, ts[index], odds["advanced"], odds["exceptional"], "|".join(hand_text),
					chosen, applied["target"], ledger["rerolls"], ledger["specialization"]["primary"], ledger["specialization"]["tier"], ledger["specialization"]["guarantee"]])
			var built := PackedStringArray()
			for k in Cards.BUILDING_KINDS:
				built.append("%s:%d" % [k, ledger["built"][k]])
			var affinity := PackedStringArray()
			for a in Cards.AFFINITIES:
				affinity.append("%s:%d" % [a, ledger["affinity"][a]])
			lines.append("ledger run=%d prog=%s built=%s homes=%d techs=%s rerolls=%d odds=%d/%d affinity=%s" % [serial, tag, ",".join(built),
				ledger["homes"], _join(ledger["technologies"]), ledger["rerolls"], ledger["odds"]["advanced"], ledger["odds"]["exceptional"],
				",".join(affinity)])
	for line in lines:
		print(line)
	print("\n".join(lines).sha256_text())
	quit(0)
