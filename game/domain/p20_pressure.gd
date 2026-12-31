class_name P20Pressure
extends RefCounted
## Every reader of World Pressure for a P20 slot, at its difficulty
## (domain/p20_difficulty.gd effective_pressure). Normal delegates to the
## existing P12/P13/P14 function unchanged (so a Normal slot is exactly a
## P19 slot); Hard repeats that function step for step with the effective
## pressure in place of P12Crises.pressure, and nothing else:
##   transition     crisis chance, severity and duration of the next month
##                  (P12Crises.transition: the same nine draws in the same
##                  order, record pressure_next = the effective pressure);
##   effect         the effect fixed at a crisis's start (P12Crises.effect_pct
##                  at the effective pressure of its start month);
##   validate       the duration range of an active crisis (P12 rule at the
##                  effective start pressure);
##   modifiers      the month's crisis modifiers (P12Crises.modifiers);
##   quotes         the market's crisis price and supply (P13Market.quotes,
##                  P14Market.quote through kept_pct);
##   views/outlook  what the player is shown.
## The P12 curves, caps and escalation steps are untouched; the pressure only
## arrives 25 % sooner on Hard.
const Difficulty := preload("res://domain/p20_difficulty.gd")
const Crises := preload("res://domain/p12_crises.gd")
const P8 := preload("res://domain/p8_crises.gd")
const Market := preload("res://domain/p13_market.gd")
const PlankMarket := preload("res://domain/p14_market.gd")
const Climate := preload("res://domain/p6_climate.gd")
const Wire := preload("res://domain/p4_wire.gd")


static func _normal(level: String) -> bool:
	return Difficulty.applied(level) == Difficulty.NORMAL


## The effective World Pressure a crisis started at.
static func start_pressure(level: String, crisis: Dictionary) -> int:
	return Difficulty.pressure_at(level, int(crisis["started"]))


static func crisis_effect_pct(level: String, crisis: Dictionary) -> int:
	if _normal(level):
		return Crises.crisis_effect_pct(crisis)
	return Crises.effect_pct(crisis["kind"], crisis["severity"], start_pressure(level, crisis))


static func _sorted(crises: Array) -> Array:
	var out := []
	for kind in Crises.KINDS:
		var crisis := P8.find_kind(crises, kind)
		if not crisis.is_empty():
			out.append(crisis.duplicate())
	return out


## P12Crises.validate_active at the level.
static func validate_active(level: String, active: Variant, index: int) -> Array[String]:
	if _normal(level):
		return Crises.validate_active(active, index)
	var errors: Array[String] = []
	if typeof(Wire.to_wire(active, Crises.crises_schema(), "crises", errors)) == TYPE_NIL:
		return errors
	var previous := -1
	for crisis in active:
		var order := Crises.KINDS.find(crisis["kind"])
		if order < 0 or order <= previous or not Crises.SEVERITIES.has(crisis["severity"]):
			errors.append("crises: unknown kind or severity, or not one of each in order")
			return errors
		previous = order
		var span := Crises.duration_range(crisis["kind"], start_pressure(level, crisis))
		if crisis["low"] != span[0] or crisis["high"] != span[1] or crisis["duration"] < span[0] or crisis["duration"] > span[1]:
			errors.append("crises.%s: duration outside the range of its kind" % crisis["kind"])
			return errors
		if not P8.is_active_at(crisis, index):
			errors.append("crises.%s: not active in this month" % crisis["kind"])
			return errors
	return errors


## P12Crises.modifiers at the level.
static func modifiers(level: String, climate_modifiers: Dictionary, active: Array) -> Dictionary:
	if _normal(level):
		return Crises.modifiers(climate_modifiers, active)
	var drought := P8.find_kind(active, "drought")
	var storms := P8.find_kind(active, "storms")
	var epidemic := P8.find_kind(active, "epidemic")
	return {
		"absent_pct": 0 if epidemic.is_empty() else crisis_effect_pct(level, epidemic),
		"food_crisis_pct": 100 if drought.is_empty() else crisis_effect_pct(level, drought),
		"food_output_pct": climate_modifiers["food_output_pct"],
		"heating_need_pct": climate_modifiers["heating_need_pct"],
		"wood_output_pct": 100 if storms.is_empty() else crisis_effect_pct(level, storms),
	}


