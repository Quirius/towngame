class_name P18Cards
extends RefCounted
## Pure, versioned P18 milestone card rules (owner-approved P18 scope,
## 2026-12-28). One unified catalogue of building, upgrade, technology,
## reroll and fortune cards; the population milestones that offer them; the
## tier gates and odds; eligibility, weights and the deterministic draw; the
## card ledger and its replay. No storage, no UI, no month and no monthly
## random stream: docs/P18_MILESTONE_CARDS.md is the player-facing statement
## and every value is PROVISIONAL.
##
## Milestones. Offer k (k = 0, 1, ...) belongs to threshold T_k: T_0 is the
## opening population (the opening offer, shown before the first month) and
##   T_(k+1) = T_k + spacing(T_k, pace)
##   spacing(t, pace) = max(SPACING_MIN, base(t) - pace)
##   base(t) = 10 below 100, else min(20, 10 + 2 x floor(t / 100))
## so 10 to 100, 12 at 100-199, 14 at 200-299, 16 at 300-399 ... 20 at 500+.
## The peak is the highest closing population of a survived month (never of
## an overthrown one); each threshold up to the peak is offered once, in
## order, never again after a loss and recovery.
##
## Draw. Each hand comes from its own PCG32 stream (STREAM) seeded with
##   seed = run x 10^6 + offer index x 10 + hand number
## (hand 0 is the offer, hand h the h-th reroll), so it depends only on the
## run, the offer, the hand and the ledger before it: never on a month, a
## forecast, a preview or a reopen, and it never touches another stream.
##   Slot 1   a basic card (BASIC: always eligible) weighted; unseen in this
##            offer when possible.
##   Slots 2-3 a tier roll 0..99: < exceptional -> Exceptional, < exceptional +
##            advanced -> Advanced, else Common; then a weighted eligible card
##            of that tier, not in the hand and unseen in this offer; if none,
##            the next lower tier; only if no unseen card is left anywhere, a
##            seen card (same tier order).
## The hand is shown in catalogue order (no positional tell).
## Weight = card weight x (100 + region bonus + pick bonus) / 100: +25 when the
## card's affinity is one of the region's, +5 per earlier chosen card of the
## same affinity up to +25 (civic cards: no bonus). Affinities are visible
## tags count toward permanent Primary Specialization; no passive or score bonus.
const RNG := preload("res://domain/deterministic_rng.gd")
const Wire := preload("res://domain/p4_wire.gd")
const Prog := preload("res://domain/p18_progression.gd")
const Spec := preload("res://domain/p18_specialization.gd")

const VERSION := 1
const RULES_ID := "p18_cards_v1"
const STREAM := 18018
const SEED_RUN_FACTOR := 1000000
const SEED_OFFER_FACTOR := 10
const SERIAL_MAX := 999999
const HAND_SIZE := 3
## Offers per run (bounds the save; beyond it no further milestone is offered).
const HISTORY_MAX := 400
const STARTING_REROLLS := 1
const REROLL_HELD_MAX := 6
const HANDS_MAX := 7
const SPACING_BASE := 10
const SPACING_STEP := 2
const SPACING_MAX := 20
const SPACING_MIN := 6
const HOMES_PER_COTTAGE := 2
const HOMES_MAX := 100000
const BUILDING_MAX := 999999

const TIERS: Array[String] = ["common", "advanced", "exceptional"]
const TIER_LABELS := {"common": "Common", "advanced": "Advanced", "exceptional": "Exceptional"}
## A tier is offered only from a milestone of at least this population.
const TIER_GATES := {"common": 0, "advanced": 60, "exceptional": 120}
const BASE_ODDS := {"advanced": 20, "exceptional": 6}
const ODDS_CAP := {"advanced": 35, "exceptional": 12}
const FALLBACK := {"common": ["common"], "advanced": ["advanced", "common"], "exceptional": ["exceptional", "advanced", "common"]}

const TYPES: Array[String] = ["building", "upgrade", "homes", "technology", "reroll", "fortune"]
const AFFINITIES: Array[String] = ["agriculture", "civic", "forestry", "mining", "preparedness", "trade_craft"]
const AFFINITY_LABELS := {"agriculture": "Agricultural", "civic": "Civic", "forestry": "Forestry", "mining": "Mining",
	"preparedness": "Preparedness", "trade_craft": "Trading & crafting"}
## Affinities a region favours: its archetype's and its trait's.
const REGION_AFFINITY := {
	"plains": ["agriculture"], "uplands": ["forestry", "mining"], "crossroads": ["trade_craft"],
	"rich_soil": ["agriculture"], "open_fields": ["trade_craft"], "dense_forest": ["forestry"], "rocky_ridge": ["mining"],
	"river_port": ["trade_craft"], "sheltered_bend": ["preparedness"],
}
const REGION_BONUS_PCT := 25
const PICK_BONUS_PCT := 5
const PICK_BONUS_MAX := 25

## Building counters the cards raise (the P15 kinds without the Scholar's Hall).
const BUILDING_KINDS: Array[String] = ["farm", "granary", "granary_upgrade", "infirmary", "irrigation_works", "logging_camp", "market",
	"market_upgrade", "quarry", "sawmill", "stockyard"]
## One per building: the upgrade kind and the building it improves.
const UPGRADE_BASES := {"granary_upgrade": "granary", "irrigation_works": "farm", "market_upgrade": "market"}

