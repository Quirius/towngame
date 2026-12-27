class_name P13Rules
extends RefCounted
## P13 Regional Market economy (owner-approved P13 packet, 0.13.0). Pure and
## deterministic: no RNG, no storage, no UI. docs/P13_REGIONAL_MARKET.md is
## the player-facing statement of the same rules.
##
## P13 is the P12 balance economy plus trade and nothing else. Every P12 rule
## (storage, tiered costs, housing target, cover, taxes, allocation order) is
## kept exactly: the P12 helpers (_need_step, _project_step, allocate_cover,
## allocate_housing, _next_workforce, ...) are called unchanged and P12Rules
## itself is never modified, so a P13 month whose orders are all off and that
## has no Market gives the P12 month record plus the empty market parts below.
##
## Differences from P12 (one simulate() for forecast and Seal):
##   Market kind. A sixth project kind, the Market: no job places and no
##     storage; each finished Market adds market.capacity_bonus trade units
##     from the next month. Tiered cost growth, locked tier, one action point
##     per commission and no maintenance, exactly like the other kinds.
##   Standing orders. plan.market_orders (P13Market): one order per stored
##     good; carried into the next month as committed (like assignments).
##   Imports. Just before the first household need step (after production
##     and after the projects put ahead of households), P13Market.run_imports
##     buys toward each import order's reserve above the protected household
##     claim, with the Coin left after a not yet paid commission's up-front
##     Coin. Imported goods never pay a new commission's up-front cost: the
##     uses after the import step consume imported goods first, and at its
##     turn a commission needs available - imported goods still unused >=
##     up-front (with no trade this is P12's available >= up-front).
##   Exports. After every allocation step (households, homes, projects),
##     before taxes and the store cap, P13Market.run_exports sells what is
##     left above each export order's reserve, never a household good whose
##     need is short this month. Exports share the capacity left by imports.
##   Ledger. closing = opening + background_applied + production + tax_income
##       + market_bought + market_earned - household_topup
##       - project_upfront_paid - project_work_paid - housing_paid
##       - market_sold - market_paid - overflow_lost
##     (bought/sold only for goods, paid/earned only for Coin); the store cap
##     is still the last step, so goods bought above the store are refused
##     (store room) rather than lost.
##   Momentum. market_momentum (P13Market.momentum_after) moves with this
##     month's trade and sets next month's quotes.
const P3 := preload("res://domain/p3_rules.gd")
const P4 := preload("res://domain/p4_rules.gd")
const P12 := preload("res://domain/p12_rules.gd")
const Market := preload("res://domain/p13_market.gd")
const Wire := preload("res://domain/p4_wire.gd")

