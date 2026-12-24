class_name P3Rules
extends RefCounted
## P3 workforce, production, population and housing rules (approved P3 design,
## Stage A core), shared by P3Plan, P3Forecast, P3Resolver and
## P3GenerationEnvelope. Pure and deterministic: no RNG use, no storage, no UI.
##
## State per month: stocks (coin, food, stone, wood), housing_units (household
## capacity, not inventory), aggregate population (adults, children, elderly),
## persistent job assignments (food, stone, wood) and hardship_streak (sealed
## months in a row with hardship). Only adults work.
##
## One monthly simulation, simulate(), produces the month record for both
## Forecast and Seal. Steps, in this order:
##   1. Workforce. available = adults at the start of the month. The plan's
##      assignments must satisfy assigned[job] <= job_capacity[job] and
##      sum(assigned) <= available (hard limit; violating plans are rejected,
##      never clamped). staffed production[job] = assigned[job] * output per
##      worker (linear up to capacity). Coin has no job.
##   2. Ledger per resource:
##        closing = opening + background_applied + production
##                  - household_topup - claims_paid - housing_paid
##      background_flow is the provisional net routine private household flow
##      (ordinary private production and consumption already netted; it does
##      not repeat job output). A negative flow larger than opening + production
##      debits only what exists (background_applied) and reports the rest as
##      background_shortfall: no debt, never a negative stock. Job output enters
##      the stock exactly once.
##   3. Needs. required[need] = ceil(total population * need_per_100_people / 100);
##      only these unmet household needs are topped up from the stockpile.
##   4. Allocation order (P2 contract, P2Rules.allocation_order): claims with
##      this month's deliberate override, household basic needs (default
##      protection), high claims, housing (normal priority, ahead of normal
##      claims), normal claims, low claims. Each step takes min(requested,
##      available).
##   5. Housing builds whole units only, with leftover unassigned workers:
##        units_needed = ceil(total population / residents_per_unit)
##        desired = min(housing_max_units_per_month,
##                      max(0, units_needed + housing_vacancy_target_units - units_before))
##        built = min(desired, floor(available material / unit cost) for each
##                    material, floor(idle workers / housing_workers_per_unit))
##      Only built units consume material (built * cost) and workers (built *
##      workers per unit), once. Assigned workers are never moved to housing.
##      Labor conservation: assigned_total + housing_workers + idle = available.
##   6. Migration, after resources and housing are resolved, using the closing
##      housing: supported = units_after * residents_per_unit.
##        hardship = some basic need unmet this month or population > supported
##        hardship_streak_after = hardship ? hardship_streak + 1 : 0
##        no hardship: immigrants = min(supported - population, immigration_max_per_month)
##        hardship_streak_after >= emigration_after_hardship_months:
##                     emigrants = min(emigration_max_per_month, population)
##      Immigrants are adults; emigrants leave all groups in proportion
##      (apportion(), largest remainder, ties by group id). There is no
##      population cap (POPULATION_MAX is an integer-safety bound: a month that
##      would exceed it fails instead of being clamped).
##   7. Next-month workforce. Migrants change only the next month: new adults
##      start idle; when adults shrink, idle absorbs the loss first and only
##      sum(assigned) - adults_after assigned places are removed, apportioned
##      over jobs by largest remainder with ties in job id order (food, stone,
##      wood). No job is otherwise favoured. Assignments persist into the next
##      month.
##
## Fixture inputs (state fixture_inputs) are PROVISIONAL P3 FIXTURE KNOBS, not
## approved balance. Sample claims (claim_a, claim_b) are kept only as a debug
## fixture for the override and priority contract; they stand in for P4
## projects, consume what they are paid and produce nothing. No births,
## deaths, aging, morale or politics; hardship is reported as quantities.
##
## Bounds keep every intermediate far below 2^63; products that could grow use
## checked arithmetic.

const MonthStateScript := preload("res://domain/month_state.gd")
const WireScript := preload("res://domain/p2_wire.gd")
const P2RulesScript := preload("res://domain/p2_rules.gd")

const RUN_KIND := "p3_workforce"
const RESOURCE_IDS := P2RulesScript.RESOURCE_IDS
## Job id -> produced resource; stable (sorted) order is the tie order.
const JOB_IDS := ["food", "stone", "wood"]
const JOB_RESOURCES := {"food": "food", "stone": "stone", "wood": "wood"}
## Sorted; adults are the working-age group.
const GROUP_IDS := ["adults", "children", "elderly"]
const WORKING_GROUP := "adults"
const NEED_IDS := P2RulesScript.NEED_IDS
const NEED_RESOURCES := P2RulesScript.NEED_RESOURCES
const CLAIM_IDS := P2RulesScript.CLAIM_IDS
const PRIORITIES := P2RulesScript.PRIORITIES
const HOUSING_STEP := P2RulesScript.HOUSING_STEP
const NEED_STEP_PREFIX := P2RulesScript.NEED_STEP_PREFIX
const WORKERS_FACTOR := "workers"
const ASSIGN_PREFIX := "assign_"

