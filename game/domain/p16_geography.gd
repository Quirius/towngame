class_name P16Geography
extends RefCounted
## Pure, versioned P16 starting-geography rules (owner-approved P16 packet,
## 0.16.0). Region identity {archetype, trait} is the only persisted input;
## every coefficient derives from the fixed tables below, never from a save.
## A dedicated PCG stream (STREAM) seeded by the run number draws the region
## once per run, so no political, climate or crisis draw is ever consumed and
## no geography draw happens in a month. docs/P16_STARTING_GEOGRAPHY.md is the
## player-facing statement of the same tables; every value is PROVISIONAL.
##
## All values are percentage POINT deltas from 100 (archetype + trait), each
## result clamped to PCT_MIN..PCT_MAX as a safety net (no combination of the
## tables reaches the clamp). Unrelated characteristics stay exactly 100.
##   production  healthy job output of the resource (after season, crisis and
##               irrigation, before the Legacy bonus and the storage caps),
##               with a per-resource carry of hundredths (integer, exact)
##   capacity    shared Market trade capacity (floor)
##   supply      import availability of a good's monthly quote (floor)
##   demand      export availability of a good's monthly quote (floor)
##   crisis      severity of a crisis: the harm (lost output or sick share)
##               is scaled, never its schedule, timing or duration
## The neutral region (archetype "neutral", trait "none") is a test fixture:
## every percentage is exactly 100, so a P16 month equals its P15 twin.
const RNG := preload("res://domain/deterministic_rng.gd")
const VERSION := 1
const RULES_ID := "p16_geography_v1"
const STREAM := 16017
const PCT_MIN := 75
const PCT_MAX := 125
const ARCHETYPES: Array[String] = ["plains", "uplands", "crossroads"]
## Fixed draw weights (equal): archetype first, then a trait of it.
const ARCHETYPE_WEIGHTS := {"plains": 1, "uplands": 1, "crossroads": 1}
const TRAITS := {
	"plains": ["rich_soil", "open_fields"],
	"uplands": ["dense_forest", "rocky_ridge"],
	"crossroads": ["river_port", "sheltered_bend"],
}
const TRAIT_WEIGHTS := {"rich_soil": 1, "open_fields": 1, "dense_forest": 1, "rocky_ridge": 1, "river_port": 1, "sheltered_bend": 1}
const RESOURCES: Array[String] = ["food", "stone", "wood"]
const GOODS: Array[String] = ["food", "planks", "stone", "wood"]
const CRISES: Array[String] = ["drought", "storms", "epidemic"]
const NEUTRAL_ARCHETYPE := "neutral"
const NEUTRAL_TRAIT := "none"
const CARRY_UNIT := 100
const LABELS := {
	"plains": "Fertile plains", "uplands": "Wooded uplands", "crossroads": "River crossroads",
	"rich_soil": "Rich soil", "open_fields": "Open fields", "dense_forest": "Dense forest",
	"rocky_ridge": "Rocky ridge", "river_port": "River port", "sheltered_bend": "Sheltered bend",
	"neutral": "Neutral test region", "none": "No trait",
}
const BLURBS := {
	"plains": "Deep loam and long furrows; dry summers bite hard.",
	"uplands": "Timber and quarry rock; far from the merchants' roads.",
	"crossroads": "Barges and carts meet here; storms come up the river.",
	"rich_soil": "Black earth: richer harvests, harder droughts.",
	"open_fields": "Open roads for carts, but no windbreak against storms.",
	"dense_forest": "Old-growth timber, but shaded, thin fields.",
	"rocky_ridge": "Good quarry stone on an exposed, storm-swept crest.",
	"river_port": "A busy wharf: more trade, more travellers' fevers.",
	"sheltered_bend": "A calm bend shelters from storms; the landing is narrow.",
}
const BASE := {
	"plains": {"production": {"food": 15, "wood": -10}, "capacity": 0, "supply": {"food": 15, "wood": -10}, "demand": {"food": 10},
		"crisis": {"drought": 20}},
	"uplands": {"production": {"food": -10, "stone": 15, "wood": 15}, "capacity": -20, "supply": {"food": -25}, "demand": {"stone": 10, "wood": 10},
		"crisis": {"drought": -10}},
	"crossroads": {"production": {"stone": -10}, "capacity": 20, "supply": {"food": 15, "planks": 15, "stone": 15, "wood": 15},
		"demand": {"food": 15, "planks": 15, "stone": 15, "wood": 15}, "crisis": {"epidemic": 10, "storms": 20}},
}
## Every trait has at least one advantage and one disadvantage.
const TRAIT := {
	"rich_soil": {"production": {"food": 10}, "crisis": {"drought": 5}},
	"open_fields": {"capacity": 10, "crisis": {"storms": 15}},
	"dense_forest": {"production": {"food": -5, "wood": 10}},
	"rocky_ridge": {"production": {"stone": 10}, "crisis": {"storms": 15}},
	"river_port": {"capacity": 5, "crisis": {"epidemic": 15}},
	"sheltered_bend": {"capacity": -10, "crisis": {"storms": -15}},
}