const RULES_ID := "p13_market_v1"
const RESOURCE_IDS := P12.RESOURCE_IDS
const STORED := P12.STORED
const JOB_IDS := P12.JOB_IDS
const NEED_IDS := P12.NEED_IDS
const NEED_RESOURCES := P12.NEED_RESOURCES
const PRIORITIES := P12.PRIORITIES
const HOUSING_STEP := P12.HOUSING_STEP
const NEED_STEP_PREFIX := P12.NEED_STEP_PREFIX
const COMMISSION_STEP := P12.COMMISSION_STEP
const NO_KIND := P12.NO_KIND
const IDLE_ROLE := P12.IDLE_ROLE
const NO_JOB := P12.NO_JOB
const WORKING_GROUP := P12.WORKING_GROUP
const ASSIGN_PREFIX := P12.ASSIGN_PREFIX
const COVER_PREFIX := P12.COVER_PREFIX
const COMMISSION_PREFIX := P12.COMMISSION_PREFIX
const SUBPAGE_COMMISSION := P12.SUBPAGE_COMMISSION
const SUBPAGE_PROJECTS := P12.SUBPAGE_PROJECTS
const SUBPAGE_PROTECTION := P12.SUBPAGE_PROTECTION
const SUBPAGE_WORKFORCE := P12.SUBPAGE_WORKFORCE
const SUBPAGE_COVER := P12.SUBPAGE_COVER
const SUBPAGE_MARKET := Market.SUBPAGE
const STATUS_NONE := P12.STATUS_NONE
const STATUS_BLOCKED := P12.STATUS_BLOCKED
const STATUS_CANCELLED := P12.STATUS_CANCELLED
const STATUS_PAUSED := P12.STATUS_PAUSED
const STATUS_STALLED := P12.STATUS_STALLED
const STATUS_PROGRESSED := P12.STATUS_PROGRESSED
const STATUS_COMPLETED := P12.STATUS_COMPLETED
const RESOURCE_LABELS := P12.RESOURCE_LABELS
const JOB_LABELS := P12.JOB_LABELS
const NEED_LABELS := P12.NEED_LABELS
const STOCK_MAX := P12.STOCK_MAX
const PROJECT_SEQ_MAX := P12.PROJECT_SEQ_MAX
const MAX_ACTIVE_PROJECTS := P12.MAX_ACTIVE_PROJECTS
const ACTION_POINTS_PER_MONTH := P12.ACTION_POINTS_PER_MONTH
const PROJECT_WORKERS_MAX := P12.PROJECT_WORKERS_MAX
const UPFRONT_COST_MAX := P12.UPFRONT_COST_MAX
const UNIT_COST_MAX := P12.UNIT_COST_MAX
const GROWTH_PCT_MAX := P12.GROWTH_PCT_MAX
const BASE_WORK_UNITS_MAX := P12.BASE_WORK_UNITS_MAX

const MARKET_KIND := "market"
const PROJECT_KIND_IDS: Array[String] = ["farm", "granary", "logging_camp", "market", "quarry", "stockyard"]
const DISPLAY_KINDS: Array[String] = ["farm", "logging_camp", "quarry", "granary", "stockyard", "market"]
const STORAGE_KINDS := P12.STORAGE_KINDS
const KIND_LABELS := {"farm": "Farm", "granary": "Granary", "logging_camp": "Logging camp", "market": "Market", "quarry": "Quarry",
	"stockyard": "Stockyard"}
const KIND_PLURALS := {"farm": "Farms", "granary": "Granaries", "logging_camp": "Logging camps", "market": "Markets", "quarry": "Quarries",
	"stockyard": "Stockyards"}
const KIND_ICONS := {"farm": "food", "granary": "food", "logging_camp": "wood", "market": "coin", "quarry": "stone", "stockyard": "stone"}
const MARKET_LEDGER_KEYS: Array[String] = ["market_bought", "market_earned", "market_paid", "market_sold"]


# --- Ids and labels -------------------------------------------------------------

static func is_storage(kind: String) -> bool:
	return STORAGE_KINDS.has(kind)


static func is_market(kind: String) -> bool:
	return kind == MARKET_KIND


static func project_label(kind: String, id: String) -> String:
	return "%s #%d" % [KIND_LABELS.get(kind, kind), P12.project_seq(id)]


static func result_label(result: Dictionary) -> String:
	if result["new"] and result["status"] == STATUS_BLOCKED:
		return "New " + str(KIND_LABELS.get(result["kind"], result["kind"]))
	return project_label(result["kind"], result["id"])


# --- Plan choices -----------------------------------------------------------------
#
# P12's choices plus one standing order per stored good (P13Market).

static func choice_ids(project_ids: Array) -> Array[String]:
	var ids := P12.choice_ids(project_ids)
	ids.append_array(Market.choice_ids())
	ids.sort()
	return ids


static func subpage_ids() -> Array[String]:
	var ids := P12.subpage_ids()
	ids.append(SUBPAGE_MARKET)
	ids.sort()
	return ids


## P12Rules.parse_choice, or ["trade", good, field].
static func parse_choice(id: Variant) -> Array:
	var trade := Market.parse_choice(id)
	if not trade.is_empty():
		return ["trade", trade[0], trade[1]]
	return P12.parse_choice(id)