const SUBPAGE_CLAIMS := P2RulesScript.SUBPAGE_CLAIMS
const SUBPAGE_PROTECTION := P2RulesScript.SUBPAGE_PROTECTION
const SUBPAGE_WORKFORCE := "workforce"

const STOCK_MAX := P2RulesScript.STOCK_MAX
const FLOW_LIMIT := P2RulesScript.FLOW_LIMIT
const UNIT_COST_MAX := P2RulesScript.UNIT_COST_MAX
const HOUSING_MAX := P2RulesScript.HOUSING_MAX
const POPULATION_MAX := 1000000000
const JOB_CAPACITY_MAX := 1000000
const OUTPUT_PER_WORKER_MAX := 10000
const NEED_RATE_MAX := 10000
const HOUSING_RATE_MAX := 1000
const RESIDENTS_PER_UNIT_MAX := 1000
const MIGRATION_MAX := 1000000
const HARDSHIP_MONTHS_MAX := 1000

const RESOURCE_LABELS := {"coin": "Coin", "food": "Food", "stone": "Stone", "wood": "Wood"}
const NEED_LABELS := {"food": "Food", "heating": "Heating"}
const JOB_LABELS := {"food": "Food", "stone": "Stone", "wood": "Wood"}
const CLAIM_LABELS := {"claim_a": "Sample request A", "claim_b": "Sample request B"}
const FACTOR_LABELS := {"coin": "coin", "food": "food", "stone": "stone", "wood": "wood", "workers": "free workers"}


# --- Plan choices -------------------------------------------------------------
#
# Choice ids: assign_<job> (int) on subpage "workforce" and the P2 sample claim
# settings on subpage "claims" persist into the next baseline. <claim>_reserve
# (bool) on subpage "protection" is the deliberate per-month override; its
# baseline value is always false, so it is never inherited.

## Sorted choice ids (the stable iteration order).
static func choice_ids() -> Array[String]:
	var ids: Array[String] = P2RulesScript.choice_ids()
	for job in JOB_IDS:
		ids.append(ASSIGN_PREFIX + job)
	ids.sort()
	return ids


static func subpage_ids() -> Array[String]:
	var ids: Array[String] = [SUBPAGE_CLAIMS, SUBPAGE_PROTECTION, SUBPAGE_WORKFORCE]
	return ids


static func ids_on_subpage(subpage: String) -> Array[String]:
	var ids: Array[String] = []
	for id in choice_ids():
		if subpage_of(id) == subpage:
			ids.append(id)
	return ids


static func subpage_of(id: String) -> String:
	return SUBPAGE_WORKFORCE if not job_of(id).is_empty() else P2RulesScript.subpage_of(id)


## Job of an assign_<job> choice id; "" for any other id.
static func job_of(id: String) -> String:
	if id.begins_with(ASSIGN_PREFIX) and JOB_IDS.has(id.substr(ASSIGN_PREFIX.length())):
		return id.substr(ASSIGN_PREFIX.length())
	return ""


static func is_choice(id: Variant) -> bool:
	if typeof(id) != TYPE_STRING:
		return false
	return not job_of(id).is_empty() or P2RulesScript.is_choice(id)


## Exact type and range of one choice (no coercion). Workforce limits that
## depend on the baseline are checked by check_assignments().
static func is_valid_choice(id: Variant, value: Variant) -> bool:
	if not is_choice(id):
		return false
	if not job_of(id).is_empty():
		return typeof(value) == TYPE_INT and value >= 0 and value <= JOB_CAPACITY_MAX
	return P2RulesScript.is_valid_choice(id, value)


## Plan values implied by a committed baseline: standing assignments and
## claims, no override.
static func baseline_choices(assignments: Dictionary, claims: Dictionary) -> Dictionary:
	var values := P2RulesScript.baseline_choices(claims)
	for job in JOB_IDS:
		values[ASSIGN_PREFIX + job] = assignments[job]
	return values


## Choices must name exactly every choice id with a valid value.
static func validate_choices(choices: Variant) -> Array[String]:
	var errors: Array[String] = []
	if typeof(choices) != TYPE_DICTIONARY:
		errors.append("choices: expected a dictionary")
		return errors
	var d: Dictionary = choices
	for id in d:
		if not is_choice(id):
			errors.append("choices: unknown id '%s'" % [id])
	for id in choice_ids():
		if not d.has(id):
			errors.append("choices: missing id '%s'" % id)
		elif not is_valid_choice(id, d[id]):
			errors.append("choices: invalid value for '%s'" % id)
	return errors


