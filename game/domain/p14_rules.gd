class_name P14Rules
extends RefCounted
## P14 Production and Market upgrades (owner-approved P14 packet, 0.14.0).
## Pure and deterministic: no RNG, no storage, no UI.
## docs/P14_PRODUCTION_MARKET_UPGRADES.md is the player-facing statement of
## the same rules; every new coefficient is PROVISIONAL.
##
## P14 is the P13 Regional Market economy plus Planks, the Sawmill and the
## Market upgrade and nothing else. Every P12/P13 helper (_need_step,
## allocate_housing, P13's commission step, P12's project step, the quotes)
## is called unchanged and P12Rules/P13Rules are never modified, so a P14
## month with no Sawmill, no milling workers, no Plank order and no Market
## upgrade gives the P13 month record plus the P14 parts below (strip_wrapper).
##
## Differences from P13 (one simulate() for forecast and Seal):
##   Planks. A fifth stored good outside RESOURCE_IDS: its own stock, ledger
##     and storage (plank_storage_base + Stockyards x plank_storage_bonus; no
##     other storage changes). Never eaten, never burnt for heat.
##   Sawmill. A project kind with no P12 job places and no storage; each
##     finished Sawmill opens mill_jobs persistent Sawmill places from the
##     next month. plan.works.mill_workers is a standing job like the P12 jobs
##     (never filled automatically). Sickness is shared over it like any role
##     (role "sawmill", right after the three jobs), it can be covered from
##     the healthy free adults (plan.works.mill_cover) and it shrinks with the
##     workforce by the same largest remainder.
##   Milling (after imports and every household, home and project step,
##     before exports and taxes):
##       requested = healthy milling workers x mill_rate
##       eligible  = 0 if heating is short this month, else
##                   max(0, Wood now - milling reserve)
##       room      = Plank storage - Planks now
##       made      = min(requested, eligible, room)  (1 Wood -> 1 Plank)
##     Workers used = ceil(made / mill_rate) count as working; the others
##     wait (resting, idle tax). New Planks can be sold the same month and
##     used for construction from the next month.
##   Wood export floor. With a Sawmill standing, a Wood export keeps
##     max(its reserve, the milling reserve).
##   Market upgrade. A project kind: one per finished Market, never more
##     upgrades (finished + open) than finished Markets; Planks up front and
##     per work unit. Each finished upgrade adds upgrade_capacity_bonus trade
##     units from the next month. A cancelled upgrade frees its Market and
##     returns nothing.
##   Plank trade. The Plank order joins P13's import and export steps
##     (P14Market) and shares their trade capacity.
##   Ledger. P13's identity, with Wood also - milled; Planks: closing =
##     opening + bought + produced - sold - project up-front - project work -
##     overflow.
const P3 := preload("res://domain/p3_rules.gd")
const P4 := preload("res://domain/p4_rules.gd")
const P12 := preload("res://domain/p12_rules.gd")
const P13 := preload("res://domain/p13_rules.gd")
const Market := preload("res://domain/p13_market.gd")
const PMarket := preload("res://domain/p14_market.gd")
const Wire := preload("res://domain/p4_wire.gd")

const RULES_ID := "p14_production_v1"
const RESOURCE_IDS := P13.RESOURCE_IDS
const STORED := P13.STORED
const JOB_IDS := P13.JOB_IDS
const NEED_IDS := P13.NEED_IDS
const NEED_RESOURCES := P13.NEED_RESOURCES
const PRIORITIES := P13.PRIORITIES
const HOUSING_STEP := P13.HOUSING_STEP
const NEED_STEP_PREFIX := P13.NEED_STEP_PREFIX
const COMMISSION_STEP := P13.COMMISSION_STEP
const NO_KIND := P13.NO_KIND
const IDLE_ROLE := P13.IDLE_ROLE
const NO_JOB := P13.NO_JOB
const WORKING_GROUP := P13.WORKING_GROUP
const ASSIGN_PREFIX := P13.ASSIGN_PREFIX
const COVER_PREFIX := P13.COVER_PREFIX
const COMMISSION_PREFIX := P13.COMMISSION_PREFIX
const SUBPAGE_COMMISSION := P13.SUBPAGE_COMMISSION
const SUBPAGE_PROJECTS := P13.SUBPAGE_PROJECTS
const SUBPAGE_PROTECTION := P13.SUBPAGE_PROTECTION
const SUBPAGE_WORKFORCE := P13.SUBPAGE_WORKFORCE
const SUBPAGE_COVER := P13.SUBPAGE_COVER
const SUBPAGE_MARKET := P13.SUBPAGE_MARKET
const STATUS_NONE := P13.STATUS_NONE
const STATUS_BLOCKED := P13.STATUS_BLOCKED
const STATUS_CANCELLED := P13.STATUS_CANCELLED
const STATUS_PAUSED := P13.STATUS_PAUSED
const STATUS_STALLED := P13.STATUS_STALLED
const STATUS_PROGRESSED := P13.STATUS_PROGRESSED
const STATUS_COMPLETED := P13.STATUS_COMPLETED
const RESOURCE_LABELS := P13.RESOURCE_LABELS
const JOB_LABELS := P13.JOB_LABELS
const NEED_LABELS := P13.NEED_LABELS
const STOCK_MAX := P13.STOCK_MAX
const PROJECT_SEQ_MAX := P13.PROJECT_SEQ_MAX
const MAX_ACTIVE_PROJECTS := P13.MAX_ACTIVE_PROJECTS
const ACTION_POINTS_PER_MONTH := P13.ACTION_POINTS_PER_MONTH
const PROJECT_WORKERS_MAX := P13.PROJECT_WORKERS_MAX
const UPFRONT_COST_MAX := P13.UPFRONT_COST_MAX
const UNIT_COST_MAX := P13.UNIT_COST_MAX
const GROWTH_PCT_MAX := P13.GROWTH_PCT_MAX
const BASE_WORK_UNITS_MAX := P13.BASE_WORK_UNITS_MAX
const MARKET_KIND := P13.MARKET_KIND
const MARKET_LEDGER_KEYS := P13.MARKET_LEDGER_KEYS

const PLANKS := PMarket.PLANKS
const SAWMILL_KIND := "sawmill"
const UPGRADE_KIND := "market_upgrade"
const NEW_KINDS: Array[String] = ["market_upgrade", "sawmill"]
const PROJECT_KIND_IDS: Array[String] = ["farm", "granary", "logging_camp", "market", "market_upgrade", "quarry", "sawmill", "stockyard"]
const DISPLAY_KINDS: Array[String] = ["farm", "logging_camp", "quarry", "granary", "stockyard", "market", "sawmill", "market_upgrade"]
const KIND_LABELS := {"farm": "Farm", "granary": "Granary", "logging_camp": "Logging camp", "market": "Market", "market_upgrade": "Market upgrade",
	"quarry": "Quarry", "sawmill": "Sawmill", "stockyard": "Stockyard"}
const KIND_PLURALS := {"farm": "Farms", "granary": "Granaries", "logging_camp": "Logging camps", "market": "Markets",
	"market_upgrade": "Market upgrades", "quarry": "Quarries", "sawmill": "Sawmills", "stockyard": "Stockyards"}
const KIND_ICONS := {"farm": "food", "granary": "food", "logging_camp": "wood", "market": "coin", "market_upgrade": "coin", "quarry": "stone",
	"sawmill": "planks", "stockyard": "stone"}
## The Sawmill role id (cover, sickness, workforce shrink) and its choices.
const MILL_ROLE := "sawmill"
const MILL_WORKERS_ID := "sawmill_workers"
const MILL_COVER_ID := "sawmill_cover"
const MILL_RESERVE_ID := "sawmill_reserve"
const MILL_IDS: Array[String] = ["sawmill_cover", "sawmill_reserve", "sawmill_workers"]
const MILL_RESERVE_MAX := 100000
const MILL_JOBS_MAX := 1000
const MILL_RATE_MAX := 1000
const DEFAULT_MILL_RESERVE := 20
const MILL_REASON_LABELS := {
	"no_mill": "no Sawmill is finished",
	"no_workers": "no Sawmill workers",
	"sick": "sick Sawmill workers",
	"households": "heating is short this month",
	"reserve": "the Wood reserve",
	"input": "not enough Wood",
	"storage": "Plank storage is full",
}


# --- Ids and labels -------------------------------------------------------------

static func is_storage(kind: String) -> bool:
	return P13.is_storage(kind)


static func is_market(kind: String) -> bool:
	return kind == MARKET_KIND


static func is_sawmill(kind: String) -> bool:
	return kind == SAWMILL_KIND


static func is_upgrade(kind: String) -> bool:
	return kind == UPGRADE_KIND


static func project_label(kind: String, id: String) -> String:
	return "%s #%d" % [KIND_LABELS.get(kind, kind), P12.project_seq(id)]


static func result_label(result: Dictionary) -> String:
	if result["new"] and result["status"] == STATUS_BLOCKED:
		return "New " + str(KIND_LABELS.get(result["kind"], result["kind"]))
	return project_label(result["kind"], result["id"])


# --- Plan choices -----------------------------------------------------------------
#
# P13's choices plus the Plank order (trade_planks_<field>) and the Sawmill's
# standing workers, its cover request and the milling reserve.

static func choice_ids(project_ids: Array) -> Array[String]:
	var ids := P13.choice_ids(project_ids)
	ids.append_array(PMarket.choice_ids())
	ids.append_array(MILL_IDS)
	ids.sort()
	return ids


static func subpage_ids() -> Array[String]:
	return P13.subpage_ids()


## ["trade", "planks", field], ["mill", field] or P13Rules.parse_choice.
static func parse_choice(id: Variant) -> Array:
	var field := PMarket.parse_choice(id)
	if not field.is_empty():
		return ["trade", PLANKS, field]
	if typeof(id) == TYPE_STRING and MILL_IDS.has(id):
		return ["mill", (id as String).substr(MILL_ROLE.length() + 1)]
	return P13.parse_choice(id)


static func subpage_of(id: String) -> String:
	if not PMarket.parse_choice(id).is_empty() or id == MILL_RESERVE_ID:
		return SUBPAGE_MARKET
	if id == MILL_WORKERS_ID:
		return SUBPAGE_WORKFORCE
	if id == MILL_COVER_ID:
		return SUBPAGE_COVER
	return P13.subpage_of(id)


