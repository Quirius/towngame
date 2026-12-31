extends SceneTree
## Prints, from the real P20 functions (domain/p20_difficulty.gd and the P7
## risk it reuses), the lines of the independent Python reference
## tests/reference/p20_difficulty_reference.py: the effective World Pressure
## of months 0..240, the final score and score LP of fixed totals, the Hard
## political month of 300 synthetic months (from the same 31-bit LCG in both
## programs), and the achievement ladder of a fixed award sequence, then the
## SHA-256 of all lines before it. Stage C pins the digest after the two
## programs agree.
const D := preload("res://domain/p20_difficulty.gd")
const Politics := preload("res://domain/p7_politics.gd")
const Legacy := preload("res://domain/p11_legacy.gd")

const CASES := 300
const BASES := [0, 1, 2, 3, 99, 100, 101, 199, 333, 334, 499, 500, 666, 667, 1000, 1879, 1880]
const LADDER := [[1, 380, "none"], [2, 499, "none"], [3, 500, "none"], [4, 260, "thriving"], [5, 900, "none"], [6, 120, "trade"]]

var _x := 0


func _next() -> int:
	_x = (_x * 1103515245 + 12345) % 2147483648
	return _x


func _initialize() -> void:
	var lines := PackedStringArray()
	for p in range(0, 241):
		lines.append("pressure %d normal=%d hard=%d" % [p, D.effective_pressure("normal", p), D.effective_pressure("hard", p)])
	for base in BASES:
		var n := D.final_score("normal", base)
		var h := D.final_score("hard", base)
		lines.append("score base=%d normal=%d hard=%d lp_normal=%d lp_hard=%d" % [base, n, h, Legacy.award_lp(n), Legacy.award_lp(h)])
	for c in CASES:
		_x = 5000 + c
		var ub := _next() % 101
		var target := _next() % 101
		var ua := Politics.step_unrest(ub, target)
		var lb := _next() % 101
		var gain := 1 if _next() % 3 == 0 else 0
		var loss := _next() % 8
		var la := clampi(lb + gain - loss, 0, 100)
		var month := {"legitimacy_after": la, "legitimacy_before": lb, "legitimacy_gain": gain, "overthrown": false, "risk_bp": Politics.risk_bp(ua, la),
			"roll": 0, "target": target, "unrest_after": ua, "unrest_before": ub}
		var out := D.politics_of("hard", month)
		var m: Dictionary = out["month"]
		lines.append("politics case=%d u=%d>%d t=%d l=%d+%d>%d hard u=%d l=%d risk=%d extra=%d,%d" % [c, ub, ua, target, lb, gain, la, m["unrest_after"],
			m["legitimacy_after"], m["risk_bp"], out["unrest_extra"], out["legitimacy_extra"]])
	var a := D.no_achievements()
	for step in LADDER:
		var lp := Legacy.award_lp(int(step[1]))
		var hard_ok := D.award_blocker(a, "hard", "none").is_empty()
		var ambition_ok := D.award_blocker(a, "normal", "thriving").is_empty()
		a = D.achievements_after(a, int(step[0]), lp, str(step[2]))
		lines.append("achieve serial=%d lp=%d before hard=%s ambition=%s -> %s,%d,%s,%d" % [step[0], lp, str(hard_ok), str(ambition_ok), str(a["ambitions"]),
			a["ambitions_by"], str(a["hard"]), a["hard_by"]])
	for line in lines:
		print(line)
	print("\n".join(lines).sha256_text())
	quit(0)