## The catalogue in display and draw order. max 0 = repeatable.
const CATALOGUE := [
	{"id": "farm", "tier": "common", "type": "building", "kind": "farm", "affinity": "agriculture", "weight": 10, "basic": true, "max": 0},
	{"id": "logging_camp", "tier": "common", "type": "building", "kind": "logging_camp", "affinity": "forestry", "weight": 10, "basic": true, "max": 0},
	{"id": "quarry", "tier": "common", "type": "building", "kind": "quarry", "affinity": "mining", "weight": 10, "basic": true, "max": 0},
	{"id": "granary", "tier": "common", "type": "building", "kind": "granary", "affinity": "agriculture", "weight": 10, "basic": true, "max": 0},
	{"id": "stockyard", "tier": "common", "type": "building", "kind": "stockyard", "affinity": "preparedness", "weight": 10, "basic": true, "max": 0},
	{"id": "market", "tier": "common", "type": "building", "kind": "market", "affinity": "trade_craft", "weight": 10, "basic": true, "max": 0},
	{"id": "cottages", "tier": "common", "type": "homes", "kind": "none", "affinity": "preparedness", "weight": 10, "basic": true, "max": 0},
	{"id": "sawmill", "tier": "common", "type": "building", "kind": "sawmill", "affinity": "trade_craft", "weight": 8, "basic": false, "max": 3},
	{"id": "timber_framing", "tier": "common", "type": "technology", "kind": "none", "affinity": "forestry", "weight": 8, "basic": false, "max": 1},
	{"id": "rubble_footings", "tier": "common", "type": "technology", "kind": "none", "affinity": "mining", "weight": 8, "basic": false, "max": 1},
	{"id": "root_cellars", "tier": "common", "type": "technology", "kind": "none", "affinity": "preparedness", "weight": 8, "basic": false, "max": 1},
	{"id": "surveyors", "tier": "common", "type": "reroll", "kind": "none", "affinity": "civic", "weight": 6, "basic": false, "max": 2},
	{"id": "market_upgrade", "tier": "advanced", "type": "upgrade", "kind": "market_upgrade", "affinity": "trade_craft", "weight": 8, "basic": false, "max": 0},
	{"id": "irrigation_works", "tier": "advanced", "type": "upgrade", "kind": "irrigation_works", "affinity": "agriculture", "weight": 8, "basic": false, "max": 0},
	{"id": "granary_upgrade", "tier": "advanced", "type": "upgrade", "kind": "granary_upgrade", "affinity": "preparedness", "weight": 8, "basic": false, "max": 0},
	{"id": "infirmary", "tier": "advanced", "type": "building", "kind": "infirmary", "affinity": "preparedness", "weight": 8, "basic": false, "max": 3},
	{"id": "crop_rotation", "tier": "advanced", "type": "technology", "kind": "none", "affinity": "agriculture", "weight": 8, "basic": false, "max": 1},
	{"id": "felling_saws", "tier": "advanced", "type": "technology", "kind": "none", "affinity": "forestry", "weight": 8, "basic": false, "max": 1},
	{"id": "masons_guild", "tier": "advanced", "type": "technology", "kind": "none", "affinity": "mining", "weight": 8, "basic": false, "max": 1},
	{"id": "toll_charter", "tier": "advanced", "type": "technology", "kind": "none", "affinity": "trade_craft", "weight": 8, "basic": false, "max": 1},
	{"id": "builders_guild", "tier": "advanced", "type": "technology", "kind": "none", "affinity": "preparedness", "weight": 8, "basic": false, "max": 1},
	{"id": "patronage", "tier": "advanced", "type": "fortune", "kind": "none", "affinity": "civic", "weight": 6, "basic": false, "max": 1},
	{"id": "irrigation_canals", "tier": "exceptional", "type": "technology", "kind": "none", "affinity": "agriculture", "weight": 6, "basic": false, "max": 1},
	{"id": "coppice_rights", "tier": "exceptional", "type": "technology", "kind": "none", "affinity": "forestry", "weight": 6, "basic": false, "max": 1},
	{"id": "deep_quarries", "tier": "exceptional", "type": "technology", "kind": "none", "affinity": "mining", "weight": 6, "basic": false, "max": 1},
	{"id": "master_millwright", "tier": "exceptional", "type": "technology", "kind": "none", "affinity": "trade_craft", "weight": 6, "basic": false, "max": 1},
	{"id": "merchant_league", "tier": "exceptional", "type": "technology", "kind": "none", "affinity": "trade_craft", "weight": 6, "basic": false, "max": 1},
	{"id": "granary_vaults", "tier": "exceptional", "type": "technology", "kind": "none", "affinity": "preparedness", "weight": 6, "basic": false, "max": 1},
	{"id": "field_hospital", "tier": "exceptional", "type": "technology", "kind": "none", "affinity": "preparedness", "weight": 6, "basic": false, "max": 1},
	{"id": "royal_charter", "tier": "exceptional", "type": "reroll", "kind": "none", "affinity": "civic", "weight": 4, "basic": false, "max": 1},
	{"id": "field_boundaries", "tier": "common", "type": "technology", "kind": "none", "affinity": "agriculture", "weight": 8, "basic": false, "max": 1, "specialization": 1},
	{"id": "harvest_sheds", "tier": "advanced", "type": "technology", "kind": "none", "affinity": "agriculture", "weight": 6, "basic": false, "max": 1, "specialization": 2},
	{"id": "water_meadows", "tier": "exceptional", "type": "technology", "kind": "none", "affinity": "agriculture", "weight": 6, "basic": false, "max": 1, "specialization": 3},
	{"id": "woodland_survey", "tier": "common", "type": "technology", "kind": "none", "affinity": "forestry", "weight": 8, "basic": false, "max": 1, "specialization": 1},
	{"id": "forest_stewardship", "tier": "advanced", "type": "technology", "kind": "none", "affinity": "forestry", "weight": 6, "basic": false, "max": 1, "specialization": 2},
	{"id": "foresters_guild", "tier": "exceptional", "type": "technology", "kind": "none", "affinity": "forestry", "weight": 6, "basic": false, "max": 1, "specialization": 3},
	{"id": "vein_survey", "tier": "common", "type": "technology", "kind": "none", "affinity": "mining", "weight": 8, "basic": false, "max": 1, "specialization": 1},
	{"id": "quarry_teams", "tier": "advanced", "type": "technology", "kind": "none", "affinity": "mining", "weight": 6, "basic": false, "max": 1, "specialization": 2},
	{"id": "stonecutters_guild", "tier": "exceptional", "type": "technology", "kind": "none", "affinity": "mining", "weight": 6, "basic": false, "max": 1, "specialization": 3},
	{"id": "merchant_charter", "tier": "common", "type": "technology", "kind": "none", "affinity": "trade_craft", "weight": 8, "basic": false, "max": 1, "specialization": 1},
	{"id": "caravan_yard", "tier": "advanced", "type": "technology", "kind": "none", "affinity": "trade_craft", "weight": 6, "basic": false, "max": 1, "specialization": 2},
	{"id": "regional_fair", "tier": "exceptional", "type": "technology", "kind": "none", "affinity": "trade_craft", "weight": 6, "basic": false, "max": 1, "specialization": 3},
	{"id": "shelterbelts", "tier": "advanced", "type": "technology", "kind": "none", "affinity": "agriculture", "weight": 6, "basic": false, "max": 1, "hybrid": ["agriculture", "forestry"]},
	{"id": "stone_granaries", "tier": "advanced", "type": "technology", "kind": "none", "affinity": "mining", "weight": 6, "basic": false, "max": 1, "hybrid": ["agriculture", "mining"]},
	{"id": "grain_exchange", "tier": "advanced", "type": "technology", "kind": "none", "affinity": "agriculture", "weight": 6, "basic": false, "max": 1, "hybrid": ["agriculture", "trade_craft"]},
	{"id": "timbered_quarries", "tier": "advanced", "type": "technology", "kind": "none", "affinity": "forestry", "weight": 6, "basic": false, "max": 1, "hybrid": ["forestry", "mining"]},
	{"id": "timber_merchants", "tier": "advanced", "type": "technology", "kind": "none", "affinity": "trade_craft", "weight": 6, "basic": false, "max": 1, "hybrid": ["forestry", "trade_craft"]},
	{"id": "masons_exchange", "tier": "advanced", "type": "technology", "kind": "none", "affinity": "trade_craft", "weight": 6, "basic": false, "max": 1, "hybrid": ["mining", "trade_craft"]},
]

