class_name P12Rules
extends RefCounted
## P12 balance economy (owner-approved pre-M3 balance packet P12, 0.12.0).
## Pure and deterministic: no RNG, no storage, no UI. docs/P12_BALANCE.md is
## the player-facing statement of the same rules; every coefficient here is
## PROVISIONAL and calibrated with tests/run_p12_calibration.gd.
##
## P12 is an isolated, versioned rule set. It never changes P4Rules or any
## earlier record, schema, save or replay: the P3 housing, migration and
## apportionment helpers and the P4 allocation order, work, absent-share,
## job-output and Legacy-bonus helpers are called unchanged, and the month
## record keeps every P4 record key with its P4 meaning (so the P7 politics,
## the P9 grievance and the P11 talent bonus read it as before) plus the P12
## parts below.
##
## Differences from P4 (one monthly simulation, simulate(), serves forecast
## and Seal):
##   Storage. Food, stone and wood have finite storage:
##       capacity[r] = storage_base[r] + sum(storage buildings x storage_bonus[r])
##     (Granary +food, Stockyard +stone and +wood; from the opening buildings,
##     so a store finished this month counts from the next month). The whole
##     month runs with what is available (opening + this month's production),
##     and only at closing is anything above capacity discarded:
##       lost[r] = max(0, available at closing - capacity[r]); closing = capacity.
##     Nothing spoils and nothing needs maintenance. Coin has no cap.
##   Ledger. closing = opening + background_applied + production + tax_income
##       - household_topup - project_upfront_paid - project_work_paid
##       - housing_paid - overflow_lost
##     (tax_income only for Coin, overflow_lost only for stored resources).
##   Expansion costs. Each kind has a growth % per existing building or open
##     project of the same kind (tier k = built + open of that kind):
##       upfront[r] = ceil(base upfront[r] x (100 + growth x k) / 100)
##       work units = ceil(base work units x (100 + growth x k) / 100)
##     per work unit the kind's fixed unit cost. The tier and work units are
##     locked on the project when it is commissioned. One action point per
##     commission, priorities, overrides, pause and cancellation (no refund)
##     are P4's. Five kinds: Farm, Logging camp, Quarry (job places), Granary
##     and Stockyard (storage); there is no count limit.
##   Housing target. Homes are built for the people there plus this month's
##     immigration openings (the immigration limit: 0, 3 or 6 with the P9
##     stances), at most housing_max_units_per_month (2):
##       desired = min(2, max(0, ceil((people + openings) / residents) - homes))
##     Closed immigration only repairs overcrowding. Homes take healthy
##     unassigned adults left after cover (see below) and materials at the
##     P4 housing step (after household needs, ahead of normal projects).
##   Cover for the sick. During an epidemic the absent adults are split over
##     every role as in P8 (P4Rules.absent_shares). Per job, project and the
##     new commission the plan may request temporary cover (cover_<job>,
##     <project>_cover, commission_cover; per month, never inherited). In the
##     fixed role order (food, stone, wood, projects by id, commission):
##       applied = min(requested, absent in the role, healthy free adults left)
##     so effective staff = planned - absent + applied <= planned (never above
##     capacity) and the cover comes only from the actual healthy idle pool.
##     Standing assignments never change; unused requests return to idle.
##   Taxes. No flat Coin. At closing:
##       tax = floor((working x work_rate + not working x idle_rate) / 100)
##     working = job staff who actually work (healthy + cover) + project work
##     units actually done (one per worker) + adults building homes; not
##     working = the other healthy adults (stalled or paused project workers,
##     unused cover and the idle); the sick pay nothing. Each adult is counted
##     once. The rates come from the taxation stance (P12Policy).
const P3 := preload("res://domain/p3_rules.gd")
const P4 := preload("res://domain/p4_rules.gd")
const Wire := preload("res://domain/p4_wire.gd")

const RULES_ID := "p12_balance_v1"
const RESOURCE_IDS := P4.RESOURCE_IDS
const STORED: Array[String] = ["food", "stone", "wood"]
const JOB_IDS := P4.JOB_IDS
const GROUP_IDS := P4.GROUP_IDS
const WORKING_GROUP := P4.WORKING_GROUP
const NEED_IDS := P4.NEED_IDS
const NEED_RESOURCES := P4.NEED_RESOURCES
const PRIORITIES := P4.PRIORITIES
const HOUSING_STEP := P4.HOUSING_STEP
const NEED_STEP_PREFIX := P4.NEED_STEP_PREFIX
const COMMISSION_STEP := P4.COMMISSION_STEP
const NO_KIND := P4.NO_KIND
const IDLE_ROLE := P4.IDLE_ROLE
const NO_JOB := "none"

