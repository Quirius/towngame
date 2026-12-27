class_name P15Rules
extends RefCounted
## P15 Research and Knowledge with a signed treasury (owner-approved P15
## packet, 0.15.0). Pure and deterministic: no RNG, no storage, no UI.
## docs/P15_RESEARCH_KNOWLEDGE.md is the player-facing statement of the same
## rules; every new coefficient is PROVISIONAL.
##
## P15 is the P14 economy plus scholars, three discoveries, four project
## kinds and a signed Coin treasury, and nothing else. Every P12/P13/P14
## helper (needs, housing, the commission and project steps, milling, the
## trade steps, the quotes) is called unchanged and no earlier rule file is
## modified, so a P15 month with no Scholar's Hall, no scholars, no research,
## none of the new kinds and a treasury that never goes below zero gives the
## P14 month record plus the P15 parts below (strip_wrapper).
##
## Differences from P14 (one simulate() for forecast and Seal):
##   Scholar's Hall. A repeatable project kind (no P12 job places, no storage);
##     each finished Hall opens hall_places scholar places from the next month.
##   Scholars. A standing job (plan.research.scholars, never filled
##     automatically), counted in the exact workforce (jobs + Sawmill +
##     scholars + projects <= adults). Sickness is shared over them like any
##     role (role "scholars", right after the Sawmill); sick scholars can be
##     covered from the healthy free adults for the month (research_cover);
##     they shrink with every role by the same largest remainder. Every
##     healthy scholar on duty counts as working for taxes (employed).
##   Research. One focus per month (plan.research.focus). Points =
##     min(healthy scholars x scholar_rate, work left); unused capacity is
##     lost, nothing is stored. Each point costs coin_unit Coin, charged after
##     the taxes (it may take the treasury below zero; it is never blocked).
##     A new discovery is commissioned with the month's one action point
##     (shared with construction, so not both) and its coin_upfront paid from
##     the opening treasury before the trade steps; it then is the month's
##     focus and works at once if scholars are on duty. Pausing (focus none)
##     and switching keep the paid progress; resuming a funded discovery is
##     free; nothing is refunded; a discovery completes once per run.
##   Discoveries (contextual, no tree, no draw): irrigation needs a finished
##     Farm, granaries a finished Granary, infirmary infirmary_population
##     people. A completed discovery unlocks its project kind from the next
##     month; it has no effect of its own.
##   Irrigation works (one per finished Farm). In a drought month the food
##     lost to the drought is reduced by the share of the working food staff
##     inside the irrigated places (irrigation_places per finished works):
##       loss = output without drought - output with drought
##       relief = floor(loss x min(staff, places) / (4 x staff))
##     No effect without a drought.
##   Granary upgrade (one per finished Granary): +granary_upgrade_food Food
##     storage from the next month.
##   Infirmary (repeatable): in an epidemic month the sick adults are reduced
##     by min(infirmaries x infirmary_relief, floor(sick / 2)) before they are
##     shared over the roles; cover then works as before.
##   Signed treasury. Coin may close below zero (unpaid obligations); it is
##     bounded only by the representation (|Coin| <= STOCK_MAX). New
##     commissions (construction or research) need the opening treasury to
##     hold their up-front Coin (so never while in debt); imports keep the
##     P13 budget max(0, available - pending up-front). Every other stock stays
##     non-negative.
##       closing = opening + background + production - project up-front -
##                 project work - imports + exports + tax - research up-front
##                 - research work - overflow
##   Debt pressure (closing Coin < 0 only; see debt_block): depth relative to
##     the month's taxes at Normal from the same workforce (at least 1) adds a
##     staged Unrest pressure; consecutive indebted closings add a duration
##     pressure and erode Legitimacy. A closing at or above zero resets the
##     duration; Unrest then falls by the existing P7 steps.
const P3 := preload("res://domain/p3_rules.gd")
const P4 := preload("res://domain/p4_rules.gd")
const P12 := preload("res://domain/p12_rules.gd")
const P13 := preload("res://domain/p13_rules.gd")
const P14 := preload("res://domain/p14_rules.gd")
const Market := preload("res://domain/p13_market.gd")
const PMarket := preload("res://domain/p14_market.gd")
const Tax := preload("res://domain/p12_policy.gd")
const Wire := preload("res://domain/p4_wire.gd")

const RULES_ID := "p15_research_v1"
const RESOURCE_IDS := P14.RESOURCE_IDS
const STORED := P14.STORED
const JOB_IDS := P14.JOB_IDS
const NEED_IDS := P14.NEED_IDS
const PRIORITIES := P14.PRIORITIES
const HOUSING_STEP := P14.HOUSING_STEP
const NEED_STEP_PREFIX := P14.NEED_STEP_PREFIX
const COMMISSION_STEP := P14.COMMISSION_STEP
const NO_KIND := P14.NO_KIND
const IDLE_ROLE := P14.IDLE_ROLE
const NO_JOB := P14.NO_JOB
const WORKING_GROUP := P14.WORKING_GROUP
const COMMISSION_PREFIX := P14.COMMISSION_PREFIX
const SUBPAGE_COMMISSION := P14.SUBPAGE_COMMISSION
const SUBPAGE_PROJECTS := P14.SUBPAGE_PROJECTS
const SUBPAGE_PROTECTION := P14.SUBPAGE_PROTECTION
const SUBPAGE_WORKFORCE := P14.SUBPAGE_WORKFORCE
const SUBPAGE_COVER := P14.SUBPAGE_COVER
const SUBPAGE_MARKET := P14.SUBPAGE_MARKET
const STATUS_NONE := P14.STATUS_NONE
const STATUS_BLOCKED := P14.STATUS_BLOCKED
const STATUS_CANCELLED := P14.STATUS_CANCELLED
const STATUS_PAUSED := P14.STATUS_PAUSED
const STATUS_STALLED := P14.STATUS_STALLED
const STATUS_PROGRESSED := P14.STATUS_PROGRESSED
const STATUS_COMPLETED := P14.STATUS_COMPLETED
const RESOURCE_LABELS := P14.RESOURCE_LABELS
const JOB_LABELS := P14.JOB_LABELS
const NEED_LABELS := P14.NEED_LABELS
const STOCK_MAX := P14.STOCK_MAX
## Symmetric representation bound of the signed treasury (not a gameplay limit).
const COIN_MIN := -P14.STOCK_MAX
const PROJECT_SEQ_MAX := P14.PROJECT_SEQ_MAX
const MAX_ACTIVE_PROJECTS := P14.MAX_ACTIVE_PROJECTS
const ACTION_POINTS_PER_MONTH := P14.ACTION_POINTS_PER_MONTH
const PROJECT_WORKERS_MAX := P14.PROJECT_WORKERS_MAX
const UPFRONT_COST_MAX := P14.UPFRONT_COST_MAX
const UNIT_COST_MAX := P14.UNIT_COST_MAX
const GROWTH_PCT_MAX := P14.GROWTH_PCT_MAX
const BASE_WORK_UNITS_MAX := P14.BASE_WORK_UNITS_MAX
const MARKET_KIND := P14.MARKET_KIND
const PLANKS := P14.PLANKS
const SAWMILL_KIND := P14.SAWMILL_KIND
const UPGRADE_KIND := P14.UPGRADE_KIND
const MILL_ROLE := P14.MILL_ROLE
const MILL_WORKERS_ID := P14.MILL_WORKERS_ID
const MILL_COVER_ID := P14.MILL_COVER_ID
const MILL_RESERVE_ID := P14.MILL_RESERVE_ID

const HALL_KIND := "scholars_hall"
const IRRIGATION_KIND := "irrigation_works"
const GRANARY_UPGRADE_KIND := "granary_upgrade"
const INFIRMARY_KIND := "infirmary"
const NEW_KINDS: Array[String] = ["granary_upgrade", "infirmary", "irrigation_works", "scholars_hall"]
const PROJECT_KIND_IDS: Array[String] = ["farm", "granary", "granary_upgrade", "infirmary", "irrigation_works", "logging_camp", "market",
	"market_upgrade", "quarry", "sawmill", "scholars_hall", "stockyard"]
