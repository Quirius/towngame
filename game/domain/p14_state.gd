class_name P14State
extends "res://domain/p13_state.gd"
## One P14 slot: the P13 slot fields (calendar, politics, crises, policies,
## run, Chronicle, Legacy snapshot, P12 score block) over a P14Town, with the
## P12 crisis stream and score. It is a P13State subclass so the shared
## controller and page code can read it; its opening, checks and canonical
## form are P14's own (format towngame.p14_slot), so it never reads, writes
## or reinterprets a P1-P13 save.
##
## Slots (scenario):
##   normal      P14 Normal: exactly the P13 Normal opening (March 1250, the
##               same calendar, political stream (42, 54) and P12 event
##               stream (1250, 12)) with every order off, no Sawmill and no
##               Planks; real P14 profile. With no Sawmill, no Plank order and
##               no Market upgrade it plays month for month like P13 Normal.
##   production  Production challenge (practice, no LP): June 1254, 40
##               people in 10 full homes fed by their standing jobs, one
##               Market and one Sawmill with 4 workers, 10 Planks, a milling
##               reserve of 20 Wood, immigration closed, a normal summer and
##               no crises. Goal: seal June, July and August with food and
##               heating fully met and at least PRODUCTION_WOOD Wood left
##               every month, finish one Market upgrade and sell at least
##               PRODUCTION_PLANKS Planks by the end of August.
##               Verified route: plan the Market upgrade with 3 workers in
##               June; Planks Export keep 5 in July; August unchanged.
const P14TownScript := preload("res://domain/p14_town.gd")
const P14ScoreRules := preload("res://domain/p14_score.gd")
const P14R := preload("res://domain/p14_rules.gd")

const P14_FORMAT := "towngame.p14_slot"
const P14_SCHEMA_VERSION := "1"
const P14_SLOTS := {"normal": "Normal", "production": "Production"}
const P14_PROFILES := {"normal": "normal", "production": "challenge"}
const PRODUCTION_ORIGIN := 1254 * 12 + 5
const PRODUCTION_MONTHS := 3
const PRODUCTION_PLANKS := 8
const PRODUCTION_WOOD := 20
const P14_STATUSES := {"normal": ["active", "overthrown"], "production": ["active", "complete", "failed", "overthrown"]}
const PRODUCTION_OBJECTIVE_SCHEMA := {"met": "nat", "sold": "nat", "status": "id", "upgraded": "nat"}


## Fixed opening of run run_serial of slot key at slot generation token with
## the profile's ranks (Normal only; the challenge has none).
static func open_p14(key: String, token: int, run_serial: int, ranks: Dictionary) -> P14State:
	var talents: Dictionary = ranks.duplicate() if key == "normal" else Legacy.empty_ranks()
	var base := P11State.open_run(str(P14_PROFILES.get(key, "normal")), token, run_serial, talents)
	var state := P14State.new()
	state._copy_chronicle(base)
	state.profile = base.profile
	state.talents = talents
	state.carry = Legacy.zero_carry()
	state.carry_before = Legacy.zero_carry()
	state.prepared = 0
	state.scenario = key
	state.run_id = "p14-" + key
	state.town = P14TownScript.make_p14_opening()
	state.town.run_id = state.run_id
	state.town.stocks["food"] += Legacy.start_food(talents)
	state.crises = []
	state.crisis = {}
	state.events = RngScript.from_seed(CrisisRules.EVENT_SEED, CrisisRules.EVENT_STREAM)
	state.score = ScoreRules.empty_block()
	state.objective = {"met": 0, "status": "active"} if key == "normal" else {"met": 0, "sold": 0, "status": "active", "upgraded": 0}
	if key == "production":
		var summer := Climate.season_index(PRODUCTION_ORIGIN)
		state.calendar = {"origin": PRODUCTION_ORIGIN, "seed": 1254, "fixed": [
			{"season": summer, "outlook": "typical", "months": ["normal", "normal", "normal"]},
			{"season": summer + 1, "outlook": "typical", "months": ["normal", "normal", "normal"]},
		]}
		var town: Variant = state.town
		town.stocks = {"coin": 30, "food": 20, "stone": 10, "wood": 40}
		town.population = {"adults": 24, "children": 12, "elderly": 4}
		town.housing_units = 10
		town.assignments = {"food": 8, "stone": 0, "wood": 6}
		town.buildings["market"] = 1
		town.buildings["sawmill"] = 1
		town.works["founded"]["market"] = 1
		town.works["founded"]["sawmill"] = 1
		town.works["mill_reserve"] = PRODUCTION_WOOD
		town.works["mill_workers"] = 4
		town.works["planks"] = 10
		state.political = {"legitimacy": 50, "unrest": 20}
		state.policy = {"immigration": "closed", "rationing": "full", "taxation": "normal"}
		state.memory = Policy.default_memory()
		state.eligible = Policy.open_eligibility(PRODUCTION_ORIGIN)
	return state


