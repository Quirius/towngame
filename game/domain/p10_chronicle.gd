class_name P10Chronicle
extends RefCounted
## P10 Chronicle and monthly score (owner-approved P10 packet, 2026-12-25
## 12:55 CET). Pure and deterministic: no storage, no clock, no UI and no
## random draw. Every value comes from a sealed (or forecast) P4 month record
## and the P9 slot that resolved it.
##
## Score of one sealed month (exact integers, rule set RULES_ID):
##   p          = residents at the month's opening (record.opening.population;
##                newcomers of the month arrive only at its end)
##   d          = development: completed buildings at the opening x their
##                permanent job places (Farm +6 food, Quarry +5 stone); one
##                point per extra place. Unfinished projects, stock, queued or
##                projected capacity give nothing, and a building completed
##                this month counts from the next month.
##   base       = p + d, 0 when p = 0
##   food bp    = floor(supplied x 10000 / required), 10000 when nothing is
##                required (needs.food: the actual top-up, true requirement);
##                withheld rations, physical shortage and override diversion
##                all lower supplied
##   heating bp = the same for needs.heating
##   shelter bp = min(10000, floor(housing places x 10000 / p)) with places =
##                opening housing units x residents per unit; 0 when p = 0
##   coverage   = min(food bp, heating bp, shelter bp)
##   pressure   = world pressure of the month (P8Crises.pressure)
##   multiplier = 10000 + 100 x min(100, max(0, pressure))   (bp, at most 2x)
##   points     = floor(base x coverage x multiplier / 10^8), 0 when the
##                month's Seal ended in an overthrow
## There is no Unrest, Legitimacy, crisis-severity or shortage multiplier.
## The total is the exact running sum, never negative, and bounded by
## TOTAL_MAX (a month that would pass it is refused, never wrapped).
##
## The Chronicle keeps one row (row_schema()) per sealed month of the current
## run in order. A Normal run is endless, so once MAX_ROWS rows exist the
## oldest row is folded into a bounded summary (folded_schema()) that keeps
## its points, peaks and event counts exactly; totals never change by
## folding.

const Wire := preload("res://domain/p4_wire.gd")
const Rules := preload("res://domain/p4_rules.gd")
const P3Rules := preload("res://domain/p3_rules.gd")
const Crises := preload("res://domain/p8_crises.gd")
const Policy := preload("res://domain/p9_policy.gd")
const Climate := preload("res://domain/p6_climate.gd")

const RULES_ID := "p10_score_v1"
const BP_ONE := 10000
const PRESSURE_CAP := 100
const MULTIPLIER_STEP_BP := 100
const SCALE := 100000000
## Months kept as rows (20 years, beyond the exceptional-run pacing target).
## Every slot generation carries the run's rows, so this bounds the file size
## and the validation work of a cold start.
const MAX_ROWS := 240
## base x coverage x multiplier stays below 2^63 for any base up to BASE_MAX.
const BASE_MAX := 20000000000
const TOTAL_MAX := 1000000000000000
## Score challenge (slot "scoring"): reach TARGET points with at least
## MIN_SURVIVED survived months; the attempt is judged after WINDOW Seals.
const CHALLENGE_TARGET := 150
const CHALLENGE_MIN_SURVIVED := 3
const CHALLENGE_WINDOW := 3
const STATUSES := {"normal": ["active", "overthrown"], "scoring": ["active", "complete", "failed", "overthrown"]}
const EVENT_IDS := ["overthrown", "crisis_began", "crisis_ended", "built", "started", "policy", "shortage", "arrived", "left"]


# --- Schemas --------------------------------------------------------------------

