class_name P12Score
extends RefCounted
## P12 score (owner-approved P12 packet): development milestones and
## diminishing survival rewards replace P10's monthly linear score for P12
## runs only (P10 and P11 runs keep p10_score_v1). Pure and deterministic.
##
## Only a survived Seal can score. An overthrown month scores 0, claims
## nothing and does not count as survived; earlier points are kept.
## A month is fully supplied (p12_score_v2) when its food and heating needs
## are fully met and its homes hold the opening population (no
## overcrowding). Hardship months still count as survived (`survived`) but
## never score; points already earned are never taken back.
##   Survival  the n-th fully supplied survived month, n = 12y, pays
##             YEAR_POINTS[y - 1] (years 1..12 only, then nothing): 100, 90,
##             80, 70, 60, 50, 40, 30, 25, 20, 15, 10 = 590 at most. The
##             supplied months need not be consecutive (`supplied` counts
##             them). Idling forever cannot farm points past year 12.
##   Milestones one-time, each claimed at most once per run (claimed ids are
##             saved, so losing and regaining a level, cycling workers or
##             cancelling projects never pays again):
##     population  sustained residents = the lowest opening population of
##                 the last SUSTAIN (3) survived months; every threshold of
##                 POPULATION_MILESTONES at or below it is claimed;
##     production  sustained staffed production = the lowest number of job
##                 workers who actually worked (healthy staff plus cover,
##                 never nominal empty places or sick workers) over the last
##                 3 survived months; thresholds of WORK_MILESTONES.
##   The window is of survived months; it holds the last two values. A
##   hardship month enters both windows as 0, so a milestone needs three
##   consecutive fully supplied months.
## Maximum per run: 590 + 750 + 540 = 1,880 points. Legacy Points stay the
## P11 award, floor(final score / 100), so a run earns at most 18 LP.
## Provisional pacing target (docs/P12_BALANCE.md): a good first run of 4-6
## years about 5-9 LP.
const Wire := preload("res://domain/p4_wire.gd")
const P3 := preload("res://domain/p3_rules.gd")
const P10 := preload("res://domain/p10_chronicle.gd")
const P12R := preload("res://domain/p12_rules.gd")
const Crises := preload("res://domain/p12_crises.gd")
const Policy := preload("res://domain/p9_policy.gd")

const RULES_ID := "p12_score_v2"
const SUSTAIN := 3
const YEAR_POINTS: Array[int] = [100, 90, 80, 70, 60, 50, 40, 30, 25, 20, 15, 10]
## [threshold, points], ascending.
const POPULATION_MILESTONES := [[50, 30], [75, 40], [100, 50], [150, 60], [200, 70], [300, 80], [400, 90], [600, 100], [800, 110],
	[1000, 120]]
const WORK_MILESTONES := [[24, 20], [36, 30], [50, 40], [70, 50], [100, 60], [140, 70], [200, 80], [280, 90], [400, 100]]
const MAX_ROWS := P10.MAX_ROWS
const TOTAL_MAX := P10.TOTAL_MAX


static func milestone_id(kind: String, threshold: int) -> String:
	return "%s_%d" % [kind, threshold]


static func all_milestones() -> Array:
	var out := []
	for m in POPULATION_MILESTONES:
		out.append([milestone_id("pop", m[0]), "pop", m[0], m[1]])
	for m in WORK_MILESTONES:
		out.append([milestone_id("work", m[0]), "work", m[0], m[1]])
	return out


static func max_total() -> int:
	var total := 0
	for p in YEAR_POINTS:
		total += p
	for m in all_milestones():
		total += int(m[3])
	return total


# --- Score block ----------------------------------------------------------------

static func block_schema() -> Dictionary:
	return {"claimed": "id_set", "population_window": ["nat", SUSTAIN - 1], "supplied": "nat", "survived": "nat",
		"worked_window": ["nat", SUSTAIN - 1]}


static func empty_block() -> Dictionary:
	return {"claimed": [], "population_window": [], "supplied": 0, "survived": 0, "worked_window": []}


