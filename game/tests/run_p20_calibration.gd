extends SceneTree
## P20 Difficulty fixed-seed calibration (docs/P20_DIFFICULTY.md, Stage C1)
## through the real P20 slot and resolver (P20State, P20Month: Normal is
## P19Month, Hard the marked copy), the real P19 slot for parity and the real
## P19 Ambition evaluation. No save, no storage, no controller, no mocked
## outcome and no forced defeat: every run is played to its natural end (an
## overthrow) or the --months bound (reported as capped, never awarded).
## Nothing here writes a rule: P20Difficulty's PRESSURE, POLITICS and SCORE
## values and P19's targets and rewards are only read, so the report measures
## the provisional Hard values as they are.
##
## Matrix (deterministic): the first `--serials` run numbers (default 2) of
## each of the six regions, scanning run numbers 1..999 in order exactly as
## run_p19_calibration.gd; the first on the default seed 1250, the second
## reseeded 1300 (the same reseeding). Styles are run_p19_calibration.gd's:
##   controls (fresh Legacy)  naive, taxfarm (high/very high taxes, closed
##                            immigration after month 24: low growth, high
##                            taxes), roundtrip (Stone bought and sold back),
##                            dumping (Food and Wood sold down every month);
##   players (fresh, maxed)   adaptive and the four goal players
##                            (goal_thriving growth, goal_local, goal_trade,
##                            goal_spec).
## Every cell (serial, seed, style, Legacy) is played twice with the same
## opening, policy and decision algorithm: P20 Normal and P20 Hard, both
## founded with both gates open (the unlocked conditions under which the
## difficulty is chosen), the difficulty decided by its real commit and No
## Ambition. All 12 Ambition targets are evaluated on each run's sealed months
## with P19Ambitions.step, so one run measures every goal and tier at both
## levels. Lockstep checks on the same months (each by its own player call):
##   pair       (Normal) the P19 slot with No Ambition: the same hands and
##              picks, plans, month records, scores, milestones, streams and
##              every state field but the identity, the difficulty block and
##              the generation counters; the same status, score, defeat month
##              and card history at the end, and the P20 record's P19 part is
##              the P19 record;
##   closed     (Normal, fresh only) a P20 slot founded with both gates closed
##              (a new player: no difficulty, no Ambition commit), checked as
##              the pair against the open-gate Normal run (which the pair, when
##              played, checks against P19), so a fresh locked Normal run is
##              P19 No Ambition by transitivity;
##   companion  (Hard, goal players) a P20 Hard slot with its own Ambition
##              chosen (Tier I fresh, III maxed): the same state but the
##              Ambition, and its Seal's reported progress the evaluation every
##              month, and its record fields at the end;
##   derived    at the end of every unfolded run, P19Ambitions.progress_of over
##              the canonical history equals the evaluation for all 12 targets.
## Every Seal is also checked against the P20 rules independently: the row's
## pressure is pressure_at(level, index) and its multiplier_bp 10000 (no World
## Pressure score multiplier), the crisis record's pressure_next is the next
## month's, the report's effective pressure, base and final score are the
## run's, one political draw and nine event draws, risk at most P7's cap, and
## Normal never adds a political extra.
## Options (after --): --months=N (1..240, default 240), --serials=1|2,
## --pair=first|all|none, --closed=first|all|none, --companion=first|all|none,
## --styles=a,b, --legacy=fresh,maxed, --every=N (full-state parity interval,
## default 12).
## Output: one JSON line per run, then summaries, then the digest of every
## result line (timing lines are separate and not in the digest).
const P20Slot := preload("res://domain/p20_state.gd")
const P20M := preload("res://domain/p20_month.gd")
const D := preload("res://domain/p20_difficulty.gd")
const P19Slot := preload("res://domain/p19_state.gd")
const P19M := preload("res://domain/p19_month.gd")
const A := preload("res://domain/p19_ambitions.gd")
const Cards := preload("res://domain/p18_cards.gd")
const Spec := preload("res://domain/p18_specialization.gd")
const Prog := preload("res://domain/p18_progression.gd")
const Geo := preload("res://domain/p16_geography.gd")
const P3 := preload("res://domain/p3_rules.gd")
const P13S := preload("res://app/p13_strategy.gd")
const P14 := preload("res://domain/p14_rules.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const Politics := preload("res://domain/p7_politics.gd")
const RngScript := preload("res://domain/deterministic_rng.gd")
const CrisisRules := preload("res://domain/p12_crises.gd")
const P13Slot := preload("res://domain/p13_state.gd")
const P20Book := preload("res://app/p20_record_book.gd")
const P19Book := preload("res://app/p19_record_book.gd")

const CONTROLS: Array[String] = ["naive", "taxfarm", "roundtrip", "dumping"]
const PLAYERS: Array[String] = ["adaptive", "goal_thriving", "goal_local", "goal_trade", "goal_spec"]
const GOAL_OF := {"goal_thriving": "thriving", "goal_local": "local", "goal_trade": "trade", "goal_spec": "specialization"}
const LEVELS: Array[String] = ["normal", "hard"]
const DEFAULT_SEED := 1250
const SECOND_SEED := 1300
const FIRST_SERIAL := 1
const MONTHS_MAX := 240

var failures := 0
var options := {"months": MONTHS_MAX, "serials": 2, "pair": "first", "closed": "first", "companion": "first", "styles": [], "legacy": ["fresh", "maxed"],
	"every": 12}
var counts := {"pairs": 0, "identical": 0, "closed": 0, "closed_identical": 0, "companions": 0, "agree": 0, "evaluated": 0, "derived": 0}
var lines := PackedStringArray()


func _emit(text: String) -> void:
	lines.append(text)
	print(text)


func _j(value: Variant) -> String:
	return JSON.stringify(value, "", true)


func _parse_options() -> bool:
	for arg in OS.get_cmdline_user_args():
		var parts := arg.split("=", true, 1)
		var key := parts[0]
		var value := parts[1] if parts.size() > 1 else ""
		match key:
			"--months":
				options["months"] = clampi(int(value), 1, MONTHS_MAX)
			"--serials":
				options["serials"] = clampi(int(value), 1, 2)
			"--pair", "--closed", "--companion":
				if not ["first", "all", "none"].has(value):
					printerr("FAIL: %s must be first, all or none" % key)
					return false
				options[key.trim_prefix("--")] = value
			"--styles":
				options["styles"] = Array(value.split(",", false))
				for s in options["styles"]:
					if not CONTROLS.has(s) and not PLAYERS.has(s):
						printerr("FAIL: unknown style " + str(s))
						return false
			"--legacy":
				options["legacy"] = Array(value.split(",", false))
				for l in options["legacy"]:
					if not ["fresh", "maxed"].has(l):
						printerr("FAIL: unknown Legacy " + str(l))
						return false
			"--every":
				options["every"] = clampi(int(value), 1, MONTHS_MAX)
			_:
				printerr("FAIL: unknown option " + arg)
				return false
	return true


# --- The P19 calibration player (run_p19_calibration.gd, verbatim; M is the
# resolver of the slot it plays: P20Month or P19Month) ------------------------

func _try(plan: Variant, edits: Dictionary) -> bool:
	var errors: Array[String] = []
	return edits.is_empty() or plan.apply_edits(edits, errors)


func _forecast(M: Variant, slot: Variant, plan: Variant) -> Dictionary:
	var errors: Array[String] = []
	return M.simulate(slot, plan.freeze(), errors)


@warning_ignore("integer_division")
func _rank(slot: Variant, face: Dictionary, style: String) -> int:
	var id := str(face["id"])
	var p := P3.population_total(slot.town.population)
	var cap: Dictionary = slot.town.job_capacity()
	var storage: Dictionary = slot.town.storage_capacity()
	var stocks: Dictionary = slot.town.stocks
	var b: Dictionary = slot.town.buildings
	var food_need := P3.ceil_div(p * 45, 100)
	var v := 3
	match id:
		"farm": v = 12 + maxi(0, p - int(cap["food"]) * 3)
		"logging_camp": v = 9 + maxi(0, p - int(cap["wood"]) * 4)
		"quarry": v = 8 if int(stocks["stone"]) < 18 else 2
		"granary": v = 17 if int(storage["food"]) < food_need * 2 else 4
		"stockyard": v = 10 if int(storage["wood"]) < p else 3
		"market": v = 14 if int(b["market"]) < 1 else 5
		"cottages": v = 11 if int(slot.town.housing_units) * 4 < p + 8 else 1
		"sawmill": v = 10 if int(stocks["wood"]) > p / 2 and int(b["market"]) > 0 else 2
		"crop_rotation", "irrigation_canals", "irrigation_works": v = 19
		"felling_saws", "coppice_rights": v = 14
		"granary_vaults", "granary_upgrade", "root_cellars": v = 16
		"infirmary", "field_hospital": v = 15
		"builders_guild", "timber_framing", "rubble_footings": v = 11
		"market_upgrade", "merchant_league", "toll_charter", "master_millwright": v = 10
		"surveyors", "royal_charter", "patronage": v = 9
		"field_boundaries", "harvest_sheds", "water_meadows": v = 18
		"woodland_survey", "forest_stewardship", "foresters_guild": v = 15
		"vein_survey", "quarry_teams", "stonecutters_guild": v = 12
		"merchant_charter", "caravan_yard", "regional_fair": v = 13
		"shelterbelts", "stone_granaries", "grain_exchange", "timbered_quarries", "timber_merchants", "masons_exchange": v = 14
	if style.begins_with("spec_") and face["affinity"] == style.trim_prefix("spec_"):
		v += 16
	if style == "trade" and face["affinity"] == "trade_craft":
		v += 15
	if style == "taxfarm":
		v = 100 if id == "farm" else (20 if id == "logging_camp" else v)
	if style == "naive":
		return 0
	return v


func _choose(M: Variant, slot: Variant, style: String) -> Variant:
	while not M.offer_view(slot).is_empty():
		var view: Dictionary = M.offer_view(slot)
		var faces: Array = view["cards"]
		var best: Dictionary = faces[0]
		for face in faces:
			if _rank(slot, face, style) > _rank(slot, best, style):
				best = face
		if (style in ["adaptive", "trade", "max_legacy"] or style.begins_with("spec_")) and view.get("can_reroll", false) and _rank(slot, best, style) < 8:
			var reroll: Variant = M.reroll(slot, view["token"])
			if not reroll.is_ok():
				printerr("reroll failed ", reroll.get_errors())
				return null
			slot = reroll.get_state()
			continue
		var step: Variant = M.choose(slot, view["token"], best["id"])
		if not step.is_ok():
			printerr("choice failed ", step.get_errors())
			return null
		slot = step.get_state()
	return slot


## style: the P18 calibration style (_base_style); goal: the P19 style (its
## goal delta, if any).
@warning_ignore("integer_division")
func _plan(M: Variant, slot: Variant, style: String, goal: String) -> Variant:
	var errors: Array[String] = []
	var plan: Variant = M.open_plan(slot, errors)
	if plan == null:
		return null
	if style == "naive":
		return plan
	var town: Variant = slot.town
	var p := P3.population_total(town.population)
	var stock: Dictionary = town.stocks
	var storage: Dictionary = town.storage_capacity()
	var m: Dictionary = slot.climate()
	var food_need := P3.ceil_div(p * 45, 100)
	var heat_need := P3.ceil_div(p * 10 * int(m["heating_pct"]), 10000)
	var heat_winter := P3.ceil_div(p * 20, 100)
	var winter := P13S._months_to_winter(int(m["month"]))
	var food_target := food_need * 115 / 100
	if winter > 0 and winter <= 4:
		food_target += maxi(0, mini(int(storage["food"]) * 9 / 10, food_need * 2) - int(stock["food"])) / winter
	var food_rate := maxi(1, P13S._food_rate(slot) * Geo.production_pct(slot.region(), "food") / 100)
	var wood_rate := maxi(1, P13S._wood_rate(slot) * Geo.production_pct(slot.region(), "wood") / 100)
	var fw := P3.ceil_div(food_target * 100, food_rate)
	if winter == 0 or int(stock["food"]) < food_need:
		fw = 1000
	var wood_target := heat_need + 10
	if winter > 0 and winter <= 4:
		wood_target += maxi(0, mini(int(storage["wood"]) * 9 / 10, heat_winter * 3) - int(stock["wood"])) / winter
	var ww := P3.ceil_div(wood_target * 100, wood_rate)
	if goal == "goal_local":
		# P19 goal: own production instead of imports (20% more food, 15% more wood workers).
		fw = fw if fw >= 1000 else P3.ceil_div(fw * 120, 100)
		ww = P3.ceil_div(ww * 115, 100)
	var sw := 4 if int(stock["stone"]) < 40 else 2
	var tight: bool = int(stock["food"]) * 10 < food_need * 12 or int(town.hardship_streak) > 0
	var comfortable: bool = int(stock["food"]) >= food_need * 3 and int(stock["wood"]) >= heat_winter * 2 and int(slot.political["unrest"]) < 30
	P13S._stance(plan, "taxation", "normal" if style != "taxfarm" else ("high" if town.month < 13 else "very_high"))
	P13S._stance(plan, "immigration", ("closed" if tight else ("welcoming" if comfortable else "controlled")) if style != "taxfarm" else ("welcoming" if town.month <= 24 else "closed"))
	_try(plan, {P14.MILL_WORKERS_ID: 0, P14.MILL_COVER_ID: 0})
	P13S._staff(plan, slot, {"food": fw if style != "taxfarm" else 1000, "wood": ww, "stone": sw}, 6 if plan.get_policies()["immigration"] != "closed" else 3, 0)
	var edits := {}
	var first := _forecast(M, slot, plan)
	if not first.is_empty():
		for role in first["cover"]["roles"]:
			if int(role["absent"]) > 0:
				edits[P13S.PlanScript.cover_id(role["id"])] = int(role["absent"])
	_try(plan, edits)
	var trade := {}
	for good in ["food", "wood", "stone", "planks"]:
		trade.merge(P13S._order(good, "off", 0, 0, "normal", 0))
	if style != "taxfarm":
		if int(stock["food"]) < food_need * 2:
			trade.merge(P13S._order("food", "import", food_need * 2, 16, "high", 0), true)
		elif int(stock["food"]) > int(storage["food"]) * 8 / 10:
			trade.merge(P13S._order("food", "export", food_need * 2, 12, "normal", 0), true)
		if int(stock["wood"]) < heat_winter:
			trade.merge(P13S._order("wood", "import", heat_winter * 2 + 8, 12, "high", 0), true)
		elif int(stock["wood"]) > int(storage["wood"]) * 8 / 10:
			trade.merge(P13S._order("wood", "export", heat_winter * 2 + 8, 12, "normal", 0), true)
		if int(stock["stone"]) < 8:
			trade.merge(P13S._order("stone", "import", 20, 8, "normal", 0), true)
		elif int(stock["stone"]) > 40:
			trade.merge(P13S._order("stone", "export", 40, 12, "normal", 0), true)
		if style == "trade" and int(stock["wood"]) > heat_winter * 2 + 20:
			var mills: int = mini(plan.get_mill_places(), maxi(0, plan.get_unassigned() - 6))
			_try(plan, {P14.MILL_WORKERS_ID: mills, P14.MILL_RESERVE_ID: heat_winter * 2 + 10})
		if style == "trade":
			trade.merge(P13S._order("planks", "export", 0, 20, "normal", 0), true)
	match goal:
		"goal_thriving":
			# P19 goal: a safety stock (three months of food, two of winter wood).
			if int(stock["food"]) < food_need * 3 and int(stock["food"]) <= int(storage["food"]) * 8 / 10:
				trade.merge(P13S._order("food", "import", food_need * 3, 16, "high", 0), true)
			if int(stock["wood"]) < heat_winter * 2 and int(stock["wood"]) <= int(storage["wood"]) * 8 / 10:
				trade.merge(P13S._order("wood", "import", heat_winter * 2 + 8, 12, "high", 0), true)
		"goal_local":
			# P19 goal: never an import order (exports stay as they are).
			for good in ["food", "wood", "stone", "planks"]:
				if str(trade.get(P13S.MarketRules.choice_id(good, "side"), "off")) == "import":
					trade.merge(P13S._order(good, "off", 0, 0, "normal", 0), true)
		"roundtrip":
			# Control: buy Stone in odd months, sell it all in even months.
			if int(town.month) % 2 == 1:
				trade.merge(P13S._order("stone", "import", 60, 20, "high", 0), true)
			else:
				trade.merge(P13S._order("stone", "export", 0, 20, "high", 0), true)
		"dumping":
			# Control: sell the town's Food and Wood every month.
			trade.merge(P13S._order("food", "export", 0, 20, "high", 0), true)
			trade.merge(P13S._order("wood", "export", 0, 20, "high", 0), true)
	_try(plan, trade)
	return plan


## The region's first favoured identity (agriculture when none is favoured).
func _spec_identity(region: Dictionary) -> String:
	for a in Cards.region_affinities(region):
		if Spec.IDENTITIES.has(a):
			return a
	return "agriculture"


func _base_style(style: String, region: Dictionary) -> String:
	match style:
		"naive", "taxfarm", "adaptive":
			return style
		"goal_trade":
			return "trade"
		"goal_spec":
			return "spec_" + _spec_identity(region)
	return "adaptive"


# --- P20 openings -------------------------------------------------------------------

func _unlocked(legacy: String) -> Dictionary:
	var unlocked := A.all_tier_one()
	if legacy == "maxed":
		for f in A.FAMILIES:
			unlocked[f] = A.MAX_TIER
	return unlocked


## The opening of serial with the Legacy, reseeded as the P19 calibration,
## then decided by its real commits. kind: p19 (P19 slot), open (P20, both
## gates open: the difficulty commit, then the Ambition commit) or closed
## (P20 with both gates closed: Normal and No Ambition from the opening, no
## commit). decision [] = No Ambition, else [family, tier].
func _open(kind: String, serial: int, seed_value: int, legacy: String, level: String, decision: Array) -> Variant:
	var talents := Legacy.empty_ranks()
	var progression := Prog.empty_ranks()
	if legacy == "maxed":
		for k in talents:
			talents[k] = Legacy.MAX_RANK
		for k in progression:
			progression[k] = Prog.MAX_RANK
	var slot: Variant = null
	match kind:
		"p19":
			slot = P19Slot.open_p19(0, serial, talents, progression, _unlocked(legacy))
		"open":
			slot = P20Slot.open_p20(0, serial, talents, progression, _unlocked(legacy), D.open_gates())
		"closed":
			slot = P20Slot.open_p20(0, serial, talents, progression, A.all_tier_one(), D.closed_gates())
	if slot == null:
		return null
	if seed_value != DEFAULT_SEED:
		slot.calendar["seed"] = seed_value
		slot.events = RngScript.from_seed(seed_value, CrisisRules.EVENT_STREAM)
		slot.rng = RngScript.from_seed(seed_value, P13Slot.POLITICAL_STREAM)
	if kind == "p19":
		var token := P19M.ambition_token(slot)
		var event := P19M.decline_event(token) if decision.is_empty() else P19M.choose_ambition_event(token, decision[0], decision[1])
		var s19: Variant = P19M.select(slot, event)
		if not s19.is_ok():
			printerr("P19 decision failed ", s19.get_errors())
			return null
		return s19.get_state()
	if kind == "closed":
		if slot.difficulty_pending() or slot.ambition_pending() or not P20M.difficulty_token(slot).is_empty() or not P20M.ambition_token(slot).is_empty():
			printerr("a closed-gate opening offered a decision")
			return null
		return slot
	var chosen: Variant = P20M.select_difficulty(slot, P20M.difficulty_event(P20M.difficulty_token(slot), level))
	if not chosen.is_ok():
		printerr("difficulty decision failed ", chosen.get_errors())
		return null
	slot = chosen.get_state()
	var token := P20M.ambition_token(slot)
	var event := P20M.decline_event(token) if decision.is_empty() else P20M.choose_ambition_event(token, decision[0], decision[1])
	var decided: Variant = P20M.select_ambition(slot, event)
	if not decided.is_ok():
		printerr("Ambition decision failed ", decided.get_errors())
		return null
	slot = decided.get_state()
	if slot.difficulty_level() != level:
		printerr("the decided level is not ", level)
		return null
	return slot


## The state dict without the identity, the difficulty block and the
## generation counters (the fields the decisions offered at founding change),
## and without the Ambition unless keep_ambition.
func _normal(state: Variant, keep_ambition: bool) -> String:
	var errors: Array[String] = []
	var d: Dictionary = state.to_dict_checked(errors)
	if d.is_empty():
		return "invalid: " + (errors[0] if not errors.is_empty() else "?")
	for key in ["format", "schema_version", "run_id", "generation", "difficulty"]:
		d.erase(key)
	if not keep_ambition:
		d.erase("ambition")
	var town: Dictionary = d["town"]
	town.erase("run_id")
	town.erase("generation")
	for row in d["chronicle"]:
		row.erase("generation")
	return _j(d)


func _chosen_block(family: String, tier: int) -> Dictionary:
	var errors: Array[String] = []
	return A.decide(A.open_block(_unlocked("maxed")), "choose", family, tier, errors)


func _month_key(outcome: Dictionary) -> String:
	return _j([outcome["record"], outcome["score"], outcome["cards"]])


func _follower(name: String, M: Variant, slot: Variant, keep_ambition: bool) -> Dictionary:
	return {"M": M, "keep": keep_ambition, "mismatch": [], "name": name, "progress": A.zero_progress(), "slot": slot}


func _drop(f: Dictionary, reason: String) -> void:
	(f["mismatch"] as Array).append(reason)
	f["slot"] = null


# --- One run ---------------------------------------------------------------------------

func _new_stats() -> Dictionary:
	return {"crisis_active": 0, "crisis_months": 0, "duration_sum": 0, "extra_months": 0, "hardship_peak": 0, "high_unrest_months": 0,
		"kinds": {"drought": 0, "epidemic": 0, "storms": 0}, "legitimacy_extra": 0, "loss": 0, "loss_months": 0, "min_legitimacy": Politics.VALUE_MAX,
		"peak_unrest": 0, "pressure_base": 0, "pressure_effective": 0, "rise": 0, "rise_months": 0, "risk_months": 0, "risk_sum": 0,
		"severities": {"extreme": 0, "moderate": 0, "severe": 0}, "shortages": 0, "started": 0, "supplied": 0, "trade_net": 0, "unrest_extra": 0,
		"unrest_sum": 0}


## The measurements and independent rule checks of one Seal (before: the slot
## that was sealed, state: the slot after it).
func _month_stats(stats: Dictionary, before: Variant, state: Variant, outcome: Dictionary, level: String, fact: Dictionary, errors: Array[String]) -> void:
	var index: int = before.month_index()
	var row: Dictionary = state.chronicle.back()
	var effective := D.pressure_at(level, index)
	stats["pressure_base"] += CrisisRules.pressure(index)
	stats["pressure_effective"] += effective
	var report: Dictionary = outcome["difficulty"]
	if int(row["pressure"]) != effective or int(row["multiplier_bp"]) != 10000 or int(state.crisis["pressure_next"]) != D.pressure_at(level, index + 1):
		errors.append("month index %d: the row or crisis record pressure, or the row multiplier, is not the %s rule" % [index, level])
	if str(report["level"]) != level or int(report["effective"]) != effective or int(report["pressure"]) != CrisisRules.pressure(index) \
			or int(report["base_total"]) != int(state.total) or int(report["final_score"]) != D.final_score(level, state.total) \
			or state.final_score() != D.final_score(level, state.total) or int(report["score_bp"]) != D.score_bp(level):
		errors.append("month index %d: the difficulty report or the final score is not the run's" % index)
	if state.rng.get_draw_count() != before.rng.get_draw_count() + 1 or state.events.get_draw_count() != before.events.get_draw_count() + CrisisRules.GENERATION_CALLS:
		errors.append("month index %d: not one political and nine event draws" % index)
	var politics: Dictionary = state.politics
	var unrest_extra := int(report["unrest_extra"])
	var legitimacy_extra := int(report["legitimacy_extra"])
	if level == D.NORMAL and (unrest_extra != 0 or legitimacy_extra != 0):
		errors.append("month index %d: Normal added a political extra" % index)
	if int(politics["risk_bp"]) > Politics.RISK_CAP_BP or int(politics["risk_bp"]) != Politics.risk_bp(politics["unrest_after"], politics["legitimacy_after"]):
		errors.append("month index %d: the risk is not P7's risk of the month" % index)
	# The P15 month before the Hard extras: rise and loss of the existing causes.
	var rise: int = int(politics["unrest_after"]) - unrest_extra - int(politics["unrest_before"])
	var loss: int = int(politics["legitimacy_before"]) + int(politics["legitimacy_gain"]) - int(politics["legitimacy_after"]) - legitimacy_extra
	if rise > 0:
		stats["rise"] += rise
		stats["rise_months"] += 1
	if loss > 0:
		stats["loss"] += loss
		stats["loss_months"] += 1
	if (unrest_extra > 0 and rise <= 0) or (legitimacy_extra > 0 and loss <= 0):
		errors.append("month index %d: a political extra without a rise or a loss" % index)
	stats["unrest_extra"] += unrest_extra
	stats["legitimacy_extra"] += legitimacy_extra
	stats["extra_months"] += 1 if unrest_extra > 0 or legitimacy_extra > 0 else 0
	stats["unrest_sum"] += int(politics["unrest_after"])
	stats["peak_unrest"] = maxi(int(stats["peak_unrest"]), int(politics["unrest_after"]))
	stats["min_legitimacy"] = mini(int(stats["min_legitimacy"]), int(politics["legitimacy_after"]))
	stats["high_unrest_months"] += 1 if int(politics["unrest_after"]) >= Politics.SAFE_BELOW else 0
	if int(politics["risk_bp"]) > 0:
		stats["risk_months"] += 1
		stats["risk_sum"] += int(politics["risk_bp"])
	# Crises active in the sealed month (counted once, in their first month).
	var active: Array = before.crises
	stats["crisis_months"] += 1 if not active.is_empty() else 0
	stats["crisis_active"] += active.size()
	for c in active:
		if int(c["started"]) == index:
			stats["started"] += 1
			stats["kinds"][c["kind"]] += 1
			stats["severities"][c["severity"]] += 1
			stats["duration_sum"] += int(c["duration"])
	var record: Dictionary = outcome["record"]
	if int(record["needs"]["food"]["unmet"]) > 0 or int(record["needs"]["heating"]["unmet"]) > 0:
		stats["shortages"] += 1
	stats["hardship_peak"] = maxi(int(stats["hardship_peak"]), int(state.town.hardship_streak))
	if bool(fact["survived"]) and bool(fact["supplied"]):
		stats["supplied"] += 1
	stats["trade_net"] += int(fact["net"])


func _verdict(f: Dictionary, same: String) -> String:
	var mismatch: Array = f["mismatch"]
	return same if mismatch.is_empty() else "differs: " + str(mismatch[0])


func _play(level: String, serial: int, seed_value: int, style: String, legacy: String, flags: Dictionary) -> Dictionary:
	var goal: String = GOAL_OF.get(style, "")
	var tier := 1 if legacy == "fresh" else A.MAX_TIER
	var head := {"level": level, "legacy": legacy, "seed": seed_value, "serial": serial, "style": style}
	var main: Variant = _open("open", serial, seed_value, legacy, level, [])
	var followers := []
	if level == D.NORMAL:
		if bool(flags["pair"]):
			followers.append(_follower("pair", P19M, _open("p19", serial, seed_value, legacy, level, []), true))
		if bool(flags["closed"]) and legacy == "fresh":
			followers.append(_follower("closed", P20M, _open("closed", serial, seed_value, legacy, level, []), true))
	elif bool(flags["companion"]) and not goal.is_empty():
		followers.append(_follower("companion", P20M, _open("open", serial, seed_value, legacy, level, [goal, tier]), false))
	var opened := main != null
	for f in followers:
		opened = opened and f["slot"] != null
	if not opened:
		failures += 1
		head["errors"] = ["opening or decision failed"]
		return head
	var base := _base_style(style, main.region())
	var evals := {}
	for f in A.FAMILIES:
		evals[f] = [A.zero_progress(), A.zero_progress(), A.zero_progress()]
	var errors: Array[String] = []
	var stats := _new_stats()
	for i in int(options["months"]):
		if main.is_finished():
			break
		main = _choose(P20M, main, base)
		if main == null:
			errors.append("card choice failed in month %d" % (i + 1))
			break
		for f in followers:
			if f["slot"] == null:
				continue
			f["slot"] = _choose(f["M"], f["slot"], base)
			if f["slot"] == null or _j([f["slot"].cards["history"].size(), f["slot"].cards["ledger"]]) != _j([main.cards["history"].size(), main.cards["ledger"]]):
				_drop(f, "cards month %d" % (i + 1))
		var before: Variant = main
		var plan: Variant = _plan(P20M, main, base, style)
		if plan == null:
			errors.append("plan failed in month %d" % (i + 1))
			break
		var step: Variant = P20M.resolve(main, plan.freeze())
		if not step.is_ok():
			errors.append("seal %d: %s" % [i + 1, step.get_errors()])
			break
		var outcome: Dictionary = step.get_outcome()
		var values := _j(plan.get_values())
		var key := _month_key(outcome)
		for f in followers:
			if f["slot"] == null:
				continue
			var fm: Variant = f["M"]
			var pf: Variant = _plan(fm, f["slot"], base, style)
			var sf: Variant = fm.resolve(f["slot"], pf.freeze()) if pf != null else null
			if pf == null or _j(pf.get_values()) != values or sf == null or not sf.is_ok() or _month_key(sf.get_outcome()) != key:
				_drop(f, "plan, Seal, record, score or milestones month %d" % (i + 1))
				continue
			f["progress"] = sf.get_outcome()["ambition"]["after"]
			f["slot"] = sf.get_state()
		main = step.get_state()
		var month: int = int(main.folded.get("months", 0)) + (main.chronicle as Array).size()
		var fact := A.fact_of(main.chronicle.back(), month, A.spec_tier_at(A.spec_steps(main.cards["history"]), month))
		for fam in A.FAMILIES:
			var tiers: Array = evals[fam]
			for t in A.MAX_TIER:
				tiers[t] = A.step(tiers[t], fam, t + 1, fact)
		if _j(outcome["ambition"]) != _j({"after": A.zero_progress(), "before": A.zero_progress()}):
			errors.append("No Ambition reported progress in month %d" % month)
		_month_stats(stats, before, main, outcome, level, fact, errors)
		for f in followers:
			if f["slot"] == null:
				continue
			var fs: Variant = f["slot"]
			if f["name"] == "companion":
				if _j(f["progress"]) != _j(evals[goal][tier - 1]):
					_drop(f, "progress month %d" % month)
					continue
			elif _j([fs.rng.to_dict(), fs.events.to_dict(), fs.total, fs.status]) != _j([main.rng.to_dict(), main.events.to_dict(), main.total, main.status]):
				_drop(f, "streams, score or status month %d" % month)
				continue
			if (i + 1) % int(options["every"]) == 0 or main.is_finished():
				if _normal(fs, f["keep"]) != _normal(main, f["keep"]):
					_drop(f, "state month %d" % month)
	if main == null:
		failures += 1
		head["errors"] = errors
		return head
	var verdicts := {"closed": "none", "companion": "none", "pair": "none"}
	for f in followers:
		var fs: Variant = f["slot"]
		if fs != null:
			if f["name"] == "companion":
				if _normal(fs, false) != _normal(main, false) or _j(fs.ambition_progress()) != _j(evals[goal][tier - 1]) or not fs.validate().is_empty() \
						or _j(A.record_fields(fs.ambition, fs.ambition_progress())) != _j(A.record_fields(_chosen_block(goal, tier), evals[goal][tier - 1])):
					_drop(f, "end state, derived progress or record fields")
			elif fs.status != main.status or fs.total != main.total or fs.sealed_months() != main.sealed_months() or _j(fs.score) != _j(main.score) \
					or _j(fs.cards["history"]) != _j(main.cards["history"]) or _normal(fs, true) != _normal(main, true):
				_drop(f, "end status, score, defeat month, card history or state")
			elif f["name"] == "pair" and main.is_finished() \
					and not _same_normal_record(main, fs):
				_drop(f, "the P20 record's P19 part is not the P19 record")
		var mismatch: Array = f["mismatch"]
		match str(f["name"]):
			"pair":
				counts["pairs"] += 1
				counts["identical"] += 1 if mismatch.is_empty() else 0
				verdicts["pair"] = _verdict(f, "identical")
			"closed":
				counts["closed"] += 1
				counts["closed_identical"] += 1 if mismatch.is_empty() else 0
				verdicts["closed"] = _verdict(f, "identical")
			"companion":
				counts["companions"] += 1
				counts["agree"] += 1 if mismatch.is_empty() else 0
				verdicts["companion"] = _verdict(f, "agree")
		if not mismatch.is_empty():
			errors.append("%s: %s" % [f["name"], mismatch[0]])
	var problems: Array[String] = main.validate()
	if not problems.is_empty():
		errors.append("the final slot does not validate: %s" % problems[0])
	if int(main.folded.get("months", 0)) == 0:
		for f in A.FAMILIES:
			for t in A.MAX_TIER:
				counts["evaluated"] += 1
				if _j(A.progress_of(_chosen_block(f, t + 1), main.chronicle, 0, main.cards["history"])) == _j(evals[f][t]):
					counts["derived"] += 1
				else:
					errors.append("derived progress differs for %s %d" % [f, t + 1])
	if not errors.is_empty():
		failures += 1
	var eligible: bool = main.status == "overthrown"
	var final_total: int = main.final_score()
	var complete := {}
	var first_tier := 0
	for f in A.FAMILIES:
		complete[f] = []
		for t in A.MAX_TIER:
			complete[f].append(int(evals[f][t]["complete_month"]))
		var m1 := int(evals[f][0]["complete_month"])
		if m1 > 0 and (first_tier == 0 or m1 < first_tier):
			first_tier = m1
	var spec: Dictionary = main.cards["ledger"]["specialization"]
	var row := head.duplicate()
	row.merge({"region": Geo.region_key(main.region()), "base": base, "goal": goal if not goal.is_empty() else A.NONE, "status": main.status,
		"capped": not eligible, "survived": int(main.score["survived"]), "months": main.sealed_months(), "base_score": main.total, "final_score": final_total,
		"base_lp": Legacy.award_lp(main.total), "lp": Legacy.award_lp(final_total), "realized_lp": Legacy.award_lp(final_total) if eligible else 0,
		"end_pressure": main.world_pressure(), "pop": P3.population_total(main.town.population), "peak": main.cards["peak"], "primary": spec["primary"],
		"spec_tier": spec["tier"], "cards": (main.cards["history"] as Array).size(), "complete": complete, "first_tier1": first_tier,
		"pair": verdicts["pair"], "closed": verdicts["closed"], "companion": verdicts["companion"], "errors": errors})
	row.merge(stats)
	return row


# --- Summaries ---------------------------------------------------------------------------

## The Ambition LP the run would be paid with family/tier chosen (0 unless
## complete and the run ended in an eligible defeat).
func _bonus(row: Dictionary, family: String, tier: int) -> int:
	if bool(row["capped"]) or not A.is_family(family) or int(row["complete"][family][tier - 1]) == 0:
		return 0
	return A.reward_lp(family, tier)


@warning_ignore("integer_division")
func _stats(values: Array) -> String:
	if values.is_empty():
		return "n=0"
	var sorted := values.duplicate()
	sorted.sort()
	var total := 0
	for v in sorted:
		total += int(v)
	var n := sorted.size()
	var median: float = float(sorted[n / 2]) if n % 2 == 1 else (float(sorted[n / 2 - 1]) + float(sorted[n / 2])) / 2.0
	return "n=%d mean=%.2f median=%.1f min=%d max=%d" % [n, float(total) / n, median, int(sorted[0]), int(sorted[n - 1])]


func _histogram(values: Array) -> String:
	var hist := {}
	for v in values:
		hist[int(v)] = int(hist.get(int(v), 0)) + 1
	var keys := hist.keys()
	keys.sort()
	var parts := PackedStringArray()
	for k in keys:
		parts.append("%d:%d" % [k, hist[k]])
	return "{" + ",".join(parts) + "}"


func _ratio(a: int, b: int) -> float:
	return float(a) / float(b) if b != 0 else 0.0


func _sum(group: Array, key: String) -> int:
	var total := 0
	for r in group:
		total += int(r[key])
	return total


func _col(group: Array, key: String) -> Array:
	var out := []
	for r in group:
		out.append(int(r[key]))
	return out


func _select(rows: Array, style: String, legacy: String, level: String) -> Array:
	var out := []
	for r in rows:
		if (style.is_empty() or r.get("style") == style) and r.get("legacy") == legacy and r.get("level") == level and r.has("base_score"):
			out.append(r)
	return out


func _regions(group: Array, key: String) -> String:
	var by := {}
	var order := []
	for r in group:
		if not by.has(r["region"]):
			by[r["region"]] = []
			order.append(r["region"])
		by[r["region"]].append(int(r[key]))
	var parts := PackedStringArray()
	for region in order:
		parts.append("%s=%s" % [region, _histogram(by[region])])
	return " ".join(parts)


## Hard rows matched to their Normal cell (same serial, seed, style and Legacy).
func _pairs(normal: Array, hard: Array) -> Array:
	var by := {}
	for r in hard:
		by["%d/%d" % [r["serial"], r["seed"]]] = r
	var out := []
	for r in normal:
		var key := "%d/%d" % [r["serial"], r["seed"]]
		if by.has(key):
			out.append([r, by[key]])
	return out


func _level_lines(style: String, legacy: String, level: String, group: Array) -> void:
	var tag := "style=%s legacy=%s level=%s" % [style, legacy, level]
	var capped := 0
	for r in group:
		capped += 1 if bool(r["capped"]) else 0
	var months := _sum(group, "months")
	_emit("p20 summary %s runs=%d capped=%d months %s base_score %s final_score %s lp %s realized_lp %s dist=%s" % [tag, group.size(), capped,
		_stats(_col(group, "months")), _stats(_col(group, "base_score")), _stats(_col(group, "final_score")), _stats(_col(group, "lp")),
		_stats(_col(group, "realized_lp")), _histogram(_col(group, "realized_lp"))])
	_emit("p20 hardship %s shortage_months %s per_100_months=%.2f hardship_peak %s supplied %s" % [tag, _stats(_col(group, "shortages")),
		100.0 * _ratio(_sum(group, "shortages"), months), _stats(_col(group, "hardship_peak")), _stats(_col(group, "supplied"))])
	var kinds := {"drought": 0, "epidemic": 0, "storms": 0}
	var severities := {"extreme": 0, "moderate": 0, "severe": 0}
	for r in group:
		for k in kinds:
			kinds[k] += int(r["kinds"][k])
		for s in severities:
			severities[s] += int(r["severities"][s])
	var started := _sum(group, "started")
	_emit("p20 crises %s months=%d started=%d per_100_months=%.2f drought=%d storms=%d epidemic=%d moderate=%d severe=%d extreme=%d mean_duration=%.2f crisis_month_share=%.3f active_per_month=%.3f" % [
		tag, months, started, 100.0 * _ratio(started, months), kinds["drought"], kinds["storms"], kinds["epidemic"], severities["moderate"],
		severities["severe"], severities["extreme"], _ratio(_sum(group, "duration_sum"), started), _ratio(_sum(group, "crisis_months"), months),
		_ratio(_sum(group, "crisis_active"), months)])
	_emit("p20 politics %s rise=%d unrest_extra=%d unrest_extra_share=%.3f loss=%d legitimacy_extra=%d legitimacy_extra_share=%.3f extra_months=%d mean_unrest=%.2f peak_unrest %s min_legitimacy %s risk_months=%d mean_risk_bp=%.1f high_unrest_months=%d" % [
		tag, _sum(group, "rise"), _sum(group, "unrest_extra"), _ratio(_sum(group, "unrest_extra"), _sum(group, "rise")), _sum(group, "loss"),
		_sum(group, "legitimacy_extra"), _ratio(_sum(group, "legitimacy_extra"), _sum(group, "loss")), _sum(group, "extra_months"),
		_ratio(_sum(group, "unrest_sum"), months), _stats(_col(group, "peak_unrest")), _stats(_col(group, "min_legitimacy")), _sum(group, "risk_months"),
		_ratio(_sum(group, "risk_sum"), _sum(group, "risk_months")), _sum(group, "high_unrest_months")])
	_emit("p20 pressure %s base_sum=%d effective_sum=%d effective_ratio=%.4f end_effective %s" % [tag, _sum(group, "pressure_base"),
		_sum(group, "pressure_effective"), _ratio(_sum(group, "pressure_effective"), _sum(group, "pressure_base")), _stats(_col(group, "end_pressure"))])
	_emit("p20 regions %s realized_lp %s months %s" % [tag, _regions(group, "realized_lp"), _regions(group, "months")])


func _summaries(rows: Array, groups: Array) -> void:
	for g in groups:
		var style: String = g[0]
		var legacy: String = g[1]
		var normal := _select(rows, style, legacy, "normal")
		var hard := _select(rows, style, legacy, "hard")
		if normal.is_empty() and hard.is_empty():
			continue
		for level in LEVELS:
			var group := normal if level == "normal" else hard
			if not group.is_empty():
				_level_lines(style, legacy, level, group)
		var pairs := _pairs(normal, hard)
		var shorter := 0
		var longer := 0
		var more_lp := 0
		var less_lp := 0
		var n_months := 0
		var h_months := 0
		var n_base := 0
		var h_base := 0
		var n_final := 0
		var h_final := 0
		var n_lp := 0
		var h_lp := 0
		var h_capped := 0
		for p in pairs:
			var n: Dictionary = p[0]
			var h: Dictionary = p[1]
			shorter += 1 if int(h["months"]) < int(n["months"]) else 0
			longer += 1 if int(h["months"]) > int(n["months"]) else 0
			more_lp += 1 if int(h["realized_lp"]) > int(n["realized_lp"]) else 0
			less_lp += 1 if int(h["realized_lp"]) < int(n["realized_lp"]) else 0
			h_capped += 1 if bool(h["capped"]) else 0
			n_months += int(n["months"])
			h_months += int(h["months"])
			n_base += int(n["base_score"])
			h_base += int(h["base_score"])
			n_final += int(n["final_score"])
			h_final += int(h["final_score"])
			n_lp += int(n["realized_lp"])
			h_lp += int(h["realized_lp"])
		_emit("p20 compare style=%s legacy=%s pairs=%d months_ratio=%.3f base_ratio=%.3f final_ratio=%.3f realized_lp_ratio=%.3f lp_per_100_months normal=%.2f hard=%.2f hard_shorter=%d hard_longer=%d hard_more_lp=%d hard_less_lp=%d hard_capped=%d" % [
			style, legacy, pairs.size(), _ratio(h_months, n_months), _ratio(h_base, n_base), _ratio(h_final, n_final), _ratio(h_lp, n_lp),
			100.0 * _ratio(n_lp, n_months), 100.0 * _ratio(h_lp, h_months), shorter, longer, more_lp, less_lp, h_capped])
		for f in A.FAMILIES:
			for t in range(1, A.MAX_TIER + 1):
				var parts := PackedStringArray()
				var spreads := PackedStringArray()
				for level in LEVELS:
					var group := normal if level == "normal" else hard
					var done := []
					var paid := 0
					var per_region := {}
					var order := []
					for r in group:
						var key: String = r["region"]
						if not per_region.has(key):
							per_region[key] = [0, 0]
							order.append(key)
						var tally: Array = per_region[key]
						tally[1] = int(tally[1]) + 1
						var m := int(r["complete"][f][t - 1])
						if m > 0:
							done.append(m)
							tally[0] = int(tally[0]) + 1
							paid += 1 if not bool(r["capped"]) else 0
					var spread := PackedStringArray()
					for key in order:
						spread.append("%s=%d/%d" % [key, per_region[key][0], per_region[key][1]])
					parts.append("%s=%d/%d eligible=%d months %s" % [level, done.size(), group.size(), paid, _stats(done)])
					spreads.append("%s %s" % [level, " ".join(spread)])
				_emit("p20 tiers style=%s legacy=%s family=%s tier=%d %s regions %s" % [style, legacy, f, t, " ".join(parts), " | ".join(spreads)])
		var goal: String = GOAL_OF.get(style, "")
		var choices: Array = []
		if not goal.is_empty():
			for t in range(1, A.MAX_TIER + 1):
				choices.append([goal, t])
		else:
			for f in A.FAMILIES:
				choices.append([f, 1])
		for c in choices:
			var parts := PackedStringArray()
			var totals := {}
			for level in LEVELS:
				var group := normal if level == "normal" else hard
				var bonus := []
				var total := []
				var sum := 0
				for r in group:
					var b := _bonus(r, c[0], c[1])
					bonus.append(b)
					total.append(int(r["realized_lp"]) + b)
					sum += int(r["realized_lp"]) + b
				totals[level] = sum
				parts.append("%s ambition_lp %s total_lp %s" % [level, _stats(bonus), _stats(total)])
			_emit("p20 lp style=%s legacy=%s choose=%s:%d %s total_ratio=%.3f" % [style, legacy, c[0], c[1], " | ".join(parts),
				_ratio(int(totals["hard"]), int(totals["normal"]))])
		if legacy == "fresh" and not normal.is_empty():
			var gate := []
			var tier_one := []
			var tier_months := []
			for r in normal:
				var open_amb: bool = not bool(r["capped"]) and int(r["base_lp"]) >= D.AMBITIONS_LP
				gate.append(1 if open_amb else 0)
				var opens_hard: bool = not bool(r["capped"]) and int(r["first_tier1"]) > 0
				tier_one.append(1 if opens_hard else 0)
				if int(r["first_tier1"]) > 0:
					tier_months.append(int(r["first_tier1"]))
			var g_sum := 0
			var t_sum := 0
			for v in gate:
				g_sum += int(v)
			for v in tier_one:
				t_sum += int(v)
			var gate_rows := []
			for i in normal.size():
				var gr: Dictionary = (normal[i] as Dictionary).duplicate()
				gr["gate_ambitions"] = gate[i]
				gr["gate_hard"] = tier_one[i]
				gate_rows.append(gr)
			_emit("p20 gates style=%s level=normal ambitions_5lp=%d/%d regions %s first_tier1_eligible=%d/%d months %s regions %s" % [style, g_sum,
				normal.size(), _regions(gate_rows, "gate_ambitions"), t_sum, normal.size(), _stats(tier_months), _regions(gate_rows, "gate_hard")])


## Across styles: the Hard rules as realized (pressure, politics, score), and
## Hard against Normal for the players and for the controls separately.
func _overall(rows: Array) -> void:
	for legacy in ["fresh", "maxed"]:
		var hard := _select(rows, "", legacy, "hard")
		if hard.is_empty():
			continue
		_emit("p20 overall legacy=%s level=hard runs=%d effective_pressure_ratio=%.4f unrest_extra_share=%.4f legitimacy_extra_share=%.4f score_ratio=%.4f" % [
			legacy, hard.size(), _ratio(_sum(hard, "pressure_effective"), _sum(hard, "pressure_base")), _ratio(_sum(hard, "unrest_extra"), _sum(hard, "rise")),
			_ratio(_sum(hard, "legitimacy_extra"), _sum(hard, "loss")), _ratio(_sum(hard, "final_score"), _sum(hard, "base_score"))])
		for kind in ["players", "controls"]:
			var members: Array[String] = PLAYERS if kind == "players" else CONTROLS
			var n_rows := []
			var h_rows := []
			for r in _select(rows, "", legacy, "normal"):
				if members.has(str(r["style"])):
					n_rows.append(r)
			for r in hard:
				if members.has(str(r["style"])):
					h_rows.append(r)
			if n_rows.is_empty() or h_rows.is_empty():
				continue
			_emit("p20 overall legacy=%s %s normal_runs=%d hard_runs=%d months_ratio=%.3f base_ratio=%.3f realized_lp_ratio=%.3f lp_per_100_months normal=%.2f hard=%.2f started_crises_per_100 normal=%.2f hard=%.2f shortages_per_100 normal=%.2f hard=%.2f" % [
				legacy, kind, n_rows.size(), h_rows.size(), _ratio(_sum(h_rows, "months"), _sum(n_rows, "months")),
				_ratio(_sum(h_rows, "base_score"), _sum(n_rows, "base_score")), _ratio(_sum(h_rows, "realized_lp"), _sum(n_rows, "realized_lp")),
				100.0 * _ratio(_sum(n_rows, "realized_lp"), _sum(n_rows, "months")), 100.0 * _ratio(_sum(h_rows, "realized_lp"), _sum(h_rows, "months")),
				100.0 * _ratio(_sum(n_rows, "started"), _sum(n_rows, "months")), 100.0 * _ratio(_sum(h_rows, "started"), _sum(h_rows, "months")),
				100.0 * _ratio(_sum(n_rows, "shortages"), _sum(n_rows, "months")), 100.0 * _ratio(_sum(h_rows, "shortages"), _sum(h_rows, "months"))])


func _initialize() -> void:
	var started := Time.get_ticks_msec()
	if not _parse_options():
		quit(1)
		return
	var groups: Dictionary = {}
	var order: Array[String] = []
	for serial in range(1, 1000):
		var key := Geo.region_key(Geo.region_for_run(serial))
		if not groups.has(key):
			groups[key] = []
			order.append(key)
		if groups[key].size() < int(options["serials"]):
			groups[key].append(serial)
		var ready := groups.size() == 6
		for g in groups.values():
			if g.size() < int(options["serials"]):
				ready = false
		if ready:
			break
	if groups.size() != 6 or not (groups[order[0]] as Array).has(FIRST_SERIAL):
		printerr("FAIL: six region variants were not found")
		quit(1)
		return
	_emit("p20 calibration matrix months=%d serials=%d pair=%s closed=%s companion=%s rules=%s pressure=%s/%s politics_pct=%s score=%s/%s ambitions_lp=%d targets=%s rewards=%s regions=%s" % [
		options["months"], options["serials"], options["pair"], options["closed"], options["companion"], D.RULES_ID, _j(D.PRESSURE_NUM),
		_j(D.PRESSURE_DEN), _j(D.POLITICS_PCT), _j(D.SCORE_NUM), _j(D.SCORE_DEN), D.AMBITIONS_LP, _j(A.TARGETS), _j(A.REWARD_LP), _j(groups)])
	var configs := []
	for style in CONTROLS:
		if options["legacy"].has("fresh"):
			configs.append([style, "fresh"])
	for style in PLAYERS:
		for legacy in ["fresh", "maxed"]:
			if options["legacy"].has(legacy):
				configs.append([style, legacy])
	if not (options["styles"] as Array).is_empty():
		var kept := []
		for c in configs:
			if (options["styles"] as Array).has(c[0]):
				kept.append(c)
		configs = kept
	var rows := []
	for c in configs:
		for key in order:
			var serials: Array = groups[key]
			for index in serials.size():
				var serial: int = serials[index]
				var first := index == 0
				var flags := {}
				for name in ["pair", "closed", "companion"]:
					flags[name] = options[name] == "all" or (options[name] == "first" and first)
				for level in LEVELS:
					var t0 := Time.get_ticks_msec()
					var row := _play(level, serial, DEFAULT_SEED if first else SECOND_SEED, c[0], c[1], flags)
					rows.append(row)
					_emit("p20 calibration run " + _j(row))
					print("p20 timing style=%s legacy=%s level=%s serial=%d months=%d ms=%d" % [c[0], c[1], level, serial, int(row.get("months", 0)),
						Time.get_ticks_msec() - t0])
	_summaries(rows, configs)
	_overall(rows)
	_emit("p20 calibration summary pairs=%d identical=%d closed=%d closed_identical=%d companions=%d agree=%d evaluated=%d derived=%d regions=%d" % [
		counts["pairs"], counts["identical"], counts["closed"], counts["closed_identical"], counts["companions"], counts["agree"], counts["evaluated"],
		counts["derived"], groups.size()])
	print("p20 calibration digest " + "\n".join(lines).sha256_text())
	print("p20 timing total ms=%d" % (Time.get_ticks_msec() - started))
	print("p20 calibration: %d runs, %d failures" % [rows.size(), failures])
	quit(0 if failures == 0 else 1)

## Normal records differ only by actual founding decisions and slot identity.
func _same_normal_record(p20: Variant, p19: Variant) -> bool:
	var current: Dictionary = P20Book.P20Codec.p19_part(P20Book.record_of_p20(p20))
	var earlier: Dictionary = P19Book.record_of_p19(p19)
	if current.is_empty() or earlier.is_empty():
		return false
	var offset: int = p20.difficulty_commits() + p20.ambition_commits() - p19.ambition_commits()
	if current["id"] != p20.run_name() or earlier["id"] != p19.run_name() or int(current["final_generation"]) != int(earlier["final_generation"]) + offset:
		return false
	current["final_generation"] = earlier["final_generation"]
	current["id"] = earlier["id"]
	return _j(current) == _j(earlier)