static func subpage_of(id: String) -> String:
	if not Market.parse_choice(id).is_empty():
		return SUBPAGE_MARKET
	return P12.subpage_of(id)


static func is_valid_choice_value(id: Variant, value: Variant) -> bool:
	var spec := parse_choice(id)
	if spec.is_empty():
		return false
	if spec[0] == "trade":
		return Market.is_valid_field(spec[2], value)
	if spec[0] == "commission" and spec[1] == "kind":
		return typeof(value) == TYPE_STRING and (value == NO_KIND or PROJECT_KIND_IDS.has(value))
	return P12.is_valid_choice_value(id, value)


## Baseline values: P12's (standing jobs and project staffing, no
## commission, cancellation, override or cover) plus the committed orders.
static func baseline_choices(assignments: Dictionary, projects: Array, orders: Dictionary) -> Dictionary:
	var values := P12.baseline_choices(assignments, projects)
	values.merge(Market.choices_of(orders))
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
	var plan := P12.plan_from_choices(choices, project_ids)
	plan["market_orders"] = Market.orders_from_choices(choices)
	return plan


# --- Schemas --------------------------------------------------------------------

static func buildings_schema() -> Dictionary:
	var schema := {}
	for kind in PROJECT_KIND_IDS:
		schema[kind] = "nat"
	return schema


static func inputs_schema() -> Dictionary:
	var schema := P3.inputs_schema()
	var kinds := {}
	for kind in PROJECT_KIND_IDS:
		kinds[kind] = P12.kind_schema()
	schema["project_kinds"] = kinds
	schema["storage_base"] = P12.stored_schema()
	schema["market"] = Market.inputs_schema()
	return schema


static func projects_schema() -> Array:
	return P12.projects_schema()


static func opening_schema() -> Dictionary:
	var schema := P12.opening_schema()
	schema["buildings"] = buildings_schema()
	schema["market_momentum"] = Market.momentum_schema()
	schema["market_orders"] = Market.orders_schema()
	return schema


static func plan_schema() -> Dictionary:
	var schema := P12.plan_schema()
	schema["market_orders"] = Market.orders_schema()
	return schema


# --- Validation -----------------------------------------------------------------

## The P12 inputs without the Market (for P12Rules.validate_inputs).
static func p12_inputs(inputs: Dictionary) -> Dictionary:
	var out: Dictionary = inputs.duplicate(true)
	out.erase("market")
	(out["project_kinds"] as Dictionary).erase(MARKET_KIND)
	return out


static func validate_inputs(inputs: Variant) -> Array[String]:
	var errors: Array[String] = []
	if typeof(Wire.to_wire(inputs, inputs_schema(), "fixture_inputs", errors)) == TYPE_NIL:
		return errors
	errors.append_array(P12.validate_inputs(p12_inputs(inputs)))
	var spec: Dictionary = inputs["project_kinds"][MARKET_KIND]
	var path := "fixture_inputs.project_kinds.market"
	if spec["job"] != NO_JOB or spec["capacity_bonus"] != 0:
		errors.append("%s: a Market has no job places" % path)
	for r in STORED:
		if spec["storage_bonus"][r] != 0:
			errors.append("%s.storage_bonus.%s: a Market has no storage" % [path, r])
	for r in RESOURCE_IDS:
		if spec["upfront_cost"][r] > UPFRONT_COST_MAX or spec["unit_cost"][r] > UNIT_COST_MAX:
			errors.append("%s: cost of %s out of range" % [path, r])
	if spec["work_units"] < 1 or spec["work_units"] > BASE_WORK_UNITS_MAX:
		errors.append("%s.work_units: must be 1..%d" % [path, BASE_WORK_UNITS_MAX])
	if spec["max_workers"] < 1 or spec["max_workers"] > PROJECT_WORKERS_MAX:
		errors.append("%s.max_workers: must be 1..%d" % [path, PROJECT_WORKERS_MAX])
	if spec["growth_pct"] > GROWTH_PCT_MAX:
		errors.append("%s.growth_pct: above %d" % [path, GROWTH_PCT_MAX])
	var m: Dictionary = inputs["market"]
	if m["base_capacity"] > Market.CAPACITY_MAX or m["capacity_bonus"] > Market.CAPACITY_MAX:
		errors.append("fixture_inputs.market: capacity above %d" % Market.CAPACITY_MAX)
	return errors


