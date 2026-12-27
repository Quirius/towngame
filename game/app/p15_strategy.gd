class_name P15Strategy
extends RefCounted
## Deterministic scripted players for the P15 calibration, the replay
## diagnostic and the tests. Each strategy only edits a real P15Plan through
## its public commands (a rejected edit is skipped, never forced), reads only
## what the player sees (the committed slot and the exact forecast) and never
## draws from a stream, so its Seals go through the real P15 resolver.
##   P13/P14 players  naive, taxfarm_closed, adaptive, max_legacy, market,
##                production, ... are played on their P14 twin and
##                transplanted onto P15 with every P15 choice left as
##                committed (see P15ReplayDiagnostic.twin_choices): the
##                no-new-feature, no-debt identity.
##   research     the P14 production player who also studies: one Scholar's
##                Hall once the town is secure and funded, scholars from idle
##                adults while there is something to research, a discovery
##                commissioned only when the treasury holds its up-front Coin
##                and half its work cost, research paused while the treasury
##                is more than DEBT_PAUSE in debt, and every unlocked
##                institution built once (Granary upgrades when the Food store
##                is filling, Irrigation works per Farm, one Infirmary).
##   debt         the stress player for the treasury: low initial taxes, a Hall as
##                soon as one can start, every scholar place staffed, every
##                discovery commissioned at once and never paused, a Food
##                import order every month (refused while in debt) and Wood
##                exports from full stores (repayment by trade).
const Month := preload("res://domain/p15_month.gd")
const Rules := preload("res://domain/p15_rules.gd")
const MarketRules := preload("res://domain/p13_market.gd")
const P14Strategy := preload("res://app/p14_strategy.gd")
const P13Strategy := preload("res://app/p13_strategy.gd")
const P3 := preload("res://domain/p3_rules.gd")

const RESEARCH_NAMES: Array[String] = ["research", "debt"]
const DEBT_PAUSE := 8
const RESEARCH_ORDER: Array[String] = ["granaries", "irrigation", "infirmary"]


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


static func _busy(plan: Variant) -> bool:
	return plan.has_pending_commission() or plan.has_pending_research()


## A new project of kind with up to workers builders from the idle adults.
static func _commission(plan: Variant, slot: Variant, kind: String, workers: int = 0) -> bool:
	if _busy(plan):
		return false
	if not Rules.commission_blockers(slot.town.to_opening(), slot.town.fixture_inputs, kind).is_empty():
		return false
	var max_workers: int = slot.town.fixture_inputs["project_kinds"][kind]["max_workers"]
	var idle: int = maxi(0, int(plan.get_unassigned()))
	return _try(plan, {Rules.COMMISSION_PREFIX + "kind": kind, Rules.COMMISSION_PREFIX + "workers": mini(workers, mini(max_workers, idle))})


static func _research_commission(plan: Variant, slot: Variant, id: String) -> bool:
	if _busy(plan):
		return false
	if not Rules.research_blockers(slot.town.to_opening(), slot.town.fixture_inputs, id).is_empty():
		return false
	return _try(plan, {Rules.RESEARCH_COMMISSION_ID: id, Rules.RESEARCH_FOCUS_ID: id})


## A discovery that can still be commissioned and is worth it, in order.
static func _next_discovery(slot: Variant) -> String:
	var opening: Dictionary = slot.town.to_opening()
	for id in RESEARCH_ORDER:
		if Rules.research_blockers(opening, slot.town.fixture_inputs, id).is_empty():
			return id
	return Rules.NO_DISCOVERY


## Cover for every sick worker from the exact P15 forecast.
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
			_debt(plan, slot)
		_:
			_research(plan, slot)
	return plan


## The unlocked institutions, each once where it helps (one action point).
@warning_ignore("integer_division")
static func _institutions(plan: Variant, slot: Variant) -> void:
	var town: Variant = slot.town
	var opening: Dictionary = town.to_opening()
	var open := _open_kinds(slot)
	var storage: Dictionary = town.storage_capacity()
	if Rules.is_discovered(opening, "granaries") and not open.has(Rules.GRANARY_UPGRADE_KIND) \
			and int(town.stocks["food"]) * 100 >= int(storage["food"]) * 60:
		_commission(plan, slot, Rules.GRANARY_UPGRADE_KIND, 3)
	if Rules.is_discovered(opening, "irrigation") and not open.has(Rules.IRRIGATION_KIND):
		_commission(plan, slot, Rules.IRRIGATION_KIND, 3)
	if Rules.is_discovered(opening, "infirmary") and int(town.buildings[Rules.INFIRMARY_KIND]) == 0 and not open.has(Rules.INFIRMARY_KIND):
		_commission(plan, slot, Rules.INFIRMARY_KIND, 3)


