class_name P16State
extends "res://domain/p15_state.gd"
## One P16 slot: the P15 slot fields (calendar, politics, crises, policies,
## run, Chronicle, Legacy snapshot, P12 score block, research and treasury)
## over a P16Town, under its own format towngame.p16_slot, so it never reads,
## writes or reinterprets a P1-P15 save.
##
## The region of a run is fixed by its identity and checked on every load:
##   normal     P16 Normal: exactly the P15 Normal opening (March 1250, the
##              same calendar, political stream (42, 54) and P12 event stream
##              (1250, 12)) in the region P16Geography.region_for_run(serial)
##              (its own geography stream; no monthly stream is touched). The
##              opening slot, region included, is written before the region
##              is shown; a new run is a new number (abandonment), so backing
##              out or reopening never rerolls. Real P16 profile.
##   geography  Timber Road challenge (practice, no LP): Wooded uplands ·
##              Dense forest, June 1256, 40 people (30 adults: 8 Food, 4
##              Stone, 6 Wood) in 10 full homes, 4 Coin, 2 Food, 10 Stone, 16
##              Wood, one Market, immigration closed, full rations, normal
##              taxes, a normal summer, no crises. Goal: seal June to August
##              with food and heating fully met, export at least 40 Wood and
##              Stone in total and close August with Coin >= 30. Verified
##              route (docs/P16_STARTING_GEOGRAPHY.md): Food 9, Stone 8, Wood 8,
##              Wood and Stone export orders, then seal three months.
## A neutral fixture (neutral_fixture, never saved: the codec rejects it on
## its own round trip) plays exactly like P15 Normal for the parity tests.
const P16TownScript := preload("res://domain/p16_town.gd")
const P16R := preload("res://domain/p16_rules.gd")
const Geo := preload("res://domain/p16_geography.gd")

const P16_FORMAT := "towngame.p16_slot"
const P16_SCHEMA_VERSION := "1"
const P16_SLOTS := {"normal": "Normal", "geography": "Timber Road"}
const P16_PROFILES := {"normal": "normal", "geography": "challenge"}
const CHALLENGE_REGION := {"archetype": "uplands", "trait": "dense_forest"}
const CHALLENGE_ORIGIN := 1256 * 12 + 5
const CHALLENGE_MONTHS := 3
const CHALLENGE_EXPORTS := 40
const CHALLENGE_COIN := 30
const P16_STATUSES := {"normal": ["active", "overthrown"], "geography": ["active", "complete", "failed", "overthrown"]}
const CHALLENGE_OBJECTIVE_SCHEMA := {"coin": "int", "exported": "nat", "met": "nat", "status": "id"}

## Test-only neutral region (never persisted; a decoded slot is never one).
var neutral_fixture := false


## Fixed opening of run run_serial of slot key at slot generation token with
## the profile's ranks (Normal only; the challenge has none).
static func open_p16(key: String, token: int, run_serial: int, ranks: Dictionary) -> P16State:
	var talents: Dictionary = ranks.duplicate() if key == "normal" else Legacy.empty_ranks()
	var base := P11State.open_run(str(P16_PROFILES.get(key, "normal")), token, run_serial, talents)
	var state := P16State.new()
	state._copy_chronicle(base)
	state.profile = base.profile
	state.talents = talents
	state.carry = Legacy.zero_carry()
	state.carry_before = Legacy.zero_carry()
	state.prepared = 0
	state.scenario = key
	state.run_id = "p16-" + key
	state.town = P16TownScript.make_p16_opening(region_of_run(key, run_serial))
	state.town.run_id = state.run_id
	state.town.stocks["food"] += Legacy.start_food(talents)
	state.crises = []
	state.crisis = {}
	state.events = RngScript.from_seed(CrisisRules.EVENT_SEED, CrisisRules.EVENT_STREAM)
	state.score = ScoreRules.empty_block()
	state.objective = {"met": 0, "status": "active"} if key == "normal" else {"coin": 4, "exported": 0, "met": 0, "status": "active"}
	if key == "geography":
		var summer := Climate.season_index(CHALLENGE_ORIGIN)
		state.calendar = {"origin": CHALLENGE_ORIGIN, "seed": 1256, "fixed": [
			{"season": summer, "outlook": "typical", "months": ["normal", "normal", "normal"]},
			{"season": summer + 1, "outlook": "typical", "months": ["normal", "normal", "normal"]},
		]}
		var town: Variant = state.town
		town.stocks = {"coin": 4, "food": 2, "stone": 10, "wood": 16}
		town.population = {"adults": 30, "children": 8, "elderly": 2}
		town.housing_units = 10
		town.assignments = {"food": 8, "stone": 4, "wood": 6}
		town.buildings["market"] = 1
		town.works["founded"]["market"] = 1
		state.political = {"legitimacy": 50, "unrest": 20}
		state.policy = {"immigration": "closed", "rationing": "full", "taxation": "normal"}
		state.memory = Policy.default_memory()
		state.eligible = Policy.open_eligibility(CHALLENGE_ORIGIN)
	return state