static func validate_modifiers(modifiers: Variant) -> Array[String]:
	return P12.validate_modifiers(modifiers)


# --- Capacity, storage and costs --------------------------------------------------

## Job places (a Market adds none, so P12's sum over its five kinds is exact).
static func job_capacity(inputs: Dictionary, buildings: Dictionary) -> Dictionary:
	return P12.job_capacity(inputs, buildings)


static func storage_capacity(inputs: Dictionary, buildings: Dictionary) -> Dictionary:
	return P12.storage_capacity(inputs, buildings)


static func trade_capacity(inputs: Dictionary, buildings: Dictionary) -> int:
	return Market.capacity(inputs, buildings)


static func cost_at(inputs: Dictionary, kind: String, tier: int) -> Dictionary:
	return P12.cost_at(inputs, kind, tier)


static func next_cost(opening: Dictionary, inputs: Dictionary, kind: String) -> Dictionary:
	return P12.cost_at(inputs, kind, P12.tier_of(opening, kind))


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
	var built := 0
	for kind in PROJECT_KIND_IDS:
		if opening["buildings"][kind] > PROJECT_SEQ_MAX:
			errors.append("buildings.%s: above %d" % [kind, PROJECT_SEQ_MAX])
		built += int(opening["buildings"][kind])
	if not errors.is_empty():
		return errors
	var storage := storage_capacity(inputs, opening["buildings"])
	for r in STORED:
		if opening["stocks"][r] > storage[r]:
			errors.append("stocks.%s: %d is above the storage capacity %d" % [r, opening["stocks"][r], storage[r]])
			return errors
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
	var capacity := job_capacity(inputs, opening["buildings"])
	var total := 0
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
## eligible): the opening stock must hold the whole upfront cost of its tier.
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
	var cost: Dictionary = next_cost(opening, inputs, kind)["upfront"]
	for r in RESOURCE_IDS:
		if opening["stocks"][r] < cost[r]:
			reasons.append("%s needs %d %s up front; only %d in store at the start of the month" % [label, cost[r], r, opening["stocks"][r]])
	return reasons


static func validate_plan(opening: Dictionary, inputs: Dictionary, plan: Variant) -> Array[String]:
	var errors: Array[String] = []
	if typeof(Wire.to_wire(plan, plan_schema(), "plan", errors)) == TYPE_NIL:
		return errors
	errors.append_array(Market.validate_orders(plan["market_orders"]))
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
	var total := 0
	for job in JOB_IDS:
		total += int(plan["assignments"][job])
	for p in planned:
		total += int(p["workers"])
	total += int(commission["workers"])
	var adults: int = opening["population"][WORKING_GROUP]
	if total > adults:
		errors.append("workers: %d assigned but only %d adults available" % [total, adults])
	return errors


# --- Simulation ---------------------------------------------------------------------

## The household claim on each good this month (food: the need capped by the
## ration stance, wood: the heating need, stone: 0), computed by P12's own
## need step on an unlimited scratch store, so it is exactly what the need
## step would hand out. {} with errors when out of range.
static func household_claims(people: int, inputs: Dictionary, modifiers: Dictionary, errors: Array[String]) -> Dictionary:
	var claims := {"food": 0, "stone": 0, "wood": 0}
	var scratch := {}
	var scratch_ledger := {}
	for r in RESOURCE_IDS:
		scratch[r] = STOCK_MAX
		scratch_ledger[r] = {"household_topup": 0}
	var unreserved := scratch.duplicate()
	for need in NEED_IDS:
		var entry := P12._need_step(need, people, inputs, modifiers, scratch, unreserved, scratch_ledger, errors)
		if entry.is_empty():
			return {}
		claims[NEED_RESOURCES[need]] = entry["supplied"]
	return claims