## Permanent town-wide rules: [input path ..., signed delta] on the town's
## fixture inputs (P18Rules.inputs_for applies them in catalogue order).
const TECH_EFFECTS := {
	"timber_framing": [["housing_unit_cost", "wood", -1]],
	"rubble_footings": [["housing_unit_cost", "stone", -1]],
	"root_cellars": [["storage_base", "food", 50]],
	"crop_rotation": [["project_kinds", "farm", "capacity_bonus", 2]],
	"felling_saws": [["project_kinds", "logging_camp", "capacity_bonus", 2]],
	"masons_guild": [["housing_workers_per_unit", -1]],
	"toll_charter": [["market", "base_capacity", 4]],
	"builders_guild": [["housing_max_units_per_month", 1]],
	"irrigation_canals": [["research", "irrigation_places", 4]],
	"coppice_rights": [["project_kinds", "logging_camp", "capacity_bonus", 3]],
	"deep_quarries": [["project_kinds", "quarry", "capacity_bonus", 3]],
	"master_millwright": [["works", "mill_rate", 1]],
	"merchant_league": [["market", "capacity_bonus", 3]],
	"granary_vaults": [["project_kinds", "granary", "storage_bonus", "food", 50]],
	"field_hospital": [["research", "infirmary_relief", 1]],
	"field_boundaries": [["job_capacity", "food", 5]],
	"harvest_sheds": [["project_kinds", "farm", "capacity_bonus", 1], ["project_kinds", "granary", "storage_bonus", "food", 40]],
	"water_meadows": [["research", "irrigation_places", 4], ["project_kinds", "farm", "capacity_bonus", 2]],
	"woodland_survey": [["job_capacity", "wood", 5]],
	"forest_stewardship": [["project_kinds", "logging_camp", "capacity_bonus", 2], ["project_kinds", "stockyard", "storage_bonus", "wood", 30]],
	"foresters_guild": [["project_kinds", "logging_camp", "capacity_bonus", 3], ["storage_base", "wood", 60]],
	"vein_survey": [["job_capacity", "stone", 5]],
	"quarry_teams": [["project_kinds", "quarry", "capacity_bonus", 2], ["project_kinds", "stockyard", "storage_bonus", "stone", 30]],
	"stonecutters_guild": [["project_kinds", "quarry", "capacity_bonus", 3], ["storage_base", "stone", 60]],
	"merchant_charter": [["market", "base_capacity", 3]],
	"caravan_yard": [["market", "capacity_bonus", 2], ["works", "plank_storage_bonus", 10]],
	"regional_fair": [["market", "capacity_bonus", 3], ["works", "upgrade_capacity_bonus", 2]],
	"shelterbelts": [["project_kinds", "farm", "capacity_bonus", 1], ["project_kinds", "logging_camp", "capacity_bonus", 1]],
	"stone_granaries": [["project_kinds", "granary", "storage_bonus", "food", 40], ["project_kinds", "quarry", "capacity_bonus", 1]],
	"grain_exchange": [["market", "capacity_bonus", 2], ["storage_base", "food", 30]],
	"timbered_quarries": [["project_kinds", "logging_camp", "capacity_bonus", 1], ["project_kinds", "quarry", "capacity_bonus", 2]],
	"timber_merchants": [["works", "mill_jobs", 1], ["market", "capacity_bonus", 2]],
	"masons_exchange": [["project_kinds", "quarry", "capacity_bonus", 2], ["market", "capacity_bonus", 2]],
}
const REROLL_AMOUNT := {"surveyors": 1, "royal_charter": 2}
const FORTUNE_ODDS := {"patronage": {"advanced": 4, "exceptional": 2}}

