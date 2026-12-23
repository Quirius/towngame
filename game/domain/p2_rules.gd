class_name P2Rules
extends RefCounted
## P2 resources & households rules (approved P2 design, Stage A core), shared
## by P2Plan, P2Forecast, P2Resolver and P2GenerationEnvelope. Pure and
## deterministic: no RNG use, no storage, no UI.
##
## Stocks: integer non-negative coin, food, stone, wood (0..STOCK_MAX).
## Housing capacity is kept separately (housing_units, whole units only).
##
## One monthly ledger per resource, produced by allocate() for both Forecast
## and Seal:
##   closing = opening + routine_applied - household_topup - claims_paid - housing_paid
## routine_flow is the provisional net ordinary monthly flow: ordinary household
## production and consumption are already netted into it. A negative flow
## larger than the opening stock debits only the stock (routine_applied) and
## reports the rest as routine_shortfall; there is no debt and never a negative
## stock. Only unmet household basic needs supplied from the shared stockpile
## are new debits (household_topup). Every unit is debited exactly once.
##
## Allocation order (stable, documented P2 contract):
##   1. claims carrying this month's deliberate override ("reserve"), by
##      priority (high, normal, low) then claim id
##   2. household basic needs (default protection), by need id
##   3. high-priority claims, by claim id
##   4. organic housing (normal priority), then normal claims by claim id;
##      at equal (normal) priority housing goes first
##   5. low-priority claims, by claim id
## Each step takes min(requested, available); claims may be partly paid.
## Organic housing builds whole units only: built = min(desired, each material
## limit, labor limit), charged exactly once as built * unit cost; zero units
## means zero charge. desired = min(unhoused households, organic rate). Labor is
## reported in worker-equivalents (needed / used / available); it is not a
## stock and not a workforce allocation (P3).
##
## Fixture inputs (state fixture_inputs) are PROVISIONAL P2 FIXTURE PARAMETERS,
## not balance: routine flow, unmet basic needs, housing unit cost and labor,
## available construction labor and the organic housing rate. P3 replaces them
## with production, workforce and population rules. Households are a constant
## fixture count (no growth formula). Sample claims (claim_a, claim_b) are
## test stand-ins for P4 projects; paid amounts are consumed and produce
## nothing. Hardship is reported as quantities only (no morale/politics).
##
## Bounds keep every intermediate far below 2^53; sums and products that could
## grow are still computed with checked arithmetic.

const MonthStateScript := preload("res://domain/month_state.gd")
const WireScript := preload("res://domain/p2_wire.gd")

const RUN_KIND := "p2_resources"
## Stable order of every per-resource iteration.
const RESOURCE_IDS := ["coin", "food", "stone", "wood"]
## Basic need id -> resource that tops it up from the shared stockpile.
const NEED_RESOURCES := {"food": "food", "heating": "wood"}
const NEED_IDS := ["food", "heating"]
const CLAIM_IDS := ["claim_a", "claim_b"]
## Highest first.
const PRIORITIES := ["high", "normal", "low"]
const CLAIM_FIELDS := ["amount", "priority", "resource"]
const HOUSING_STEP := "housing"
const NEED_STEP_PREFIX := "need_"
const LABOR_FACTOR := "labor"

const SUBPAGE_CLAIMS := "claims"
const SUBPAGE_PROTECTION := "protection"

const STOCK_MAX := 1000000000000
const FLOW_LIMIT := 1000000
const NEED_MAX := 1000000
const CLAIM_AMOUNT_MAX := 1000000
const UNIT_COST_MAX := 10000
const LABOR_MAX := 1000000
const HOUSING_RATE_MAX := 1000
const HOUSEHOLDS_MAX := 1000000
const HOUSING_MAX := 1000000000


# --- Plan choices -------------------------------------------------------------
#
# Choice ids: <claim>_amount (int), <claim>_priority (PRIORITIES),
# <claim>_resource (RESOURCE_IDS) on subpage "claims"; they persist into the
# next baseline. <claim>_reserve (bool) on subpage "protection" is the
# deliberate per-month override: its baseline value is always false, so every
# new month starts with default household protection and an override is never
# inherited.