## The single monthly simulation. Returns the month record or {} after
## appending to errors. modifiers: P12's MODIFIER_KEYS; quotes:
## P13Market.quotes() of the open month.
@warning_ignore("integer_division")
static func simulate(opening: Dictionary, inputs: Dictionary, plan: Dictionary, errors: Array[String], modifiers: Dictionary,
		quotes: Dictionary) -> Dictionary:
	var problems := validate_modifiers(modifiers)
	if problems.is_empty():
		problems = validate_inputs(inputs)
	if problems.is_empty():
		problems = validate_opening(opening, inputs)
	if problems.is_empty():
		problems = validate_plan(opening, inputs, plan)
	if problems.is_empty():
		problems = Market.validate_quotes(quotes)
	if not problems.is_empty():
		for problem in problems:
			errors.append("simulation: " + problem)
		return {}
	var o: Dictionary = opening.duplicate(true)
	var pl: Dictionary = plan.duplicate(true)
	var q: Dictionary = quotes.duplicate(true)
	var orders: Dictionary = pl["market_orders"]
	var month: int = o["month"]
	var population: Dictionary = o["population"]
	var adults: int = population[WORKING_GROUP]
	var capacity := job_capacity(inputs, o["buildings"])
	var storage := storage_capacity(inputs, o["buildings"])
	var trade_cap := trade_capacity(inputs, o["buildings"])
	var commission: Dictionary = pl["commission"]
	var commissioning: bool = commission["kind"] != NO_KIND
	var sick_total := P4.absent_count(adults, modifiers["absent_pct"])
	var absent := P4.absent_shares(o, pl, sick_total)
	if absent.is_empty():
		errors.append("simulation: absent workers out of range")
		return {}

	# Standing assignments and the idle adults of the plan.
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
	var idle_planned: int = adults - assigned_total - project_workers
	var cover := P12.allocate_cover(pl, absent, idle_planned)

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

	# 2. Ledger opening, background flow and production.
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
	var unreserved := available.duplicate()

	# 3-5. Projects, imports, needs and housing in the P4 allocation order.
	var total_before := P3.population_total(population)
	var claims := household_claims(total_before, inputs, modifiers, errors)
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
				pending = next_cost(o, inputs, commission["kind"])["upfront"]
			imports = Market.run_imports(orders, q, claims, pending, storage, trade_cap, available, unreserved, ledger)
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
			var result := P12._project_step(committed, planned, inputs, available, ledger, errors, working)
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

	# Exports of what is left above the reserves, before taxes and the cap.
	var unmet_by_good := {"food": needs["food"]["unmet"], "stone": 0, "wood": needs["heating"]["unmet"]}
	var exports := Market.run_exports(orders, q, unmet_by_good, trade_cap - int(imports["used"]), available, ledger, imports["entries"])

	# Work actually done (one unit per worker) and the adults building homes.
	var project_working := 0
	for res in project_results:
		project_working += int(res["work_done"])
	project_working += int(commission_result["work_done"])
	var housing_workers: int = housing["workers_used"]
	var healthy: int = adults - sick_total
	var working_total: int = job_working + project_working + housing_workers
	var resting: int = healthy - working_total
	if resting < 0 or project_working > project_workers:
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
	for r in RESOURCE_IDS:
		var entry: Dictionary = ledger[r]
		entry["closing"] = available[r]
		if ledger_identity(entry) != entry["closing"] or entry["closing"] < 0 or entry["closing"] > STOCK_MAX:
			errors.append("simulation: ledger identity violated for %s" % r)
			return {}
	var idle: int = adults - assigned_total - project_workers - int(cover["applied"]) - housing_workers
	if idle < 0 or assigned_total + project_workers + int(cover["applied"]) + housing_workers + idle != adults:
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
	var next_workforce := P12._next_workforce(assigned, continuing, migration, released)
	if next_workforce.is_empty():
		errors.append("simulation: workforce reduction out of range")
		return {}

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
	var momentum_before: Dictionary = o["market_momentum"]
	var market := {
		"budget": imports["budget"], "bought": bought, "capacity": trade_cap, "capacity_next": trade_capacity(inputs, buildings_after),
		"earned": exports["earned"], "entries": imports["entries"], "export_order": exports["order"], "import_order": imports["order"],
		"left": trade_cap - int(imports["used"]) - int(exports["used"]), "momentum_after": Market.momentum_after(momentum_before, bought, sold),
		"momentum_before": momentum_before.duplicate(), "orders": orders.duplicate(true), "paid": imports["spent"], "quotes": q,
		"rules": Market.RULES_ID, "sold": sold, "used": int(imports["used"]) + int(exports["used"]),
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
		"next_workforce": next_workforce,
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
	}


