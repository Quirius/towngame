class_name P7Politics
extends RefCounted
## P7 political stability rules (owner-approved P7 packet). Pure and
## deterministic: no storage, no clock, no UI. The only randomness is the
## single bounded political roll drawn by draw_roll() at an actual Seal.
##
## Two separate integer values, both 0..100 and neither the inverse of the
## other: Unrest (immediate anger) and Legitimacy (accumulated credibility).
## The political state label is derived from Unrest only for description; it
## is not a third value.
##
## Pressure, from the resolved P4 month record only (forecast and Seal read the
## identical record):
##   food fraction    = food unmet / food required          (0 when required 0)
##   heating fraction = heating unmet / heating required    (0 when required 0)
##   housing fraction = migration.overcrowded_by / migration.total_before
##     i.e. people beyond the supported places after this month's building
##     (units_after * residents_per_unit), divided by the month's population
##     before migration (0 when the population is 0).
##   Fractions are integer basis points (floor, 0..10000).
##   base     = (100 * food bp + 70 * heating bp + 55 * housing bp) / 100
##              in hundredths of an Unrest point (floor)
##   amplify  = 100 + 15 * min(streak_before, 6) percent in a hardship month,
##              where streak_before is the P4 hardship streak entering the
##              month (earlier consecutive hardship months; reset only by a
##              fully met month: food, heating and housing). 100 otherwise.
##   pressure = base * amplify / 100 (floor, hundredths)
##   target   = min(100, round half up(pressure / 100))
## Unrest moves toward the target by at most +10 or -6 per month (so it also
## recovers partially when some need is still unmet but the target is lower),
## then is clamped to 0..100. Legitimacy never enters the target.
##
## Legitimacy per month:
##   +1 when the month is fully supplied (no unmet food or heating, no
##      overcrowding) and no household resource was actually diverted;
##   -ceil(base / 25 points), clamped 1..4, in a hardship month whose
##      streak_before >= 1 (recurring hardship from its second month on);
##   -3 when a deliberate override actually diverted household food or wood
##      (needs.*.diverted_by_override > 0 in the record, not the flag alone);
##   clamped to 0..100.
##
## Overthrow risk in basis points (1 bp = 0.01 %), from the resulting values:
##   Unrest < 80 -> exactly 0 for every Legitimacy.
##   Unrest >= 80 -> base risk, piecewise linear through RISK_KNOTS with
##   round-half-up interpolation, times (400 - 3 * Legitimacy) / 400 rounded
##   half up, capped at RISK_CAP_BP (50 %). Anchors: U80 L20 = 50, U99 L0 =
##   3000, U100 L0 = 5000. High Legitimacy reduces but never removes the risk.
##
## Roll: one next_int_range(0, 9999) on the slot's political stream at every
## actual Seal, also when the risk is 0. roll < risk_bp is an overthrow. The
## forecast never draws. PROVISIONAL values, not balance.

const RngScript := preload("res://domain/deterministic_rng.gd")
const WireScript := preload("res://domain/p4_wire.gd")

const VALUE_MAX := 100
const SAFE_BELOW := 80
const BP_ONE := 10000
const WEIGHT_FOOD := 100
const WEIGHT_HEATING := 70
const WEIGHT_HOUSING := 55
const AMPLIFY_STEP_PCT := 15
const AMPLIFY_MONTHS := 6
const RISE_MAX := 10
const FALL_MAX := 6
const LEGITIMACY_GAIN := 1
const EROSION_MIN := 1
const EROSION_MAX := 4
const EROSION_STEP := 2500
const OVERRIDE_COST := 3
const RISK_KNOTS := [[80, 59], [85, 130], [90, 350], [95, 1000], [97, 1700], [99, 3000], [100, 5000]]
const RISK_CAP_BP := 5000
const ROLL_MAX := 9999
const STATES := [[25, "stable", "Stable"], [50, "strained", "Strained"], [80, "unstable", "Unstable"],
	[95, "volatile", "Volatile"], [101, "near_collapse", "Near collapse"]]


# --- Schemas --------------------------------------------------------------------

static func values_schema() -> Dictionary:
	return {"legitimacy": "nat", "unrest": "nat"}


## Resolved political month (also the shape of a forecast, without the roll).
static func record_schema() -> Dictionary:
	return {
		"amplify_pct": "nat", "base": "nat", "diverted": "nat", "food_bp": "nat", "food_required": "nat",
		"food_unmet": "nat", "fully_supplied": "bool", "heating_bp": "nat", "heating_required": "nat",
		"heating_unmet": "nat", "housing_bp": "nat", "legitimacy_after": "nat", "legitimacy_before": "nat",
		"legitimacy_erosion": "nat", "legitimacy_gain": "nat", "overcrowded": "nat", "override_cost": "nat",
		"overthrown": "bool", "population": "nat", "pressure": "nat", "risk_bp": "nat", "roll": "nat",
		"streak_before": "nat", "target": "nat", "unrest_after": "nat", "unrest_before": "nat",
	}


static func validate_values(values: Variant) -> Array[String]:
	var errors: Array[String] = []
	if typeof(WireScript.to_wire(values, values_schema(), "political", errors)) == TYPE_NIL:
		return errors
	for key in ["legitimacy", "unrest"]:
		if values[key] > VALUE_MAX:
			errors.append("political.%s: above %d" % [key, VALUE_MAX])
	return errors


# --- Pure rules -----------------------------------------------------------------

## floor(part * 10000 / whole) clamped to 0..10000; 0 when whole <= 0.
@warning_ignore("integer_division")
static func fraction_bp(part: int, whole: int) -> int:
	if whole <= 0 or part <= 0:
		return 0
	return mini(BP_ONE, part * BP_ONE / whole)


