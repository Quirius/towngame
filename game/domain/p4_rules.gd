class_name P4Rules
extends RefCounted
## P4 construction-project rules (owner-approved P4 design, core only), shared
## by P4Plan, P4Forecast, P4Resolver and P4GenerationEnvelope. Pure and
## deterministic: no RNG use, no storage, no UI.
##
## P4 keeps the P3 model unchanged (stocks, background flow, staffed linear
## production, household needs, organic housing, migration, hardship streak,
## largest-remainder reductions; the P3 housing, migration and apportionment
## code is called directly) and replaces the P2/P3 sample claims with real
## construction projects. There are no fixture claims in P4.
##
## State per month: the P3 fields plus projects (open, committed projects in
## ascending id order), buildings (completed project count per kind) and
## next_project_seq (the next project number; never reused).
##
## Action points (AP). ACTION_POINTS_PER_MONTH = 1 at the start of every
## month, no carryover, nothing saved: AP always refreshes. Commissioning one
## new project is the only AP use; the plan holds at most one pending
## commission (the commission_* choices), so the reservation is visible in the
## choices and cancelling the proposal (commission_kind "none") returns it. The
## AP is spent exactly once, and only when the Seal actually funds the project.
## Continuing, staffing, pausing (0 workers), re-prioritising, overriding and
## cancelling committed projects are free. Organic housing is automatic/free.
##
## Commission eligibility (plan time and again at Seal, from the immutable
## baseline): the OPENING stock must hold the full upfront bundle of the kind
## (projected production never counts), fewer than MAX_ACTIVE_PROJECTS open
## projects and project numbers left. Ineligible requests are rejected without
## changing the plan. At Seal the upfront bundle must also be allocatable at
## the commission's place in the allocation order (after household protection
## and earlier claims); otherwise the commission is "blocked": no project, no
## charge, no AP spent, no project number used, and every other choice of the
## plan is still sealed. Its planned workers stay unused for the month (no
## implicit transfer) and are idle next month.
##
## Workforce. One shared adult workforce for jobs and projects, explicit in the
## plan: sum(job workers) + sum(project workers) + commission workers <= adults,
## each job <= its opening capacity, each project <= its kind's max_workers.
## Violating plans are rejected, never clamped. Housing uses only workers
## assigned to nothing. Project workers persist across months; stalled or
## paused workers stay reserved. Completed projects' and blocked commissions'
## workers are idle next month. When migration shrinks the adults, idle adults
## absorb the loss first, then sum(assigned) - adults_after places are removed
## by largest remainder over the job slots (food, stone, wood) followed by the
## continuing projects in ascending id order (that order is the tie-break).
##
## One monthly simulation, simulate(), produces the month record for both
## Forecast and Seal. Steps:
##   1. Workforce and staffed production with the opening job capacity
##      (base capacity + buildings * capacity_bonus).
##   2. Ledger per resource:
##        closing = opening + background_applied + production
##                  - household_topup - project_upfront_paid - project_work_paid
##                  - housing_paid
##      (background flow exactly as P3: no debt, shortfall reported.)
##   3. Allocation order:
##        projects with this month's override (reserve), by priority
##        (high, normal, low); household basic needs (default protection);
##        high projects; organic housing (normal), then normal projects; low
##        projects. Within one rank: oldest commission month, then project
##        number; a new commission is the newest. Cancelled projects take no
##        step. Each project step handles that project only: a new commission
##        first pays its whole upfront bundle or is blocked (then nothing
##        else), then its work.
##   4. Work: wanted = min(workers, work_units - progress) work units (one unit
##      per worker per month; workers <= max_workers). Funded = wanted limited
##      by floor(available / unit cost) per resource; only funded whole units
##      are paid (funded * unit cost) and added to progress. No partial units,
##      no payment beyond completion. Production of the month can pay work.
##   5. Housing (P3, unchanged) with the workers assigned to nothing.
##   6. Migration (P3, unchanged) using the closing housing.
##   7. Completion: progress == work_units completes the project this month;
##      its kind's building count rises and the capacity bonus applies from the
##      next month (new places start unstaffed). Cancellation: the project is
##      removed, progress discarded, spent materials and AP stay spent.
##   8. Next-month workforce: as above.
##
## PROVISIONAL P4 FIXTURE KNOBS (state fixture_inputs.project_kinds), not
## balance; see P4MonthState.make_fixture():
##   farm   -> food job   upfront coin 10, stone 2, wood 6; per work unit wood 1;
##             8 work units; max 4 workers; +6 food job places
##   quarry -> stone job  upfront coin 12, wood 4; per work unit food 1, wood 1;
##             10 work units; max 5 workers; +5 stone job places
##
## Bounds keep every intermediate far below 2^63; products that could grow use
## checked arithmetic.

const P3RulesScript := preload("res://domain/p3_rules.gd")
const WireScript := preload("res://domain/p4_wire.gd")

const RUN_KIND := "p4_projects"
const RESOURCE_IDS := P3RulesScript.RESOURCE_IDS
const JOB_IDS := P3RulesScript.JOB_IDS
const GROUP_IDS := P3RulesScript.GROUP_IDS
const WORKING_GROUP := P3RulesScript.WORKING_GROUP
const NEED_IDS := P3RulesScript.NEED_IDS
const NEED_RESOURCES := P3RulesScript.NEED_RESOURCES
const PRIORITIES := P3RulesScript.PRIORITIES
const HOUSING_STEP := P3RulesScript.HOUSING_STEP
const NEED_STEP_PREFIX := P3RulesScript.NEED_STEP_PREFIX
const COMMISSION_STEP := "commission"

## Sorted project kinds; the per-kind data is in fixture_inputs.project_kinds.
const PROJECT_KIND_IDS := ["farm", "quarry"]
const NO_KIND := "none"
const PROJECT_PREFIX := "project_"
const PROJECT_ID_LENGTH := 14
const PROJECT_SEQ_MAX := 999999
const MAX_ACTIVE_PROJECTS := 32
const ACTION_POINTS_PER_MONTH := 1

const ASSIGN_PREFIX := P3RulesScript.ASSIGN_PREFIX
const COMMISSION_PREFIX := "commission_"
const COMMISSION_FIELDS := ["kind", "priority", "reserve", "workers"]
const PROJECT_FIELDS := ["cancel", "priority", "reserve", "workers"]

const SUBPAGE_COMMISSION := "commission"
const SUBPAGE_PROJECTS := "projects"
const SUBPAGE_PROTECTION := "protection"
const SUBPAGE_WORKFORCE := "workforce"

const STATUS_NONE := "none"
const STATUS_BLOCKED := "blocked"
const STATUS_CANCELLED := "cancelled"
const STATUS_PAUSED := "paused"
const STATUS_STALLED := "stalled"
const STATUS_PROGRESSED := "progressed"
const STATUS_COMPLETED := "completed"

## Optional per-month climate modifiers (P6 seasons). An empty dictionary is
## the historical P4 rule set exactly; see validate_modifiers().
const MODIFIER_KEYS := ["food_output_pct", "heating_need_pct"]
## P8 crisis modifiers: the climate keys plus the effects of the month's
## committed crises (sorted). Neutral values (100, 100, 0) reproduce the
## climate-only month exactly.
const CRISIS_MODIFIER_KEYS := ["absent_pct", "food_crisis_pct", "food_output_pct", "heating_need_pct", "wood_output_pct"]
## P9 policy modifiers: the crisis keys plus the effects of the month's
## governing policies (sorted). Neutral values (0, 100, 100, 100) reproduce
## the crisis month exactly; see _validate_policy_modifiers().
const POLICY_MODIFIER_KEYS := ["absent_pct", "coin_flow_delta", "food_crisis_pct", "food_output_pct", "heating_need_pct",
	"immigration_pct", "ration_pct", "topup_pct", "wood_output_pct"]
## P11 Legacy modifiers: the policy keys plus, per produced resource, the
## talent bonus in basis points of job output and the carried fraction of a
## unit in 1/LEGACY_UNIT (see legacy_bonus()). Zero bonuses with zero carries
## reproduce the policy month exactly.
const LEGACY_RESOURCES := ["food", "stone", "wood"]
const LEGACY_MODIFIER_KEYS := ["absent_pct", "coin_flow_delta", "food_bonus_bp", "food_carry", "food_crisis_pct", "food_output_pct",
	"heating_need_pct", "immigration_pct", "ration_pct", "stone_bonus_bp", "stone_carry", "topup_pct", "wood_bonus_bp", "wood_carry",
	"wood_output_pct"]
const LEGACY_UNIT := 10000
const LEGACY_BONUS_BP_MAX := 10000
const MODIFIER_PCT_MAX := 1000
## Role of the adults assigned to nothing in absent_shares() (they build homes).
const IDLE_ROLE := "idle"