## The closing a ledger entry must have (see the header).
static func ledger_identity(entry: Dictionary) -> int:
	return int(entry["opening"]) + int(entry["background_applied"]) + int(entry["production"]) + int(entry["tax_income"]) \
		+ int(entry["market_bought"]) + int(entry["market_earned"]) - int(entry["household_topup"]) - int(entry["project_upfront_paid"]) \
		- int(entry["project_work_paid"]) - int(entry["housing_paid"]) - int(entry["market_sold"]) - int(entry["market_paid"]) \
		- int(entry["overflow_lost"])


## Imported units of r still unused at this point: the uses since the import
## step (after_import, empty before it) consume imported goods first.
static func imported_left(r: String, available: Dictionary, ledger: Dictionary, after_import: Dictionary) -> int:
	if not after_import.has(r):
		return 0
	return maxi(0, int(ledger[r]["market_bought"]) - (int(after_import[r]) - int(available[r])))


## P12's commission step, except that goods bought this month never pay the
## up-front cost: it is blocked unless available - imported_left covers it.
static func _commission_step(opening: Dictionary, inputs: Dictionary, commission: Dictionary, available: Dictionary, ledger: Dictionary,
		errors: Array[String], working: int, after_import: Dictionary = {}) -> Dictionary:
	var kind: String = commission["kind"]
	var cost := next_cost(opening, inputs, kind)
	var units: int = cost["work_units"]
	var result := {
		"blocked_by": [], "commissioned_month": opening["month"], "id": P12.project_id(opening["next_project_seq"]), "kind": kind,
		"limited_by": [], "materials": P4._zero_materials(), "new": true, "priority": commission["priority"], "progress_after": 0,
		"progress_before": 0, "reserved": commission["reserve"], "status": STATUS_BLOCKED, "tier": cost["tier"], "upfront": {},
		"work_done": 0, "work_units": units, "work_wanted": 0, "workers": commission["workers"],
	}
	var upfront: Dictionary = cost["upfront"]
	var blocked := []
	for r in RESOURCE_IDS:
		if int(available[r]) - imported_left(r, available, ledger, after_import) < int(upfront[r]):
			blocked.append(r)
	for r in RESOURCE_IDS:
		result["upfront"][r] = {"available": available[r], "needed": upfront[r], "paid": 0 if not blocked.is_empty() else upfront[r]}
	if not blocked.is_empty():
		result["blocked_by"] = blocked
		return result
	for r in RESOURCE_IDS:
		available[r] -= int(upfront[r])
		ledger[r]["project_upfront_paid"] += int(upfront[r])
	var spec := {"unit_cost": inputs["project_kinds"][kind]["unit_cost"], "work_units": units}
	var work := P4._work(spec, working, 0, available, ledger, errors)
	if work.is_empty():
		return {}
	result["limited_by"] = work["limited_by"]
	result["materials"] = work["materials"]
	result["progress_after"] = work["progress_after"]
	result["work_done"] = work["work_done"]
	result["work_wanted"] = work["work_wanted"]
	result["status"] = P4._work_status(commission["workers"], work["work_done"], work["progress_after"], units)
	return result