# --- Identity -----------------------------------------------------------------------

static func region(archetype: String, trait_id: String) -> Dictionary:
	return {"archetype": archetype, "trait": trait_id}


static func neutral() -> Dictionary:
	return region(NEUTRAL_ARCHETYPE, NEUTRAL_TRAIT)


static func is_neutral(data: Dictionary) -> bool:
	return data.get("archetype", "") == NEUTRAL_ARCHETYPE and data.get("trait", "") == NEUTRAL_TRAIT


## Every player region in the fixed display order (six combinations).
static func all_regions() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for a in ARCHETYPES:
		for t in TRAITS[a]:
			out.append(region(a, t))
	return out


static func region_key(data: Dictionary) -> String:
	return "%s:%s" % [data.get("archetype", ""), data.get("trait", "")]


static func _weighted(rng: Variant, ids: Array, weights: Dictionary) -> String:
	var total := 0
	for id in ids:
		total += int(weights[id])
	var roll: int = rng.next_int_range(0, total - 1)
	for id in ids:
		roll -= int(weights[id])
		if roll < 0:
			return str(id)
	return str(ids.back())


## The region of a run seed: two draws on the geography stream, nothing else.
static func generate(run_seed: int) -> Dictionary:
	var rng := RNG.from_seed(maxi(0, run_seed), STREAM)
	if rng == null:
		return {}
	var archetype := _weighted(rng, ARCHETYPES, ARCHETYPE_WEIGHTS)
	return region(archetype, _weighted(rng, TRAITS[archetype], TRAIT_WEIGHTS))


## The fixed region of P16 Normal run run_serial (stable seed derivation from
## the run number; a new run is a new number, so backing out never rerolls).
static func region_for_run(run_serial: int) -> Dictionary:
	return generate(run_serial)


static func valid_region(data: Variant, permit_neutral: bool = false) -> bool:
	if not data is Dictionary or (data as Dictionary).size() != 2 or not (data as Dictionary).has_all(["archetype", "trait"]):
		return false
	if not data["archetype"] is String or not data["trait"] is String:
		return false
	if permit_neutral and is_neutral(data):
		return true
	return TRAITS.has(data["archetype"]) and (TRAITS[data["archetype"]] as Array).has(data["trait"])


# --- Coefficients -------------------------------------------------------------------

static func _delta(data: Dictionary, category: String, key: String = "") -> int:
	if is_neutral(data):
		return 0
	var a: Dictionary = BASE.get(data.get("archetype", ""), {})
	var t: Dictionary = TRAIT.get(data.get("trait", ""), {})
	if key.is_empty():
		return int(a.get(category, 0)) + int(t.get(category, 0))
	var ad: Dictionary = a.get(category, {})
	var td: Dictionary = t.get(category, {})
	return int(ad.get(key, 0)) + int(td.get(key, 0))


static func production_pct(data: Dictionary, resource: String) -> int:
	return clampi(100 + _delta(data, "production", resource), PCT_MIN, PCT_MAX)


static func capacity_pct(data: Dictionary) -> int:
	return clampi(100 + _delta(data, "capacity"), PCT_MIN, PCT_MAX)


## side: "supply" (imports) or "demand" (exports).
static func availability_pct(data: Dictionary, side: String, good: String) -> int:
	return clampi(100 + _delta(data, side, good), PCT_MIN, PCT_MAX)


static func crisis_pct(data: Dictionary, kind: String) -> int:
	return clampi(100 + _delta(data, "crisis", kind), PCT_MIN, PCT_MAX)


## Every derived percentage of a region (the record's coefficient block).
static func coefficients(data: Dictionary) -> Dictionary:
	var production := {}
	for r in RESOURCES:
		production[r] = production_pct(data, r)
	var supply := {}
	var demand := {}
	for g in GOODS:
		supply[g] = availability_pct(data, "supply", g)
		demand[g] = availability_pct(data, "demand", g)
	var crisis := {}
	for k in CRISES:
		crisis[k] = crisis_pct(data, k)
	return {"capacity": capacity_pct(data), "crisis": crisis, "demand": demand, "production": production, "supply": supply}


# --- Scaling (integer, deterministic) -----------------------------------------------

## Regional output of one job: [made, carry_after] from the healthy output and
## the carry of hundredths entering the month. Exact for pct 100 (carry 0).
@warning_ignore("integer_division")
static func produce(amount: int, pct: int, carry: int) -> PackedInt64Array:
	if amount < 0 or pct < 0 or carry < 0 or carry >= CARRY_UNIT:
		return PackedInt64Array()
	var units := amount * pct + carry
	return PackedInt64Array([units / CARRY_UNIT, units % CARRY_UNIT])


