class_name P14Strategy
extends RefCounted
## Deterministic scripted players for the P14 calibration, the replay
## diagnostic and the tests. Each strategy only edits a real P14Plan through
## its public commands (a rejected edit is skipped, never forced), reads only
## what the player sees (the committed slot and the exact forecast) and
## never draws from a stream, so its Seals go through the real P14 resolver.
##   P13 players  naive, taxfarm_closed, adaptive, max_legacy, market, stress
##                are P13Strategy's, played on the P13 twin and transplanted
##                onto P14 with every P14 choice left as committed (see
##                P14ReplayDiagnostic.twin_choices): the no-new-feature
##                identity.
##   production   the P13 market player who also processes surplus Wood: one
##                Sawmill once the town is secure, its places staffed from
##                idle adults when Wood is comfortably above the winter need,
##                a milling reserve of two winter months of heating, Planks
##                exported above a small keep, and one Market upgrade per
##                Market when the Planks are in store.
##   processing   the stress player for processing: buys raw Wood with a
##                price cap every month, staffs every Sawmill place, exports
##                every Plank and builds Sawmills and upgrades whenever it
##                can (bounds, identities and the absence of a risk-free
##                profit only).
const Month := preload("res://domain/p14_month.gd")
const Rules := preload("res://domain/p14_rules.gd")
const MarketRules := preload("res://domain/p13_market.gd")
const PlankMarket := preload("res://domain/p14_market.gd")
const SlotScript := preload("res://domain/p14_state.gd")
const P13Strategy := preload("res://app/p13_strategy.gd")
const P3 := preload("res://domain/p3_rules.gd")
const Legacy := preload("res://domain/p11_legacy.gd")

const PRODUCTION_NAMES: Array[String] = ["production", "processing"]


static func talents_of(name: String) -> Dictionary:
	return P13Strategy.talents_of(name)


static func _try(plan: Variant, edits: Dictionary) -> bool:
	if edits.is_empty():
		return true
	var errors: Array[String] = []
	return plan.apply_edits(edits, errors)


static func _people(slot: Variant) -> int:
	return P3.population_total(slot.town.population)


static func _open_kinds(slot: Variant) -> Dictionary:
	var out := {}
	for p in slot.town.projects:
		out[p["kind"]] = true
	return out


static func _commission(plan: Variant, slot: Variant, kind: String, workers: int = 0) -> bool:
	if plan.has_pending_commission():
		return false
	if not Rules.commission_blockers(slot.town.to_opening(), slot.town.fixture_inputs, kind).is_empty():
		return false
	var max_workers: int = slot.town.fixture_inputs["project_kinds"][kind]["max_workers"]
	var idle: int = maxi(0, int(plan.get_unassigned()))
	return _try(plan, {Rules.COMMISSION_PREFIX + "kind": kind, Rules.COMMISSION_PREFIX + "workers": mini(workers, mini(max_workers, idle))})


static func _plank_order(side: String, reserve: int, limit: int, priority: String, price: int) -> Dictionary:
	var edits := {}
	edits[PlankMarket.choice_id("side")] = side
	edits[PlankMarket.choice_id("reserve")] = clampi(reserve, 0, MarketRules.RESERVE_MAX)
	edits[PlankMarket.choice_id("limit")] = clampi(limit, 0, MarketRules.LIMIT_MAX)
	edits[PlankMarket.choice_id("priority")] = priority
	edits[PlankMarket.choice_id("price")] = clampi(price, 0, MarketRules.PRICE_MAX)
	return edits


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
		"processing":
			_processing(plan, slot)
		_:
			_production(plan, slot)
	return plan


## The P13 market player's month on the P14 plan (its choice ids are all P14
## choice ids, so its edits apply unchanged). The Sawmill is emptied first so
## the P13 staffing, which knows no Sawmill, fits the adults; the caller then
## staffs the Sawmill from what is left.
static func _market_month(plan: Variant, slot: Variant) -> void:
	_try(plan, {Rules.MILL_WORKERS_ID: 0, Rules.MILL_COVER_ID: 0})
	P13Strategy._market(plan, slot)


