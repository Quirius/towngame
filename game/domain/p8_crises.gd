class_name P8Crises
extends RefCounted
## P8 crises and gradual world pressure (owner-approved P8 packet). Pure and
## deterministic: no storage, no clock, no UI. The only randomness is the
## fixed number of bounded event draws made by transition() at an actual
## Seal, on the slot's own event stream (never the political stream and never
## the weather hash).
##
## World pressure = months elapsed since March 1250 (month index - 15002),
## never below 0. It only grows, has no cap and is the same for every
## settlement of the same date. It never adds Unrest and never changes
## production by itself; it only changes which crises can begin.
##
## Three distinct crises, at most one of each (MAX_ACTIVE 3), each with a
## severity fixed for its whole run and known exactly:
##   drought  : food job output after the season x DROUGHT % (floor once)
##   storms   : wood job output x STORMS %                  (floor once)
##   epidemic : ceil(adults x EPIDEMIC % / 100) adults are sick and do no
##              work, split over every role in proportion to its planned
##              workers (P4Rules.absent_shares). Assignments are unchanged;
##              nobody dies or leaves because of it.
## Effects are P4 modifiers (P4Rules.CRISIS_MODIFIER_KEYS) applied by the
## unchanged P4 simulation, so shortages, households, migration and the P7
## politics follow from the real month. Nothing here touches Unrest.
##
## A crisis {kind, severity, started, duration, low, high} is active in month
## index i when started <= i <= started + duration - 1. duration is drawn
## uniformly from [low, high] when it begins and is never shown; the player
## sees the remaining months as the range
##   [max(1, low - n), high - n], n = i - started (months already passed),
## which always contains the true remaining months and is a single value only
## when it is 1 (ends after this month).
##
## Seal order: the month resolves with the crises it opened with, then its
## political roll, then transition(): crises that reached their duration end,
## and exactly one generation for the next month draws GENERATION_CALLS
## bounded values next_int_range(0, 9999) in the fixed order (drought,
## storms, epidemic) x (chance, severity, duration), also when nothing can
## begin. A kind may begin only when it is not active, did not end at this
## transition and the settlement allows new crises. chance (bp, 1 bp = 0.01 %):
##   base     = pressure^2 / 4                         (floor)
##   chance   = min(CHANCE_CAP_BP, base x season weight % x (100 + vulnerability %) / 10000)
##   severity = extreme if roll < min(7000, max(0, (pressure - 36) x 50))
##              severe  if roll < min(9000, pressure x 60), else moderate
##   duration = low + roll x (high - low + 1) / 10000, low..high = DURATION[kind]
##              with high + min(3, pressure / 36)
## Vulnerability (from the town after the month, bounded, never immunity):
##   drought  food stock < 1 month of food need: 50 %, < 3 months: 25 %
##   storms   wood stock < 1 normal winter month of heating: 50 %, < 3: 25 %
##   epidemic hardship streak >= 1: +25 %; more people than homes hold: +25 %
## Every value is PROVISIONAL, to be tuned in play.

const RngScript := preload("res://domain/deterministic_rng.gd")
const WireScript := preload("res://domain/p4_wire.gd")
const Rules := preload("res://domain/p4_rules.gd")
const P3Rules := preload("res://domain/p3_rules.gd")
const Climate := preload("res://domain/p6_climate.gd")