const STOCK_MAX := P3RulesScript.STOCK_MAX
const JOB_CAPACITY_MAX := P3RulesScript.JOB_CAPACITY_MAX
const UNIT_COST_MAX := P3RulesScript.UNIT_COST_MAX
const UPFRONT_COST_MAX := 1000000
const WORK_UNITS_MAX := 10000
const PROJECT_WORKERS_MAX := 1000
const CAPACITY_BONUS_MAX := 10000

const RESOURCE_LABELS := P3RulesScript.RESOURCE_LABELS
const NEED_LABELS := P3RulesScript.NEED_LABELS
const JOB_LABELS := P3RulesScript.JOB_LABELS
const KIND_LABELS := {"farm": "Farm", "quarry": "Quarry"}
const PRIORITY_LABELS := {"high": "High", "normal": "Normal", "low": "Low"}
const FACTOR_LABELS := P3RulesScript.FACTOR_LABELS


# --- Project ids --------------------------------------------------------------

## Stable id of project number seq (1..PROJECT_SEQ_MAX): project_000001.
static func project_id(seq: int) -> String:
	return PROJECT_PREFIX + ("%06d" % seq)


## Project number of a canonical project id, or -1.
static func project_seq(id: Variant) -> int:
	if typeof(id) != TYPE_STRING:
		return -1
	var s: String = id
	if s.length() != PROJECT_ID_LENGTH or not s.begins_with(PROJECT_PREFIX):
		return -1
	var value := 0
	for i in range(PROJECT_PREFIX.length(), PROJECT_ID_LENGTH):
		var c := s.unicode_at(i)
		if c < 48 or c > 57:
			return -1
		value = value * 10 + (c - 48)
	return value if value >= 1 else -1


## Plain label of a project ("Farm #3").
static func project_label(kind: String, id: String) -> String:
	return "%s #%d" % [KIND_LABELS.get(kind, kind), project_seq(id)]


static func project_ids_of(projects: Array) -> Array[String]:
	var ids: Array[String] = []
	for p in projects:
		ids.append(p["id"])
	return ids


# --- Plan choices -------------------------------------------------------------
#
# Choice ids (all persist unless noted):
#   assign_<job> (int)                         subpage "workforce"
#   commission_kind ("none" | kind), commission_workers (int),
#   commission_priority                        subpage "commission"; per month
#   <project id>_workers (int), _priority, _cancel (bool)
#                                              subpage "projects"; workers and
#                                              priority persist, cancel is a
#                                              one-month action
#   commission_reserve, <project id>_reserve (bool)
#                                              subpage "protection"; the
#                                              deliberate per-month override,
#                                              never inherited
# The id set depends on the committed projects of the baseline.

## Sorted choice ids for the committed project ids.
static func choice_ids(project_ids: Array) -> Array[String]:
	var ids: Array[String] = []
	for job in JOB_IDS:
		ids.append(ASSIGN_PREFIX + job)
	for field in COMMISSION_FIELDS:
		ids.append(COMMISSION_PREFIX + field)
	for pid in project_ids:
		for field in PROJECT_FIELDS:
			ids.append("%s_%s" % [pid, field])
	ids.sort()
	return ids


static func subpage_ids() -> Array[String]:
	var ids: Array[String] = [SUBPAGE_COMMISSION, SUBPAGE_PROJECTS, SUBPAGE_PROTECTION, SUBPAGE_WORKFORCE]
	return ids


## ["assign", job] | ["commission", field] | ["project", field, project id] |
## [] for anything else (the project id is not checked against a baseline).
static func parse_choice(id: Variant) -> Array:
	if typeof(id) != TYPE_STRING:
		return []
	var s: String = id
	if s.begins_with(ASSIGN_PREFIX) and JOB_IDS.has(s.substr(ASSIGN_PREFIX.length())):
		return ["assign", s.substr(ASSIGN_PREFIX.length())]
	if s.begins_with(COMMISSION_PREFIX) and COMMISSION_FIELDS.has(s.substr(COMMISSION_PREFIX.length())):
		return ["commission", s.substr(COMMISSION_PREFIX.length())]
	if s.length() > PROJECT_ID_LENGTH + 1 and s.unicode_at(PROJECT_ID_LENGTH) == 95:
		var pid := s.substr(0, PROJECT_ID_LENGTH)
		var field := s.substr(PROJECT_ID_LENGTH + 1)
		if project_seq(pid) >= 1 and PROJECT_FIELDS.has(field):
			return ["project", field, pid]
	return []


static func subpage_of(id: String) -> String:
	var spec := parse_choice(id)
	if spec.is_empty():
		return ""
	if spec[0] == "assign":
		return SUBPAGE_WORKFORCE
	if spec[1] == "reserve":
		return SUBPAGE_PROTECTION
	return SUBPAGE_COMMISSION if spec[0] == "commission" else SUBPAGE_PROJECTS


## Exact type and range of one choice value (no coercion). Workforce,
## capacity and eligibility limits are checked by validate_plan().
static func is_valid_choice_value(id: Variant, value: Variant) -> bool:
	var spec := parse_choice(id)
	if spec.is_empty():
		return false
	if spec[0] == "assign":
		return typeof(value) == TYPE_INT and value >= 0 and value <= JOB_CAPACITY_MAX
	match spec[1]:
		"kind":
			return typeof(value) == TYPE_STRING and (value == NO_KIND or PROJECT_KIND_IDS.has(value))
		"workers":
			return typeof(value) == TYPE_INT and value >= 0 and value <= PROJECT_WORKERS_MAX
		"priority":
			return typeof(value) == TYPE_STRING and PRIORITIES.has(value)
		"reserve", "cancel":
			return typeof(value) == TYPE_BOOL
	return false


## Plan values implied by a committed baseline: standing job assignments,
## standing project workers and priorities, no commission, no cancellation,
## no override.
static func baseline_choices(assignments: Dictionary, projects: Array) -> Dictionary:
	var values := {}
	for job in JOB_IDS:
		values[ASSIGN_PREFIX + job] = assignments[job]
	values[COMMISSION_PREFIX + "kind"] = NO_KIND
	values[COMMISSION_PREFIX + "priority"] = "normal"
	values[COMMISSION_PREFIX + "reserve"] = false
	values[COMMISSION_PREFIX + "workers"] = 0
	for p in projects:
		var pid: String = p["id"]
		values[pid + "_cancel"] = false
		values[pid + "_priority"] = p["priority"]
		values[pid + "_reserve"] = false
		values[pid + "_workers"] = p["workers"]
	return values


## Choices must name exactly choice_ids(project_ids) with valid values.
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


## Structured plan (plan_schema()) of validated flat choices.
static func plan_from_choices(choices: Dictionary, project_ids: Array) -> Dictionary:
	var assignments := {}
	for job in JOB_IDS:
		assignments[job] = choices[ASSIGN_PREFIX + job]
	var commission := {}
	for field in COMMISSION_FIELDS:
		commission[field] = choices[COMMISSION_PREFIX + field]
	var projects := []
	for pid in project_ids:
		projects.append({
			"cancel": choices[pid + "_cancel"], "id": pid, "priority": choices[pid + "_priority"],
			"reserve": choices[pid + "_reserve"], "workers": choices[pid + "_workers"],
		})
	return {"assignments": assignments, "commission": commission, "projects": projects}


# --- Schemas ------------------------------------------------------------------

static func stocks_schema() -> Dictionary:
	return P3RulesScript.stocks_schema()


static func jobs_schema() -> Dictionary:
	return P3RulesScript.jobs_schema()


static func population_schema() -> Dictionary:
	return P3RulesScript.population_schema()


static func cost_schema() -> Dictionary:
	return P3RulesScript.stocks_schema()


static func buildings_schema() -> Dictionary:
	var schema := {}
	for kind in PROJECT_KIND_IDS:
		schema[kind] = "nat"
	return schema


static func kind_schema() -> Dictionary:
	return {
		"capacity_bonus": "nat", "job": "id", "max_workers": "nat", "unit_cost": cost_schema(),
		"upfront_cost": cost_schema(), "work_units": "nat",
	}


static func inputs_schema() -> Dictionary:
	var schema := P3RulesScript.inputs_schema()
	var kinds := {}
	for kind in PROJECT_KIND_IDS:
		kinds[kind] = kind_schema()
	schema["project_kinds"] = kinds
	return schema


## One open, committed project.
static func project_schema() -> Dictionary:
	return {"commissioned_month": "nat", "id": "id", "kind": "id", "priority": "id", "progress": "nat", "workers": "nat"}


static func projects_schema() -> Array:
	return [project_schema(), MAX_ACTIVE_PROJECTS]