## Sorted choice ids (the stable iteration order).
static func choice_ids() -> Array[String]:
	var ids: Array[String] = []
	for claim in CLAIM_IDS:
		for field in CLAIM_FIELDS:
			ids.append("%s_%s" % [claim, field])
		ids.append(claim + "_reserve")
	ids.sort()
	return ids


static func subpage_ids() -> Array[String]:
	var ids: Array[String] = [SUBPAGE_CLAIMS, SUBPAGE_PROTECTION]
	return ids


static func ids_on_subpage(subpage: String) -> Array[String]:
	var ids: Array[String] = []
	for id in choice_ids():
		if subpage_of(id) == subpage:
			ids.append(id)
	return ids


static func subpage_of(id: String) -> String:
	return SUBPAGE_PROTECTION if id.ends_with("_reserve") else SUBPAGE_CLAIMS


static func is_choice(id: Variant) -> bool:
	return typeof(id) == TYPE_STRING and not choice_spec(id).is_empty()


## [claim id, field] of a choice id ("reserve" for the override); empty if unknown.
static func choice_spec(id: String) -> Array:
	for claim in CLAIM_IDS:
		if id.begins_with(claim + "_"):
			var field := id.substr(claim.length() + 1)
			if CLAIM_FIELDS.has(field) or field == "reserve":
				return [claim, field]
	return []


## True when value has exactly the type and range of the choice (no int/bool/
## float/string coercion).
static func is_valid_choice(id: Variant, value: Variant) -> bool:
	if not is_choice(id):
		return false
	match choice_spec(id)[1]:
		"amount":
			return typeof(value) == TYPE_INT and value >= 0 and value <= CLAIM_AMOUNT_MAX
		"priority":
			return typeof(value) == TYPE_STRING and PRIORITIES.has(value)
		"resource":
			return typeof(value) == TYPE_STRING and RESOURCE_IDS.has(value)
		"reserve":
			return typeof(value) == TYPE_BOOL
	return false


## Plan values implied by committed claims: standing settings, no override.
static func baseline_choices(claims: Dictionary) -> Dictionary:
	var values := {}
	for id in choice_ids():
		var spec := choice_spec(id)
		values[id] = false if spec[1] == "reserve" else claims[spec[0]][spec[1]]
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


## Claim settings {claim: {amount, priority, resource}} of validated choices.
static func claims_from_choices(choices: Dictionary) -> Dictionary:
	var claims := {}
	for claim in CLAIM_IDS:
		var settings := {}
		for field in CLAIM_FIELDS:
			settings[field] = choices["%s_%s" % [claim, field]]
		claims[claim] = settings
	return claims


## Override flags {claim: bool} of validated choices.
static func reserves_from_choices(choices: Dictionary) -> Dictionary:
	var reserves := {}
	for claim in CLAIM_IDS:
		reserves[claim] = choices[claim + "_reserve"]
	return reserves


# --- Schemas and validation ---------------------------------------------------

static func stocks_schema() -> Dictionary:
	var schema := {}
	for r in RESOURCE_IDS:
		schema[r] = "nat"
	return schema


static func claims_schema() -> Dictionary:
	var schema := {}
	for claim in CLAIM_IDS:
		schema[claim] = {"amount": "nat", "priority": "id", "resource": "id"}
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
		"construction_labor": "nat",
		"housing_labor_per_unit": "nat",
		"housing_unit_cost": cost,
		"organic_housing_max_units": "nat",
		"routine_flow": flow,
		"unmet_need": needs,
	}