## floor(value x pct / 100), never above cap.
@warning_ignore("integer_division")
static func scaled(value: int, pct: int, cap: int) -> int:
	return mini(cap, maxi(0, value) * pct / 100)


## Kept output % after a regional severity: the harm (100 - kept) is scaled
## and rounded half up; the result stays 1..100 (100 = no crisis).
@warning_ignore("integer_division")
static func adjusted_kept(data: Dictionary, kind: String, kept: int) -> int:
	if kept >= 100:
		return 100
	if crisis_pct(data, kind) == 100:
		return kept  # Exact identity for neutral and unrelated crisis kinds.
	return clampi(100 - ((100 - kept) * crisis_pct(data, kind) + 50) / 100, 1, 100)


## Sick share % after a regional severity, rounded half up (0 = no epidemic).
@warning_ignore("integer_division")
static func adjusted_sick(data: Dictionary, sick_pct: int) -> int:
	if sick_pct <= 0:
		return 0
	return clampi((sick_pct * crisis_pct(data, "epidemic") + 50) / 100, 0, 100)


## The crisis keys of a P8/P12 modifier set after the regional severity (all
## other keys unchanged). Drought scales the food loss, storms the wood loss,
## an epidemic the share of absent adults.
static func scale_crisis(data: Dictionary, modifiers: Dictionary) -> Dictionary:
	var out := modifiers.duplicate()
	if out.has("food_crisis_pct"):
		out["food_crisis_pct"] = adjusted_kept(data, "drought", int(out["food_crisis_pct"]))
	if out.has("wood_output_pct"):
		out["wood_output_pct"] = adjusted_kept(data, "storms", int(out["wood_output_pct"]))
	if out.has("absent_pct"):
		out["absent_pct"] = adjusted_sick(data, int(out["absent_pct"]))
	return out


# --- Views --------------------------------------------------------------------------

static func label(data: Dictionary) -> String:
	return "%s · %s" % [LABELS.get(data.get("archetype", ""), "?"), LABELS.get(data.get("trait", ""), "?")]


static func signed(delta: int) -> String:
	return ("+%d%%" % delta) if delta > 0 else ("%d%%" % delta)


## Short {icon, text, delta, good} rows of every non-neutral effect, pros
## then cons (icon ids are the shared ledger icons).
static func effect_rows(data: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var c := coefficients(data)
	for r in RESOURCES:
		var d: int = int(c["production"][r]) - 100
		if d != 0:
			rows.append({"icon": r, "kind": "production", "key": r, "text": "%s output %s" % [str(r).capitalize(), signed(d)], "delta": d, "good": d > 0})
	var cap: int = int(c["capacity"]) - 100
	if cap != 0:
		rows.append({"icon": "coin", "kind": "capacity", "key": "capacity", "text": "Trade capacity %s" % signed(cap), "delta": cap, "good": cap > 0})
	for side in ["supply", "demand"]:
		for g in GOODS:
			var d: int = int(c[side][g]) - 100
			if d != 0:
				var what := "imports" if side == "supply" else "buyers"
				rows.append({"icon": g, "kind": side, "key": g, "text": "%s %s %s" % [str(g).capitalize(), what, signed(d)], "delta": d, "good": d > 0})
	for k in CRISES:
		var d: int = int(c["crisis"][k]) - 100
		if d != 0:
			# A higher severity is a disadvantage.
			rows.append({"icon": "warning", "kind": "crisis", "key": k, "text": "%s harm %s" % [str(k).capitalize(), signed(d)], "delta": d, "good": d < 0})
	var pros: Array[Dictionary] = []
	var cons: Array[Dictionary] = []
	for row in rows:
		if row["good"]:
			pros.append(row)
		else:
			cons.append(row)
	pros.append_array(cons)
	return pros


## The compact reveal/overview of a region: labels, blurbs, coefficients and
## the pros and cons rows.
static func view(data: Dictionary) -> Dictionary:
	var rows := effect_rows(data)
	var pros := []
	var cons := []
	for row in rows:
		if row["good"]:
			pros.append(row)
		else:
			cons.append(row)
	return {"archetype": data.get("archetype", ""), "trait": data.get("trait", ""), "archetype_label": LABELS.get(data.get("archetype", ""), "?"),
		"trait_label": LABELS.get(data.get("trait", ""), "?"), "label": label(data), "blurb": BLURBS.get(data.get("archetype", ""), ""),
		"trait_blurb": BLURBS.get(data.get("trait", ""), ""), "coefficients": coefficients(data), "pros": pros, "cons": cons,
		"neutral": is_neutral(data)}