## The committed values a month starts from (P4MonthState.to_opening()).
static func opening_schema() -> Dictionary:
	return {
		"assignments": jobs_schema(), "buildings": buildings_schema(), "hardship_streak": "nat",
		"housing_units": "nat", "month": "nat", "next_project_seq": "nat", "population": population_schema(),
		"projects": projects_schema(), "stocks": stocks_schema(),
	}


## Structured plan of one month (plan_from_choices()).
static func plan_schema() -> Dictionary:
	return {
		"assignments": jobs_schema(),
		"commission": {"kind": "id", "priority": "id", "reserve": "bool", "workers": "nat"},
		"projects": [{"cancel": "bool", "id": "id", "priority": "id", "reserve": "bool", "workers": "nat"}, MAX_ACTIVE_PROJECTS],
	}


static func materials_schema() -> Dictionary:
	var schema := {}
	for r in RESOURCE_IDS:
		schema[r] = {"available": "nat", "needed": "nat", "paid": "nat"}
	return schema


## Month result of one project (existing, cancelled or the commission).
static func project_result_schema() -> Dictionary:
	return {
		"blocked_by": "id_set", "commissioned_month": "nat", "id": "id", "kind": "id", "limited_by": "id_set",
		"materials": materials_schema(), "new": "bool", "priority": "id", "progress_after": "nat",
		"progress_before": "nat", "reserved": "bool", "status": "id", "upfront": materials_schema(),
		"work_done": "nat", "work_units": "nat", "work_wanted": "nat", "workers": "nat",
	}


## Month record of simulate(); ints in memory.
static func record_schema() -> Dictionary:
	var p3: Dictionary = P3RulesScript.record_schema()
	var ledger := {}
	for r in RESOURCE_IDS:
		ledger[r] = {
			"background_applied": "int", "background_flow": "int", "background_shortfall": "nat", "closing": "nat",
			"household_topup": "nat", "housing_paid": "nat", "opening": "nat", "production": "nat",
			"project_upfront_paid": "nat", "project_work_paid": "nat",
		}
	var jobs := jobs_schema()
	return {
		"action_points": {"per_month": "nat", "reserved": "nat", "spent": "nat", "unspent": "nat"},
		"allocation_order": "id_seq",
		"buildings_after": buildings_schema(),
		"capacity_next": jobs,
		"commission": project_result_schema(),
		"housing": p3["housing"],
		"ledger": ledger,
		"migration": p3["migration"],
		"needs": p3["needs"],
		"next_project_seq_after": "nat",
		"next_workforce": {
			"assigned_after": jobs, "assigned_before": jobs, "available": "nat", "idle": "nat",
			"project_reductions": [{"id": "id", "reduced": "nat", "workers_after": "nat", "workers_before": "nat"}, MAX_ACTIVE_PROJECTS],
			"reduced": jobs, "reduced_total": "nat", "released": "nat",
		},
		"opening": opening_schema(),
		"override_projects": "id_set",
		"plan": plan_schema(),
		"projects": [project_result_schema(), MAX_ACTIVE_PROJECTS],
		"projects_after": projects_schema(),
		"workforce": {
			"assigned": jobs, "assigned_total": "nat", "available": "nat", "capacity": jobs, "housing_workers": "nat",
			"idle": "nat", "output": jobs, "project_workers": "nat", "project_workers_unused": "nat",
			"project_workers_working": "nat",
		},
	}


## Resolver outcome; draws_used is always 0 (P4 uses no randomness).
static func outcome_schema() -> Dictionary:
	return {"draws_used": "nat", "from_month": "nat", "generation": "nat", "record": record_schema(), "to_month": "nat"}


# --- Validation ---------------------------------------------------------------

static func validate_inputs(inputs: Variant) -> Array[String]:
	var errors: Array[String] = []
	if typeof(WireScript.to_wire(inputs, inputs_schema(), "fixture_inputs", errors)) == TYPE_NIL:
		return errors
	var p3_inputs: Dictionary = (inputs as Dictionary).duplicate(true)
	p3_inputs.erase("project_kinds")
	errors.append_array(P3RulesScript.validate_inputs(p3_inputs))
	for kind in PROJECT_KIND_IDS:
		var spec: Dictionary = inputs["project_kinds"][kind]
		var path := "fixture_inputs.project_kinds.%s" % kind
		if not JOB_IDS.has(spec["job"]):
			errors.append("%s.job: unknown job" % path)
		for r in RESOURCE_IDS:
			if spec["upfront_cost"][r] > UPFRONT_COST_MAX:
				errors.append("%s.upfront_cost.%s: above %d" % [path, r, UPFRONT_COST_MAX])
			if spec["unit_cost"][r] > UNIT_COST_MAX:
				errors.append("%s.unit_cost.%s: above %d" % [path, r, UNIT_COST_MAX])
		if spec["work_units"] < 1 or spec["work_units"] > WORK_UNITS_MAX:
			errors.append("%s.work_units: must be 1..%d" % [path, WORK_UNITS_MAX])
		if spec["max_workers"] < 1 or spec["max_workers"] > PROJECT_WORKERS_MAX:
			errors.append("%s.max_workers: must be 1..%d" % [path, PROJECT_WORKERS_MAX])
		if spec["capacity_bonus"] > CAPACITY_BONUS_MAX:
			errors.append("%s.capacity_bonus: above %d" % [path, CAPACITY_BONUS_MAX])
	return errors


## Climate modifiers of one month. Empty = no change (historical P4). Otherwise
## exactly {food_output_pct (1..MODIFIER_PCT_MAX), heating_need_pct
## (0..MODIFIER_PCT_MAX)}:
##   food job output = floor(workers * output_per_worker * food_output_pct / 100)
##   heating need    = ceil(people * need_per_100_people.heating * heating_need_pct / 10000)
## Each is one rounding of the aggregate; 100/100 reproduces the defaults
## exactly. Other jobs, the food need and every other rule are unchanged.
## Since P8 the exact CRISIS_MODIFIER_KEYS set is also accepted (see
## _validate_crisis_modifiers) and since P9 the exact POLICY_MODIFIER_KEYS
## set (see _validate_policy_modifiers); no other key set is.
static func validate_modifiers(modifiers: Variant) -> Array[String]:
	var errors: Array[String] = []
	if typeof(modifiers) != TYPE_DICTIONARY:
		errors.append("modifiers: expected a dictionary")
		return errors
	var d: Dictionary = modifiers
	if d.is_empty():
		return errors
	if d.size() == CRISIS_MODIFIER_KEYS.size() and d.has_all(CRISIS_MODIFIER_KEYS):
		return _validate_crisis_modifiers(d)
	if d.size() == POLICY_MODIFIER_KEYS.size() and d.has_all(POLICY_MODIFIER_KEYS):
		return _validate_policy_modifiers(d)
	if d.size() == LEGACY_MODIFIER_KEYS.size() and d.has_all(LEGACY_MODIFIER_KEYS):
		return _validate_legacy_modifiers(d)
	if d.size() != MODIFIER_KEYS.size() or not d.has_all(MODIFIER_KEYS):
		errors.append("modifiers: expected exactly keys %s" % [MODIFIER_KEYS])
		return errors
	for key in MODIFIER_KEYS:
		var low := 1 if key == "food_output_pct" else 0
		if typeof(d[key]) != TYPE_INT or d[key] < low or d[key] > MODIFIER_PCT_MAX:
			errors.append("modifiers.%s: must be an integer %d..%d" % [key, low, MODIFIER_PCT_MAX])
	return errors