## Sorted kinds (state, schemas); DISPLAY_KINDS is the catalogue order.
const PROJECT_KIND_IDS: Array[String] = ["farm", "granary", "logging_camp", "quarry", "stockyard"]
const DISPLAY_KINDS: Array[String] = ["farm", "logging_camp", "quarry", "granary", "stockyard"]
const STORAGE_KINDS: Array[String] = ["granary", "stockyard"]
const KIND_LABELS := {"farm": "Farm", "granary": "Granary", "logging_camp": "Logging camp", "quarry": "Quarry", "stockyard": "Stockyard"}
const KIND_PLURALS := {"farm": "Farms", "granary": "Granaries", "logging_camp": "Logging camps", "quarry": "Quarries", "stockyard": "Stockyards"}
const KIND_ICONS := {"farm": "food", "granary": "food", "logging_camp": "wood", "quarry": "stone", "stockyard": "stone"}
const RESOURCE_LABELS := P4.RESOURCE_LABELS
const JOB_LABELS := P4.JOB_LABELS
const NEED_LABELS := P4.NEED_LABELS

const ASSIGN_PREFIX := P4.ASSIGN_PREFIX
const COVER_PREFIX := "cover_"
const COMMISSION_PREFIX := P4.COMMISSION_PREFIX
const COMMISSION_FIELDS: Array[String] = ["cover", "kind", "priority", "reserve", "workers"]
const PROJECT_FIELDS: Array[String] = ["cancel", "cover", "priority", "reserve", "workers"]
const SUBPAGE_COMMISSION := P4.SUBPAGE_COMMISSION
const SUBPAGE_PROJECTS := P4.SUBPAGE_PROJECTS
const SUBPAGE_PROTECTION := P4.SUBPAGE_PROTECTION
const SUBPAGE_WORKFORCE := P4.SUBPAGE_WORKFORCE
const SUBPAGE_COVER := "cover"

const STATUS_NONE := P4.STATUS_NONE
const STATUS_BLOCKED := P4.STATUS_BLOCKED
const STATUS_CANCELLED := P4.STATUS_CANCELLED
const STATUS_PAUSED := P4.STATUS_PAUSED
const STATUS_STALLED := P4.STATUS_STALLED
const STATUS_PROGRESSED := P4.STATUS_PROGRESSED
const STATUS_COMPLETED := P4.STATUS_COMPLETED

## The P11 Legacy modifier keys (climate, crises, policies, talents) plus the
## two P12 tax rates (per 100 adults). coin_flow_delta must be 0: P12 has no
## flat Coin.
const MODIFIER_KEYS: Array[String] = ["absent_pct", "coin_flow_delta", "food_bonus_bp", "food_carry", "food_crisis_pct",
	"food_output_pct", "heating_need_pct", "immigration_pct", "ration_pct", "stone_bonus_bp", "stone_carry", "tax_idle_rate",
	"tax_work_rate", "topup_pct", "wood_bonus_bp", "wood_carry", "wood_output_pct"]
const TAX_RATE_MAX := 1000

const STOCK_MAX := P4.STOCK_MAX
const PROJECT_SEQ_MAX := P4.PROJECT_SEQ_MAX
const MAX_ACTIVE_PROJECTS := P4.MAX_ACTIVE_PROJECTS
const ACTION_POINTS_PER_MONTH := P4.ACTION_POINTS_PER_MONTH
const PROJECT_WORKERS_MAX := P4.PROJECT_WORKERS_MAX
const JOB_CAPACITY_MAX := P4.JOB_CAPACITY_MAX
const UPFRONT_COST_MAX := P4.UPFRONT_COST_MAX
const UNIT_COST_MAX := P4.UNIT_COST_MAX
const GROWTH_PCT_MAX := 1000
const BASE_WORK_UNITS_MAX := 10000
const STORAGE_MAX := 1000000000
const CAPACITY_BONUS_MAX := P4.CAPACITY_BONUS_MAX


# --- Ids and labels -------------------------------------------------------------

static func project_id(seq: int) -> String:
	return P4.project_id(seq)


static func project_seq(id: Variant) -> int:
	return P4.project_seq(id)


static func project_label(kind: String, id: String) -> String:
	return "%s #%d" % [KIND_LABELS.get(kind, kind), project_seq(id)]


static func project_ids_of(projects: Array) -> Array[String]:
	return P4.project_ids_of(projects)


static func is_storage(kind: String) -> bool:
	return STORAGE_KINDS.has(kind)


# --- Plan choices -----------------------------------------------------------------
#
# P4's choices (assign_<job>, commission_*, <project>_*) plus the per-month
# cover requests: cover_<job>, commission_cover and <project>_cover.