static func allocation_schema() -> Dictionary:
	var ledger := {}
	var materials := {}
	for r in RESOURCE_IDS:
		ledger[r] = {
			"opening": "nat", "routine_flow": "int", "routine_applied": "int", "routine_shortfall": "nat",
			"household_topup": "nat", "claims_paid": "nat", "housing_paid": "nat", "closing": "nat",
		}
		materials[r] = {"needed": "nat", "paid": "nat"}
	var needs := {}
	for need in NEED_IDS:
		needs[need] = {"resource": "id", "required": "nat", "supplied": "nat", "unmet": "nat", "diverted_by_override": "nat"}
	var claims := {}
	for claim in CLAIM_IDS:
		claims[claim] = {"resource": "id", "priority": "id", "reserved": "bool", "requested": "nat", "paid": "nat", "short": "nat"}
	var housing := {
		"households": "nat", "units_before": "nat", "unhoused_before": "nat", "desired": "nat",
		"built": "nat", "units_after": "nat", "unhoused_after": "nat",
		"labor_available": "nat", "labor_per_unit": "nat", "labor_needed": "nat", "labor_used": "nat",
		"materials": materials, "limited_by": "id_set",
	}
	return {
		"allocation_order": "id_seq",
		"claims": claims,
		"housing": housing,
		"ledger": ledger,
		"needs": needs,
		"override_claims": "id_set",
	}


## Resolver outcome; draws_used is always 0 (P2 uses no randomness).
static func outcome_schema() -> Dictionary:
	return {"allocation": allocation_schema(), "draws_used": "nat", "from_month": "nat", "generation": "nat", "to_month": "nat"}


static func validate_stocks(stocks: Variant) -> Array[String]:
	var errors: Array[String] = []
	if typeof(WireScript.to_wire(stocks, stocks_schema(), "stocks", errors)) == TYPE_NIL:
		return errors
	for r in RESOURCE_IDS:
		if stocks[r] > STOCK_MAX:
			errors.append("stocks.%s: above %d" % [r, STOCK_MAX])
	return errors


static func validate_claims(claims: Variant) -> Array[String]:
	var errors: Array[String] = []
	if typeof(WireScript.to_wire(claims, claims_schema(), "claims", errors)) == TYPE_NIL:
		return errors
	for claim in CLAIM_IDS:
		var settings: Dictionary = claims[claim]
		if settings["amount"] > CLAIM_AMOUNT_MAX:
			errors.append("claims.%s.amount: above %d" % [claim, CLAIM_AMOUNT_MAX])
		if not PRIORITIES.has(settings["priority"]):
			errors.append("claims.%s.priority: unknown priority" % claim)
		if not RESOURCE_IDS.has(settings["resource"]):
			errors.append("claims.%s.resource: unknown resource" % claim)
	return errors


static func validate_inputs(inputs: Variant) -> Array[String]:
	var errors: Array[String] = []
	if typeof(WireScript.to_wire(inputs, inputs_schema(), "fixture_inputs", errors)) == TYPE_NIL:
		return errors
	for r in RESOURCE_IDS:
		var flow: int = inputs["routine_flow"][r]
		if flow < -FLOW_LIMIT or flow > FLOW_LIMIT:
			errors.append("fixture_inputs.routine_flow.%s: outside +-%d" % [r, FLOW_LIMIT])
		if inputs["housing_unit_cost"][r] > UNIT_COST_MAX:
			errors.append("fixture_inputs.housing_unit_cost.%s: above %d" % [r, UNIT_COST_MAX])
	for need in NEED_IDS:
		if inputs["unmet_need"][need] > NEED_MAX:
			errors.append("fixture_inputs.unmet_need.%s: above %d" % [need, NEED_MAX])
	if inputs["housing_labor_per_unit"] > UNIT_COST_MAX:
		errors.append("fixture_inputs.housing_labor_per_unit: above %d" % UNIT_COST_MAX)
	if inputs["construction_labor"] > LABOR_MAX:
		errors.append("fixture_inputs.construction_labor: above %d" % LABOR_MAX)
	if inputs["organic_housing_max_units"] > HOUSING_RATE_MAX:
		errors.append("fixture_inputs.organic_housing_max_units: above %d" % HOUSING_RATE_MAX)
	return errors


