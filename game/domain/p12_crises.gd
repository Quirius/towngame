class_name P12Crises
extends RefCounted
## P12 crisis balance (owner-approved P12 packet). The P8 protocol is kept
## exactly: three kinds (drought, storms, epidemic), at most one of each, a
## severity fixed for the whole crisis, a hidden duration shown as a range,
## and one generation per actual Seal of GENERATION_CALLS bounded draws in
## the fixed order (drought, storms, epidemic) x (chance, severity, duration)
## on the slot's own event stream. Crises never add Unrest directly. Only the
## coefficients change (P8 crises and saves are untouched):
##   world pressure p = months since March 1250 (P8Crises.pressure)
##   chance bp  = min(CHANCE_CAP_BP, (40 + 5p + floor(p^2 / 3)) x season weight %
##                x (100 + vulnerability %) / 10000)
##     so a crisis is possible but rare in the first year, regular by year
##     3 and frequent and overlapping from year 4 (about 6.5 % per kind per
##     month in year 4, 15 % in year 6, 28 % in year 8 before the season and
##     vulnerability).
##   severity  extreme if roll < clamp((p - 12) x 75, 0, 7000)
##             severe  if roll < min(8500, 1500 + 60p), else moderate
##   duration  low + roll x (high - low + 1) / 10000 with DURATION[kind],
##             low + min(2, floor(p / 48)) and high + min(6, floor(p / 18))
##   effects   at start pressure below 36, drought keeps 65/45/30 % of food
##             job output, storms 60/40/25 % of wood job output, an epidemic
##             keeps 15/25/30 % of adults sick (cover from healthy free adults
##             is a P12 plan choice). Calibration 2: the effect of a crisis is
##             fixed at its start from its severity and its start pressure p
##             (P8 crisis "started"), so it is known for the whole crisis:
##               drought, storms  keep EFFECT_PCT - HARSH_CUT x steps,
##                 steps = min(4, floor(max(0, p - 24) / 12)) (years 4..7)
##               epidemic  EFFECT_PCT + LATE_ADD x late steps sick,
##                 late = min(5, floor(max(0, p - 60) / 12)) (years 6..10)
##             Year 7+: drought 53/25/10 %, storms 48/20/9 %; year 10+
##             epidemic 25/40/50 % sick. The Sick harvest epidemic (October
##             1253, p 43) stays exactly 30 %.
## Vulnerability is P8's rule read from the P12 town (food or wood reserve
## below one or three months of need, hardship and overcrowding).
const RngScript := preload("res://domain/deterministic_rng.gd")
const Wire := preload("res://domain/p4_wire.gd")
const P8 := preload("res://domain/p8_crises.gd")
const P4 := preload("res://domain/p4_rules.gd")
const P3 := preload("res://domain/p3_rules.gd")
const Climate := preload("res://domain/p6_climate.gd")

const RULES_ID := "p12_crises_v2"
const KINDS: Array[String] = ["drought", "storms", "epidemic"]
const LABELS := P8.LABELS
const ICONS := P8.ICONS
const SEVERITIES: Array[String] = ["moderate", "severe", "extreme"]
const SEVERITY_LABELS := P8.SEVERITY_LABELS
const EFFECT_PCT := {
	"drought": {"moderate": 65, "severe": 45, "extreme": 30},
	"storms": {"moderate": 60, "severe": 40, "extreme": 25},
	"epidemic": {"moderate": 15, "severe": 25, "extreme": 30},
}
## Drought and storms lose HARSH_CUT points of kept output per harsh step.
const HARSH_CUT := {
	"drought": {"moderate": 3, "severe": 5, "extreme": 5},
	"storms": {"moderate": 3, "severe": 5, "extreme": 4},
}
const HARSH_FROM := 24
const HARSH_STEP := 12
const HARSH_STEPS_MAX := 4
## An epidemic keeps LATE_ADD more points of adults sick per late step.
const LATE_ADD := {"moderate": 2, "severe": 3, "extreme": 4}
const LATE_FROM := 60
const LATE_STEP := 12
const LATE_STEPS_MAX := 5
const DURATION := {"drought": [3, 6], "storms": [3, 5], "epidemic": [2, 4]}
const DURATION_LOW_STEP := 48
const DURATION_LOW_MAX := 2
const DURATION_EXTRA_STEP := 18
const DURATION_EXTRA_MAX := 6
const SEASON_WEIGHT := P8.SEASON_WEIGHT
const BASE_BP := 40
const LINEAR_BP := 5
const QUADRATIC_DIVISOR := 3
const CHANCE_CAP_BP := 6000
const SEVERE_FROM_BP := 1500
const SEVERE_STEP_BP := 60
const SEVERE_CAP_BP := 8500
const EXTREME_FROM := 12
const EXTREME_STEP_BP := 75
const EXTREME_CAP_BP := 7000
const ROLL_MAX := 9999
const BP_ONE := 10000
const MAX_ACTIVE := 3
## P12's own event stream (PCG32 1250, 12), separate from P8's (1250, 8) and
## from the political stream (42, 54).
const EVENT_SEED := 1250
const EVENT_STREAM := 12
const GENERATION_CALLS := 9
const REASON_OPEN := P8.REASON_OPEN
const REASON_ACTIVE := P8.REASON_ACTIVE
const REASON_ENDED := P8.REASON_ENDED
const REASON_SCENARIO := P8.REASON_SCENARIO
const REASON_FULL := P8.REASON_FULL
const NO_SEVERITY := P8.NO_SEVERITY
const LEVELS := [
	[0, "low", "Low", "a crisis is possible but rare"],
	[24, "rising", "Rising", "crises come now and then; keep reserves"],
	[48, "high", "High", "crises are regular and can overlap"],
	[72, "severe", "Severe", "crises are frequent, harsher and often overlap"],
	[96, "extreme", "Extreme", "several harsh crises at once are common"],
]