## P8 crisis modifiers (CRISIS_MODIFIER_KEYS), exact integers:
##   food_output_pct 1..MODIFIER_PCT_MAX and heating_need_pct 0..MODIFIER_PCT_MAX
##     as for the climate modifiers;
##   food_crisis_pct 1..100: food job output after the season (drought);
##   wood_output_pct 1..100: wood job output (storms);
##   absent_pct 0..100: adults absent this month (epidemic),
##     absent = ceil(adults * absent_pct / 100), split over every role by
##     absent_shares(). Absent adults keep their assignments; they do no work.
## 100, 100 and 0 are the climate-only month exactly.
static func _validate_crisis_modifiers(d: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	for key in CRISIS_MODIFIER_KEYS:
		var low := 0 if key in ["absent_pct", "heating_need_pct"] else 1
		var high := MODIFIER_PCT_MAX if key in ["food_output_pct", "heating_need_pct"] else 100
		if typeof(d[key]) != TYPE_INT or d[key] < low or d[key] > high:
			errors.append("modifiers.%s: must be an integer %d..%d" % [key, low, high])
	return errors


## P9 policy modifiers (POLICY_MODIFIER_KEYS), exact integers: the crisis
## keys as above, plus
##   coin_flow_delta -FLOW_LIMIT..FLOW_LIMIT: added to the coin background
##     flow (taxation; 0 = the fixture's flow);
##   topup_pct 1..MODIFIER_PCT_MAX: household food and heating need scaled
##     before the single ceiling (taxation):
##       food    = ceil(people * need.food * topup_pct / 10000)
##       heating = ceil(people * need.heating * heating_need_pct * topup_pct / 1000000)
##   ration_pct 0..100: food provision cap = floor(food need * ration_pct / 100);
##     the need, and so the unmet food, stay the true requirement (rationing);
##   immigration_pct 0..MODIFIER_PCT_MAX: monthly immigration limit =
##     floor(immigration_max_per_month * immigration_pct / 100) (immigration).
## 0, 100, 100 and 100 are the crisis month exactly.
static func _validate_policy_modifiers(d: Dictionary) -> Array[String]:
	var crisis := {}
	for key in CRISIS_MODIFIER_KEYS:
		crisis[key] = d[key]
	var errors := _validate_crisis_modifiers(crisis)
	var flow_limit: int = P3RulesScript.FLOW_LIMIT
	if typeof(d["coin_flow_delta"]) != TYPE_INT or d["coin_flow_delta"] < -flow_limit or d["coin_flow_delta"] > flow_limit:
		errors.append("modifiers.coin_flow_delta: must be an integer %d..%d" % [-flow_limit, flow_limit])
	for key in ["immigration_pct", "ration_pct", "topup_pct"]:
		var low := 1 if key == "topup_pct" else 0
		var high := 100 if key == "ration_pct" else MODIFIER_PCT_MAX
		if typeof(d[key]) != TYPE_INT or d[key] < low or d[key] > high:
			errors.append("modifiers.%s: must be an integer %d..%d" % [key, low, high])
	return errors


## P11 Legacy modifiers (LEGACY_MODIFIER_KEYS), exact integers: the policy
## keys as above, plus for food, stone and wood
##   <r>_bonus_bp 0..LEGACY_BONUS_BP_MAX: talent bonus on the month's job
##     output of r (after the season and the crises);
##   <r>_carry 0..LEGACY_UNIT - 1: the fraction of a bonus unit carried from
##     earlier months of the run.
static func _validate_legacy_modifiers(d: Dictionary) -> Array[String]:
	var policy := {}
	for key in POLICY_MODIFIER_KEYS:
		policy[key] = d[key]
	var errors := _validate_policy_modifiers(policy)
	for r in LEGACY_RESOURCES:
		var bp: Variant = d[r + "_bonus_bp"]
		var carry: Variant = d[r + "_carry"]
		if typeof(bp) != TYPE_INT or bp < 0 or bp > LEGACY_BONUS_BP_MAX:
			errors.append("modifiers.%s_bonus_bp: must be an integer 0..%d" % [r, LEGACY_BONUS_BP_MAX])
		if typeof(carry) != TYPE_INT or carry < 0 or carry >= LEGACY_UNIT:
			errors.append("modifiers.%s_carry: must be an integer 0..%d" % [r, LEGACY_UNIT - 1])
	return errors


## P11 Legacy production bonus of one resource in exact fixed point:
##   units = base * bonus_bp + carry   (1/LEGACY_UNIT of a resource unit)
##   bonus = floor(units / LEGACY_UNIT), carry_after = units mod LEGACY_UNIT
## base is the month's job output after the season and the crises (never the
## background flow or household use). Nothing is rounded away: the remainder
## is carried. Zero output mints nothing and keeps the carry. Returns
## [bonus, carry_after]; empty for out-of-range input or overflow.
@warning_ignore("integer_division")
static func legacy_bonus(base: int, bonus_bp: int, carry: int) -> PackedInt64Array:
	if base < 0 or bonus_bp < 0 or bonus_bp > LEGACY_BONUS_BP_MAX or carry < 0 or carry >= LEGACY_UNIT:
		return PackedInt64Array()
	if base == 0:
		return PackedInt64Array([0, carry])
	var scaled := checked_mul(base, bonus_bp)
	if scaled.is_empty() or scaled[0] > STOCK_MAX * LEGACY_UNIT:
		return PackedInt64Array()
	var units: int = scaled[0] + carry
	return PackedInt64Array([units / LEGACY_UNIT, units % LEGACY_UNIT])


## floor(value * pct / 100) for non-negative value and pct; empty on overflow.
@warning_ignore("integer_division")
static func _scaled_output(value: int, pct: int) -> PackedInt64Array:
	var product := checked_mul(value, pct)
	if product.is_empty():
		return product
	return PackedInt64Array([product[0] / 100])


## Output of one job's working staff (step 1 of simulate()): workers x output
## per worker; food scaled by the season (food_output_pct) and, with crisis
## modifiers, then by the drought (food_crisis_pct); wood scaled by the storms
## (wood_output_pct). Each scaling floors once. Empty on overflow.
static func job_output(job: String, workers: int, inputs: Dictionary, modifiers: Dictionary) -> PackedInt64Array:
	var resource: String = P3RulesScript.JOB_RESOURCES[job]
	var made := checked_mul(workers, inputs["job_output_per_worker"][job])
	if not made.is_empty() and not modifiers.is_empty() and resource == "food":
		made = _scaled_output(made[0], modifiers["food_output_pct"])
	if not made.is_empty() and modifiers.has("absent_pct"):
		if resource == "food":
			made = _scaled_output(made[0], modifiers["food_crisis_pct"])
		elif resource == "wood":
			made = _scaled_output(made[0], modifiers["wood_output_pct"])
	return made


## Adults absent in a month: ceil(adults * absent_pct / 100), at most adults.
static func absent_count(adults: int, absent_pct: int) -> int:
	return mini(adults, P3RulesScript.ceil_div(adults * absent_pct, 100))


## Splits absent adults (0..adults) over every role in proportion to its
## planned workers, by largest remainder (P3 apportion: equal remainders in
## role order). Stable role order: the food, stone and wood jobs, the
## committed projects in id order, the new commission (COMMISSION_STEP), then
## the adults assigned to nothing (IDLE_ROLE; they build homes). Each share is
## at most its role's count and the shares sum to absent, so working plus
## absent labor is exactly the adults. Assignments are never changed. {} when
## absent or the plan's total is out of range. plan: plan_schema().
static func absent_shares(opening: Dictionary, plan: Dictionary, absent: int) -> Dictionary:
	var counts := {}
	var roles := []
	var assigned := 0
	for job in JOB_IDS:
		counts[job] = plan["assignments"][job]
		roles.append(job)
		assigned += counts[job]
	for p in plan["projects"]:
		counts[p["id"]] = p["workers"]
		roles.append(p["id"])
		assigned += p["workers"]
	if plan["commission"]["kind"] != NO_KIND:
		counts[COMMISSION_STEP] = plan["commission"]["workers"]
		roles.append(COMMISSION_STEP)
		assigned += plan["commission"]["workers"]
	var idle: int = opening["population"][WORKING_GROUP] - assigned
	if idle < 0:
		return {}
	counts[IDLE_ROLE] = idle
	roles.append(IDLE_ROLE)
	return P3RulesScript.apportion(counts, roles, absent)


## Job capacity with the bonuses of completed buildings (inputs and
## buildings must be valid).
static func effective_capacity(inputs: Dictionary, buildings: Dictionary) -> Dictionary:
	var capacity := {}
	for job in JOB_IDS:
		capacity[job] = inputs["job_capacity"][job]
	for kind in PROJECT_KIND_IDS:
		var spec: Dictionary = inputs["project_kinds"][kind]
		capacity[spec["job"]] += buildings[kind] * spec["capacity_bonus"]
	return capacity


## Committed opening values (opening_schema()) against valid inputs: ranges,
## project ids/kinds/progress/staffing, commission bookkeeping (at most one
## project per sealed month, completed + open <= created) and the workforce.
static func validate_opening(opening: Variant, inputs: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	if typeof(WireScript.to_wire(opening, opening_schema(), "opening", errors)) == TYPE_NIL:
		return errors
	errors.append_array(P3RulesScript.validate_stocks(opening["stocks"]))
	errors.append_array(P3RulesScript.validate_housing_units(opening["housing_units"]))
	errors.append_array(P3RulesScript.validate_population(opening["population"]))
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
		built += opening["buildings"][kind]
	if not errors.is_empty():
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
		if p["progress"] >= spec["work_units"]:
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

	var capacity := effective_capacity(inputs, opening["buildings"])
	var total := 0
	for job in JOB_IDS:
		var count: int = opening["assignments"][job]
		if count > capacity[job]:
			errors.append("%s jobs: %d workers assigned but only %d places" % [JOB_LABELS[job], count, capacity[job]])
			return errors
		total += count
	for p in projects:
		total += p["workers"]
	var adults: int = opening["population"][WORKING_GROUP]
	if total > adults:
		errors.append("workers: %d assigned but only %d adults available" % [total, adults])
	return errors


## Reasons a new project of kind cannot be commissioned from these opening
## values (empty = eligible): the opening stock must already hold the whole
## upfront bundle; projected production does not count.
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
	var cost: Dictionary = inputs["project_kinds"][kind]["upfront_cost"]
	for r in RESOURCE_IDS:
		if opening["stocks"][r] < cost[r]:
			reasons.append("%s needs %d %s up front; only %d in store at the start of the month" % [label, cost[r], r, opening["stocks"][r]])
	return reasons


## Semantic check of a structured plan against valid opening values and
## inputs: same projects as committed, capacity and max workers, cancel
## consistency, commission eligibility and the shared workforce. Returns
## problems; empty when the plan may be forecast and sealed.
static func validate_plan(opening: Dictionary, inputs: Dictionary, plan: Variant) -> Array[String]:
	var errors: Array[String] = []
	if typeof(WireScript.to_wire(plan, plan_schema(), "plan", errors)) == TYPE_NIL:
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

	var capacity := effective_capacity(inputs, opening["buildings"])
	for job in JOB_IDS:
		var count: int = plan["assignments"][job]
		if count > capacity[job]:
			errors.append("%s jobs: %d workers assigned but only %d places" % [JOB_LABELS[job], count, capacity[job]])
	for i in planned.size():
		var p: Dictionary = planned[i]
		var label := project_label(committed[i]["kind"], p["id"])
		var spec: Dictionary = inputs["project_kinds"][committed[i]["kind"]]
		if not PRIORITIES.has(p["priority"]):
			errors.append("%s: unknown priority" % label)
		if p["workers"] > spec["max_workers"]:
			errors.append("%s: %d workers but at most %d can work on it" % [label, p["workers"], spec["max_workers"]])
		if p["cancel"] and (p["workers"] != 0 or p["reserve"]):
			errors.append("%s: a cancelled project keeps no workers and no override" % label)
	var commission: Dictionary = plan["commission"]
	var kind: String = commission["kind"]
	if not PRIORITIES.has(commission["priority"]):
		errors.append("new project: unknown priority")
	if kind == NO_KIND:
		if commission["workers"] != 0 or commission["reserve"]:
			errors.append("new project: none is chosen, so it can have no workers and no override")
	elif not PROJECT_KIND_IDS.has(kind):
		errors.append("new project: unknown project kind '%s'" % kind)
	else:
		var max_workers: int = inputs["project_kinds"][kind]["max_workers"]
		if commission["workers"] > max_workers:
			errors.append("New %s: %d workers but at most %d can work on it" % [KIND_LABELS[kind], commission["workers"], max_workers])
		errors.append_array(commission_blockers(opening, inputs, kind))
	if not errors.is_empty():
		return errors

	var total := 0
	for job in JOB_IDS:
		total += plan["assignments"][job]
	for p in planned:
		total += p["workers"]
	total += commission["workers"]
	var adults: int = opening["population"][WORKING_GROUP]
	if total > adults:
		errors.append("workers: %d assigned but only %d adults available" % [total, adults])
	return errors


# --- Simulation ---------------------------------------------------------------

## Stable step order (see header): override projects by priority, needs,
## high projects, housing, normal projects, low projects; within a rank by
## commission month then project number. The commission step is
## COMMISSION_STEP. plan must be valid for opening.
static func allocation_order(opening: Dictionary, plan: Dictionary) -> Array:
	var entries := []
	var planned: Array = plan["projects"]
	for i in planned.size():
		var p: Dictionary = planned[i]
		if p["cancel"]:
			continue
		entries.append([opening["projects"][i]["commissioned_month"], project_seq(p["id"]), p["id"], p["priority"], p["reserve"]])
	var commission: Dictionary = plan["commission"]
	if commission["kind"] != NO_KIND:
		entries.append([opening["month"], opening["next_project_seq"], COMMISSION_STEP, commission["priority"], commission["reserve"]])
	entries.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	var order := []
	for priority in PRIORITIES:
		for e in entries:
			if e[4] and e[3] == priority:
				order.append(e[2])
	for need in NEED_IDS:
		order.append(NEED_STEP_PREFIX + need)
	for priority in PRIORITIES:
		if priority == "normal":
			order.append(HOUSING_STEP)
		for e in entries:
			if not e[4] and e[3] == priority:
				order.append(e[2])
	return order


## The single monthly simulation (see header). Returns the month record
## (record_schema(); ints in memory) or {} after appending to errors when an
## input is invalid, the plan breaks a limit or a value would leave its range.
## Inputs are not mutated. modifiers: validate_modifiers(); empty = P4.
static func simulate(opening: Dictionary, inputs: Dictionary, plan: Dictionary, errors: Array[String], modifiers: Dictionary = {}) -> Dictionary:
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
	var capacity := effective_capacity(inputs, o["buildings"])
	var commission: Dictionary = pl["commission"]
	var commissioning: bool = commission["kind"] != NO_KIND
	# P8 epidemic: absent adults per role; all zero without crisis modifiers.
	var crisis: bool = modifiers.has("absent_pct")
	# P9 governing policies; without policy modifiers every step below is P8's.
	var policy: bool = modifiers.has("ration_pct")
	var absent := absent_shares(o, pl, absent_count(adults, modifiers["absent_pct"]) if crisis else 0)
	if absent.is_empty():
		errors.append("simulation: absent workers out of range")
		return {}

	# 1. Workforce and staffed production (opening capacity).
	var assigned := {}
	var output := {}
	var production := {}
	var assigned_total := 0
	for r in RESOURCE_IDS:
		production[r] = 0
	for job in JOB_IDS:
		var count: int = pl["assignments"][job]
		var made := job_output(job, count - absent[job], inputs, modifiers)
		if made.is_empty():
			errors.append("simulation: %s output out of range" % job)
			return {}
		assigned[job] = count
		output[job] = made[0]
		production[P3RulesScript.JOB_RESOURCES[job]] += made[0]
		assigned_total += count
	# P11 Legacy talents: the exact bonus on the month's job output with the
	# carried fraction (legacy_bonus); without legacy modifiers nothing changes.
	# Job output stays the base; the ledger's production includes the bonus.
	if modifiers.has("food_carry"):
		for r in LEGACY_RESOURCES:
			var bonus := legacy_bonus(production[r], modifiers[r + "_bonus_bp"], modifiers[r + "_carry"])
			if bonus.is_empty():
				errors.append("simulation: %s talent bonus out of range" % r)
				return {}
			production[r] += bonus[0]
	var project_workers := 0
	for p in pl["projects"]:
		project_workers += p["workers"]
	if commissioning:
		project_workers += commission["workers"]
	# Absent adults assigned to nothing cannot build homes either.
	var idle_before_housing: int = adults - assigned_total - project_workers - absent[IDLE_ROLE]

	# 2. Ledger opening, background flow and production.
	var ledger := {}
	var available := {}
	for r in RESOURCE_IDS:
		var opening_stock: int = o["stocks"][r]
		var flow: int = inputs["background_flow"][r]
		if policy and r == "coin":
			flow += modifiers["coin_flow_delta"]
		var made: int = production[r]
		var gross := opening_stock + flow + made
		if gross > STOCK_MAX:
			errors.append("simulation: %s would exceed the stock limit %d (opening %d, background %d, production %d)" % [r, STOCK_MAX, opening_stock, flow, made])
			return {}
		var applied: int = flow if gross >= 0 else -(opening_stock + made)
		ledger[r] = {
			"background_applied": applied, "background_flow": flow,
			"background_shortfall": 0 if gross >= 0 else -gross, "closing": 0,
			"household_topup": 0, "housing_paid": 0, "opening": opening_stock, "production": made,
			"project_upfront_paid": 0, "project_work_paid": 0,
		}
		available[r] = opening_stock + made + applied
	# What default protection would have had: overrides do not debit it.
	var unreserved := available.duplicate()

	# 3-5. Projects, needs and housing in the allocation order.
	var total_before := P3RulesScript.population_total(population)
	var order := allocation_order(o, pl)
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
			housing = P3RulesScript._allocate_housing(available, ledger, o["housing_units"], total_before, idle_before_housing, inputs, errors)
			if housing.is_empty():
				return {}
		elif step_id.begins_with(NEED_STEP_PREFIX):
			var need := step_id.substr(NEED_STEP_PREFIX.length())
			var r: String = NEED_RESOURCES[need]
			var demand := checked_mul(total_before, inputs["need_per_100_people"][need])
			if demand.is_empty():
				errors.append("simulation: %s need out of range" % need)
				return {}
			var required := P3RulesScript.ceil_div(demand[0], 100)
			if not modifiers.is_empty() and need == "heating":
				var heat := checked_mul(demand[0], modifiers["heating_need_pct"])
				if heat.is_empty():
					errors.append("simulation: heating need out of range")
					return {}
				required = P3RulesScript.ceil_div(heat[0], 10000)
				if policy:
					heat = checked_mul(heat[0], modifiers["topup_pct"])
					if heat.is_empty():
						errors.append("simulation: heating need out of range")
						return {}
					required = P3RulesScript.ceil_div(heat[0], 1000000)
			elif policy:
				var food := checked_mul(demand[0], modifiers["topup_pct"])
				if food.is_empty():
					errors.append("simulation: food need out of range")
					return {}
				required = P3RulesScript.ceil_div(food[0], 10000)
			# Rationing caps only what the stockpile provides; required stays the true need.
			var cap := required
			if policy and need == "food":
				cap = _scaled_output(required, modifiers["ration_pct"])[0]
			var supplied: int = mini(cap, available[r])
			var by_default: int = mini(cap, unreserved[r])
			available[r] -= supplied
			unreserved[r] -= by_default
			ledger[r]["household_topup"] += supplied
			needs[need] = {
				"diverted_by_override": by_default - supplied, "required": required, "resource": r,
				"supplied": supplied, "unmet": required - supplied,
			}
		elif step_id == COMMISSION_STEP:
			commission_result = _commission_step(o, commission, kinds[commission["kind"]], available, ledger, errors,
				commission["workers"] - absent[COMMISSION_STEP])
			if commission_result.is_empty():
				return {}
		else:
			var result := _project_step(committed_by_id[step_id], planned_by_id[step_id], kinds[committed_by_id[step_id]["kind"]], available, ledger, errors,
				planned_by_id[step_id]["workers"] - absent[step_id])
			if result.is_empty():
				return {}
			results[step_id] = result
	if commission_result.is_empty():
		commission_result = _no_commission(month, commission)
	var project_results := []
	for p in o["projects"]:
		var pid: String = p["id"]
		if planned_by_id[pid]["cancel"]:
			project_results.append(_cancelled_result(p, planned_by_id[pid], kinds[p["kind"]]))
		else:
			project_results.append(results[pid])

	for r in RESOURCE_IDS:
		var entry: Dictionary = ledger[r]
		entry["closing"] = available[r]
		var identity: int = entry["opening"] + entry["background_applied"] + entry["production"] - entry["household_topup"] \
			- entry["project_upfront_paid"] - entry["project_work_paid"] - entry["housing_paid"]
		if identity != entry["closing"] or entry["closing"] < 0 or entry["closing"] > STOCK_MAX:
			errors.append("simulation: ledger identity violated for %s" % r)
			return {}

	var working := 0
	for res in project_results:
		working += res["work_done"]
	working += commission_result["work_done"]
	var housing_workers: int = housing["workers_used"]
	var idle := adults - assigned_total - project_workers - housing_workers
	if idle < 0 or working > project_workers or assigned_total + project_workers + housing_workers + idle != adults:
		errors.append("simulation: labor conservation violated")
		return {}
	var workforce := {
		"assigned": assigned, "assigned_total": assigned_total, "available": adults, "capacity": capacity.duplicate(),
		"housing_workers": housing_workers, "idle": idle, "output": output, "project_workers": project_workers,
		"project_workers_unused": project_workers - working, "project_workers_working": working,
	}

	# 6. Migration after the month's resources and housing (P3 model); P9
	#    immigration policy scales only the monthly immigration limit.
	var migration_inputs := inputs
	if policy:
		migration_inputs = inputs.duplicate()
		migration_inputs["immigration_max_per_month"] = _scaled_output(inputs["immigration_max_per_month"], modifiers["immigration_pct"])[0]
	var migration := P3RulesScript._migrate(population, total_before, o["hardship_streak"], housing["units_after"], needs, migration_inputs, errors)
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
			released += res["workers"]
			continue
		continuing.append(_carried(res))
	var next_seq_after: int = o["next_project_seq"]
	var spent := 0
	if commission_result["status"] == STATUS_BLOCKED:
		released += commission_result["workers"]
	elif commission_result["status"] != STATUS_NONE:
		spent = 1
		next_seq_after += 1
		if commission_result["status"] == STATUS_COMPLETED:
			buildings_after[commission_result["kind"]] += 1
			released += commission_result["workers"]
		else:
			continuing.append(_carried(commission_result))

	# 8. Next-month workforce: idle first, then largest remainder over job
	#    slots then continuing projects (ascending id).
	var adults_after: int = migration["population_after"][WORKING_GROUP]
	var counts := {}
	var slots := []
	var kept_before := 0
	for job in JOB_IDS:
		counts[job] = assigned[job]
		slots.append(job)
		kept_before += assigned[job]
	for p in continuing:
		counts[p["id"]] = p["workers"]
		slots.append(p["id"])
		kept_before += p["workers"]
	var cut := {}
	if kept_before > adults_after:
		cut = P3RulesScript.apportion(counts, slots, kept_before - adults_after)
		if cut.is_empty():
			errors.append("simulation: workforce reduction out of range")
			return {}
	else:
		for slot in slots:
			cut[slot] = 0
	var assigned_after := {}
	var reduced := {}
	var kept_after := 0
	for job in JOB_IDS:
		reduced[job] = cut[job]
		assigned_after[job] = assigned[job] - cut[job]
		kept_after += assigned_after[job]
	var reductions := []
	for p in continuing:
		var before: int = p["workers"]
		p["workers"] = before - cut[p["id"]]
		kept_after += p["workers"]
		reductions.append({"id": p["id"], "reduced": cut[p["id"]], "workers_after": p["workers"], "workers_before": before})
	var next_workforce := {
		"assigned_after": assigned_after, "assigned_before": assigned.duplicate(), "available": adults_after,
		"idle": adults_after - kept_after, "project_reductions": reductions, "reduced": reduced,
		"reduced_total": kept_before - kept_after, "released": released,
	}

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
		"capacity_next": effective_capacity(inputs, buildings_after),
		"commission": commission_result,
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
		"workforce": workforce,
	}


## Whole funded work units of one project this month; debits available and
## ledger. {} after appending to errors on overflow.
@warning_ignore("integer_division")
static func _work(spec: Dictionary, workers: int, progress_before: int, available: Dictionary, ledger: Dictionary, errors: Array[String]) -> Dictionary:
	var wanted: int = mini(workers, spec["work_units"] - progress_before)
	var funded := wanted
	var limited := []
	var unit: Dictionary = spec["unit_cost"]
	for r in RESOURCE_IDS:
		var cost: int = unit[r]
		if cost > 0 and available[r] / cost < wanted:
			limited.append(r)
			funded = mini(funded, available[r] / cost)
	var materials := {}
	for r in RESOURCE_IDS:
		var needed := checked_mul(wanted, unit[r])
		var paid := checked_mul(funded, unit[r])
		if needed.is_empty() or paid.is_empty() or paid[0] > available[r]:
			errors.append("simulation: project work cost of %s out of range" % r)
			return {}
		materials[r] = {"available": available[r], "needed": needed[0], "paid": paid[0]}
	for r in RESOURCE_IDS:
		available[r] -= materials[r]["paid"]
		ledger[r]["project_work_paid"] += materials[r]["paid"]
	return {"limited_by": limited, "materials": materials, "progress_after": progress_before + funded, "work_done": funded, "work_wanted": wanted}


static func _work_status(workers: int, work_done: int, progress_after: int, work_units: int) -> String:
	if progress_after >= work_units:
		return STATUS_COMPLETED
	if workers == 0:
		return STATUS_PAUSED
	if work_done == 0:
		return STATUS_STALLED
	return STATUS_PROGRESSED


static func _zero_materials() -> Dictionary:
	var materials := {}
	for r in RESOURCE_IDS:
		materials[r] = {"available": 0, "needed": 0, "paid": 0}
	return materials


## working: the planned workers less the absent ones (all of them without an
## epidemic); the planned workers stay assigned and are reported.
static func _project_step(committed: Dictionary, planned: Dictionary, spec: Dictionary, available: Dictionary, ledger: Dictionary, errors: Array[String],
		working: int) -> Dictionary:
	var work := _work(spec, working, committed["progress"], available, ledger, errors)
	if work.is_empty():
		return {}
	return {
		"blocked_by": [], "commissioned_month": committed["commissioned_month"], "id": committed["id"], "kind": committed["kind"],
		"limited_by": work["limited_by"], "materials": work["materials"], "new": false, "priority": planned["priority"],
		"progress_after": work["progress_after"], "progress_before": committed["progress"], "reserved": planned["reserve"],
		"status": _work_status(planned["workers"], work["work_done"], work["progress_after"], spec["work_units"]),
		"upfront": _zero_materials(), "work_done": work["work_done"], "work_units": spec["work_units"],
		"work_wanted": work["work_wanted"], "workers": planned["workers"],
	}


## The new commission at its step: the whole upfront bundle or nothing, then
## its work in the same step.
static func _commission_step(opening: Dictionary, commission: Dictionary, spec: Dictionary, available: Dictionary, ledger: Dictionary, errors: Array[String],
		working: int) -> Dictionary:
	var result := {
		"blocked_by": [], "commissioned_month": opening["month"], "id": project_id(opening["next_project_seq"]),
		"kind": commission["kind"], "limited_by": [], "materials": _zero_materials(), "new": true,
		"priority": commission["priority"], "progress_after": 0, "progress_before": 0, "reserved": commission["reserve"],
		"status": STATUS_BLOCKED, "upfront": {}, "work_done": 0, "work_units": spec["work_units"], "work_wanted": 0,
		"workers": commission["workers"],
	}
	var cost: Dictionary = spec["upfront_cost"]
	var blocked := []
	for r in RESOURCE_IDS:
		if available[r] < cost[r]:
			blocked.append(r)
	for r in RESOURCE_IDS:
		result["upfront"][r] = {"available": available[r], "needed": cost[r], "paid": 0 if not blocked.is_empty() else cost[r]}
	if not blocked.is_empty():
		result["blocked_by"] = blocked
		return result
	for r in RESOURCE_IDS:
		available[r] -= cost[r]
		ledger[r]["project_upfront_paid"] += cost[r]
	var work := _work(spec, working, 0, available, ledger, errors)
	if work.is_empty():
		return {}
	result["limited_by"] = work["limited_by"]
	result["materials"] = work["materials"]
	result["progress_after"] = work["progress_after"]
	result["work_done"] = work["work_done"]
	result["work_wanted"] = work["work_wanted"]
	result["status"] = _work_status(commission["workers"], work["work_done"], work["progress_after"], spec["work_units"])
	return result


static func _no_commission(month: int, commission: Dictionary) -> Dictionary:
	return {
		"blocked_by": [], "commissioned_month": month, "id": NO_KIND, "kind": NO_KIND, "limited_by": [],
		"materials": _zero_materials(), "new": false, "priority": commission["priority"], "progress_after": 0,
		"progress_before": 0, "reserved": false, "status": STATUS_NONE, "upfront": _zero_materials(), "work_done": 0,
		"work_units": 0, "work_wanted": 0, "workers": 0,
	}


static func _cancelled_result(committed: Dictionary, planned: Dictionary, spec: Dictionary) -> Dictionary:
	return {
		"blocked_by": [], "commissioned_month": committed["commissioned_month"], "id": committed["id"], "kind": committed["kind"],
		"limited_by": [], "materials": _zero_materials(), "new": false, "priority": planned["priority"], "progress_after": 0,
		"progress_before": committed["progress"], "reserved": false, "status": STATUS_CANCELLED, "upfront": _zero_materials(),
		"work_done": 0, "work_units": spec["work_units"], "work_wanted": 0, "workers": 0,
	}


## Project carried into the next baseline (workers before any reduction).
static func _carried(result: Dictionary) -> Dictionary:
	return {
		"commissioned_month": result["commissioned_month"], "id": result["id"], "kind": result["kind"],
		"priority": result["priority"], "progress": result["progress_after"], "workers": result["workers"],
	}


## Canonical text of a month record (for exact comparisons); "" if the record
## does not match record_schema().
static func record_text(record: Dictionary) -> String:
	return WireScript.canonical_text(record, record_schema())


## Checks a decoded outcome against the state it produced: the record is
## recomputed from its own opening values and plan with the state's fixture
## inputs and must match exactly, and its closing values must be the state's.
## Returns problems; empty when consistent. modifiers are the exact climate
## modifiers the month was resolved with (empty for P4).
static func check_outcome(outcome: Dictionary, state: Variant, modifiers: Dictionary = {}) -> Array[String]:
	var errors: Array[String] = []
	if outcome["to_month"] != state.month or outcome["from_month"] != state.month - 1 or outcome["generation"] != state.generation:
		errors.append("outcome: month/generation do not match saved state")
		return errors
	if outcome["draws_used"] != 0:
		errors.append("outcome: P4 months draw no random numbers")
		return errors
	var record: Dictionary = outcome["record"]
	if record["opening"]["month"] != state.month - 1:
		errors.append("outcome: opening month does not match")
		return errors
	var recomputed := simulate(record["opening"], state.fixture_inputs, record["plan"], errors, modifiers)
	if recomputed.is_empty():
		return errors
	if record_text(recomputed) != record_text(record):
		errors.append("outcome: record does not match the P4 rules")
		return errors
	for r in RESOURCE_IDS:
		if record["ledger"][r]["closing"] != state.stocks[r]:
			errors.append("outcome: closing %s does not match saved stock" % r)
			return errors
	var same := func(a: Variant, b: Variant) -> bool: return JSON.stringify(a, "", true) == JSON.stringify(b, "", true)
	if record["housing"]["units_after"] != state.housing_units:
		errors.append("outcome: housing units do not match saved state")
	elif not same.call(record["migration"]["population_after"], state.population):
		errors.append("outcome: population does not match saved state")
	elif not same.call(record["next_workforce"]["assigned_after"], state.assignments):
		errors.append("outcome: assignments do not match saved state")
	elif record["migration"]["hardship_streak_after"] != state.hardship_streak:
		errors.append("outcome: hardship streak does not match saved state")
	elif WireScript.canonical_text(record["projects_after"], projects_schema()) != WireScript.canonical_text(state.projects, projects_schema()):
		errors.append("outcome: projects do not match saved state")
	elif not same.call(record["buildings_after"], state.buildings):
		errors.append("outcome: buildings do not match saved state")
	elif record["next_project_seq_after"] != state.next_project_seq:
		errors.append("outcome: next project number does not match saved state")
	return errors


# --- Views --------------------------------------------------------------------

## Totals of a cost bundle times n ({resource: n * cost}); n and costs are
## bounded so the products are exact.
static func scaled(cost: Dictionary, n: int) -> Dictionary:
	var out := {}
	for r in RESOURCE_IDS:
		out[r] = cost[r] * n
	return out


## Catalogue entry of one kind for views (costs, work, staffing, bonus).
static func kind_view(inputs: Dictionary, kind: String) -> Dictionary:
	var spec: Dictionary = inputs["project_kinds"][kind]
	var total := {}
	for r in RESOURCE_IDS:
		total[r] = spec["upfront_cost"][r] + spec["unit_cost"][r] * spec["work_units"]
	return {
		"kind": kind, "label": KIND_LABELS[kind], "job": spec["job"], "upfront_cost": (spec["upfront_cost"] as Dictionary).duplicate(),
		"unit_cost": (spec["unit_cost"] as Dictionary).duplicate(), "work_units": spec["work_units"],
		"max_workers": spec["max_workers"], "capacity_bonus": spec["capacity_bonus"], "total_cost": total,
	}


## Compact view of one project month result (existing, cancelled or the
## commission): status, work, upfront and work materials, materials paid this
## month, spent to date and still needed to finish.
static func project_view(result: Dictionary, inputs: Dictionary) -> Dictionary:
	if result["status"] == STATUS_NONE:
		return {}
	var spec: Dictionary = inputs["project_kinds"][result["kind"]]
	var status: String = result["status"]
	var funded: bool = status != STATUS_BLOCKED
	var remaining_units: int = 0
	if status != STATUS_CANCELLED and status != STATUS_COMPLETED:
		remaining_units = result["work_units"] - result["progress_after"]
	var paid := {}
	var spent := {}
	var remaining := {}
	var upfront := {}
	var work := {}
	for r in RESOURCE_IDS:
		upfront[r] = (result["upfront"][r] as Dictionary).duplicate()
		work[r] = (result["materials"][r] as Dictionary).duplicate()
		paid[r] = result["upfront"][r]["paid"] + result["materials"][r]["paid"]
		var unit: int = spec["unit_cost"][r]
		var progress: int = result["progress_before"] if status == STATUS_CANCELLED else result["progress_after"]
		spent[r] = spec["upfront_cost"][r] + unit * progress if funded else 0
		remaining[r] = unit * remaining_units if funded else spec["upfront_cost"][r] + unit * spec["work_units"]
	return {
		"id": result["id"], "label": _result_label(result), "kind": result["kind"], "job": spec["job"],
		"status": status, "new": result["new"], "priority": result["priority"], "reserved": result["reserved"],
		"commissioned_month": result["commissioned_month"], "workers": result["workers"],
		"workers_unused": result["workers"] - result["work_done"], "progress_before": result["progress_before"],
		"progress_after": result["progress_after"], "work_units": result["work_units"], "remaining_units": remaining_units,
		"work_wanted": result["work_wanted"], "work_done": result["work_done"], "upfront": upfront, "work_materials": work,
		"paid_this_month": paid, "spent_to_date": spent, "remaining_materials": remaining,
		"limited_by": (result["limited_by"] as Array).duplicate(), "blocked_by": (result["blocked_by"] as Array).duplicate(),
		"capacity_bonus": {"job": spec["job"], "places": spec["capacity_bonus"]},
	}


## Compact view model of one month record for the UI stage (forecast or last
## sealed month). Plain ints/strings/bools; the full record stays the debug
## trace. inputs are the run's fixture inputs.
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
			"opening": e["opening"], "closing": e["closing"], "expected_change": e["closing"] - e["opening"],
			"background": e["background_applied"], "production": e["production"], "household_topup": e["household_topup"],
			"project_upfront": e["project_upfront_paid"], "project_work": e["project_work_paid"],
			"projects": e["project_upfront_paid"] + e["project_work_paid"], "housing": e["housing_paid"],
			"shortfall": e["background_shortfall"],
		}
	var needs := {}
	for need in NEED_IDS:
		var n: Dictionary = record["needs"][need]
		needs[need] = {"resource": n["resource"], "required": n["required"], "supplied": n["supplied"], "unmet": n["unmet"], "diverted_by_override": n["diverted_by_override"]}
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
	return {
		"population": population,
		"workforce": {
			"available": workforce["available"], "capacity": workforce["capacity"].duplicate(),
			"assigned": workforce["assigned"].duplicate(), "assigned_total": workforce["assigned_total"],
			"project_workers": workforce["project_workers"], "project_workers_working": workforce["project_workers_working"],
			"project_workers_unused": workforce["project_workers_unused"], "housing_workers": workforce["housing_workers"],
			"idle": workforce["idle"], "output": workforce["output"].duplicate(),
		},
		"stocks": stocks,
		"needs": needs,
		"housing": {
			"units": housing["units_before"], "units_after": housing["units_after"], "built": housing["built"],
			"desired": housing["desired"], "residents_per_unit": housing["residents_per_unit"],
			"supported_population": migration["supported_population"], "occupancy": migration["total_before"],
			"spare": migration["spare_capacity"], "overcrowded_by": migration["overcrowded_by"], "pressure": pressure,
		},
		"migration": {
			"immigrants": migration["immigrants"], "emigrants": migration["emigrants"], "hardship": migration["hardship"],
			"hardship_months": migration["hardship_streak_after"], "emigration_after_months": migration["emigration_after_months"],
			"population_next": population_next,
		},
		"next_month": {
			"workforce": next_workforce["available"], "assigned": next_workforce["assigned_after"].duplicate(),
			"project_workers": project_workers_next, "idle": next_workforce["idle"],
			"reduced": next_workforce["reduced"].duplicate(), "reduced_total": next_workforce["reduced_total"],
			"released": next_workforce["released"], "capacity": (record["capacity_next"] as Dictionary).duplicate(),
			"buildings": (record["buildings_after"] as Dictionary).duplicate(),
		},
		"action_points": (record["action_points"] as Dictionary).duplicate(),
		"projects": projects,
		"commission": project_view(record["commission"], inputs),
		"buildings": {"now": (record["opening"]["buildings"] as Dictionary).duplicate(), "next": (record["buildings_after"] as Dictionary).duplicate()},
		"capacity": {"now": workforce["capacity"].duplicate(), "next": (record["capacity_next"] as Dictionary).duplicate()},
		"overrides": (record["override_projects"] as Array).duplicate(),
		"warnings": describe_warnings(record),
		"events": describe_events(record, inputs),
	}