static func validate_counts(housing_units: Variant, households: Variant) -> Array[String]:
	var errors: Array[String] = []
	if typeof(housing_units) != TYPE_INT or housing_units < 0 or housing_units > HOUSING_MAX:
		errors.append("housing_units: must be 0..%d" % HOUSING_MAX)
	if typeof(households) != TYPE_INT or households < 0 or households > HOUSEHOLDS_MAX:
		errors.append("households: must be 0..%d" % HOUSEHOLDS_MAX)
	return errors


# --- Allocation ---------------------------------------------------------------

## Stable step order for claims and their override flags (see header).
static func allocation_order(claims: Dictionary, reserves: Dictionary) -> Array:
	var order := []
	for priority in PRIORITIES:
		for claim in CLAIM_IDS:
			if reserves[claim] and claims[claim]["priority"] == priority:
				order.append(claim)
	for need in NEED_IDS:
		order.append(NEED_STEP_PREFIX + need)
	for priority in PRIORITIES:
		if priority == "normal":
			order.append(HOUSING_STEP)
		for claim in CLAIM_IDS:
			if not reserves[claim] and claims[claim]["priority"] == priority:
				order.append(claim)
	return order


## The single monthly allocation. Returns the allocation record (see
## allocation_schema(); ints in memory) or {} after appending to errors when an
## input is invalid or a stock would leave 0..STOCK_MAX. Inputs are not mutated.
static func allocate(opening: Dictionary, units_before: int, households: int, inputs: Dictionary, claims: Dictionary, reserves: Dictionary, errors: Array[String]) -> Dictionary:
	var problems := validate_stocks(opening)
	problems.append_array(validate_counts(units_before, households))
	problems.append_array(validate_inputs(inputs))
	problems.append_array(validate_claims(claims))
	var reserve_errors: Array[String] = []
	var reserve_schema := {}
	for claim in CLAIM_IDS:
		reserve_schema[claim] = "bool"
	if typeof(WireScript.to_wire(reserves, reserve_schema, "reserves", reserve_errors)) == TYPE_NIL:
		problems.append_array(reserve_errors)
	if not problems.is_empty():
		for problem in problems:
			errors.append("allocation: " + problem)
		return {}

	var ledger := {}
	var available := {}
	for r in RESOURCE_IDS:
		var o: int = opening[r]
		var flow: int = inputs["routine_flow"][r]
		var gross := checked_add(o, flow)
		if gross.is_empty() or gross[0] > STOCK_MAX:
			errors.append("allocation: %s would exceed the stock limit %d (opening %d, routine flow %d)" % [r, STOCK_MAX, o, flow])
			return {}
		var applied: int = flow if gross[0] >= 0 else -o
		ledger[r] = {
			"opening": o, "routine_flow": flow, "routine_applied": applied,
			"routine_shortfall": 0 if gross[0] >= 0 else -gross[0],
			"household_topup": 0, "claims_paid": 0, "housing_paid": 0, "closing": 0,
		}
		available[r] = o + applied
	# What default protection would have had: overrides do not debit it.
	var unreserved := available.duplicate()

	var order := allocation_order(claims, reserves)
	var needs := {}
	var claim_results := {}
	var housing := {}
	for step in order:
		var step_id: String = step
		if step_id == HOUSING_STEP:
			housing = _allocate_housing(available, ledger, units_before, households, inputs, errors)
			if housing.is_empty():
				return {}
		elif step_id.begins_with(NEED_STEP_PREFIX):
			var need := step_id.substr(NEED_STEP_PREFIX.length())
			var r: String = NEED_RESOURCES[need]
			var required: int = inputs["unmet_need"][need]
			var supplied: int = mini(required, available[r])
			var by_default: int = mini(required, unreserved[r])
			available[r] -= supplied
			unreserved[r] -= by_default
			ledger[r]["household_topup"] += supplied
			needs[need] = {
				"resource": r, "required": required, "supplied": supplied,
				"unmet": required - supplied, "diverted_by_override": by_default - supplied,
			}
		else:
			var settings: Dictionary = claims[step_id]
			var r: String = settings["resource"]
			var requested: int = settings["amount"]
			var paid: int = mini(requested, available[r])
			available[r] -= paid
			ledger[r]["claims_paid"] += paid
			claim_results[step_id] = {
				"resource": r, "priority": settings["priority"], "reserved": reserves[step_id],
				"requested": requested, "paid": paid, "short": requested - paid,
			}

	for r in RESOURCE_IDS:
		var entry: Dictionary = ledger[r]
		entry["closing"] = available[r]
		var identity: int = entry["opening"] + entry["routine_applied"] - entry["household_topup"] - entry["claims_paid"] - entry["housing_paid"]
		if identity != entry["closing"] or entry["closing"] < 0 or entry["closing"] > STOCK_MAX:
			errors.append("allocation: ledger identity violated for %s" % r)
			return {}
	var overrides := []
	for claim in CLAIM_IDS:
		if reserves[claim]:
			overrides.append(claim)
	return {
		"allocation_order": order,
		"claims": claim_results,
		"housing": housing,
		"ledger": ledger,
		"needs": needs,
		"override_claims": overrides,
	}