const DISPLAY_KINDS: Array[String] = ["farm", "logging_camp", "quarry", "granary", "stockyard", "market", "sawmill", "market_upgrade",
	"scholars_hall", "irrigation_works", "granary_upgrade", "infirmary"]
const KIND_LABELS := {"farm": "Farm", "granary": "Granary", "granary_upgrade": "Granary upgrade", "infirmary": "Infirmary",
	"irrigation_works": "Irrigation works", "logging_camp": "Logging camp", "market": "Market", "market_upgrade": "Market upgrade",
	"quarry": "Quarry", "sawmill": "Sawmill", "scholars_hall": "Scholar's Hall", "stockyard": "Stockyard"}
const KIND_PLURALS := {"farm": "Farms", "granary": "Granaries", "granary_upgrade": "Granary upgrades", "infirmary": "Infirmaries",
	"irrigation_works": "Irrigation works", "logging_camp": "Logging camps", "market": "Markets", "market_upgrade": "Market upgrades",
	"quarry": "Quarries", "sawmill": "Sawmills", "scholars_hall": "Scholar's Halls", "stockyard": "Stockyards"}
const KIND_ICONS := {"farm": "food", "granary": "food", "granary_upgrade": "food", "infirmary": "people", "irrigation_works": "food",
	"logging_camp": "wood", "market": "coin", "market_upgrade": "coin", "quarry": "stone", "sawmill": "planks", "scholars_hall": "research",
	"stockyard": "stone"}
## One-per-building kinds and the finished building each needs.
const UPGRADE_BASES := {"granary_upgrade": "granary", "irrigation_works": "farm", "market_upgrade": "market"}

const NO_DISCOVERY := "none"
const DISCOVERY_IDS: Array[String] = ["granaries", "infirmary", "irrigation"]
const DISPLAY_DISCOVERIES: Array[String] = ["irrigation", "granaries", "infirmary"]
const DISCOVERY_LABELS := {"granaries": "Improved granaries", "infirmary": "Infirmary", "irrigation": "Irrigation works"}
const DISCOVERY_UNLOCKS := {"granaries": "granary_upgrade", "infirmary": "infirmary", "irrigation": "irrigation_works"}
const KIND_DISCOVERY := {"granary_upgrade": "granaries", "infirmary": "infirmary", "irrigation_works": "irrigation"}

## The scholar role id (cover, sickness, workforce shrink) and the choices.
## The cover id is the role id + "_cover", as for the Sawmill, so P12's
## cover helpers (cover_id, Cover all sick) reach the scholars unchanged.
const SCHOLAR_ROLE := "scholars"
const RESEARCH_COMMISSION_ID := "research_commission"
const RESEARCH_FOCUS_ID := "research_focus"
const SCHOLAR_COVER_ID := "scholars_cover"
const SCHOLARS_ID := "scholars_workers"
const RESEARCH_IDS: Array[String] = ["research_commission", "research_focus", "scholars_cover", "scholars_workers"]
const RESEARCH_FIELDS := {"research_commission": "commission", "research_focus": "focus", "scholars_cover": "cover", "scholars_workers": "scholars"}
const HALL_PLACES_MAX := 1000
const SCHOLAR_RATE_MAX := 1000
const RELIEF_MAX := 1000
const RESEARCH_REASON_LABELS := {
	"no_hall": "no Scholar's Hall is finished",
	"no_scholars": "no scholars on duty",
	"sick": "sick scholars",
	"paused": "no discovery is the focus",
	"remaining": "the discovery needs less work than the scholars can give",
}

## Debt pressure (PROVISIONAL). Depth in percent of the month's taxes at
## Normal from the same workforce: [up to pct, Unrest pressure], ascending;
## deeper than the last stage DEBT_DEPTH_MAX.
const DEBT_DEPTH_STAGES := [[100, 5], [300, 10], [600, 20], [1200, 30]]
const DEBT_DEPTH_MAX := 40
## Consecutive indebted closings: the first DEBT_GRACE_MONTHS add nothing,
## each further month +DEBT_DURATION_STEP up to DEBT_DURATION_MAX.
const DEBT_GRACE_MONTHS := 2
const DEBT_DURATION_STEP := 3
const DEBT_DURATION_MAX := 30
## Legitimacy lost per indebted closing: [from consecutive month, loss], ascending.
const DEBT_EROSION_STAGES := [[3, 1], [6, 2], [12, 3]]


# --- Ids and labels -------------------------------------------------------------

static func is_hall(kind: String) -> bool:
	return kind == HALL_KIND


static func is_new_kind(kind: String) -> bool:
	return NEW_KINDS.has(kind)


static func is_storage(kind: String) -> bool:
	return P13.is_storage(kind)


static func project_label(kind: String, id: String) -> String:
	return "%s #%d" % [KIND_LABELS.get(kind, kind), P12.project_seq(id)]


static func result_label(result: Dictionary) -> String:
	if result["new"] and result["status"] == STATUS_BLOCKED:
		return "New " + str(KIND_LABELS.get(result["kind"], result["kind"]))
	return project_label(result["kind"], result["id"])


# --- Plan choices -----------------------------------------------------------------
#
# P14's choices plus the standing scholars, their cover, the research focus
# and the month's new discovery (research_<field>).

static func choice_ids(project_ids: Array) -> Array[String]:
	var ids := P14.choice_ids(project_ids)
	ids.append_array(RESEARCH_IDS)
	ids.sort()
	return ids


static func subpage_ids() -> Array[String]:
	return P14.subpage_ids()


## ["research", field] or P14Rules.parse_choice.
static func parse_choice(id: Variant) -> Array:
	if typeof(id) == TYPE_STRING and RESEARCH_IDS.has(id):
		return ["research", RESEARCH_FIELDS[id]]
	return P14.parse_choice(id)


static func subpage_of(id: String) -> String:
	if id == SCHOLARS_ID:
		return SUBPAGE_WORKFORCE
	if id == SCHOLAR_COVER_ID:
		return SUBPAGE_COVER
	if id == RESEARCH_FOCUS_ID or id == RESEARCH_COMMISSION_ID:
		return SUBPAGE_COMMISSION
	return P14.subpage_of(id)


static func is_valid_choice_value(id: Variant, value: Variant) -> bool:
	var spec := parse_choice(id)
	if spec.is_empty():
		return false
	if spec[0] == "research":
		if spec[1] == "focus" or spec[1] == "commission":
			return typeof(value) == TYPE_STRING and (value == NO_DISCOVERY or DISCOVERY_IDS.has(value))
		return typeof(value) == TYPE_INT and value >= 0 and value <= P12.JOB_CAPACITY_MAX
	if spec[0] == "commission" and spec[1] == "kind":
		return typeof(value) == TYPE_STRING and (value == NO_KIND or PROJECT_KIND_IDS.has(value))
	return P14.is_valid_choice_value(id, value)


## P14's baseline values plus the committed scholars and research focus (no
## cover, no new discovery).
static func baseline_choices(assignments: Dictionary, projects: Array, orders: Dictionary, works: Dictionary, research: Dictionary) -> Dictionary:
	var values := P14.baseline_choices(assignments, projects, orders, works)
	values[SCHOLARS_ID] = research["scholars"]
	values[SCHOLAR_COVER_ID] = 0
	values[RESEARCH_FOCUS_ID] = research["active"]
	values[RESEARCH_COMMISSION_ID] = NO_DISCOVERY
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
	var plan := P14.plan_from_choices(choices, project_ids)
	plan["research"] = {"commission": choices[RESEARCH_COMMISSION_ID], "cover": choices[SCHOLAR_COVER_ID], "focus": choices[RESEARCH_FOCUS_ID],
		"scholars": choices[SCHOLARS_ID]}
	return plan


# --- Schemas --------------------------------------------------------------------

