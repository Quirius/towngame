class_name P16Rules
extends RefCounted
## P16 Starting Geography (owner-approved P16 packet, 0.16.0). Pure and
## deterministic: no RNG, no storage, no UI. docs/P16_STARTING_GEOGRAPHY.md
## is the player-facing statement; every coefficient lives in
## domain/p16_geography.gd and is PROVISIONAL.
##
## P16 is the P15 economy (research, signed treasury, Sawmill, Market,
## construction, crises, policies, Legacy) with one fixed region per run and
## nothing else. The month is P15Rules.simulate's, step for step, with three
## regional differences derived from the region identity only:
##   Production. Each job's healthy output (after the season, the crisis and
##     the Irrigation relief) is scaled by the region's production % with a
##     carry of hundredths per resource (geography.carry):
##       units = output x pct + carry; made = units / 100; carry = units % 100
##     then the Legacy talent bonus is applied on the regional output, as on
##     any output, and the storage caps at the closing. Labor, sickness,
##     cover, milling (1 Wood -> 1 Plank) and household rates are unchanged.
##   Trade. The shared trade capacity is floor(P15 capacity x capacity %);
##     each good's monthly supply (imports) and demand (exports) is floor(quote
##     x supply % or demand %). Prices, reserves, limits, store room and the
##     Coin budget are P13/P14's, unchanged, and still bound every order.
##   Crises. The P12 crisis harm is scaled (drought: food lost, storms: wood
##     lost, epidemic: the absent share) by the region's crisis %; the crisis
##     schedule, timing, duration and World Pressure are untouched, and the
##     Irrigation relief and the Infirmary work on the regional harm once.
## The neutral fixture region gives exactly the P15 month record plus the
## geography block (strip_wrapper). The score is P12's: no regional bonus.
const P15 := preload("res://domain/p15_rules.gd")
const P14 := preload("res://domain/p14_rules.gd")
const P13 := preload("res://domain/p13_rules.gd")
const P12 := preload("res://domain/p12_rules.gd")
const P4 := preload("res://domain/p4_rules.gd")
const P3 := preload("res://domain/p3_rules.gd")
const Market := preload("res://domain/p13_market.gd")
const PMarket := preload("res://domain/p14_market.gd")
const Geo := preload("res://domain/p16_geography.gd")
const Wire := preload("res://domain/p4_wire.gd")

const RULES_ID := "p16_geography_v1"
const RESOURCE_IDS := P15.RESOURCE_IDS
const STORED := P15.STORED
const JOB_IDS := P15.JOB_IDS
const PLANKS := P15.PLANKS
const STOCK_MAX := P15.STOCK_MAX
const COIN_MIN := P15.COIN_MIN
const WRAPPER_KEYS: Array[String] = ["geography"]


# --- Geography block -----------------------------------------------------------------

static func carry_schema() -> Dictionary:
	return {"food": "nat", "stone": "nat", "wood": "nat"}


## The town's committed geography: the region identity and the production
## carry of hundredths per resource.
static func geography_schema() -> Dictionary:
	return {"archetype": "id", "carry": carry_schema(), "trait": "id"}


static func zero_carry() -> Dictionary:
	return {"food": 0, "stone": 0, "wood": 0}


static func default_geography(region: Dictionary) -> Dictionary:
	return {"archetype": region["archetype"], "carry": zero_carry(), "trait": region["trait"]}


static func region_of(geography: Dictionary) -> Dictionary:
	return Geo.region(str(geography.get("archetype", "")), str(geography.get("trait", "")))