static func choice_ids(project_ids: Array) -> Array[String]:
	var ids: Array[String] = []
	for job in JOB_IDS:
		ids.append(ASSIGN_PREFIX + job)
		ids.append(COVER_PREFIX + job)
	for field in COMMISSION_FIELDS:
		ids.append(COMMISSION_PREFIX + field)
	for pid in project_ids:
		for field in PROJECT_FIELDS:
			ids.append("%s_%s" % [pid, field])
	ids.sort()
	return ids


static func subpage_ids() -> Array[String]:
	var ids: Array[String] = [SUBPAGE_COMMISSION, SUBPAGE_COVER, SUBPAGE_PROJECTS, SUBPAGE_PROTECTION, SUBPAGE_WORKFORCE]
	return ids


## ["assign", job] | ["cover", job] | ["commission", field] | ["project", field, id] | [].
static func parse_choice(id: Variant) -> Array:
	if typeof(id) != TYPE_STRING:
		return []
	var s: String = id
	if s.begins_with(ASSIGN_PREFIX) and JOB_IDS.has(s.substr(ASSIGN_PREFIX.length())):
		return ["assign", s.substr(ASSIGN_PREFIX.length())]
	if s.begins_with(COVER_PREFIX) and JOB_IDS.has(s.substr(COVER_PREFIX.length())):
		return ["cover", s.substr(COVER_PREFIX.length())]
	if s.begins_with(COMMISSION_PREFIX) and COMMISSION_FIELDS.has(s.substr(COMMISSION_PREFIX.length())):
		return ["commission", s.substr(COMMISSION_PREFIX.length())]
	if s.length() > P4.PROJECT_ID_LENGTH + 1 and s.unicode_at(P4.PROJECT_ID_LENGTH) == 95:
		var pid := s.substr(0, P4.PROJECT_ID_LENGTH)
		var field := s.substr(P4.PROJECT_ID_LENGTH + 1)
		if project_seq(pid) >= 1 and PROJECT_FIELDS.has(field):
			return ["project", field, pid]
	return []


static func subpage_of(id: String) -> String:
	var spec := parse_choice(id)
	if spec.is_empty():
		return ""
	if spec[0] == "assign":
		return SUBPAGE_WORKFORCE
	if spec[0] == "cover" or spec[1] == "cover":
		return SUBPAGE_COVER
	if spec[1] == "reserve":
		return SUBPAGE_PROTECTION
	return SUBPAGE_COMMISSION if spec[0] == "commission" else SUBPAGE_PROJECTS


static func is_valid_choice_value(id: Variant, value: Variant) -> bool:
	var spec := parse_choice(id)
	if spec.is_empty():
		return false
	if spec[0] == "assign" or spec[0] == "cover":
		return typeof(value) == TYPE_INT and value >= 0 and value <= JOB_CAPACITY_MAX
	match spec[1]:
		"kind":
			return typeof(value) == TYPE_STRING and (value == NO_KIND or PROJECT_KIND_IDS.has(value))
		"workers", "cover":
			return typeof(value) == TYPE_INT and value >= 0 and value <= PROJECT_WORKERS_MAX
		"priority":
			return typeof(value) == TYPE_STRING and PRIORITIES.has(value)
		"reserve", "cancel":
			return typeof(value) == TYPE_BOOL
	return false


## Baseline values: standing assignments and project staffing, no
## commission, cancellation, override or cover.
static func baseline_choices(assignments: Dictionary, projects: Array) -> Dictionary:
	var values := {}
	for job in JOB_IDS:
		values[ASSIGN_PREFIX + job] = assignments[job]
		values[COVER_PREFIX + job] = 0
	values[COMMISSION_PREFIX + "kind"] = NO_KIND
	values[COMMISSION_PREFIX + "priority"] = "normal"
	values[COMMISSION_PREFIX + "reserve"] = false
	values[COMMISSION_PREFIX + "workers"] = 0
	values[COMMISSION_PREFIX + "cover"] = 0
	for p in projects:
		var pid: String = p["id"]
		values[pid + "_cancel"] = false
		values[pid + "_cover"] = 0
		values[pid + "_priority"] = p["priority"]
		values[pid + "_reserve"] = false
		values[pid + "_workers"] = p["workers"]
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
	var assignments := {}
	var covers := {}
	for job in JOB_IDS:
		assignments[job] = choices[ASSIGN_PREFIX + job]
		covers[job] = choices[COVER_PREFIX + job]
	var commission := {}
	for field in COMMISSION_FIELDS:
		commission[field] = choices[COMMISSION_PREFIX + field]
	var projects := []
	for pid in project_ids:
		projects.append({
			"cancel": choices[pid + "_cancel"], "cover": choices[pid + "_cover"], "id": pid, "priority": choices[pid + "_priority"],
			"reserve": choices[pid + "_reserve"], "workers": choices[pid + "_workers"],
		})
	return {"assignments": assignments, "commission": commission, "covers": covers, "projects": projects}


