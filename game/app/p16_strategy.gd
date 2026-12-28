class_name P16Strategy
extends RefCounted
## Deterministic scripted players for the P16 calibration, the replay
## diagnostic and the tests. Each strategy only edits a real plan through its
## public commands (a rejected edit is skipped, never forced), reads only
## what the player sees (the committed slot, the region overview and the
## exact P16 forecast) and never draws from a stream.
##   research, debt  the P15 players unchanged (region-blind baselines).
##   regional        the P15 research player who also reads the region:
##                   field hands are added from idle adults while the exact
##                   forecast leaves the households short of Food (a weak-Food
##                   region needs more of them), the region's strong goods are
##                   exported from full stores to the region's buyers (Food in
##                   the plains, Wood and Stone in the uplands, Wood and Stone
##                   at a crossroads), a Food import covers a forecast
##                   shortfall where imports are available, and every sick
##                   worker is covered from the exact P16 forecast.
const Month := preload("res://domain/p16_month.gd")
const Rules := preload("res://domain/p15_rules.gd")
const Geo := preload("res://domain/p16_geography.gd")
const MarketRules := preload("res://domain/p13_market.gd")
const P15Strategy := preload("res://app/p15_strategy.gd")
const P13Strategy := preload("res://app/p13_strategy.gd")
const P3 := preload("res://domain/p3_rules.gd")

const NAMES: Array[String] = ["research", "debt", "regional"]
## The goods a region exports from full stores, by archetype.
const EXPORTS := {"plains": ["food"], "uplands": ["wood", "stone"], "crossroads": ["wood", "stone"], "neutral": []}
const EXPORT_FULL_PCT := 60
const FOOD_HANDS_MAX := 6


static func talents_of(name: String) -> Dictionary:
	return P13Strategy.talents_of(name)


static func _try(plan: Variant, edits: Dictionary) -> bool:
	if edits.is_empty():
		return true
	var errors: Array[String] = []
	return plan.apply_edits(edits, errors)


static func _forecast(plan: Variant, slot: Variant) -> Dictionary:
	var errors: Array[String] = []
	return Month.simulate(slot, plan.freeze(), errors)


## Cover for every sick worker from the exact P16 forecast.
static func _cover_all(plan: Variant, slot: Variant) -> void:
	var record := _forecast(plan, slot)
	if record.is_empty():
		return
	var edits := {}
	for role in record["cover"]["roles"]:
		if int(role["absent"]) > 0:
			edits[Month.PlanScript.cover_id(role["id"])] = int(role["absent"])
	_try(plan, edits)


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
		"debt":
			P15Strategy._debt(plan, slot)
		"regional":
			P15Strategy._research(plan, slot)
			_regional(plan, slot)
		_:
			P15Strategy._research(plan, slot)
	_cover_all(plan, slot)
	return plan


## More field hands from the idle adults while the forecast leaves Food unmet.
static func _feed(plan: Variant, slot: Variant) -> void:
	for i in FOOD_HANDS_MAX:
		var record := _forecast(plan, slot)
		if record.is_empty() or int(record["needs"]["food"]["unmet"]) == 0 or int(plan.get_unassigned()) <= 0:
			return
		var id: String = P3.ASSIGN_PREFIX + "food"
		var values: Dictionary = plan.get_values()
		if not values.has(id) or not _try(plan, {id: int(values[id]) + 1}):
			return


@warning_ignore("integer_division")
static func _regional(plan: Variant, slot: Variant) -> void:
	var town: Variant = slot.town
	var region: Dictionary = slot.region()
	var storage: Dictionary = town.storage_capacity()
	var people := P3.population_total(town.population)
	var food_need: int = P3.ceil_div(people * 45, 100)
	_feed(plan, slot)
	var edits := {}
	var orders: Dictionary = plan.get_values()
	for good in EXPORTS.get(region["archetype"], []):
		var side_id := MarketRules.choice_id(good, "side")
		if orders.get(side_id, "off") == "import":
			continue
		var full: bool = int(town.stocks[good]) * 100 >= int(storage[good]) * EXPORT_FULL_PCT
		if full and Geo.availability_pct(region, "demand", good) >= 100:
			edits.merge(P13Strategy._order(good, "export", int(storage[good]) * 40 / 100, 12, "normal", 0))
	var record := _forecast(plan, slot)
	if not record.is_empty() and int(record["needs"]["food"]["unmet"]) > 0 and orders.get(MarketRules.choice_id("food", "side"), "off") != "export":
		edits.merge(P13Strategy._order("food", "import", food_need, 12, "high", 0))
	_try(plan, edits)