static func row_schema() -> Dictionary:
	return {
		"base": "nat", "coverage_bp": "nat", "crises": "id_seq", "crises_began": "id_seq", "crises_ended": "id_seq",
		"development": "nat", "emigrants": "nat", "food_bp": "nat", "food_required": "nat", "food_supplied": "nat",
		"food_withheld": "nat", "generation": "nat", "heating_bp": "nat", "heating_required": "nat", "heating_supplied": "nat",
		"homes": "nat", "immigrants": "nat", "index": "nat", "legitimacy_after": "nat", "multiplier_bp": "nat",
		"points": "nat", "policy": Policy.stances_schema(), "policy_changed": "id_set", "population": "nat",
		"population_after": "nat", "pressure": "nat", "projects_cancelled": "nat", "projects_completed": Rules.buildings_schema(),
		"projects_started": Rules.buildings_schema(), "risk_bp": "nat", "shelter_bp": "nat", "stocks_after": Rules.stocks_schema(),
		"stocks_before": Rules.stocks_schema(), "survived": "bool", "total": "nat", "unrest_after": "nat",
		"unrest_before": "nat", "weather": "id",
	}


static func rows_schema() -> Array:
	return [row_schema(), MAX_ROWS]


## Months folded out of the row list (all zero while nothing was folded).
static func folded_schema() -> Dictionary:
	return {
		"best_index": "nat", "best_points": "nat", "completed": "nat", "crises": "nat", "months": "nat",
		"peak_development": "nat", "peak_population": "nat", "points": "nat", "policy_changes": "nat",
		"shortage_months": "nat",
	}


static func empty_folded() -> Dictionary:
	var out := {}
	for key in folded_schema():
		out[key] = 0
	return out


# --- Score arithmetic -------------------------------------------------------------

## floor(supplied x 10000 / required) in 0..10000; 10000 when nothing is required.
@warning_ignore("integer_division")
static func coverage_bp(supplied: int, required: int) -> int:
	if required <= 0:
		return BP_ONE
	if supplied >= required:
		return BP_ONE
	return maxi(0, supplied) * BP_ONE / required


## min(10000, floor(places x 10000 / population)); 0 without residents.
@warning_ignore("integer_division")
static func shelter_bp(places: int, population: int) -> int:
	if population <= 0:
		return 0
	if places >= population:
		return BP_ONE
	return maxi(0, places) * BP_ONE / population


static func multiplier_bp(pressure: int) -> int:
	return BP_ONE + MULTIPLIER_STEP_BP * clampi(pressure, 0, PRESSURE_CAP)


## Permanent extra job places of the completed buildings.
static func development(buildings: Dictionary, inputs: Dictionary) -> int:
	var total := 0
	for kind in Rules.PROJECT_KIND_IDS:
		total += int(buildings.get(kind, 0)) * int(inputs.project_kinds[kind].capacity_bonus)
	return total


## floor(base x coverage x multiplier / 10^8); -1 when base is out of bounds.
@warning_ignore("integer_division")
static func points_of(base: int, coverage: int, multiplier: int) -> int:
	if base < 0 or base > BASE_MAX or coverage < 0 or coverage > BP_ONE or multiplier < BP_ONE or multiplier > multiplier_bp(PRESSURE_CAP):
		return -1
	return base * coverage * multiplier / SCALE


## The score facts of one month record at month index (forecast or sealed):
## {population, development, base, homes, food_bp, heating_bp, shelter_bp,
## coverage_bp, pressure, multiplier_bp, points (as if survived)}; {} when
## the record is empty or out of bounds.
static func score_facts(record: Dictionary, inputs: Dictionary, index: int) -> Dictionary:
	if record.is_empty():
		return {}
	var opening: Dictionary = record.opening
	var population := P3Rules.population_total(opening.population)
	var built := development(opening.buildings, inputs)
	var homes: int = opening.housing_units * int(inputs.residents_per_unit)
	var food := coverage_bp(record.needs.food.supplied, record.needs.food.required)
	var heating := coverage_bp(record.needs.heating.supplied, record.needs.heating.required)
	var shelter := shelter_bp(homes, population)
	var coverage := mini(food, mini(heating, shelter))
	var base := population + built if population > 0 else 0
	var pressure := Crises.pressure(index)
	var multiplier := multiplier_bp(pressure)
	var points := points_of(base, coverage, multiplier)
	if points < 0:
		return {}
	return {
		"base": base, "coverage_bp": coverage, "development": built, "food_bp": food, "heating_bp": heating,
		"homes": homes, "multiplier_bp": multiplier, "points": points, "population": population, "pressure": pressure,
		"shelter_bp": shelter,
	}


# --- Rows -----------------------------------------------------------------------