const LABELS := {
	"farm": "Farm", "logging_camp": "Logging camp", "quarry": "Quarry", "granary": "Granary", "stockyard": "Stockyard", "market": "Market",
	"cottages": "Cottage row", "sawmill": "Sawmill", "timber_framing": "Timber framing", "rubble_footings": "Rubble footings",
	"root_cellars": "Root cellars", "surveyors": "Surveyors' report", "market_upgrade": "Market upgrade", "irrigation_works": "Irrigation works",
	"granary_upgrade": "Granary upgrade", "infirmary": "Infirmary", "crop_rotation": "Crop rotation", "felling_saws": "Felling saws",
	"masons_guild": "Masons' guild", "toll_charter": "Toll charter", "builders_guild": "Builders' guild", "patronage": "Patronage",
	"irrigation_canals": "Irrigation canals", "coppice_rights": "Coppice rights", "deep_quarries": "Deep quarries",
	"master_millwright": "Master millwright", "merchant_league": "Merchant league", "granary_vaults": "Granary vaults",
	"field_hospital": "Field hospital", "royal_charter": "Royal charter",
	"field_boundaries": "Field boundaries",
	"harvest_sheds": "Harvest sheds",
	"water_meadows": "Water meadows",
	"woodland_survey": "Woodland survey",
	"forest_stewardship": "Forest stewardship",
	"foresters_guild": "Foresters guild",
	"vein_survey": "Vein survey",
	"quarry_teams": "Quarry teams",
	"stonecutters_guild": "Stonecutters guild",
	"merchant_charter": "Merchant charter",
	"caravan_yard": "Caravan yard",
	"regional_fair": "Regional fair",
	"shelterbelts": "Shelterbelts",
	"stone_granaries": "Stone-lined granaries",
	"grain_exchange": "Grain exchange",
	"timbered_quarries": "Timbered quarries",
	"timber_merchants": "Timber merchants",
	"masons_exchange": "Masons exchange",
}
const TEXT := {
	"timber_framing": "Every new home needs 1 Wood less.",
	"rubble_footings": "Every new home needs 1 Stone less.",
	"root_cellars": "+50 Food storage.",
	"surveyors": "+1 reroll.",
	"crop_rotation": "Every Farm opens 2 more Food places.",
	"felling_saws": "Every Logging camp opens 2 more Wood places.",
	"masons_guild": "Every new home needs 1 builder less.",
	"toll_charter": "+4 base trade capacity (before the region).",
	"builders_guild": "Up to 1 more home is built each month.",
	"patronage": "+4 pp Advanced and +2 pp Exceptional card odds (gated, capped).",
	"irrigation_canals": "Every Irrigation works shields 4 more Food places from drought.",
	"coppice_rights": "Every Logging camp opens 3 more Wood places.",
	"deep_quarries": "Every Quarry opens 3 more Stone places.",
	"master_millwright": "Every Sawmill worker mills 1 more Plank.",
	"merchant_league": "Every Market adds 3 more trade capacity.",
	"granary_vaults": "Every Granary stores 50 more Food.",
	"field_hospital": "Every Infirmary relieves 1 more sick adult.",
	"royal_charter": "+2 rerolls.",
	"field_boundaries": "+5 base Food job places.",
	"harvest_sheds": "Each Farm +1 Food place; each Granary +40 Food storage.",
	"water_meadows": "Each Irrigation works protects 4 more places; each Farm +2 places.",
	"woodland_survey": "+5 base Wood job places.",
	"forest_stewardship": "Each Logging camp +2 Wood places; each Stockyard +30 Wood storage.",
	"foresters_guild": "Each Logging camp +3 Wood places; +60 base Wood storage.",
	"vein_survey": "+5 base Stone job places.",
	"quarry_teams": "Each Quarry +2 Stone places; each Stockyard +30 Stone storage.",
	"stonecutters_guild": "Each Quarry +3 Stone places; +60 base Stone storage.",
	"merchant_charter": "+3 base trade capacity.",
	"caravan_yard": "Each Market +2 trade capacity; each Stockyard +10 Plank storage.",
	"regional_fair": "Each Market +3 trade capacity; each upgraded Market +2 more.",
	"shelterbelts": "Each Farm +1 Food place; each Logging camp +1 Wood place.",
	"stone_granaries": "Each Granary +40 Food storage; each Quarry +1 Stone place.",
	"grain_exchange": "Each Market +2 trade capacity; +30 base Food storage.",
	"timbered_quarries": "Each Logging camp +1 Wood place; each Quarry +2 Stone places.",
	"timber_merchants": "Each Sawmill +1 job place; each Market +2 trade capacity.",
	"masons_exchange": "Each Quarry +2 Stone places; each Market +2 trade capacity.",
}


# --- Catalogue ---------------------------------------------------------------------

static func card_ids() -> Array[String]:
	var out: Array[String] = []
	for c in CATALOGUE:
		out.append(str(c["id"]))
	return out


static func card(id: String) -> Dictionary:
	for c in CATALOGUE:
		if c["id"] == id:
			return c
	return {}


static func is_card(id: Variant) -> bool:
	return typeof(id) == TYPE_STRING and not card(id).is_empty()


static func basic_ids() -> Array[String]:
	var out: Array[String] = []
	for c in CATALOGUE:
		if c["basic"]:
			out.append(str(c["id"]))
	return out


## ids in catalogue order.
static func ordered(ids: Array) -> Array:
	var out := []
	for c in CATALOGUE:
		if ids.has(c["id"]):
			out.append(c["id"])
	return out


static func technology_ids() -> Array[String]:
	var out: Array[String] = []
	for c in CATALOGUE:
		if c["type"] == "technology":
			out.append(str(c["id"]))
	return out


# --- Milestones ---------------------------------------------------------------------

@warning_ignore("integer_division")
static func base_spacing(threshold: int) -> int:
	if threshold < 100:
		return SPACING_BASE
	return mini(SPACING_MAX, SPACING_BASE + SPACING_STEP * (threshold / 100))


static func spacing(threshold: int, pace: int) -> int:
	return maxi(SPACING_MIN, base_spacing(threshold) - pace * Prog.PACE_PER_RANK)


## T_0 .. T_(count - 1).
static func thresholds(origin: int, pace: int, count: int) -> Array:
	var out := []
	var t := origin
	for i in count:
		out.append(t)
		t += spacing(t, pace)
	return out


static func threshold_at(index: int, origin: int, pace: int) -> int:
	var t := origin
	for i in index:
		t += spacing(t, pace)
	return t


# --- Tiers, eligibility and weights -------------------------------------------------

