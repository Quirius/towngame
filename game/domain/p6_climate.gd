class_name P6Climate
extends RefCounted
## Calendar and deterministic climate of a P6 seasonal run. Pure and
## stateless: no RNG stream, no storage, no clock and no UI.
##
## Calendar. Month index = year * 12 + (month of year - 1). A run's town month
## m (1-based, the unchanged P4 timeline) is month index origin + m - 1, so the
## date never enters P4 arithmetic, projects, objectives or save tokens. The
## year rolls at January. Seasons are temperate European: spring Mar-May,
## summer Jun-Aug, autumn Sep-Nov, winter Dec-Feb (December opens the winter
## that continues into the next year). Season index = floor((index + 1) / 3),
## its kind is SEASON_CYCLE[season index % 4] and the month's position in its
## season is (index + 1) % 3.
##
## Climate. Every season index has an outlook and every month a severity
## inside that outlook's band (BANDS):
##   mild -> mild or normal; typical -> mild, normal or severe;
##   harsh -> normal or severe.
## A season listed in the run's precommitted calendar ("fixed") uses its fixed
## outlook and three severities. Any other season uses the fixed 32-bit
## integer hash below of (seed, value, salt): outlook =
## OUTLOOK_DRAW[hash(seed, season index, 1) % 4] and severity =
## band[hash(seed, month index, 2) % band size]. Nothing depends on the plan,
## a reload, a retry or the wall clock: a month's weather is identical in its
## forecast, its Seal, its saved generation and every replay.
##
## Effects (exact fixed percentages, see P4Rules.validate_modifiers):
##   food job output % = FOOD_PCT[season][severity]
##     = season base (spring 100, summer 125, autumn 150, winter 50)
##       x severity (mild 6/5, normal 1, severe 4/5), always exact and positive
##   heating need %    = HEATING_PCT[season][severity]
##     summer 0; spring and autumn 50/100/150; winter 150/200/300
## Food per worker changes, the number of workers never does. Wood, stone and
## coin jobs and the food need are unchanged. PROVISIONAL values, not balance.

const WireScript := preload("res://domain/p4_wire.gd")

const MONTH_NAMES: Array[String] = ["January", "February", "March", "April", "May", "June", "July",
	"August", "September", "October", "November", "December"]
const SEASON_CYCLE: Array[String] = ["winter", "spring", "summer", "autumn"]
const SEASON_LABELS := {"spring": "Spring", "summer": "Summer", "autumn": "Autumn", "winter": "Winter"}
const SEVERITIES: Array[String] = ["mild", "normal", "severe"]
const SEVERITY_LABELS := {"mild": "Mild", "normal": "Normal", "severe": "Severe"}
const OUTLOOKS: Array[String] = ["mild", "typical", "harsh"]
const OUTLOOK_LABELS := {"mild": "Mild", "typical": "Typical", "harsh": "Harsh"}
const OUTLOOK_DRAW: Array[String] = ["mild", "typical", "typical", "harsh"]
const BANDS := {
	"mild": ["mild", "normal"],
	"typical": ["mild", "normal", "severe"],
	"harsh": ["normal", "severe"],
}
const FOOD_PCT := {
	"spring": {"mild": 120, "normal": 100, "severe": 80},
	"summer": {"mild": 150, "normal": 125, "severe": 100},
	"autumn": {"mild": 180, "normal": 150, "severe": 120},
	"winter": {"mild": 60, "normal": 50, "severe": 40},
}
const HEATING_PCT := {
	"spring": {"mild": 50, "normal": 100, "severe": 150},
	"summer": {"mild": 0, "normal": 0, "severe": 0},
	"autumn": {"mild": 50, "normal": 100, "severe": 150},
	"winter": {"mild": 150, "normal": 200, "severe": 300},
}

const MASK32 := 0xFFFFFFFF
const SEED_MAX := 0x7FFFFFFF
const INDEX_MIN := 12
## Year 99999 at most keeps every hash product far below 2^63.
const INDEX_MAX := 1200000
const MAX_FIXED := 8


# --- Persisted calendar ---------------------------------------------------------

## Precommitted calendar of a run: town month 1 is month index origin.
static func calendar_schema() -> Dictionary:
	return {"fixed": [{"months": ["id", 3], "outlook": "id", "season": "nat"}, MAX_FIXED], "origin": "nat", "seed": "nat"}


## Revealed climate of one month (current opening or a resolved month).
static func view_schema() -> Dictionary:
	return {
		"food_pct": "nat", "heating_pct": "nat", "index": "nat", "month": "nat", "next_outlook": "id",
		"next_season": "id", "outlook": "id", "season": "id", "season_index": "nat", "severity": "id", "year": "nat",
	}