static func buildings_schema() -> Dictionary:
	var schema := {}
	for kind in PROJECT_KIND_IDS:
		schema[kind] = "nat"
	return schema


## The town's stocks with a signed treasury.
static func stocks_schema() -> Dictionary:
	return {"coin": "int", "food": "nat", "stone": "nat", "wood": "nat"}


static func discovery_inputs_schema() -> Dictionary:
	return {"coin_unit": "nat", "coin_upfront": "nat", "work": "nat"}


static func research_inputs_schema() -> Dictionary:
	var discoveries := {}
	for id in DISCOVERY_IDS:
		discoveries[id] = discovery_inputs_schema()
	return {"discoveries": discoveries, "granary_upgrade_food": "nat", "hall_places": "nat", "infirmary_population": "nat",
		"infirmary_relief": "nat", "irrigation_places": "nat", "scholar_rate": "nat"}


static func inputs_schema() -> Dictionary:
	var schema := P14.inputs_schema()
	var kinds := {}
	for kind in PROJECT_KIND_IDS:
		kinds[kind] = P12.kind_schema()
	schema["project_kinds"] = kinds
	schema["research"] = research_inputs_schema()
	return schema


static func projects_schema() -> Array:
	return P12.projects_schema()


static func discovery_state_schema() -> Dictionary:
	return {"done": "nat", "funded": "bool", "progress": "nat"}


## The committed research of a town: the standing scholars, the active focus,
## each discovery's paid progress (done = the town month it completed, 0 =
## not yet) and the consecutive indebted closings.
static func research_opening_schema() -> Dictionary:
	var discoveries := {}
	for id in DISCOVERY_IDS:
		discoveries[id] = discovery_state_schema()
	return {"active": "id", "debt_months": "nat", "discoveries": discoveries, "scholars": "nat"}


static func works_opening_schema() -> Dictionary:
	var schema := P14.works_opening_schema()
	schema["founded"] = buildings_schema()
	return schema


static func research_plan_schema() -> Dictionary:
	return {"commission": "id", "cover": "nat", "focus": "id", "scholars": "nat"}


static func opening_schema() -> Dictionary:
	var schema := P14.opening_schema()
	schema["stocks"] = stocks_schema()
	schema["buildings"] = buildings_schema()
	schema["works"] = works_opening_schema()
	schema["research"] = research_opening_schema()
	return schema


static func plan_schema() -> Dictionary:
	var schema := P14.plan_schema()
	schema["research"] = research_plan_schema()
	return schema


static func default_research() -> Dictionary:
	var discoveries := {}
	for id in DISCOVERY_IDS:
		discoveries[id] = {"done": 0, "funded": false, "progress": 0}
	return {"active": NO_DISCOVERY, "debt_months": 0, "discoveries": discoveries, "scholars": 0}


# --- Validation -----------------------------------------------------------------

## The P14 inputs without the P15 kinds and the research block.
static func p14_inputs(inputs: Dictionary) -> Dictionary:
	var out: Dictionary = inputs.duplicate(true)
	out.erase("research")
	for kind in NEW_KINDS:
		(out["project_kinds"] as Dictionary).erase(kind)
	return out


static func validate_inputs(inputs: Variant) -> Array[String]:
	var errors: Array[String] = []
	if typeof(Wire.to_wire(inputs, inputs_schema(), "fixture_inputs", errors)) == TYPE_NIL:
		return errors
	errors.append_array(P14.validate_inputs(p14_inputs(inputs)))
	for kind in NEW_KINDS:
		var spec: Dictionary = inputs["project_kinds"][kind]
		var path := "fixture_inputs.project_kinds.%s" % kind
		if spec["job"] != NO_JOB or spec["capacity_bonus"] != 0:
			errors.append("%s: no P12 job places" % path)
		for r in STORED:
			if spec["storage_bonus"][r] != 0:
				errors.append("%s.storage_bonus.%s: no storage (a Granary upgrade's Food is its own)" % [path, r])
		for r in RESOURCE_IDS:
			if spec["upfront_cost"][r] > UPFRONT_COST_MAX or spec["unit_cost"][r] > UNIT_COST_MAX:
				errors.append("%s: cost of %s out of range" % [path, r])
		if spec["unit_cost"]["coin"] != 0:
			errors.append("%s.unit_cost.coin: no new recurring Coin cost" % path)
		if spec["upfront_cost"]["coin"] < 1:
			errors.append("%s.upfront_cost.coin: a commission needs funds" % path)
		if spec["work_units"] < 1 or spec["work_units"] > BASE_WORK_UNITS_MAX:
			errors.append("%s.work_units: must be 1..%d" % [path, BASE_WORK_UNITS_MAX])
		if spec["max_workers"] < 1 or spec["max_workers"] > PROJECT_WORKERS_MAX:
			errors.append("%s.max_workers: must be 1..%d" % [path, PROJECT_WORKERS_MAX])
		if spec["growth_pct"] > GROWTH_PCT_MAX:
			errors.append("%s.growth_pct: above %d" % [path, GROWTH_PCT_MAX])
	var r_in: Dictionary = inputs["research"]
	if r_in["hall_places"] < 1 or r_in["hall_places"] > HALL_PLACES_MAX or r_in["scholar_rate"] < 1 or r_in["scholar_rate"] > SCHOLAR_RATE_MAX:
		errors.append("fixture_inputs.research: hall places and scholar rate must be 1..%d" % HALL_PLACES_MAX)
	if r_in["irrigation_places"] > P12.JOB_CAPACITY_MAX or r_in["granary_upgrade_food"] > P12.STORAGE_MAX or r_in["infirmary_relief"] > RELIEF_MAX \
			or r_in["infirmary_population"] > P3.POPULATION_MAX:
		errors.append("fixture_inputs.research: institution values out of range")
	for id in DISCOVERY_IDS:
		var d: Dictionary = r_in["discoveries"][id]
		if d["work"] < 1 or d["work"] > BASE_WORK_UNITS_MAX:
			errors.append("fixture_inputs.research.discoveries.%s.work: must be 1..%d" % [id, BASE_WORK_UNITS_MAX])
		if d["coin_upfront"] < 1 or d["coin_upfront"] > UPFRONT_COST_MAX or d["coin_unit"] > UNIT_COST_MAX:
			errors.append("fixture_inputs.research.discoveries.%s: Coin out of range" % id)
	return errors


static func validate_modifiers(modifiers: Variant) -> Array[String]:
	return P14.validate_modifiers(modifiers)


## The signed treasury and the non-negative goods, all inside the representation.
static func validate_stocks(stocks: Variant) -> Array[String]:
	var errors: Array[String] = []
	if typeof(Wire.to_wire(stocks, stocks_schema(), "stocks", errors)) == TYPE_NIL:
		return errors
	for r in RESOURCE_IDS:
		if int(stocks[r]) > STOCK_MAX:
			errors.append("stocks.%s: above %d" % [r, STOCK_MAX])
	if int(stocks["coin"]) < COIN_MIN:
		errors.append("stocks.coin: below %d" % COIN_MIN)
	return errors


# --- Capacity, storage and costs --------------------------------------------------

static func job_capacity(inputs: Dictionary, buildings: Dictionary) -> Dictionary:
	return P14.job_capacity(inputs, buildings)


## P12's storage plus each finished Granary upgrade's Food.
static func storage_capacity(inputs: Dictionary, buildings: Dictionary) -> Dictionary:
	var capacity := P12.storage_capacity(inputs, buildings)
	capacity["food"] = int(capacity["food"]) + int(buildings.get(GRANARY_UPGRADE_KIND, 0)) * int(inputs["research"]["granary_upgrade_food"])
	return capacity


static func plank_storage(inputs: Dictionary, buildings: Dictionary) -> int:
	return P14.plank_storage(inputs, buildings)


static func mill_places(inputs: Dictionary, buildings: Dictionary) -> int:
	return P14.mill_places(inputs, buildings)


