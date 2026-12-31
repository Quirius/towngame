extends SceneTree
const S := preload("res://domain/p18_specialization.gd")
var checks := 0
var failures := 0

func ck(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + label)

func _initialize() -> void:
	for primary in S.IDENTITIES:
		for secondary in S.IDENTITIES:
			if primary == secondary:
				continue
			var points := {"agriculture": 0, "forestry": 0, "mining": 0, "trade_craft": 0, "preparedness": 0, "civic": 0}
			var state := S.empty()
			for unused in range(10):
				points["civic"] += 1
				state = S.after_claim(state, points, "civic", false)
				points["preparedness"] += 1
				state = S.after_claim(state, points, "preparedness", false)
			ck(state == S.empty(), "secondary tags never lock")
			for i in range(3):
				points[primary] += 1
				state = S.after_claim(state, points, primary, false)
				ck(state == S.empty(), "only threshold locks")
				ck(S.would_lock(state, points, primary) == (i == 2), "precise warning")
			for i in range(3):
				points[secondary] += 1
				state = S.after_claim(state, points, secondary, false)
			ck(not S.hybrid_eligible(state, points, primary, secondary), "not before recognition")
			points[primary] += 1
			state = S.after_claim(state, points, primary, false)
			ck(state == {"primary": primary, "tier": 1, "guarantee": 1}, "primary locks and promises tier 1")
			ck(S.hybrid_eligible(state, points, primary, secondary), "hybrid unlocked by secondary 3")
			ck(S.hybrid_eligible(state, points, secondary, primary), "pair order irrelevant")
			ck(not S.would_lock(state, points, secondary), "no accidental second primary")
			ck(not S.exclusive_eligible(state, secondary, 1), "secondary exclusive remains locked")
			ck(S.exclusive_eligible(state, primary, 1), "tier 1 available")
			ck(not S.exclusive_eligible(state, primary, 2), "tier 2 unavailable")
			# Promise lasts if card unavailable; then a resolved guaranteed offer consumes it.
			points[secondary] += 1
			state = S.after_claim(state, points, secondary, false)
			ck(state["primary"] == primary and state["guarantee"] == 1, "first lock persists, undelivered promise preserved")
			points[secondary] += 1
			state = S.after_claim(state, points, secondary, true)
			ck(state["primary"] == primary and state["guarantee"] == 0, "delivered promise consumed even on nonmatching pick")
			for i in range(5, 11):
				points[primary] += 1
				state = S.after_claim(state, points, primary, true)
				ck(int(state["tier"]) == S.tier_for(i), "tier thresholds exact")
				ck(int(state["guarantee"]) == (2 if i == 7 else (3 if i == 10 else 0)), "tier promise once")
			for i in range(20):
				points[secondary] += 1
				state = S.after_claim(state, points, secondary, false)
			ck(state["primary"] == primary and state["tier"] == 3, "largest affinity cannot replace primary")
			for tier in range(1, 4):
				ck(S.exclusive_eligible(state, primary, tier), "retains prior rewards")
				ck(not S.exclusive_eligible(state, secondary, tier), "no secondary exclusive")
	print("P18 specialization pure: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