# --- Schemas --------------------------------------------------------------------

static func cost_schema() -> Dictionary:
	return P4.cost_schema()


static func stored_schema() -> Dictionary:
	return {"food": "nat", "stone": "nat", "wood": "nat"}


static func buildings_schema() -> Dictionary:
	var schema := {}
	for kind in PROJECT_KIND_IDS:
		schema[kind] = "nat"
	return schema


static func kind_schema() -> Dictionary:
	return {
		"capacity_bonus": "nat", "growth_pct": "nat", "job": "id", "max_workers": "nat", "storage_bonus": stored_schema(),
		"unit_cost": cost_schema(), "upfront_cost": cost_schema(), "work_units": "nat",
	}


static func inputs_schema() -> Dictionary:
	var schema := P3.inputs_schema()
	var kinds := {}
	for kind in PROJECT_KIND_IDS:
		kinds[kind] = kind_schema()
	schema["project_kinds"] = kinds
	schema["storage_base"] = stored_schema()
	return schema


## One open project: P4's fields plus its locked tier and work units.
static func project_schema() -> Dictionary:
	return {"commissioned_month": "nat", "id": "id", "kind": "id", "priority": "id", "progress": "nat", "tier": "nat",
		"work_units": "nat", "workers": "nat"}


static func projects_schema() -> Array:
	return [project_schema(), MAX_ACTIVE_PROJECTS]


static func opening_schema() -> Dictionary:
	return {
		"assignments": P4.jobs_schema(), "buildings": buildings_schema(), "hardship_streak": "nat", "housing_units": "nat",
		"month": "nat", "next_project_seq": "nat", "population": P4.population_schema(), "projects": projects_schema(),
		"stocks": P4.stocks_schema(),
	}


## Structured plan (plan_from_choices()).
static func plan_schema() -> Dictionary:
	return {
		"assignments": P4.jobs_schema(),
		"commission": {"cover": "nat", "kind": "id", "priority": "id", "reserve": "bool", "workers": "nat"},
		"covers": P4.jobs_schema(),
		"projects": [{"cancel": "bool", "cover": "nat", "id": "id", "priority": "id", "reserve": "bool", "workers": "nat"}, MAX_ACTIVE_PROJECTS],
	}


# --- Validation -----------------------------------------------------------------

static func validate_inputs(inputs: Variant) -> Array[String]:
	var errors: Array[String] = []
	if typeof(Wire.to_wire(inputs, inputs_schema(), "fixture_inputs", errors)) == TYPE_NIL:
		return errors
	var p3_inputs: Dictionary = (inputs as Dictionary).duplicate(true)
	p3_inputs.erase("project_kinds")
	p3_inputs.erase("storage_base")
	errors.append_array(P3.validate_inputs(p3_inputs))
	if inputs["background_flow"]["coin"] != 0:
		errors.append("fixture_inputs.background_flow.coin: P12 has no flat Coin (taxes are earned by work)")
	for r in STORED:
		if inputs["storage_base"][r] > STORAGE_MAX:
			errors.append("fixture_inputs.storage_base.%s: above %d" % [r, STORAGE_MAX])
	for kind in PROJECT_KIND_IDS:
		var spec: Dictionary = inputs["project_kinds"][kind]
		var path := "fixture_inputs.project_kinds.%s" % kind
		var storage := is_storage(kind)
		if storage and (spec["job"] != NO_JOB or spec["capacity_bonus"] != 0):
			errors.append("%s: a store has no job places" % path)
		elif not storage and not JOB_IDS.has(spec["job"]):
			errors.append("%s.job: unknown job" % path)
		for r in RESOURCE_IDS:
			if spec["upfront_cost"][r] > UPFRONT_COST_MAX:
				errors.append("%s.upfront_cost.%s: above %d" % [path, r, UPFRONT_COST_MAX])
			if spec["unit_cost"][r] > UNIT_COST_MAX:
				errors.append("%s.unit_cost.%s: above %d" % [path, r, UNIT_COST_MAX])
		for r in STORED:
			if spec["storage_bonus"][r] > STORAGE_MAX or (not storage and spec["storage_bonus"][r] != 0):
				errors.append("%s.storage_bonus.%s: out of range" % [path, r])
		if spec["work_units"] < 1 or spec["work_units"] > BASE_WORK_UNITS_MAX:
			errors.append("%s.work_units: must be 1..%d" % [path, BASE_WORK_UNITS_MAX])
		if spec["max_workers"] < 1 or spec["max_workers"] > PROJECT_WORKERS_MAX:
			errors.append("%s.max_workers: must be 1..%d" % [path, PROJECT_WORKERS_MAX])
		if spec["capacity_bonus"] > CAPACITY_BONUS_MAX:
			errors.append("%s.capacity_bonus: above %d" % [path, CAPACITY_BONUS_MAX])
		if spec["growth_pct"] > GROWTH_PCT_MAX:
			errors.append("%s.growth_pct: above %d" % [path, GROWTH_PCT_MAX])
	return errors