static func assignments_from_choices(choices: Dictionary) -> Dictionary:
	var assignments := {}
	for job in JOB_IDS:
		assignments[job] = choices[ASSIGN_PREFIX + job]
	return assignments


static func claims_from_choices(choices: Dictionary) -> Dictionary:
	return P2RulesScript.claims_from_choices(choices)


static func reserves_from_choices(choices: Dictionary) -> Dictionary:
	return P2RulesScript.reserves_from_choices(choices)


## Hard workforce limit: every job within its capacity and no more workers
## assigned than are available. capacity must be valid (validate_inputs).
static func check_assignments(assignments: Variant, workforce: int, capacity: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	if typeof(WireScript.to_wire(assignments, jobs_schema(), "assignments", errors)) == TYPE_NIL:
		return errors
	var total := 0
	for job in JOB_IDS:
		var count: int = assignments[job]
		if count > capacity[job]:
			errors.append("%s jobs: %d workers assigned but only %d places" % [JOB_LABELS[job], count, capacity[job]])
		total += count
	if total > workforce:
		errors.append("workers: %d assigned but only %d adults available" % [total, workforce])
	return errors


# --- Schemas and validation ---------------------------------------------------

static func stocks_schema() -> Dictionary:
	return P2RulesScript.stocks_schema()


static func claims_schema() -> Dictionary:
	return P2RulesScript.claims_schema()


static func jobs_schema() -> Dictionary:
	var schema := {}
	for job in JOB_IDS:
		schema[job] = "nat"
	return schema


static func population_schema() -> Dictionary:
	var schema := {}
	for group in GROUP_IDS:
		schema[group] = "nat"
	return schema


static func inputs_schema() -> Dictionary:
	var flow := {}
	var cost := {}
	for r in RESOURCE_IDS:
		flow[r] = "int"
		cost[r] = "nat"
	var needs := {}
	for need in NEED_IDS:
		needs[need] = "nat"
	return {
		"background_flow": flow,
		"emigration_after_hardship_months": "nat",
		"emigration_max_per_month": "nat",
		"housing_max_units_per_month": "nat",
		"housing_unit_cost": cost,
		"housing_vacancy_target_units": "nat",
		"housing_workers_per_unit": "nat",
		"immigration_max_per_month": "nat",
		"job_capacity": jobs_schema(),
		"job_output_per_worker": jobs_schema(),
		"need_per_100_people": needs,
		"residents_per_unit": "nat",
	}


## Month record of simulate(); ints in memory.
static func record_schema() -> Dictionary:
	var ledger := {}
	var materials := {}
	for r in RESOURCE_IDS:
		ledger[r] = {
			"background_applied": "int", "background_flow": "int", "background_shortfall": "nat",
			"claims_paid": "nat", "closing": "nat", "household_topup": "nat", "housing_paid": "nat",
			"opening": "nat", "production": "nat",
		}
		materials[r] = {"needed": "nat", "paid": "nat"}
	var needs := {}
	for need in NEED_IDS:
		needs[need] = {"diverted_by_override": "nat", "required": "nat", "resource": "id", "supplied": "nat", "unmet": "nat"}
	var claims := {}
	for claim in CLAIM_IDS:
		claims[claim] = {"paid": "nat", "priority": "id", "requested": "nat", "reserved": "bool", "resource": "id", "short": "nat"}
	var jobs := jobs_schema()
	var groups := population_schema()
	return {
		"allocation_order": "id_seq",
		"claims": claims,
		"housing": {
			"built": "nat", "desired": "nat", "limited_by": "id_set", "materials": materials,
			"population": "nat", "residents_per_unit": "nat", "units_after": "nat", "units_before": "nat",
			"units_needed": "nat", "vacancy_target": "nat", "workers_available": "nat",
			"workers_needed": "nat", "workers_per_unit": "nat", "workers_used": "nat",
		},
		"ledger": ledger,
		"migration": {
			"emigrants": "nat", "emigrants_by_group": groups, "emigration_after_months": "nat",
			"hardship": "bool", "hardship_streak_after": "nat", "hardship_streak_before": "nat",
			"immigrants": "nat", "needs_met": "bool", "overcrowded_by": "nat",
			"population_after": groups, "population_before": groups, "spare_capacity": "nat",
			"supported_population": "nat", "total_after": "nat", "total_before": "nat",
		},
		"needs": needs,
		"next_workforce": {
			"assigned_after": jobs, "assigned_before": jobs, "available": "nat", "idle": "nat",
			"reduced": jobs, "reduced_total": "nat",
		},
		"override_claims": "id_set",
		"workforce": {
			"assigned": jobs, "assigned_total": "nat", "available": "nat", "capacity": jobs,
			"housing_workers": "nat", "idle": "nat", "output": jobs,
		},
	}


## Resolver outcome; draws_used is always 0 (P3 uses no randomness).
static func outcome_schema() -> Dictionary:
	return {"draws_used": "nat", "from_month": "nat", "generation": "nat", "record": record_schema(), "to_month": "nat"}


static func validate_stocks(stocks: Variant) -> Array[String]:
	return P2RulesScript.validate_stocks(stocks)


static func validate_claims(claims: Variant) -> Array[String]:
	return P2RulesScript.validate_claims(claims)


static func validate_housing_units(units: Variant) -> Array[String]:
	var errors: Array[String] = []
	if typeof(units) != TYPE_INT or units < 0 or units > HOUSING_MAX:
		errors.append("housing_units: must be 0..%d" % HOUSING_MAX)
	return errors


static func validate_population(population: Variant) -> Array[String]:
	var errors: Array[String] = []
	if typeof(WireScript.to_wire(population, population_schema(), "population", errors)) == TYPE_NIL:
		return errors
	var total := 0
	for group in GROUP_IDS:
		var count: int = population[group]
		if count > POPULATION_MAX:
			errors.append("population.%s: above %d" % [group, POPULATION_MAX])
			return errors
		total += count
	if total > POPULATION_MAX:
		errors.append("population: total above %d" % POPULATION_MAX)
	return errors


static func validate_inputs(inputs: Variant) -> Array[String]:
	var errors: Array[String] = []
	if typeof(WireScript.to_wire(inputs, inputs_schema(), "fixture_inputs", errors)) == TYPE_NIL:
		return errors
	for r in RESOURCE_IDS:
		var flow: int = inputs["background_flow"][r]
		if flow < -FLOW_LIMIT or flow > FLOW_LIMIT:
			errors.append("fixture_inputs.background_flow.%s: outside +-%d" % [r, FLOW_LIMIT])
		if inputs["housing_unit_cost"][r] > UNIT_COST_MAX:
			errors.append("fixture_inputs.housing_unit_cost.%s: above %d" % [r, UNIT_COST_MAX])
	for job in JOB_IDS:
		if inputs["job_capacity"][job] > JOB_CAPACITY_MAX:
			errors.append("fixture_inputs.job_capacity.%s: above %d" % [job, JOB_CAPACITY_MAX])
		if inputs["job_output_per_worker"][job] > OUTPUT_PER_WORKER_MAX:
			errors.append("fixture_inputs.job_output_per_worker.%s: above %d" % [job, OUTPUT_PER_WORKER_MAX])
	for need in NEED_IDS:
		if inputs["need_per_100_people"][need] > NEED_RATE_MAX:
			errors.append("fixture_inputs.need_per_100_people.%s: above %d" % [need, NEED_RATE_MAX])
	if inputs["housing_workers_per_unit"] > UNIT_COST_MAX:
		errors.append("fixture_inputs.housing_workers_per_unit: above %d" % UNIT_COST_MAX)
	for key in ["housing_max_units_per_month", "housing_vacancy_target_units"]:
		if inputs[key] > HOUSING_RATE_MAX:
			errors.append("fixture_inputs.%s: above %d" % [key, HOUSING_RATE_MAX])
	if inputs["residents_per_unit"] < 1 or inputs["residents_per_unit"] > RESIDENTS_PER_UNIT_MAX:
		errors.append("fixture_inputs.residents_per_unit: must be 1..%d" % RESIDENTS_PER_UNIT_MAX)
	for key in ["immigration_max_per_month", "emigration_max_per_month"]:
		if inputs[key] > MIGRATION_MAX:
			errors.append("fixture_inputs.%s: above %d" % [key, MIGRATION_MAX])
	if inputs["emigration_after_hardship_months"] < 1 or inputs["emigration_after_hardship_months"] > HARDSHIP_MONTHS_MAX:
		errors.append("fixture_inputs.emigration_after_hardship_months: must be 1..%d" % HARDSHIP_MONTHS_MAX)
	return errors


static func _validate_reserves(reserves: Variant) -> Array[String]:
	var errors: Array[String] = []
	var schema := {}
	for claim in CLAIM_IDS:
		schema[claim] = "bool"
	WireScript.to_wire(reserves, schema, "reserves", errors)
	return errors


static func population_total(population: Dictionary) -> int:
	var total := 0
	for group in GROUP_IDS:
		total += population[group]
	return total


# --- Simulation ---------------------------------------------------------------

## The single monthly simulation (see header). Returns the month record
## (record_schema(); ints in memory) or {} after appending to errors when an
## input is invalid, the plan breaks the workforce limit or a value would
## leave its range. Inputs are not mutated.
static func simulate(opening: Dictionary, units_before: int, population: Dictionary, streak_before: int, inputs: Dictionary,
		assignments: Dictionary, claims: Dictionary, reserves: Dictionary, errors: Array[String]) -> Dictionary:
	var problems := validate_stocks(opening)
	problems.append_array(validate_housing_units(units_before))
	problems.append_array(validate_population(population))
	problems.append_array(validate_inputs(inputs))
	problems.append_array(validate_claims(claims))
	problems.append_array(_validate_reserves(reserves))
	if streak_before < 0:
		problems.append("hardship_streak: must be >= 0")
	if problems.is_empty():
		problems.append_array(check_assignments(assignments, population[WORKING_GROUP], inputs["job_capacity"]))
	if not problems.is_empty():
		for problem in problems:
			errors.append("simulation: " + problem)
		return {}

	# 1. Workforce and staffed production.
	var available_workers: int = population[WORKING_GROUP]
	var assigned := {}
	var output := {}
	var production := {}
	var assigned_total := 0
	for r in RESOURCE_IDS:
		production[r] = 0
	for job in JOB_IDS:
		var count: int = assignments[job]
		var made := checked_mul(count, inputs["job_output_per_worker"][job])
		if made.is_empty():
			errors.append("simulation: %s output out of range" % job)
			return {}
		assigned[job] = count
		output[job] = made[0]
		production[JOB_RESOURCES[job]] += made[0]
		assigned_total += count
	var idle_before_housing := available_workers - assigned_total

	# 2. Ledger opening, background flow and production.
	var ledger := {}
	var available := {}
	for r in RESOURCE_IDS:
		var o: int = opening[r]
		var flow: int = inputs["background_flow"][r]
		var made: int = production[r]
		var gross := o + flow + made
		if gross > STOCK_MAX:
			errors.append("simulation: %s would exceed the stock limit %d (opening %d, background %d, production %d)" % [r, STOCK_MAX, o, flow, made])
			return {}
		var applied: int = flow if gross >= 0 else -(o + made)
		ledger[r] = {
			"background_applied": applied, "background_flow": flow,
			"background_shortfall": 0 if gross >= 0 else -gross,
			"claims_paid": 0, "closing": 0, "household_topup": 0, "housing_paid": 0,
			"opening": o, "production": made,
		}
		available[r] = o + made + applied
	# What default protection would have had: overrides do not debit it.
	var unreserved := available.duplicate()

	# 3-5. Needs, claims and housing in the P2 allocation order.
	var total_before := population_total(population)
	var order := P2RulesScript.allocation_order(claims, reserves)
	var needs := {}
	var claim_results := {}
	var housing := {}
	for step in order:
		var step_id: String = step
		if step_id == HOUSING_STEP:
			housing = _allocate_housing(available, ledger, units_before, total_before, idle_before_housing, inputs, errors)
			if housing.is_empty():
				return {}
		elif step_id.begins_with(NEED_STEP_PREFIX):
			var need := step_id.substr(NEED_STEP_PREFIX.length())
			var r: String = NEED_RESOURCES[need]
			var required := ceil_div(total_before * inputs["need_per_100_people"][need], 100)
			var supplied: int = mini(required, available[r])
			var by_default: int = mini(required, unreserved[r])
			available[r] -= supplied
			unreserved[r] -= by_default
			ledger[r]["household_topup"] += supplied
			needs[need] = {
				"diverted_by_override": by_default - supplied, "required": required, "resource": r,
				"supplied": supplied, "unmet": required - supplied,
			}
		else:
			var settings: Dictionary = claims[step_id]
			var r: String = settings["resource"]
			var requested: int = settings["amount"]
			var paid: int = mini(requested, available[r])
			available[r] -= paid
			ledger[r]["claims_paid"] += paid
			claim_results[step_id] = {
				"paid": paid, "priority": settings["priority"], "requested": requested,
				"reserved": reserves[step_id], "resource": r, "short": requested - paid,
			}

	for r in RESOURCE_IDS:
		var entry: Dictionary = ledger[r]
		entry["closing"] = available[r]
		var identity: int = entry["opening"] + entry["background_applied"] + entry["production"] - entry["household_topup"] - entry["claims_paid"] - entry["housing_paid"]
		if identity != entry["closing"] or entry["closing"] < 0 or entry["closing"] > STOCK_MAX:
			errors.append("simulation: ledger identity violated for %s" % r)
			return {}

	var housing_workers: int = housing["workers_used"]
	var idle := available_workers - assigned_total - housing_workers
	if idle < 0 or assigned_total + housing_workers + idle != available_workers:
		errors.append("simulation: labor conservation violated")
		return {}
	var workforce := {
		"assigned": assigned, "assigned_total": assigned_total, "available": available_workers,
		"capacity": (inputs["job_capacity"] as Dictionary).duplicate(), "housing_workers": housing_workers,
		"idle": idle, "output": output,
	}

	# 6. Migration after the month's resources and housing.
	var migration := _migrate(population, total_before, streak_before, housing["units_after"], needs, inputs, errors)
	if migration.is_empty():
		return {}

	# 7. Next-month workforce: only the next month sees migrants.
	var adults_after: int = migration["population_after"][WORKING_GROUP]
	var assigned_after := assigned.duplicate()
	var reduced := {}
	if assigned_total > adults_after:
		reduced = apportion(assigned, JOB_IDS, assigned_total - adults_after)
		if reduced.is_empty():
			errors.append("simulation: workforce reduction out of range")
			return {}
		for job in JOB_IDS:
			assigned_after[job] = assigned[job] - reduced[job]
	else:
		for job in JOB_IDS:
			reduced[job] = 0
	var kept := 0
	for job in JOB_IDS:
		kept += assigned_after[job]
	var next_workforce := {
		"assigned_after": assigned_after, "assigned_before": assigned.duplicate(), "available": adults_after,
		"idle": adults_after - kept, "reduced": reduced, "reduced_total": assigned_total - kept,
	}

	var overrides := []
	for claim in CLAIM_IDS:
		if reserves[claim]:
			overrides.append(claim)
	return {
		"allocation_order": order,
		"claims": claim_results,
		"housing": housing,
		"ledger": ledger,
		"migration": migration,
		"needs": needs,
		"next_workforce": next_workforce,
		"override_claims": overrides,
		"workforce": workforce,
	}


## Whole-unit housing on the remaining stock with idle workers only; debits
## available/ledger.
@warning_ignore("integer_division")
static func _allocate_housing(available: Dictionary, ledger: Dictionary, units_before: int, total: int, idle_workers: int,
		inputs: Dictionary, errors: Array[String]) -> Dictionary:
	var residents: int = inputs["residents_per_unit"]
	var units_needed := ceil_div(total, residents)
	var vacancy: int = inputs["housing_vacancy_target_units"]
	var desired: int = mini(inputs["housing_max_units_per_month"], maxi(0, units_needed + vacancy - units_before))
	var built := desired
	var limited := []
	var costs: Dictionary = inputs["housing_unit_cost"]
	for r in RESOURCE_IDS:
		var cost: int = costs[r]
		if cost > 0 and available[r] / cost < desired:
			limited.append(r)
			built = mini(built, available[r] / cost)
	var per_unit: int = inputs["housing_workers_per_unit"]
	if per_unit > 0 and idle_workers / per_unit < desired:
		limited.append(WORKERS_FACTOR)
		built = mini(built, idle_workers / per_unit)
	limited.sort()

	var materials := {}
	for r in RESOURCE_IDS:
		var needed := checked_mul(desired, costs[r])
		var paid := checked_mul(built, costs[r])
		if needed.is_empty() or paid.is_empty() or paid[0] > available[r]:
			errors.append("simulation: housing cost of %s out of range" % r)
			return {}
		available[r] -= paid[0]
		ledger[r]["housing_paid"] += paid[0]
		materials[r] = {"needed": needed[0], "paid": paid[0]}
	var workers_needed := checked_mul(desired, per_unit)
	var workers_used := checked_mul(built, per_unit)
	var units_after := checked_add(units_before, built)
	if workers_needed.is_empty() or workers_used.is_empty() or workers_used[0] > idle_workers or units_after.is_empty() or units_after[0] > HOUSING_MAX:
		errors.append("simulation: housing totals out of range")
		return {}
	return {
		"built": built, "desired": desired, "limited_by": limited, "materials": materials,
		"population": total, "residents_per_unit": residents, "units_after": units_after[0],
		"units_before": units_before, "units_needed": units_needed, "vacancy_target": vacancy,
		"workers_available": idle_workers, "workers_needed": workers_needed[0],
		"workers_per_unit": per_unit, "workers_used": workers_used[0],
	}


static func _migrate(population: Dictionary, total_before: int, streak_before: int, units_after: int, needs: Dictionary,
		inputs: Dictionary, errors: Array[String]) -> Dictionary:
	var supported := checked_mul(units_after, inputs["residents_per_unit"])
	var streak_step := checked_add(streak_before, 1)
	if supported.is_empty() or streak_step.is_empty():
		errors.append("simulation: migration values out of range")
		return {}
	var needs_met := true
	for need in NEED_IDS:
		if needs[need]["unmet"] > 0:
			needs_met = false
	var spare := maxi(0, supported[0] - total_before)
	var overcrowded := maxi(0, total_before - supported[0])
	var hardship := not needs_met or overcrowded > 0
	var streak_after: int = streak_step[0] if hardship else 0
	var threshold: int = inputs["emigration_after_hardship_months"]
	var immigrants := 0
	var emigrants := 0
	if not hardship:
		immigrants = mini(spare, inputs["immigration_max_per_month"])
	elif streak_after >= threshold:
		emigrants = mini(inputs["emigration_max_per_month"], total_before)
	var leaving := apportion(population, GROUP_IDS, emigrants)
	if leaving.is_empty():
		errors.append("simulation: emigration out of range")
		return {}
	var before := {}
	var after := {}
	for group in GROUP_IDS:
		before[group] = population[group]
		after[group] = population[group] - leaving[group]
	after[WORKING_GROUP] += immigrants
	var total_after := total_before - emigrants + immigrants
	if total_after > POPULATION_MAX:
		errors.append("simulation: population %d would exceed the supported integer range %d" % [total_after, POPULATION_MAX])
		return {}
	return {
		"emigrants": emigrants, "emigrants_by_group": leaving, "emigration_after_months": threshold,
		"hardship": hardship, "hardship_streak_after": streak_after, "hardship_streak_before": streak_before,
		"immigrants": immigrants, "needs_met": needs_met, "overcrowded_by": overcrowded,
		"population_after": after, "population_before": before, "spare_capacity": spare,
		"supported_population": supported[0], "total_after": total_after, "total_before": total_before,
	}


## Splits amount (0..sum of counts) into integer shares proportional to
## counts[id] by largest remainder: share = floor(count * amount / sum), then
## each still-missing unit goes to the next largest remainder, equal
## remainders in the order of ids. Every share is <= its count and the shares
## sum to amount. Returns {} for an amount outside 0..sum or on overflow.
@warning_ignore("integer_division")
static func apportion(counts: Dictionary, ids: Array, amount: int) -> Dictionary:
	var total := 0
	for id in ids:
		total += counts[id]
	if amount < 0 or amount > total:
		return {}
	var shares := {}
	for id in ids:
		shares[id] = 0
	if amount == 0:
		return shares
	var remainders := []
	var given := 0
	for i in ids.size():
		var product := checked_mul(counts[ids[i]], amount)
		if product.is_empty():
			return {}
		shares[ids[i]] = product[0] / total
		given += product[0] / total
		remainders.append([product[0] % total, i])
	remainders.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0] or (a[0] == b[0] and a[1] < b[1]))
	for k in amount - given:
		shares[ids[remainders[k][1]]] += 1
	return shares