func duplicate_state() -> P6State:
	var copy := P14State.new()
	copy._copy_chronicle(self)
	copy.profile = profile
	copy.talents = talents.duplicate()
	copy.carry = carry.duplicate()
	copy.carry_before = carry_before.duplicate()
	copy.prepared = prepared
	copy.score = score.duplicate(true)
	return copy


func run_name() -> String:
	return run_name_of(slot_key, serial) if scenario == "normal" else "production_run_%06d" % serial


func is_challenge() -> bool:
	return scenario == "production"


static func allows_new_crises_p14(key: String) -> bool:
	return key == "normal"


static func objective_schema_p14(key: String) -> Dictionary:
	return PRODUCTION_OBJECTIVE_SCHEMA if key == "production" else OBJECTIVE_SCHEMA


## The objective after a sealed month (the challenge only; Normal keeps {met
## 0, status active} until an overthrow). The challenge fails at once on a
## month with unmet food or heating or less than PRODUCTION_WOOD Wood left;
## after its last month it is complete when a Market upgrade is finished and
## at least PRODUCTION_PLANKS Planks were sold in total.
static func advance_p14_objective(key: String, before: Dictionary, month: Dictionary, record: Dictionary) -> Dictionary:
	var result := before.duplicate(true)
	if before["status"] != "active":
		return result
	if month["overthrown"]:
		result["status"] = "overthrown"
		return result
	if key != "production":
		return result
	result["sold"] = int(before["sold"]) + int(record["works"]["planks"]["market_sold"])
	result["upgraded"] = int(record["buildings_after"][P14R.UPGRADE_KIND])
	if int(record["needs"]["food"]["unmet"]) > 0 or int(record["needs"]["heating"]["unmet"]) > 0 \
			or int(record["ledger"]["wood"]["closing"]) < PRODUCTION_WOOD:
		result["status"] = "failed"
		return result
	result["met"] = int(before["met"]) + 1
	if int(result["met"]) >= PRODUCTION_MONTHS:
		result["status"] = "complete" if int(result["sold"]) >= PRODUCTION_PLANKS and int(result["upgraded"]) >= 1 else "failed"
	return result


# --- Canonical form --------------------------------------------------------------

func to_dict_checked(errors: Array[String]) -> Dictionary:
	var objective_schema := objective_schema_p14(scenario)
	var data := {
		"calendar": Wire.to_wire(calendar, Climate.calendar_schema(), "calendar", errors),
		"chronicle": Wire.to_wire(chronicle, P14ScoreRules.rows_schema(), "chronicle", errors),
		"crises": Wire.to_wire(crises, CrisisRules.crises_schema(), "crises", errors),
		"crisis": _or_null(crisis, CrisisRules.record_schema(), "crisis", errors),
		"eligible": Wire.to_wire(eligible, Policy.eligible_schema(), "eligible", errors),
		"events": events.to_dict() if events != null else null,
		"folded": Wire.to_wire(folded, Chronicle.folded_schema(), "folded", errors),
		"format": P14_FORMAT,
		"generation": str(generation),
		"legacy": Wire.to_wire(legacy_block(), Legacy.block_schema(), "legacy", errors),
		"memory": Wire.to_wire(memory, Policy.memory_schema(), "memory", errors),
		"objective": Wire.to_wire(objective, objective_schema, "objective", errors),
		"policy": Wire.to_wire(policy, Policy.stances_schema(), "policy", errors),
		"policy_record": _or_null(policy_record, Policy.record_schema(), "policy_record", errors),
		"political": Wire.to_wire(political, Politics.values_schema(), "political", errors),
		"politics": _or_null(politics, TaxRules.politics_schema(), "politics", errors),
		"previous": _or_null(previous, objective_schema, "previous", errors),
		"profile": profile,
		"rng": rng.to_dict() if rng != null else null,
		"run": Wire.to_wire({"serial": serial, "started": started}, RUN_SCHEMA, "run", errors),
		"run_id": run_id,
		"scenario": scenario,
		"schema_version": P14_SCHEMA_VERSION,
		"score": Wire.to_wire(score, ScoreRules.block_schema(), "score", errors),
		"slot_key": slot_key,
		"status": status,
		"total": Wire.to_wire(total, "nat", "total", errors),
		"town": town.to_dict() if town != null else null,
	}
	for key in data:
		if typeof(data[key]) == TYPE_NIL and not OPTIONAL_KEYS.has(key):
			errors.append("p14_slot: %s is missing or malformed" % key)
	return data if errors.is_empty() else {}


