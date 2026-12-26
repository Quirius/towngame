extends SceneTree
## Headless, fixed-seed P12 calibration through the real P12 resolver
## (P12Month.resolve: the same month, political roll, crisis generation,
## score and Chronicle as a player's Seal). In memory only: no save is
## opened or written except the optional JSON report in user data.
##
## Each strategy (app/p12_strategy.gd: naive, taxfarm_closed, adaptive,
## max_legacy) plays P12 Normal from March 1250 until an overthrow or the
## horizon, for each seed. Seed 1250 is the real P12 Normal (calendar 1250,
## events (1250, 12), politics (42, 54)); other seeds replace the calendar
## seed, the event stream seed and the political stream seed with the same
## number (calibration variants only, never a playable save).
##
## Usage (from game/, after an import):
##   godot --headless --path . --script res://tests/run_p12_calibration.gd
##   godot --headless --path . --script res://tests/run_p12_calibration.gd -- --months=240 --seeds=1250,1251,1252 --strategies=adaptive
## Output: one "calibration ..." line per run, one "calibration summary ..."
## line per strategy, the JSON report path and "calibration: N runs, 0 failures".
const Slot := preload("res://domain/p12_state.gd")
const Month := preload("res://domain/p12_month.gd")
const Strategy := preload("res://app/p12_strategy.gd")
const Replay := preload("res://app/p12_replay_diagnostic.gd")
const ScoreRules := preload("res://domain/p12_score.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const Climate := preload("res://domain/p6_climate.gd")
const P3 := preload("res://domain/p3_rules.gd")
const RngScript := preload("res://domain/deterministic_rng.gd")
const CrisisRules := preload("res://domain/p12_crises.gd")
const REPORT := "user://p12_calibration.json"

var _months := 240
var _seeds: Array[int] = [1250, 1251, 1252]
var _strategies: Array[String] = []
var _failures := 0


func _initialize() -> void:
	_strategies.assign(Strategy.NAMES)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--months="):
			_months = clampi(arg.substr(9).to_int(), 1, 1200)
		elif arg.begins_with("--seeds="):
			_seeds.clear()
			for part in arg.substr(8).split(","):
				_seeds.append(part.to_int())
		elif arg.begins_with("--strategies="):
			_strategies.clear()
			for part in arg.substr(13).split(","):
				_strategies.append(part)
	var report := {"months": _months, "seeds": _seeds, "runs": [], "rules": [ScoreRules.RULES_ID, CrisisRules.RULES_ID, "p12_balance_v1"]}
	var by_strategy := {}
	for name in _strategies:
		by_strategy[name] = []
		for seed in _seeds:
			var run := _run(name, seed)
			report["runs"].append(run)
			by_strategy[name].append(run)
			print("calibration " + _line(run))
	for name in _strategies:
		print("calibration summary " + _summary(name, by_strategy[name]))
	var file := FileAccess.open(REPORT, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(report, "  ", true))
		file.close()
		print("calibration report ", ProjectSettings.globalize_path(REPORT))
	print("calibration: %d runs, %d failures" % [(report["runs"] as Array).size(), _failures])
	quit(0 if _failures == 0 else 1)


func _opening(name: String, seed: int) -> Variant:
	var slot: Variant = Slot.open_p12("normal", 0, 1, Strategy.talents_of(name))
	if seed != 1250:
		slot.calendar["seed"] = seed
		slot.events = RngScript.from_seed(seed, CrisisRules.EVENT_STREAM)
		slot.rng = RngScript.from_seed(seed, Slot.POLITICAL_STREAM)
	return slot


@warning_ignore("integer_division")
func _run(name: String, seed: int) -> Dictionary:
	var slot: Variant = _opening(name, seed)
	var out := {
		"strategy": name, "seed": seed, "sealed": 0, "survived": 0, "supplied": 0, "end": "horizon", "end_date": "", "first_shortage": 0,
		"first_famine": 0, "first_cold": 0, "shortage_months": 0, "peak_population": 0, "final_population": 0, "lost": {"food": 0, "stone": 0, "wood": 0},
		"crises": 0, "crises_by_year": [], "december_reserve_tenths": [], "score": 0, "lp": 0, "survival_points": 0, "milestone_points": 0,
		"claimed": [], "buildings": {}, "identity_problems": 0, "errors": [],
		"taxes": 0, "cover_applied": 0, "homes_built": 0, "max_unrest": 0,
	}
	var crises_by_year := []
	for i in _months:
		if slot.is_finished():
			break
		var index: int = slot.month_index()
		var view: Dictionary = slot.climate()
		if int(view["month"]) == 12:
			var people := P3.population_total(slot.town.population)
			var need := P3.ceil_div(people * 45, 100)
			out["december_reserve_tenths"].append(int(slot.town.stocks["food"]) * 10 / maxi(1, need))
		var plan: Variant = Strategy.plan_for(name, slot)
		if plan == null:
			out["errors"].append("no plan at month %d" % (i + 1))
			_failures += 1
			break
		var step := Month.resolve(slot, plan.freeze())
		if not step.is_ok():
			out["errors"].append("month %d: %s" % [i + 1, "; ".join(PackedStringArray(step.get_errors()))])
			_failures += 1
			break
		var record: Dictionary = step.get_outcome()["record"]
		var problems := Replay.record_problems(record)
		out["identity_problems"] += problems.size()
		if not problems.is_empty():
			_failures += 1
		var month := int(out["sealed"]) + 1
		var food_short: bool = int(record["needs"]["food"]["unmet"]) > 0
		var cold: bool = int(record["needs"]["heating"]["unmet"]) > 0
		var shortage: bool = food_short or cold or int(record["migration"]["overcrowded_by"]) > 0
		if shortage:
			out["shortage_months"] += 1
			if int(out["first_shortage"]) == 0:
				out["first_shortage"] = month
		if food_short and int(out["first_famine"]) == 0:
			out["first_famine"] = month
		if cold and int(out["first_cold"]) == 0:
			out["first_cold"] = month
		for r in ["food", "stone", "wood"]:
			out["lost"][r] += int(record["storage"][r]["lost"])
		out["taxes"] += int(record["tax"]["income"])
		out["cover_applied"] += int(record["cover"]["applied"])
		out["homes_built"] += int(record["housing"]["built"])
		slot = step.get_state()
		out["sealed"] = month
		out["max_unrest"] = maxi(int(out["max_unrest"]), int(slot.political["unrest"]))
		var year: int = (month - 1) / 12
		while crises_by_year.size() <= year:
			crises_by_year.append(0)
		for entry in slot.crisis["generation"]:
			if entry["spawned"]:
				crises_by_year[year] += 1
				out["crises"] += 1
		out["peak_population"] = maxi(int(out["peak_population"]), P3.population_total(slot.town.population))
		var row: Dictionary = slot.chronicle.back()
		out["survival_points"] += int(row["survival_points"])
		out["milestone_points"] += int(row["milestone_points"])
		if slot.status == "overthrown":
			out["end"] = "overthrown"
			out["end_date"] = Climate.date_label(Climate.view(slot.calendar, slot.town.month - 1))
	out["survived"] = int(slot.score["survived"])
	out["supplied"] = int(slot.score["supplied"])
	out["final_population"] = P3.population_total(slot.town.population)
	out["crises_by_year"] = crises_by_year
	out["score"] = int(slot.total)
	out["lp"] = Legacy.award_lp(slot.total)
	out["claimed"] = (slot.score["claimed"] as Array).duplicate()
	out["buildings"] = slot.town.buildings.duplicate()
	return out


func _line(run: Dictionary) -> String:
	return _base_line(run) + " supplied=%d" % run["supplied"]


func _base_line(run: Dictionary) -> String:
	return "strategy=%s seed=%d sealed=%d survived=%d years=%.1f end=%s%s first_shortage=%d first_famine=%d first_cold=%d shortage_months=%d peak_pop=%d final_pop=%d lost=%s crises=%d by_year=%s dec_reserve_tenths=%s score=%d lp=%d survival=%d milestones=%d taxes=%d cover=%d homes=%d max_unrest=%d buildings=%s claimed=%s problems=%d errors=%s" % [
		run["strategy"], run["seed"], run["sealed"], run["survived"], float(run["survived"]) / 12.0, run["end"],
		("@" + str(run["end_date"])) if not str(run["end_date"]).is_empty() else "", run["first_shortage"], run["first_famine"], run["first_cold"],
		run["shortage_months"], run["peak_population"], run["final_population"], JSON.stringify(run["lost"], "", true), run["crises"],
		JSON.stringify(run["crises_by_year"]), JSON.stringify(run["december_reserve_tenths"]), run["score"], run["lp"], run["survival_points"],
		run["milestone_points"], run["taxes"], run["cover_applied"], run["homes_built"], run["max_unrest"],
		JSON.stringify(run["buildings"], "", true), JSON.stringify(run["claimed"]), run["identity_problems"], JSON.stringify(run["errors"])]


func _summary(name: String, runs: Array) -> String:
	var survived := 0.0
	var lp := 0.0
	var overthrown := 0
	var first := 0.0
	for run in runs:
		survived += float(run["survived"]) / 12.0
		lp += float(run["lp"])
		first += float(run["first_shortage"])
		if run["end"] == "overthrown":
			overthrown += 1
	var n := maxf(1.0, float(runs.size()))
	return "strategy=%s runs=%d overthrown=%d mean_years=%.2f mean_lp=%.2f mean_first_shortage=%.1f" % [name, runs.size(), overthrown,
		survived / n, lp / n, first / n]