static func validate_calendar(calendar: Variant) -> Array[String]:
	var errors: Array[String] = []
	if typeof(WireScript.to_wire(calendar, calendar_schema(), "calendar", errors)) == TYPE_NIL:
		return errors
	if calendar.origin < INDEX_MIN or calendar.origin > INDEX_MAX:
		errors.append("calendar.origin: must be %d..%d" % [INDEX_MIN, INDEX_MAX])
	if calendar.seed > SEED_MAX:
		errors.append("calendar.seed: above %d" % SEED_MAX)
	var previous := -1
	for entry in calendar.fixed:
		if entry.season <= previous:
			errors.append("calendar.fixed: seasons must be strictly increasing")
		previous = entry.season
		if not BANDS.has(entry.outlook) or entry.months.size() != 3:
			errors.append("calendar.fixed: unknown outlook or not three months")
			continue
		for severity in entry.months:
			if not (BANDS[entry.outlook] as Array).has(severity):
				errors.append("calendar.fixed: %s is outside the %s band" % [severity, entry.outlook])
	return errors


# --- Calendar -------------------------------------------------------------------

static func month_index(calendar: Dictionary, town_month: int) -> int:
	return calendar.origin + town_month - 1


@warning_ignore("integer_division")
static func year_of(index: int) -> int:
	return index / 12


static func month_of_year(index: int) -> int:
	return index % 12 + 1


@warning_ignore("integer_division")
static func season_index(index: int) -> int:
	return (index + 1) / 3


static func season_kind(season: int) -> String:
	return SEASON_CYCLE[season % 4]


## Calendar year in which the season starts (December for a winter).
@warning_ignore("integer_division")
static func season_year(season: int) -> int:
	return (season * 3 - 1) / 12


# --- Climate --------------------------------------------------------------------

## Fixed 32-bit integer mix; inputs are bounded so no product leaves int64.
static func mix(key: int, value: int, salt: int) -> int:
	var h := (key ^((value * 0x9E3779B1) & MASK32) ^ ((salt * 0x85EBCA77) & MASK32)) & MASK32
	h = ((h ^ (h >> 16)) * 0x45D9F3B) & MASK32
	h = ((h ^ (h >> 16)) * 0x45D9F3B) & MASK32
	return h ^ (h >> 16)


static func _fixed(calendar: Dictionary, season: int) -> Dictionary:
	for entry in calendar.fixed:
		if entry.season == season:
			return entry
	return {}


static func outlook_of(calendar: Dictionary, season: int) -> String:
	var fixed := _fixed(calendar, season)
	if not fixed.is_empty():
		return fixed.outlook
	return OUTLOOK_DRAW[mix(calendar.seed, season, 1) % OUTLOOK_DRAW.size()]


static func severity_of(calendar: Dictionary, index: int) -> String:
	var season := season_index(index)
	var fixed := _fixed(calendar, season)
	if not fixed.is_empty():
		return fixed.months[(index + 1) % 3]
	var band: Array = BANDS[outlook_of(calendar, season)]
	return band[mix(calendar.seed, index, 2) % band.size()]


## Revealed climate of town month m: exact weather and effects of that month
## and the broad outlook of the next season. {} when out of range.
static func view(calendar: Dictionary, town_month: int) -> Dictionary:
	var index := month_index(calendar, town_month)
	if town_month < 1 or index < INDEX_MIN or index > INDEX_MAX:
		return {}
	var season := season_index(index)
	var kind := season_kind(season)
	var severity := severity_of(calendar, index)
	return {
		"food_pct": FOOD_PCT[kind][severity], "heating_pct": HEATING_PCT[kind][severity], "index": index,
		"month": month_of_year(index), "next_outlook": outlook_of(calendar, season + 1),
		"next_season": season_kind(season + 1), "outlook": outlook_of(calendar, season), "season": kind,
		"season_index": season, "severity": severity, "year": year_of(index),
	}


## P4Rules modifiers of a revealed month.
static func modifiers(month_view: Dictionary) -> Dictionary:
	return {"food_output_pct": month_view.food_pct, "heating_need_pct": month_view.heating_pct}


# --- Labels ---------------------------------------------------------------------

static func date_label(month_view: Dictionary) -> String:
	return "%s %d" % [MONTH_NAMES[month_view.month - 1], month_view.year]


static func short_date(month_view: Dictionary) -> String:
	return "%s %d" % [MONTH_NAMES[month_view.month - 1].left(3), month_view.year]


## "Spring 1250" or "Winter 1250-51".
static func season_label(season: int) -> String:
	var kind := season_kind(season)
	var year := season_year(season)
	if kind == "winter":
		return "Winter %d–%02d" % [year, (year + 1) % 100]
	return "%s %d" % [SEASON_LABELS[kind], year]


## Broad, honest description of an outlook: the possible severities and the
## resulting ranges of effects, never one month's exact value.
static func outlook_text(outlook: String, kind: String) -> String:
	var band: Array = BANDS[outlook]
	var names := PackedStringArray()
	var food := []
	var heat := []
	for severity in band:
		names.append(SEVERITY_LABELS[severity].to_lower())
		food.append(FOOD_PCT[kind][severity])
		heat.append(HEATING_PCT[kind][severity])
	var listed := ", ".join(names.slice(0, names.size() - 1)) + " or " + names[names.size() - 1]
	var text := "%s: %s months" % [OUTLOOK_LABELS[outlook], listed]
	text += "; food work %s" % _range(food)
	text += ", no heating" if heat.max() == 0 else ", heating %s of the usual need" % _range(heat)
	return text


static func _range(values: Array) -> String:
	var low: int = values.min()
	var high: int = values.max()
	return "%d%%" % low if low == high else "%d–%d%%" % [low, high]