## Strict inverse of to_dict_checked() followed by validate(); null with errors.
static func decode_p14(data: Variant, errors: Array[String]) -> P14State:
	if typeof(data) != TYPE_DICTIONARY:
		errors.append("p14_slot: expected a dictionary")
		return null
	var d: Dictionary = data
	if d.size() != KEYS.size() or not d.has_all(KEYS):
		errors.append("p14_slot: expected exactly keys %s" % [KEYS])
		return null
	for key in ["format", "profile", "run_id", "scenario", "schema_version", "slot_key", "status"]:
		if typeof(d[key]) != TYPE_STRING:
			errors.append("p14_slot: %s must be a string" % key)
			return null
	if d["format"] != P14_FORMAT or d["schema_version"] != P14_SCHEMA_VERSION or not P14_SLOTS.has(d["scenario"]):
		errors.append("p14_slot: unsupported format, schema version or scenario")
		return null
	var objective_schema := objective_schema_p14(d["scenario"])
	var parts := {}
	var schemas := {
		"calendar": Climate.calendar_schema(), "chronicle": P14ScoreRules.rows_schema(), "crises": CrisisRules.crises_schema(),
		"eligible": Policy.eligible_schema(), "folded": Chronicle.folded_schema(), "legacy": Legacy.block_schema(),
		"memory": Policy.memory_schema(), "objective": objective_schema, "policy": Policy.stances_schema(),
		"political": Politics.values_schema(), "run": RUN_SCHEMA, "score": ScoreRules.block_schema(),
	}
	for key in schemas:
		var value: Variant = Wire.from_wire(d[key], schemas[key], "p14_slot." + key, errors)
		if typeof(value) == TYPE_NIL:
			return null
		parts[key] = value
	var optional := {"crisis": CrisisRules.record_schema(), "policy_record": Policy.record_schema(), "politics": TaxRules.politics_schema(),
		"previous": objective_schema}
	for key in optional:
		var value: Variant = _from_or_empty(d[key], optional[key], "p14_slot." + key, errors)
		if typeof(value) == TYPE_NIL:
			return null
		parts[key] = value
	var generation_value: Variant = Wire.from_wire(d["generation"], "nat", "p14_slot.generation", errors)
	var total_value: Variant = Wire.from_wire(d["total"], "nat", "p14_slot.total", errors)
	if typeof(generation_value) == TYPE_NIL or typeof(total_value) == TYPE_NIL:
		return null
	var state := P14State.new()
	state.town = P14TownScript.decode_p14(d["town"], errors)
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


## Internal consistency of a slot (structure, ranges and agreement between
## its parts; the last month itself is recomputed by the codec).
func validate() -> Array[String]:
	var errors: Array[String] = []
	if not P14_SLOTS.has(scenario) or run_id != "p14-" + scenario or slot_key != "normal" or profile != P14_PROFILES[scenario]:
		errors.append("p14_slot: unknown slot, run id or profile")
		return errors
	if town == null or not town is P14TownScript or town.run_id != run_id:
		errors.append("p14_slot: the town does not belong to this slot")
		return errors
	errors.append_array(town.validate())
	errors.append_array(Climate.validate_calendar(calendar))
	if not errors.is_empty():
		return errors
	var view := climate()
	if view.is_empty():
		errors.append("p14_slot: calendar month out of range")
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
	if not (P14_STATUSES[scenario] as Array).has(status) or status != objective["status"]:
		errors.append("p14_slot: status out of range or not the objective's")
		return errors
	var sealed := sealed_months()
	errors.append_array(Legacy.block_errors(legacy_block(), "challenge" if is_challenge() else "normal", sealed))
	if is_challenge() and not Legacy.is_zero_ranks(talents):
		errors.append("p14_slot: the challenge has no talents")
	if not errors.is_empty():
		return errors
	if sealed != town.month - 1 or generation - started != sealed or serial < 1 or serial > SERIAL_MAX or started > generation:
		errors.append("p14_slot: run, months and generations do not fit")
		return errors
	if (sealed == 0) != politics.is_empty() or (sealed == 0) != crisis.is_empty() or (sealed == 0) != policy_record.is_empty() \
			or (sealed == 0) != previous.is_empty():
		errors.append("p14_slot: last-month records do not fit the run")
		return errors
	if rng.get_draw_count() < sealed or events.get_draw_count() < sealed * CrisisRules.GENERATION_CALLS:
		errors.append("p14_slot: random streams do not match the sealed months")
		return errors
	errors.append_array(P14ScoreRules.validate_rows(chronicle, folded, score, total))
	return errors
