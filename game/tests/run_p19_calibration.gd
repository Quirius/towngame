extends SceneTree
## P19 Ambitions fixed-seed calibration (docs/P19_AMBITIONS.md, Stage C)
## through the real P18 card and monthly resolvers and the real P19 slot,
## decision and derived progress. No save, no storage, no mocked outcome,
## and nothing here writes a target or a reward: TARGETS and REWARD_LP are
## only read, so the report measures the provisional values as they are.
##
## Matrix (deterministic): the first `--serials` run numbers (default 2) of
## each of the six regions, scanning run numbers 1..999 in order exactly as
## run_p18_calibration.gd; the first on the default seed 1250, the second
## reseeded 1300 (same reseeding as run_p18_calibration.gd). Styles:
##   controls (fresh Legacy)  naive and taxfarm (run_p18_calibration.gd);
##                            roundtrip (adaptive plus buying Stone one
##                            month and selling it the next: trade cheese);
##                            dumping (adaptive but selling Food and Wood
##                            down to nothing every month: selling needs);
##   players (fresh, maxed)   adaptive (the P18 adaptive player; maxed is
##                            P18's max_legacy) and one goal-oriented player
##                            per Ambition: goal_thriving (adaptive with a
##                            safety stock of imports), goal_local (adaptive
##                            with more food and wood workers and no import
##                            order), goal_trade (P18 trade), goal_spec (P18
##                            spec_<the region's first favoured identity>).
## Every run is a P19 slot with No Ambition played to its natural end (an
## overthrow) or the --months bound (reported as capped, never awarded). All
## 12 targets are evaluated on its sealed months with P19Ambitions.step (the
## function the slot's own derived progress uses), so one run measures every
## goal and tier. That this is the progress a chosen Ambition would have, and
## that No Ambition is exactly P18, is shown on the same run:
##   pair       the P18 slot with the same strategy in lockstep (first serial
##              of each region by default, every style and Legacy): the same
##              hands and picks, plans, month records, scores, milestones,
##              streams, and every state field but the identity and the
##              decision's generation, then the same status, score and
##              defeat month;
##   companion  for goal players (first serial of each region by default),
##              the P19 slot with its own Ambition chosen (tier I fresh, III
##              maxed) in lockstep: the same normalized state as the declined
##              slot and its Seal report's progress equal to the evaluation
##              every month, and its record fields at the end;
##   derived    at the end of every unfolded run, P19Ambitions.progress_of
##              over the whole canonical history equals the evaluation for
##              all 12 targets.
## Options (after --): --months=N (1..600, default 240), --serials=1|2,
## --pair=first|all|none, --companion=first|all|none, --styles=a,b,
## --legacy=fresh,maxed, --every=N (full-state parity interval, default 12).
## Output: one JSON line per run, then summaries, then the digest of every
## result line (timing lines are separate and not in the digest).
const P19Slot := preload("res://domain/p19_state.gd")
const P19M := preload("res://domain/p19_month.gd")
const P18Slot := preload("res://domain/p18_state.gd")
const P18M := preload("res://domain/p18_month.gd")
const A := preload("res://domain/p19_ambitions.gd")
const Cards := preload("res://domain/p18_cards.gd")
const Spec := preload("res://domain/p18_specialization.gd")
const Prog := preload("res://domain/p18_progression.gd")
const Geo := preload("res://domain/p16_geography.gd")
const P3 := preload("res://domain/p3_rules.gd")
const P13S := preload("res://app/p13_strategy.gd")
const P14 := preload("res://domain/p14_rules.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const RngScript := preload("res://domain/deterministic_rng.gd")
const CrisisRules := preload("res://domain/p12_crises.gd")
const P13Slot := preload("res://domain/p13_state.gd")

const CONTROLS: Array[String] = ["naive", "taxfarm", "roundtrip", "dumping"]
const PLAYERS: Array[String] = ["adaptive", "goal_thriving", "goal_local", "goal_trade", "goal_spec"]
const GOAL_OF := {"goal_thriving": "thriving", "goal_local": "local", "goal_trade": "trade", "goal_spec": "specialization"}
const DEFAULT_SEED := 1250
const SECOND_SEED := 1300
const FIRST_SERIAL := 1

var failures := 0
var options := {"months": 240, "serials": 2, "pair": "first", "companion": "first", "styles": [], "legacy": ["fresh", "maxed"], "every": 12}
var counts := {"pairs": 0, "identical": 0, "companions": 0, "agree": 0, "evaluated": 0, "derived": 0}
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
				options["months"] = clampi(int(value), 1, 600)
			"--serials":
				options["serials"] = clampi(int(value), 1, 2)
			"--pair", "--companion":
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
				options["every"] = clampi(int(value), 1, 600)
			_:
				printerr("FAIL: unknown option " + arg)
				return false
	return true


# --- The P18 calibration player (run_p18_calibration.gd, verbatim but for the
# resolver M passed in and the goal deltas marked "P19 goal") -----------------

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


# --- P19 calibration ---------------------------------------------------------------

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


func _unlocked(legacy: String) -> Dictionary:
	var unlocked := A.all_tier_one()
	if legacy == "maxed":
		for f in A.FAMILIES:
			unlocked[f] = A.MAX_TIER
	return unlocked


## The opening of serial (P18 or P19) with the Legacy, reseeded as the P18
## calibration; a P19 slot is then decided (decision [] = No Ambition, else
## [family, tier]) by its one real commit.
func _open(kind: String, serial: int, seed_value: int, legacy: String, decision: Array) -> Variant:
	var talents := Legacy.empty_ranks()
	var progression := Prog.empty_ranks()
	if legacy == "maxed":
		for k in talents:
			talents[k] = Legacy.MAX_RANK
		for k in progression:
			progression[k] = Prog.MAX_RANK
	var slot: Variant = P18Slot.open_p18(0, serial, talents, progression) if kind == "p18" else P19Slot.open_p19(0, serial, talents, progression, _unlocked(legacy))
	if slot == null:
		return null
	if seed_value != DEFAULT_SEED:
		slot.calendar["seed"] = seed_value
		slot.events = RngScript.from_seed(seed_value, CrisisRules.EVENT_STREAM)
		slot.rng = RngScript.from_seed(seed_value, P13Slot.POLITICAL_STREAM)
	if kind == "p18":
		return slot
	var token := P19M.ambition_token(slot)
	var event := P19M.decline_event(token) if decision.is_empty() else P19M.choose_ambition_event(token, decision[0], decision[1])
	var step: Variant = P19M.select(slot, event)
	if not step.is_ok():
		printerr("decision failed ", step.get_errors())
		return null
	return step.get_state()


## The state dict without the identity and the generation counters (as
## test_p19_rules.gd: the only fields the decision changes besides ambition).
func _normal(state: Variant) -> String:
	var errors: Array[String] = []
	var d: Dictionary = state.to_dict_checked(errors)
	for key in ["ambition", "format", "schema_version", "run_id", "generation"]:
		d.erase(key)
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


func _run(serial: int, seed_value: int, style: String, legacy: String, pair: bool, companion: bool) -> Dictionary:
	var goal: String = GOAL_OF.get(style, "")
	var tier := 1 if legacy == "fresh" else A.MAX_TIER
	var with_comp := companion and not goal.is_empty()
	var main: Variant = _open("p19", serial, seed_value, legacy, [])
	var p18: Variant = _open("p18", serial, seed_value, legacy, []) if pair else null
	var comp: Variant = _open("p19", serial, seed_value, legacy, [goal, tier]) if with_comp else null
	if main == null or (pair and p18 == null) or (with_comp and comp == null):
		failures += 1
		return {"serial": serial, "style": style, "legacy": legacy, "errors": ["opening or decision failed"]}
	var base := _base_style(style, main.region())
	var evals := {}
	for f in A.FAMILIES:
		evals[f] = [A.zero_progress(), A.zero_progress(), A.zero_progress()]
	var errors: Array[String] = []
	var mismatch: Array[String] = []
	var comp_mismatch: Array[String] = []
	var shortages := 0
	var supplied := 0
	var trade_net := 0
	for i in int(options["months"]):
		if main.is_finished():
			break
		main = _choose(P19M, main, base)
		if p18 != null:
			p18 = _choose(P18M, p18, base)
		if comp != null:
			comp = _choose(P19M, comp, base)
		if main == null or (pair and mismatch.is_empty() and p18 == null) or (with_comp and comp_mismatch.is_empty() and comp == null):
			errors.append("card choice failed in month %d" % (i + 1))
			break
		if p18 != null and _j([p18.cards["history"].size(), p18.cards["ledger"]]) != _j([main.cards["history"].size(), main.cards["ledger"]]):
			mismatch.append("cards month %d" % (i + 1))
			p18 = null
		var plan: Variant = _plan(P19M, main, base, style)
		if plan == null:
			errors.append("plan failed in month %d" % (i + 1))
			break
		var step: Variant = P19M.resolve(main, plan.freeze())
		if not step.is_ok():
			errors.append("seal %d: %s" % [i + 1, step.get_errors()])
			break
		var outcome: Dictionary = step.get_outcome()
		var values := _j(plan.get_values())
		if p18 != null:
			var plan18: Variant = _plan(P18M, p18, base, style)
			var s18: Variant = P18M.resolve(p18, plan18.freeze()) if plan18 != null else null
			if plan18 == null or _j(plan18.get_values()) != values or s18 == null or not s18.is_ok() or _month_key(s18.get_outcome()) != _month_key(outcome):
				mismatch.append("plan, Seal, record, score or milestones month %d" % (i + 1))
				p18 = null
			else:
				p18 = s18.get_state()
		var comp_after: Variant = null
		if comp != null:
			var planc: Variant = _plan(P19M, comp, base, style)
			var sc: Variant = P19M.resolve(comp, planc.freeze()) if planc != null else null
			if planc == null or _j(planc.get_values()) != values or sc == null or not sc.is_ok() or _month_key(sc.get_outcome()) != _month_key(outcome):
				comp_mismatch.append("plan, Seal, record, score or milestones month %d" % (i + 1))
				comp = null
			else:
				comp_after = sc.get_outcome()["ambition"]["after"]
				comp = sc.get_state()
		main = step.get_state()
		var month: int = int(main.folded.get("months", 0)) + (main.chronicle as Array).size()
		var fact := A.fact_of(main.chronicle.back(), month, A.spec_tier_at(A.spec_steps(main.cards["history"]), month))
		for f in A.FAMILIES:
			var tiers: Array = evals[f]
			for t in A.MAX_TIER:
				tiers[t] = A.step(tiers[t], f, t + 1, fact)
		if _j(outcome["ambition"]) != _j({"after": A.zero_progress(), "before": A.zero_progress()}):
			errors.append("No Ambition reported progress in month %d" % month)
		if comp != null and _j(comp_after) != _j(evals[goal][tier - 1]):
			comp_mismatch.append("progress month %d" % month)
			comp = null
		if bool(fact["survived"]) and bool(fact["supplied"]):
			supplied += 1
		var record: Dictionary = outcome["record"]
		if int(record["needs"]["food"]["unmet"]) > 0 or int(record["needs"]["heating"]["unmet"]) > 0:
			shortages += 1
		trade_net += int(fact["net"])
		if p18 != null and _j([p18.rng.to_dict(), p18.events.to_dict(), p18.total, p18.status]) != _j([main.rng.to_dict(), main.events.to_dict(), main.total, main.status]):
			mismatch.append("streams, score or status month %d" % month)
			p18 = null
		if (i + 1) % int(options["every"]) == 0 or main.is_finished():
			var normal := _normal(main)
			if p18 != null and _normal(p18) != normal:
				mismatch.append("state month %d" % month)
				p18 = null
			if comp != null and _normal(comp) != normal:
				comp_mismatch.append("state month %d" % month)
				comp = null
	if main == null:
		failures += 1
		return {"serial": serial, "style": style, "legacy": legacy, "errors": errors}
	var normal_end := _normal(main)
	if pair:
		counts["pairs"] += 1
		if p18 != null and (p18.status != main.status or p18.total != main.total or p18.sealed_months() != main.sealed_months()
				or _j(p18.score) != _j(main.score) or _j(p18.cards["history"]) != _j(main.cards["history"]) or _normal(p18) != normal_end):
			mismatch.append("end status, score, defeat month, card history or state")
		if mismatch.is_empty() and p18 != null:
			counts["identical"] += 1
	if with_comp:
		counts["companions"] += 1
		if comp != null:
			var expected := A.record_fields(_chosen_block(goal, tier), evals[goal][tier - 1])
			if _normal(comp) != normal_end or _j(comp.ambition_progress()) != _j(evals[goal][tier - 1]) \
					or _j(A.record_fields(comp.ambition, comp.ambition_progress())) != _j(expected) or not comp.validate().is_empty():
				comp_mismatch.append("end state, derived progress or record fields")
		if comp_mismatch.is_empty() and comp != null:
			counts["agree"] += 1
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
	if not errors.is_empty() or not mismatch.is_empty() or not comp_mismatch.is_empty():
		failures += 1
	var eligible: bool = main.status == "overthrown"
	var complete := {}
	var best := {}
	for f in A.FAMILIES:
		complete[f] = []
		best[f] = []
		for t in A.MAX_TIER:
			complete[f].append(int(evals[f][t]["complete_month"]))
			best[f].append(int(evals[f][t]["best"]))
	var spec: Dictionary = main.cards["ledger"]["specialization"]
	return {"serial": serial, "region": Geo.region_key(main.region()), "seed": seed_value, "style": style, "legacy": legacy, "base": base,
		"goal": goal if not goal.is_empty() else A.NONE, "status": main.status, "capped": not eligible, "survived": int(main.score["survived"]),
		"months": main.sealed_months(), "score": main.total, "base_lp": Legacy.award_lp(main.total), "peak": main.cards["peak"],
		"pop": P3.population_total(main.town.population), "primary": spec["primary"], "spec_tier": spec["tier"], "cards": (main.cards["history"] as Array).size(),
		"supplied": supplied, "shortages": shortages, "trade_net": trade_net, "complete": complete, "best": best,
		"pair": ("identical" if mismatch.is_empty() else "differs: " + mismatch[0]) if pair else "none",
		"companion": ("agree" if comp_mismatch.is_empty() else "differs: " + comp_mismatch[0]) if with_comp else "none", "errors": errors}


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


func _summaries(rows: Array, groups: Array) -> void:
	for g in groups:
		var style: String = g[0]
		var legacy: String = g[1]
		var group := []
		for r in rows:
			if r.get("style") == style and r.get("legacy") == legacy and r.has("base_lp"):
				group.append(r)
		if group.is_empty():
			continue
		var base_lp := []
		var survived := []
		var capped := 0
		var regions := {}
		for r in group:
			base_lp.append(r["base_lp"])
			survived.append(r["survived"])
			capped += 1 if bool(r["capped"]) else 0
			if not regions.has(r["region"]):
				regions[r["region"]] = []
			regions[r["region"]].append(r["base_lp"])
		_emit("p19 summary style=%s legacy=%s runs=%d capped=%d base_lp %s dist=%s survived %s" % [style, legacy, group.size(), capped, _stats(base_lp),
			_histogram(base_lp), _stats(survived)])
		var region_means := PackedStringArray()
		for key in regions:
			region_means.append("%s=%s" % [key, _histogram(regions[key])])
		_emit("p19 regions style=%s legacy=%s base_lp %s" % [style, legacy, " ".join(region_means)])
		for f in A.FAMILIES:
			for t in range(1, A.MAX_TIER + 1):
				var done := []
				var paid := 0
				var per_region := {}
				for r in group:
					var key: String = r["region"]
					if not per_region.has(key):
						per_region[key] = [0, 0]
					var tally: Array = per_region[key]
					tally[1] = int(tally[1]) + 1
					var m := int(r["complete"][f][t - 1])
					if m > 0:
						done.append(m)
						tally[0] = int(tally[0]) + 1
						paid += 1 if not bool(r["capped"]) else 0
				var spread := PackedStringArray()
				for key in per_region:
					spread.append("%s=%d/%d" % [key, per_region[key][0], per_region[key][1]])
				_emit("p19 tiers style=%s legacy=%s family=%s tier=%d achieved=%d/%d eligible=%d months %s regions %s" % [style, legacy, f, t,
					done.size(), group.size(), paid, _stats(done), " ".join(spread)])
		var goal: String = GOAL_OF.get(style, "")
		var choices: Array = []
		if not goal.is_empty():
			for t in range(1, A.MAX_TIER + 1):
				choices.append([goal, t])
		else:
			for f in A.FAMILIES:
				choices.append([f, 1])
		for c in choices:
			var totals := []
			var bonus := []
			for r in group:
				var b := _bonus(r, c[0], c[1])
				bonus.append(b)
				totals.append(int(r["base_lp"]) + b)
			_emit("p19 lp style=%s legacy=%s choose=%s:%d ambition_lp %s total_lp %s dist=%s" % [style, legacy, c[0], c[1], _stats(bonus), _stats(totals),
				_histogram(totals)])
		if legacy == "fresh":
			var first_rank: int = Legacy.RANK_COSTS[0]
			var first_goal: String = goal if not goal.is_empty() else "thriving"
			var reach := 0
			var first_line := ""
			for r in group:
				var total := int(r["base_lp"]) + _bonus(r, first_goal, 1)
				reach += 1 if total >= first_rank else 0
				if int(r["serial"]) == FIRST_SERIAL:
					first_line = "serial=%d region=%s base_lp=%d ambition_lp=%d total_lp=%d" % [FIRST_SERIAL, r["region"], r["base_lp"], _bonus(r, first_goal, 1), total]
			_emit("p19 first-run style=%s choose=%s:1 first_rank_cost=%d reach_first_rank=%d/%d %s" % [style, first_goal, first_rank, reach, group.size(), first_line])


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
	_emit("p19 calibration matrix months=%d serials=%d pair=%s companion=%s rules=%s targets=%s rewards=%s regions=%s" % [options["months"], options["serials"],
		options["pair"], options["companion"], A.RULES_ID, _j(A.TARGETS), _j(A.REWARD_LP), _j(groups)])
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
				var pair: bool = options["pair"] == "all" or (options["pair"] == "first" and first)
				var companion: bool = options["companion"] == "all" or (options["companion"] == "first" and first)
				var t0 := Time.get_ticks_msec()
				var row := _run(serial, DEFAULT_SEED if first else SECOND_SEED, c[0], c[1], pair, companion)
				rows.append(row)
				_emit("p19 calibration run " + _j(row))
				print("p19 timing style=%s legacy=%s serial=%d months=%d ms=%d" % [c[0], c[1], serial, int(row.get("months", 0)), Time.get_ticks_msec() - t0])
	_summaries(rows, configs)
	_emit("p19 calibration summary pairs=%d identical=%d companions=%d agree=%d evaluated=%d derived=%d regions=%d" % [counts["pairs"], counts["identical"],
		counts["companions"], counts["agree"], counts["evaluated"], counts["derived"], groups.size()])
	print("p19 calibration digest " + "\n".join(lines).sha256_text())
	print("p19 timing total ms=%d" % (Time.get_ticks_msec() - started))
	print("p19 calibration: %d runs, %d failures" % [rows.size(), failures])
	quit(0 if failures == 0 else 1)