## Cover for every sick worker from the exact P14 forecast (P13Strategy's
## cover step simulates with the P13 rules, which refuse a P14 plan).
static func _cover_all(plan: Variant, slot: Variant) -> void:
	var errors: Array[String] = []
	var record := Month.simulate(slot, plan.freeze(), errors)
	if record.is_empty():
		return
	var edits := {}
	for role in record["cover"]["roles"]:
		if int(role["absent"]) > 0:
			edits[Month.PlanScript.cover_id(role["id"])] = int(role["absent"])
	_try(plan, edits)


@warning_ignore("integer_division")
static func _production(plan: Variant, slot: Variant) -> void:
	var town: Variant = slot.town
	var people := _people(slot)
	var heat_winter: int = P3.ceil_div(people * 10 * 200, 10000)
	var food_need: int = P3.ceil_div(people * 45, 100)
	var stocks: Dictionary = town.stocks
	var secure: bool = int(stocks["food"]) >= food_need * 2 and int(stocks["wood"]) >= heat_winter * 3 and int(town.month) >= 8
	var open := _open_kinds(slot)
	if secure and int(town.buildings.get(Rules.SAWMILL_KIND, 0)) == 0 and not open.has(Rules.SAWMILL_KIND):
		_commission(plan, slot, Rules.SAWMILL_KIND, 2)
	var upgrades := Rules.upgrade_counts(town.to_opening())
	if int(upgrades["eligible"]) > 0 and int(town.works["planks"]) >= 12:
		_commission(plan, slot, Rules.UPGRADE_KIND, 2)
	_market_month(plan, slot)
	var reserve: int = heat_winter * 2
	var places: int = plan.get_mill_places()
	var spare_wood: int = int(stocks["wood"]) - reserve
	var want: int = 0
	if places > 0 and spare_wood > 0:
		want = mini(places, P3.ceil_div(spare_wood, 2 * int(town.fixture_inputs["works"]["mill_rate"])))
	var idle_now: int = int(plan.get_unassigned())
	want = clampi(want, 0, maxi(0, idle_now - 3))
	_try(plan, {Rules.MILL_WORKERS_ID: want, Rules.MILL_RESERVE_ID: reserve})
	var keep: int = 0
	if int(upgrades["eligible"]) > 0 or open.has(Rules.UPGRADE_KIND):
		keep = 16
	if places > 0:
		_try(plan, _plank_order("export", keep, 12, "normal", 7))
	else:
		_try(plan, _plank_order("off", PlankMarket.DEFAULT_RESERVE, 12, "normal", 0))
	_cover_all(plan, slot)


## Buys raw Wood, mills everything it can and sells every Plank.
static func _processing(plan: Variant, slot: Variant) -> void:
	var town: Variant = slot.town
	var month: int = town.month
	if int(town.month) >= 4:
		_commission(plan, slot, Rules.SAWMILL_KIND, 3)
		_commission(plan, slot, Rules.UPGRADE_KIND, 3)
	_try(plan, {Rules.MILL_WORKERS_ID: 0, Rules.MILL_COVER_ID: 0})
	P13Strategy._adaptive(plan, slot)
	var places: int = plan.get_mill_places()
	var idle_now: int = int(plan.get_unassigned())
	_try(plan, {Rules.MILL_WORKERS_ID: mini(places, maxi(0, idle_now)), Rules.MILL_RESERVE_ID: [0, 10, 40][month % 3]})
	var edits := {}
	edits[MarketRules.choice_id("wood", "side")] = "import"
	edits[MarketRules.choice_id("wood", "reserve")] = [60, 200, 1000][month % 3]
	edits[MarketRules.choice_id("wood", "limit")] = [8, 12, 1000][(month + 1) % 3]
	edits[MarketRules.choice_id("wood", "priority")] = ["high", "normal", "low"][month % 3]
	edits[MarketRules.choice_id("wood", "price")] = [0, 8, 12][(month + 2) % 3]
	_try(plan, edits)
	_try(plan, _plank_order("export", [0, 4, 30][month % 3], [12, 1000, 6][(month + 1) % 3], ["high", "normal", "low"][(month + 1) % 3],
		[0, 6, 9][month % 3]))
	_cover_all(plan, slot)