static func validate_block(block: Variant) -> Array[String]:
	var errors: Array[String] = []
	if typeof(Wire.to_wire(block, block_schema(), "score", errors)) == TYPE_NIL:
		return errors
	var known := {}
	for m in all_milestones():
		known[m[0]] = true
	for id in block["claimed"]:
		if not known.has(id):
			errors.append("score.claimed: unknown milestone %s" % id)
	var windows: int = mini(int(block["survived"]), SUSTAIN - 1)
	if (block["population_window"] as Array).size() != windows or (block["worked_window"] as Array).size() != windows:
		errors.append("score: the windows hold the last survived months")
	if int(block["supplied"]) > int(block["survived"]):
		errors.append("score: more fully supplied than survived months")
	return errors


## Food and heating fully met and no overcrowding at the opening.
static func supplied_of(record: Dictionary) -> bool:
	for need in ["food", "heating"]:
		if int(record["needs"][need]["supplied"]) < int(record["needs"][need]["required"]):
			return false
	var homes: int = int(record["housing"]["residents_per_unit"]) * int(record["opening"]["housing_units"])
	return homes >= population_of(record)


## Staffed production of a P12 month record: job workers who actually worked.
static func worked_of(record: Dictionary) -> int:
	var total := 0
	for job in P12R.JOB_IDS:
		total += int(record["workforce"]["effective"][job])
	return total


static func population_of(record: Dictionary) -> int:
	return P3.population_total(record["opening"]["population"])


@warning_ignore("integer_division")
static func year_points(survived: int) -> int:
	if survived <= 0 or survived % 12 != 0:
		return 0
	var year: int = survived / 12
	return YEAR_POINTS[year - 1] if year <= YEAR_POINTS.size() else 0


static func _min_of(window: Array, value: int) -> int:
	var low := value
	for v in window:
		low = mini(low, int(v))
	return low


## The score step of one month: {block (after), points, milestone_points,
## survival_points, milestones (ids newly claimed), population, worked,
## supplied, sustained_population, sustained_worked}. block is not changed.
static func step(block: Dictionary, record: Dictionary, survived: bool) -> Dictionary:
	var after := block.duplicate(true)
	var population := population_of(record)
	var worked := worked_of(record)
	var supplied := supplied_of(record)
	var out := {"block": after, "milestone_points": 0, "milestones": [], "points": 0, "population": population,
		"supplied": supplied, "survival_points": 0, "sustained_population": 0, "sustained_worked": 0, "worked": worked}
	if not survived:
		return out
	# A hardship month qualifies nothing and breaks the sustained streak.
	var pop_value: int = population if supplied else 0
	var work_value: int = worked if supplied else 0
	var full: bool = (block["population_window"] as Array).size() >= SUSTAIN - 1
	var sustained_pop := _min_of(block["population_window"], pop_value) if full else 0
	var sustained_work := _min_of(block["worked_window"], work_value) if full else 0
	var claimed: Array = after["claimed"]
	var gained := 0
	var new_ids := []
	for m in all_milestones():
		var id: String = m[0]
		if claimed.has(id):
			continue
		var level: int = sustained_pop if m[1] == "pop" else sustained_work
		if level >= int(m[2]):
			new_ids.append(id)
			gained += int(m[3])
	for id in new_ids:
		claimed.append(id)
	claimed.sort()
	after["claimed"] = claimed
	after["survived"] = int(block["survived"]) + 1
	after["supplied"] = int(block["supplied"]) + (1 if supplied else 0)
	var pop_window: Array = (block["population_window"] as Array).duplicate()
	var work_window: Array = (block["worked_window"] as Array).duplicate()
	pop_window.append(pop_value)
	work_window.append(work_value)
	while pop_window.size() > SUSTAIN - 1:
		pop_window.pop_front()
	while work_window.size() > SUSTAIN - 1:
		work_window.pop_front()
	after["population_window"] = pop_window
	after["worked_window"] = work_window
	var survival := year_points(after["supplied"]) if supplied else 0
	out["milestone_points"] = gained
	out["milestones"] = new_ids
	out["survival_points"] = survival
	out["points"] = gained + survival
	out["sustained_population"] = sustained_pop
	out["sustained_worked"] = sustained_work
	return out


## What the current plan would score if its Seal survives (no claim saved).
static func estimate(block: Dictionary, record: Dictionary) -> Dictionary:
	if record.is_empty():
		return {}
	var s := step(block, record, true)
	s["survived_after"] = int(block["survived"]) + 1
	var supplied_after: int = int(s["block"]["supplied"])
	s.erase("block")
	s["supplied_after"] = supplied_after
	s["next_year_in"] = 12 - supplied_after % 12
	return s