static func trade_capacity(inputs: Dictionary, buildings: Dictionary) -> int:
	return P14.trade_capacity(inputs, buildings)


## Scholar places: each finished Scholar's Hall opens hall_places.
static func scholar_places(inputs: Dictionary, buildings: Dictionary) -> int:
	return int(buildings.get(HALL_KIND, 0)) * int(inputs["research"]["hall_places"])


## Food job places shielded from a drought: each finished Irrigation works.
static func irrigated_places(inputs: Dictionary, buildings: Dictionary) -> int:
	return int(buildings.get(IRRIGATION_KIND, 0)) * int(inputs["research"]["irrigation_places"])


static func cost_at(inputs: Dictionary, kind: String, tier: int) -> Dictionary:
	return P12.cost_at(inputs, kind, tier)


static func next_cost(opening: Dictionary, inputs: Dictionary, kind: String) -> Dictionary:
	return P12.cost_at(inputs, kind, P12.tier_of(opening, kind))


static func plank_cost_at(inputs: Dictionary, kind: String, tier: int) -> Dictionary:
	return P14.plank_cost_at(inputs, kind, tier)


static func next_plank_cost(opening: Dictionary, inputs: Dictionary, kind: String) -> Dictionary:
	return P14.plank_cost_at(inputs, kind, P12.tier_of(opening, kind))


## A one-per-building kind of the opening: {base (finished base buildings),
## done (finished of kind), queued (open projects of kind), eligible}.
static func per_building_counts(opening: Dictionary, kind: String) -> Dictionary:
	var queued := 0
	for p in opening["projects"]:
		if p["kind"] == kind:
			queued += 1
	var base: int = opening["buildings"].get(UPGRADE_BASES[kind], 0)
	var done: int = opening["buildings"].get(kind, 0)
	return {"base": base, "done": done, "eligible": maxi(0, base - done - queued), "queued": queued}


## P14's Market upgrade counts (same keys as P14Rules.upgrade_counts).
static func upgrade_counts(opening: Dictionary) -> Dictionary:
	return P14.upgrade_counts(opening)


static func discovery_spec(inputs: Dictionary, id: String) -> Dictionary:
	return inputs["research"]["discoveries"][id]


static func is_discovered(opening: Dictionary, id: String) -> bool:
	return int(opening["research"]["discoveries"][id]["done"]) > 0


static func is_funded(opening: Dictionary, id: String) -> bool:
	return bool(opening["research"]["discoveries"][id]["funded"])


## The context a discovery needs at the opening ("" = met).
static func discovery_requirement(opening: Dictionary, inputs: Dictionary, id: String) -> String:
	match id:
		"irrigation":
			if int(opening["buildings"]["farm"]) < 1:
				return "it needs a finished Farm"
		"granaries":
			if int(opening["buildings"]["granary"]) < 1:
				return "it needs a finished Granary"
		"infirmary":
			var people := P3.population_total(opening["population"])
			var needed: int = inputs["research"]["infirmary_population"]
			if people < needed:
				return "it needs %d people (%d now)" % [needed, people]
	return ""


static func funded_count(research: Dictionary) -> int:
	var count := 0
	for id in DISCOVERY_IDS:
		if research["discoveries"][id]["funded"]:
			count += 1
	return count