## ceil(a / b) for a >= 0, b >= 1.
@warning_ignore("integer_division")
static func ceil_div(a: int, b: int) -> int:
	return (a + b - 1) / b


## Canonical text of a month record (for exact comparisons); "" if the record
## does not match record_schema().
static func record_text(record: Dictionary) -> String:
	var errors: Array[String] = []
	var wire: Variant = WireScript.to_wire(record, record_schema(), "record", errors)
	return "" if typeof(wire) == TYPE_NIL else JSON.stringify(wire, "", true)


## Checks a decoded outcome against the state it produced: the record is
## recomputed from its own opening values (stocks, housing, population,
## hardship streak, planned assignments, claims, overrides) with the state's
## fixture inputs and must match exactly, and its closing values must be the
## state's. Returns problems; empty when consistent.
static func check_outcome(outcome: Dictionary, state: Variant) -> Array[String]:
	var errors: Array[String] = []
	if outcome["to_month"] != state.month or outcome["from_month"] != state.month - 1 or outcome["generation"] != state.generation:
		errors.append("outcome: month/generation do not match saved state")
		return errors
	if outcome["draws_used"] != 0:
		errors.append("outcome: P3 months draw no random numbers")
		return errors
	var record: Dictionary = outcome["record"]
	var opening := {}
	for r in RESOURCE_IDS:
		opening[r] = record["ledger"][r]["opening"]
	var used_claims := {}
	var reserves := {}
	for claim in CLAIM_IDS:
		var entry: Dictionary = record["claims"][claim]
		used_claims[claim] = {"amount": entry["requested"], "priority": entry["priority"], "resource": entry["resource"]}
		reserves[claim] = entry["reserved"]
	if JSON.stringify(used_claims, "", true) != JSON.stringify(state.claims, "", true):
		errors.append("outcome: claims do not match the saved standing claims")
		return errors
	var migration: Dictionary = record["migration"]
	var recomputed := simulate(opening, record["housing"]["units_before"], migration["population_before"],
		migration["hardship_streak_before"], state.fixture_inputs, record["workforce"]["assigned"], used_claims, reserves, errors)
	if recomputed.is_empty():
		return errors
	if record_text(recomputed) != record_text(record):
		errors.append("outcome: record does not match the P3 rules")
		return errors
	for r in RESOURCE_IDS:
		if record["ledger"][r]["closing"] != state.stocks[r]:
			errors.append("outcome: closing %s does not match saved stock" % r)
			return errors
	if record["housing"]["units_after"] != state.housing_units:
		errors.append("outcome: housing units do not match saved state")
	elif JSON.stringify(migration["population_after"], "", true) != JSON.stringify(state.population, "", true):
		errors.append("outcome: population does not match saved state")
	elif JSON.stringify(record["next_workforce"]["assigned_after"], "", true) != JSON.stringify(state.assignments, "", true):
		errors.append("outcome: assignments do not match saved state")
	elif migration["hardship_streak_after"] != state.hardship_streak:
		errors.append("outcome: hardship streak does not match saved state")
	return errors