## The next unclaimed milestone of each kind: {pop: [threshold, points] or [],
## work: ...}.
static func next_milestones(block: Dictionary) -> Dictionary:
	var out := {"pop": [], "work": []}
	for m in all_milestones():
		var kind: String = m[1]
		if (out[kind] as Array).is_empty() and not (block["claimed"] as Array).has(m[0]):
			out[kind] = [m[2], m[3]]
	return out


# --- Chronicle rows ---------------------------------------------------------------

## P10 row keys (so the Chronicle, summaries and records read them) with the
## five P12 kinds, plus the P12 score pieces and the storage loss.
static func row_schema() -> Dictionary:
	var schema := P10.row_schema()
	schema["projects_completed"] = P12R.buildings_schema()
	schema["projects_started"] = P12R.buildings_schema()
	schema["milestones"] = "id_seq"
	schema["milestone_points"] = "nat"
	schema["survival_points"] = "nat"
	schema["supplied"] = "bool"
	schema["worked"] = "nat"
	schema["storage_lost"] = "nat"
	return schema


static func rows_schema() -> Array:
	return [row_schema(), MAX_ROWS]


static func _kind_counts() -> Dictionary:
	var out := {}
	for kind in P12R.PROJECT_KIND_IDS:
		out[kind] = 0
	return out


## Chronicle row of a resolved month. facts: {base_capacity, index,
## generation, weather, politics (resolved), policy_record, crisis (record),
## survived}; s: step().
@warning_ignore("integer_division")
static func row(record: Dictionary, facts: Dictionary, s: Dictionary, previous_total: int) -> Dictionary:
	var opening: Dictionary = record["opening"]
	var inputs_homes: int = int(record["housing"]["residents_per_unit"]) * int(opening["housing_units"])
	var population := population_of(record)
	var food: Dictionary = record["needs"]["food"]
	var heating: Dictionary = record["needs"]["heating"]
	var food_bp := P10.coverage_bp(food["supplied"], food["required"])
	var heating_bp := P10.coverage_bp(heating["supplied"], heating["required"])
	var shelter_bp := P10.shelter_bp(inputs_homes, population)
	var politics: Dictionary = facts["politics"]
	var policy_record: Dictionary = facts["policy_record"]
	var crisis: Dictionary = facts["crisis"]
	var plan: Dictionary = policy_record["plan"]
	var cap: int = int(food["required"]) * int(Policy.RATION_PCT[plan["rationing"]]) / 100
	var started := _kind_counts()
	var completed := _kind_counts()
	var cancelled := 0
	var results: Array = (record["projects"] as Array).duplicate()
	results.append(record["commission"])
	for result in results:
		if result["status"] == P12R.STATUS_COMPLETED:
			completed[result["kind"]] += 1
		if result["status"] == P12R.STATUS_CANCELLED:
			cancelled += 1
	var commission: Dictionary = record["commission"]
	if commission["new"] and commission["status"] not in [P12R.STATUS_NONE, P12R.STATUS_BLOCKED]:
		started[commission["kind"]] += 1
	var active := []
	for c in crisis["active"]:
		active.append("%s_%s" % [c["kind"], c["severity"]])
	var began := []
	for entry in crisis["generation"]:
		if entry["spawned"]:
			began.append("%s_%s" % [entry["kind"], entry["severity"]])
	var before := {}
	var after := {}
	for r in P12R.RESOURCE_IDS:
		before[r] = record["ledger"][r]["opening"]
		after[r] = record["ledger"][r]["closing"]
	# Job places added by finished buildings (as in P10), not the base places.
	var development := 0
	var capacity: Dictionary = record["workforce"]["capacity"]
	var base: Dictionary = facts["base_capacity"]
	for job in P12R.JOB_IDS:
		development += int(capacity[job]) - int(base[job])
	var survived: bool = facts["survived"]
	var points: int = s["points"] if survived else 0
	return {
		"base": population, "coverage_bp": mini(food_bp, mini(heating_bp, shelter_bp)), "crises": active, "crises_began": began,
		"crises_ended": (crisis["ended"] as Array).duplicate(), "development": development, "emigrants": record["migration"]["emigrants"],
		"food_bp": food_bp, "food_required": food["required"], "food_supplied": food["supplied"], "food_withheld": int(food["required"]) - cap,
		"generation": facts["generation"], "heating_bp": heating_bp, "heating_required": heating["required"],
		"heating_supplied": heating["supplied"], "homes": inputs_homes, "immigrants": record["migration"]["immigrants"],
		"index": facts["index"], "legitimacy_after": politics["legitimacy_after"], "milestone_points": s["milestone_points"] if survived else 0,
		"milestones": (s["milestones"] as Array).duplicate() if survived else [], "multiplier_bp": P10.BP_ONE, "points": points,
		"policy": plan.duplicate(), "policy_changed": (policy_record["changed"] as Array).duplicate(), "population": population,
		"population_after": record["migration"]["total_after"], "pressure": Crises.pressure(facts["index"]),
		"projects_cancelled": cancelled, "projects_completed": completed, "projects_started": started, "risk_bp": politics["risk_bp"],
		"shelter_bp": shelter_bp, "stocks_after": after, "stocks_before": before, "storage_lost": record["storage_lost"],
		"supplied": s["supplied"], "survival_points": s["survival_points"] if survived else 0, "survived": survived,
		"total": previous_total + points,
		"unrest_after": politics["unrest_after"], "unrest_before": politics["unrest_before"], "weather": facts["weather"],
		"worked": s["worked"],
	}