const KINDS: Array[String] = ["drought", "storms", "epidemic"]
const LABELS := {"drought": "Drought", "storms": "Severe storms", "epidemic": "Epidemic"}
const ICONS := {"drought": "drought", "storms": "storm", "epidemic": "epidemic"}
const SEVERITIES: Array[String] = ["moderate", "severe", "extreme"]
const SEVERITY_LABELS := {"moderate": "Moderate", "severe": "Severe", "extreme": "Extreme"}
## drought and storms: % of the job output kept; epidemic: % of adults sick.
const EFFECT_PCT := {
	"drought": {"moderate": 80, "severe": 65, "extreme": 50},
	"storms": {"moderate": 75, "severe": 55, "extreme": 40},
	"epidemic": {"moderate": 10, "severe": 20, "extreme": 30},
}
## Base duration range in months, before the pressure extension.
const DURATION := {"drought": [3, 6], "storms": [2, 4], "epidemic": [3, 5]}
const DURATION_EXTRA_STEP := 36
const DURATION_EXTRA_MAX := 3
## Seasonal weight (%) of a crisis beginning in a month of that season.
const SEASON_WEIGHT := {
	"drought": {"spring": 50, "summer": 200, "autumn": 75, "winter": 25},
	"storms": {"spring": 75, "summer": 50, "autumn": 150, "winter": 125},
	"epidemic": {"spring": 100, "summer": 75, "autumn": 75, "winter": 150},
}
const VULNERABILITY_STEP_PCT := 25
const CHANCE_CAP_BP := 6000
const SEVERE_STEP_BP := 60
const SEVERE_CAP_BP := 9000
const EXTREME_FROM := 36
const EXTREME_STEP_BP := 50
const EXTREME_CAP_BP := 7000
const ROLL_MAX := 9999
const BP_ONE := 10000
const MAX_ACTIVE := 3
## March 1250, the first month of every Normal run: world pressure 0.
const PRESSURE_ORIGIN := 1250 * 12 + 2
## Fixed provisional event stream of every slot and restart: PCG32
## pcg32_srandom(1250, 8), separate from the political stream (42, 54).
const EVENT_SEED := 1250
const EVENT_STREAM := 8
const CALLS_PER_KIND := 3
const GENERATION_CALLS := 9
## Reasons a kind could or could not begin at a transition.
const REASON_OPEN := "open"
const REASON_ACTIVE := "active"
const REASON_ENDED := "ended"
const REASON_SCENARIO := "scenario"
const REASON_FULL := "full"
const NO_SEVERITY := "none"
## Broad pressure levels [from pressure, id, label, outlook text].
const LEVELS := [
	[0, "low", "Low", "new crises are very unlikely"],
	[12, "rising", "Rising", "a new crisis is possible but rare"],
	[36, "high", "High", "new crises are occasional and can overlap"],
	[72, "severe", "Severe", "new crises are frequent, harsher and often overlap"],
	[108, "extreme", "Extreme", "crises are very frequent and harsh; several at once are common"],
]


# --- Schemas --------------------------------------------------------------------

static func crisis_schema() -> Dictionary:
	return {"duration": "nat", "high": "nat", "kind": "id", "low": "nat", "severity": "id", "started": "nat"}


## Active crises of one month, in KINDS order.
static func crises_schema() -> Array:
	return [crisis_schema(), MAX_ACTIVE]


## One kind of one generation (the draws are kept, never shown).
static func entry_schema() -> Dictionary:
	return {
		"chance_bp": "nat", "duration": "nat", "duration_roll": "nat", "kind": "id", "reason": "id", "roll": "nat",
		"severity": "id", "severity_roll": "nat", "spawned": "bool", "vulnerability_pct": "nat", "weight_pct": "nat",
	}


## Crisis record of one sealed month: the crises it was resolved with, the
## kinds that ended after it and the generation of the next month.
static func record_schema() -> Dictionary:
	return {
		"active": crises_schema(), "ended": "id_seq", "generation": [entry_schema(), KINDS.size()], "index": "nat",
		"pressure_next": "nat",
	}


# --- World pressure -------------------------------------------------------------

## Months elapsed since March 1250; 0 before it. Monotonic, no cap.
static func pressure(index: int) -> int:
	return maxi(0, index - PRESSURE_ORIGIN)


@warning_ignore("integer_division")
static func base_chance_bp(world_pressure: int) -> int:
	return world_pressure * world_pressure / 4


## Bounded monthly chance (bp) that kind begins, before the draw.
@warning_ignore("integer_division")
static func chance_bp(kind: String, world_pressure: int, season: String, vulnerability_pct: int) -> int:
	var weight: int = SEASON_WEIGHT[kind][season]
	return mini(CHANCE_CAP_BP, base_chance_bp(world_pressure) * weight * (100 + vulnerability_pct) / (100 * 100))


static func severe_bp(world_pressure: int) -> int:
	return mini(SEVERE_CAP_BP, world_pressure * SEVERE_STEP_BP)


