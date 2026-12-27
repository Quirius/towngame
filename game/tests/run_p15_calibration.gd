extends SceneTree
## Headless, fixed-seed P15 calibration through the real resolvers. In memory
## only: no save is opened or written except the optional JSON report in user
## data.
##
## 1. Paired no-research runs: each P13 strategy (app/p13_strategy.gd:
##    naive, taxfarm_closed, adaptive, max_legacy) plays P13 Normal for each
##    seed (default 1250-1252 and 1300-1302: 4 x 6 = 24 runs); the same
##    choices are sealed on P14 Normal and on P15 Normal with no scholars, no
##    discovery and no debt (P15ReplayDiagnostic.identity_step). Every month
##    the P14 and P15 records and slots must be equal once the P15 wrapper is
##    removed. Seed 1250 is the real Normal; other seeds replace the calendar
##    seed and both streams exactly as tests/run_p14_calibration.gd does.
## 2. Research runs: the research-aware strategy and the debt stress strategy
##    (app/p15_strategy.gd) play P15 Normal for each seed; every month the
##    forecast equals the Seal and the P12-P15 identities hold. The summary
##    records research Coin and points, discoveries, the institutions built,
##    the debt (months, deepest, longest), survival and LP, and compares them
##    with the paired adaptive run of the same seed (reward pacing; P14
##    adaptive 9.63 y / 9 LP and production-aware 9.44 y / 8.83 LP).
##
## Usage (from game/, after an import):
##   godot --headless --path . --script res://tests/run_p15_calibration.gd
##   godot --headless --path . --script res://tests/run_p15_calibration.gd -- --months=240 --seeds=1250 --strategies=adaptive --research=research
## Output: "calibration pair ..." lines, "calibration research ..." lines,
## "calibration summary ..." lines, the JSON report path and
## "calibration: N runs, 0 failures".
const Rules := preload("res://domain/p15_rules.gd")
const Strategy := preload("res://app/p15_strategy.gd")
const P13Strategy := preload("res://app/p13_strategy.gd")
const Replay := preload("res://app/p15_replay_diagnostic.gd")
const SlotScript := preload("res://domain/p15_state.gd")
const CrisisRules := preload("res://domain/p12_crises.gd")
const RngScript := preload("res://domain/deterministic_rng.gd")
const P13Slot := preload("res://domain/p13_state.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const Climate := preload("res://domain/p6_climate.gd")
const P3 := preload("res://domain/p3_rules.gd")
const REPORT := "user://p15_calibration.json"

var _months := 240
var _seeds: Array[int] = [1250, 1251, 1252, 1300, 1301, 1302]
var _strategies: Array[String] = []
var _research: Array[String] = []
var _failures := 0


func _initialize() -> void:
	_strategies.assign(P13Strategy.NAMES)
	_research.assign(Strategy.RESEARCH_NAMES)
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
		elif arg.begins_with("--research="):
			_research.clear()
			for part in arg.substr(11).split(",", false):
				_research.append(part)
	var report := {"months": _months, "seeds": _seeds, "pairs": [], "research": [], "rules": [Rules.RULES_ID]}
	var adaptive := {}
	for name in _strategies:
		for seed in _seeds:
			var run := _pair(name, seed)
			report["pairs"].append(run)
			if name == "adaptive":
				adaptive[seed] = run
			print("calibration pair " + _pair_line(run))
	for name in _research:
		var runs := []
		for seed in _seeds:
			var run := _research_run(name, seed)
			report["research"].append(run)
			runs.append(run)
			print("calibration research " + _research_line(run, adaptive.get(seed, {})))
		print("calibration summary " + _summary(name, runs, adaptive))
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
	print("calibration: %d runs, %d failures" % [(report["pairs"] as Array).size() + (report["research"] as Array).size(), _failures])
	quit(0 if _failures == 0 else 1)


func _pair(name: String, seed: int) -> Dictionary:
	var three := Replay.triplets(name, seed)
	var twin: Variant = three[0]
	var p14: Variant = three[1]
	var slot: Variant = three[2]
	var errors: Array[String] = []
	var out := {"strategy": name, "seed": seed, "sealed": 0, "identical": false, "end": "horizon", "score": 0, "lp": 0, "survived": 0,
		"shortage_months": 0, "final_population": 0, "errors": []}
	for i in _months:
		if twin.is_finished() or p14.is_finished() or slot.is_finished():
			break
		var step := Replay.identity_step(name, twin, p14, slot, errors)
		if step.is_empty():
			break
		twin = step[0]
		p14 = step[1]
		slot = step[2]
		var record: Dictionary = step[4]
		if int(record["needs"]["food"]["unmet"]) > 0 or int(record["needs"]["heating"]["unmet"]) > 0:
			out["shortage_months"] += 1
		out["sealed"] = int(out["sealed"]) + 1
	out["identical"] = errors.is_empty() and p14.is_finished() == slot.is_finished() and p14.status == slot.status and int(p14.total) == int(slot.total)
	if not out["identical"]:
		_failures += 1
		if errors.is_empty():
			errors.append("the runs end differently")
	out["errors"] = errors
	out["end"] = "overthrown" if slot.status == "overthrown" else "horizon"
	out["score"] = int(slot.total)
	out["lp"] = Legacy.award_lp(slot.total)
	out["survived"] = int(slot.score["survived"])
	out["final_population"] = P3.population_total(slot.town.population)
	return out


func _research_run(name: String, seed: int) -> Dictionary:
	var slot: Variant = SlotScript.open_p15("normal", 0, 1, Strategy.talents_of(name))
	if seed != 1250:
		slot.calendar["seed"] = seed
		slot.events = RngScript.from_seed(seed, CrisisRules.EVENT_STREAM)
		slot.rng = RngScript.from_seed(seed, P13Slot.POLITICAL_STREAM)
	var out := {"strategy": name, "seed": seed, "sealed": 0, "end": "horizon", "end_date": "", "score": 0, "lp": 0, "survived": 0,
		"shortage_months": 0, "final_population": 0, "paid": 0, "earned": 0, "research_coin": 0, "points": 0, "discoveries": 0, "first_discovery": 0,
		"debt_months": 0, "deepest": 0, "longest": 0, "max_pressure": 0, "erosion": 0, "min_coin": 0, "max_coin": 0, "halls": 0, "irrigation": 0,
		"granary_upgrades": 0, "infirmaries": 0, "buildings": {}, "errors": []}
	var errors: Array[String] = []
	var lines := PackedStringArray()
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
		var row: Dictionary = next.chronicle.back()
		var t: Dictionary = row["trade"]
		out["paid"] += int(t["paid"])
		out["earned"] += int(t["earned"])
		out["research_coin"] += int(row["research"]["coin"])
		out["points"] += int(row["research"]["points"])
		if row["research"]["discovered"] != Rules.NO_DISCOVERY:
			out["discoveries"] += 1
			if int(out["first_discovery"]) == 0:
				out["first_discovery"] = i + 1
		var closing: int = int(row["treasury"]["closing"])
		if closing < 0:
			out["debt_months"] += 1
			out["deepest"] = maxi(int(out["deepest"]), -closing)
			out["longest"] = maxi(int(out["longest"]), int(row["treasury"]["debt_months"]))
		out["max_pressure"] = maxi(int(out["max_pressure"]), int(next.politics["debt_pressure"]))
		out["erosion"] += int(next.politics["debt_erosion"])
		if int(row["food_supplied"]) < int(row["food_required"]) or int(row["heating_supplied"]) < int(row["heating_required"]):
			out["shortage_months"] += 1
		slot = next
		out["sealed"] = int(out["sealed"]) + 1
		out["min_coin"] = mini(int(out["min_coin"]), int(slot.town.stocks["coin"]))
		out["max_coin"] = maxi(int(out["max_coin"]), int(slot.town.stocks["coin"]))
		if slot.status == "overthrown":
			out["end"] = "overthrown"
			out["end_date"] = Climate.date_label(Climate.view(slot.calendar, slot.town.month - 1))
	if not errors.is_empty():
		_failures += 1
	out["errors"] = errors
	out["score"] = int(slot.total)
	out["lp"] = Legacy.award_lp(slot.total)
	out["survived"] = int(slot.score["survived"])
	out["final_population"] = P3.population_total(slot.town.population)
	out["buildings"] = slot.town.buildings.duplicate()
	out["halls"] = int(slot.town.buildings.get(Rules.HALL_KIND, 0))
	out["irrigation"] = int(slot.town.buildings.get(Rules.IRRIGATION_KIND, 0))
	out["granary_upgrades"] = int(slot.town.buildings.get(Rules.GRANARY_UPGRADE_KIND, 0))
	out["infirmaries"] = int(slot.town.buildings.get(Rules.INFIRMARY_KIND, 0))
	return out


func _pair_line(run: Dictionary) -> String:
	return "strategy=%s seed=%d sealed=%d identical=%s end=%s survived=%d years=%.1f score=%d lp=%d shortage_months=%d final_pop=%d errors=%s" % [
		run["strategy"], run["seed"], run["sealed"], run["identical"], run["end"], run["survived"], float(run["survived"]) / 12.0, run["score"],
		run["lp"], run["shortage_months"], run["final_population"], JSON.stringify(run["errors"])]


func _research_line(run: Dictionary, base: Dictionary) -> String:
	var delta := ""
	if not base.is_empty():
		delta = " vs_adaptive: years=%+.1f score=%+d lp=%+d shortage_months=%+d" % [(float(run["survived"]) - float(base["survived"])) / 12.0,
			int(run["score"]) - int(base["score"]), int(run["lp"]) - int(base["lp"]), int(run["shortage_months"]) - int(base["shortage_months"])]
	return "strategy=%s seed=%d sealed=%d end=%s%s survived=%d years=%.1f score=%d lp=%d shortage_months=%d final_pop=%d trade_net=%d research_coin=%d points=%d discoveries=%d first_discovery=%d halls=%d irrigation=%d granary_upgrades=%d infirmaries=%d debt_months=%d deepest=%d longest=%d max_pressure=%d erosion=%d min_coin=%d max_coin=%d errors=%s%s" % [
		run["strategy"], run["seed"], run["sealed"], run["end"], ("@" + str(run["end_date"])) if not str(run["end_date"]).is_empty() else "",
		run["survived"], float(run["survived"]) / 12.0, run["score"], run["lp"], run["shortage_months"], run["final_population"],
		int(run["earned"]) - int(run["paid"]), run["research_coin"], run["points"], run["discoveries"], run["first_discovery"], run["halls"],
		run["irrigation"], run["granary_upgrades"], run["infirmaries"], run["debt_months"], run["deepest"], run["longest"], run["max_pressure"],
		run["erosion"], run["min_coin"], run["max_coin"], JSON.stringify(run["errors"]), delta]


func _summary(name: String, runs: Array, adaptive: Dictionary) -> String:
	var years := 0.0
	var lp := 0.0
	var gain := 0.0
	var lp_gain := 0.0
	var discoveries := 0.0
	var debt := 0.0
	var overthrown := 0
	for run in runs:
		years += float(run["survived"]) / 12.0
		lp += float(run["lp"])
		discoveries += float(run["discoveries"])
		debt += float(run["debt_months"])
		if adaptive.has(run["seed"]):
			gain += float(int(run["score"]) - int(adaptive[run["seed"]]["score"]))
			lp_gain += float(int(run["lp"]) - int(adaptive[run["seed"]]["lp"]))
		if run["end"] == "overthrown":
			overthrown += 1
	var n := maxf(1.0, float(runs.size()))
	return "strategy=%s runs=%d overthrown=%d mean_years=%.2f mean_lp=%.2f mean_discoveries=%.2f mean_debt_months=%.1f mean_score_vs_adaptive=%+.1f mean_lp_vs_adaptive=%+.2f" % [
		name, runs.size(), overthrown, years / n, lp / n, discoveries / n, debt / n, gain / n, lp_gain / n]