## Structure, a known archetype with a compatible trait (or the neutral
## fixture when permitted) and a carry below one unit.
static func validate_geography(geography: Variant, permit_neutral: bool = true) -> Array[String]:
	var errors: Array[String] = []
	if typeof(Wire.to_wire(geography, geography_schema(), "geography", errors)) == TYPE_NIL:
		return errors
	if not Geo.valid_region(region_of(geography), permit_neutral):
		errors.append("geography: unknown archetype or incompatible trait '%s'" % Geo.region_key(region_of(geography)))
		return errors
	for r in Geo.RESOURCES:
		if int(geography["carry"][r]) >= Geo.CARRY_UNIT:
			errors.append("geography.carry.%s: must be below %d" % [r, Geo.CARRY_UNIT])
	if Geo.is_neutral(region_of(geography)) and geography["carry"] != zero_carry():
		errors.append("geography: the neutral fixture carries nothing")
	return errors


# --- Regional trade ------------------------------------------------------------------

static func trade_capacity(inputs: Dictionary, buildings: Dictionary, region: Dictionary) -> int:
	return Geo.scaled(P15.trade_capacity(inputs, buildings), Geo.capacity_pct(region), Market.CAPACITY_MAX)


static func _regional_quote(region: Dictionary, good: String, quote: Dictionary) -> Dictionary:
	var out := quote.duplicate(true)
	out["supply"] = Geo.scaled(int(quote["supply"]), Geo.availability_pct(region, "supply", good), Market.CAPACITY_MAX)
	out["demand"] = Geo.scaled(int(quote["demand"]), Geo.availability_pct(region, "demand", good), Market.CAPACITY_MAX)
	return out


## The month's Food, Stone and Wood quotes with the regional availability
## (prices untouched).
static func regional_quotes(region: Dictionary, quotes: Dictionary) -> Dictionary:
	var out := {}
	for good in quotes:
		out[good] = _regional_quote(region, str(good), quotes[good])
	return out


static func regional_plank_quote(region: Dictionary, quote: Dictionary) -> Dictionary:
	return _regional_quote(region, PLANKS, quote)


# --- Simulation ---------------------------------------------------------------------