## The region every run of key and run number must hold.
static func region_of_run(key: String, run_serial: int) -> Dictionary:
	return CHALLENGE_REGION.duplicate() if key == "geography" else Geo.region_for_run(run_serial)


## A neutral copy of slot for the P15 parity tests (never saved).
static func neutral_copy(slot: P16State) -> P16State:
	var copy := slot.duplicate_state() as P16State
	copy.neutral_fixture = true
	copy.town.geography = P16R.default_geography(Geo.neutral())
	return copy


func duplicate_state() -> P6State:
	var copy := P16State.new()
	copy._copy_chronicle(self)
	copy.profile = profile
	copy.talents = talents.duplicate()
	copy.carry = carry.duplicate()
	copy.carry_before = carry_before.duplicate()
	copy.prepared = prepared
	copy.score = score.duplicate(true)
	copy.neutral_fixture = neutral_fixture
	return copy


func run_name() -> String:
	return run_name_of(slot_key, serial) if scenario == "normal" else "geography_run_%06d" % serial


func is_challenge() -> bool:
	return scenario == "geography"


func expected_region() -> Dictionary:
	return Geo.neutral() if neutral_fixture else region_of_run(scenario, serial)


func region() -> Dictionary:
	return town.region() if town != null else {}


## The P12 crisis modifiers of the open month WITHOUT the region (what the
## simulation receives; it applies the regional severity once).
func base_crisis_modifiers() -> Dictionary:
	return super.crisis_modifiers()


## The crisis modifiers of the open month with the regional severity (views,
## effects and previews).
func crisis_modifiers() -> Dictionary:
	var base := base_crisis_modifiers()
	return Geo.scale_crisis(region(), base) if not base.is_empty() else {}


static func allows_new_crises_p16(key: String) -> bool:
	return key == "normal"


static func objective_schema_p16(key: String) -> Dictionary:
	return CHALLENGE_OBJECTIVE_SCHEMA if key == "geography" else OBJECTIVE_SCHEMA


## The objective after a sealed month (the challenge only; Normal keeps {met
## 0, status active} until an overthrow). The challenge fails at once on a
## month with unmet food or heating; after its last month it is complete when
## at least CHALLENGE_EXPORTS Wood and Stone were sold and the treasury closes
## at or above CHALLENGE_COIN.
static func advance_p16_objective(key: String, before: Dictionary, month: Dictionary, record: Dictionary) -> Dictionary:
	var result := before.duplicate(true)
	if before["status"] != "active":
		return result
	if month["overthrown"]:
		result["status"] = "overthrown"
		return result
	if key != "geography":
		return result
	result["exported"] = int(before["exported"]) + int(record["ledger"]["wood"]["market_sold"]) + int(record["ledger"]["stone"]["market_sold"])
	result["coin"] = int(record["ledger"]["coin"]["closing"])
	if int(record["needs"]["food"]["unmet"]) > 0 or int(record["needs"]["heating"]["unmet"]) > 0:
		result["status"] = "failed"
		return result
	result["met"] = int(before["met"]) + 1
	if int(result["met"]) >= CHALLENGE_MONTHS:
		var done: bool = int(result["exported"]) >= CHALLENGE_EXPORTS and int(result["coin"]) >= CHALLENGE_COIN
		result["status"] = "complete" if done else "failed"
	return result


# --- Canonical form --------------------------------------------------------------