static func validate_modifiers(modifiers: Variant) -> Array[String]:
	var errors: Array[String] = []
	if typeof(modifiers) != TYPE_DICTIONARY:
		errors.append("modifiers: expected a dictionary")
		return errors
	var d: Dictionary = modifiers
	if d.size() != MODIFIER_KEYS.size() or not d.has_all(MODIFIER_KEYS):
		errors.append("modifiers: expected exactly keys %s" % [MODIFIER_KEYS])
		return errors
	var legacy := d.duplicate()
	legacy.erase("tax_idle_rate")
	legacy.erase("tax_work_rate")
	errors.append_array(P4.validate_modifiers(legacy))
	if d["coin_flow_delta"] != 0:
		errors.append("modifiers.coin_flow_delta: P12 has no flat Coin")
	for key in ["tax_idle_rate", "tax_work_rate"]:
		if typeof(d[key]) != TYPE_INT or d[key] < 0 or d[key] > TAX_RATE_MAX:
			errors.append("modifiers.%s: must be an integer 0..%d" % [key, TAX_RATE_MAX])
	return errors


# --- Capacity, storage and costs --------------------------------------------------

static func job_capacity(inputs: Dictionary, buildings: Dictionary) -> Dictionary:
	var capacity := {}
	for job in JOB_IDS:
		capacity[job] = inputs["job_capacity"][job]
	for kind in PROJECT_KIND_IDS:
		var spec: Dictionary = inputs["project_kinds"][kind]
		if not is_storage(kind):
			capacity[spec["job"]] += int(buildings[kind]) * int(spec["capacity_bonus"])
	return capacity


static func storage_capacity(inputs: Dictionary, buildings: Dictionary) -> Dictionary:
	var capacity := {}
	for r in STORED:
		capacity[r] = inputs["storage_base"][r]
	for kind in STORAGE_KINDS:
		var spec: Dictionary = inputs["project_kinds"][kind]
		for r in STORED:
			capacity[r] += int(buildings[kind]) * int(spec["storage_bonus"][r])
	return capacity


## Built plus open projects of kind: the tier of its next commission.
static func tier_of(opening: Dictionary, kind: String) -> int:
	var count: int = opening["buildings"][kind]
	for p in opening["projects"]:
		if p["kind"] == kind:
			count += 1
	return count


static func scale_pct(spec: Dictionary, tier: int) -> int:
	return 100 + int(spec["growth_pct"]) * tier


## Costs of a project of kind at tier: {tier, scale_pct, upfront, unit_cost,
## work_units, progress_cost (unit cost x work units), total}.
static func cost_at(inputs: Dictionary, kind: String, tier: int) -> Dictionary:
	var spec: Dictionary = inputs["project_kinds"][kind]
	var scale := scale_pct(spec, tier)
	var upfront := {}
	var progress := {}
	var total := {}
	var units: int = P3.ceil_div(int(spec["work_units"]) * scale, 100)
	for r in RESOURCE_IDS:
		upfront[r] = P3.ceil_div(int(spec["upfront_cost"][r]) * scale, 100)
		progress[r] = int(spec["unit_cost"][r]) * units
		total[r] = int(upfront[r]) + int(progress[r])
	return {"progress_cost": progress, "scale_pct": scale, "tier": tier, "total": total, "unit_cost": (spec["unit_cost"] as Dictionary).duplicate(),
		"upfront": upfront, "work_units": units}


static func next_cost(opening: Dictionary, inputs: Dictionary, kind: String) -> Dictionary:
	return cost_at(inputs, kind, tier_of(opening, kind))


## Locked spec of an open project for P4Rules._work: its work units and the
## kind's unit cost.
static func work_spec(inputs: Dictionary, project: Dictionary) -> Dictionary:
	return {"unit_cost": inputs["project_kinds"][project["kind"]]["unit_cost"], "work_units": project["work_units"]}