## Chronicle row of the month that produced state (a resolved P10/P9 slot:
## its town, politics, policy record, crisis record and resolved climate) and
## outcome, with the run total before it. {} when out of bounds.
@warning_ignore("integer_division")
static func row(state: Variant, outcome: Dictionary, previous_total: int) -> Dictionary:
	if outcome.is_empty() or state.politics.is_empty() or state.policy_record.is_empty() or state.crisis.is_empty():
		return {}
	var record: Dictionary = outcome.record
	var index: int = state.crisis.index
	var facts := score_facts(record, state.town.fixture_inputs, index)
	var climate: Dictionary = state.resolved_climate()
	if facts.is_empty() or climate.is_empty() or climate.index != index:
		return {}
	var survived: bool = not state.politics.overthrown
	var points: int = facts.points if survived else 0
	if previous_total < 0 or previous_total > TOTAL_MAX - points:
		return {}
	var plan: Dictionary = state.policy_record.plan
	var food: Dictionary = record.needs.food
	var cap: int = food.required * int(Policy.RATION_PCT[plan.rationing]) / 100
	var started := _kind_counts()
	var completed := _kind_counts()
	var cancelled := 0
	var results: Array = (record.projects as Array).duplicate()
	results.append(record.commission)
	for result in results:
		if result.status == Rules.STATUS_COMPLETED:
			completed[result.kind] += 1
		if result.status == Rules.STATUS_CANCELLED:
			cancelled += 1
	var commission: Dictionary = record.commission
	if commission.new and commission.status not in [Rules.STATUS_NONE, Rules.STATUS_BLOCKED] and started.has(commission.kind):
		started[commission.kind] += 1
	var active := []
	for crisis in state.crisis.active:
		active.append("%s_%s" % [crisis.kind, crisis.severity])
	var began := []
	for entry in state.crisis.generation:
		if entry.spawned:
			began.append("%s_%s" % [entry.kind, entry.severity])
	var before := {}
	var after := {}
	for r in Rules.RESOURCE_IDS:
		before[r] = record.ledger[r].opening
		after[r] = record.ledger[r].closing
	return {
		"base": facts.base, "coverage_bp": facts.coverage_bp, "crises": active, "crises_began": began,
		"crises_ended": (state.crisis.ended as Array).duplicate(), "development": facts.development,
		"emigrants": record.migration.emigrants, "food_bp": facts.food_bp, "food_required": food.required,
		"food_supplied": food.supplied, "food_withheld": food.required - cap, "generation": state.generation,
		"heating_bp": facts.heating_bp, "heating_required": record.needs.heating.required,
		"heating_supplied": record.needs.heating.supplied, "homes": facts.homes, "immigrants": record.migration.immigrants,
		"index": index, "legitimacy_after": state.politics.legitimacy_after, "multiplier_bp": facts.multiplier_bp,
		"points": points, "policy": plan.duplicate(), "policy_changed": (state.policy_record.changed as Array).duplicate(),
		"population": facts.population, "population_after": record.migration.total_after, "pressure": facts.pressure,
		"projects_cancelled": cancelled, "projects_completed": completed, "projects_started": started,
		"risk_bp": state.politics.risk_bp, "shelter_bp": facts.shelter_bp, "stocks_after": after, "stocks_before": before,
		"survived": survived, "total": previous_total + points, "unrest_after": state.politics.unrest_after,
		"unrest_before": state.politics.unrest_before, "weather": climate.severity,
	}


static func _kind_counts() -> Dictionary:
	var out := {}
	for kind in Rules.PROJECT_KIND_IDS:
		out[kind] = 0
	return out


static func canonical(value: Variant, schema: Variant) -> String:
	return Wire.canonical_text(value, schema)


## Appends row and folds the oldest rows beyond MAX_ROWS (in place).
static func append(rows: Array, folded: Dictionary, month: Dictionary) -> void:
	rows.append(month.duplicate(true))
	while rows.size() > MAX_ROWS:
		fold_into(folded, rows.pop_front())