## The Advanced and Exceptional odds (percent) of a hand at milestone
## threshold: base + Fortune ranks + fortune cards, capped; 0 below the gate.
static func tier_odds(threshold: int, ledger: Dictionary, progression: Dictionary) -> Dictionary:
	var fortune: int = progression.get("fortune", 0)
	var adv := 0
	var exc := 0
	if threshold >= int(TIER_GATES["advanced"]):
		adv = mini(int(ODDS_CAP["advanced"]), int(BASE_ODDS["advanced"]) + fortune * Prog.FORTUNE_ADVANCED_PER_RANK + int(ledger["odds"]["advanced"]))
	if threshold >= int(TIER_GATES["exceptional"]):
		exc = mini(int(ODDS_CAP["exceptional"]), int(BASE_ODDS["exceptional"]) + fortune * Prog.FORTUNE_EXCEPTIONAL_PER_RANK
			+ int(ledger["odds"]["exceptional"]))
	return {"advanced": adv, "exceptional": exc}


static func tier_of_roll(roll: int, odds: Dictionary) -> String:
	if roll < int(odds["exceptional"]):
		return "exceptional"
	if roll < int(odds["exceptional"]) + int(odds["advanced"]):
		return "advanced"
	return "common"


static func _blocker_of(c: Dictionary, ledger: Dictionary, threshold: int) -> String:
	var id: String = c["id"]
	var state: Dictionary = ledger["specialization"]
	if c.has("specialization") and not Spec.exclusive_eligible(state, c["affinity"], int(c["specialization"])):
		return "Requires %s specialization tier %d" % [AFFINITY_LABELS[c["affinity"]], c["specialization"]]
	if c.has("hybrid"):
		var pair: Array = c["hybrid"]
		if not Spec.hybrid_eligible(state, ledger["affinity"], str(pair[0]), str(pair[1])):
			return "Requires either primary identity and 3 points in the other: %s + %s" % [AFFINITY_LABELS[pair[0]], AFFINITY_LABELS[pair[1]]]
	if threshold < int(TIER_GATES[c["tier"]]):
		return "%s cards are offered from %d residents" % [TIER_LABELS[c["tier"]], TIER_GATES[c["tier"]]]
	if int(c["max"]) > 0 and int(ledger["claims"][id]) >= int(c["max"]):
		return "%s can be claimed %d time(s) per run" % [LABELS[id], c["max"]]
	match c["type"]:
		"building":
			if int(ledger["built"][c["kind"]]) >= BUILDING_MAX:
				return "no more %s can be built" % LABELS[id]
		"homes":
			if int(ledger["homes"]) + HOMES_PER_COTTAGE > HOMES_MAX:
				return "no more homes can be granted"
		"upgrade":
			var base: String = UPGRADE_BASES[c["kind"]]
			if int(ledger["built"][base]) <= int(ledger["built"][c["kind"]]):
				return "%s needs a %s without one" % [LABELS[id], LABELS[base]]
		"technology":
			if (ledger["technologies"] as Array).has(id):
				return "%s is already known" % LABELS[id]
		"reroll":
			if int(ledger["rerolls"]) + int(REROLL_AMOUNT[id]) > REROLL_HELD_MAX:
				return "at most %d rerolls can be held" % REROLL_HELD_MAX
	return ""


## Why card id cannot be offered with ledger at milestone threshold ("" =
## eligible).
static func blocker(id: String, ledger: Dictionary, threshold: int) -> String:
	var c := card(id)
	if c.is_empty():
		return "unknown card '%s'" % id
	return _blocker_of(c, ledger, threshold)