static func validate_opening(opening: Variant, inputs: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	if typeof(Wire.to_wire(opening, opening_schema(), "opening", errors)) == TYPE_NIL:
		return errors
	errors.append_array(P3.validate_stocks(opening["stocks"]))
	errors.append_array(P3.validate_housing_units(opening["housing_units"]))
	errors.append_array(P3.validate_population(opening["population"]))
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
		var seq := project_seq(p["id"])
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

## Cover in the fixed role order from the healthy free adults (see header).
## absent: P4Rules.absent_shares of the plan. Returns {pool, applied, requested,
## unused, roles [{id, planned, absent, requested, applied}], by_role}.
static func allocate_cover(plan: Dictionary, absent: Dictionary, idle_planned: int) -> Dictionary:
	var pool: int = idle_planned - int(absent[IDLE_ROLE])
	var left := pool
	var roles := []
	var by_role := {}
	var requested_total := 0
	var applied_total := 0
	var entries := []
	for job in JOB_IDS:
		entries.append([job, int(plan["assignments"][job]), int(plan["covers"][job])])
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


## Housing with the P12 target: P3's housing step with the vacancy that
## makes ceil((people + openings) / residents) the homes wanted.
static func allocate_housing(available: Dictionary, ledger: Dictionary, units_before: int, total: int, idle_workers: int, openings: int,
		inputs: Dictionary, errors: Array[String]) -> Dictionary:
	var residents: int = inputs["residents_per_unit"]
	var housing_inputs: Dictionary = inputs.duplicate()
	housing_inputs["housing_vacancy_target_units"] = P3.ceil_div(total + openings, residents) - P3.ceil_div(total, residents)
	var housing := P3._allocate_housing(available, ledger, units_before, total, idle_workers, housing_inputs, errors)
	if not housing.is_empty():
		housing["openings"] = openings
	return housing


## The single monthly simulation. Returns the month record or {} after
## appending to errors. modifiers: exactly MODIFIER_KEYS.
@warning_ignore("integer_division")
static func simulate(opening: Dictionary, inputs: Dictionary, plan: Dictionary, errors: Array[String], modifiers: Dictionary) -> Dictionary:
	var problems := validate_modifiers(modifiers)
	if problems.is_empty():
		problems = validate_inputs(inputs)
	if problems.is_empty():
		problems = validate_opening(opening, inputs)
	if problems.is_empty():
		problems = validate_plan(opening, inputs, plan)
	if not problems.is_empty():
		for problem in problems:
			errors.append("simulation: " + problem)
		return {}
	var o: Dictionary = opening.duplicate(true)
	var pl: Dictionary = plan.duplicate(true)
	var month: int = o["month"]
	var population: Dictionary = o["population"]
	var adults: int = population[WORKING_GROUP]
	var kinds: Dictionary = inputs["project_kinds"]
	var capacity := job_capacity(inputs, o["buildings"])
	var storage := storage_capacity(inputs, o["buildings"])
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
	# Healthy free adults left after cover build homes.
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
			"closing": 0, "household_topup": 0, "housing_paid": 0, "opening": opening_stock, "overflow_lost": 0,
			"production": made, "project_upfront_paid": 0, "project_work_paid": 0, "tax_income": 0,
		}
		available[r] = opening_stock + made + applied
	var unreserved := available.duplicate()

	# 3-5. Projects, needs and housing in the P4 allocation order.
	var total_before := P3.population_total(population)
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
	var needs := {}
	var housing := {}
	for step in order:
		var step_id: String = step
		if step_id == HOUSING_STEP:
			housing = allocate_housing(available, ledger, o["housing_units"], total_before, idle_for_housing, openings, inputs, errors)
			if housing.is_empty():
				return {}
		elif step_id.begins_with(NEED_STEP_PREFIX):
			var need := step_id.substr(NEED_STEP_PREFIX.length())
			var entry := _need_step(need, total_before, inputs, modifiers, available, unreserved, ledger, errors)
			if entry.is_empty():
				return {}
			needs[need] = entry
		elif step_id == COMMISSION_STEP:
			var working: int = int(commission["workers"]) - int(absent[COMMISSION_STEP]) + int(cover["by_role"][COMMISSION_STEP])
			commission_result = _commission_step(o, inputs, commission, available, ledger, errors, working)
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
		commission_result = _no_commission(month, commission)
	var project_results := []
	for p in o["projects"]:
		var pid: String = p["id"]
		if planned_by_id[pid]["cancel"]:
			project_results.append(_cancelled_result(p, planned_by_id[pid]))
		else:
			project_results.append(results[pid])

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
		var identity: int = int(entry["opening"]) + int(entry["background_applied"]) + int(entry["production"]) + int(entry["tax_income"]) \
			- int(entry["household_topup"]) - int(entry["project_upfront_paid"]) - int(entry["project_work_paid"]) - int(entry["housing_paid"]) \
			- int(entry["overflow_lost"])
		if identity != entry["closing"] or entry["closing"] < 0 or entry["closing"] > STOCK_MAX:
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
		continuing.append(_carried(res))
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
			continuing.append(_carried(commission_result))

	# 8. Next-month workforce (P4): idle first, then largest remainder.
	var next_workforce := _next_workforce(assigned, continuing, migration, released)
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