# --- Views --------------------------------------------------------------------

## Compact view model of one month record for the game UI (forecast or last
## sealed month). Plain ints/strings/bools; the full record stays the
## debug-only trace.
static func summarize(record: Dictionary) -> Dictionary:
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
		stocks[r] = {
			"opening": e["opening"], "closing": e["closing"], "expected_change": e["closing"] - e["opening"],
			"background": e["background_applied"], "production": e["production"],
			"household_topup": e["household_topup"], "claims": e["claims_paid"], "housing": e["housing_paid"],
			"shortfall": e["background_shortfall"],
		}
	var needs := {}
	for need in NEED_IDS:
		var n: Dictionary = record["needs"][need]
		needs[need] = {"resource": n["resource"], "required": n["required"], "supplied": n["supplied"], "unmet": n["unmet"]}
	var total: int = migration["total_before"]
	var supported: int = migration["supported_population"]
	var pressure := "spare"
	if migration["overcrowded_by"] > 0:
		pressure = "overcrowded"
	elif migration["spare_capacity"] == 0:
		pressure = "full"
	return {
		"population": population,
		"workforce": {
			"available": workforce["available"], "capacity": workforce["capacity"].duplicate(),
			"assigned": workforce["assigned"].duplicate(), "assigned_total": workforce["assigned_total"],
			"housing_workers": workforce["housing_workers"], "idle": workforce["idle"],
			"output": workforce["output"].duplicate(),
		},
		"stocks": stocks,
		"needs": needs,
		"housing": {
			"units": housing["units_before"], "units_after": housing["units_after"], "built": housing["built"],
			"desired": housing["desired"], "residents_per_unit": housing["residents_per_unit"],
			"supported_population": supported, "occupancy": total, "spare": migration["spare_capacity"],
			"overcrowded_by": migration["overcrowded_by"], "pressure": pressure,
		},
		"migration": {
			"immigrants": migration["immigrants"], "emigrants": migration["emigrants"],
			"hardship": migration["hardship"], "hardship_months": migration["hardship_streak_after"],
			"emigration_after_months": migration["emigration_after_months"], "population_next": population_next,
		},
		"next_month": {
			"workforce": next_workforce["available"], "assigned": next_workforce["assigned_after"].duplicate(),
			"idle": next_workforce["idle"], "reduced": next_workforce["reduced"].duplicate(),
			"reduced_total": next_workforce["reduced_total"],
		},
		"overrides": (record["override_claims"] as Array).duplicate(),
		"warnings": describe_warnings(record),
	}