func to_dict_checked(errors: Array[String]) -> Dictionary:
	var objective_schema := objective_schema_p16(scenario)
	var data := {
		"calendar": Wire.to_wire(calendar, Climate.calendar_schema(), "calendar", errors),
		"chronicle": Wire.to_wire(chronicle, P15ScoreRules.rows_schema(), "chronicle", errors),
		"crises": Wire.to_wire(crises, CrisisRules.crises_schema(), "crises", errors),
		"crisis": _or_null(crisis, CrisisRules.record_schema(), "crisis", errors),
		"eligible": Wire.to_wire(eligible, Policy.eligible_schema(), "eligible", errors),
		"events": events.to_dict() if events != null else null,
		"folded": Wire.to_wire(folded, Chronicle.folded_schema(), "folded", errors),
		"format": P16_FORMAT,
		"generation": str(generation),
		"legacy": Wire.to_wire(legacy_block(), Legacy.block_schema(), "legacy", errors),
		"memory": Wire.to_wire(memory, Policy.memory_schema(), "memory", errors),
		"objective": Wire.to_wire(objective, objective_schema, "objective", errors),
		"policy": Wire.to_wire(policy, Policy.stances_schema(), "policy", errors),
		"policy_record": _or_null(policy_record, Policy.record_schema(), "policy_record", errors),
		"political": Wire.to_wire(political, Politics.values_schema(), "political", errors),
		"politics": _or_null(politics, P15PoliticsRules.politics_schema(), "politics", errors),
		"previous": _or_null(previous, objective_schema, "previous", errors),
		"profile": profile,
		"rng": rng.to_dict() if rng != null else null,
		"run": Wire.to_wire({"serial": serial, "started": started}, RUN_SCHEMA, "run", errors),
		"run_id": run_id,
		"scenario": scenario,
		"schema_version": P16_SCHEMA_VERSION,
		"score": Wire.to_wire(score, ScoreRules.block_schema(), "score", errors),
		"slot_key": slot_key,
		"status": status,
		"total": Wire.to_wire(total, "nat", "total", errors),
		"town": town.to_dict() if town != null else null,
	}
	for key in data:
		if typeof(data[key]) == TYPE_NIL and not OPTIONAL_KEYS.has(key):
			errors.append("p16_slot: %s is missing or malformed" % key)
	return data if errors.is_empty() else {}


## Strict inverse of to_dict_checked() followed by validate(); null with errors.
static func decode_p16(data: Variant, errors: Array[String]) -> P16State:
	if typeof(data) != TYPE_DICTIONARY:
		errors.append("p16_slot: expected a dictionary")
		return null
	var d: Dictionary = data
	if d.size() != KEYS.size() or not d.has_all(KEYS):
		errors.append("p16_slot: expected exactly keys %s" % [KEYS])
		return null
	for key in ["format", "profile", "run_id", "scenario", "schema_version", "slot_key", "status"]:
		if typeof(d[key]) != TYPE_STRING:
			errors.append("p16_slot: %s must be a string" % key)
			return null
	if d["format"] != P16_FORMAT or d["schema_version"] != P16_SCHEMA_VERSION or not P16_SLOTS.has(d["scenario"]):
		errors.append("p16_slot: unsupported format, schema version or scenario")
		return null
	var objective_schema := objective_schema_p16(d["scenario"])
	var parts := {}
	var schemas := {
		"calendar": Climate.calendar_schema(), "chronicle": P15ScoreRules.rows_schema(), "crises": CrisisRules.crises_schema(),
		"eligible": Policy.eligible_schema(), "folded": Chronicle.folded_schema(), "legacy": Legacy.block_schema(),
		"memory": Policy.memory_schema(), "objective": objective_schema, "policy": Policy.stances_schema(),
		"political": Politics.values_schema(), "run": RUN_SCHEMA, "score": ScoreRules.block_schema(),
	}
	for key in schemas:
		var value: Variant = Wire.from_wire(d[key], schemas[key], "p16_slot." + key, errors)
		if typeof(value) == TYPE_NIL:
			return null
		parts[key] = value
	var optional := {"crisis": CrisisRules.record_schema(), "policy_record": Policy.record_schema(), "politics": P15PoliticsRules.politics_schema(),
		"previous": objective_schema}
	for key in optional:
		var value: Variant = _from_or_empty(d[key], optional[key], "p16_slot." + key, errors)
		if typeof(value) == TYPE_NIL:
			return null
		parts[key] = value
	var generation_value: Variant = Wire.from_wire(d["generation"], "nat", "p16_slot.generation", errors)
	var total_value: Variant = Wire.from_wire(d["total"], "nat", "p16_slot.total", errors)
	if typeof(generation_value) == TYPE_NIL or typeof(total_value) == TYPE_NIL:
		return null
	var state := P16State.new()
	state.town = P16TownScript.decode_p16(d["town"], errors)
	state.rng = RngScript.from_dict(d["rng"], errors)
	state.events = RngScript.from_dict(d["events"], errors)
	if state.town == null or state.rng == null or state.events == null:
		return null
	state.scenario = d["scenario"]
	state.run_id = d["run_id"]
	state.generation = generation_value
	state.calendar = parts["calendar"]
	state.objective = parts["objective"]
	state.previous = parts["previous"]
	state.political = parts["political"]
	state.politics = parts["politics"]
	state.crises = parts["crises"]
	state.crisis = parts["crisis"]
	state.policy = parts["policy"]
	state.eligible = parts["eligible"]
	state.memory = parts["memory"]
	state.policy_record = parts["policy_record"]
	state.slot_key = d["slot_key"]
	state.serial = parts["run"]["serial"]
	state.started = parts["run"]["started"]
	state.status = d["status"]
	state.total = total_value
	state.chronicle = parts["chronicle"]
	state.folded = parts["folded"]
	var block: Dictionary = parts["legacy"]
	state.profile = d["profile"]
	state.talents = block["talents"]
	state.carry = block["carry"]
	state.carry_before = block["carry_before"]
	state.prepared = block["prepared"]
	state.score = parts["score"]
	var problems := state.validate()
	if not problems.is_empty():
		errors.append_array(problems)
		return null
	return state