static func fold_into(folded: Dictionary, month: Dictionary) -> void:
	folded.months += 1
	folded.points += month.points
	folded.peak_population = maxi(folded.peak_population, month.population)
	folded.peak_development = maxi(folded.peak_development, month.development)
	folded.crises += (month.crises_began as Array).size()
	folded.completed += _sum(month.projects_completed)
	folded.policy_changes += (month.policy_changed as Array).size()
	folded.shortage_months += 1 if is_shortage(month) else 0
	if month.points > folded.best_points or folded.months == 1:
		folded.best_points = month.points
		folded.best_index = month.index


static func _sum(counts: Dictionary) -> int:
	var total := 0
	for key in counts:
		total += int(counts[key])
	return total


## A month where households actually went short of food, heating or homes.
static func is_shortage(month: Dictionary) -> bool:
	return month.food_bp < BP_ONE or month.heating_bp < BP_ONE or month.shelter_bp < BP_ONE


## Status of a run from its rows: overthrown always takes precedence; the
## Score challenge completes at TARGET with MIN_SURVIVED survived months and
## fails once WINDOW months were sealed without it; Normal is endless.
static func status_of(key: String, rows: Array, folded: Dictionary) -> String:
	if rows.is_empty():
		return "active"
	var last: Dictionary = rows.back()
	if not last.survived:
		return "overthrown"
	if key != "scoring":
		return "active"
	var sealed: int = rows.size() + int(folded.months)
	if sealed >= CHALLENGE_MIN_SURVIVED and last.total >= CHALLENGE_TARGET:
		return "complete"
	if sealed >= CHALLENGE_WINDOW:
		return "failed"
	return "active"


static func is_terminal_status(status: String) -> bool:
	return status != "active"


## Ids of the notable things in one month (EVENT_IDS order).
static func events_of(month: Dictionary) -> Array[String]:
	var out: Array[String] = []
	if not month.survived:
		out.append("overthrown")
	if not (month.crises_began as Array).is_empty():
		out.append("crisis_began")
	if not (month.crises_ended as Array).is_empty():
		out.append("crisis_ended")
	if _sum(month.projects_completed) > 0:
		out.append("built")
	if _sum(month.projects_started) > 0:
		out.append("started")
	if not (month.policy_changed as Array).is_empty():
		out.append("policy")
	if is_shortage(month):
		out.append("shortage")
	if month.immigrants > 0:
		out.append("arrived")
	if month.emigrants > 0:
		out.append("left")
	return out


## A month worth highlighting in the timeline (anything but a quiet month).
static func is_important(month: Dictionary) -> bool:
	return not events_of(month).is_empty()


## Summary of a run from its rows and folded months: {months, survived,
## score, first_index, last_index, peak_population, peak_development,
## final_population, crises, completed, policy_changes, shortage_months,
## best_points, best_index}; months 0 for an opening.
static func summary(rows: Array, folded: Dictionary) -> Dictionary:
	var out := {
		"best_index": folded.best_index, "best_points": folded.best_points, "completed": folded.completed,
		"crises": folded.crises, "final_population": 0, "first_index": 0, "last_index": 0, "months": folded.months,
		"peak_development": folded.peak_development, "peak_population": folded.peak_population,
		"policy_changes": folded.policy_changes, "score": folded.points, "shortage_months": folded.shortage_months,
		"survived": 0,
	}
	if rows.is_empty():
		return out
	var first: Dictionary = rows[0]
	out.first_index = first.index - int(folded.months)
	for month in rows:
		out.months += 1
		out.peak_population = maxi(out.peak_population, month.population)
		out.peak_development = maxi(out.peak_development, month.development)
		out.crises += (month.crises_began as Array).size()
		out.completed += _sum(month.projects_completed)
		out.policy_changes += (month.policy_changed as Array).size()
		out.shortage_months += 1 if is_shortage(month) else 0
		if month.points > out.best_points or out.months == 1:
			out.best_points = month.points
			out.best_index = month.index
	var last: Dictionary = rows.back()
	out.last_index = last.index
	out.score = last.total
	out.final_population = last.population_after
	out.survived = out.months - (0 if last.survived else 1)
	out.peak_population = maxi(out.peak_population, last.population_after if last.survived else 0)
	return out


# --- Validation -------------------------------------------------------------------