static func extreme_bp(world_pressure: int) -> int:
	return clampi((world_pressure - EXTREME_FROM) * EXTREME_STEP_BP, 0, EXTREME_CAP_BP)


static func severity_for(world_pressure: int, roll: int) -> String:
	if roll < extreme_bp(world_pressure):
		return "extreme"
	if roll < severe_bp(world_pressure):
		return "severe"
	return "moderate"


## [low, high] months of a crisis of kind beginning at this pressure.
@warning_ignore("integer_division")
static func duration_range(kind: String, world_pressure: int) -> Array:
	var base: Array = DURATION[kind]
	return [base[0], base[1] + mini(DURATION_EXTRA_MAX, world_pressure / DURATION_EXTRA_STEP)]


@warning_ignore("integer_division")
static func duration_for(span: Array, roll: int) -> int:
	return span[0] + roll * (span[1] - span[0] + 1) / BP_ONE


## Broad level of a pressure: {id, label, text}.
static func level(world_pressure: int) -> Dictionary:
	var found: Array = LEVELS[0]
	for entry in LEVELS:
		if world_pressure >= entry[0]:
			found = entry
	return {"id": found[1], "label": found[2], "text": found[3]}


# --- Vulnerability --------------------------------------------------------------

## 0, 1 or 2 tiers for kind from a committed town (P4MonthState).
static func vulnerability_tier(kind: String, town: Variant) -> int:
	var people := P3Rules.population_total(town.population)
	var inputs: Dictionary = town.fixture_inputs
	match kind:
		"drought":
			return _reserve_tier(town.stocks["food"], P3Rules.ceil_div(people * inputs["need_per_100_people"]["food"], 100))
		"storms":
			# One normal winter month of heating (200 % of the usual need).
			return _reserve_tier(town.stocks["wood"], P3Rules.ceil_div(people * inputs["need_per_100_people"]["heating"] * 200, 10000))
		"epidemic":
			var tier := 0
			if town.hardship_streak >= 1:
				tier += 1
			if people > town.housing_units * inputs["residents_per_unit"]:
				tier += 1
			return tier
	return 0


static func _reserve_tier(stock: int, need: int) -> int:
	if need <= 0:
		return 0
	if stock < need:
		return 2
	if stock < 3 * need:
		return 1
	return 0


static func vulnerability_pct(kind: String, town: Variant) -> int:
	return VULNERABILITY_STEP_PCT * vulnerability_tier(kind, town)


# --- Active crises --------------------------------------------------------------

static func effect_pct(kind: String, severity: String) -> int:
	return EFFECT_PCT[kind][severity]


## Months of crisis that have passed before month index (0 in its first month).
static func months_passed(crisis: Dictionary, index: int) -> int:
	return index - crisis["started"]


static func is_active_at(crisis: Dictionary, index: int) -> bool:
	return crisis["started"] <= index and index - crisis["started"] + 1 <= crisis["duration"]


## True remaining months including month index (never shown to the player).
static func remaining(crisis: Dictionary, index: int) -> int:
	return crisis["duration"] - months_passed(crisis, index)


## Player-facing remaining months including this one: [low, high], always
## containing remaining(); a single value only when it is 1.
static func remaining_range(crisis: Dictionary, index: int) -> Array:
	var passed := months_passed(crisis, index)
	return [maxi(1, crisis["low"] - passed), crisis["high"] - passed]


## Structural check of a crisis list active in month index: one of each kind
## at most, in KINDS order, valid severity, the duration range of its kind at
## its starting pressure, the duration inside it, and active in that month.
static func validate_active(active: Variant, index: int) -> Array[String]:
	var errors: Array[String] = []
	if typeof(WireScript.to_wire(active, crises_schema(), "crises", errors)) == TYPE_NIL:
		return errors
	var previous := -1
	for crisis in active:
		var order := KINDS.find(crisis["kind"])
		if order < 0:
			errors.append("crises: unknown kind '%s'" % crisis["kind"])
			return errors
		if order <= previous:
			errors.append("crises: at most one of each kind, in the fixed order")
			return errors
		previous = order
		if not SEVERITIES.has(crisis["severity"]):
			errors.append("crises.%s: unknown severity" % crisis["kind"])
			return errors
		var span := duration_range(crisis["kind"], pressure(crisis["started"]))
		if crisis["low"] != span[0] or crisis["high"] != span[1] or crisis["duration"] < span[0] or crisis["duration"] > span[1]:
			errors.append("crises.%s: duration outside the range of its kind" % crisis["kind"])
			return errors
		if not is_active_at(crisis, index):
			errors.append("crises.%s: not active in this month" % crisis["kind"])
			return errors
	return errors