static func validate_works(works: Variant, inputs: Dictionary, buildings: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	if typeof(Wire.to_wire(works, works_opening_schema(), "works", errors)) == TYPE_NIL:
		return errors
	var p14_works: Dictionary = (works as Dictionary).duplicate(true)
	for kind in NEW_KINDS:
		(p14_works["founded"] as Dictionary).erase(kind)
	errors.append_array(P14.validate_works(p14_works, inputs, buildings))
	for kind in NEW_KINDS:
		if int(works["founded"][kind]) > int(buildings[kind]):
			errors.append("works.founded.%s: more founding buildings than buildings" % kind)
	return errors


static func validate_research(research: Variant, inputs: Dictionary, buildings: Dictionary, month: int, coin: int) -> Array[String]:
	var errors: Array[String] = []
	if typeof(Wire.to_wire(research, research_opening_schema(), "research", errors)) == TYPE_NIL:
		return errors
	var r: Dictionary = research
	var active: String = r["active"]
	if active != NO_DISCOVERY and not DISCOVERY_IDS.has(active):
		errors.append("research.active: unknown discovery '%s'" % active)
		return errors
	for id in DISCOVERY_IDS:
		var d: Dictionary = r["discoveries"][id]
		var work: int = discovery_spec(inputs, id)["work"]
		var done: int = d["done"]
		if done > month - 1:
			errors.append("research.%s: completed in a month not yet sealed" % id)
		elif done > 0 and (not d["funded"] or int(d["progress"]) != work):
			errors.append("research.%s: a completed discovery is funded and fully worked" % id)
		elif done == 0 and not d["funded"] and int(d["progress"]) != 0:
			errors.append("research.%s: progress without a commission" % id)
		elif done == 0 and int(d["progress"]) >= work:
			errors.append("research.%s: progress of an open discovery must be below its work" % id)
	if not errors.is_empty():
		return errors
	if active != NO_DISCOVERY and (not r["discoveries"][active]["funded"] or int(r["discoveries"][active]["done"]) > 0):
		errors.append("research.active: only a funded, unfinished discovery can be active")
	var places := scholar_places(inputs, buildings)
	if int(r["scholars"]) > places:
		errors.append("Scholars: %d on duty but only %d places" % [r["scholars"], places])
	var months: int = r["debt_months"]
	if (coin < 0) != (months > 0) or months > month - 1:
		errors.append("research.debt_months: %d indebted months do not fit a treasury of %d" % [months, coin])
	return errors


## P14Rules.validate_opening with the twelve kinds, the signed treasury, the
## scholars, the research and the three one-per-building kinds.
static func validate_opening(opening: Variant, inputs: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	if typeof(Wire.to_wire(opening, opening_schema(), "opening", errors)) == TYPE_NIL:
		return errors
	errors.append_array(validate_stocks(opening["stocks"]))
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
	elif next_seq - 1 + funded_count(opening["research"]) > month - 1:
		errors.append("next_project_seq: more commissions than sealed months (one action point per month)")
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
	if errors.is_empty():
		errors.append_array(validate_research(opening["research"], inputs, opening["buildings"], month, opening["stocks"]["coin"]))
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
	for kind in UPGRADE_BASES:
		var counts := per_building_counts(opening, kind)
		if int(counts["done"]) + int(counts["queued"]) > int(counts["base"]):
			errors.append("%s: %d finished and %d open but only %d %s" % [KIND_PLURALS[kind], counts["done"], counts["queued"], counts["base"],
				KIND_PLURALS[UPGRADE_BASES[kind]]])
			return errors
	var capacity := job_capacity(inputs, opening["buildings"])
	var total: int = int(opening["works"]["mill_workers"]) + int(opening["research"]["scholars"])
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
## eligible): positive opening funds holding the whole up-front cost (Planks
## included), the discovery a P15 kind needs, and a free base building for
## the one-per-building kinds.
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
	var coin: int = opening["stocks"]["coin"]
	if coin < 0:
		reasons.append("%s: the treasury is in debt (%d Coin); new commissions need funds at the start of the month" % [label, coin])
	if KIND_DISCOVERY.has(kind) and not is_discovered(opening, KIND_DISCOVERY[kind]):
		reasons.append("%s: it needs the %s discovery (Research)" % [label, DISCOVERY_LABELS[KIND_DISCOVERY[kind]]])
	if UPGRADE_BASES.has(kind):
		var counts := per_building_counts(opening, kind)
		var base_label: String = KIND_LABELS[UPGRADE_BASES[kind]]
		if int(counts["eligible"]) < 1:
			if int(counts["base"]) == 0:
				reasons.append("%s: it needs a finished %s" % [label, base_label])
			else:
				reasons.append("%s: all %d finished %s already have one or have one queued (%d done, %d queued)" % [label, counts["base"],
					KIND_PLURALS[UPGRADE_BASES[kind]], counts["done"], counts["queued"]])
	var cost: Dictionary = next_cost(opening, inputs, kind)["upfront"]
	for r in RESOURCE_IDS:
		if int(opening["stocks"][r]) < int(cost[r]) and not (r == "coin" and coin < 0):
			reasons.append("%s needs %d %s up front; only %d in store at the start of the month" % [label, cost[r], r, opening["stocks"][r]])
	var planks: int = next_plank_cost(opening, inputs, kind)["upfront"]
	if int(opening["works"]["planks"]) < planks:
		reasons.append("%s needs %d planks up front; only %d in store at the start of the month" % [label, planks, opening["works"]["planks"]])
	return reasons


## Reasons a discovery cannot be commissioned from the opening (empty =
## eligible; the shared action point is checked by validate_plan).
static func research_blockers(opening: Dictionary, inputs: Dictionary, id: String) -> Array[String]:
	var reasons: Array[String] = []
	if not DISCOVERY_IDS.has(id):
		reasons.append("unknown discovery '%s'" % id)
		return reasons
	var label: String = DISCOVERY_LABELS[id]
	if is_discovered(opening, id):
		reasons.append("%s is already discovered" % label)
		return reasons
	if is_funded(opening, id):
		reasons.append("%s is already commissioned; make it the focus to resume it free" % label)
		return reasons
	var requirement := discovery_requirement(opening, inputs, id)
	if not requirement.is_empty():
		reasons.append("%s: %s" % [label, requirement])
	if scholar_places(inputs, opening["buildings"]) == 0:
		reasons.append("%s: it needs a finished Scholar's Hall" % label)
	var coin: int = opening["stocks"]["coin"]
	var upfront: int = discovery_spec(inputs, id)["coin_upfront"]
	if coin < 0:
		reasons.append("%s: the treasury is in debt (%d Coin); new commissions need funds at the start of the month" % [label, coin])
	elif coin < upfront:
		reasons.append("%s needs %d Coin up front; only %d in the treasury at the start of the month" % [label, upfront, coin])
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
	if int(works["mill_reserve"]) > P14.MILL_RESERVE_MAX:
		errors.append("Sawmill: the Wood reserve is above %d" % P14.MILL_RESERVE_MAX)
	var research: Dictionary = plan["research"]
	var seats := scholar_places(inputs, opening["buildings"])
	if int(research["scholars"]) > seats:
		errors.append("Scholars: %d on duty but only %d places" % [research["scholars"], seats])
	if int(research["cover"]) > int(research["scholars"]):
		errors.append("Scholars: cover for %d sick but only %d are on duty" % [research["cover"], research["scholars"]])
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
	var discovery: String = research["commission"]
	var focus: String = research["focus"]
	if discovery != NO_DISCOVERY and not DISCOVERY_IDS.has(discovery):
		errors.append("research: unknown discovery '%s'" % discovery)
	elif focus != NO_DISCOVERY and not DISCOVERY_IDS.has(focus):
		errors.append("research: unknown focus '%s'" % focus)
	elif discovery != NO_DISCOVERY:
		if kind != NO_KIND:
			errors.append("One action point: a discovery and a construction project cannot both be commissioned this month.")
		errors.append_array(research_blockers(opening, inputs, discovery))
		if focus != discovery:
			errors.append("research: the newly commissioned discovery is the month's focus")
	elif focus != NO_DISCOVERY:
		if is_discovered(opening, focus):
			errors.append("research: %s is already discovered" % DISCOVERY_LABELS[focus])
		elif not is_funded(opening, focus):
			errors.append("research: %s must be commissioned first (one action point and its up-front Coin)" % DISCOVERY_LABELS[focus])
	if not errors.is_empty():
		return errors
	var total: int = int(works["mill_workers"]) + int(research["scholars"])
	for job in JOB_IDS:
		total += int(plan["assignments"][job])
	for p in planned:
		total += int(p["workers"])
	total += int(commission["workers"])
	var adults: int = opening["population"][WORKING_GROUP]
	if total > adults:
		errors.append("workers: %d assigned but only %d adults available" % [total, adults])
	return errors


# --- The scholar role in P4/P12/P14's workforce helpers ---------------------------------
#
# With no scholars each helper is the P14 helper itself (P14 parity);
# otherwise the same rule with the scholars right after the Sawmill.

static func absent_shares(opening: Dictionary, plan: Dictionary, absent: int) -> Dictionary:
	var scholars: int = plan["research"]["scholars"]
	if scholars == 0:
		return P14.absent_shares(opening, plan, absent)
	var counts := {}
	var roles := []
	var assigned := 0
	for job in JOB_IDS:
		counts[job] = plan["assignments"][job]
		roles.append(job)
		assigned += int(counts[job])
	counts[MILL_ROLE] = plan["works"]["mill_workers"]
	roles.append(MILL_ROLE)
	assigned += int(counts[MILL_ROLE])
	counts[SCHOLAR_ROLE] = scholars
	roles.append(SCHOLAR_ROLE)
	assigned += scholars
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
	var scholars: int = plan["research"]["scholars"]
	if scholars == 0:
		return P14.allocate_cover(plan, absent, idle_planned)
	var pool: int = idle_planned - int(absent[IDLE_ROLE])
	var left := pool
	var roles := []
	var by_role := {}
	var requested_total := 0
	var applied_total := 0
	var entries := []
	for job in JOB_IDS:
		entries.append([job, int(plan["assignments"][job]), int(plan["covers"][job])])
	entries.append([MILL_ROLE, int(plan["works"]["mill_workers"]), int(plan["works"]["mill_cover"])])
	entries.append([SCHOLAR_ROLE, scholars, int(plan["research"]["cover"])])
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


## [P12._next_workforce's record, mill {after, before, reduced}, scholars
## {after, before, reduced}].
static func next_workforce(assigned: Dictionary, mill: int, scholars: int, continuing: Array, migration: Dictionary, released: int) -> Array:
	if scholars == 0:
		var base := P14.next_workforce(assigned, mill, continuing, migration, released)
		if base.is_empty():
			return []
		return [base[0], base[1], {"after": 0, "before": 0, "reduced": 0}]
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
	counts[SCHOLAR_ROLE] = scholars
	slots.append(SCHOLAR_ROLE)
	kept_before += scholars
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
	var scholars_after: int = scholars - int(cut[SCHOLAR_ROLE])
	kept_after += mill_after + scholars_after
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
	return [base, {"after": mill_after, "before": mill, "reduced": int(cut[MILL_ROLE])},
		{"after": scholars_after, "before": scholars, "reduced": int(cut[SCHOLAR_ROLE])}]


# --- Institutions -------------------------------------------------------------------

## Sick adults after the Infirmaries: {before, infirmaries, relief, after}.
@warning_ignore("integer_division")
static func infirmary_step(inputs: Dictionary, buildings: Dictionary, sick: int) -> Dictionary:
	var infirmaries: int = buildings.get(INFIRMARY_KIND, 0)
	var relief: int = mini(infirmaries * int(inputs["research"]["infirmary_relief"]), sick / 2)
	return {"after": sick - relief, "before": sick, "infirmaries": infirmaries, "relief": relief}


## Food of the working food staff with the Irrigation works' drought relief:
## [output, {drought_pct, irrigated, loss, places, relief, shielded, staff}];
## [] on overflow.
@warning_ignore("integer_division")
static func food_output(working: int, inputs: Dictionary, modifiers: Dictionary, buildings: Dictionary) -> Array:
	var made := P4.job_output("food", working, inputs, modifiers)
	if made.is_empty():
		return []
	var places := irrigated_places(inputs, buildings)
	var block := {"drought_pct": modifiers["food_crisis_pct"], "irrigated": buildings.get(IRRIGATION_KIND, 0), "loss": 0, "places": places,
		"relief": 0, "shielded": 0, "staff": working}
	if places == 0 or working <= 0 or int(modifiers["food_crisis_pct"]) >= 100:
		return [made[0], block]
	var clear: Dictionary = modifiers.duplicate()
	clear["food_crisis_pct"] = 100
	var whole := P4.job_output("food", working, inputs, clear)
	if whole.is_empty():
		return []
	var loss: int = whole[0] - made[0]
	var shielded: int = mini(working, places)
	var product := P3.checked_mul(loss, shielded)
	if product.is_empty():
		return []
	var relief: int = product[0] / (working * 4)
	block["loss"] = loss
	block["shielded"] = shielded
	block["relief"] = relief
	return [made[0] + relief, block]


# --- Research --------------------------------------------------------------------------

## The research step after the taxes (see the header): debits Coin in
## available and the ledger. Returns the month's work block.
static func research_step(opening: Dictionary, inputs: Dictionary, research_plan: Dictionary, effective: int, sick: int, covered: int,
		available: Dictionary, ledger: Dictionary) -> Dictionary:
	var r_in: Dictionary = inputs["research"]
	var discoveries: Dictionary = (opening["research"]["discoveries"] as Dictionary).duplicate(true)
	var commission: String = research_plan["commission"]
	var focus: String = research_plan["focus"]
	var planned: int = research_plan["scholars"]
	var places := scholar_places(inputs, opening["buildings"])
	var rate: int = r_in["scholar_rate"]
	var capacity: int = effective * rate
	if commission != NO_DISCOVERY:
		discoveries[commission]["funded"] = true
	var points := 0
	var unit := 0
	var before := 0
	var work := 0
	var completed := NO_DISCOVERY
	if focus != NO_DISCOVERY:
		var spec: Dictionary = r_in["discoveries"][focus]
		work = spec["work"]
		unit = spec["coin_unit"]
		before = discoveries[focus]["progress"]
		points = mini(capacity, work - before)
		discoveries[focus]["progress"] = before + points
		if before + points == work:
			discoveries[focus]["done"] = opening["month"]
			completed = focus
	var cost: int = points * unit
	available["coin"] -= cost
	ledger["coin"]["research_work_paid"] = cost
	var reasons := []
	if places == 0:
		reasons.append("no_hall")
	elif planned == 0:
		reasons.append("no_scholars")
	else:
		if sick > covered:
			reasons.append("sick")
		if focus == NO_DISCOVERY:
			reasons.append("paused")
		elif capacity > work - before:
			reasons.append("remaining")
	var active_after: String = focus if focus != NO_DISCOVERY and completed == NO_DISCOVERY else NO_DISCOVERY
	return {"active_after": active_after, "capacity": capacity, "commission": commission, "completed": completed, "cost": cost, "cover": covered,
		"discoveries_after": discoveries, "effective": effective, "focus": focus, "lost": capacity - points, "places": places, "planned": planned,
		"points": points, "progress_after": before + points, "progress_before": before, "rate": rate, "reasons": reasons, "sick": sick,
		"unit": unit, "unlocks": DISCOVERY_UNLOCKS[completed] if completed != NO_DISCOVERY else NO_KIND, "work": work}


# --- Treasury and debt ------------------------------------------------------------------

## Taxes the month's workforce would pay at Normal (same workers).
@warning_ignore("integer_division")
static func normal_tax(working: int, resting: int) -> int:
	return (working * int(Tax.TAX_WORK_RATE["normal"]) + resting * int(Tax.TAX_IDLE_RATE["normal"])) / 100


static func depth_pressure(depth_pct: int, depth: int) -> int:
	if depth <= 0:
		return 0
	for stage in DEBT_DEPTH_STAGES:
		if depth_pct <= int(stage[0]):
			return int(stage[1])
	return DEBT_DEPTH_MAX


static func duration_pressure(months: int) -> int:
	return mini(DEBT_DURATION_MAX, DEBT_DURATION_STEP * maxi(0, months - DEBT_GRACE_MONTHS))


static func debt_erosion(months: int) -> int:
	var loss := 0
	for stage in DEBT_EROSION_STAGES:
		if months >= int(stage[0]):
			loss = int(stage[1])
	return loss


## The treasury block of a month: the signed opening and closing, the
## research charges and the debt pressure of the closing (all 0 when the
## closing is at or above zero, even if the treasury dipped during the month).
@warning_ignore("integer_division")
static func debt_block(opening_coin: int, closing: int, months_before: int, working: int, resting: int, upfront: int, work_paid: int) -> Dictionary:
	var tax := normal_tax(working, resting)
	var denominator := maxi(1, tax)
	var depth := maxi(0, -closing)
	var pct: int = depth * 100 / denominator
	var months: int = months_before + 1 if closing < 0 else 0
	var deep := depth_pressure(pct, depth)
	var lasting := duration_pressure(months) if closing < 0 else 0
	return {"closing": closing, "debt_months_after": months, "debt_months_before": months_before, "depth": depth, "depth_pct": pct,
		"depth_pressure": deep, "duration_pressure": lasting, "erosion": debt_erosion(months) if closing < 0 else 0, "indebted": closing < 0,
		"normal_tax": tax, "opening": opening_coin, "pressure": deep + lasting, "research_upfront": upfront, "research_work": work_paid}


# --- Simulation ---------------------------------------------------------------------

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
		problems = P14.validate_plank_quote(plank_quote)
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
	var research_plan: Dictionary = pl["research"]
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
	var discovery: String = research_plan["commission"]
	var researching: bool = discovery != NO_DISCOVERY
	var mill_planned: int = works["mill_workers"]
	var scholars_planned: int = research_plan["scholars"]
	var infirmary := infirmary_step(inputs, o["buildings"], P4.absent_count(adults, modifiers["absent_pct"]))
	var sick_total: int = infirmary["after"]
	var absent := absent_shares(o, pl, sick_total)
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
	var cover := allocate_cover(pl, absent, idle_planned)

	# 1. Staffed production with the opening capacity (planned - sick + cover);
	# food with the Irrigation works' drought relief.
	var output := {}
	var effective := {}
	var production := {}
	for r in RESOURCE_IDS:
		production[r] = 0
	var job_working := 0
	var irrigation := {}
	for job in JOB_IDS:
		var working: int = int(assigned[job]) - int(absent[job]) + int(cover["by_role"][job])
		var amount := 0
		if job == "food":
			var food := food_output(working, inputs, modifiers, o["buildings"])
			if food.is_empty():
				errors.append("simulation: food output out of range")
				return {}
			amount = food[0]
			irrigation = food[1]
		else:
			var made := P4.job_output(job, working, inputs, modifiers)
			if made.is_empty():
				errors.append("simulation: %s output out of range" % job)
				return {}
			amount = made[0]
		effective[job] = working
		job_working += working
		output[job] = amount
		production[P3.JOB_RESOURCES[job]] += amount
	for r in P4.LEGACY_RESOURCES:
		var bonus := P4.legacy_bonus(production[r], modifiers[r + "_bonus_bp"], modifiers[r + "_carry"])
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
		# The treasury is signed (its background flow is always 0): an
		# indebted opening carries over unchanged instead of being clamped.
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
	var research_upfront: int = discovery_spec(inputs, discovery)["coin_upfront"] if researching else 0
	available["coin"] -= research_upfront
	ledger["coin"]["research_upfront_paid"] = research_upfront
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
			# Housing consumes physical materials, not the signed arrears balance.
			# The inherited allocator requires nonnegative spendable Coin even for zero cost.
			var housing_arrears: int = mini(0, available["coin"])
			available["coin"] -= housing_arrears
			housing = P12.allocate_housing(available, ledger, o["housing_units"], total_before, idle_for_housing, openings, inputs, errors)
			available["coin"] += housing_arrears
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
			commission_result = P14._commission_step(o, inputs, commission, available, ledger, errors, working, after_import)
			commission_done = true
			if commission_result.is_empty():
				return {}
		else:
			var committed: Dictionary = committed_by_id[step_id]
			var planned: Dictionary = planned_by_id[step_id]
			var working: int = int(planned["workers"]) - int(absent[step_id]) + int(cover["by_role"][step_id])
			# Existing construction has zero recurring Coin cost. Do not let arrears
			# reject a zero debit or block otherwise funded physical work.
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

	# Work actually done (one unit per worker), homes, the Sawmill and the
	# scholars on duty (every healthy scholar is employed).
	var project_working := 0
	for res in project_results:
		project_working += int(res["work_done"])
	project_working += int(commission_result["work_done"])
	var housing_workers: int = housing["workers_used"]
	var mill_working: int = mill["workers_used"]
	var scholar_sick: int = absent.get(SCHOLAR_ROLE, 0)
	var scholar_cover: int = cover["by_role"].get(SCHOLAR_ROLE, 0)
	var scholars_working: int = scholars_planned - scholar_sick + scholar_cover
	var healthy: int = adults - sick_total
	var working_total: int = job_working + project_working + housing_workers + mill_working + scholars_working
	var resting: int = healthy - working_total
	if resting < 0 or project_working > project_workers or mill_working > int(mill["effective"]) or scholars_working < 0:
		errors.append("simulation: labor conservation violated")
		return {}

	# Taxes at closing, then the research work (it may take the treasury below
	# zero), then the stores: overflow is lost.
	var tax_work: int = modifiers["tax_work_rate"]
	var tax_idle: int = modifiers["tax_idle_rate"]
	var tax_income: int = (working_total * tax_work + resting * tax_idle) / 100
	available["coin"] += tax_income
	ledger["coin"]["tax_income"] = tax_income
	var research := research_step(o, inputs, research_plan, scholars_working, scholar_sick, scholar_cover, available, ledger)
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
		if ledger_identity(entry) != entry["closing"] or int(entry["closing"]) < floor_value or int(entry["closing"]) > STOCK_MAX:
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
	if researching:
		spent = 1

	# 8. Next-month workforce (P4): idle first, then largest remainder.
	var shrink := next_workforce(assigned, mill_planned, scholars_planned, continuing, migration, released)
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
		"next": plank_storage(inputs, buildings_after)}, "planks": plank_ledger, "rules": P14.RULES_ID,
		"upgrades": {"capacity_bonus": inputs["works"]["upgrade_capacity_bonus"], "eligible": counts_before["eligible"], "markets": counts_before["markets"],
		"queued": counts_before["queued"], "upgraded": counts_before["upgraded"]},
	}
	var treasury := debt_block(o["stocks"]["coin"], ledger["coin"]["closing"], o["research"]["debt_months"], working_total, resting,
		research_upfront, research["cost"])
	var institutions := {
		"granary_upgrades": o["buildings"][GRANARY_UPGRADE_KIND], "granary_food": int(o["buildings"][GRANARY_UPGRADE_KIND]) * int(inputs["research"]["granary_upgrade_food"]),
		"granary_food_next": int(buildings_after[GRANARY_UPGRADE_KIND]) * int(inputs["research"]["granary_upgrade_food"]),
		"infirmary": infirmary, "irrigation": irrigation, "scholar_places_next": scholar_places(inputs, buildings_after),
	}
	var research_record := {
		"active_after": research["active_after"], "commission": {"id": discovery, "upfront": research_upfront}, "institutions": institutions,
		"plan": research_plan.duplicate(), "rules": RULES_ID, "scholars_next": shrink[2], "work": research,
	}
	return {
		"action_points": {
			"per_month": ACTION_POINTS_PER_MONTH, "reserved": 1 if commissioning or researching else 0, "spent": spent,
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
		"research": research_record,
		"rules": RULES_ID,
		"storage": storage_record,
		"storage_lost": lost_total,
		"storage_next": storage_capacity(inputs, buildings_after),
		"tax": {"idle_rate": tax_idle, "income": tax_income, "resting": resting, "sick": sick_total, "work_rate": tax_work,
			"working": working_total},
		"treasury": treasury,
		"workforce": workforce,
		"works": works_record,
	}


## P14's ledger identity, Coin also less the research charges.
static func ledger_identity(entry: Dictionary) -> int:
	return P14.ledger_identity(entry) - int(entry.get("research_upfront_paid", 0)) - int(entry.get("research_work_paid", 0))


static func record_text(record: Dictionary) -> String:
	return JSON.stringify(record, "", true)


## The P15 parts of a record, slot or row removed (the versioned wrapper: the
## research and treasury blocks, the research ledger keys, the four P15 kinds
## in every building, kind and row count, the debt keys of the political
## record and the rules ids), so a P15 month with no P15 feature in use and a
## treasury that never goes below zero can be compared with its P14 twin
## (both sides stripped with this function).
const WRAPPER_KEYS: Array[String] = ["debt_erosion", "debt_months", "debt_pressure", "granary_upgrade", "infirmary", "irrigation_works",
	"research", "research_upfront_paid", "research_work_paid", "rules", "scholars_hall", "treasury"]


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
	var r_in: Dictionary = inputs["research"]
	match kind:
		HALL_KIND:
			return "+%d scholar places (up to %d research a month)" % [r_in["hall_places"], int(r_in["hall_places"]) * int(r_in["scholar_rate"])]
		IRRIGATION_KIND:
			return "%d food places: 25%% less drought loss" % r_in["irrigation_places"]
		GRANARY_UPGRADE_KIND:
			return "+%d food storage" % r_in["granary_upgrade_food"]
		INFIRMARY_KIND:
			return "up to %d fewer sick in an epidemic (at most half the sick)" % r_in["infirmary_relief"]
	return P14.bonus_text(inputs, kind)


static func kind_view(opening: Dictionary, inputs: Dictionary, kind: String) -> Dictionary:
	var spec: Dictionary = inputs["project_kinds"][kind]
	var cost := next_cost(opening, inputs, kind)
	var planks := next_plank_cost(opening, inputs, kind)
	var trade := 0
	if kind == MARKET_KIND:
		trade = int(inputs["market"]["capacity_bonus"])
	elif kind == UPGRADE_KIND:
		trade = int(inputs["works"]["upgrade_capacity_bonus"])
	return {
		"kind": kind, "label": KIND_LABELS[kind], "job": spec["job"], "upfront_cost": cost["upfront"], "unit_cost": cost["unit_cost"],
		"work_units": cost["work_units"], "max_workers": spec["max_workers"], "capacity_bonus": spec["capacity_bonus"],
		"storage_bonus": (spec["storage_bonus"] as Dictionary).duplicate(), "total_cost": cost["total"], "progress_cost": cost["progress_cost"],
		"tier": cost["tier"], "growth_pct": spec["growth_pct"], "scale_pct": cost["scale_pct"], "storage": is_storage(kind),
		"built": opening["buildings"][kind], "icon": KIND_ICONS[kind], "market": kind == MARKET_KIND, "trade_bonus": trade,
		"sawmill": kind == SAWMILL_KIND, "upgrade": kind == UPGRADE_KIND, "plank_upfront": planks["upfront"], "plank_unit": planks["unit"],
		"mill_jobs": int(inputs["works"]["mill_jobs"]) if kind == SAWMILL_KIND else 0, "bonus_text": bonus_text(inputs, kind),
		"upgrades": P14.upgrade_counts(opening) if kind == UPGRADE_KIND else {}, "hall": is_hall(kind), "new_kind": is_new_kind(kind),
		"discovery": KIND_DISCOVERY.get(kind, ""), "per_building": per_building_counts(opening, kind) if UPGRADE_BASES.has(kind) else {},
	}


## One discovery for the Research view: costs, progress and the reasons it
## cannot be commissioned (or resumed).
static func discovery_view(opening: Dictionary, inputs: Dictionary, id: String) -> Dictionary:
	var spec := discovery_spec(inputs, id)
	var d: Dictionary = opening["research"]["discoveries"][id]
	var state := "open"
	if int(d["done"]) > 0:
		state = "done"
	elif d["funded"]:
		state = "active" if opening["research"]["active"] == id else "paused"
	return {
		"id": id, "label": DISCOVERY_LABELS[id], "state": state, "work": spec["work"], "progress": d["progress"], "done": d["done"],
		"funded": d["funded"], "coin_upfront": spec["coin_upfront"], "coin_unit": spec["coin_unit"],
		"coin_left": (int(spec["work"]) - int(d["progress"])) * int(spec["coin_unit"]), "unlocks": DISCOVERY_UNLOCKS[id],
		"unlocks_label": KIND_LABELS[DISCOVERY_UNLOCKS[id]], "requirement": discovery_requirement(opening, inputs, id),
		"blockers": research_blockers(opening, inputs, id),
	}


## P14Rules.project_view with the P15 labels and bonuses (P14's own view
## cannot label or describe a P15 kind).
static func project_view(result: Dictionary, inputs: Dictionary) -> Dictionary:
	if result["status"] == STATUS_NONE:
		return {}
	if not is_new_kind(result["kind"]):
		var view := P14.project_view(result, inputs)
		view["label"] = result_label(result)
		view["hall"] = false
		view["new_kind"] = false
		return view
	var out := P13.project_view(result, inputs)
	var kind: String = result["kind"]
	out["label"] = result_label(result)
	out["sawmill"] = false
	out["upgrade"] = false
	out["mill_jobs"] = 0
	out["hall"] = is_hall(kind)
	out["new_kind"] = true
	var zero := {"available": 0, "needed": 0, "paid": 0}
	out["planks"] = {"upfront": zero.duplicate(), "work": zero.duplicate()}
	out["upfront"][PLANKS] = zero.duplicate()
	out["work_materials"][PLANKS] = zero.duplicate()
	out["paid_this_month"][PLANKS] = 0
	out["spent_to_date"][PLANKS] = 0
	out["remaining_materials"][PLANKS] = 0
	out["plank_upfront"] = 0
	out["plank_unit"] = 0
	out["bonus_text"] = bonus_text(inputs, kind)
	return out


## P14Rules.summarize with the P15 labels, plus the research, the
## institutions and the treasury.
static func summarize(record: Dictionary, inputs: Dictionary) -> Dictionary:
	var summary := _base_summary(record, inputs)
	var milled: int = record["ledger"]["wood"].get("milled", 0)
	summary["stocks"]["wood"]["milled"] = milled
	summary["stocks"]["wood"]["background"] = int(summary["stocks"]["wood"]["background"]) - milled
	var c: Dictionary = record["ledger"]["coin"]
	summary["stocks"]["coin"]["research"] = int(c["research_upfront_paid"]) + int(c["research_work_paid"])
	var works: Dictionary = record["works"]
	var p: Dictionary = works["planks"]
	summary["planks"] = {"opening": p["opening"], "closing": p["closing"], "expected_change": int(p["closing"]) - int(p["opening"]),
		"bought": p["market_bought"], "sold": p["market_sold"], "produced": p["produced"], "projects": int(p["project_upfront_paid"]) + int(p["project_work_paid"]),
		"overflow": p["overflow_lost"], "capacity": works["plank_storage"]["capacity"], "next": works["plank_storage"]["next"]}
	summary["works"] = works.duplicate(true)
	summary["research"] = (record["research"] as Dictionary).duplicate(true)
	summary["treasury"] = (record["treasury"] as Dictionary).duplicate(true)
	return summary


static func _base_summary(record: Dictionary, inputs: Dictionary) -> Dictionary:
	var migration: Dictionary = record["migration"]
	var housing: Dictionary = record["housing"]
	var workforce: Dictionary = record["workforce"]
	var next_workforce_record: Dictionary = record["next_workforce"]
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
	for entry in next_workforce_record["project_reductions"]:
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
			"workforce": next_workforce_record["available"], "assigned": next_workforce_record["assigned_after"].duplicate(),
			"project_workers": project_workers_next, "idle": next_workforce_record["idle"], "reduced": next_workforce_record["reduced"].duplicate(),
			"reduced_total": next_workforce_record["reduced_total"], "released": next_workforce_record["released"],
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


static func research_reasons_text(reasons: Array) -> String:
	var parts := PackedStringArray()
	for r in reasons:
		parts.append(str(RESEARCH_REASON_LABELS.get(r, r)))
	return ", ".join(parts)


## P14's warnings with the P15 labels, plus the research and the treasury.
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
		lines.append("Sawmill: %d of %d planks this month; limited by %s." % [mill["made"], mill["requested"], P14.mill_reasons_text(mill["reasons"])])
	var work: Dictionary = record["research"]["work"]
	if int(work["planned"]) > 0 and int(work["lost"]) > 0:
		lines.append("Research: %d of %d research this month; %s. Unused research is lost." % [work["points"], work["capacity"],
			research_reasons_text(work["reasons"])])
	elif int(work["planned"]) > 0 and (work["reasons"] as Array).has("sick"):
		lines.append("Research: %d scholars are sick; %d research this month." % [int(work["sick"]) - int(work["cover"]), work["points"]])
	var treasury: Dictionary = record["treasury"]
	if treasury["indebted"]:
		lines.append("Treasury: Coin closes at %d (in debt %d month%s): +%d unrest pressure%s. New commissions wait until the treasury is above zero." % [
			treasury["closing"], treasury["debt_months_after"], "" if int(treasury["debt_months_after"]) == 1 else "s", treasury["pressure"],
			(", Legitimacy -%d" % treasury["erosion"]) if int(treasury["erosion"]) > 0 else ""])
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
	if int(next_workforce_record["reduced_total"]) > 0:
		lines.append("Workers: %d fewer assigned workers next month because fewer adults remain." % next_workforce_record["reduced_total"])
		if int(works["mill_next"]["reduced"]) > 0:
			lines.append("Sawmill: %d fewer Sawmill workers next month." % works["mill_next"]["reduced"])
		if int(record["research"]["scholars_next"]["reduced"]) > 0:
			lines.append("Scholars: %d fewer scholars next month." % record["research"]["scholars_next"]["reduced"])
	return lines


## P14's events with the P15 labels and bonuses, plus research, the
## institutions and the treasury.
static func describe_events(record: Dictionary, inputs: Dictionary) -> Array[String]:
	var lines: Array[String] = []
	var market: Dictionary = record["market"]
	var works: Dictionary = record["works"]
	var research: Dictionary = record["research"]
	var work: Dictionary = research["work"]
	var institutions: Dictionary = research["institutions"]
	var discovery: String = research["commission"]["id"]
	if discovery != NO_DISCOVERY:
		lines.append("Research: %s commissioned; %d Coin paid up front (one action point)." % [DISCOVERY_LABELS[discovery], research["commission"]["upfront"]])
	if int(institutions["infirmary"]["relief"]) > 0:
		lines.append("Infirmary: %d fewer sick adults this month (%d instead of %d)." % [institutions["infirmary"]["relief"], institutions["infirmary"]["after"],
			institutions["infirmary"]["before"]])
	if int(institutions["irrigation"].get("relief", 0)) > 0:
		lines.append("Irrigation works: %d food saved from the drought (%d of %d food workers receive partial protection)." % [institutions["irrigation"]["relief"],
			institutions["irrigation"]["shielded"], institutions["irrigation"]["staff"]])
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
	if int(work["points"]) > 0:
		lines.append("Research: %d research on %s (%d of %d), %d Coin." % [work["points"], DISCOVERY_LABELS[work["focus"]], work["progress_after"], work["work"],
			work["cost"]])
	if work["completed"] != NO_DISCOVERY:
		lines.append("Discovery: %s is complete: %s can be commissioned from next month." % [DISCOVERY_LABELS[work["completed"]],
			KIND_LABELS[work["unlocks"]]])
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
	var treasury: Dictionary = record["treasury"]
	if int(treasury["opening"]) < 0 and int(treasury["closing"]) >= 0:
		lines.append("Treasury: the debt is repaid; Coin closes at %d." % treasury["closing"])
	return lines