## Unrest after moving toward target by at most +RISE_MAX / -FALL_MAX.
static func step_unrest(unrest: int, target: int) -> int:
	var after := unrest
	if target > unrest:
		after = mini(target, unrest + RISE_MAX)
	elif target < unrest:
		after = maxi(target, unrest - FALL_MAX)
	return clampi(after, 0, VALUE_MAX)


## Piecewise-linear base risk (bp) at an Unrest of 80..100; 0 below 80.
@warning_ignore("integer_division")
static func base_risk_bp(unrest: int) -> int:
	if unrest < SAFE_BELOW:
		return 0
	var u := mini(unrest, VALUE_MAX)
	for i in RISK_KNOTS.size() - 1:
		var low: Array = RISK_KNOTS[i]
		var high: Array = RISK_KNOTS[i + 1]
		if u >= low[0] and u <= high[0]:
			var span: int = high[0] - low[0]
			return low[1] + ((high[1] - low[1]) * (u - low[0]) * 2 + span) / (2 * span)
	return RISK_KNOTS.back()[1]


## Overthrow risk in bp from the resulting Unrest and Legitimacy.
@warning_ignore("integer_division")
static func risk_bp(unrest: int, legitimacy: int) -> int:
	var base := base_risk_bp(unrest)
	if base == 0:
		return 0
	var l := clampi(legitimacy, 0, VALUE_MAX)
	return mini(RISK_CAP_BP, (base * (400 - 3 * l) + 200) / 400)


## Political month without the roll, from the values before the month and the
## resolved (or forecast) P4 month record. Forecast and Seal share it.
@warning_ignore("integer_division")
static func project(before: Dictionary, record: Dictionary) -> Dictionary:
	var food: Dictionary = record.needs.food
	var heating: Dictionary = record.needs.heating
	var migration: Dictionary = record.migration
	var food_bp := fraction_bp(food.unmet, food.required)
	var heating_bp := fraction_bp(heating.unmet, heating.required)
	var housing_bp := fraction_bp(migration.overcrowded_by, migration.total_before)
	var hardship: bool = food.unmet > 0 or heating.unmet > 0 or migration.overcrowded_by > 0
	var streak: int = migration.hardship_streak_before
	var base := (WEIGHT_FOOD * food_bp + WEIGHT_HEATING * heating_bp + WEIGHT_HOUSING * housing_bp) / 100
	var amplify := 100 + AMPLIFY_STEP_PCT * mini(streak, AMPLIFY_MONTHS) if hardship else 100
	var pressure := base * amplify / 100
	var target := mini(VALUE_MAX, (pressure + 50) / 100)
	var diverted: int = food.diverted_by_override + heating.diverted_by_override
	var gain := LEGITIMACY_GAIN if not hardship and diverted == 0 else 0
	var erosion := 0
	if hardship and streak >= 1:
		erosion = clampi((base + EROSION_STEP - 1) / EROSION_STEP, EROSION_MIN, EROSION_MAX)
	var cost := OVERRIDE_COST if diverted > 0 else 0
	var unrest_after := step_unrest(before.unrest, target)
	var legitimacy_after := clampi(before.legitimacy + gain - erosion - cost, 0, VALUE_MAX)
	return {
		"amplify_pct": amplify, "base": base, "diverted": diverted, "food_bp": food_bp,
		"food_required": food.required, "food_unmet": food.unmet, "fully_supplied": not hardship,
		"heating_bp": heating_bp, "heating_required": heating.required, "heating_unmet": heating.unmet,
		"housing_bp": housing_bp, "legitimacy_after": legitimacy_after, "legitimacy_before": before.legitimacy,
		"legitimacy_erosion": erosion, "legitimacy_gain": gain, "overcrowded": migration.overcrowded_by,
		"override_cost": cost, "overthrown": false, "population": migration.total_before, "pressure": pressure,
		"risk_bp": risk_bp(unrest_after, legitimacy_after), "roll": 0, "streak_before": streak,
		"target": target, "unrest_after": unrest_after, "unrest_before": before.unrest,
	}


## The single political roll of an actual Seal: exactly one bounded call on
## rng (advanced in place), uniform over 0..ROLL_MAX.
static func draw_roll(rng: RngScript) -> int:
	return rng.next_int_range(0, ROLL_MAX)


## Resolved political month: project() plus one roll from rng (advanced).
static func resolve(before: Dictionary, record: Dictionary, rng: RngScript) -> Dictionary:
	var month := project(before, record)
	month.roll = draw_roll(rng)
	month.overthrown = month.roll < month.risk_bp
	return month


## Values after a resolved or projected month.
static func values_after(month: Dictionary) -> Dictionary:
	return {"legitimacy": month.legitimacy_after, "unrest": month.unrest_after}


## A month counts toward recovery when it is safe (resulting Unrest < 80) and
## fully supplied (food, heating and housing), and no overthrow happened.
static func is_safe_supplied(month: Dictionary) -> bool:
	return not month.overthrown and month.fully_supplied and month.unrest_after < SAFE_BELOW


# --- Labels ---------------------------------------------------------------------

static func state_id(unrest: int) -> String:
	for entry in STATES:
		if unrest < entry[0]:
			return entry[1]
	return STATES.back()[1]


static func state_label(unrest: int) -> String:
	for entry in STATES:
		if unrest < entry[0]:
			return entry[2]
	return STATES.back()[2]


## "1.40%", "0.47%", "40.63%", "0%".
@warning_ignore("integer_division")
static func percent_text(bp: int) -> String:
	if bp == 0:
		return "0%"
	return "%d.%02d%%" % [bp / 100, bp % 100]