## Household need step (P4 with the P9 policy modifiers): top-up scaled by
## taxation, rationing caps what the store gives, the need stays true.
static func _need_step(need: String, people: int, inputs: Dictionary, modifiers: Dictionary, available: Dictionary, unreserved: Dictionary,
		ledger: Dictionary, errors: Array[String]) -> Dictionary:
	var r: String = NEED_RESOURCES[need]
	var demand := P3.checked_mul(people, inputs["need_per_100_people"][need])
	if demand.is_empty():
		errors.append("simulation: %s need out of range" % need)
		return {}
	var required := 0
	if need == "heating":
		var heat := P3.checked_mul(demand[0], modifiers["heating_need_pct"])
		if not heat.is_empty():
			heat = P3.checked_mul(heat[0], modifiers["topup_pct"])
		if heat.is_empty():
			errors.append("simulation: heating need out of range")
			return {}
		required = P3.ceil_div(heat[0], 1000000)
	else:
		var food := P3.checked_mul(demand[0], modifiers["topup_pct"])
		if food.is_empty():
			errors.append("simulation: food need out of range")
			return {}
		required = P3.ceil_div(food[0], 10000)
	var cap := required
	if need == "food":
		cap = P4._scaled_output(required, modifiers["ration_pct"])[0]
	var supplied: int = mini(cap, int(available[r]))
	var by_default: int = mini(cap, int(unreserved[r]))
	available[r] -= supplied
	unreserved[r] -= by_default
	ledger[r]["household_topup"] += supplied
	return {"diverted_by_override": by_default - supplied, "required": required, "resource": r, "supplied": supplied,
		"unmet": required - supplied}


static func _project_step(committed: Dictionary, planned: Dictionary, inputs: Dictionary, available: Dictionary, ledger: Dictionary,
		errors: Array[String], working: int) -> Dictionary:
	var spec := work_spec(inputs, committed)
	var work := P4._work(spec, working, committed["progress"], available, ledger, errors)
	if work.is_empty():
		return {}
	return {
		"blocked_by": [], "commissioned_month": committed["commissioned_month"], "id": committed["id"], "kind": committed["kind"],
		"limited_by": work["limited_by"], "materials": work["materials"], "new": false, "priority": planned["priority"],
		"progress_after": work["progress_after"], "progress_before": committed["progress"], "reserved": planned["reserve"],
		"status": P4._work_status(planned["workers"], work["work_done"], work["progress_after"], committed["work_units"]),
		"tier": committed["tier"], "upfront": P4._zero_materials(), "work_done": work["work_done"], "work_units": committed["work_units"],
		"work_wanted": work["work_wanted"], "workers": planned["workers"],
	}


static func _commission_step(opening: Dictionary, inputs: Dictionary, commission: Dictionary, available: Dictionary, ledger: Dictionary,
		errors: Array[String], working: int) -> Dictionary:
	var kind: String = commission["kind"]
	var cost := next_cost(opening, inputs, kind)
	var units: int = cost["work_units"]
	var result := {
		"blocked_by": [], "commissioned_month": opening["month"], "id": project_id(opening["next_project_seq"]), "kind": kind,
		"limited_by": [], "materials": P4._zero_materials(), "new": true, "priority": commission["priority"], "progress_after": 0,
		"progress_before": 0, "reserved": commission["reserve"], "status": STATUS_BLOCKED, "tier": cost["tier"], "upfront": {},
		"work_done": 0, "work_units": units, "work_wanted": 0, "workers": commission["workers"],
	}
	var upfront: Dictionary = cost["upfront"]
	var blocked := []
	for r in RESOURCE_IDS:
		if available[r] < upfront[r]:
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


static func _no_commission(month: int, commission: Dictionary) -> Dictionary:
	var result := P4._no_commission(month, commission)
	result["tier"] = 0
	return result


static func _cancelled_result(committed: Dictionary, planned: Dictionary) -> Dictionary:
	return {
		"blocked_by": [], "commissioned_month": committed["commissioned_month"], "id": committed["id"], "kind": committed["kind"],
		"limited_by": [], "materials": P4._zero_materials(), "new": false, "priority": planned["priority"], "progress_after": 0,
		"progress_before": committed["progress"], "reserved": false, "status": STATUS_CANCELLED, "tier": committed["tier"],
		"upfront": P4._zero_materials(), "work_done": 0, "work_units": committed["work_units"], "work_wanted": 0, "workers": 0,
	}


static func _carried(result: Dictionary) -> Dictionary:
	return {
		"commissioned_month": result["commissioned_month"], "id": result["id"], "kind": result["kind"], "priority": result["priority"],
		"progress": result["progress_after"], "tier": result["tier"], "work_units": result["work_units"], "workers": result["workers"],
	}


