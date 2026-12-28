extends SceneTree
## Headless, fixed-seed P16 calibration through the real resolvers. In memory
## only: no save is opened or written except the optional JSON report in user
## data.
##
## 1. Paired neutral runs: each P13 strategy (naive, taxfarm_closed,
##    adaptive, max_legacy; P13 -> P14 -> P15 by P15's own identity step) and
##    each P15 player (research, debt) plays P15 Normal for each seed (default
##    1250-1252 and 1300-1302: 6 x 6 = 36 runs); the same P15 choices are
##    sealed on the neutral P16 fixture (P16ReplayDiagnostic.neutral_step).
##    Every month the P15 and P16 records, slots and both random streams must
##    be equal once the geography block is removed.
## 2. Regional runs: for each of the six regions (its first run number) and
##    each seed, the region-blind P15 research player and the region-aware
##    regional player (app/p16_strategy.gd) play P16 Normal; every month the
##    forecast equals the Seal and the P12-P16 identities hold. Each run is
##    compared with the P15 research player of the same seed (reward pacing:
##    P15 adaptive 9.63 y / 9 LP, research 10.5 y / 8.67 LP). The summary per
##    region and per archetype gives mean years and LP, overthrows and the
##    regional tallies; "calibration balance" reports the spread between the
##    best and worst region (no region may dominate: see
##    docs/P16_STARTING_GEOGRAPHY.md, Calibration).
##
## Usage (from game/, after an import):
##   godot --headless --path . --script res://tests/run_p16_calibration.gd
##   godot --headless --path . --script res://tests/run_p16_calibration.gd -- --months=240 --seeds=1250 --strategies=adaptive --regional=regional
## Output: "calibration pair ..." lines, "calibration region ..." lines,
## "calibration summary ..." lines, "calibration balance ..." lines, the JSON
## report path and "calibration: N runs, 0 failures".
const Rules := preload("res://domain/p16_rules.gd")
const Geo := preload("res://domain/p16_geography.gd")
const Strategy := preload("res://app/p16_strategy.gd")
const P15Strategy := preload("res://app/p15_strategy.gd")
const P13Strategy := preload("res://app/p13_strategy.gd")
const Replay := preload("res://app/p16_replay_diagnostic.gd")
const Month := preload("res://domain/p16_month.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const Climate := preload("res://domain/p6_climate.gd")
const P3 := preload("res://domain/p3_rules.gd")
const REPORT := "user://p16_calibration.json"
## Soft balance targets (reported, never tuned against in code): the mean LP
## of the best region over the worst, and the first-run LP band.
const SPREAD_LP_MAX := 3.0
const FIRST_RUN_LP := [5.0, 9.0]

var _months := 240
var _seeds: Array[int] = [1250, 1251, 1252, 1300, 1301, 1302]
var _strategies: Array[String] = []
var _players: Array[String] = ["research", "debt"]
var _regional: Array[String] = ["research", "regional"]
var _failures := 0


func _initialize() -> void:
	_strategies.assign(P13Strategy.NAMES)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--months="):
			_months = clampi(arg.substr(9).to_int(), 1, 1200)
		elif arg.begins_with("--seeds="):
			_seeds.clear()
			for part in arg.substr(8).split(","):
				_seeds.append(part.to_int())
		elif arg.begins_with("--strategies="):
			_strategies.clear()
			for part in arg.substr(13).split(",", false):
				_strategies.append(part)
		elif arg.begins_with("--players="):
			_players.clear()
			for part in arg.substr(10).split(",", false):
				_players.append(part)
		elif arg.begins_with("--regional="):
			_regional.clear()
			for part in arg.substr(11).split(",", false):
				_regional.append(part)
	var report := {"months": _months, "seeds": _seeds, "pairs": [], "regions": [], "rules": [Rules.RULES_ID, Geo.RULES_ID]}
	var baseline := {}
	for name in _strategies:
		for seed in _seeds:
			var run := _chain_pair(name, seed)
			report["pairs"].append(run)
			print("calibration pair " + _pair_line(run))
	for name in _players:
		for seed in _seeds:
			var run := _player_pair(name, seed)
			report["pairs"].append(run)
			if name == "research":
				baseline[seed] = run
			print("calibration pair " + _pair_line(run))
	var by_region := {}
	var by_archetype := {}
	for name in _regional:
		for region in Geo.all_regions():
			var key := Geo.region_key(region)
			var runs := []
			for seed in _seeds:
				var run := _region_run(name, region, seed)
				report["regions"].append(run)
				runs.append(run)
				print("calibration region " + _region_line(run, baseline.get(seed, {})))
			print("calibration summary " + _summary("strategy=%s region=%s" % [name, key], runs, baseline))
			by_region["%s|%s" % [name, key]] = runs
			var akey := "%s|%s" % [name, region["archetype"]]
			if not by_archetype.has(akey):
				by_archetype[akey] = []
			(by_archetype[akey] as Array).append_array(runs)
		for a in Geo.ARCHETYPES:
			print("calibration summary " + _summary("strategy=%s archetype=%s" % [name, a], by_archetype.get("%s|%s" % [name, a], []), baseline))
		print("calibration balance " + _balance(name, by_region))
	var identical := 0
	for run in report["pairs"]:
		if run["identical"]:
			identical += 1
	print("calibration summary pairs=%d identical=%d months=%d" % [(report["pairs"] as Array).size(), identical, _months])
	var file := FileAccess.open(REPORT, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(report, "  ", true))
		file.close()
		print("calibration report ", ProjectSettings.globalize_path(REPORT))
	print("calibration: %d runs, %d failures" % [(report["pairs"] as Array).size() + (report["regions"] as Array).size(), _failures])
	quit(0 if _failures == 0 else 1)


func _pair_out(name: String, seed: int) -> Dictionary:
	return {"strategy": name, "seed": seed, "sealed": 0, "identical": false, "end": "horizon", "score": 0, "lp": 0, "survived": 0,
		"shortage_months": 0, "final_population": 0, "errors": []}


func _pair_close(out: Dictionary, p15: Variant, p16: Variant, errors: Array[String]) -> Dictionary:
	out["identical"] = errors.is_empty() and p15.is_finished() == p16.is_finished() and p15.status == p16.status and int(p15.total) == int(p16.total)
	if not out["identical"]:
		_failures += 1
		if errors.is_empty():
			errors.append("the runs end differently")
	out["errors"] = errors
	out["end"] = "overthrown" if p16.status == "overthrown" else "horizon"
	out["score"] = int(p16.total)
	out["lp"] = Legacy.award_lp(p16.total)
	out["survived"] = int(p16.score["survived"])
	out["final_population"] = P3.population_total(p16.town.population)
	return out


func _short(record: Dictionary) -> bool:
	return int(record["needs"]["food"]["unmet"]) > 0 or int(record["needs"]["heating"]["unmet"]) > 0


## A P13 player: P13 -> P14 -> P15 and the neutral P16 twin, every month.
func _chain_pair(name: String, seed: int) -> Dictionary:
	var four := Replay.chain(name, seed)
	var errors: Array[String] = []
	var out := _pair_out(name, seed)
	for i in _months:
		if four[0].is_finished() or four[1].is_finished() or four[2].is_finished() or four[3].is_finished():
			break
		var step := Replay.chain_step(name, four[0], four[1], four[2], four[3], errors)
		if step.is_empty():
			break
		four = [step[0], step[1], step[2], step[3]]
		if _short(step[5]):
			out["shortage_months"] += 1
		out["sealed"] = int(out["sealed"]) + 1
	return _pair_close(out, four[2], four[3], errors)


## A P15 player (research or debt) on P15 Normal and the neutral P16 twin.
func _player_pair(name: String, seed: int) -> Dictionary:
	var two := Replay.pair(seed, P15Strategy.talents_of(name))
	var p15: Variant = two[0]
	var p16: Variant = two[1]
	var errors: Array[String] = []
	var out := _pair_out(name, seed)
	for i in _months:
		if p15.is_finished() or p16.is_finished():
			break
		var step := Replay.identity_step(name, p15, p16, errors)
		if step.is_empty():
			break
		p15 = step[0]
		p16 = step[1]
		if _short(step[3]):
			out["shortage_months"] += 1
		out["sealed"] = int(out["sealed"]) + 1
	return _pair_close(out, p15, p16, errors)


func _region_run(name: String, region: Dictionary, seed: int) -> Dictionary:
	var serial := Replay.serial_of(region)
	var out := {"strategy": name, "region": Geo.region_key(region), "serial": serial, "seed": seed, "sealed": 0, "end": "horizon", "end_date": "",
		"score": 0, "lp": 0, "survived": 0, "shortage_months": 0, "final_population": 0, "made": {}, "delta": {}, "bought": 0, "sold": 0,
		"trade_net": 0, "capacity_short": 0, "crisis_months": 0, "crisis_harm_delta": 0, "research_points": 0, "min_coin": 0, "buildings": {}, "errors": []}
	var errors: Array[String] = []
	if serial == 0:
		errors.append("no run number draws " + Geo.region_key(region))
		_failures += 1
		out["errors"] = errors
		return out
	var slot: Variant = Replay.normal_slot(serial, seed, Strategy.talents_of(name))
	var lines := PackedStringArray()
	var tally := {"made": {"food": 0, "stone": 0, "wood": 0}, "delta": {"food": 0, "stone": 0, "wood": 0}}
	for i in _months:
		if slot.is_finished():
			break
		var plan: Variant = Strategy.plan_for(name, slot)
		if plan == null:
			errors.append("no plan at month %d" % (i + 1))
			break
		var next: Variant = Replay.seal(slot, plan, null, lines, errors)
		if next == null:
			break
		var record: Dictionary = next.chronicle.back()
		var ignored: Array[String] = []
		var g: Dictionary = Month.simulate(slot, plan.freeze(), ignored).get("geography", {})
		if not g.is_empty():
			for r in Geo.RESOURCES:
				tally["made"][r] += int(g["production"][r]["made"])
				tally["delta"][r] += int(g["production"][r]["delta"])
			out["capacity_short"] += maxi(0, int(g["trade"]["capacity_base"]) - int(g["trade"]["capacity"]))
			var c: Dictionary = g["crisis"]
			if c["drought"]["active"] or c["storms"]["active"] or c["epidemic"]["active"]:
				out["crisis_months"] += 1
			out["crisis_harm_delta"] += (int(c["drought"]["kept_base"]) - int(c["drought"]["kept"])) + (int(c["storms"]["kept_base"]) - int(c["storms"]["kept"])) \
				+ (int(c["epidemic"]["sick"]) - int(c["epidemic"]["sick_base"]))
		var t: Dictionary = record["trade"]
		out["trade_net"] += int(t["earned"]) - int(t["paid"])
		out["research_points"] += int(record["research"]["points"])
		if int(record["food_supplied"]) < int(record["food_required"]) or int(record["heating_supplied"]) < int(record["heating_required"]):
			out["shortage_months"] += 1
		slot = next
		out["sealed"] = int(out["sealed"]) + 1
		out["min_coin"] = mini(int(out["min_coin"]), int(slot.town.stocks["coin"]))
		if slot.status == "overthrown":
			out["end"] = "overthrown"
			out["end_date"] = Climate.date_label(Climate.view(slot.calendar, slot.town.month - 1))
	if not errors.is_empty():
		_failures += 1
	out["errors"] = errors
	out["made"] = tally["made"]
	out["delta"] = tally["delta"]
	out["score"] = int(slot.total)
	out["lp"] = Legacy.award_lp(slot.total)
	out["survived"] = int(slot.score["survived"])
	out["final_population"] = P3.population_total(slot.town.population)
	out["buildings"] = slot.town.buildings.duplicate()
	return out


func _pair_line(run: Dictionary) -> String:
	return "strategy=%s seed=%d sealed=%d identical=%s end=%s survived=%d years=%.1f score=%d lp=%d shortage_months=%d final_pop=%d errors=%s" % [
		run["strategy"], run["seed"], run["sealed"], run["identical"], run["end"], run["survived"], float(run["survived"]) / 12.0, run["score"],
		run["lp"], run["shortage_months"], run["final_population"], JSON.stringify(run["errors"])]


func _region_line(run: Dictionary, base: Dictionary) -> String:
	var delta := ""
	if not base.is_empty():
		delta = " vs_p15_research: years=%+.1f score=%+d lp=%+d shortage_months=%+d" % [(float(run["survived"]) - float(base["survived"])) / 12.0,
			int(run["score"]) - int(base["score"]), int(run["lp"]) - int(base["lp"]), int(run["shortage_months"]) - int(base["shortage_months"])]
	return "strategy=%s region=%s serial=%d seed=%d sealed=%d end=%s%s survived=%d years=%.1f score=%d lp=%d shortage_months=%d final_pop=%d made=%s delta=%s trade_net=%d capacity_short=%d crisis_months=%d crisis_harm_delta=%d research_points=%d min_coin=%d errors=%s%s" % [
		run["strategy"], run["region"], run["serial"], run["seed"], run["sealed"], run["end"],
		("@" + str(run["end_date"])) if not str(run["end_date"]).is_empty() else "", run["survived"], float(run["survived"]) / 12.0, run["score"],
		run["lp"], run["shortage_months"], run["final_population"], JSON.stringify(run["made"]), JSON.stringify(run["delta"]), run["trade_net"],
		run["capacity_short"], run["crisis_months"], run["crisis_harm_delta"], run["research_points"], run["min_coin"], JSON.stringify(run["errors"]), delta]


func _means(runs: Array) -> Dictionary:
	var years := 0.0
	var lp := 0.0
	var shortage := 0.0
	var overthrown := 0
	for run in runs:
		years += float(run["survived"]) / 12.0
		lp += float(run["lp"])
		shortage += float(run["shortage_months"])
		if run["end"] == "overthrown":
			overthrown += 1
	var n := maxf(1.0, float(runs.size()))
	return {"years": years / n, "lp": lp / n, "shortage": shortage / n, "overthrown": overthrown, "runs": runs.size()}


func _summary(label: String, runs: Array, base: Dictionary) -> String:
	var m := _means(runs)
	var gain := 0.0
	var lp_gain := 0.0
	for run in runs:
		if base.has(run["seed"]):
			gain += float(int(run["score"]) - int(base[run["seed"]]["score"]))
			lp_gain += float(int(run["lp"]) - int(base[run["seed"]]["lp"]))
	var n := maxf(1.0, float(runs.size()))
	return "%s runs=%d overthrown=%d mean_years=%.2f mean_lp=%.2f mean_shortage_months=%.1f mean_score_vs_p15_research=%+.1f mean_lp_vs_p15_research=%+.2f" % [
		label, m["runs"], m["overthrown"], m["years"], m["lp"], m["shortage"], gain / n, lp_gain / n]


## The best and worst region of strategy name by mean LP: a spread above
## SPREAD_LP_MAX, or a mean outside FIRST_RUN_LP, is reported as "review".
func _balance(name: String, by_region: Dictionary) -> String:
	var best := ""
	var worst := ""
	var best_lp := -1.0
	var worst_lp := 1.0e9
	var all := []
	for key in by_region:
		if not str(key).begins_with(name + "|"):
			continue
		var m := _means(by_region[key])
		all.append_array(by_region[key])
		if float(m["lp"]) > best_lp:
			best_lp = m["lp"]
			best = str(key).substr(name.length() + 1)
		if float(m["lp"]) < worst_lp:
			worst_lp = m["lp"]
			worst = str(key).substr(name.length() + 1)
	var overall := _means(all)
	var spread := best_lp - worst_lp
	var ok: bool = spread <= SPREAD_LP_MAX and float(overall["lp"]) >= float(FIRST_RUN_LP[0]) and float(overall["lp"]) <= float(FIRST_RUN_LP[1])
	return "strategy=%s best=%s best_lp=%.2f worst=%s worst_lp=%.2f spread_lp=%.2f mean_years=%.2f mean_lp=%.2f overthrown=%d/%d status=%s" % [
		name, best, best_lp, worst, worst_lp, spread, overall["years"], overall["lp"], overall["overthrown"], overall["runs"], "ok" if ok else "review"]