static func has_kind(active: Array, kind: String) -> bool:
	for crisis in active:
		if crisis["kind"] == kind:
			return true
	return false


static func find_kind(active: Array, kind: String) -> Dictionary:
	for crisis in active:
		if crisis["kind"] == kind:
			return crisis
	return {}


## P4 crisis modifiers of a month: its climate modifiers (P6Climate.modifiers)
## plus the effects of its active crises; neutral 100 / 100 / 0 when none.
static func modifiers(climate_modifiers: Dictionary, active: Array) -> Dictionary:
	var drought := find_kind(active, "drought")
	var storms := find_kind(active, "storms")
	var epidemic := find_kind(active, "epidemic")
	return {
		"absent_pct": 0 if epidemic.is_empty() else effect_pct("epidemic", epidemic["severity"]),
		"food_crisis_pct": 100 if drought.is_empty() else effect_pct("drought", drought["severity"]),
		"food_output_pct": climate_modifiers["food_output_pct"],
		"heating_need_pct": climate_modifiers["heating_need_pct"],
		"wood_output_pct": 100 if storms.is_empty() else effect_pct("storms", storms["severity"]),
	}


# --- Seal transition --------------------------------------------------------------

## Advances events by exactly one generation of draws without using them
## (replaying an earlier attempt's stream).
static func skip_generation(events: RngScript) -> void:
	for i in GENERATION_CALLS:
		events.next_int_range(0, ROLL_MAX)


static func _sorted(crises: Array) -> Array:
	var out := []
	for kind in KINDS:
		var crisis := find_kind(crises, kind)
		if not crisis.is_empty():
			out.append(crisis.duplicate())
	return out


## The crisis part of an actual Seal, after the month and its political roll.
## active: crises the month index was resolved with; town: the committed town
## after the month (vulnerability); events: the slot's event stream, advanced
## in place by exactly GENERATION_CALLS bounded calls. allow_new: false only
## for a settlement whose rules forbid new crises. Returns {crises (the next
## month's opening crises), record (record_schema())}.
static func transition(active: Array, index: int, town: Variant, events: RngScript, allow_new: bool) -> Dictionary:
	var continuing := []
	var ended := []
	for crisis in active:
		if index - crisis["started"] + 1 >= crisis["duration"]:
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
		if has_kind(continuing, kind):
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
			"chance_bp": chance, "duration": 0, "duration_roll": duration_roll, "kind": kind, "reason": reason,
			"roll": roll, "severity": NO_SEVERITY, "severity_roll": severity_roll, "spawned": spawned,
			"vulnerability_pct": vulnerability, "weight_pct": weight,
		}
		if spawned:
			var span := duration_range(kind, world)
			entry["severity"] = severity_for(world, severity_roll)
			entry["duration"] = duration_for(span, duration_roll)
			opened.append({"duration": entry["duration"], "high": span[1], "kind": kind, "low": span[0],
				"severity": entry["severity"], "started": next_index})
		entries.append(entry)
	var record := {
		"active": _sorted(active), "ended": ended, "generation": entries, "index": index, "pressure_next": world,
	}
	return {"crises": _sorted(opened), "record": record}


# --- Views ------------------------------------------------------------------------

## Player view of the crises active in month index (no hidden duration):
## [{kind, label, icon, severity, severity_label, effect_pct, low, high,
## new}] in KINDS order.
static func views(active: Array, index: int) -> Array:
	var out := []
	for crisis in _sorted(active):
		var span := remaining_range(crisis, index)
		out.append({
			"kind": crisis["kind"], "label": LABELS[crisis["kind"]], "icon": ICONS[crisis["kind"]],
			"severity": crisis["severity"], "severity_label": SEVERITY_LABELS[crisis["severity"]],
			"effect_pct": effect_pct(crisis["kind"], crisis["severity"]), "low": span[0], "high": span[1],
			"new": months_passed(crisis, index) == 0,
		})
	return out