## Whole-unit organic housing on the remaining stock; debits available/ledger.
@warning_ignore("integer_division")
static func _allocate_housing(available: Dictionary, ledger: Dictionary, units_before: int, households: int, inputs: Dictionary, errors: Array[String]) -> Dictionary:
	var unhoused_before := maxi(0, households - units_before)
	var desired: int = mini(unhoused_before, inputs["organic_housing_max_units"])
	var built := desired
	var limited := []
	var costs: Dictionary = inputs["housing_unit_cost"]
	for r in RESOURCE_IDS:
		var cost: int = costs[r]
		if cost > 0 and available[r] / cost < desired:
			limited.append(r)
			built = mini(built, available[r] / cost)
	var labor: int = inputs["construction_labor"]
	var labor_per_unit: int = inputs["housing_labor_per_unit"]
	if labor_per_unit > 0 and labor / labor_per_unit < desired:
		limited.append(LABOR_FACTOR)
		built = mini(built, labor / labor_per_unit)
	limited.sort()

	var materials := {}
	for r in RESOURCE_IDS:
		var needed := checked_mul(desired, costs[r])
		var paid := checked_mul(built, costs[r])
		if needed.is_empty() or paid.is_empty() or paid[0] > available[r]:
			errors.append("allocation: housing cost of %s out of range" % r)
			return {}
		available[r] -= paid[0]
		ledger[r]["housing_paid"] += paid[0]
		materials[r] = {"needed": needed[0], "paid": paid[0]}
	var labor_needed := checked_mul(desired, labor_per_unit)
	var labor_used := checked_mul(built, labor_per_unit)
	var units_after := checked_add(units_before, built)
	if labor_needed.is_empty() or labor_used.is_empty() or units_after.is_empty() or units_after[0] > HOUSING_MAX:
		errors.append("allocation: housing totals out of range")
		return {}
	return {
		"households": households, "units_before": units_before, "unhoused_before": unhoused_before,
		"desired": desired, "built": built, "units_after": units_after[0],
		"unhoused_after": maxi(0, households - units_after[0]),
		"labor_available": labor, "labor_per_unit": labor_per_unit,
		"labor_needed": labor_needed[0], "labor_used": labor_used[0],
		"materials": materials, "limited_by": limited,
	}


## Canonical text of an allocation record (for exact comparisons); "" if the
## record does not match allocation_schema().
static func allocation_text(allocation: Dictionary) -> String:
	var errors: Array[String] = []
	var wire: Variant = WireScript.to_wire(allocation, allocation_schema(), "allocation", errors)
	return "" if typeof(wire) == TYPE_NIL else JSON.stringify(wire, "", true)