static func crisis_schema() -> Dictionary:
	return P8.crisis_schema()


static func crises_schema() -> Array:
	return P8.crises_schema()


static func record_schema() -> Dictionary:
	return P8.record_schema()


static func pressure(index: int) -> int:
	return P8.pressure(index)


@warning_ignore("integer_division")
static func base_chance_bp(world_pressure: int) -> int:
	var p := maxi(0, world_pressure)
	return BASE_BP + LINEAR_BP * p + p * p / QUADRATIC_DIVISOR


@warning_ignore("integer_division")
static func chance_bp(kind: String, world_pressure: int, season: String, vulnerability_pct: int) -> int:
	var weight: int = SEASON_WEIGHT[kind][season]
	return mini(CHANCE_CAP_BP, base_chance_bp(world_pressure) * weight * (100 + vulnerability_pct) / (100 * 100))


static func severe_bp(world_pressure: int) -> int:
	return mini(SEVERE_CAP_BP, SEVERE_FROM_BP + world_pressure * SEVERE_STEP_BP)


static func extreme_bp(world_pressure: int) -> int:
	return clampi((world_pressure - EXTREME_FROM) * EXTREME_STEP_BP, 0, EXTREME_CAP_BP)


static func severity_for(world_pressure: int, roll: int) -> String:
	if roll < extreme_bp(world_pressure):
		return "extreme"
	if roll < severe_bp(world_pressure):
		return "severe"
	return "moderate"


@warning_ignore("integer_division")
static func duration_range(kind: String, world_pressure: int) -> Array:
	var base: Array = DURATION[kind]
	var p := maxi(0, world_pressure)
	return [int(base[0]) + mini(DURATION_LOW_MAX, p / DURATION_LOW_STEP), int(base[1]) + mini(DURATION_EXTRA_MAX, p / DURATION_EXTRA_STEP)]


@warning_ignore("integer_division")
static func duration_for(span: Array, roll: int) -> int:
	return int(span[0]) + roll * (int(span[1]) - int(span[0]) + 1) / BP_ONE


static func level(world_pressure: int) -> Dictionary:
	var found: Array = LEVELS[0]
	for entry in LEVELS:
		if world_pressure >= entry[0]:
			found = entry
	return {"id": found[1], "label": found[2], "text": found[3]}


static func vulnerability_pct(kind: String, town: Variant) -> int:
	return P8.vulnerability_pct(kind, town)


## The fixed effect of a crisis of this severity that started at
## start_pressure (kept output % or, for an epidemic, adults sick %).
@warning_ignore("integer_division")
static func effect_pct(kind: String, severity: String, start_pressure: int) -> int:
	var base: int = EFFECT_PCT[kind][severity]
	if kind == "epidemic":
		var late := mini(LATE_STEPS_MAX, maxi(0, start_pressure - LATE_FROM) / LATE_STEP)
		return base + int(LATE_ADD[severity]) * late
	var steps := mini(HARSH_STEPS_MAX, maxi(0, start_pressure - HARSH_FROM) / HARSH_STEP)
	return base - int(HARSH_CUT[kind][severity]) * steps


