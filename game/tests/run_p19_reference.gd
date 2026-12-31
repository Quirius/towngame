extends SceneTree
## Prints, from the real P19 functions (domain/p19_ambitions.gd and the P19
## profile codec's award entry), the lines of the independent Python
## reference tests/reference/p19_ambitions_reference.py: the catalogue, the
## unlock ladder, award LP, and the derived progress and timeline of 240
## synthetic run histories (rows and card claims from the same 31-bit LCG in
## both programs), then the SHA-256 of all lines before it. The verify script
## requires the exact ordered output.
const A := preload("res://domain/p19_ambitions.gd")
const ProfileCodec := preload("res://persistence/p19_profile_codec.gd")

const CASES := 240
const CARDS := ["farm", "logging_camp", "quarry", "market"]

var _x := 0


func _next() -> int:
	_x = (_x * 1103515245 + 12345) % 2147483648
	return _x


func _initialize() -> void:
	var lines := PackedStringArray()
	for f in A.FAMILIES:
		for t in [1, 2, 3]:
			var target: Dictionary = A.target_of(f, t)
			var parts := []
			for key in ["coin", "months", "residents", "tier", "worked"]:
				if target.has(key):
					parts.append("%s=%d" % [key, target[key]])
			lines.append("target %s %d %s reward=%d" % [f, t, " ".join(PackedStringArray(parts)), A.reward_lp(f, t)])
	var u := A.all_tier_one()
	for step in [["thriving", 1], ["thriving", 1], ["trade", 2], ["thriving", 2], ["local", 3], ["thriving", 3], ["specialization", 1]]:
		u = A.unlocks_after(u, step[0], step[1])
		lines.append("unlock %s %d -> %d,%d,%d,%d" % [step[0], step[1], u["thriving"], u["local"], u["trade"], u["specialization"]])
	for score in [0, 99, 100, 420, 1880]:
		for t in [0, 1, 2, 3]:
			var family := "none" if t == 0 else "trade"
			var record := {"ambition": family, "ambition_complete": t > 0, "ambition_month": 3 if t > 0 else 0, "ambition_tier": t, "id": "normal_run_000001",
				"score": score, "serial": 1}
			var entry := ProfileCodec.p19_award_entry(record, 0)
			lines.append("award score=%d tier=%d lp=%d ambition_lp=%d" % [score, t, entry["lp"], entry["ambition_lp"]])
	for c in CASES:
		_x = 1000 + c
		var family: String = A.FAMILIES[c % 4]
		var tier: int = 1 + int(floor(c / 4.0)) % 3
		var months := 10 + _next() % 40
		var rows := []
		var history := []
		for m in range(1, months + 1):
			var survived := _next() % 50 != 0
			var supplied := _next() % 7 != 0
			var population := 30 + _next() % 160
			var worked := 15 + _next() % 70
			var bought := {}
			for good in ["food", "stone", "wood"]:
				bought[good] = 0
				if _next() % 9 == 0:
					bought[good] = 1 + _next() % 5
			var planks := 0
			if _next() % 15 == 0:
				planks = 2
			var earned := _next() % 60
			var paid := _next() % 40
			if _next() % 3 == 0:
				var card: String = CARDS[0]
				if _next() % 3 == 0:
					card = CARDS[_next() % 4]
				history.append({"chosen": card, "month": m})
			rows.append({"population": population, "supplied": supplied, "survived": survived, "worked": worked,
				"trade": {"bought": bought, "earned": earned, "paid": paid}, "works": {"planks_bought": planks}})
			if not survived:
				break
		var block := A.open_block({"local": 3, "specialization": 3, "thriving": 3, "trade": 3})
		block["status"] = "chosen"
		block["family"] = family
		block["tier"] = tier
		var p := A.progress_of(block, rows, 0, history)
		var values := []
		for entry in A.timeline(block, rows, 0, history):
			values.append(str(entry["value_after"]))
		lines.append("case=%d %s %d rows=%d claims=%d best=%d complete=%d months=%d value=%d values=%s" % [c, family, tier, rows.size(), history.size(),
			p["best"], p["complete_month"], p["months"], p["value"], ",".join(PackedStringArray(values))])
	for line in lines:
		print(line)
	print("\n".join(lines).sha256_text())
	quit(0)