## P12Crises.transition at the level: {crises (next opening), record}.
static func transition(level: String, active: Array, index: int, town: Variant, events: Variant, allow_new: bool) -> Dictionary:
	if _normal(level):
		return Crises.transition(active, index, town, events, allow_new)
	var continuing := []
	var ended := []
	for crisis in active:
		if index - int(crisis["started"]) + 1 >= int(crisis["duration"]):
			ended.append(crisis["kind"])
		else:
			continuing.append(crisis.duplicate())
	var next_index := index + 1
	var world := Difficulty.pressure_at(level, next_index)
	var season := Climate.season_kind(Climate.season_index(next_index))
	var opened := continuing.duplicate(true)
	var entries := []
	for kind in Crises.KINDS:
		var roll: int = events.next_int_range(0, Crises.ROLL_MAX)
		var severity_roll: int = events.next_int_range(0, Crises.ROLL_MAX)
		var duration_roll: int = events.next_int_range(0, Crises.ROLL_MAX)
		var reason := Crises.REASON_OPEN
		if P8.has_kind(continuing, kind):
			reason = Crises.REASON_ACTIVE
		elif ended.has(kind):
			reason = Crises.REASON_ENDED
		elif not allow_new:
			reason = Crises.REASON_SCENARIO
		elif opened.size() >= Crises.MAX_ACTIVE:
			reason = Crises.REASON_FULL
		var vulnerability := Crises.vulnerability_pct(kind, town)
		var weight: int = Crises.SEASON_WEIGHT[kind][season]
		var chance := Crises.chance_bp(kind, world, season, vulnerability) if reason == Crises.REASON_OPEN else 0
		var spawned := roll < chance
		var entry := {
			"chance_bp": chance, "duration": 0, "duration_roll": duration_roll, "kind": kind, "reason": reason, "roll": roll,
			"severity": Crises.NO_SEVERITY, "severity_roll": severity_roll, "spawned": spawned, "vulnerability_pct": vulnerability, "weight_pct": weight,
		}
		if spawned:
			var span := Crises.duration_range(kind, world)
			entry["severity"] = Crises.severity_for(world, severity_roll)
			entry["duration"] = Crises.duration_for(span, duration_roll)
			opened.append({"duration": entry["duration"], "high": span[1], "kind": kind, "low": span[0], "severity": entry["severity"],
				"started": next_index})
		entries.append(entry)
	var record := {"active": _sorted(active), "ended": ended, "generation": entries, "index": index, "pressure_next": world}
	return {"crises": _sorted(opened), "record": record}


## P12Crises.views at the level.
static func views(level: String, active: Array, index: int) -> Array:
	if _normal(level):
		return Crises.views(active, index)
	var out := []
	for crisis in _sorted(active):
		var span := P8.remaining_range(crisis, index)
		out.append({
			"kind": crisis["kind"], "label": Crises.LABELS[crisis["kind"]], "icon": Crises.ICONS[crisis["kind"]], "severity": crisis["severity"],
			"severity_label": Crises.SEVERITY_LABELS[crisis["severity"]], "effect_pct": crisis_effect_pct(level, crisis),
			"low": span[0], "high": span[1], "new": P8.months_passed(crisis, index) == 0,
		})
	return out


## P12Crises.outlook at the level.
@warning_ignore("integer_division")
static func outlook(level: String, index: int, town: Variant, allow_new: bool) -> Dictionary:
	if _normal(level):
		return Crises.outlook(index, town, allow_new)
	var out := Crises.outlook(index, town, allow_new)
	var world := Difficulty.pressure_at(level, index)
	var found := Crises.level(world)
	out["pressure"] = world
	out["level"] = found["id"]
	out["label"] = found["label"]
	out["text"] = found["text"]
	return out


## P13Market.kept_pct at the level.
static func kept_pct(level: String, good: String, crises: Array) -> int:
	if _normal(level):
		return Market.kept_pct(good, crises)
	if not Market.CRISIS_OF.has(good):
		return 100
	var crisis := P8.find_kind(crises, Market.CRISIS_OF[good])
	return 100 if crisis.is_empty() else crisis_effect_pct(level, crisis)


## P13Market.quotes at the level.
static func quotes(level: String, index: int, crises: Array, momentum: Dictionary) -> Dictionary:
	if _normal(level):
		return Market.quotes(index, crises, momentum)
	var season := Climate.season_kind(Climate.season_index(index))
	var out := {}
	for good in Market.GOODS:
		out[good] = Market.quote_of(good, season, kept_pct(level, good, crises), int(momentum[good]))
	return out


## P14Market.quote at the level.
static func plank_quote(level: String, index: int, crises: Array, momentum: int) -> Dictionary:
	if _normal(level):
		return PlankMarket.quote(index, crises, momentum)
	var season := Climate.season_kind(Climate.season_index(index))
	return PlankMarket.plank_quote(season, kept_pct(level, "wood", crises), momentum)