## Problems of saved rows against the saved score block (empty = consistent):
## order, totals and that every claimed milestone appears in a row (folded
## months excepted), no milestone twice, survived count and points.
static func validate_rows(rows: Array, folded: Dictionary, block: Dictionary, total: int) -> Array[String]:
	var errors: Array[String] = []
	var running: int = folded["points"]
	var seen := {}
	var survived: int = int(folded["months"])
	# Fully supplied months before the rows: the saved count less the rows' own.
	var supplied: int = int(block["supplied"])
	for month in rows:
		if month["survived"] and month["supplied"]:
			supplied -= 1
	if supplied < 0 or supplied > int(folded["months"]):
		errors.append("chronicle: fully supplied months do not match the score")
		return errors
	for i in rows.size():
		var month: Dictionary = rows[i]
		if i < rows.size() - 1 and not month["survived"]:
			errors.append("chronicle: a month after an overthrow")
			return errors
		var full: bool = int(month["food_supplied"]) >= int(month["food_required"]) \
			and int(month["heating_supplied"]) >= int(month["heating_required"]) and int(month["homes"]) >= int(month["population"])
		if month["supplied"] != full:
			errors.append("chronicle[%d]: the fully supplied flag does not match the needs" % i)
			return errors
		if int(month["points"]) != (int(month["milestone_points"]) + int(month["survival_points"]) if month["survived"] else 0):
			errors.append("chronicle[%d]: points do not add up" % i)
			return errors
		if month["survived"] and month["supplied"]:
			supplied += 1
		var year_due: int = year_points(supplied) if month["survived"] and month["supplied"] else 0
		if int(month["survival_points"]) != year_due:
			errors.append("chronicle[%d]: survival points do not match the fully supplied months" % i)
			return errors
		if not month["supplied"] and (int(month["milestone_points"]) != 0 or not (month["milestones"] as Array).is_empty()):
			errors.append("chronicle[%d]: a hardship month claims a milestone" % i)
			return errors
		if int(month["total"]) != running + int(month["points"]):
			errors.append("chronicle[%d]: running total does not add up" % i)
			return errors
		running = month["total"]
		for id in month["milestones"]:
			if seen.has(id) or not (block["claimed"] as Array).has(id):
				errors.append("chronicle[%d]: milestone %s is not claimed exactly once" % [i, id])
				return errors
			seen[id] = true
		if month["survived"]:
			survived += 1
	if running != total:
		errors.append("chronicle: total does not match the rows")
	elif int(folded["months"]) == 0 and seen.size() != (block["claimed"] as Array).size():
		errors.append("chronicle: claimed milestones without their month")
	elif survived != int(block["survived"]):
		errors.append("chronicle: survived months do not match the score")
	return errors