## Broad outlook of month index for a town: {pressure, year, level, label,
## text, vulnerable [kinds with any vulnerability], allow_new}. No draw and no
## chance of a particular month is revealed.
@warning_ignore("integer_division")
static func outlook(index: int, town: Variant, allow_new: bool) -> Dictionary:
	var world := pressure(index)
	var found := level(world)
	var vulnerable := []
	for kind in KINDS:
		if vulnerability_tier(kind, town) > 0:
			vulnerable.append(kind)
	return {"pressure": world, "year": world / 12 + 1, "level": found["id"], "label": found["label"], "text": found["text"],
		"vulnerable": vulnerable, "allow_new": allow_new}


## Exact crisis effects of one month record (forecast or sealed) under the
## crisis modifiers it is resolved with, recomputed with the same P4 helpers:
## absent adults per role, and per job the planned, absent and working staff,
## the actual output, the output of the working staff without the drought or
## the storms ("uncut") and with every planned worker present ("healthy").
## {} without crisis modifiers or for an invalid record.
static func effects(record: Dictionary, crisis_modifiers: Dictionary, inputs: Dictionary) -> Dictionary:
	if crisis_modifiers.size() != Rules.CRISIS_MODIFIER_KEYS.size() or record.is_empty():
		return {}
	var opening: Dictionary = record["opening"]
	var plan: Dictionary = record["plan"]
	var adults: int = opening["population"][Rules.WORKING_GROUP]
	var absent := Rules.absent_count(adults, crisis_modifiers["absent_pct"])
	var shares := Rules.absent_shares(opening, plan, absent)
	if shares.is_empty():
		return {}
	var season := {"food_output_pct": crisis_modifiers["food_output_pct"], "heating_need_pct": crisis_modifiers["heating_need_pct"]}
	var jobs := {}
	for job in Rules.JOB_IDS:
		var planned: int = plan["assignments"][job]
		var working: int = planned - shares[job]
		jobs[job] = {
			"planned": planned, "absent": shares[job], "working": working, "actual": record["workforce"]["output"][job],
			"uncut": Rules.job_output(job, working, inputs, season)[0],
			"healthy": Rules.job_output(job, planned, inputs, crisis_modifiers)[0],
		}
	var kinds := {}
	for p in opening["projects"]:
		kinds[p["id"]] = p["kind"]
	var roles := []
	for job in Rules.JOB_IDS:
		roles.append({"id": job, "label": Rules.JOB_LABELS[job], "planned": plan["assignments"][job], "absent": shares[job]})
	for p in plan["projects"]:
		roles.append({"id": p["id"], "label": Rules.project_label(kinds[p["id"]], p["id"]), "planned": p["workers"], "absent": shares[p["id"]]})
	if plan["commission"]["kind"] != Rules.NO_KIND:
		roles.append({"id": Rules.COMMISSION_STEP, "label": "New " + Rules.KIND_LABELS[plan["commission"]["kind"]].to_lower(),
			"planned": plan["commission"]["workers"], "absent": shares[Rules.COMMISSION_STEP]})
	roles.append({"id": Rules.IDLE_ROLE, "label": "Free adults", "planned": adults - _assigned(plan), "absent": shares[Rules.IDLE_ROLE]})
	return {
		"absent": absent, "adults": adults, "absent_pct": crisis_modifiers["absent_pct"],
		"food_pct": crisis_modifiers["food_crisis_pct"], "wood_pct": crisis_modifiers["wood_output_pct"],
		"jobs": jobs, "roles": roles,
	}


static func _assigned(plan: Dictionary) -> int:
	var total := 0
	for job in Rules.JOB_IDS:
		total += plan["assignments"][job]
	for p in plan["projects"]:
		total += p["workers"]
	if plan["commission"]["kind"] != Rules.NO_KIND:
		total += plan["commission"]["workers"]
	return total


## "about 2–6 months", "ends after this month".
static func remaining_text(low: int, high: int) -> String:
	if high <= 1:
		return "ends after this month"
	if low == high:
		return "%d more months, this one included" % high
	return "about %d–%d more months, this one included" % [low, high]
