extends SceneTree
## Prints, from the real P21 functions (domain/p21_church.gd, domain/p21_cards.gd
## and the P7 rules they reuse), the lines of the independent Python reference
## tests/reference/p21_church_reference.py:
##   the tithe of a fixed grid of means, taxes, hardship and treasuries;
##   the Church month of 300 synthetic months (from the same 31-bit LCG in
##   both programs): tithe, subsidy, charity, closing, support and its
##   Legitimacy, relief, transition, credibility, and the political result;
##   the seeded hands of runs 1-40 at five milestones with four Church claim
##   states (fresh P18 ledger, regions cycled), i.e. the PCG32 draw, the pools,
##   the weights and the Church eligibility;
##   the rarity counts of 1000 seeded hands (the founding at 100 residents;
##   the follow-ups and Open Control at 160 after the founding);
## then the SHA-256 of all lines before it. Stage C pins the digest after the
## two programs agree.
const C := preload("res://domain/p21_church.gd")
const K := preload("res://domain/p21_cards.gd")
const P18 := preload("res://domain/p18_cards.gd")
const Politics := preload("res://domain/p7_politics.gd")
const Prog := preload("res://domain/p18_progression.gd")

const CASES := 300
const STANCES := ["very_low", "low", "normal", "high", "very_high"]
const REGIONS := [["plains", "rich_soil"], ["plains", "open_fields"], ["uplands", "dense_forest"], ["uplands", "rocky_ridge"],
	["crossroads", "river_port"], ["crossroads", "sheltered_bend"]]
const THRESHOLDS := [70, 80, 100, 130, 160]
const CLAIM_STATES := [[0, 0, 0, 0], [1, 0, 0, 0], [1, 1, 1, 0], [1, 1, 1, 1]]
const BURDEN := {"very_low": 0, "low": 0, "normal": 0, "high": 10, "very_high": 20}

var _x := 0


func _next() -> int:
	_x = (_x * 1103515245 + 12345) % 2147483648
	return _x


func _flag(value: bool) -> String:
	return "true" if value else "false"


func _region(serial: int) -> Dictionary:
	var r: Array = REGIONS[(serial - 1) % REGIONS.size()]
	return {"archetype": r[0], "trait": r[1]}


func _claims(state: Array) -> Dictionary:
	return {"almshouse": state[1], "chapter_house": state[2], "church": state[0], "open_control": state[3]}


func _initialize() -> void:
	var lines := PackedStringArray()
	for w in [0, 10, 50, 120, 400, 1000]:
		for r in [0, 10, 60]:
			for tax in [0, 8, 15, 40, 200]:
				for hb in [0, 999, 1000, 2499, 2500]:
					for opening in [0, 990, 999]:
						var t := C.tithe_of(w, r, tax, hb, opening)
						lines.append("tithe w=%d r=%d tax=%d hb=%d open=%d -> means=%d subs=%d residual=%d factor=%d tithe=%d" % [w, r, tax, hb, opening,
							t["means"], t["subsistence"], t["residual"], t["factor_bp"], t["tithe"]])
	for c in CASES:
		_x = 31000 + c
		var v := []
		for i in 20:
			v.append(_next())
		var controlled: bool = v[0] % 2 == 1
		var status := C.CONTROLLED if controlled else C.INDEPENDENT
		var hardship: bool = v[9] % 2 == 0
		var block := {"almshouse": v[4] % 2 == 0, "chapter_house": v[5] % 2 == 0, "commits": 0, "controlled": 1 if controlled else 0,
			"credibility": v[1] % 101, "founded": 1, "last": [], "rules": C.RULES_ID, "status": status, "subsidy": v[3] % 21,
			"totals": {"charity": 0, "subsidies": 0, "tithes": v[2] % 400}, "transition": v[6] % 3 if controlled else 0, "treasury": v[2] % 400}
		var ub: int = v[7] % 101
		var target: int = v[8] % 101
		var ua := Politics.step_unrest(ub, target)
		var lb: int = v[10] % 101
		var gain := 0 if hardship else 1
		var la := clampi(lb + gain - (v[11] % 8 if hardship else 0), 0, 100)
		var stance: String = STANCES[v[15] % 5]
		var diverted: bool = v[17] % 5 == 0
		var indebted: bool = v[18] % 5 == 0
		var facts := {"diverted": diverted, "hardship": hardship, "hardship_bp": v[14] % 3000 if hardship else 0, "indebted": indebted,
			"lord_closing": v[16] % 80 - 20, "lord_failure": hardship or diverted or indebted or int(BURDEN[stance]) > 0,
			"recurring": hardship and v[19] % 2 == 0, "resting": v[12] % 60, "stance": stance, "tax": v[13] % 50, "working": v[19] % 200}
		var month := {"legitimacy_after": la, "legitimacy_before": lb, "legitimacy_gain": gain, "overthrown": false, "risk_bp": Politics.risk_bp(ua, la),
			"roll": 0, "target": target, "unrest_after": ua, "unrest_before": ub}
		var out := C.turn_with(block, facts, month, 30)
		var rep: Dictionary = out["report"]
		var m: Dictionary = out["month"]
		lines.append("turn case=%d st=%s c=%d tr=%d sub=%d al=%s ch=%s tn=%d u=%d>%d l=%d+%d>%d | tithe=%d subsidy=%d(%s) charity=%d closing=%d support=%d sl=%d relief=%d,%d trans=%d cred=%d -> u=%d l=%d risk=%d" % [
			c, status, block["credibility"], block["treasury"], block["subsidy"], _flag(block["almshouse"]), _flag(block["chapter_house"]),
			block["transition"], ub, ua, lb, gain, la, rep["tithe"], rep["subsidy"], rep["subsidy_status"], rep["charity"], rep["closing"],
			rep["support"], rep["support_legitimacy"], rep["relief_unrest"], rep["relief_legitimacy"], rep["transition_legitimacy"],
			rep["credibility_after"], m["unrest_after"], m["legitimacy_after"], m["risk_bp"]])
	var ledger := P18.empty_ledger(Prog.empty_ranks())
	for serial in range(1, 41):
		for t in THRESHOLDS:
			for state in CLAIM_STATES:
				var hand := K.draw_hand(serial, 6, 0, t, ledger, _region(serial), Prog.empty_ranks(), [], _claims(state))
				lines.append("hand serial=%d t=%d claims=%d%d%d%d -> %s" % [serial, t, state[0], state[1], state[2], state[3], ",".join(PackedStringArray(hand))])
	var hands := 0
	var church := 0
	var control := 0
	var follow := 0
	for serial in range(1, 1001):
		hands += 1
		if K.draw_hand(serial, 10, 0, 100, ledger, _region(serial), Prog.empty_ranks(), [], _claims([0, 0, 0, 0])).has("church"):
			church += 1
		var later := K.draw_hand(serial, 10, 0, 160, ledger, _region(serial), Prog.empty_ranks(), [], _claims([1, 0, 0, 0]))
		if later.has("open_control"):
			control += 1
		if later.has("almshouse") or later.has("chapter_house"):
			follow += 1
	lines.append("rarity hands=%d church_at_100=%d follow_at_160=%d open_control_at_160=%d" % [hands, church, follow, control])
	for line in lines:
		print(line)
	print("\n".join(lines).sha256_text())
	quit(0)