## Internal consistency of a slot (P15's checks with the P16 identity), plus
## the region: exactly the region of this run (never a saved coefficient).
func validate() -> Array[String]:
	var errors: Array[String] = []
	if not P16_SLOTS.has(scenario) or run_id != "p16-" + scenario or slot_key != "normal" or profile != P16_PROFILES[scenario]:
		errors.append("p16_slot: unknown slot, run id or profile")
		return errors
	if town == null or not town is P16TownScript or town.run_id != run_id:
		errors.append("p16_slot: the town does not belong to this slot")
		return errors
	errors.append_array(town.validate())
	errors.append_array(Climate.validate_calendar(calendar))
	if not errors.is_empty():
		return errors
	if town.region() != expected_region():
		errors.append("p16_slot: the region %s is not the fixed region of this run" % Geo.region_key(town.region()))
		return errors
	var view := climate()
	if view.is_empty():
		errors.append("p16_slot: calendar month out of range")
		return errors
	var index := month_index()
	errors.append_array(CrisisRules.validate_active(crises, index))
	errors.append_array(Politics.validate_values(political))
	errors.append_array(Policy.validate_stances(policy))
	errors.append_array(Policy.validate_memory(memory))
	errors.append_array(Policy.validate_eligible(eligible, index, calendar["origin"]))
	errors.append_array(ScoreRules.validate_block(score))
	if not errors.is_empty():
		return errors
	if not (P16_STATUSES[scenario] as Array).has(status) or status != objective["status"]:
		errors.append("p16_slot: status out of range or not the objective's")
		return errors
	var sealed := sealed_months()
	errors.append_array(Legacy.block_errors(legacy_block(), "challenge" if is_challenge() else "normal", sealed))
	if is_challenge() and not Legacy.is_zero_ranks(talents):
		errors.append("p16_slot: the challenge has no talents")
	if not errors.is_empty():
		return errors
	if sealed != town.month - 1 or generation - started != sealed or serial < 1 or serial > SERIAL_MAX or started > generation:
		errors.append("p16_slot: run, months and generations do not fit")
		return errors
	if sealed == 0 and town.geography["carry"] != P16R.zero_carry():
		errors.append("p16_slot: a run opens with no regional carry")
		return errors
	if (sealed == 0) != politics.is_empty() or (sealed == 0) != crisis.is_empty() or (sealed == 0) != policy_record.is_empty() \
			or (sealed == 0) != previous.is_empty():
		errors.append("p16_slot: last-month records do not fit the run")
		return errors
	if sealed > 0 and int(politics["debt_months"]) != int(town.research["debt_months"]):
		errors.append("p16_slot: the debt duration does not match the last month")
		return errors
	if rng.get_draw_count() < sealed or events.get_draw_count() < sealed * CrisisRules.GENERATION_CALLS:
		errors.append("p16_slot: random streams do not match the sealed months")
		return errors
	errors.append_array(P15ScoreRules.validate_rows(chronicle, folded, score, total))
	return errors