## Scholars from the idle adults (keeping keep_idle free) while there is
## something to research.
static func _staff_scholars(plan: Variant, want: int, keep_idle: int) -> void:
	var places: int = plan.get_scholar_places()
	var idle: int = int(plan.get_unassigned())
	var n: int = clampi(want, 0, mini(places, maxi(0, idle - keep_idle)))
	_try(plan, {Rules.SCHOLARS_ID: n})


@warning_ignore("integer_division")
static func _research(plan: Variant, slot: Variant) -> void:
	var town: Variant = slot.town
	var people := _people(slot)
	var heat_winter: int = P3.ceil_div(people * 10 * 200, 10000)
	var food_need: int = P3.ceil_div(people * 45, 100)
	var stocks: Dictionary = town.stocks
	var coin: int = stocks["coin"]
	_try(plan, {Rules.SCHOLARS_ID: 0, Rules.SCHOLAR_COVER_ID: 0})
	_institutions(plan, slot)
	var secure: bool = int(stocks["food"]) >= food_need * 2 and int(stocks["wood"]) >= heat_winter * 2 and int(town.month) >= 6
	var hall_cost: int = Rules.next_cost(town.to_opening(), town.fixture_inputs, Rules.HALL_KIND)["upfront"]["coin"]
	if secure and int(town.buildings[Rules.HALL_KIND]) == 0 and not _open_kinds(slot).has(Rules.HALL_KIND) and coin >= hall_cost + 10:
		_commission(plan, slot, Rules.HALL_KIND, 3)
	var active: String = town.research["active"]
	var paused: String = Rules.NO_DISCOVERY
	for id in Rules.DISCOVERY_IDS:
		var d: Dictionary = town.research["discoveries"][id]
		if d["funded"] and int(d["done"]) == 0 and id != active:
			paused = id
	if active != Rules.NO_DISCOVERY:
		if coin < -DEBT_PAUSE:
			_try(plan, {Rules.RESEARCH_FOCUS_ID: Rules.NO_DISCOVERY})
	elif paused != Rules.NO_DISCOVERY:
		if coin >= 0:
			_try(plan, {Rules.RESEARCH_FOCUS_ID: paused})
	else:
		var next := _next_discovery(slot)
		if next != Rules.NO_DISCOVERY:
			var spec: Dictionary = Rules.discovery_spec(town.fixture_inputs, next)
			if coin >= int(spec["coin_upfront"]) + int(spec["work"]) * int(spec["coin_unit"]) / 2:
				_research_commission(plan, slot, next)
	P14Strategy._production(plan, slot)
	if plan.get_research_focus() != Rules.NO_DISCOVERY:
		_staff_scholars(plan, plan.get_scholar_places(), 1)
	_cover_all(plan, slot)


@warning_ignore("integer_division")
static func _debt(plan: Variant, slot: Variant) -> void:
	var town: Variant = slot.town
	var month: int = town.month
	var storage: Dictionary = town.storage_capacity()
	var people := _people(slot)
	var food_need: int = P3.ceil_div(people * 45, 100)
	_try(plan, {Rules.SCHOLARS_ID: 0, Rules.SCHOLAR_COVER_ID: 0})
	_institutions(plan, slot)
	if month >= 3 and int(town.buildings[Rules.HALL_KIND]) == 0 and not _open_kinds(slot).has(Rules.HALL_KIND):
		_commission(plan, slot, Rules.HALL_KIND, 4)
	if town.research["active"] == Rules.NO_DISCOVERY:
		_research_commission(plan, slot, _next_discovery(slot))
	P13Strategy._adaptive(plan, slot)
	# Stress the budget through real purchases and low tax while researching.
	# Once arrears occur, switch to export proceeds and tax repayment.
	var debt: bool = int(town.stocks["coin"]) < 0
	var researching: bool = plan.get_research_focus() != Rules.NO_DISCOVERY
	P13Strategy._stance(plan, "taxation", "very_low" if not debt and (month <= 6 or researching) else "high")
	var edits := {}
	edits.merge(P13Strategy._order("food", "import", food_need, 12, "high", 30))
	if researching and not debt:
		edits.merge(P13Strategy._order("stone", "import", int(storage["stone"]), 12, "high", 0))
		edits.merge(P13Strategy._order("wood", "import", int(storage["wood"]), 12, "normal", 0))
	else:
		edits.merge(P13Strategy._order("stone", "off", 20, 12, "normal", 0))
	if not researching or debt:
		if int(town.stocks["wood"]) * 100 >= int(storage["wood"]) * 60:
			edits.merge(P13Strategy._order("wood", "export", int(storage["wood"]) * 40 / 100, 12, "normal", 0))
		else:
			edits.merge(P13Strategy._order("wood", "off", 20, 12, "normal", 0))
	_try(plan, edits)
	_staff_scholars(plan, plan.get_scholar_places() if researching else 0, 0)
	_cover_all(plan, slot)
