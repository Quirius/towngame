extends SceneTree
## Prints, from the real P12 functions, the lines of the independent Python
## reference tests/reference/p12_balance_reference.py: tier costs, taxes,
## the housing target, storage overflow, crisis chances, durations and
## severities, cover for the sick (with the shared P4 absent-share helper)
## and a scripted score series through P12Score.step. The last line is the
## SHA-256 of the lines before it.
const Rules := preload("res://domain/p12_rules.gd")
const Town := preload("res://domain/p12_town.gd")
const Tax := preload("res://domain/p12_policy.gd")
const CrisisRules := preload("res://domain/p12_crises.gd")
const ScoreRules := preload("res://domain/p12_score.gd")
const P4 := preload("res://domain/p4_rules.gd")
const P3 := preload("res://domain/p3_rules.gd")


func _initialize() -> void:
	var lines := PackedStringArray()
	var inputs := Town.default_inputs()
	var kinds: Array = Rules.PROJECT_KIND_IDS.duplicate()
	kinds.sort()
	for kind in kinds:
		for tier in 11:
			var c := Rules.cost_at(inputs, kind, tier)
			var up: Dictionary = c["upfront"]
			lines.append("cost %s %d %d %d %d %d %d" % [kind, tier, up["coin"], up["food"], up["stone"], up["wood"], c["work_units"]])
	for stance in ["very_low", "low", "normal", "high", "very_high"]:
		for working in [0, 7, 19, 36, 120]:
			for resting in [0, 5, 13]:
				var record := {"tax": {"resting": resting, "working": working}}
				lines.append("tax %s %d %d %d" % [stance, working, resting, Tax.tax_at(record, stance)])
	for people in [40, 43, 44, 56, 100]:
		for homes in [10, 11, 14, 25]:
			for openings in [0, 3, 6]:
				var available := {"coin": 0, "food": 0, "stone": 100000, "wood": 100000}
				var ledger := {}
				for r in Rules.RESOURCE_IDS:
					ledger[r] = {"housing_paid": 0}
				var errors: Array[String] = []
				var housing := Rules.allocate_housing(available, ledger, homes, people, 100000, openings, inputs, errors)
				lines.append("housing %d %d %d %d" % [people, homes, openings, housing["desired"]])
	for pair in [[149, 150], [151, 150], [150, 150], [0, 120], [500, 300], [221, 220]]:
		var lost := maxi(0, int(pair[0]) - int(pair[1]))
		lines.append("storage %d %d %d %d" % [pair[0], pair[1], lost, int(pair[0]) - lost])
	for kind in ["drought", "storms", "epidemic"]:
		for p in range(0, 121, 12):
			for season in ["spring", "summer", "autumn", "winter"]:
				for vuln in [0, 25, 50]:
					lines.append("chance %s %d %s %d %d" % [kind, p, season, vuln, CrisisRules.chance_bp(kind, p, season, vuln)])
			var span := CrisisRules.duration_range(kind, p)
			lines.append("duration %s %d %d %d" % [kind, p, span[0], span[1]])
	for p in [0, 24, 48, 60, 84, 120]:
		for roll in [0, 1499, 2159, 2160, 5099, 5100, 8499, 9999]:
			lines.append("severity %d %d %s" % [p, roll, CrisisRules.severity_for(p, roll)])
	for kind in ["drought", "storms", "epidemic"]:
		for severity in ["moderate", "severe", "extreme"]:
			for p in [0, 35, 36, 43, 48, 60, 72, 84, 120, 240]:
				lines.append("effect %s %s %d %d" % [kind, severity, p, CrisisRules.effect_pct(kind, severity, p)])
	for t in [[0, 0, 0], [10, 10, 0], [30, 10, 0], [90, 0, 0], [25, 10, 5], [18, 0, 0], [5, 20, 0]]:
		lines.append("linger %d %d %d %d" % [t[0], t[1], t[2], Tax.linger_pressure({"unrest": t[0]}, t[1], t[2])])
	var cases := [
		[[30, 0, 6], 4, 10, [3, 0, 1], ""],
		[[30, 0, 6], 4, 10, [10, 0, 6], ""],
		[[10, 2, 4], 8, 30, [4, 0, 0], ""],
		[[12, 0, 6], 6, 30, [4, 0, 0], ""],
		[[16, 0, 6], 2, 30, [5, 0, 0], ""],
		[[10, 2, 4, 4], 4, 30, [0, 0, 0, 4], "project"],
		[[12, 0, 6, 4], 2, 30, [0, 0, 0, 1], "commission"],
		[[0, 0, 0], 24, 20, [0, 0, 0], ""],
	]
	for case in cases:
		lines.append(_cover_line(case))
	var series := []
	for i in 3:
		series.append([60, 30, true])
	for pair in [[40, 30], [80, 30], [80, 30], [80, 30], [40, 10]]:
		series.append([pair[0], pair[1], true])
	for i in 3:
		series.append([80, 30, true])
	for i in 13:
		series.append([500, 220, true])
	series.append([500, 220, false])
	_score_lines(lines, "score", series)
	# Hardship series: [population, worked, alive, food short, homes short].
	var hardship := []
	for i in 11:
		hardship.append([60, 30, true, 1 if i == 4 else 0, 0])
	hardship.append([60, 30, true, 0, 1])
	for i in 4:
		hardship.append([80, 40, true, 0, 0])
	hardship.append([80, 40, true, 3, 0])
	hardship.append([80, 40, false, 0, 0])
	_score_lines(lines, "hardship", hardship)
	lines.append("score max %d" % ScoreRules.max_total())
	for line in lines:
		print(line)
	print("\n".join(lines).sha256_text())
	quit(0)