static func is_valid_choice_value(id: Variant, value: Variant) -> bool:
	var spec := parse_choice(id)
	if spec.is_empty():
		return false
	if spec[0] == "trade":
		return Market.is_valid_field(spec[2], value)
	if spec[0] == "mill":
		var top: int = MILL_RESERVE_MAX if spec[1] == "reserve" else P12.JOB_CAPACITY_MAX
		return typeof(value) == TYPE_INT and value >= 0 and value <= top
	if spec[0] == "commission" and spec[1] == "kind":
		return typeof(value) == TYPE_STRING and (value == NO_KIND or PROJECT_KIND_IDS.has(value))
	return P13.is_valid_choice_value(id, value)


## P13's baseline values plus the committed Plank order, Sawmill workers and
## milling reserve (no cover).
static func baseline_choices(assignments: Dictionary, projects: Array, orders: Dictionary, works: Dictionary) -> Dictionary:
	var values := P13.baseline_choices(assignments, projects, orders)
	values.merge(PMarket.choices_of(works["plank_order"]))
	values[MILL_WORKERS_ID] = works["mill_workers"]
	values[MILL_COVER_ID] = 0
	values[MILL_RESERVE_ID] = works["mill_reserve"]
	return values


static func validate_choices(choices: Variant, project_ids: Array) -> Array[String]:
	var errors: Array[String] = []
	if typeof(choices) != TYPE_DICTIONARY:
		errors.append("choices: expected a dictionary")
		return errors
	var d: Dictionary = choices
	var ids := choice_ids(project_ids)
	for id in d:
		if typeof(id) != TYPE_STRING or not ids.has(id):
			errors.append("choices: unknown id '%s'" % [id])
	for id in ids:
		if not d.has(id):
			errors.append("choices: missing id '%s'" % id)
		elif not is_valid_choice_value(id, d[id]):
			errors.append("choices: invalid value for '%s'" % id)
	return errors


static func plan_from_choices(choices: Dictionary, project_ids: Array) -> Dictionary:
	var plan := P13.plan_from_choices(choices, project_ids)
	plan["works"] = {"mill_cover": choices[MILL_COVER_ID], "mill_reserve": choices[MILL_RESERVE_ID], "mill_workers": choices[MILL_WORKERS_ID],
		"plank_order": PMarket.order_from_choices(choices)}
	return plan


# --- Schemas --------------------------------------------------------------------

static func buildings_schema() -> Dictionary:
	var schema := {}
	for kind in PROJECT_KIND_IDS:
		schema[kind] = "nat"
	return schema


static func works_inputs_schema() -> Dictionary:
	return {"mill_jobs": "nat", "mill_rate": "nat", "plank_storage_base": "nat", "plank_storage_bonus": "nat", "upgrade_capacity_bonus": "nat",
		"upgrade_plank_unit": "nat", "upgrade_plank_upfront": "nat"}


static func inputs_schema() -> Dictionary:
	var schema := P13.inputs_schema()
	var kinds := {}
	for kind in PROJECT_KIND_IDS:
		kinds[kind] = P12.kind_schema()
	schema["project_kinds"] = kinds
	schema["works"] = works_inputs_schema()
	return schema


static func projects_schema() -> Array:
	return P12.projects_schema()


## founded: buildings a fixed opening starts with (the Production challenge's
## Market and Sawmill; all 0 in Normal). They count as built for every rule
## (tiers, capacity, upgrades) but were never commissioned, so the opening
## bookkeeping (completed + open <= commissioned) leaves them out.
static func works_opening_schema() -> Dictionary:
	return {"founded": buildings_schema(), "mill_reserve": "nat", "mill_workers": "nat", "plank_momentum": "int", "plank_order": Market.order_schema(),
		"planks": "nat"}


static func works_plan_schema() -> Dictionary:
	return {"mill_cover": "nat", "mill_reserve": "nat", "mill_workers": "nat", "plank_order": Market.order_schema()}


static func opening_schema() -> Dictionary:
	var schema := P13.opening_schema()
	schema["buildings"] = buildings_schema()
	schema["works"] = works_opening_schema()
	return schema


static func plan_schema() -> Dictionary:
	var schema := P13.plan_schema()
	schema["works"] = works_plan_schema()
	return schema


# --- Validation -----------------------------------------------------------------

## The P13 inputs without the P14 kinds and the works block.
static func p13_inputs(inputs: Dictionary) -> Dictionary:
	var out: Dictionary = inputs.duplicate(true)
	out.erase("works")
	for kind in NEW_KINDS:
		(out["project_kinds"] as Dictionary).erase(kind)
	return out


static func validate_inputs(inputs: Variant) -> Array[String]:
	var errors: Array[String] = []
	if typeof(Wire.to_wire(inputs, inputs_schema(), "fixture_inputs", errors)) == TYPE_NIL:
		return errors
	errors.append_array(P13.validate_inputs(p13_inputs(inputs)))
	for kind in NEW_KINDS:
		var spec: Dictionary = inputs["project_kinds"][kind]
		var path := "fixture_inputs.project_kinds.%s" % kind
		if spec["job"] != NO_JOB or spec["capacity_bonus"] != 0:
			errors.append("%s: no P12 job places (Sawmill places are its own)" % path)
		for r in STORED:
			if spec["storage_bonus"][r] != 0:
				errors.append("%s.storage_bonus.%s: no storage" % [path, r])
		for r in RESOURCE_IDS:
			if spec["upfront_cost"][r] > UPFRONT_COST_MAX or spec["unit_cost"][r] > UNIT_COST_MAX:
				errors.append("%s: cost of %s out of range" % [path, r])
		if spec["work_units"] < 1 or spec["work_units"] > BASE_WORK_UNITS_MAX:
			errors.append("%s.work_units: must be 1..%d" % [path, BASE_WORK_UNITS_MAX])
		if spec["max_workers"] < 1 or spec["max_workers"] > PROJECT_WORKERS_MAX:
			errors.append("%s.max_workers: must be 1..%d" % [path, PROJECT_WORKERS_MAX])
		if spec["growth_pct"] > GROWTH_PCT_MAX:
			errors.append("%s.growth_pct: above %d" % [path, GROWTH_PCT_MAX])
	var w: Dictionary = inputs["works"]
	if w["mill_jobs"] < 1 or w["mill_jobs"] > MILL_JOBS_MAX or w["mill_rate"] < 1 or w["mill_rate"] > MILL_RATE_MAX:
		errors.append("fixture_inputs.works: Sawmill jobs and rate must be 1..%d" % MILL_JOBS_MAX)
	if w["plank_storage_base"] > P12.STORAGE_MAX or w["plank_storage_bonus"] > P12.STORAGE_MAX:
		errors.append("fixture_inputs.works: Plank storage above %d" % P12.STORAGE_MAX)
	if w["upgrade_capacity_bonus"] > Market.CAPACITY_MAX or w["upgrade_plank_upfront"] > UPFRONT_COST_MAX or w["upgrade_plank_unit"] > UNIT_COST_MAX:
		errors.append("fixture_inputs.works: Market upgrade values out of range")
	return errors


static func validate_modifiers(modifiers: Variant) -> Array[String]:
	return P12.validate_modifiers(modifiers)


# --- Capacity, storage and costs --------------------------------------------------

static func job_capacity(inputs: Dictionary, buildings: Dictionary) -> Dictionary:
	return P12.job_capacity(inputs, buildings)


static func storage_capacity(inputs: Dictionary, buildings: Dictionary) -> Dictionary:
	return P12.storage_capacity(inputs, buildings)


## Plank storage: the base plus each finished Stockyard's Plank bonus.
static func plank_storage(inputs: Dictionary, buildings: Dictionary) -> int:
	return int(inputs["works"]["plank_storage_base"]) + int(buildings.get("stockyard", 0)) * int(inputs["works"]["plank_storage_bonus"])


## Sawmill places: each finished Sawmill opens mill_jobs.
static func mill_places(inputs: Dictionary, buildings: Dictionary) -> int:
	return int(buildings.get(SAWMILL_KIND, 0)) * int(inputs["works"]["mill_jobs"])


## P13's trade capacity plus every finished Market upgrade.
static func trade_capacity(inputs: Dictionary, buildings: Dictionary) -> int:
	return Market.capacity(inputs, buildings) + int(buildings.get(UPGRADE_KIND, 0)) * int(inputs["works"]["upgrade_capacity_bonus"])


static func cost_at(inputs: Dictionary, kind: String, tier: int) -> Dictionary:
	return P12.cost_at(inputs, kind, tier)


static func next_cost(opening: Dictionary, inputs: Dictionary, kind: String) -> Dictionary:
	return P12.cost_at(inputs, kind, P12.tier_of(opening, kind))


## Plank cost of kind at tier {upfront (scaled like every up-front cost), unit}.
static func plank_cost_at(inputs: Dictionary, kind: String, tier: int) -> Dictionary:
	if not is_upgrade(kind):
		return {"unit": 0, "upfront": 0}
	var scale := P12.scale_pct(inputs["project_kinds"][kind], tier)
	return {"unit": int(inputs["works"]["upgrade_plank_unit"]), "upfront": P3.ceil_div(int(inputs["works"]["upgrade_plank_upfront"]) * scale, 100)}


static func next_plank_cost(opening: Dictionary, inputs: Dictionary, kind: String) -> Dictionary:
	return plank_cost_at(inputs, kind, P12.tier_of(opening, kind))


## Market upgrades of the opening: {markets (finished), upgraded (finished
## upgrades), queued (open upgrade projects), eligible (Markets left)}.
static func upgrade_counts(opening: Dictionary) -> Dictionary:
	var queued := 0
	for p in opening["projects"]:
		if p["kind"] == UPGRADE_KIND:
			queued += 1
	var markets: int = opening["buildings"].get(MARKET_KIND, 0)
	var upgraded: int = opening["buildings"].get(UPGRADE_KIND, 0)
	return {"eligible": maxi(0, markets - upgraded - queued), "markets": markets, "queued": queued, "upgraded": upgraded}