static func crisis_effect_pct(crisis: Dictionary) -> int:
	return effect_pct(crisis["kind"], crisis["severity"], pressure(crisis["started"]))


static func validate_active(active: Variant, index: int) -> Array[String]:
	var errors: Array[String] = []
	if typeof(Wire.to_wire(active, crises_schema(), "crises", errors)) == TYPE_NIL:
		return errors
	var previous := -1
	for crisis in active:
		var order := KINDS.find(crisis["kind"])
		if order < 0 or order <= previous or not SEVERITIES.has(crisis["severity"]):
			errors.append("crises: unknown kind or severity, or not one of each in order")
			return errors
		previous = order
		var span := duration_range(crisis["kind"], pressure(crisis["started"]))
		if crisis["low"] != span[0] or crisis["high"] != span[1] or crisis["duration"] < span[0] or crisis["duration"] > span[1]:
			errors.append("crises.%s: duration outside the range of its kind" % crisis["kind"])
			return errors
		if not P8.is_active_at(crisis, index):
			errors.append("crises.%s: not active in this month" % crisis["kind"])
			return errors
	return errors


## The month's crisis modifiers (P8 key set) with P12's effects.
static func modifiers(climate_modifiers: Dictionary, active: Array) -> Dictionary:
	var drought := P8.find_kind(active, "drought")
	var storms := P8.find_kind(active, "storms")
	var epidemic := P8.find_kind(active, "epidemic")
	return {
		"absent_pct": 0 if epidemic.is_empty() else crisis_effect_pct(epidemic),
		"food_crisis_pct": 100 if drought.is_empty() else crisis_effect_pct(drought),
		"food_output_pct": climate_modifiers["food_output_pct"],
		"heating_need_pct": climate_modifiers["heating_need_pct"],
		"wood_output_pct": 100 if storms.is_empty() else crisis_effect_pct(storms),
	}


static func skip_generation(events: RngScript) -> void:
	for i in GENERATION_CALLS:
		events.next_int_range(0, ROLL_MAX)


static func _sorted(crises: Array) -> Array:
	var out := []
	for kind in KINDS:
		var crisis := P8.find_kind(crises, kind)
		if not crisis.is_empty():
			out.append(crisis.duplicate())
	return out


## The crisis part of an actual Seal (P8Crises.transition with P12's
## coefficients): {crises (next opening), record (P8 record schema)}.
static func transition(active: Array, index: int, town: Variant, events: RngScript, allow_new: bool) -> Dictionary:
	var continuing := []
	var ended := []
	for crisis in active:
		if index - int(crisis["started"]) + 1 >= int(crisis["duration"]):
			ended.append(crisis["kind"])
		else:
			continuing.append(crisis.duplicate())
	var next_index := index + 1
	var world := pressure(next_index)
	var season := Climate.season_kind(Climate.season_index(next_index))
	var opened := continuing.duplicate(true)
	var entries := []
	for kind in KINDS:
		var roll := events.next_int_range(0, ROLL_MAX)
		var severity_roll := events.next_int_range(0, ROLL_MAX)
		var duration_roll := events.next_int_range(0, ROLL_MAX)
		var reason := REASON_OPEN
		if P8.has_kind(continuing, kind):
			reason = REASON_ACTIVE
		elif ended.has(kind):
			reason = REASON_ENDED
		elif not allow_new:
			reason = REASON_SCENARIO
		elif opened.size() >= MAX_ACTIVE:
			reason = REASON_FULL
		var vulnerability := vulnerability_pct(kind, town)
		var weight: int = SEASON_WEIGHT[kind][season]
		var chance := chance_bp(kind, world, season, vulnerability) if reason == REASON_OPEN else 0
		var spawned := roll < chance
		var entry := {
			"chance_bp": chance, "duration": 0, "duration_roll": duration_roll, "kind": kind, "reason": reason, "roll": roll,
			"severity": NO_SEVERITY, "severity_roll": severity_roll, "spawned": spawned, "vulnerability_pct": vulnerability, "weight_pct": weight,
		}
		if spawned:
			var span := duration_range(kind, world)
			entry["severity"] = severity_for(world, severity_roll)
			entry["duration"] = duration_for(span, duration_roll)
			opened.append({"duration": entry["duration"], "high": span[1], "kind": kind, "low": span[0], "severity": entry["severity"],
				"started": next_index})
		entries.append(entry)
	var record := {"active": _sorted(active), "ended": ended, "generation": entries, "index": index, "pressure_next": world}
	return {"crises": _sorted(opened), "record": record}


