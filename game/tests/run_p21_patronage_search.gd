extends SceneTree
## Holy Patronage route search (Stage B; in memory, writes nothing). For each
## card policy of P21PatronageFixture.POLICIES and each run of the range: the
## card-level route first (cheap: do the seeded hands, with choices only,
## offer the Church and later Open Control within ROUTE_INDEX_MAX
## milestones?), then, only for those, the whole guided route through the real
## resolver (P21PatronageFixture.simulate_route: the warm-up, the route's
## cards, the suggested subsidy, the adaptive suggested plan, every Seal)
## until every practice objective is met, the town falls or GUIDED_SEALS_MAX
## Seals pass. Nothing is injected and no stream, weight or rarity changes.
##
##   godot --headless --path game --script res://tests/run_p21_patronage_search.gd -- --serials=1-300 --policies=0,1,2
##   (add --all=1 to keep searching after the first complete route)
##
## Prints one "p21 patronage card-level ..." line per run whose hands meet
## both cards, one "p21 patronage route ..." line per simulated run, and for
## the first complete route (shortest guided part among complete ones when
## --all=1) the "p21 patronage candidate" line with the constants to set in
## app/p21_patronage_fixture.gd (SERIAL, POLICY). Exits 0 when a candidate was
## found, 1 otherwise (then the best partial routes are listed).
const F := preload("res://app/p21_patronage_fixture.gd")


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(name + "="):
			return a.substr(name.length() + 1)
	return fallback


func _initialize() -> void:
	var span := _arg("--serials", "1-300").split("-")
	var first := int(span[0])
	var last := int(span[1]) if span.size() > 1 else first
	var policies := []
	for p in _arg("--policies", "0,1,2").split(","):
		policies.append(int(p))
	var keep_going := _arg("--all", "0") == "1"
	var started := Time.get_ticks_msec()
	var card_hits := 0
	var simulated := 0
	var best: Dictionary = {}
	var partial: Array = []
	for policy in policies:
		if policy < 0 or policy >= F.POLICIES.size():
			continue
		for serial in range(first, last + 1):
			var route := F.card_route(serial, policy)
			if route.is_empty():
				print("p21 patronage card-level run=%d policy=%d draw failed" % [serial, policy])
				continue
			var marks := F.marks(route)
			if int(marks["church"]) < 0 or int(marks["control"]) < 0:
				continue
			card_hits += 1
			print("p21 patronage card-level run=%d policy=%d church=%d@%d control=%d@%d" % [serial, policy, marks["church"],
				route[int(marks["church"])]["threshold"], marks["control"], route[int(marks["control"])]["threshold"]])
			var t := Time.get_ticks_msec()
			var result := F.simulate_route(serial, policy)
			simulated += 1
			print("p21 patronage route run=%d policy=%d ok=%s reason=%s checkpoint_month=%d checkpoint_pop=%d founded=%d subsidy_paid=%d charity=%d controlled=%d complete=%d guided_seals=%d hardship_months=%d charity_total=%d subsidy_total=%d credibility=%d ms=%d" % [
				serial, policy, str(result["ok"]), result["reason"], result["checkpoint_month"], result["checkpoint_population"], result["founded_month"],
				result["first_subsidy_month"], result["first_charity_month"], result["controlled_month"], result["complete_month"], result["guided_seals"],
				result["hardship_months"], result["charity_total"], result["subsidy_total"], result["credibility"], Time.get_ticks_msec() - t])
			if bool(result["ok"]):
				if best.is_empty() or int(result["guided_seals"]) < int(best["guided_seals"]):
					best = result
				if not keep_going:
					break
			else:
				partial.append(result)
		if not best.is_empty() and not keep_going:
			break
	print("p21 patronage search: runs %d-%d policies=%s card_level_hits=%d simulated=%d ms=%d" % [first, last, str(policies), card_hits, simulated,
		Time.get_ticks_msec() - started])
	if best.is_empty():
		partial.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _progress(a) > _progress(b))
		for r in partial.slice(0, 5):
			print("p21 patronage partial run=%d policy=%d reason=%s founded=%d subsidy_paid=%d charity=%d controlled=%d" % [r["serial"], r["policy"], r["reason"],
				r["founded_month"], r["first_subsidy_month"], r["first_charity_month"], r["controlled_month"]])
		print("p21 patronage candidate: NONE (no complete route in this range; widen --serials or review the policies)")
		quit(1)
		return
	print("p21 patronage candidate serial=%d policy=%d checkpoint_month=%d church_threshold=%d control_threshold=%d guided_seals=%d cards=%s" % [best["serial"],
		best["policy"], best["checkpoint_month"], best["church_threshold"], best["control_threshold"], best["guided_seals"], ",".join(PackedStringArray(best["cards"]))])
	print("p21 patronage set: const SERIAL := %d / const POLICY := %d (app/p21_patronage_fixture.gd)" % [best["serial"], best["policy"]])
	quit(0)


func _progress(r: Dictionary) -> int:
	var n := 0
	for key in ["founded_month", "first_subsidy_month", "first_charity_month", "controlled_month"]:
		if int(r[key]) > 0:
			n += 1
	return n