static func record_text(record: Dictionary) -> String:
	return JSON.stringify(record, "", true)


## The P13 parts of a record, slot or row removed (the versioned wrapper:
## the market block, the four market ledger keys, the Market building
## count, the orders and the momentum, the trade row and the rules id), so a
## no-trade P13 month can be compared with its P12 twin.
const WRAPPER_KEYS: Array[String] = ["market", "market_bought", "market_earned", "market_momentum", "market_orders", "market_paid", "market_sold",
	"rules", "trade"]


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

## "+6 food job places", "+150 food storage" or "+8 trade capacity".
static func bonus_text(inputs: Dictionary, kind: String) -> String:
	if is_market(kind):
		return "+%d trade capacity" % inputs["market"]["capacity_bonus"]
	return P12.bonus_text(inputs, kind)


static func kind_view(opening: Dictionary, inputs: Dictionary, kind: String) -> Dictionary:
	var spec: Dictionary = inputs["project_kinds"][kind]
	var cost := next_cost(opening, inputs, kind)
	return {
		"kind": kind, "label": KIND_LABELS[kind], "job": spec["job"], "upfront_cost": cost["upfront"], "unit_cost": cost["unit_cost"],
		"work_units": cost["work_units"], "max_workers": spec["max_workers"], "capacity_bonus": spec["capacity_bonus"],
		"storage_bonus": (spec["storage_bonus"] as Dictionary).duplicate(), "total_cost": cost["total"], "progress_cost": cost["progress_cost"],
		"tier": cost["tier"], "growth_pct": spec["growth_pct"], "scale_pct": cost["scale_pct"], "storage": is_storage(kind),
		"built": opening["buildings"][kind], "icon": KIND_ICONS[kind], "market": is_market(kind),
		"trade_bonus": int(inputs["market"]["capacity_bonus"]) if is_market(kind) else 0,
	}


## P12Rules.project_view's keys with the P13 label, plus the Market's trade
## bonus (P12's own view cannot label a Market).
static func project_view(result: Dictionary, inputs: Dictionary) -> Dictionary:
	if result["status"] == STATUS_NONE:
		return {}
	var spec: Dictionary = inputs["project_kinds"][result["kind"]]
	var status: String = result["status"]
	var funded: bool = status != STATUS_BLOCKED
	var remaining_units := 0
	if status != STATUS_CANCELLED and status != STATUS_COMPLETED:
		remaining_units = int(result["work_units"]) - int(result["progress_after"])
	var cost := cost_at(inputs, result["kind"], result["tier"])
	var paid := {}
	var spent := {}
	var remaining := {}
	var upfront := {}
	var work := {}
	for r in RESOURCE_IDS:
		upfront[r] = (result["upfront"][r] as Dictionary).duplicate()
		work[r] = (result["materials"][r] as Dictionary).duplicate()
		paid[r] = int(result["upfront"][r]["paid"]) + int(result["materials"][r]["paid"])
		var unit: int = spec["unit_cost"][r]
		var progress: int = result["progress_before"] if status == STATUS_CANCELLED else result["progress_after"]
		spent[r] = int(cost["upfront"][r]) + unit * progress if funded else 0
		remaining[r] = unit * remaining_units if funded else int(cost["upfront"][r]) + unit * int(result["work_units"])
	return {
		"id": result["id"], "label": result_label(result), "kind": result["kind"], "job": spec["job"], "status": status, "new": result["new"],
		"priority": result["priority"], "reserved": result["reserved"], "commissioned_month": result["commissioned_month"],
		"workers": result["workers"], "workers_unused": int(result["workers"]) - int(result["work_done"]),
		"progress_before": result["progress_before"], "progress_after": result["progress_after"], "work_units": result["work_units"],
		"remaining_units": remaining_units, "work_wanted": result["work_wanted"], "work_done": result["work_done"], "upfront": upfront,
		"work_materials": work, "paid_this_month": paid, "spent_to_date": spent, "remaining_materials": remaining,
		"limited_by": (result["limited_by"] as Array).duplicate(), "blocked_by": (result["blocked_by"] as Array).duplicate(),
		"capacity_bonus": {"job": spec["job"], "places": spec["capacity_bonus"]}, "storage_bonus": (spec["storage_bonus"] as Dictionary).duplicate(),
		"tier": result["tier"], "storage": is_storage(result["kind"]), "market": is_market(result["kind"]),
		"trade_bonus": int(inputs["market"]["capacity_bonus"]) if is_market(result["kind"]) else 0,
	}