## Plain-language warnings for a month record, in a stable order; empty when
## nothing needs attention. Quantities only (no morale or politics).
static func describe_warnings(record: Dictionary) -> Array[String]:
	var lines: Array[String] = []
	for need in NEED_IDS:
		var n: Dictionary = record["needs"][need]
		if n["unmet"] > 0:
			var line := "%s: households are short %d of %d %s this month." % [NEED_LABELS[need], n["unmet"], n["required"], n["resource"]]
			if n["diverted_by_override"] > 0:
				line += " %d of it is set aside by this month's reserve override." % n["diverted_by_override"]
			lines.append(line)
	for r in RESOURCE_IDS:
		var shortfall: int = record["ledger"][r]["background_shortfall"]
		if shortfall > 0:
			lines.append("%s: everyday use is %d more than the store holds; the store runs empty." % [RESOURCE_LABELS[r], shortfall])
	var housing: Dictionary = record["housing"]
	if housing["built"] < housing["desired"]:
		var factors := PackedStringArray()
		for factor in housing["limited_by"]:
			factors.append(FACTOR_LABELS[factor])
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
		var parts := PackedStringArray()
		for job in JOB_IDS:
			if next_workforce["reduced"][job] > 0:
				parts.append("%s %d" % [JOB_LABELS[job], next_workforce["reduced"][job]])
		lines.append("Workers: %d fewer assigned workers next month (%s) because fewer adults remain." % [next_workforce["reduced_total"], ", ".join(parts)])
	for claim in CLAIM_IDS:
		var c: Dictionary = record["claims"][claim]
		if c["short"] > 0:
			lines.append("%s: %d of %d %s not supplied." % [CLAIM_LABELS[claim], c["short"], c["requested"], c["resource"]])
	return lines


## a + b, or an empty array when the sum leaves int64.
static func checked_add(a: int, b: int) -> PackedInt64Array:
	return P2RulesScript.checked_add(a, b)


## a * b for non-negative a and b, or an empty array on int64 overflow.
static func checked_mul(a: int, b: int) -> PackedInt64Array:
	return P2RulesScript.checked_mul(a, b)