static func region_affinities(region: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for key in [str(region.get("archetype", "")), str(region.get("trait", ""))]:
		for a in REGION_AFFINITY.get(key, []):
			if not out.has(a):
				out.append(str(a))
	return out


## Weight bonus in percent (0..REGION_BONUS_PCT + PICK_BONUS_MAX).
static func bonus_pct(c: Dictionary, ledger: Dictionary, affinities: Array) -> int:
	var aff: String = c["affinity"]
	if aff == "civic":
		return 0
	var bonus := REGION_BONUS_PCT if affinities.has(aff) else 0
	return bonus + mini(PICK_BONUS_MAX, PICK_BONUS_PCT * int(ledger["affinity"][aff]))


static func weight_of(c: Dictionary, ledger: Dictionary, affinities: Array) -> int:
	return int(c["weight"]) * (100 + bonus_pct(c, ledger, affinities))


# --- Draw ---------------------------------------------------------------------------

static func draw_seed(serial: int, index: int, hand_no: int) -> int:
	return serial * SEED_RUN_FACTOR + index * SEED_OFFER_FACTOR + hand_no


## Eligible cards in catalogue order: the basic cards (basic_only) or the
## cards of tier, none of exclude.
static func _pool(basic_only: bool, tier: String, ledger: Dictionary, threshold: int, exclude: Array) -> Array:
	var out := []
	for c in CATALOGUE:
		if basic_only and not c["basic"]:
			continue
		if not basic_only and c["tier"] != tier:
			continue
		if exclude.has(c["id"]) or not _blocker_of(c, ledger, threshold).is_empty():
			continue
		out.append(c)
	return out


static func _weighted(rng: Variant, pool: Array, ledger: Dictionary, affinities: Array) -> String:
	var total := 0
	for c in pool:
		total += weight_of(c, ledger, affinities)
	var roll: int = rng.next_int_range(0, total - 1)
	for c in pool:
		roll -= weight_of(c, ledger, affinities)
		if roll < 0:
			return str(c["id"])
	return str(pool.back()["id"])


## The three cards of hand hand_no of offer index (catalogue order); [] when
## the arguments are out of range. seen: every card of the earlier hands of
## the same offer.
static func guaranteed_card(ledger: Dictionary, threshold: int) -> String:
	var state: Dictionary = ledger["specialization"]
	if int(state["guarantee"]) == 0:
		return ""
	for c in CATALOGUE:
		if int(c.get("specialization", 0)) == int(state["guarantee"]) and c["affinity"] == state["primary"] and _blocker_of(c, ledger, threshold).is_empty():
			return str(c["id"])
	return ""


static func draw_hand(serial: int, index: int, hand_no: int, threshold: int, ledger: Dictionary, region: Dictionary, progression: Dictionary,
		seen: Array) -> Array:
	if serial < 1 or serial > SERIAL_MAX or index < 0 or index >= HISTORY_MAX or hand_no < 0 or hand_no >= HANDS_MAX:
		return []
	var rng := RNG.from_seed(draw_seed(serial, index, hand_no), STREAM)
	if rng == null:
		return []
	var affinities := region_affinities(region)
	var odds := tier_odds(threshold, ledger, progression)
	var hand := []
	var basics := _pool(true, "", ledger, threshold, seen)
	if basics.is_empty():
		basics = _pool(true, "", ledger, threshold, [])
	if basics.is_empty():
		return []
	hand.append(_weighted(rng, basics, ledger, affinities))
	var guaranteed := guaranteed_card(ledger, threshold)
	if not guaranteed.is_empty():
		hand.append(guaranteed)
	for s in range(hand.size(), HAND_SIZE):
		var tier := tier_of_roll(rng.next_int_range(0, 99), odds)
		var pick := ""
		for allow_seen in [false, true]:
			for t in FALLBACK[tier]:
				var exclude: Array = hand.duplicate()
				if not allow_seen:
					exclude.append_array(seen)
				var pool := _pool(false, str(t), ledger, threshold, exclude)
				if not pool.is_empty():
					pick = _weighted(rng, pool, ledger, affinities)
					break
			if not pick.is_empty():
				break
		if pick.is_empty():
			return []
		hand.append(pick)
	return ordered(hand)


# --- Ledger -------------------------------------------------------------------------

static func ledger_schema() -> Dictionary:
	var affinity := {}
	for a in AFFINITIES:
		affinity[a] = "nat"
	var built := {}
	for k in BUILDING_KINDS:
		built[k] = "nat"
	var claims := {}
	for id in card_ids():
		claims[id] = "nat"
	return {"affinity": affinity, "built": built, "claims": claims, "homes": "nat", "odds": {"advanced": "nat", "exceptional": "nat"},
		"rerolls": "nat", "technologies": "id_set", "specialization": Spec.schema()}


## The ledger of a run before any card: the starting rerolls only.
static func empty_ledger(progression: Dictionary) -> Dictionary:
	var affinity := {}
	for a in AFFINITIES:
		affinity[a] = 0
	var built := {}
	for k in BUILDING_KINDS:
		built[k] = 0
	var claims := {}
	for id in card_ids():
		claims[id] = 0
	var rerolls := mini(REROLL_HELD_MAX, STARTING_REROLLS + int(progression.get("rerolls", 0)) * Prog.REROLLS_PER_RANK)
	return {"affinity": affinity, "built": built, "claims": claims, "homes": 0, "odds": {"advanced": 0, "exceptional": 0}, "rerolls": rerolls,
		"technologies": [], "specialization": Spec.empty()}


## {ledger, target} after claiming card id. target: the ordinal of the new
## building (building cards) or of the building an upgrade improves (the
## lowest-numbered one without it); 0 otherwise.
static func apply(ledger: Dictionary, id: String, guarantee_delivered: bool = false) -> Dictionary:
	var out: Dictionary = ledger.duplicate(true)
	var c := card(id)
	var target := 0
	match c["type"]:
		"building", "upgrade":
			target = int(out["built"][c["kind"]]) + 1
			out["built"][c["kind"]] = target
		"homes":
			out["homes"] = int(out["homes"]) + HOMES_PER_COTTAGE
		"technology":
			var techs: Array = out["technologies"]
			techs.append(id)
			techs.sort()
		"reroll":
			out["rerolls"] = int(out["rerolls"]) + int(REROLL_AMOUNT[id])
		"fortune":
			for tier in ["advanced", "exceptional"]:
				out["odds"][tier] = int(out["odds"][tier]) + int(FORTUNE_ODDS[id][tier])
	out["claims"][id] = int(out["claims"][id]) + 1
	out["affinity"][c["affinity"]] = int(out["affinity"][c["affinity"]]) + 1
	out["specialization"] = Spec.after_claim(out["specialization"], out["affinity"], str(c["affinity"]), guarantee_delivered)
	return {"ledger": out, "target": target}


# --- The card block of a slot -------------------------------------------------------

static func offer_schema() -> Dictionary:
	return {"hands": ["id_seq", HANDS_MAX], "index": "nat", "month": "nat", "threshold": "nat"}


static func entry_schema() -> Dictionary:
	var schema := offer_schema()
	schema["chosen"] = "id"
	schema["target"] = "nat"
	return schema


## history: resolved offers in order; offer: the pending offer (0 or 1);
## queue: thresholds reached and not yet offered; peak; next_threshold (the
## next unallocated one); progression: the run's snapshot; ledger.
static func block_schema() -> Dictionary:
	return {"history": [entry_schema(), HISTORY_MAX], "ledger": ledger_schema(), "next_threshold": "nat", "offer": [offer_schema(), 1],
		"peak": "nat", "progression": Prog.ranks_schema(), "queue": ["nat", HISTORY_MAX], "rules": "id"}


static func _new_offer(serial: int, region: Dictionary, block: Dictionary, index: int, threshold: int, month: int) -> Dictionary:
	var hand := draw_hand(serial, index, 0, threshold, block["ledger"], region, block["progression"], [])
	if hand.is_empty():
		return {}
	return {"hands": [hand], "index": index, "month": month, "threshold": threshold}


## The block of a new run: the opening offer (threshold = opening
## population, month 1) drawn at once, so it is saved before it is shown.
static func open_block(serial: int, region: Dictionary, progression: Dictionary, origin: int) -> Dictionary:
	var block := {"history": [], "ledger": empty_ledger(progression), "next_threshold": origin + spacing(origin, int(progression.get("pace", 0))),
		"offer": [], "peak": origin, "progression": progression.duplicate(), "queue": [], "rules": RULES_ID}
	var offer := _new_offer(serial, region, block, 0, origin, 1)
	if offer.is_empty():
		return {}
	block["offer"] = [offer]
	return block


static func pending(block: Dictionary) -> Dictionary:
	var offer: Array = block.get("offer", [])
	return offer[0] if not offer.is_empty() else {}


static func allocated(block: Dictionary) -> int:
	return (block["history"] as Array).size() + (block["offer"] as Array).size() + (block["queue"] as Array).size()


## Card commits (one generation each): every choice and every reroll.
static func commits(block: Dictionary) -> int:
	var count: int = (block["history"] as Array).size()
	for e in block["history"]:
		count += (e["hands"] as Array).size() - 1
	for o in block["offer"]:
		count += (o["hands"] as Array).size() - 1
	return count


## The block after a survived month closing at population_after: the peak,
## every newly reached threshold queued in order and, if none is pending, the
## next offer drawn for month (the new open month). {} on failure.
static func after_month(block: Dictionary, serial: int, region: Dictionary, population_after: int, month: int) -> Dictionary:
	var out: Dictionary = block.duplicate(true)
	out["peak"] = maxi(int(out["peak"]), population_after)
	var pace: int = out["progression"]["pace"]
	var count := allocated(out)
	var queue: Array = out["queue"]
	while count < HISTORY_MAX and int(out["next_threshold"]) <= int(out["peak"]):
		var t: int = out["next_threshold"]
		queue.append(t)
		out["next_threshold"] = t + spacing(t, pace)
		count += 1
	if (out["offer"] as Array).is_empty() and not queue.is_empty():
		var t: int = queue.pop_front()
		var offer := _new_offer(serial, region, out, (out["history"] as Array).size(), t, month)
		if offer.is_empty():
			return {}
		out["offer"] = [offer]
	return out


## {block, entry} after choosing card_id from the current hand of the
## pending offer; the next queued threshold (if any) is drawn at once for
## month. {} with errors when there is no offer or the card is not offered.
static func choose(block: Dictionary, serial: int, region: Dictionary, card_id: String, month: int, errors: Array[String]) -> Dictionary:
	var offer := pending(block)
	if offer.is_empty():
		errors.append("cards: no milestone card is waiting")
		return {}
	var hand: Array = (offer["hands"] as Array).back()
	if not hand.has(card_id):
		errors.append("cards: '%s' is not in the current hand" % card_id)
		return {}
	var reason := blocker(card_id, block["ledger"], offer["threshold"])
	if not reason.is_empty():
		errors.append("cards: " + reason)
		return {}
	var guaranteed := guaranteed_card(block["ledger"], int(offer["threshold"]))
	var applied := apply(block["ledger"], card_id, not guaranteed.is_empty() and hand.has(guaranteed))
	var out: Dictionary = block.duplicate(true)
	var entry: Dictionary = offer.duplicate(true)
	entry["chosen"] = card_id
	entry["target"] = applied["target"]
	out["ledger"] = applied["ledger"]
	(out["history"] as Array).append(entry)
	out["offer"] = []
	var queue: Array = out["queue"]
	if not queue.is_empty():
		var t: int = queue.pop_front()
		var next := _new_offer(serial, region, out, (out["history"] as Array).size(), t, month)
		if next.is_empty():
			errors.append("cards: the next offer cannot be drawn")
			return {}
		out["offer"] = [next]
	return {"block": out, "entry": entry}


## The block after spending one reroll on the pending offer: a whole new
## hand (seen cards avoided where the pool allows). {} with errors.
static func reroll(block: Dictionary, serial: int, region: Dictionary, errors: Array[String]) -> Dictionary:
	var offer := pending(block)
	if offer.is_empty():
		errors.append("cards: no milestone card is waiting")
		return {}
	if int(block["ledger"]["rerolls"]) < 1:
		errors.append("cards: no reroll is left")
		return {}
	var hands: Array = offer["hands"]
	if hands.size() >= HANDS_MAX:
		errors.append("cards: this offer cannot be rerolled again")
		return {}
	var out: Dictionary = block.duplicate(true)
	out["ledger"]["rerolls"] = int(out["ledger"]["rerolls"]) - 1
	var seen := []
	for h in hands:
		for id in h:
			if not seen.has(id):
				seen.append(id)
	var hand := draw_hand(serial, offer["index"], hands.size(), offer["threshold"], out["ledger"], region, out["progression"], seen)
	if hand.is_empty():
		errors.append("cards: the new hand cannot be drawn")
		return {}
	(out["offer"][0]["hands"] as Array).append(hand)
	return out


# --- Validation by replay -----------------------------------------------------------

static func same(a: Variant, b: Variant) -> bool:
	return JSON.stringify(a, "", true) == JSON.stringify(b, "", true)


## Replays the hands of one offer from ledger: [ledger after its rerolls] or
## [] with errors.
static func _replay_hands(offer: Dictionary, index: int, threshold: int, serial: int, region: Dictionary, progression: Dictionary,
		ledger: Dictionary, label: String, errors: Array[String]) -> Array:
	if int(offer["index"]) != index or int(offer["threshold"]) != threshold:
		errors.append("%s: offer %d belongs to threshold %d" % [label, index, threshold])
		return []
	var hands: Array = offer["hands"]
	if hands.is_empty():
		errors.append("%s: an offer has at least one hand" % label)
		return []
	var now: Dictionary = ledger.duplicate(true)
	var seen := []
	for h in hands.size():
		if h > 0:
			if int(now["rerolls"]) < 1:
				errors.append("%s: a reroll without a reroll left" % label)
				return []
			now["rerolls"] = int(now["rerolls"]) - 1
		var expected := draw_hand(serial, index, h, threshold, now, region, progression, seen)
		if expected.is_empty() or not same(expected, hands[h]):
			errors.append("%s: hand %d is not the run's draw" % [label, h])
			return []
		for id in hands[h]:
			if not seen.has(id):
				seen.append(id)
	return [now]


## Problems of a card block (empty = consistent): its structure, every hand
## redrawn from the run, every choice applied in order (the ledger is the
## replay's), the thresholds, the queue, the peak bounds and the months.
static func validate_block(block: Variant, serial: int, region: Dictionary, origin: int) -> Array[String]:
	var errors: Array[String] = []
	if typeof(Wire.to_wire(block, block_schema(), "cards", errors)) == TYPE_NIL:
		return errors
	if block["rules"] != RULES_ID:
		errors.append("cards: unknown rules '%s'" % block["rules"])
		return errors
	errors.append_array(Prog.validate_ranks(block["progression"]))
	if not errors.is_empty():
		return errors
	var progression: Dictionary = block["progression"]
	var history: Array = block["history"]
	var offers: Array = block["offer"]
	var queue: Array = block["queue"]
	var count := allocated(block)
	if count < 1 or count > HISTORY_MAX:
		errors.append("cards: %d milestones allocated (1..%d)" % [count, HISTORY_MAX])
		return errors
	if offers.is_empty() and not queue.is_empty():
		errors.append("cards: a queued milestone without a pending offer")
		return errors
	var ts := thresholds(origin, int(progression["pace"]), count + 1)
	var ledger := empty_ledger(progression)
	var last_month := 0
	for i in history.size():
		var e: Dictionary = history[i]
		var label := "cards.history[%d]" % i
		var month: int = e["month"]
		if (i == 0 and month != 1) or (i > 0 and (month < 2 or month < last_month)):
			errors.append(label + ": offered in the wrong month")
			return errors
		last_month = month
		var replay := _replay_hands(e, i, ts[i], serial, region, progression, ledger, label, errors)
		if replay.is_empty():
			return errors
		ledger = replay[0]
		var chosen: String = e["chosen"]
		var hand: Array = (e["hands"] as Array).back()
		if not hand.has(chosen) or not blocker(chosen, ledger, ts[i]).is_empty():
			errors.append(label + ": the chosen card was not offered")
			return errors
		var guaranteed := guaranteed_card(ledger, int(ts[i]))
		var applied := apply(ledger, chosen, not guaranteed.is_empty() and hand.has(guaranteed))
		if int(applied["target"]) != int(e["target"]):
			errors.append(label + ": the card's building is not the next one")
			return errors
		ledger = applied["ledger"]
	if not offers.is_empty():
		var o: Dictionary = offers[0]
		var index := history.size()
		var month: int = o["month"]
		if (index == 0 and month != 1) or (index > 0 and (month < 2 or month < last_month)):
			errors.append("cards.offer: offered in the wrong month")
			return errors
		var replay := _replay_hands(o, index, ts[index], serial, region, progression, ledger, "cards.offer", errors)
		if replay.is_empty():
			return errors
		ledger = replay[0]
	for j in queue.size():
		if int(queue[j]) != int(ts[history.size() + offers.size() + j]):
			errors.append("cards.queue: milestones out of order")
			return errors
	if int(block["next_threshold"]) != int(ts[count]):
		errors.append("cards.next_threshold: not the next milestone")
		return errors
	var peak: int = block["peak"]
	if peak < origin or (count >= 2 and int(ts[count - 1]) > peak) or (peak >= int(block["next_threshold"]) and count < HISTORY_MAX):
		errors.append("cards.peak: %d does not fit the milestones reached" % peak)
		return errors
	if not same(ledger, block["ledger"]):
		errors.append("cards.ledger: does not follow from the choices")
	return errors


# --- Views --------------------------------------------------------------------------

## One line of what card id does now (inputs: the town's current inputs).
static func describe(id: String, inputs: Dictionary, ledger: Dictionary) -> String:
	var kinds: Dictionary = inputs["project_kinds"]
	match id:
		"farm":
			return "+%d Food job places." % kinds["farm"]["capacity_bonus"]
		"logging_camp":
			return "+%d Wood job places." % kinds["logging_camp"]["capacity_bonus"]
		"quarry":
			return "+%d Stone job places." % kinds["quarry"]["capacity_bonus"]
		"granary":
			return "+%d Food storage." % kinds["granary"]["storage_bonus"]["food"]
		"stockyard":
			return "+%d Stone, +%d Wood and +%d Plank storage." % [kinds["stockyard"]["storage_bonus"]["stone"], kinds["stockyard"]["storage_bonus"]["wood"],
				inputs["works"]["plank_storage_bonus"]]
		"market":
			return "+%d trade capacity (before the region)." % inputs["market"]["capacity_bonus"]
		"cottages":
			return "+%d homes at once (%d residents)." % [HOMES_PER_COTTAGE, HOMES_PER_COTTAGE * int(inputs["residents_per_unit"])]
		"sawmill":
			return "+%d Sawmill places (up to %d Planks a month)." % [inputs["works"]["mill_jobs"], int(inputs["works"]["mill_jobs"]) * int(inputs["works"]["mill_rate"])]
		"infirmary":
			return "In an epidemic, up to %d fewer sick adults." % inputs["research"]["infirmary_relief"]
		"market_upgrade":
			return "Market #%d: +%d trade capacity." % [int(ledger["built"]["market_upgrade"]) + 1, inputs["works"]["upgrade_capacity_bonus"]]
		"irrigation_works":
			return "Farm #%d: %d Food places shielded from drought." % [int(ledger["built"]["irrigation_works"]) + 1, inputs["research"]["irrigation_places"]]
		"granary_upgrade":
			return "Granary #%d: +%d Food storage." % [int(ledger["built"]["granary_upgrade"]) + 1, inputs["research"]["granary_upgrade_food"]]
	return str(TEXT.get(id, ""))


## The card faces of the pending offer and its controls (empty when none).
static func offer_view(block: Dictionary, inputs: Dictionary, region: Dictionary) -> Dictionary:
	var offer := pending(block)
	if offer.is_empty():
		return {}
	var ledger: Dictionary = block["ledger"]
	var affinities := region_affinities(region)
	var faces := []
	for id in (offer["hands"] as Array).back():
		var c := card(id)
		faces.append({"affinity": c["affinity"], "affinity_label": AFFINITY_LABELS[c["affinity"]], "basic": c["basic"], "id": id,
			"label": LABELS[id], "region_favoured": affinities.has(c["affinity"]), "text": describe(id, inputs, ledger), "tier": c["tier"],
			"tier_label": TIER_LABELS[c["tier"]], "type": c["type"]})
	var hands: Array = offer["hands"]
	return {"cards": faces, "hand": hands.size() - 1, "index": offer["index"], "month": offer["month"], "odds": tier_odds(offer["threshold"], ledger,
		block["progression"]), "queued": (block["queue"] as Array).size(), "can_reroll": int(ledger["rerolls"]) >= 1 and hands.size() < HANDS_MAX,
		"rerolls": ledger["rerolls"], "threshold": offer["threshold"]}