static func _amounts(bundle: Dictionary, field: String, resources: Array) -> String:
	var parts := PackedStringArray()
	for r in resources:
		parts.append("%d %s" % [bundle[r][field], r])
	return ", ".join(parts)


static func _result_label(result: Dictionary) -> String:
	if result["new"] and result["status"] == STATUS_BLOCKED:
		return "New " + KIND_LABELS[result["kind"]]
	return project_label(result["kind"], result["id"])


## Plain-language warnings for a month record, in a stable order; empty when
## nothing needs attention. Quantities only (no morale or politics).
static func describe_warnings(record: Dictionary) -> Array[String]:
	var lines: Array[String] = []
	for need in NEED_IDS:
		var n: Dictionary = record["needs"][need]
		if n["unmet"] > 0:
			var line := "%s: households are short %d of %d %s this month." % [NEED_LABELS[need], n["unmet"], n["required"], n["resource"]]
			if n["diverted_by_override"] > 0:
				line += " %d of it goes to projects put ahead of households this month." % n["diverted_by_override"]
			lines.append(line)
	for r in RESOURCE_IDS:
		var shortfall: int = record["ledger"][r]["background_shortfall"]
		if shortfall > 0:
			lines.append("%s: everyday use is %d more than the store holds; the store runs empty." % [RESOURCE_LABELS[r], shortfall])
	var commission: Dictionary = record["commission"]
	if commission["status"] == STATUS_BLOCKED:
		lines.append("%s cannot start this month: it needs %s up front but only %s are left at its turn. Nothing is charged and the action point is kept." % [
			_result_label(commission), _amounts(commission["upfront"], "needed", commission["blocked_by"]),
			_amounts(commission["upfront"], "available", commission["blocked_by"])])
		if commission["workers"] > 0:
			lines.append("%s: its %d planned workers stay unused this month." % [_result_label(commission), commission["workers"]])
	var all_results: Array = (record["projects"] as Array).duplicate()
	if commission["status"] != STATUS_NONE and commission["status"] != STATUS_BLOCKED:
		all_results.append(commission)
	for res in all_results:
		var limited: Array = res["limited_by"]
		if res["status"] == STATUS_STALLED and limited.is_empty():
			# Only with crisis modifiers: every planned worker is absent this month.
			lines.append("%s: no work this month; all %d of its workers are sick." % [_result_label(res), res["workers"]])
		elif res["status"] == STATUS_STALLED:
			lines.append("%s: %d workers wait; not enough %s for any work this month." % [_result_label(res), res["workers"], " or ".join(PackedStringArray(limited))])
		elif not limited.is_empty() and res["work_done"] < res["work_wanted"]:
			lines.append("%s: only %d of %d work units can be paid for; not enough %s." % [_result_label(res), res["work_done"], res["work_wanted"], " or ".join(PackedStringArray(limited))])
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
		var kinds_by_id := {}
		for p in record["projects_after"]:
			kinds_by_id[p["id"]] = p["kind"]
		for entry in next_workforce["project_reductions"]:
			if entry["reduced"] > 0:
				parts.append("%s %d" % [project_label(kinds_by_id[entry["id"]], entry["id"]), entry["reduced"]])
		lines.append("Workers: %d fewer assigned workers next month (%s) because fewer adults remain." % [next_workforce["reduced_total"], ", ".join(parts)])
	return lines