static func _next_workforce(assigned: Dictionary, continuing: Array, migration: Dictionary, released: int) -> Dictionary:
	var adults_after: int = migration["population_after"][WORKING_GROUP]
	var counts := {}
	var slots := []
	var kept_before := 0
	for job in JOB_IDS:
		counts[job] = assigned[job]
		slots.append(job)
		kept_before += int(assigned[job])
	for p in continuing:
		counts[p["id"]] = p["workers"]
		slots.append(p["id"])
		kept_before += int(p["workers"])
	var cut := {}
	if kept_before > adults_after:
		cut = P3.apportion(counts, slots, kept_before - adults_after)
		if cut.is_empty():
			return {}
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
	var reductions := []
	for p in continuing:
		var before: int = p["workers"]
		p["workers"] = before - int(cut[p["id"]])
		kept_after += int(p["workers"])
		reductions.append({"id": p["id"], "reduced": cut[p["id"]], "workers_after": p["workers"], "workers_before": before})
	return {
		"assigned_after": assigned_after, "assigned_before": assigned.duplicate(), "available": adults_after,
		"idle": adults_after - kept_after, "project_reductions": reductions, "reduced": reduced,
		"reduced_total": kept_before - kept_after, "released": released,
	}


## Canonical comparison text of a month record (sorted keys, exact ints).
static func record_text(record: Dictionary) -> String:
	return JSON.stringify(record, "", true)


# --- Views ------------------------------------------------------------------------

## Catalogue entry of kind for the next commission from opening: the P4 view
## keys with the costs of its tier, plus tier, growth, storage and the
## progress cost.
static func kind_view(opening: Dictionary, inputs: Dictionary, kind: String) -> Dictionary:
	var spec: Dictionary = inputs["project_kinds"][kind]
	var cost := next_cost(opening, inputs, kind)
	return {
		"kind": kind, "label": KIND_LABELS[kind], "job": spec["job"], "upfront_cost": cost["upfront"], "unit_cost": cost["unit_cost"],
		"work_units": cost["work_units"], "max_workers": spec["max_workers"], "capacity_bonus": spec["capacity_bonus"],
		"storage_bonus": (spec["storage_bonus"] as Dictionary).duplicate(), "total_cost": cost["total"], "progress_cost": cost["progress_cost"],
		"tier": cost["tier"], "growth_pct": spec["growth_pct"], "scale_pct": cost["scale_pct"], "storage": is_storage(kind),
		"built": opening["buildings"][kind], "icon": KIND_ICONS[kind],
	}


## P4Rules.project_view of one result with the locked costs of the project.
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
		"tier": result["tier"], "storage": is_storage(result["kind"]),
	}


static func result_label(result: Dictionary) -> String:
	if result["new"] and result["status"] == STATUS_BLOCKED:
		return "New " + str(KIND_LABELS[result["kind"]])
	return project_label(result["kind"], result["id"])


## Compact view model of a month record: P4Rules.summarize()'s keys (so the
## P4-P11 pages read it unchanged) with P12's taxes in Coin's inflow, plus
## storage {r: {capacity, closing, lost, before_cap, next}}, taxes, cover and
## the stores' total loss.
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
		stocks[r] = {
			"opening": e["opening"], "closing": e["closing"], "expected_change": int(e["closing"]) - int(e["opening"]),
			"background": int(e["background_applied"]) + int(e["tax_income"]), "production": e["production"],
			"household_topup": e["household_topup"], "project_upfront": e["project_upfront_paid"], "project_work": e["project_work_paid"],
			"projects": int(e["project_upfront_paid"]) + int(e["project_work_paid"]), "housing": e["housing_paid"],
			"shortfall": e["background_shortfall"], "tax": e["tax_income"], "overflow": e["overflow_lost"],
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
		"warnings": describe_warnings(record),
		"events": describe_events(record, inputs),
	}


static func _amounts(bundle: Dictionary, field: String, resources: Array) -> String:
	var parts := PackedStringArray()
	for r in resources:
		parts.append("%d %s" % [bundle[r][field], r])
	return ", ".join(parts)


## Plain warnings in a stable order: P4's, plus full stores and uncovered
## sickness.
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


static func describe_events(record: Dictionary, inputs: Dictionary) -> Array[String]:
	var lines: Array[String] = []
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


## "+6 food job places" or "+150 food storage".
static func bonus_text(inputs: Dictionary, kind: String) -> String:
	var spec: Dictionary = inputs["project_kinds"][kind]
	if not is_storage(kind):
		return "+%d %s job places" % [spec["capacity_bonus"], str(JOB_LABELS[spec["job"]]).to_lower()]
	var parts := PackedStringArray()
	for r in STORED:
		if int(spec["storage_bonus"][r]) > 0:
			parts.append("+%d %s" % [spec["storage_bonus"][r], r])
	return " and ".join(parts) + " storage"