## Player view of active crises (no hidden duration), P12 effects.
static func views(active: Array, index: int) -> Array:
	var out := []
	for crisis in _sorted(active):
		var span := P8.remaining_range(crisis, index)
		out.append({
			"kind": crisis["kind"], "label": LABELS[crisis["kind"]], "icon": ICONS[crisis["kind"]], "severity": crisis["severity"],
			"severity_label": SEVERITY_LABELS[crisis["severity"]], "effect_pct": crisis_effect_pct(crisis),
			"low": span[0], "high": span[1], "new": P8.months_passed(crisis, index) == 0,
		})
	return out


@warning_ignore("integer_division")
static func outlook(index: int, town: Variant, allow_new: bool) -> Dictionary:
	var world := pressure(index)
	var found := level(world)
	var vulnerable := []
	for kind in KINDS:
		if P8.vulnerability_tier(kind, town) > 0:
			vulnerable.append(kind)
	return {"pressure": world, "year": world / 12 + 1, "level": found["id"], "label": found["label"], "text": found["text"],
		"vulnerable": vulnerable, "allow_new": allow_new}


## P8Crises.effects of a P12 month record: per job planned, sick, cover,
## working staff and output, and every role's sick adults and cover.
static func effects(record: Dictionary, crisis_modifiers: Dictionary, inputs: Dictionary) -> Dictionary:
	if record.is_empty() or crisis_modifiers.is_empty():
		return {}
	var plan: Dictionary = record["plan"]
	var cover: Dictionary = record["cover"]
	var season := {"food_output_pct": crisis_modifiers["food_output_pct"], "heating_need_pct": crisis_modifiers["heating_need_pct"]}
	var roles := []
	var by_id := {}
	for role in cover["roles"]:
		by_id[role["id"]] = role
	var jobs := {}
	for job in P4.JOB_IDS:
		var role: Dictionary = by_id[job]
		var working: int = int(role["planned"]) - int(role["absent"]) + int(role["applied"])
		jobs[job] = {
			"planned": role["planned"], "absent": role["absent"], "cover": role["applied"], "requested": role["requested"], "working": working,
			"actual": record["workforce"]["output"][job], "uncut": P4.job_output(job, working, inputs, season)[0],
			"healthy": P4.job_output(job, int(role["planned"]), inputs, crisis_modifiers)[0],
		}
	var kinds := {}
	for p in record["opening"]["projects"]:
		kinds[p["id"]] = p["kind"]
	for role in cover["roles"]:
		var id: String = role["id"]
		var label := ""
		if P4.JOB_IDS.has(id):
			label = P4.JOB_LABELS[id]
		elif id == P4.COMMISSION_STEP:
			label = "New " + str(KIND_NAME.get(plan["commission"]["kind"], plan["commission"]["kind"])).to_lower()
		else:
			label = "%s #%d" % [KIND_NAME.get(kinds.get(id, ""), id), P4.project_seq(id)]
		roles.append({"id": id, "label": label, "planned": role["planned"], "absent": role["absent"], "cover": role["applied"],
			"requested": role["requested"]})
	var adults: int = record["workforce"]["available"]
	var idle_sick: int = int(record["workforce"]["sick"])
	for role in cover["roles"]:
		idle_sick -= int(role["absent"])
	roles.append({"id": P4.IDLE_ROLE, "label": "Free adults", "planned": int(cover["pool"]) + idle_sick, "absent": idle_sick, "cover": 0,
		"requested": 0})
	return {
		"absent": record["workforce"]["sick"], "adults": adults, "absent_pct": crisis_modifiers["absent_pct"],
		"food_pct": crisis_modifiers["food_crisis_pct"], "wood_pct": crisis_modifiers["wood_output_pct"], "jobs": jobs, "roles": roles,
		"pool": cover["pool"], "cover_applied": cover["applied"], "cover_requested": cover["requested"],
	}


const KIND_NAME := {"farm": "Farm", "granary": "Granary", "logging_camp": "Logging camp", "quarry": "Quarry", "stockyard": "Stockyard"}


static func remaining_text(low: int, high: int) -> String:
	return P8.remaining_text(low, high)