## Problems of a saved chronicle (empty = consistent). opening: the fixed
## opening of the run {index, generation (run start), population, homes,
## stocks, development}. Each row must recompute its own score, follow the previous row
## (date, generation, residents, stores, running total) and only the last row
## may be an overthrow; the first row starts from the opening unless earlier
## months were folded.
static func validate(rows: Array, folded: Dictionary, opening: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	var months: int = folded.months
	if months > 0 and rows.size() != MAX_ROWS:
		errors.append("chronicle: months were folded before the list was full")
		return errors
	if months == 0 and (folded.points != 0 or folded.peak_population != 0 or folded.peak_development != 0 or folded.crises != 0
			or folded.completed != 0 or folded.policy_changes != 0 or folded.shortage_months != 0 or folded.best_points != 0
			or folded.best_index != 0):
		errors.append("chronicle: an empty fold must be all zero")
		return errors
	if folded.points > TOTAL_MAX or folded.best_points > folded.points or folded.shortage_months > months:
		errors.append("chronicle: folded months out of range")
		return errors
	var previous: Dictionary = {}
	var total: int = folded.points
	for i in rows.size():
		var month: Dictionary = rows[i]
		var label := "chronicle[%d]" % i
		if not previous.is_empty() and not previous.survived:
			errors.append(label + ": a month after an overthrow")
			return errors
		var expected_index: int = opening.index + months + i
		if month.index != expected_index or month.generation != opening.generation + months + i + 1:
			errors.append(label + ": out of chronological order")
			return errors
		var problems := _row_errors(month)
		if not problems.is_empty():
			errors.append(label + ": " + problems[0])
			return errors
		if month.points > TOTAL_MAX - total or month.total != total + month.points:
			errors.append(label + ": running total does not add up")
			return errors
		total = month.total
		if previous.is_empty():
			if months == 0 and (month.population != opening.population or month.homes != opening.homes
					or _canon_stocks(month.stocks_before) != _canon_stocks(opening.stocks) or month.development != opening.development):
				errors.append(label + ": first month does not start from the opening")
				return errors
		elif month.population != previous.population_after or _canon_stocks(month.stocks_before) != _canon_stocks(previous.stocks_after) \
				or month.development < previous.development:
			errors.append(label + ": does not follow the previous month")
			return errors
		previous = month
	return errors


static func _canon_stocks(stocks: Dictionary) -> String:
	return Wire.canonical_text(stocks, Rules.stocks_schema())


## Internal consistency of one row: its score recomputes exactly.
static func _row_errors(month: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	if month.food_supplied > month.food_required or month.heating_supplied > month.heating_required \
			or month.food_withheld > month.food_required:
		errors.append("supply above need")
		return errors
	if Policy.validate_stances(month.policy).size() > 0 or not Climate.SEVERITIES.has(month.weather):
		errors.append("invalid policies or weather")
		return errors
	var food := coverage_bp(month.food_supplied, month.food_required)
	var heating := coverage_bp(month.heating_supplied, month.heating_required)
	var shelter := shelter_bp(month.homes, month.population)
	var base: int = month.population + month.development if month.population > 0 else 0
	var pressure := Crises.pressure(month.index)
	var multiplier := multiplier_bp(pressure)
	var coverage := mini(food, mini(heating, shelter))
	var points := points_of(base, coverage, multiplier)
	if month.food_bp != food or month.heating_bp != heating or month.shelter_bp != shelter or month.base != base \
			or month.coverage_bp != coverage or month.pressure != pressure or month.multiplier_bp != multiplier or points < 0:
		errors.append("score facts do not recompute")
		return errors
	if month.points != (points if month.survived else 0):
		errors.append("points do not recompute")
		return errors
	if month.unrest_before > 100 or month.unrest_after > 100 or month.legitimacy_after > 100 or month.risk_bp > 5000:
		errors.append("political values out of range")
	return errors


# --- Forecast estimate ------------------------------------------------------------

## Points the current plan would earn if its Seal survives, from the exact
## forecast record at the open month index; {} without a forecast. Nothing
## about the overthrow roll or the next month's crises is known or used.
static func estimate(record: Dictionary, inputs: Dictionary, index: int) -> Dictionary:
	return score_facts(record, inputs, index)