## Entries [population, worked, alive] or [..., food short, homes short].
@warning_ignore("integer_division")
func _score_lines(lines: PackedStringArray, label: String, series: Array) -> void:
	var block := ScoreRules.empty_block()
	var points := PackedStringArray()
	for entry in series:
		var short: int = entry[3] if entry.size() > 3 else 0
		var homes_short: int = entry[4] if entry.size() > 4 else 0
		var record := {"opening": {"housing_units": (int(entry[0]) + 3) / 4 - homes_short,
				"population": {"adults": entry[0], "children": 0, "elderly": 0}},
			"housing": {"residents_per_unit": 4},
			"needs": {"food": {"required": 30, "supplied": 30 - short}, "heating": {"required": 5, "supplied": 5}},
			"workforce": {"effective": {"food": entry[1], "stone": 0, "wood": 0}}}
		var s := ScoreRules.step(block, record, entry[2])
		points.append(str(s["points"]))
		block = s["block"]
	lines.append("%s points %s" % [label, ",".join(points)])
	lines.append("%s claimed %s" % [label, ",".join(PackedStringArray(block["claimed"]))])
	lines.append("%s months %d %d" % [label, block["survived"], block["supplied"]])


func _cover_line(case: Array) -> String:
	var roles: Array = case[0]
	var idle: int = case[1]
	var pct: int = case[2]
	var asks: Array = case[3]
	var extra: String = case[4]
	var adults := idle
	for n in roles:
		adults += int(n)
	var plan := {"assignments": {"food": roles[0], "stone": roles[1], "wood": roles[2]}, "covers": {"food": asks[0], "stone": asks[1], "wood": asks[2]},
		"projects": [], "commission": {"cover": 0, "kind": "none", "workers": 0}}
	var fourth := ""
	if extra == "project":
		fourth = "project_000001"
		plan["projects"] = [{"cover": asks[3], "id": fourth, "workers": roles[3]}]
	elif extra == "commission":
		fourth = Rules.COMMISSION_STEP
		plan["commission"] = {"cover": asks[3], "kind": "farm", "workers": roles[3]}
	var shares := P4.absent_shares({"population": {"adults": adults}}, plan, P4.absent_count(adults, pct))
	var cover := Rules.allocate_cover(plan, shares, idle)
	var sick := PackedStringArray()
	var applied := PackedStringArray()
	var ids: Array = ["food", "stone", "wood"]
	if not fourth.is_empty():
		ids.append(fourth)
	for id in ids:
		sick.append(str(shares[id]))
		applied.append(str(cover["by_role"][id]))
	var role_text := PackedStringArray()
	for n in roles:
		role_text.append(str(n))
	var ask_text := PackedStringArray()
	for n in asks:
		ask_text.append(str(n))
	return "cover %s %d %d %s -> %s %d %s" % [",".join(role_text), idle, pct, ",".join(ask_text), ",".join(sick), shares[Rules.IDLE_ROLE],
		",".join(applied)]