## The single monthly simulation (P15Rules.simulate with the region; see the
## header). modifiers: the P12 month modifiers WITHOUT the region (the crisis
## severity is applied here, once); quotes and plank_quote: the P13/P14
## quotes WITHOUT the region. Returns the month record or {} with errors.
@warning_ignore("integer_division")
static func simulate(opening: Dictionary, inputs: Dictionary, plan: Dictionary, errors: Array[String], modifiers: Dictionary,
		quotes: Dictionary, plank_quote: Dictionary, geography: Dictionary) -> Dictionary:
	var problems := validate_geography(geography)
	if problems.is_empty():
		problems = P15.validate_modifiers(modifiers)
	if problems.is_empty():
		problems = P15.validate_inputs(inputs)
	if problems.is_empty():
		problems = P15.validate_opening(opening, inputs)
	if problems.is_empty():
		problems = P15.validate_plan(opening, inputs, plan)
	if problems.is_empty():
		problems = Market.validate_quotes(quotes)
	if problems.is_empty():
		problems = P14.validate_plank_quote(plank_quote)
	if not problems.is_empty():
		for problem in problems:
			errors.append("simulation: " + problem)
		return {}
	var region := region_of(geography)
	var carry_before: Dictionary = (geography["carry"] as Dictionary).duplicate()
	var mods: Dictionary = Geo.scale_crisis(region, modifiers)
	var o: Dictionary = opening.duplicate(true)
	var pl: Dictionary = plan.duplicate(true)
	var q: Dictionary = regional_quotes(region, quotes)
	var pq: Dictionary = regional_plank_quote(region, plank_quote)
	var orders: Dictionary = pl["market_orders"]
	var works: Dictionary = pl["works"]
	var research_plan: Dictionary = pl["research"]
	var trade_orders := PMarket.all_orders(orders, works["plank_order"])
	var trade_quotes: Dictionary = q.duplicate(true)
	trade_quotes[PLANKS] = pq
	var month: int = o["month"]
	var population: Dictionary = o["population"]
	var adults: int = population[P15.WORKING_GROUP]
	var capacity := P15.job_capacity(inputs, o["buildings"])
	var storage := P15.storage_capacity(inputs, o["buildings"])
	var plank_cap := P15.plank_storage(inputs, o["buildings"])
	var trade_storage: Dictionary = storage.duplicate()
	trade_storage[PLANKS] = plank_cap
	var trade_base := P15.trade_capacity(inputs, o["buildings"])
	var trade_cap := trade_capacity(inputs, o["buildings"], region)
	var commission: Dictionary = pl["commission"]
	var commissioning: bool = commission["kind"] != P15.NO_KIND
	var discovery: String = research_plan["commission"]
	var researching: bool = discovery != P15.NO_DISCOVERY
	var mill_planned: int = works["mill_workers"]
	var scholars_planned: int = research_plan["scholars"]
	var infirmary := P15.infirmary_step(inputs, o["buildings"], P4.absent_count(adults, mods["absent_pct"]))
	var sick_total: int = infirmary["after"]
	var absent := P15.absent_shares(o, pl, sick_total)
	if absent.is_empty():
		errors.append("simulation: absent workers out of range")
		return {}

	# Standing assignments, the Sawmill, the scholars and the idle adults.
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
	var idle_planned: int = adults - assigned_total - mill_planned - scholars_planned - project_workers
	var cover := P15.allocate_cover(pl, absent, idle_planned)

	# 1. Staffed production with the opening capacity (planned - sick + cover);
	# food with the Irrigation works' drought relief; then the region.
	var output := {}
	var effective := {}
	var production := {}
	for r in RESOURCE_IDS:
		production[r] = 0
	var job_working := 0
	var irrigation := {}
	var regional := {}
	var carry_after := zero_carry()
	for job in JOB_IDS:
		var working: int = int(assigned[job]) - int(absent[job]) + int(cover["by_role"][job])
		var amount := 0
		if job == "food":
			var food := P15.food_output(working, inputs, mods, o["buildings"])
			if food.is_empty():
				errors.append("simulation: food output out of range")
				return {}
			amount = food[0]
			irrigation = food[1]
		else:
			var made := P4.job_output(job, working, inputs, mods)
			if made.is_empty():
				errors.append("simulation: %s output out of range" % job)
				return {}
			amount = made[0]
		var resource: String = P3.JOB_RESOURCES[job]
		var pct := Geo.production_pct(region, resource)
		var yielded := Geo.produce(amount, pct, int(carry_before.get(resource, 0)))
		if yielded.is_empty() or yielded[0] > STOCK_MAX:
			errors.append("simulation: %s regional output out of range" % job)
			return {}
		regional[resource] = {"base": amount, "carry_after": yielded[1], "carry_before": int(carry_before.get(resource, 0)),
			"delta": yielded[0] - amount, "made": yielded[0], "pct": pct}
		carry_after[resource] = yielded[1]
		amount = yielded[0]
		effective[job] = working
		job_working += working
		output[job] = amount
		production[resource] += amount
	for r in P4.LEGACY_RESOURCES:
		var bonus := P4.legacy_bonus(production[r], mods[r + "_bonus_bp"], mods[r + "_carry"])
		if bonus.is_empty():
			errors.append("simulation: %s talent bonus out of range" % r)
			return {}
		production[r] += bonus[0]
	var idle_for_housing: int = int(cover["pool"]) - int(cover["applied"])

	# 2. Ledger opening, background flow and production; the Plank ledger; the
	# new discovery's up-front Coin from the opening treasury.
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
		var applied: int = flow if gross >= 0 or r == "coin" else -(opening_stock + made)
		ledger[r] = {
			"background_applied": applied, "background_flow": flow, "background_shortfall": 0 if gross >= 0 or r == "coin" else -gross,
			"closing": 0, "household_topup": 0, "housing_paid": 0, "market_bought": 0, "market_earned": 0, "market_paid": 0,
			"market_sold": 0, "opening": opening_stock, "overflow_lost": 0, "production": made, "project_upfront_paid": 0,
			"project_work_paid": 0, "tax_income": 0,
		}
		available[r] = opening_stock + made + applied
	ledger["coin"]["research_upfront_paid"] = 0
	ledger["coin"]["research_work_paid"] = 0
	var research_upfront: int = P15.discovery_spec(inputs, discovery)["coin_upfront"] if researching else 0
	available["coin"] -= research_upfront
	ledger["coin"]["research_upfront_paid"] = research_upfront
	var plank_opening: int = o["works"]["planks"]
	ledger[PLANKS] = {"closing": 0, "market_bought": 0, "market_earned": 0, "market_paid": 0, "market_sold": 0, "opening": plank_opening,
		"overflow_lost": 0, "produced": 0, "project_upfront_paid": 0, "project_work_paid": 0}
	available[PLANKS] = plank_opening
	var unreserved := available.duplicate()

	# 3-5. Projects, imports, needs and housing in the P4 allocation order.
	var total_before := P3.population_total(population)
	var claims := P13.household_claims(total_before, inputs, mods, errors)
	if claims.is_empty():
		return {}
	var openings: int = int(inputs["immigration_max_per_month"]) * int(mods["immigration_pct"]) / 100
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
		if step_id.begins_with(P15.NEED_STEP_PREFIX) and imports.is_empty():
			var pending := {}
			if commissioning and not commission_done:
				pending = (P15.next_cost(o, inputs, commission["kind"])["upfront"] as Dictionary).duplicate()
				pending[PLANKS] = P15.next_plank_cost(o, inputs, commission["kind"])["upfront"]
			imports = PMarket.run_imports(trade_orders, trade_quotes, claims, pending, trade_storage, trade_cap, available, unreserved, ledger)
			after_import = available.duplicate()
		if step_id == P15.HOUSING_STEP:
			var housing_arrears: int = mini(0, available["coin"])
			available["coin"] -= housing_arrears
			housing = P12.allocate_housing(available, ledger, o["housing_units"], total_before, idle_for_housing, openings, inputs, errors)
			available["coin"] += housing_arrears
			if housing.is_empty():
				return {}
		elif step_id.begins_with(P15.NEED_STEP_PREFIX):
			var need := step_id.substr(P15.NEED_STEP_PREFIX.length())
			var entry := P12._need_step(need, total_before, inputs, mods, available, unreserved, ledger, errors)
			if entry.is_empty():
				return {}
			needs[need] = entry
		elif step_id == P15.COMMISSION_STEP:
			var working: int = int(commission["workers"]) - int(absent[P15.COMMISSION_STEP]) + int(cover["by_role"][P15.COMMISSION_STEP])
			commission_result = P14._commission_step(o, inputs, commission, available, ledger, errors, working, after_import)
			commission_done = true
			if commission_result.is_empty():
				return {}
		else:
			var committed: Dictionary = committed_by_id[step_id]
			var planned: Dictionary = planned_by_id[step_id]
			var working: int = int(planned["workers"]) - int(absent[step_id]) + int(cover["by_role"][step_id])
			var project_arrears: int = mini(0, available["coin"])
			available["coin"] -= project_arrears
			var result := P14._project_step(committed, planned, inputs, available, ledger, errors, working)
			available["coin"] += project_arrears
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
	var mill := P14.mill_step(inputs, o["buildings"], works, absent, cover, int(needs["heating"]["unmet"]), plank_cap, available, ledger)

	# Exports of what is left above the reserves, before taxes and the cap.
	var unmet_by_good := {"food": needs["food"]["unmet"], PLANKS: 0, "stone": 0, "wood": needs["heating"]["unmet"]}
	var floors := {}
	if int(mill["places"]) > 0:
		floors["wood"] = works["mill_reserve"]
	var exports := PMarket.run_exports(trade_orders, trade_quotes, unmet_by_good, trade_cap - int(imports["used"]), available, ledger,
		imports["entries"], floors)

	# Work actually done, homes, the Sawmill and the scholars on duty.
	var project_working := 0
	for res in project_results:
		project_working += int(res["work_done"])
	project_working += int(commission_result["work_done"])
	var housing_workers: int = housing["workers_used"]
	var mill_working: int = mill["workers_used"]
	var scholar_sick: int = absent.get(P15.SCHOLAR_ROLE, 0)
	var scholar_cover: int = cover["by_role"].get(P15.SCHOLAR_ROLE, 0)
	var scholars_working: int = scholars_planned - scholar_sick + scholar_cover
	var healthy: int = adults - sick_total
	var working_total: int = job_working + project_working + housing_workers + mill_working + scholars_working
	var resting: int = healthy - working_total
	if resting < 0 or project_working > project_workers or mill_working > int(mill["effective"]) or scholars_working < 0:
		errors.append("simulation: labor conservation violated")
		return {}

	# Taxes at closing, then the research work, then the stores.
	var tax_work: int = mods["tax_work_rate"]
	var tax_idle: int = mods["tax_idle_rate"]
	var tax_income: int = (working_total * tax_work + resting * tax_idle) / 100
	available["coin"] += tax_income
	ledger["coin"]["tax_income"] = tax_income
	var research := P15.research_step(o, inputs, research_plan, scholars_working, scholar_sick, scholar_cover, available, ledger)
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
		var floor_value: int = COIN_MIN if r == "coin" else 0
		if P15.ledger_identity(entry) != entry["closing"] or int(entry["closing"]) < floor_value or int(entry["closing"]) > STOCK_MAX:
			errors.append("simulation: ledger identity violated for %s" % r)
			return {}
	if P14.plank_identity(ledger[PLANKS]) != int(ledger[PLANKS]["closing"]) or int(ledger[PLANKS]["closing"]) < 0:
		errors.append("simulation: ledger identity violated for planks")
		return {}
	var plank_ledger: Dictionary = ledger[PLANKS]
	ledger.erase(PLANKS)
	var idle: int = adults - assigned_total - mill_planned - scholars_planned - project_workers - int(cover["applied"]) - housing_workers
	if idle < 0 or assigned_total + mill_planned + scholars_planned + project_workers + int(cover["applied"]) + housing_workers + idle != adults:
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
		if res["status"] == P15.STATUS_CANCELLED:
			continue
		if res["status"] == P15.STATUS_COMPLETED:
			buildings_after[res["kind"]] += 1
			released += int(res["workers"])
			continue
		continuing.append(P12._carried(res))
	var next_seq_after: int = o["next_project_seq"]
	var spent := 0
	if commission_result["status"] == P15.STATUS_BLOCKED:
		released += int(commission_result["workers"])
	elif commission_result["status"] != P15.STATUS_NONE:
		spent = 1
		next_seq_after += 1
		if commission_result["status"] == P15.STATUS_COMPLETED:
			buildings_after[commission_result["kind"]] += 1
			released += int(commission_result["workers"])
		else:
			continuing.append(P12._carried(commission_result))
	if researching:
		spent = 1

	# 8. Next-month workforce (P4): idle first, then largest remainder.
	var shrink := P15.next_workforce(assigned, mill_planned, scholars_planned, continuing, migration, released)
	if shrink.is_empty():
		errors.append("simulation: workforce reduction out of range")
		return {}
	var next_wf: Dictionary = shrink[0]

	var overrides := []
	for res in project_results:
		if res["reserved"]:
			overrides.append(res["id"])
	if commissioning and commission["reserve"]:
		overrides.append(P15.COMMISSION_STEP)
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
	var trade_next := trade_capacity(inputs, buildings_after, region)
	var market := {
		"budget": imports["budget"], "bought": bought, "capacity": trade_cap, "capacity_next": trade_next,
		"earned": exports["earned"], "entries": entries, "export_order": P14._without_planks(exports["order"]),
		"import_order": P14._without_planks(imports["order"]), "left": trade_cap - int(imports["used"]) - int(exports["used"]),
		"momentum_after": Market.momentum_after(momentum_before, bought, sold), "momentum_before": momentum_before.duplicate(),
		"orders": orders.duplicate(true), "paid": imports["spent"], "quotes": q, "rules": Market.RULES_ID, "sold": sold,
		"used": int(imports["used"]) + int(exports["used"]),
	}
	var plank_momentum: int = o["works"]["plank_momentum"]
	var counts_before := P14.upgrade_counts(o)
	var works_record := {
		"export_order": (exports["order"] as Array).duplicate(), "import_order": (imports["order"] as Array).duplicate(), "mill": mill,
		"mill_next": shrink[1], "plan": works.duplicate(true), "plank_entry": plank_entry, "plank_momentum_after":
		PMarket.momentum_after(plank_momentum, plank_ledger["market_bought"], plank_ledger["market_sold"]), "plank_momentum_before": plank_momentum,
		"plank_quote": pq, "plank_storage": {"before_cap": plank_before_cap, "capacity": plank_cap, "lost": plank_lost,
		"next": P15.plank_storage(inputs, buildings_after)}, "planks": plank_ledger, "rules": P14.RULES_ID,
		"upgrades": {"capacity_bonus": inputs["works"]["upgrade_capacity_bonus"], "eligible": counts_before["eligible"], "markets": counts_before["markets"],
		"queued": counts_before["queued"], "upgraded": counts_before["upgraded"]},
	}
	var treasury := P15.debt_block(o["stocks"]["coin"], ledger["coin"]["closing"], o["research"]["debt_months"], working_total, resting,
		research_upfront, research["cost"])
	var institutions := {
		"granary_upgrades": o["buildings"][P15.GRANARY_UPGRADE_KIND], "granary_food": int(o["buildings"][P15.GRANARY_UPGRADE_KIND]) * int(inputs["research"]["granary_upgrade_food"]),
		"granary_food_next": int(buildings_after[P15.GRANARY_UPGRADE_KIND]) * int(inputs["research"]["granary_upgrade_food"]),
		"infirmary": infirmary, "irrigation": irrigation, "scholar_places_next": P15.scholar_places(inputs, buildings_after),
	}
	var research_record := {
		"active_after": research["active_after"], "commission": {"id": discovery, "upfront": research_upfront}, "institutions": institutions,
		"plan": research_plan.duplicate(), "rules": P15.RULES_ID, "scholars_next": shrink[2], "work": research,
	}
	var availability := {}
	var all_quotes: Dictionary = quotes.duplicate()
	all_quotes[PLANKS] = plank_quote
	for good in Geo.GOODS:
		var raw: Dictionary = all_quotes[good]
		var now: Dictionary = trade_quotes[good]
		availability[good] = {"demand": now["demand"], "demand_base": raw["demand"], "demand_pct": Geo.availability_pct(region, "demand", good),
			"supply": now["supply"], "supply_base": raw["supply"], "supply_pct": Geo.availability_pct(region, "supply", good)}
	var crisis := {
		"drought": {"kept_base": modifiers["food_crisis_pct"], "kept": mods["food_crisis_pct"], "pct": Geo.crisis_pct(region, "drought"),
			"active": int(modifiers["food_crisis_pct"]) < 100},
		"epidemic": {"absent_base": modifiers["absent_pct"], "absent": mods["absent_pct"], "pct": Geo.crisis_pct(region, "epidemic"),
			"active": int(modifiers["absent_pct"]) > 0, "sick_base": P4.absent_count(adults, modifiers["absent_pct"]),
			"sick": P4.absent_count(adults, mods["absent_pct"])},
		"storms": {"kept_base": modifiers["wood_output_pct"], "kept": mods["wood_output_pct"], "pct": Geo.crisis_pct(region, "storms"),
			"active": int(modifiers["wood_output_pct"]) < 100},
	}
	var geography_record := {
		"archetype": region["archetype"], "trait": region["trait"], "coefficients": Geo.coefficients(region), "production": regional,
		"carry_before": carry_before, "carry_after": carry_after, "crisis": crisis, "rules": RULES_ID,
		"trade": {"availability": availability, "capacity": trade_cap, "capacity_base": trade_base, "capacity_next": trade_next,
			"capacity_next_base": P15.trade_capacity(inputs, buildings_after), "capacity_pct": Geo.capacity_pct(region)},
	}
	return {
		"action_points": {
			"per_month": P15.ACTION_POINTS_PER_MONTH, "reserved": 1 if commissioning or researching else 0, "spent": spent,
			"unspent": P15.ACTION_POINTS_PER_MONTH - spent,
		},
		"allocation_order": order,
		"buildings_after": buildings_after,
		"capacity_next": P15.job_capacity(inputs, buildings_after),
		"commission": commission_result,
		"cover": cover,
		"geography": geography_record,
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
		"research": research_record,
		"rules": P15.RULES_ID,
		"storage": storage_record,
		"storage_lost": lost_total,
		"storage_next": P15.storage_capacity(inputs, buildings_after),
		"tax": {"idle_rate": tax_idle, "income": tax_income, "resting": resting, "sick": sick_total, "work_rate": tax_work,
			"working": working_total},
		"treasury": treasury,
		"workforce": workforce,
		"works": works_record,
	}


