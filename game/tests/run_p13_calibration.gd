extends SceneTree
## Headless, fixed-seed P13 calibration through the real resolvers. In memory
## only: no save is opened or written except the optional JSON report in user
## data.
##
## 1. Paired no-trade runs: each P12 strategy (app/p12_strategy.gd: naive,
##    taxfarm_closed, adaptive, max_legacy) plays P12 Normal for each seed
##    (default 1250-1252 and 1300-1302: 4 x 6 = 24 runs), and the same choices, with every
##    trade order off, are sealed on P13 Normal (P13ReplayDiagnostic.
##    identity_step). Every month the P12 and P13 records and slots (stocks,
##    needs, politics, scores, crisis draws, world pressure, both random
##    streams, Chronicle rows) must be equal once the versioned P13 wrapper is
##    removed. Seed 1250 is the real Normal; other seeds replace the calendar
##    seed and both streams exactly as tests/run_p12_calibration.gd does.
## 2. Market runs: the market-aware adaptive strategy and the stress strategy
##    (app/p13_strategy.gd) play P13 Normal for each seed; every month the
##    forecast equals the Seal and the P12 and P13 identities hold. The
##    summary compares them with the paired adaptive run of the same seed.
##
## Usage (from game/, after an import):
##   godot --headless --path . --script res://tests/run_p13_calibration.gd
##   godot --headless --path . --script res://tests/run_p13_calibration.gd -- --months=240 --seeds=1250,1251 --strategies=adaptive --market=market
## Output: one "calibration pair ..." line per paired run, one "calibration
## market ..." line per market run, "calibration summary ..." lines, the JSON
## report path and "calibration: N runs, 0 failures".
const Month := preload("res://domain/p13_month.gd")
const MarketRules := preload("res://domain/p13_market.gd")
const Strategy := preload("res://app/p13_strategy.gd")
const P12Strategy := preload("res://app/p12_strategy.gd")
const Replay := preload("res://app/p13_replay_diagnostic.gd")
const P12Replay := preload("res://app/p12_replay_diagnostic.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const Climate := preload("res://domain/p6_climate.gd")
const P3 := preload("res://domain/p3_rules.gd")
const REPORT := "user://p13_calibration.json"

var _months := 240
var _seeds: Array[int] = [1250, 1251, 1252, 1300, 1301, 1302]
var _strategies: Array[String] = []
var _market: Array[String] = []
var _failures := 0


func _initialize() -> void:
	_strategies.assign(P12Strategy.NAMES)
	_market.assign(Strategy.MARKET_NAMES)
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
		elif arg.begins_with("--market="):
			_market.clear()
			for part in arg.substr(9).split(",", false):
				_market.append(part)
	var report := {"months": _months, "seeds": _seeds, "pairs": [], "market": [], "rules": [MarketRules.RULES_ID]}
	var adaptive := {}
	for name in _strategies:
		for seed in _seeds:
			var run := _pair(name, seed)
			report["pairs"].append(run)
			if name == "adaptive":
				adaptive[seed] = run
			print("calibration pair " + _pair_line(run))
	for name in _market:
		var runs := []
		for seed in _seeds:
			var run := _market_run(name, seed)
			report["market"].append(run)
			runs.append(run)
			print("calibration market " + _market_line(run, adaptive.get(seed, {})))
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
	print("calibration: %d runs, %d failures" % [(report["pairs"] as Array).size() + (report["market"] as Array).size(), _failures])
	quit(0 if _failures == 0 else 1)


func _pair(name: String, seed: int) -> Dictionary:
	var pair := Replay.twins(name, seed)
	var twin: Variant = pair[0]
	var slot: Variant = pair[1]
	var errors: Array[String] = []
	var out := {"strategy": name, "seed": seed, "sealed": 0, "identical": false, "end": "horizon", "score": 0, "lp": 0, "survived": 0,
		"shortage_months": 0, "final_population": 0, "errors": []}
	for i in _months:
		if twin.is_finished() or slot.is_finished():
			break
		var step := Replay.identity_step(name, twin, slot, errors)
		if step.is_empty():
			break
		twin = step[0]
		slot = step[1]
		var record: Dictionary = step[3]
		if int(record["needs"]["food"]["unmet"]) > 0 or int(record["needs"]["heating"]["unmet"]) > 0:
			out["shortage_months"] += 1
		out["sealed"] = int(out["sealed"]) + 1
	out["identical"] = errors.is_empty() and twin.is_finished() == slot.is_finished() and twin.status == slot.status and int(twin.total) == int(slot.total)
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


@warning_ignore("integer_division")
func _market_run(name: String, seed: int) -> Dictionary:
	var slot: Variant = Replay.twins("adaptive", seed)[1]
	var out := {"strategy": name, "seed": seed, "sealed": 0, "end": "horizon", "end_date": "", "score": 0, "lp": 0, "survived": 0,
		"shortage_months": 0, "final_population": 0, "bought": {"food": 0, "stone": 0, "wood": 0}, "sold": {"food": 0, "stone": 0, "wood": 0},
		"paid": 0, "earned": 0, "trade_months": 0, "capacity_full_months": 0, "markets": 0, "max_coin": 0, "food_buy": [999, 0], "wood_sell": [999, 0],
		"buildings": {}, "errors": []}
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
		var q: Dictionary = MarketRules.quotes(slot.month_index(), slot.crises, slot.town.market_momentum)
		out["food_buy"] = [mini(int(out["food_buy"][0]), int(q["food"]["buy"])), maxi(int(out["food_buy"][1]), int(q["food"]["buy"]))]
		out["wood_sell"] = [mini(int(out["wood_sell"][0]), int(q["wood"]["sell"])), maxi(int(out["wood_sell"][1]), int(q["wood"]["sell"]))]
		for good in MarketRules.GOODS:
			out["bought"][good] += int(t["bought"][good])
			out["sold"][good] += int(t["sold"][good])
		out["paid"] += int(t["paid"])
		out["earned"] += int(t["earned"])
		if int(t["used"]) > 0:
			out["trade_months"] += 1
		if int(t["used"]) > 0 and int(t["used"]) == int(t["capacity"]):
			out["capacity_full_months"] += 1
		if int(row["food_supplied"]) < int(row["food_required"]) or int(row["heating_supplied"]) < int(row["heating_required"]):
			out["shortage_months"] += 1
		slot = next
		out["sealed"] = int(out["sealed"]) + 1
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
	out["markets"] = int(slot.town.buildings.get("market", 0))
	return out


func _pair_line(run: Dictionary) -> String:
	return "strategy=%s seed=%d sealed=%d identical=%s end=%s survived=%d years=%.1f score=%d lp=%d shortage_months=%d final_pop=%d errors=%s" % [
		run["strategy"], run["seed"], run["sealed"], run["identical"], run["end"], run["survived"], float(run["survived"]) / 12.0, run["score"],
		run["lp"], run["shortage_months"], run["final_population"], JSON.stringify(run["errors"])]


func _market_line(run: Dictionary, base: Dictionary) -> String:
	var delta := ""
	if not base.is_empty():
		delta = " vs_adaptive: years=%+.1f score=%+d shortage_months=%+d" % [(float(run["survived"]) - float(base["survived"])) / 12.0,
			int(run["score"]) - int(base["score"]), int(run["shortage_months"]) - int(base["shortage_months"])]
	return "strategy=%s seed=%d sealed=%d end=%s%s survived=%d years=%.1f score=%d lp=%d shortage_months=%d final_pop=%d bought=%s sold=%s paid=%d earned=%d trade_months=%d capacity_full=%d markets=%d max_coin=%d food_buy=%s wood_sell=%s errors=%s%s" % [
		run["strategy"], run["seed"], run["sealed"], run["end"], ("@" + str(run["end_date"])) if not str(run["end_date"]).is_empty() else "",
		run["survived"], float(run["survived"]) / 12.0, run["score"], run["lp"], run["shortage_months"], run["final_population"],
		JSON.stringify(run["bought"], "", true), JSON.stringify(run["sold"], "", true), run["paid"], run["earned"], run["trade_months"],
		run["capacity_full_months"], run["markets"], run["max_coin"], JSON.stringify(run["food_buy"]), JSON.stringify(run["wood_sell"]),
		JSON.stringify(run["errors"]), delta]


func _summary(name: String, runs: Array, adaptive: Dictionary) -> String:
	var years := 0.0
	var lp := 0.0
	var net := 0.0
	var gain := 0.0
	var overthrown := 0
	for run in runs:
		years += float(run["survived"]) / 12.0
		lp += float(run["lp"])
		net += float(int(run["earned"]) - int(run["paid"]))
		if adaptive.has(run["seed"]):
			gain += float(int(run["score"]) - int(adaptive[run["seed"]]["score"]))
		if run["end"] == "overthrown":
			overthrown += 1
	var n := maxf(1.0, float(runs.size()))
	return "strategy=%s runs=%d overthrown=%d mean_years=%.2f mean_lp=%.2f mean_trade_net_coin=%.1f mean_score_vs_adaptive=%+.1f" % [name, runs.size(),
		overthrown, years / n, lp / n, net / n, gain / n]
