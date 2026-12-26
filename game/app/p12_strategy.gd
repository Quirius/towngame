class_name P12Strategy
extends RefCounted
## Deterministic scripted players for the P12 calibration, the replay
## diagnostic and the tests. Each strategy only edits a real P12Plan through
## its public commands (a rejected edit is skipped, never forced), reads only
## what the player sees (the committed slot and the exact forecast) and
## never draws from a stream, so its Seals go through the real P12 resolver.
##   naive            never changes the plan (default policies, opening jobs).
##   taxfarm_closed   the owner's P11 playtest style: High taxes, then Very
##                    high from year 2; Welcoming for two years, then Closed;
##                    a Farm whenever one can start; as many adults on food as
##                    places allow; no stores, no cover.
##   adaptive         a careful player: Normal taxes, immigration by reserves,
##                    seasonal food and wood targets with a winter reserve,
##                    stores before they overflow, more places when jobs are
##                    full, cover for the sick every month.
##   max_legacy       adaptive with every talent at rank 5.
const Month := preload("res://domain/p12_month.gd")
const Rules := preload("res://domain/p12_rules.gd")
const SlotScript := preload("res://domain/p12_state.gd")
const Climate := preload("res://domain/p6_climate.gd")
const P3 := preload("res://domain/p3_rules.gd")
const Policy := preload("res://domain/p9_policy.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const PlanScript := preload("res://domain/p12_plan.gd")

const NAMES: Array[String] = ["naive", "taxfarm_closed", "adaptive", "max_legacy"]
const MAX_RANKS := {"food": 5, "preparedness": 5, "stone": 5, "wood": 5}


static func talents_of(name: String) -> Dictionary:
	return MAX_RANKS.duplicate() if name == "max_legacy" else Legacy.empty_ranks()


static func _try(plan: Variant, edits: Dictionary) -> bool:
	if edits.is_empty():
		return true
	var errors: Array[String] = []
	return plan.apply_edits(edits, errors)


static func _stance(plan: Variant, family: String, stance: String) -> void:
	if plan.get_policies()[family] != stance:
		_try(plan, {Policy.choice_id(family): stance})


## The plan strategy name would seal for the open month of slot; null for an
## ended or invalid slot.
static func plan_for(name: String, slot: Variant) -> Variant:
	if slot == null or slot.is_finished():
		return null
	var errors: Array[String] = []
	var plan: Variant = Month.open_plan(slot, errors)
	if plan == null:
		return null
	match name:
		"naive":
			pass
		"taxfarm_closed":
			_taxfarm(plan, slot)
		_:
			_adaptive(plan, slot)
	return plan


static func _people(slot: Variant) -> int:
	return P3.population_total(slot.town.population)


static func _open_kinds(slot: Variant) -> Dictionary:
	var out := {}
	for p in slot.town.projects:
		out[p["kind"]] = true
	return out


## Staffs projects (up to their maximum) and jobs in one atomic edit, leaving
## keep_idle adults free for homes and cover. targets: {food, stone, wood}.
@warning_ignore("integer_division")
static func _staff(plan: Variant, slot: Variant, targets: Dictionary, keep_idle: int, project_share_pct: int) -> void:
	var adults: int = plan.get_workforce()
	var capacity: Dictionary = plan.get_job_capacity()
	var values: Dictionary = plan.get_values()
	var edits := {}
	var budget: int = maxi(0, adults - keep_idle)
	var project_budget: int = budget * project_share_pct / 100
	var inputs: Dictionary = slot.town.fixture_inputs
	for pid in plan.get_project_ids():
		if values[pid + "_cancel"]:
			continue
		var kind := ""
		for p in slot.town.projects:
			if p["id"] == pid:
				kind = p["kind"]
		var want: int = mini(int(inputs["project_kinds"][kind]["max_workers"]), project_budget)
		edits[pid + "_workers"] = want
		edits[pid + "_cover"] = 0
		project_budget -= want
		budget -= want
	if plan.has_pending_commission():
		var kind: String = values[Rules.COMMISSION_PREFIX + "kind"]
		var want: int = mini(int(inputs["project_kinds"][kind]["max_workers"]), maxi(0, project_budget))
		edits[Rules.COMMISSION_PREFIX + "workers"] = want
		edits[Rules.COMMISSION_PREFIX + "cover"] = 0
		budget -= want
	for job in ["food", "wood", "stone"]:
		var n: int = clampi(int(targets.get(job, 0)), 0, mini(int(capacity[job]), maxi(0, budget)))
		edits[Rules.ASSIGN_PREFIX + job] = n
		edits[Rules.COVER_PREFIX + job] = 0
		budget -= n
	_try(plan, edits)


static func _commission(plan: Variant, slot: Variant, kind: String) -> bool:
	if plan.has_pending_commission():
		return false
	var opening: Dictionary = slot.town.to_opening()
	if not Rules.commission_blockers(opening, slot.town.fixture_inputs, kind).is_empty():
		return false
	return _try(plan, {Rules.COMMISSION_PREFIX + "kind": kind, Rules.COMMISSION_PREFIX + "workers": 0})


## Cover every sick worker the forecast shows (applied only from the healthy
## free adults).
static func _cover_all(plan: Variant, slot: Variant) -> void:
	var errors: Array[String] = []
	var record := Month.simulate(slot, plan.freeze(), errors)
	if record.is_empty():
		return
	var edits := {}
	for role in record["cover"]["roles"]:
		if int(role["absent"]) > 0:
			edits[PlanScript.cover_id(role["id"])] = int(role["absent"])
	_try(plan, edits)


# --- The owner's playtest style -----------------------------------------------------

@warning_ignore("integer_division")
static func _taxfarm(plan: Variant, slot: Variant) -> void:
	var month: int = slot.town.month
	_stance(plan, "taxation", "high" if month < 13 else "very_high")
	_stance(plan, "immigration", "welcoming" if month <= 24 else "closed")
	_commission(plan, slot, "farm")
	var people := _people(slot)
	var view: Dictionary = slot.climate()
	var heating: int = P3.ceil_div(people * 10 * maxi(100, int(view["heating_pct"])), 10000)
	_staff(plan, slot, {"food": 1000, "wood": P3.ceil_div(heating + 8, 2), "stone": 2}, 3, 25)


# --- A careful, adaptive player ----------------------------------------------------------

## Food per worker this month in hundredths (season and drought).
@warning_ignore("integer_division")
static func _food_rate(slot: Variant) -> int:
	var mods: Dictionary = slot.crisis_modifiers()
	return 2 * int(mods["food_output_pct"]) * int(mods["food_crisis_pct"]) / 100


static func _wood_rate(slot: Variant) -> int:
	var mods: Dictionary = slot.crisis_modifiers()
	return 2 * int(mods["wood_output_pct"])


## Months until December (0 in December to February).
static func _months_to_winter(month_of_year: int) -> int:
	if month_of_year == 12 or month_of_year <= 2:
		return 0
	return 12 - month_of_year


@warning_ignore("integer_division")
static func _adaptive(plan: Variant, slot: Variant) -> void:
	var town: Variant = slot.town
	var people := _people(slot)
	var view: Dictionary = slot.climate()
	var month_of_year: int = view["month"]
	var stocks: Dictionary = town.stocks
	var storage: Dictionary = town.storage_capacity()
	var food_need: int = P3.ceil_div(people * 45, 100)
	var heat_now: int = P3.ceil_div(people * 10 * int(view["heating_pct"]), 10000)
	var heat_winter: int = P3.ceil_div(people * 10 * 200, 10000)
	var to_winter := _months_to_winter(month_of_year)
	var in_winter := to_winter == 0 and month_of_year != 3
	var unrest: int = slot.political["unrest"]

	# Policies: Normal taxes; immigration follows the reserves.
	_stance(plan, "taxation", "normal")
	var food_months: int = stocks["food"] * 10 / maxi(1, food_need)
	var comfortable: bool = food_months >= 30 and int(stocks["wood"]) >= heat_winter * 2 and unrest < 30 and town.hardship_streak == 0
	var tight: bool = food_months < 12 or town.hardship_streak > 0
	_stance(plan, "immigration", "closed" if tight else ("welcoming" if comfortable else "controlled"))

	# Food: the need with a cushion, plus the winter reserve before December.
	var winter_buffer: int = mini(int(storage["food"]) * 9 / 10, food_need * 3 * 6 / 10)
	var food_target: int = food_need * 115 / 100
	if to_winter > 0 and to_winter <= 4:
		food_target += maxi(0, winter_buffer - int(stocks["food"])) / to_winter
	if int(stocks["food"]) < food_need * 2:
		food_target = food_target * 130 / 100
	var food_rate := maxi(1, _food_rate(slot))
	var food_workers: int = P3.ceil_div(food_target * 100, food_rate)
	if in_winter or int(stocks["food"]) < food_need:
		food_workers = 1000
	if int(stocks["food"]) >= int(storage["food"]) - food_need / 2 and not in_winter and to_winter > 4:
		food_workers = P3.ceil_div(food_need * 100, food_rate)

	# Wood: heating now, homes and projects, and the winter heating reserve.
	var wood_target: int = heat_now + 10
	if to_winter > 0 and to_winter <= 4:
		wood_target += maxi(0, mini(int(storage["wood"]) * 9 / 10, heat_winter * 3) - int(stocks["wood"])) / to_winter
	var wood_workers: int = P3.ceil_div(wood_target * 100, maxi(1, _wood_rate(slot)))
	var stone_workers: int = 4 if int(stocks["stone"]) < 40 else 2

	# One new project when the stores or the places are the limit.
	var capacity: Dictionary = plan.get_job_capacity()
	var open := _open_kinds(slot)
	var reserve_ok: bool = int(stocks["food"]) >= food_need and int(stocks["wood"]) >= heat_now + 8
	if reserve_ok and not open.has("granary") and int(stocks["food"]) * 100 >= int(storage["food"]) * 75:
		_commission(plan, slot, "granary")
	if reserve_ok and not open.has("stockyard") and (int(stocks["wood"]) * 100 >= int(storage["wood"]) * 80 or int(stocks["stone"]) * 100 >= int(storage["stone"]) * 80):
		_commission(plan, slot, "stockyard")
	if reserve_ok and not open.has("farm") and food_workers >= int(capacity["food"]) - 2:
		_commission(plan, slot, "farm")
	if reserve_ok and not open.has("logging_camp") and wood_workers >= int(capacity["wood"]) - 2:
		_commission(plan, slot, "logging_camp")
	if reserve_ok and not open.has("quarry") and stone_workers >= int(capacity["stone"]) - 1:
		_commission(plan, slot, "quarry")

	var keep_idle: int = 6 if plan.get_policies()["immigration"] != "closed" else 3
	_staff(plan, slot, {"food": food_workers, "stone": stone_workers, "wood": wood_workers}, keep_idle, 20)
	_cover_all(plan, slot)