static func record_text(record: Dictionary) -> String:
	return JSON.stringify(record, "", true)


## The P16 parts of a record, slot or row removed (the geography block), so a
## P16 month of the neutral fixture can be compared with its P15 twin.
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

## P15's summary plus the month's geography block.
static func summarize(record: Dictionary, inputs: Dictionary) -> Dictionary:
	var summary := P15.summarize(record, inputs)
	summary["geography"] = (record["geography"] as Dictionary).duplicate(true)
	return summary


## P15's warnings plus a regional crisis line when the region worsens an
## active crisis.
static func describe_warnings(record: Dictionary) -> Array[String]:
	var lines := P15.describe_warnings(record)
	var g: Dictionary = record["geography"]
	var c: Dictionary = g["crisis"]
	for kind in ["drought", "storms"]:
		var e: Dictionary = c[kind]
		if e["active"] and int(e["pct"]) > 100:
			lines.append("Region: %s harm %s here (%d%% of output kept instead of %d%%)." % [kind.capitalize(), Geo.signed(int(e["pct"]) - 100),
				e["kept"], e["kept_base"]])
	var epi: Dictionary = c["epidemic"]
	if epi["active"] and int(epi["pct"]) > 100:
		lines.append("Region: epidemic harm %s here (%d sick instead of %d)." % [Geo.signed(int(epi["pct"]) - 100), epi["sick"], epi["sick_base"]])
	return lines