static func validate_works(works: Variant, inputs: Dictionary, buildings: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	if typeof(Wire.to_wire(works, works_opening_schema(), "works", errors)) == TYPE_NIL:
		return errors
	errors.append_array(PMarket.validate_order(works["plank_order"]))
	errors.append_array(PMarket.validate_momentum(works["plank_momentum"]))
	if int(works["mill_reserve"]) > MILL_RESERVE_MAX:
		errors.append("works.mill_reserve: above %d" % MILL_RESERVE_MAX)
	if int(works["mill_workers"]) > mill_places(inputs, buildings):
		errors.append("Sawmill jobs: %d workers assigned but only %d places" % [works["mill_workers"], mill_places(inputs, buildings)])
	if int(works["planks"]) > plank_storage(inputs, buildings) or int(works["planks"]) > STOCK_MAX:
		errors.append("works.planks: %d is above the Plank storage %d" % [works["planks"], plank_storage(inputs, buildings)])
	for kind in PROJECT_KIND_IDS:
		if int(works["founded"][kind]) > int(buildings[kind]):
			errors.append("works.founded.%s: more founding buildings than buildings" % kind)
	return errors


## P13Rules.validate_opening with the eight kinds, the Plank stock, the
## Sawmill workers and the Market upgrade limit.
static func validate_opening(opening: Variant, inputs: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	if typeof(Wire.to_wire(opening, opening_schema(), "opening", errors)) == TYPE_NIL:
		return errors
	errors.append_array(P3.validate_stocks(opening["stocks"]))
	errors.append_array(P3.validate_housing_units(opening["housing_units"]))
	errors.append_array(P3.validate_population(opening["population"]))
	errors.append_array(Market.validate_orders(opening["market_orders"]))
	errors.append_array(Market.validate_momentum(opening["market_momentum"]))
	if not errors.is_empty():
		return errors
	var month: int = opening["month"]
	if month < 1:
		errors.append("month must be >= 1")
		return errors
	if opening["hardship_streak"] > month - 1:
		errors.append("hardship_streak must be 0..month - 1")
	var next_seq: int = opening["next_project_seq"]
	if next_seq < 1 or next_seq > PROJECT_SEQ_MAX + 1:
		errors.append("next_project_seq: must be 1..%d" % (PROJECT_SEQ_MAX + 1))
	elif next_seq - 1 > month - 1:
		errors.append("next_project_seq: more projects than sealed months (one action point per month)")
	for kind in PROJECT_KIND_IDS:
		if opening["buildings"][kind] > PROJECT_SEQ_MAX:
			errors.append("buildings.%s: above %d" % [kind, PROJECT_SEQ_MAX])
	if not errors.is_empty():
		return errors
	var storage := storage_capacity(inputs, opening["buildings"])
	for r in STORED:
		if opening["stocks"][r] > storage[r]:
			errors.append("stocks.%s: %d is above the storage capacity %d" % [r, opening["stocks"][r], storage[r]])
			return errors
	errors.append_array(validate_works(opening["works"], inputs, opening["buildings"]))
	if not errors.is_empty():
		return errors
	var built := 0
	for kind in PROJECT_KIND_IDS:
		built += int(opening["buildings"][kind]) - int(opening["works"]["founded"][kind])
	var projects: Array = opening["projects"]
	var previous_seq := 0
	var previous_month := 0
	for p in projects:
		var seq := P12.project_seq(p["id"])
		if seq < 1 or seq <= previous_seq or seq >= next_seq:
			errors.append("projects: ids must be project numbers in increasing order below next_project_seq")
			return errors
		if not PROJECT_KIND_IDS.has(p["kind"]):
			errors.append("projects.%s: unknown kind" % p["id"])
			return errors
		var spec: Dictionary = inputs["project_kinds"][p["kind"]]
		if not PRIORITIES.has(p["priority"]):
			errors.append("projects.%s: unknown priority" % p["id"])
		if p["tier"] > PROJECT_SEQ_MAX or p["work_units"] != int(cost_at(inputs, p["kind"], p["tier"])["work_units"]):
			errors.append("projects.%s: locked work units do not match its tier" % p["id"])
		elif p["progress"] >= p["work_units"]:
			errors.append("projects.%s: an open project cannot be complete" % p["id"])
		if p["workers"] > spec["max_workers"]:
			errors.append("projects.%s: more workers than the kind allows" % p["id"])
		var commissioned: int = p["commissioned_month"]
		if commissioned < 1 or commissioned > month - 1 or commissioned <= previous_month:
			errors.append("projects.%s: commission month must be an earlier sealed month, one project per month" % p["id"])
		if not errors.is_empty():
			return errors
		previous_seq = seq
		previous_month = commissioned
	if built + projects.size() > next_seq - 1:
		errors.append("buildings: more completed and open projects than were ever commissioned")
		return errors
	var upgrades := upgrade_counts(opening)
	if int(upgrades["upgraded"]) + int(upgrades["queued"]) > int(upgrades["markets"]):
		errors.append("Market upgrades: %d finished and %d open but only %d Markets" % [upgrades["upgraded"], upgrades["queued"], upgrades["markets"]])
		return errors
	var capacity := job_capacity(inputs, opening["buildings"])
	var total: int = opening["works"]["mill_workers"]
	for job in JOB_IDS:
		var count: int = opening["assignments"][job]
		if count > capacity[job]:
			errors.append("%s jobs: %d workers assigned but only %d places" % [JOB_LABELS[job], count, capacity[job]])
			return errors
		total += count
	for p in projects:
		total += int(p["workers"])
	if total > int(opening["population"][WORKING_GROUP]):
		errors.append("workers: %d assigned but only %d adults available" % [total, opening["population"][WORKING_GROUP]])
	return errors


## Reasons a project of kind cannot be commissioned from the opening (empty =
## eligible): the opening stock (Planks included) must hold the whole up-front
## cost of its tier, and an upgrade needs a finished Market not yet upgraded
## or queued.
static func commission_blockers(opening: Dictionary, inputs: Dictionary, kind: String) -> Array[String]:
	var reasons: Array[String] = []
	if not PROJECT_KIND_IDS.has(kind):
		reasons.append("unknown project kind '%s'" % kind)
		return reasons
	var label: String = KIND_LABELS[kind]
	if (opening["projects"] as Array).size() >= MAX_ACTIVE_PROJECTS:
		reasons.append("%s: at most %d projects can be open at once" % [label, MAX_ACTIVE_PROJECTS])
	if opening["next_project_seq"] > PROJECT_SEQ_MAX:
		reasons.append("%s: no project numbers are left" % label)
	if is_upgrade(kind):
		var counts := upgrade_counts(opening)
		if int(counts["eligible"]) < 1:
			if int(counts["markets"]) == 0:
				reasons.append("Market upgrade: it needs a finished Market")
			else:
				reasons.append("Market upgrade: all %d finished Markets are already upgraded or queued (%d done, %d queued)" % [counts["markets"],
					counts["upgraded"], counts["queued"]])
	var cost: Dictionary = next_cost(opening, inputs, kind)["upfront"]
	for r in RESOURCE_IDS:
		if opening["stocks"][r] < cost[r]:
			reasons.append("%s needs %d %s up front; only %d in store at the start of the month" % [label, cost[r], r, opening["stocks"][r]])
	var planks: int = next_plank_cost(opening, inputs, kind)["upfront"]
	if int(opening["works"]["planks"]) < planks:
		reasons.append("%s needs %d planks up front; only %d in store at the start of the month" % [label, planks, opening["works"]["planks"]])
	return reasons


static func validate_plan(opening: Dictionary, inputs: Dictionary, plan: Variant) -> Array[String]:
	var errors: Array[String] = []
	if typeof(Wire.to_wire(plan, plan_schema(), "plan", errors)) == TYPE_NIL:
		return errors
	errors.append_array(Market.validate_orders(plan["market_orders"]))
	errors.append_array(PMarket.validate_order(plan["works"]["plank_order"]))
	if not errors.is_empty():
		return errors
	var committed: Array = opening["projects"]
	var planned: Array = plan["projects"]
	if planned.size() != committed.size():
		errors.append("plan: projects do not match the committed projects")
		return errors
	for i in planned.size():
		if planned[i]["id"] != committed[i]["id"]:
			errors.append("plan: projects do not match the committed projects")
			return errors
	var capacity := job_capacity(inputs, opening["buildings"])
	for job in JOB_IDS:
		var count: int = plan["assignments"][job]
		if count > capacity[job]:
			errors.append("%s jobs: %d workers assigned but only %d places" % [JOB_LABELS[job], count, capacity[job]])
		if plan["covers"][job] > count:
			errors.append("%s jobs: cover for %d sick but only %d are assigned" % [JOB_LABELS[job], plan["covers"][job], count])
	var works: Dictionary = plan["works"]
	var places := mill_places(inputs, opening["buildings"])
	if int(works["mill_workers"]) > places:
		errors.append("Sawmill jobs: %d workers assigned but only %d places" % [works["mill_workers"], places])
	if int(works["mill_cover"]) > int(works["mill_workers"]):
		errors.append("Sawmill jobs: cover for %d sick but only %d are assigned" % [works["mill_cover"], works["mill_workers"]])
	if int(works["mill_reserve"]) > MILL_RESERVE_MAX:
		errors.append("Sawmill: the Wood reserve is above %d" % MILL_RESERVE_MAX)
	for i in planned.size():
		var p: Dictionary = planned[i]
		var label := project_label(committed[i]["kind"], p["id"])
		var spec: Dictionary = inputs["project_kinds"][committed[i]["kind"]]
		if not PRIORITIES.has(p["priority"]):
			errors.append("%s: unknown priority" % label)
		if p["workers"] > spec["max_workers"]:
			errors.append("%s: %d workers but at most %d can work on it" % [label, p["workers"], spec["max_workers"]])
		if p["cancel"] and (p["workers"] != 0 or p["reserve"] or p["cover"] != 0):
			errors.append("%s: a cancelled project keeps no workers, cover or override" % label)
		if p["cover"] > p["workers"]:
			errors.append("%s: cover for %d sick but only %d workers" % [label, p["cover"], p["workers"]])
	var commission: Dictionary = plan["commission"]
	var kind: String = commission["kind"]
	if not PRIORITIES.has(commission["priority"]):
		errors.append("new project: unknown priority")
	if kind == NO_KIND:
		if commission["workers"] != 0 or commission["reserve"] or commission["cover"] != 0:
			errors.append("new project: none is chosen, so it can have no workers, cover or override")
	elif not PROJECT_KIND_IDS.has(kind):
		errors.append("new project: unknown project kind '%s'" % kind)
	else:
		var max_workers: int = inputs["project_kinds"][kind]["max_workers"]
		if commission["workers"] > max_workers:
			errors.append("New %s: %d workers but at most %d can work on it" % [KIND_LABELS[kind], commission["workers"], max_workers])
		if commission["cover"] > commission["workers"]:
			errors.append("New %s: cover for %d sick but only %d workers" % [KIND_LABELS[kind], commission["cover"], commission["workers"]])
		errors.append_array(commission_blockers(opening, inputs, kind))
	if not errors.is_empty():
		return errors
	var total: int = works["mill_workers"]
	for job in JOB_IDS:
		total += int(plan["assignments"][job])
	for p in planned:
		total += int(p["workers"])
	total += int(commission["workers"])
	var adults: int = opening["population"][WORKING_GROUP]
	if total > adults:
		errors.append("workers: %d assigned but only %d adults available" % [total, adults])
	return errors


# --- The Sawmill role in P4/P12's workforce helpers ----------------------------------
#
# With no Sawmill workers each helper is the P4/P12 helper itself (P13
# parity); otherwise the same rule with the Sawmill right after the jobs.

static func absent_shares(opening: Dictionary, plan: Dictionary, absent: int) -> Dictionary:
	var mill: int = plan["works"]["mill_workers"]
	if mill == 0:
		return P4.absent_shares(opening, plan, absent)
	var counts := {}
	var roles := []
	var assigned := 0
	for job in JOB_IDS:
		counts[job] = plan["assignments"][job]
		roles.append(job)
		assigned += int(counts[job])
	counts[MILL_ROLE] = mill
	roles.append(MILL_ROLE)
	assigned += mill
	for p in plan["projects"]:
		counts[p["id"]] = p["workers"]
		roles.append(p["id"])
		assigned += int(p["workers"])
	if plan["commission"]["kind"] != NO_KIND:
		counts[COMMISSION_STEP] = plan["commission"]["workers"]
		roles.append(COMMISSION_STEP)
		assigned += int(plan["commission"]["workers"])
	var idle: int = int(opening["population"][WORKING_GROUP]) - assigned
	if idle < 0:
		return {}
	counts[IDLE_ROLE] = idle
	roles.append(IDLE_ROLE)
	return P3.apportion(counts, roles, absent)


static func allocate_cover(plan: Dictionary, absent: Dictionary, idle_planned: int) -> Dictionary:
	var mill: int = plan["works"]["mill_workers"]
	if mill == 0:
		return P12.allocate_cover(plan, absent, idle_planned)
	var pool: int = idle_planned - int(absent[IDLE_ROLE])
	var left := pool
	var roles := []
	var by_role := {}
	var requested_total := 0
	var applied_total := 0
	var entries := []
	for job in JOB_IDS:
		entries.append([job, int(plan["assignments"][job]), int(plan["covers"][job])])
	entries.append([MILL_ROLE, mill, int(plan["works"]["mill_cover"])])
	for p in plan["projects"]:
		entries.append([p["id"], int(p["workers"]), int(p["cover"])])
	if plan["commission"]["kind"] != NO_KIND:
		entries.append([COMMISSION_STEP, int(plan["commission"]["workers"]), int(plan["commission"]["cover"])])
	for e in entries:
		var role: String = e[0]
		var sick: int = absent[role]
		var applied: int = mini(int(e[2]), mini(sick, left))
		left -= applied
		requested_total += int(e[2])
		applied_total += applied
		by_role[role] = applied
		roles.append({"absent": sick, "applied": applied, "id": role, "planned": e[1], "requested": e[2]})
	return {"applied": applied_total, "by_role": by_role, "pool": pool, "requested": requested_total, "roles": roles,
		"unused": requested_total - applied_total}


## [P12._next_workforce's record, {after, before, reduced}] for the Sawmill.
static func next_workforce(assigned: Dictionary, mill: int, continuing: Array, migration: Dictionary, released: int) -> Array:
	if mill == 0:
		var base := P12._next_workforce(assigned, continuing, migration, released)
		return [] if base.is_empty() else [base, {"after": 0, "before": 0, "reduced": 0}]
	var adults_after: int = migration["population_after"][WORKING_GROUP]
	var counts := {}
	var slots := []
	var kept_before := 0
	for job in JOB_IDS:
		counts[job] = assigned[job]
		slots.append(job)
		kept_before += int(assigned[job])
	counts[MILL_ROLE] = mill
	slots.append(MILL_ROLE)
	kept_before += mill
	for p in continuing:
		counts[p["id"]] = p["workers"]
		slots.append(p["id"])
		kept_before += int(p["workers"])
	var cut := {}
	if kept_before > adults_after:
		cut = P3.apportion(counts, slots, kept_before - adults_after)
		if cut.is_empty():
			return []
	else:
		for slot in slots:
			cut[slot] = 0
	var assigned_after := {}
	var reduced := {}
	var kept_after := 0
	for job in JOB_IDS:
		reduced[job] = cut[job]
		assigned_after[job] = int(assigned[job]) - int(cut[job])
		kept_after += int(assigned_after[job])
	var mill_after: int = mill - int(cut[MILL_ROLE])
	kept_after += mill_after
	var reductions := []
	for p in continuing:
		var before: int = p["workers"]
		p["workers"] = before - int(cut[p["id"]])
		kept_after += int(p["workers"])
		reductions.append({"id": p["id"], "reduced": cut[p["id"]], "workers_after": p["workers"], "workers_before": before})
	var base := {
		"assigned_after": assigned_after, "assigned_before": assigned.duplicate(), "available": adults_after,
		"idle": adults_after - kept_after, "project_reductions": reductions, "reduced": reduced,
		"reduced_total": kept_before - kept_after, "released": released,
	}
	return [base, {"after": mill_after, "before": mill, "reduced": int(cut[MILL_ROLE])}]


# --- Projects with Planks ----------------------------------------------------------------

## P4Rules._work, also limited by and paying Planks per work unit.
@warning_ignore("integer_division")
static func _plank_work(spec: Dictionary, workers: int, progress_before: int, plank_unit: int, available: Dictionary, ledger: Dictionary,
		errors: Array[String]) -> Dictionary:
	var wanted: int = mini(workers, int(spec["work_units"]) - progress_before)
	var capped := workers
	var short := false
	if plank_unit > 0 and int(available[PLANKS]) / plank_unit < wanted:
		capped = int(available[PLANKS]) / plank_unit
		short = true
	var work := P4._work(spec, capped, progress_before, available, ledger, errors)
	if work.is_empty():
		return {}
	work["work_wanted"] = wanted
	if short:
		(work["limited_by"] as Array).append(PLANKS)
	var paid: int = int(work["work_done"]) * plank_unit
	work[PLANKS] = {"available": available[PLANKS], "needed": wanted * plank_unit, "paid": paid}
	available[PLANKS] -= paid
	ledger[PLANKS]["project_work_paid"] += paid
	return work


## P12's project step; a kind with Planks per work unit also pays them.
static func _project_step(committed: Dictionary, planned: Dictionary, inputs: Dictionary, available: Dictionary, ledger: Dictionary,
		errors: Array[String], working: int) -> Dictionary:
	var planks := plank_cost_at(inputs, committed["kind"], committed["tier"])
	if int(planks["unit"]) == 0 and int(planks["upfront"]) == 0:
		return P12._project_step(committed, planned, inputs, available, ledger, errors, working)
	var work := _plank_work(P12.work_spec(inputs, committed), working, committed["progress"], planks["unit"], available, ledger, errors)
	if work.is_empty():
		return {}
	return {
		"blocked_by": [], "commissioned_month": committed["commissioned_month"], "id": committed["id"], "kind": committed["kind"],
		"limited_by": work["limited_by"], "materials": work["materials"], "new": false, "planks": {"upfront": {"available": 0, "needed": 0, "paid": 0},
		"work": work[PLANKS]}, "priority": planned["priority"], "progress_after": work["progress_after"], "progress_before": committed["progress"],
		"reserved": planned["reserve"], "status": P4._work_status(planned["workers"], work["work_done"], work["progress_after"], committed["work_units"]),
		"tier": committed["tier"], "upfront": P4._zero_materials(), "work_done": work["work_done"], "work_units": committed["work_units"],
		"work_wanted": work["work_wanted"], "workers": planned["workers"],
	}


## P13's commission step (goods bought this month never pay the up-front
## cost); a kind with Planks also needs and pays them the same way.
static func _commission_step(opening: Dictionary, inputs: Dictionary, commission: Dictionary, available: Dictionary, ledger: Dictionary,
		errors: Array[String], working: int, after_import: Dictionary) -> Dictionary:
	var kind: String = commission["kind"]
	var cost := next_cost(opening, inputs, kind)
	var planks := plank_cost_at(inputs, kind, cost["tier"])
	if int(planks["unit"]) == 0 and int(planks["upfront"]) == 0:
		return P13._commission_step(opening, inputs, commission, available, ledger, errors, working, after_import)
	var units: int = cost["work_units"]
	var result := {
		"blocked_by": [], "commissioned_month": opening["month"], "id": P12.project_id(opening["next_project_seq"]), "kind": kind,
		"limited_by": [], "materials": P4._zero_materials(), "new": true, "planks": {}, "priority": commission["priority"], "progress_after": 0,
		"progress_before": 0, "reserved": commission["reserve"], "status": STATUS_BLOCKED, "tier": cost["tier"], "upfront": {},
		"work_done": 0, "work_units": units, "work_wanted": 0, "workers": commission["workers"],
	}
	var upfront: Dictionary = cost["upfront"]
	var plank_upfront: int = planks["upfront"]
	var blocked := []
	for r in RESOURCE_IDS:
		if int(available[r]) - P13.imported_left(r, available, ledger, after_import) < int(upfront[r]):
			blocked.append(r)
	if int(available[PLANKS]) - P13.imported_left(PLANKS, available, ledger, after_import) < plank_upfront:
		blocked.append(PLANKS)
	for r in RESOURCE_IDS:
		result["upfront"][r] = {"available": available[r], "needed": upfront[r], "paid": 0 if not blocked.is_empty() else upfront[r]}
	result["planks"] = {"upfront": {"available": available[PLANKS], "needed": plank_upfront, "paid": 0 if not blocked.is_empty() else plank_upfront},
		"work": {"available": 0, "needed": 0, "paid": 0}}
	if not blocked.is_empty():
		result["blocked_by"] = blocked
		return result
	for r in RESOURCE_IDS:
		available[r] -= int(upfront[r])
		ledger[r]["project_upfront_paid"] += int(upfront[r])
	available[PLANKS] -= plank_upfront
	ledger[PLANKS]["project_upfront_paid"] += plank_upfront
	var spec := {"unit_cost": inputs["project_kinds"][kind]["unit_cost"], "work_units": units}
	var work := _plank_work(spec, working, 0, planks["unit"], available, ledger, errors)
	if work.is_empty():
		return {}
	result["limited_by"] = work["limited_by"]
	result["materials"] = work["materials"]
	result["planks"]["work"] = work[PLANKS]
	result["progress_after"] = work["progress_after"]
	result["work_done"] = work["work_done"]
	result["work_wanted"] = work["work_wanted"]
	result["status"] = P4._work_status(commission["workers"], work["work_done"], work["progress_after"], units)
	return result


# --- Milling ------------------------------------------------------------------------------

## The milling step (see the header): debits Wood and credits Planks in
## available and the ledgers. Returns the month's mill block.
@warning_ignore("integer_division")
static func mill_step(inputs: Dictionary, buildings: Dictionary, works: Dictionary, absent: Dictionary, cover: Dictionary, heating_unmet: int,
		plank_room_cap: int, available: Dictionary, ledger: Dictionary) -> Dictionary:
	var places := mill_places(inputs, buildings)
	var rate: int = inputs["works"]["mill_rate"]
	var planned: int = works["mill_workers"]
	var sick: int = absent.get(MILL_ROLE, 0)
	var covered: int = cover["by_role"].get(MILL_ROLE, 0)
	var effective: int = planned - sick + covered
	var requested: int = effective * rate
	var reserve: int = works["mill_reserve"]
	var wood: int = available["wood"]
	var eligible: int = 0 if heating_unmet > 0 else maxi(0, wood - reserve)
	var room: int = maxi(0, plank_room_cap - int(available[PLANKS]))
	var made: int = mini(requested, mini(eligible, room))
	var reasons := []
	if places == 0:
		reasons.append("no_mill")
	elif planned == 0:
		reasons.append("no_workers")
	else:
		if sick > covered:
			reasons.append("sick")
		if heating_unmet > 0:
			reasons.append("households")
		else:
			if wood < requested:
				reasons.append("input")
			if reserve > 0 and eligible < mini(requested, wood):
				reasons.append("reserve")
		if room < mini(requested, eligible):
			reasons.append("storage")
	var used: int = P3.ceil_div(made, rate) if made > 0 else 0
	available["wood"] -= made
	ledger["wood"]["milled"] = made
	available[PLANKS] += made
	ledger[PLANKS]["produced"] += made
	return {"capacity": places * rate, "cover": covered, "effective": effective, "eligible": eligible, "heating_unmet": heating_unmet, "made": made,
		"places": places, "planned": planned, "rate": rate, "reasons": reasons, "requested": requested, "reserve": reserve, "room": room,
		"short": requested - made, "sick": sick, "waiting": effective - used, "wood_after": available["wood"], "wood_before": wood,
		"workers_used": used}


# --- Simulation ---------------------------------------------------------------------

static func validate_plank_quote(q: Variant) -> Array[String]:
	return PMarket.validate_quote(q)


## The single monthly simulation. Returns the month record or {} after
## appending to errors. quotes: P13Market.quotes() of the open month;
## plank_quote: P14Market.quote() of the open month.
@warning_ignore("integer_division")
static func simulate(opening: Dictionary, inputs: Dictionary, plan: Dictionary, errors: Array[String], modifiers: Dictionary,
		quotes: Dictionary, plank_quote: Dictionary) -> Dictionary:
	var problems := validate_modifiers(modifiers)
	if problems.is_empty():
		problems = validate_inputs(inputs)
	if problems.is_empty():
		problems = validate_opening(opening, inputs)
	if problems.is_empty():
		problems = validate_plan(opening, inputs, plan)
	if problems.is_empty():
		problems = Market.validate_quotes(quotes)
	if problems.is_empty():
		problems = validate_plank_quote(plank_quote)
	if not problems.is_empty():
		for problem in problems:
			errors.append("simulation: " + problem)
		return {}
	var o: Dictionary = opening.duplicate(true)
	var pl: Dictionary = plan.duplicate(true)
	var q: Dictionary = quotes.duplicate(true)
	var pq: Dictionary = plank_quote.duplicate(true)
	var orders: Dictionary = pl["market_orders"]
	var works: Dictionary = pl["works"]
	var trade_orders := PMarket.all_orders(orders, works["plank_order"])
	var trade_quotes: Dictionary = q.duplicate(true)
	trade_quotes[PLANKS] = pq
	var month: int = o["month"]
	var population: Dictionary = o["population"]
	var adults: int = population[WORKING_GROUP]
	var capacity := job_capacity(inputs, o["buildings"])
	var storage := storage_capacity(inputs, o["buildings"])
	var plank_cap := plank_storage(inputs, o["buildings"])
	var trade_storage: Dictionary = storage.duplicate()
	trade_storage[PLANKS] = plank_cap
	var trade_cap := trade_capacity(inputs, o["buildings"])
	var commission: Dictionary = pl["commission"]
	var commissioning: bool = commission["kind"] != NO_KIND
	var mill_planned: int = works["mill_workers"]
	var sick_total := P4.absent_count(adults, modifiers["absent_pct"])
	var absent := absent_shares(o, pl, sick_total)
	if absent.is_empty():
		errors.append("simulation: absent workers out of range")
		return {}

	# Standing assignments, the Sawmill and the idle adults of the plan.
	var assigned := {}
	var assigned_total := 0
	for job in JOB_IDS:
		assigned[job] = pl["assignments"][job]
		assigned_total += int(assigned[job])
	var project_workers := 0
	for p in pl["projects"]:
		project_workers += int(p["workers"])
	if commissioning:
		project_workers += int(commission["workers"])
	var idle_planned: int = adults - assigned_total - mill_planned - project_workers
	var cover := allocate_cover(pl, absent, idle_planned)

	# 1. Staffed production with the opening capacity (planned - sick + cover).
	var output := {}
	var effective := {}
	var production := {}
	for r in RESOURCE_IDS:
		production[r] = 0
	var job_working := 0
	for job in JOB_IDS:
		var working: int = int(assigned[job]) - int(absent[job]) + int(cover["by_role"][job])
		var made := P4.job_output(job, working, inputs, modifiers)
		if made.is_empty():
			errors.append("simulation: %s output out of range" % job)
			return {}
		effective[job] = working
		job_working += working
		output[job] = made[0]
		production[P3.JOB_RESOURCES[job]] += made[0]
	for r in P4.LEGACY_RESOURCES:
		var bonus := P4.legacy_bonus(production[r], modifiers[r + "_bonus_bp"], modifiers[r + "_carry"])
		if bonus.is_empty():
			errors.append("simulation: %s talent bonus out of range" % r)
			return {}
		production[r] += bonus[0]
	var idle_for_housing: int = int(cover["pool"]) - int(cover["applied"])

	# 2. Ledger opening, background flow and production; the Plank ledger.
	var ledger := {}
	var available := {}
	for r in RESOURCE_IDS:
		var opening_stock: int = o["stocks"][r]
		var flow: int = inputs["background_flow"][r]
		var made: int = production[r]
		var gross := opening_stock + flow + made
		if gross > STOCK_MAX:
			errors.append("simulation: %s would exceed the stock limit %d" % [r, STOCK_MAX])
			return {}
		var applied: int = flow if gross >= 0 else -(opening_stock + made)
		ledger[r] = {
			"background_applied": applied, "background_flow": flow, "background_shortfall": 0 if gross >= 0 else -gross,
			"closing": 0, "household_topup": 0, "housing_paid": 0, "market_bought": 0, "market_earned": 0, "market_paid": 0,
			"market_sold": 0, "opening": opening_stock, "overflow_lost": 0, "production": made, "project_upfront_paid": 0,
			"project_work_paid": 0, "tax_income": 0,
		}
		available[r] = opening_stock + made + applied
	var plank_opening: int = o["works"]["planks"]
	ledger[PLANKS] = {"closing": 0, "market_bought": 0, "market_earned": 0, "market_paid": 0, "market_sold": 0, "opening": plank_opening,
		"overflow_lost": 0, "produced": 0, "project_upfront_paid": 0, "project_work_paid": 0}
	available[PLANKS] = plank_opening
	var unreserved := available.duplicate()

	# 3-5. Projects, imports, needs and housing in the P4 allocation order.
	var total_before := P3.population_total(population)
	var claims := P13.household_claims(total_before, inputs, modifiers, errors)
	if claims.is_empty():
		return {}
	var openings: int = int(inputs["immigration_max_per_month"]) * int(modifiers["immigration_pct"]) / 100
	var order := P4.allocation_order(o, pl)
	var committed_by_id := {}
	for p in o["projects"]:
		committed_by_id[p["id"]] = p
	var planned_by_id := {}
	for p in pl["projects"]:
		planned_by_id[p["id"]] = p
	var results := {}
	var commission_result := {}
	var commission_done := false
	var needs := {}
	var housing := {}
	var imports := {}
	var after_import := {}
	for step in order:
		var step_id: String = step
		if step_id.begins_with(NEED_STEP_PREFIX) and imports.is_empty():
			var pending := {}
			if commissioning and not commission_done:
				pending = (next_cost(o, inputs, commission["kind"])["upfront"] as Dictionary).duplicate()
				pending[PLANKS] = next_plank_cost(o, inputs, commission["kind"])["upfront"]
			imports = PMarket.run_imports(trade_orders, trade_quotes, claims, pending, trade_storage, trade_cap, available, unreserved, ledger)
			after_import = available.duplicate()
		if step_id == HOUSING_STEP:
			housing = P12.allocate_housing(available, ledger, o["housing_units"], total_before, idle_for_housing, openings, inputs, errors)
			if housing.is_empty():
				return {}
		elif step_id.begins_with(NEED_STEP_PREFIX):
			var need := step_id.substr(NEED_STEP_PREFIX.length())
			var entry := P12._need_step(need, total_before, inputs, modifiers, available, unreserved, ledger, errors)
			if entry.is_empty():
				return {}
			needs[need] = entry
		elif step_id == COMMISSION_STEP:
			var working: int = int(commission["workers"]) - int(absent[COMMISSION_STEP]) + int(cover["by_role"][COMMISSION_STEP])
			commission_result = _commission_step(o, inputs, commission, available, ledger, errors, working, after_import)
			commission_done = true
			if commission_result.is_empty():
				return {}
		else:
			var committed: Dictionary = committed_by_id[step_id]
			var planned: Dictionary = planned_by_id[step_id]
			var working: int = int(planned["workers"]) - int(absent[step_id]) + int(cover["by_role"][step_id])
			var result := _project_step(committed, planned, inputs, available, ledger, errors, working)
			if result.is_empty():
				return {}
			results[step_id] = result
	if commission_result.is_empty():
		commission_result = P12._no_commission(month, commission)
	var project_results := []
	for p in o["projects"]:
		var pid: String = p["id"]
		if planned_by_id[pid]["cancel"]:
			project_results.append(P12._cancelled_result(p, planned_by_id[pid]))
		else:
			project_results.append(results[pid])

	# Milling after every local use, before exports, taxes and the cap.
	var mill := mill_step(inputs, o["buildings"], works, absent, cover, int(needs["heating"]["unmet"]), plank_cap, available, ledger)

	# Exports of what is left above the reserves (Wood above the milling
	# reserve too while a Sawmill stands), before taxes and the cap.
	var unmet_by_good := {"food": needs["food"]["unmet"], PLANKS: 0, "stone": 0, "wood": needs["heating"]["unmet"]}
	var floors := {}
	if int(mill["places"]) > 0:
		floors["wood"] = works["mill_reserve"]
	var exports := PMarket.run_exports(trade_orders, trade_quotes, unmet_by_good, trade_cap - int(imports["used"]), available, ledger,
		imports["entries"], floors)

	# Work actually done (one unit per worker), homes and the Sawmill.
	var project_working := 0
	for res in project_results:
		project_working += int(res["work_done"])
	project_working += int(commission_result["work_done"])
	var housing_workers: int = housing["workers_used"]
	var mill_working: int = mill["workers_used"]
	var healthy: int = adults - sick_total
	var working_total: int = job_working + project_working + housing_workers + mill_working
	var resting: int = healthy - working_total
	if resting < 0 or project_working > project_workers or mill_working > int(mill["effective"]):
		errors.append("simulation: labor conservation violated")
		return {}

	# Taxes at closing (no flat Coin), then the stores: overflow is lost.
	var tax_work: int = modifiers["tax_work_rate"]
	var tax_idle: int = modifiers["tax_idle_rate"]
	var tax_income: int = (working_total * tax_work + resting * tax_idle) / 100
	available["coin"] += tax_income
	ledger["coin"]["tax_income"] = tax_income
	var storage_record := {}
	var lost_total := 0
	for r in STORED:
		var before_cap: int = available[r]
		var lost: int = maxi(0, before_cap - int(storage[r]))
		available[r] -= lost
		ledger[r]["overflow_lost"] = lost
		lost_total += lost
		storage_record[r] = {"before_cap": before_cap, "capacity": storage[r], "lost": lost}
	var plank_before_cap: int = available[PLANKS]
	var plank_lost: int = maxi(0, plank_before_cap - plank_cap)
	available[PLANKS] -= plank_lost
	ledger[PLANKS]["overflow_lost"] = plank_lost
	ledger[PLANKS]["closing"] = available[PLANKS]
	for r in RESOURCE_IDS:
		var entry: Dictionary = ledger[r]
		entry["closing"] = available[r]
		if ledger_identity(entry) != entry["closing"] or entry["closing"] < 0 or entry["closing"] > STOCK_MAX:
			errors.append("simulation: ledger identity violated for %s" % r)
			return {}
	if plank_identity(ledger[PLANKS]) != int(ledger[PLANKS]["closing"]) or int(ledger[PLANKS]["closing"]) < 0:
		errors.append("simulation: ledger identity violated for planks")
		return {}
	var plank_ledger: Dictionary = ledger[PLANKS]
	ledger.erase(PLANKS)
	var idle: int = adults - assigned_total - mill_planned - project_workers - int(cover["applied"]) - housing_workers
	if idle < 0 or assigned_total + mill_planned + project_workers + int(cover["applied"]) + housing_workers + idle != adults:
		errors.append("simulation: labor conservation violated")
		return {}
	var workforce := {
		"assigned": assigned, "assigned_total": assigned_total, "available": adults, "capacity": capacity.duplicate(),
		"cover_applied": cover["applied"], "effective": effective, "healthy": healthy, "housing_workers": housing_workers,
		"idle": idle, "output": output, "project_workers": project_workers, "project_workers_unused": project_workers - project_working,
		"project_workers_working": project_working, "resting": resting, "sick": sick_total, "working": working_total,
	}

	# 6. Migration (P3) with the P9 immigration limit.
	var migration_inputs: Dictionary = inputs.duplicate()
	migration_inputs["immigration_max_per_month"] = openings
	var migration := P3._migrate(population, total_before, o["hardship_streak"], housing["units_after"], needs, migration_inputs, errors)
	if migration.is_empty():
		return {}

	# 7. Completion, cancellation and the projects carried into next month.
	var buildings_after: Dictionary = (o["buildings"] as Dictionary).duplicate()
	var continuing := []
	var released := 0
	for res in project_results:
		if res["status"] == STATUS_CANCELLED:
			continue
		if res["status"] == STATUS_COMPLETED:
			buildings_after[res["kind"]] += 1
			released += int(res["workers"])
			continue
		continuing.append(P12._carried(res))
	var next_seq_after: int = o["next_project_seq"]
	var spent := 0
	if commission_result["status"] == STATUS_BLOCKED:
		released += int(commission_result["workers"])
	elif commission_result["status"] != STATUS_NONE:
		spent = 1
		next_seq_after += 1
		if commission_result["status"] == STATUS_COMPLETED:
			buildings_after[commission_result["kind"]] += 1
			released += int(commission_result["workers"])
		else:
			continuing.append(P12._carried(commission_result))

	# 8. Next-month workforce (P4): idle first, then largest remainder.
	var shrink := next_workforce(assigned, mill_planned, continuing, migration, released)
	if shrink.is_empty():
		errors.append("simulation: workforce reduction out of range")
		return {}
	var next_wf: Dictionary = shrink[0]

	var overrides := []
	for res in project_results:
		if res["reserved"]:
			overrides.append(res["id"])
	if commissioning and commission["reserve"]:
		overrides.append(COMMISSION_STEP)
	overrides.sort()
	var bought := {}
	var sold := {}
	for r in STORED:
		bought[r] = ledger[r]["market_bought"]
		sold[r] = ledger[r]["market_sold"]
	var entries: Dictionary = (imports["entries"] as Dictionary).duplicate(true)
	var plank_entry: Dictionary = entries[PLANKS]
	entries.erase(PLANKS)
	var momentum_before: Dictionary = o["market_momentum"]
	var market := {
		"budget": imports["budget"], "bought": bought, "capacity": trade_cap, "capacity_next": trade_capacity(inputs, buildings_after),
		"earned": exports["earned"], "entries": entries, "export_order": _without_planks(exports["order"]),
		"import_order": _without_planks(imports["order"]), "left": trade_cap - int(imports["used"]) - int(exports["used"]),
		"momentum_after": Market.momentum_after(momentum_before, bought, sold), "momentum_before": momentum_before.duplicate(),
		"orders": orders.duplicate(true), "paid": imports["spent"], "quotes": q, "rules": Market.RULES_ID, "sold": sold,
		"used": int(imports["used"]) + int(exports["used"]),
	}
	var plank_momentum: int = o["works"]["plank_momentum"]
	var counts_before := upgrade_counts(o)
	var works_record := {
		"export_order": (exports["order"] as Array).duplicate(), "import_order": (imports["order"] as Array).duplicate(), "mill": mill,
		"mill_next": shrink[1], "plan": works.duplicate(true), "plank_entry": plank_entry, "plank_momentum_after":
		PMarket.momentum_after(plank_momentum, plank_ledger["market_bought"], plank_ledger["market_sold"]), "plank_momentum_before": plank_momentum,
		"plank_quote": pq, "plank_storage": {"before_cap": plank_before_cap, "capacity": plank_cap, "lost": plank_lost,
		"next": plank_storage(inputs, buildings_after)}, "planks": plank_ledger, "rules": RULES_ID,
		"upgrades": {"capacity_bonus": inputs["works"]["upgrade_capacity_bonus"], "eligible": counts_before["eligible"], "markets": counts_before["markets"],
		"queued": counts_before["queued"], "upgraded": counts_before["upgraded"]},
	}
	return {
		"action_points": {
			"per_month": ACTION_POINTS_PER_MONTH, "reserved": 1 if commissioning else 0, "spent": spent,
			"unspent": ACTION_POINTS_PER_MONTH - spent,
		},
		"allocation_order": order,
		"buildings_after": buildings_after,
		"capacity_next": job_capacity(inputs, buildings_after),
		"commission": commission_result,
		"cover": cover,
		"housing": housing,
		"ledger": ledger,
		"market": market,
		"migration": migration,
		"needs": needs,
		"next_project_seq_after": next_seq_after,
		"next_workforce": next_wf,
		"opening": o,
		"override_projects": overrides,
		"plan": pl,
		"projects": project_results,
		"projects_after": continuing,
		"rules": RULES_ID,
		"storage": storage_record,
		"storage_lost": lost_total,
		"storage_next": storage_capacity(inputs, buildings_after),
		"tax": {"idle_rate": tax_idle, "income": tax_income, "resting": resting, "sick": sick_total, "work_rate": tax_work,
			"working": working_total},
		"workforce": workforce,
		"works": works_record,
	}


static func _without_planks(goods: Array) -> Array:
	var out := []
	for good in goods:
		if good != PLANKS:
			out.append(good)
	return out


## P13's ledger identity, Wood also less what the Sawmill milled.
static func ledger_identity(entry: Dictionary) -> int:
	return P13.ledger_identity(entry) - int(entry.get("milled", 0))


static func plank_identity(entry: Dictionary) -> int:
	return int(entry["opening"]) + int(entry["market_bought"]) + int(entry["produced"]) - int(entry["market_sold"]) \
		- int(entry["project_upfront_paid"]) - int(entry["project_work_paid"]) - int(entry["overflow_lost"])


static func record_text(record: Dictionary) -> String:
	return JSON.stringify(record, "", true)


## The P14 parts of a record, slot or row removed (the versioned wrapper:
## the works blocks, the Plank entries, the two P14 kinds in every building,
## kind and row count, the milled Wood, the milling floor mark and the rules
## ids), so a P14 month with no Sawmill, no Plank order and no upgrade can be
## compared with its P13 twin (both sides stripped with this function).
const WRAPPER_KEYS: Array[String] = ["market_upgrade", "milled", "milling_floor", "planks", "rules", "sawmill", "works"]


static func strip_wrapper(value: Variant) -> Variant:
	if typeof(value) == TYPE_DICTIONARY:
		var out := {}
		for key in value:
			if not WRAPPER_KEYS.has(str(key)):
				out[key] = strip_wrapper(value[key])
		return out
	if typeof(value) == TYPE_ARRAY:
		var out := []
		for item in value:
			out.append(strip_wrapper(item))
		return out
	return value


# --- Views ------------------------------------------------------------------------

static func bonus_text(inputs: Dictionary, kind: String) -> String:
	if is_sawmill(kind):
		return "+%d Sawmill places (up to %d planks a month)" % [inputs["works"]["mill_jobs"], int(inputs["works"]["mill_jobs"]) * int(inputs["works"]["mill_rate"])]
	if is_upgrade(kind):
		return "+%d trade capacity" % inputs["works"]["upgrade_capacity_bonus"]
	if is_storage(kind) and int(inputs["works"]["plank_storage_bonus"]) > 0 and kind == "stockyard":
		return P13.bonus_text(inputs, kind) + " and +%d planks" % inputs["works"]["plank_storage_bonus"]
	return P13.bonus_text(inputs, kind)


static func kind_view(opening: Dictionary, inputs: Dictionary, kind: String) -> Dictionary:
	var spec: Dictionary = inputs["project_kinds"][kind]
	var cost := next_cost(opening, inputs, kind)
	var planks := next_plank_cost(opening, inputs, kind)
	var trade := 0
	if is_market(kind):
		trade = int(inputs["market"]["capacity_bonus"])
	elif is_upgrade(kind):
		trade = int(inputs["works"]["upgrade_capacity_bonus"])
	return {
		"kind": kind, "label": KIND_LABELS[kind], "job": spec["job"], "upfront_cost": cost["upfront"], "unit_cost": cost["unit_cost"],
		"work_units": cost["work_units"], "max_workers": spec["max_workers"], "capacity_bonus": spec["capacity_bonus"],
		"storage_bonus": (spec["storage_bonus"] as Dictionary).duplicate(), "total_cost": cost["total"], "progress_cost": cost["progress_cost"],
		"tier": cost["tier"], "growth_pct": spec["growth_pct"], "scale_pct": cost["scale_pct"], "storage": is_storage(kind),
		"built": opening["buildings"][kind], "icon": KIND_ICONS[kind], "market": is_market(kind), "trade_bonus": trade,
		"sawmill": is_sawmill(kind), "upgrade": is_upgrade(kind), "plank_upfront": planks["upfront"], "plank_unit": planks["unit"],
		"mill_jobs": int(inputs["works"]["mill_jobs"]) if is_sawmill(kind) else 0, "bonus_text": bonus_text(inputs, kind),
		"upgrades": upgrade_counts(opening) if is_upgrade(kind) else {},
	}


## P13Rules.project_view with the P14 labels, the Planks and the bonuses.
static func project_view(result: Dictionary, inputs: Dictionary) -> Dictionary:
	var view := P13.project_view(result, inputs)
	if view.is_empty():
		return view
	var kind: String = result["kind"]
	view["label"] = result_label(result)
	view["sawmill"] = is_sawmill(kind)
	view["upgrade"] = is_upgrade(kind)
	if is_upgrade(kind):
		view["trade_bonus"] = int(inputs["works"]["upgrade_capacity_bonus"])
	view["mill_jobs"] = int(inputs["works"]["mill_jobs"]) if is_sawmill(kind) else 0
	var zero := {"available": 0, "needed": 0, "paid": 0}
	var stored: Dictionary = result.get("planks", {})
	var plank_up: Dictionary = (stored.get("upfront", zero) as Dictionary).duplicate()
	var plank_work: Dictionary = (stored.get("work", zero) as Dictionary).duplicate()
	view["planks"] = {"upfront": plank_up, "work": plank_work}
	# The Planks in every material bundle, same shape as the stored goods, so
	# a Plank shortage in limited_by or blocked_by always has its entry.
	view["upfront"][PLANKS] = plank_up.duplicate()
	view["work_materials"][PLANKS] = plank_work.duplicate()
	var planks := plank_cost_at(inputs, kind, result["tier"])
	var status: String = result["status"]
	var funded: bool = status != STATUS_BLOCKED
	var progress: int = result["progress_before"] if status == STATUS_CANCELLED else result["progress_after"]
	view["paid_this_month"][PLANKS] = int(plank_up["paid"]) + int(plank_work["paid"])
	view["spent_to_date"][PLANKS] = int(planks["upfront"]) + int(planks["unit"]) * progress if funded else 0
	view["remaining_materials"][PLANKS] = int(planks["unit"]) * int(view["remaining_units"]) if funded \
		else int(planks["upfront"]) + int(planks["unit"]) * int(result["work_units"])
	view["plank_upfront"] = planks["upfront"]
	view["plank_unit"] = planks["unit"]
	view["bonus_text"] = bonus_text(inputs, kind)
	return view


## P13Rules.summarize with the P14 labels, plus the works: the Wood the
## Sawmill milled is in the Wood Inflow column (with the trade net) and listed
## separately; the Planks have their own line.
static func summarize(record: Dictionary, inputs: Dictionary) -> Dictionary:
	var summary := _base_summary(record, inputs)
	var milled: int = record["ledger"]["wood"].get("milled", 0)
	summary["stocks"]["wood"]["milled"] = milled
	summary["stocks"]["wood"]["background"] = int(summary["stocks"]["wood"]["background"]) - milled
	var works: Dictionary = record["works"]
	var p: Dictionary = works["planks"]
	summary["planks"] = {"opening": p["opening"], "closing": p["closing"], "expected_change": int(p["closing"]) - int(p["opening"]),
		"bought": p["market_bought"], "sold": p["market_sold"], "produced": p["produced"], "projects": int(p["project_upfront_paid"]) + int(p["project_work_paid"]),
		"overflow": p["overflow_lost"], "capacity": works["plank_storage"]["capacity"], "next": works["plank_storage"]["next"]}
	summary["works"] = works.duplicate(true)
	return summary


## P13Rules.summarize's keys and values, built here so that the projects,
## warnings and events go through the P14 views (P13's own cannot label or
## price a Sawmill, a Market upgrade or Planks).
static func _base_summary(record: Dictionary, inputs: Dictionary) -> Dictionary:
	var migration: Dictionary = record["migration"]
	var housing: Dictionary = record["housing"]
	var workforce: Dictionary = record["workforce"]
	var next_workforce: Dictionary = record["next_workforce"]
	var population: Dictionary = migration["population_before"].duplicate()
	population["total"] = migration["total_before"]
	var population_next: Dictionary = migration["population_after"].duplicate()
	population_next["total"] = migration["total_after"]
	var stocks := {}
	for r in RESOURCE_IDS:
		var e: Dictionary = record["ledger"][r]
		var trade: int = int(e["market_bought"]) + int(e["market_earned"]) - int(e["market_sold"]) - int(e["market_paid"])
		stocks[r] = {
			"opening": e["opening"], "closing": e["closing"], "expected_change": int(e["closing"]) - int(e["opening"]),
			"background": int(e["background_applied"]) + int(e["tax_income"]) + trade, "production": e["production"],
			"household_topup": e["household_topup"], "project_upfront": e["project_upfront_paid"], "project_work": e["project_work_paid"],
			"projects": int(e["project_upfront_paid"]) + int(e["project_work_paid"]), "housing": e["housing_paid"],
			"shortfall": e["background_shortfall"], "tax": e["tax_income"], "overflow": e["overflow_lost"], "trade": trade,
			"bought": e["market_bought"], "sold": e["market_sold"], "paid": e["market_paid"], "earned": e["market_earned"],
		}
	var needs := {}
	for need in NEED_IDS:
		var n: Dictionary = record["needs"][need]
		needs[need] = {"resource": n["resource"], "required": n["required"], "supplied": n["supplied"], "unmet": n["unmet"],
			"diverted_by_override": n["diverted_by_override"]}
	var pressure := "spare"
	if migration["overcrowded_by"] > 0:
		pressure = "overcrowded"
	elif migration["spare_capacity"] == 0:
		pressure = "full"
	var projects := []
	for res in record["projects"]:
		projects.append(project_view(res, inputs))
	var project_workers_next := {}
	for entry in next_workforce["project_reductions"]:
		project_workers_next[entry["id"]] = entry["workers_after"]
	var storage := {}
	for r in STORED:
		var s: Dictionary = record["storage"][r]
		storage[r] = {"before_cap": s["before_cap"], "capacity": s["capacity"], "closing": record["ledger"][r]["closing"], "lost": s["lost"],
			"next": record["storage_next"][r]}
	return {
		"population": population,
		"workforce": {
			"available": workforce["available"], "capacity": workforce["capacity"].duplicate(), "assigned": workforce["assigned"].duplicate(),
			"assigned_total": workforce["assigned_total"], "project_workers": workforce["project_workers"],
			"project_workers_working": workforce["project_workers_working"], "project_workers_unused": workforce["project_workers_unused"],
			"housing_workers": workforce["housing_workers"], "idle": workforce["idle"], "output": workforce["output"].duplicate(),
			"effective": workforce["effective"].duplicate(), "sick": workforce["sick"], "healthy": workforce["healthy"],
			"working": workforce["working"], "resting": workforce["resting"], "cover_applied": workforce["cover_applied"],
		},
		"stocks": stocks,
		"needs": needs,
		"housing": {
			"units": housing["units_before"], "units_after": housing["units_after"], "built": housing["built"], "desired": housing["desired"],
			"residents_per_unit": housing["residents_per_unit"], "supported_population": migration["supported_population"],
			"occupancy": migration["total_before"], "spare": migration["spare_capacity"], "overcrowded_by": migration["overcrowded_by"],
			"pressure": pressure, "openings": housing["openings"], "limited_by": (housing["limited_by"] as Array).duplicate(),
		},
		"migration": {
			"immigrants": migration["immigrants"], "emigrants": migration["emigrants"], "hardship": migration["hardship"],
			"hardship_months": migration["hardship_streak_after"], "emigration_after_months": migration["emigration_after_months"],
			"population_next": population_next,
		},
		"next_month": {
			"workforce": next_workforce["available"], "assigned": next_workforce["assigned_after"].duplicate(),
			"project_workers": project_workers_next, "idle": next_workforce["idle"], "reduced": next_workforce["reduced"].duplicate(),
			"reduced_total": next_workforce["reduced_total"], "released": next_workforce["released"],
			"capacity": (record["capacity_next"] as Dictionary).duplicate(), "buildings": (record["buildings_after"] as Dictionary).duplicate(),
		},
		"action_points": (record["action_points"] as Dictionary).duplicate(),
		"projects": projects,
		"commission": project_view(record["commission"], inputs),
		"buildings": {"now": (record["opening"]["buildings"] as Dictionary).duplicate(), "next": (record["buildings_after"] as Dictionary).duplicate()},
		"capacity": {"now": workforce["capacity"].duplicate(), "next": (record["capacity_next"] as Dictionary).duplicate()},
		"overrides": (record["override_projects"] as Array).duplicate(),
		"storage": storage,
		"storage_lost": record["storage_lost"],
		"tax": (record["tax"] as Dictionary).duplicate(),
		"cover": (record["cover"] as Dictionary).duplicate(true),
		"market": (record["market"] as Dictionary).duplicate(true),
		"warnings": describe_warnings(record),
		"events": describe_events(record, inputs),
	}


static func _amounts(bundle: Dictionary, field: String, resources: Array) -> String:
	var parts := PackedStringArray()
	for r in resources:
		if r == PLANKS:
			continue
		parts.append("%d %s" % [bundle[r][field], r])
	return ", ".join(parts)


static func _blocked_amounts(result: Dictionary, field: String) -> String:
	var text := _amounts(result["upfront"], field, result["blocked_by"])
	if (result["blocked_by"] as Array).has(PLANKS):
		var planks := "%d planks" % result["planks"]["upfront"][field]
		text = planks if text.is_empty() else text + ", " + planks
	return text


static func mill_reasons_text(reasons: Array) -> String:
	var parts := PackedStringArray()
	for r in reasons:
		parts.append(str(MILL_REASON_LABELS.get(r, r)))
	return ", ".join(parts)


## P13's warnings with the P14 labels, plus the Plank import and the mill.
static func describe_warnings(record: Dictionary) -> Array[String]:
	var lines: Array[String] = []
	for need in NEED_IDS:
		var n: Dictionary = record["needs"][need]
		if n["unmet"] > 0:
			var line := "%s: households are short %d of %d %s this month." % [NEED_LABELS[need], n["unmet"], n["required"], n["resource"]]
			if n["diverted_by_override"] > 0:
				line += " %d of it goes to projects put ahead of households this month." % n["diverted_by_override"]
			lines.append(line)
	for r in STORED:
		var lost: int = record["storage"][r]["lost"]
		if lost > 0:
			lines.append("%s: stores are full (%d); %d is lost at the end of the month." % [RESOURCE_LABELS[r], record["storage"][r]["capacity"], lost])
	var works: Dictionary = record["works"]
	if int(works["plank_storage"]["lost"]) > 0:
		lines.append("Planks: stores are full (%d); %d is lost at the end of the month." % [works["plank_storage"]["capacity"], works["plank_storage"]["lost"]])
	for good in Market.ORDER_GOODS:
		var e: Dictionary = record["market"]["entries"][good]
		if e["side"] == "import" and int(e["short"]) > 0:
			lines.append("Market: %s import %d of %d wanted; limited by %s." % [RESOURCE_LABELS[good], e["filled"], e["wanted"],
				Market.reasons_text(e["reasons"])])
	var pe: Dictionary = works["plank_entry"]
	if pe["side"] == "import" and int(pe["short"]) > 0:
		lines.append("Market: Planks import %d of %d wanted; limited by %s." % [pe["filled"], pe["wanted"], Market.reasons_text(pe["reasons"])])
	var mill: Dictionary = works["mill"]
	if int(mill["planned"]) > 0 and int(mill["short"]) > 0:
		lines.append("Sawmill: %d of %d planks this month; limited by %s." % [mill["made"], mill["requested"], mill_reasons_text(mill["reasons"])])
	var uncovered := 0
	for role in record["cover"]["roles"]:
		uncovered += int(role["absent"]) - int(role["applied"])
	if uncovered > 0 and int(record["cover"]["pool"]) - int(record["cover"]["applied"]) > 0:
		lines.append("Sickness: %d sick workers are not covered; %d healthy free adults could cover them this month." % [uncovered,
			int(record["cover"]["pool"]) - int(record["cover"]["applied"])])
	var commission: Dictionary = record["commission"]
	if commission["status"] == STATUS_BLOCKED:
		lines.append("%s cannot start this month: it needs %s up front but only %s are left at its turn. Nothing is charged and the action point is kept." % [
			result_label(commission), _blocked_amounts(commission, "needed"), _blocked_amounts(commission, "available")])
	var all_results: Array = (record["projects"] as Array).duplicate()
	if commission["status"] != STATUS_NONE and commission["status"] != STATUS_BLOCKED:
		all_results.append(commission)
	for res in all_results:
		var limited: Array = res["limited_by"]
		if res["status"] == STATUS_STALLED and limited.is_empty():
			lines.append("%s: no work this month; all %d of its workers are sick." % [result_label(res), res["workers"]])
		elif res["status"] == STATUS_STALLED:
			lines.append("%s: %d workers wait; not enough %s for any work this month." % [result_label(res), res["workers"], " or ".join(PackedStringArray(limited))])
		elif not limited.is_empty() and res["work_done"] < res["work_wanted"]:
			lines.append("%s: only %d of %d work units can be paid for; not enough %s." % [result_label(res), res["work_done"], res["work_wanted"], " or ".join(PackedStringArray(limited))])
	var housing: Dictionary = record["housing"]
	if housing["built"] < housing["desired"]:
		var factors := PackedStringArray()
		for factor in housing["limited_by"]:
			factors.append(str(P4.FACTOR_LABELS.get(factor, factor)))
		lines.append("Housing: %d of %d new homes can be built; not enough %s." % [housing["built"], housing["desired"], " or ".join(factors)])
	var migration: Dictionary = record["migration"]
	if migration["overcrowded_by"] > 0:
		lines.append("Housing: %d more people than the homes can hold." % migration["overcrowded_by"])
	if migration["emigrants"] > 0:
		lines.append("People: %d people will leave at the end of the month after %d hard months in a row." % [migration["emigrants"], migration["hardship_streak_after"]])
	elif migration["hardship"]:
		lines.append("People: a hard month (%d in a row); people start leaving after %d in a row." % [migration["hardship_streak_after"], migration["emigration_after_months"]])
	var next_workforce_record: Dictionary = record["next_workforce"]
	var mill_cut: int = works["mill_next"]["reduced"]
	if int(next_workforce_record["reduced_total"]) > 0:
		lines.append("Workers: %d fewer assigned workers next month because fewer adults remain." % next_workforce_record["reduced_total"])
		if mill_cut > 0:
			lines.append("Sawmill: %d fewer Sawmill workers next month." % mill_cut)
	return lines


## P13's events with the P14 labels and bonuses, plus Planks and the mill.
static func describe_events(record: Dictionary, inputs: Dictionary) -> Array[String]:
	var lines: Array[String] = []
	var market: Dictionary = record["market"]
	var works: Dictionary = record["works"]
	var pe: Dictionary = works["plank_entry"]
	for good in works["import_order"]:
		var e: Dictionary = pe if good == PLANKS else market["entries"][good]
		if int(e["filled"]) > 0:
			lines.append("Market: %d %s bought for %d Coin." % [e["filled"], "planks" if good == PLANKS else str(RESOURCE_LABELS[good]).to_lower(), e["coin"]])
	var mill: Dictionary = works["mill"]
	if int(mill["made"]) > 0:
		lines.append("Sawmill: %d wood made into %d planks (%d workers)." % [mill["made"], mill["made"], mill["workers_used"]])
	for good in works["export_order"]:
		var e: Dictionary = pe if good == PLANKS else market["entries"][good]
		if int(e["filled"]) > 0:
			lines.append("Market: %d %s sold for %d Coin." % [e["filled"], "planks" if good == PLANKS else str(RESOURCE_LABELS[good]).to_lower(), e["coin"]])
	var all_results: Array = (record["projects"] as Array).duplicate()
	var commission: Dictionary = record["commission"]
	if commission["status"] != STATUS_NONE and commission["status"] != STATUS_BLOCKED:
		var paid := []
		for r in RESOURCE_IDS:
			if commission["upfront"][r]["paid"] > 0:
				paid.append(r)
		var text := _amounts(commission["upfront"], "paid", paid)
		var planks: int = commission.get("planks", {}).get("upfront", {}).get("paid", 0)
		if planks > 0:
			text = ("%d planks" % planks) if text.is_empty() else text + ", %d planks" % planks
		lines.append("%s starts this month; %s paid up front (one action point)." % [result_label(commission), text if not text.is_empty() else "nothing"])
		all_results.append(commission)
	for res in all_results:
		match res["status"]:
			STATUS_COMPLETED:
				lines.append("%s is finished: %s from next month." % [result_label(res), bonus_text(inputs, res["kind"])])
			STATUS_CANCELLED:
				lines.append("%s is cancelled: %d of %d work units are discarded; materials already spent are not returned." % [result_label(res),
					res["progress_before"], res["work_units"]])
			STATUS_PAUSED:
				lines.append("%s is paused (no workers); its progress %d of %d is kept." % [result_label(res), res["progress_after"], res["work_units"]])
	return lines