## Plain-language project events of a month record (start, pause,
## completion, cancellation), in project order. inputs are the run's fixture
## inputs (for the completion bonus).
static func describe_events(record: Dictionary, inputs: Dictionary) -> Array[String]:
	var lines: Array[String] = []
	var all_results: Array = (record["projects"] as Array).duplicate()
	var commission: Dictionary = record["commission"]
	if commission["status"] != STATUS_NONE and commission["status"] != STATUS_BLOCKED:
		var paid := []
		for r in RESOURCE_IDS:
			if commission["upfront"][r]["paid"] > 0:
				paid.append(r)
		lines.append("%s starts this month; %s paid up front (one action point)." % [_result_label(commission), _amounts(commission["upfront"], "paid", paid) if not paid.is_empty() else "nothing"])
		all_results.append(commission)
	for res in all_results:
		match res["status"]:
			STATUS_COMPLETED:
				var spec: Dictionary = inputs["project_kinds"][res["kind"]]
				lines.append("%s is finished: %d more %s job places from next month." % [_result_label(res), spec["capacity_bonus"], JOB_LABELS[spec["job"]].to_lower()])
			STATUS_CANCELLED:
				lines.append("%s is cancelled: %d of %d work units are discarded; materials already spent are not returned." % [_result_label(res), res["progress_before"], res["work_units"]])
			STATUS_PAUSED:
				lines.append("%s is paused (no workers); its progress %d of %d is kept." % [_result_label(res), res["progress_after"], res["work_units"]])
	return lines


## a + b, or an empty array when the sum leaves int64.
static func checked_add(a: int, b: int) -> PackedInt64Array:
	return P3RulesScript.checked_add(a, b)


## a * b for non-negative a and b, or an empty array on int64 overflow.
static func checked_mul(a: int, b: int) -> PackedInt64Array:
	return P3RulesScript.checked_mul(a, b)