## P15's events plus the regional output and any eased crisis.
static func describe_events(record: Dictionary, inputs: Dictionary) -> Array[String]:
	var lines := P15.describe_events(record, inputs)
	var g: Dictionary = record["geography"]
	var parts := PackedStringArray()
	for r in Geo.RESOURCES:
		var e: Dictionary = g["production"].get(r, {})
		if not e.is_empty() and int(e["delta"]) != 0:
			var d: int = e["delta"]
			parts.append("%s %s" % [r, ("+%d" % d) if d > 0 else str(d)])
	if not parts.is_empty():
		lines.append("Region: %s output %s." % [Geo.label(Geo.region(str(g["archetype"]), str(g["trait"]))), ", ".join(parts)])
	var c: Dictionary = g["crisis"]
	for kind in ["drought", "storms"]:
		var e: Dictionary = c[kind]
		if e["active"] and int(e["pct"]) < 100:
			lines.append("Region: %s harm %s here (%d%% kept instead of %d%%)." % [kind.capitalize(), Geo.signed(int(e["pct"]) - 100), e["kept"], e["kept_base"]])
	var epi: Dictionary = c["epidemic"]
	if epi["active"] and int(epi["pct"]) < 100:
		lines.append("Region: epidemic harm %s here (%d sick instead of %d)." % [Geo.signed(int(epi["pct"]) - 100), epi["sick"], epi["sick_base"]])
	return lines