## P12Rules.summarize's keys with P13 labels, plus the market. Each stock's
## "background" (the Inflow column) also holds the month's trade net, so the
## ledger columns still add up; the trade parts are listed separately.
static func summarize(record: Dictionary, inputs: Dictionary) -> Dictionary:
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
		parts.append("%d %s" % [bundle[r][field], r])
	return ", ".join(parts)


## P12's warnings with the P13 labels, plus trade orders that fall short.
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
	for good in Market.ORDER_GOODS:
		var e: Dictionary = record["market"]["entries"][good]
		if e["side"] == "import" and int(e["short"]) > 0:
			lines.append("Market: %s import %d of %d wanted; limited by %s." % [RESOURCE_LABELS[good], e["filled"], e["wanted"],
				Market.reasons_text(e["reasons"])])
	var uncovered := 0
	for role in record["cover"]["roles"]:
		uncovered += int(role["absent"]) - int(role["applied"])
	if uncovered > 0 and int(record["cover"]["pool"]) - int(record["cover"]["applied"]) > 0:
		lines.append("Sickness: %d sick workers are not covered; %d healthy free adults could cover them this month." % [uncovered,
			int(record["cover"]["pool"]) - int(record["cover"]["applied"])])
	var commission: Dictionary = record["commission"]
	if commission["status"] == STATUS_BLOCKED:
		lines.append("%s cannot start this month: it needs %s up front but only %s are left at its turn. Nothing is charged and the action point is kept." % [
			result_label(commission), _amounts(commission["upfront"], "needed", commission["blocked_by"]),
			_amounts(commission["upfront"], "available", commission["blocked_by"])])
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
	var next_workforce: Dictionary = record["next_workforce"]
	if next_workforce["reduced_total"] > 0:
		lines.append("Workers: %d fewer assigned workers next month because fewer adults remain." % next_workforce["reduced_total"])
	return lines


## P12's events with the P13 labels and bonuses, plus the trade fills.
static func describe_events(record: Dictionary, inputs: Dictionary) -> Array[String]:
	var lines: Array[String] = []
	var market: Dictionary = record["market"]
	for good in market["import_order"]:
		var e: Dictionary = market["entries"][good]
		if int(e["filled"]) > 0:
			lines.append("Market: %d %s bought for %d Coin." % [e["filled"], str(RESOURCE_LABELS[good]).to_lower(), e["coin"]])
	for good in market["export_order"]:
		var e: Dictionary = market["entries"][good]
		if int(e["filled"]) > 0:
			lines.append("Market: %d %s sold for %d Coin." % [e["filled"], str(RESOURCE_LABELS[good]).to_lower(), e["coin"]])
	var all_results: Array = (record["projects"] as Array).duplicate()
	var commission: Dictionary = record["commission"]
	if commission["status"] != STATUS_NONE and commission["status"] != STATUS_BLOCKED:
		var paid := []
		for r in RESOURCE_IDS:
			if commission["upfront"][r]["paid"] > 0:
				paid.append(r)
		lines.append("%s starts this month; %s paid up front (one action point)." % [result_label(commission),
			_amounts(commission["upfront"], "paid", paid) if not paid.is_empty() else "nothing"])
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