## Checks a decoded outcome against the state it produced: the allocation is
## recomputed from its own opening stocks, housing and claims with the state's
## fixture inputs and must match exactly, and its closing values must be the
## state's. Returns problems; empty when consistent.
static func check_outcome(outcome: Dictionary, month: int, generation: int, stocks: Dictionary, housing_units: int, households: int, inputs: Dictionary, claims: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	if outcome["to_month"] != month or outcome["from_month"] != month - 1 or outcome["generation"] != generation:
		errors.append("outcome: month/generation do not match saved state")
		return errors
	if outcome["draws_used"] != 0:
		errors.append("outcome: P2 months draw no random numbers")
		return errors
	var allocation: Dictionary = outcome["allocation"]
	var opening := {}
	for r in RESOURCE_IDS:
		opening[r] = allocation["ledger"][r]["opening"]
	var used_claims := {}
	var reserves := {}
	for claim in CLAIM_IDS:
		var entry: Dictionary = allocation["claims"][claim]
		used_claims[claim] = {"amount": entry["requested"], "priority": entry["priority"], "resource": entry["resource"]}
		reserves[claim] = entry["reserved"]
	if used_claims != claims:
		errors.append("outcome: claims do not match the saved standing claims")
		return errors
	var housing: Dictionary = allocation["housing"]
	if housing["households"] != households:
		errors.append("outcome: households do not match saved state")
		return errors
	var recomputed := allocate(opening, housing["units_before"], households, inputs, used_claims, reserves, errors)
	if recomputed.is_empty():
		return errors
	if allocation_text(recomputed) != allocation_text(allocation):
		errors.append("outcome: allocation does not match the P2 rules")
		return errors
	for r in RESOURCE_IDS:
		if allocation["ledger"][r]["closing"] != stocks[r]:
			errors.append("outcome: closing %s does not match saved stock" % r)
			return errors
	if housing["units_after"] != housing_units:
		errors.append("outcome: housing units do not match saved state")
	return errors


## Plain-language quantities for every shortage in an allocation (for views;
## no morale or political interpretation). Empty when nothing was short.
static func describe_shortages(allocation: Dictionary) -> Array[String]:
	var lines: Array[String] = []
	for r in RESOURCE_IDS:
		var shortfall: int = allocation["ledger"][r]["routine_shortfall"]
		if shortfall > 0:
			lines.append("%s: routine flow exceeded the stock by %d (stock emptied, not carried as debt)" % [r, shortfall])
	for need in NEED_IDS:
		var entry: Dictionary = allocation["needs"][need]
		if entry["unmet"] > 0:
			var line := "%s: households lack %d of %d %s needed from the stockpile" % [need, entry["unmet"], entry["required"], entry["resource"]]
			if entry["diverted_by_override"] > 0:
				line += " (%d reserved for other use by this month's override)" % entry["diverted_by_override"]
			lines.append(line)
	for claim in CLAIM_IDS:
		var entry: Dictionary = allocation["claims"][claim]
		if entry["short"] > 0:
			lines.append("%s: %d of %d %s not supplied" % [claim, entry["short"], entry["requested"], entry["resource"]])
	var housing: Dictionary = allocation["housing"]
	if housing["built"] < housing["desired"]:
		lines.append("housing: %d of %d desired units built, limited by %s (labor needed %d, used %d, available %d worker-equivalents)" % [
			housing["built"], housing["desired"], ", ".join(PackedStringArray(housing["limited_by"])),
			housing["labor_needed"], housing["labor_used"], housing["labor_available"]])
	if housing["unhoused_after"] > 0:
		lines.append("housing: %d households without a housing unit" % housing["unhoused_after"])
	return lines


## a + b, or an empty array when the sum leaves int64.
static func checked_add(a: int, b: int) -> PackedInt64Array:
	if b > 0 and a > MonthStateScript.INT64_MAX - b:
		return PackedInt64Array()
	if b < 0 and a < MonthStateScript.INT64_MIN - b:
		return PackedInt64Array()
	return PackedInt64Array([a + b])


## a * b for non-negative a and b, or an empty array on int64 overflow.
@warning_ignore("integer_division")
static func checked_mul(a: int, b: int) -> PackedInt64Array:
	if a < 0 or b < 0:
		return PackedInt64Array()
	if a != 0 and b > MonthStateScript.INT64_MAX / a:
		return PackedInt64Array()
	return PackedInt64Array([a * b])
