class_name P15State
extends "res://domain/p14_state.gd"
## One P15 slot: the P14 slot fields (calendar, politics, crises, policies,
## run, Chronicle, Legacy snapshot, P12 score block) over a P15Town, with the
## P12 crisis stream and score and the P15 political record (debt pieces). It
## is a P14State subclass so the shared controller and page code can read it;
## its opening, checks and canonical form are P15's own (format
## towngame.p15_slot), so it never reads, writes or reinterprets a P1-P14
## save.
##
## Slots (scenario):
##   normal    P15 Normal: exactly the P14 Normal opening (March 1250, the
##             same calendar, political stream (42, 54) and P12 event stream
##             (1250, 12)) with no Scholar's Hall, no scholars, no research and
##             every order off; real P15 profile. With no P15 feature in use
##             and a treasury at or above zero it plays month for month like
##             P14 Normal.
##   research  Research challenge (practice, no LP): June 1255, 60 people
##             (40 adults: 14 Food, 12 Stone, 8 Wood, 6 scholars) in 15 full
##             homes, 10 Coin, one Granary and one Scholar's Hall, immigration
##             closed, full rations, normal taxes, a normal summer and autumn,
##             no crises. Goal: seal June to September with food and heating
##             fully met, discover Improved granaries, finish a Granary
##             upgrade and close September with Coin at or above zero.
##             Verified route (docs/P15_RESEARCH_KNOWLEDGE.md): commission
##             Improved granaries in June (6 scholars; Coin -2), July
##             unchanged (discovery, Coin -2), August unchanged (Coin 6),
##             September scholars 2 and a Granary upgrade with 4 builders
##             (finished, Coin 8).
const P15TownScript := preload("res://domain/p15_town.gd")
const P15ScoreRules := preload("res://domain/p15_score.gd")
const P15R := preload("res://domain/p15_rules.gd")
const P15PoliticsRules := preload("res://domain/p15_politics.gd")

const P15_FORMAT := "towngame.p15_slot"
const P15_SCHEMA_VERSION := "1"
const P15_SLOTS := {"normal": "Normal", "research": "Research"}
const P15_PROFILES := {"normal": "normal", "research": "challenge"}
const RESEARCH_ORIGIN := 1255 * 12 + 5
const RESEARCH_MONTHS := 4
const RESEARCH_DISCOVERY := "granaries"
const P15_STATUSES := {"normal": ["active", "overthrown"], "research": ["active", "complete", "failed", "overthrown"]}
const RESEARCH_OBJECTIVE_SCHEMA := {"debt": "nat", "discovered": "nat", "met": "nat", "status": "id", "upgraded": "nat"}


## Fixed opening of run run_serial of slot key at slot generation token with
## the profile's ranks (Normal only; the challenge has none).
static func open_p15(key: String, token: int, run_serial: int, ranks: Dictionary) -> P15State:
	var talents: Dictionary = ranks.duplicate() if key == "normal" else Legacy.empty_ranks()
	var base := P11State.open_run(str(P15_PROFILES.get(key, "normal")), token, run_serial, talents)
	var state := P15State.new()
	state._copy_chronicle(base)
	state.profile = base.profile
	state.talents = talents
	state.carry = Legacy.zero_carry()
	state.carry_before = Legacy.zero_carry()
	state.prepared = 0
	state.scenario = key
	state.run_id = "p15-" + key
	state.town = P15TownScript.make_p15_opening()
	state.town.run_id = state.run_id
	state.town.stocks["food"] += Legacy.start_food(talents)
	state.crises = []
	state.crisis = {}
	state.events = RngScript.from_seed(CrisisRules.EVENT_SEED, CrisisRules.EVENT_STREAM)
	state.score = ScoreRules.empty_block()
	state.objective = {"met": 0, "status": "active"} if key == "normal" else {"debt": 0, "discovered": 0, "met": 0, "status": "active", "upgraded": 0}
	if key == "research":
		var summer := Climate.season_index(RESEARCH_ORIGIN)
		state.calendar = {"origin": RESEARCH_ORIGIN, "seed": 1255, "fixed": [
			{"season": summer, "outlook": "typical", "months": ["normal", "normal", "normal"]},
			{"season": summer + 1, "outlook": "typical", "months": ["normal", "normal", "normal"]},
		]}
		var town: Variant = state.town
		town.stocks = {"coin": 10, "food": 40, "stone": 20, "wood": 30}
		town.population = {"adults": 40, "children": 14, "elderly": 6}
		town.housing_units = 15
		town.assignments = {"food": 14, "stone": 12, "wood": 8}
		town.buildings["granary"] = 1
		town.buildings["scholars_hall"] = 1
		town.works["founded"]["granary"] = 1
		town.works["founded"]["scholars_hall"] = 1
		town.research["scholars"] = 6
		state.political = {"legitimacy": 50, "unrest": 20}
		state.policy = {"immigration": "closed", "rationing": "full", "taxation": "normal"}
		state.memory = Policy.default_memory()
		state.eligible = Policy.open_eligibility(RESEARCH_ORIGIN)
	return state


func duplicate_state() -> P6State:
	var copy := P15State.new()
	copy._copy_chronicle(self)
	copy.profile = profile
	copy.talents = talents.duplicate()
	copy.carry = carry.duplicate()
	copy.carry_before = carry_before.duplicate()
	copy.prepared = prepared
	copy.score = score.duplicate(true)
	return copy


func run_name() -> String:
	return run_name_of(slot_key, serial) if scenario == "normal" else "research_run_%06d" % serial


func is_challenge() -> bool:
	return scenario == "research"


static func allows_new_crises_p15(key: String) -> bool:
	return key == "normal"


static func objective_schema_p15(key: String) -> Dictionary:
	return RESEARCH_OBJECTIVE_SCHEMA if key == "research" else OBJECTIVE_SCHEMA


## The objective after a sealed month (the challenge only; Normal keeps {met
## 0, status active} until an overthrow). The challenge fails at once on a
## month with unmet food or heating; after its last month it is complete when
## Improved granaries is discovered, a Granary upgrade is finished and the
## treasury closes at or above zero. debt counts the indebted closings seen.
static func advance_p15_objective(key: String, before: Dictionary, month: Dictionary, record: Dictionary) -> Dictionary:
	var result := before.duplicate(true)
	if before["status"] != "active":
		return result
	if month["overthrown"]:
		result["status"] = "overthrown"
		return result
	if key != "research":
		return result
	var done: int = record["research"]["work"]["discoveries_after"][RESEARCH_DISCOVERY]["done"]
	result["discovered"] = 1 if done > 0 else 0
	result["upgraded"] = int(record["buildings_after"][P15R.GRANARY_UPGRADE_KIND])
	if record["treasury"]["indebted"]:
		result["debt"] = int(before["debt"]) + 1
	if int(record["needs"]["food"]["unmet"]) > 0 or int(record["needs"]["heating"]["unmet"]) > 0:
		result["status"] = "failed"
		return result
	result["met"] = int(before["met"]) + 1
	if int(result["met"]) >= RESEARCH_MONTHS:
		var solvent: bool = int(record["ledger"]["coin"]["closing"]) >= 0
		result["status"] = "complete" if int(result["discovered"]) == 1 and int(result["upgraded"]) >= 1 and solvent else "failed"
	return result


# --- Canonical form --------------------------------------------------------------

func to_dict_checked(errors: Array[String]) -> Dictionary:
	var objective_schema := objective_schema_p15(scenario)
	var data := {
		"calendar": Wire.to_wire(calendar, Climate.calendar_schema(), "calendar", errors),
		"chronicle": Wire.to_wire(chronicle, P15ScoreRules.rows_schema(), "chronicle", errors),
		"crises": Wire.to_wire(crises, CrisisRules.crises_schema(), "crises", errors),
		"crisis": _or_null(crisis, CrisisRules.record_schema(), "crisis", errors),
		"eligible": Wire.to_wire(eligible, Policy.eligible_schema(), "eligible", errors),
		"events": events.to_dict() if events != null else null,
		"folded": Wire.to_wire(folded, Chronicle.folded_schema(), "folded", errors),
		"format": P15_FORMAT,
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
		"schema_version": P15_SCHEMA_VERSION,
		"score": Wire.to_wire(score, ScoreRules.block_schema(), "score", errors),
		"slot_key": slot_key,
		"status": status,
		"total": Wire.to_wire(total, "nat", "total", errors),
		"town": town.to_dict() if town != null else null,
	}
	for key in data:
		if typeof(data[key]) == TYPE_NIL and not OPTIONAL_KEYS.has(key):
			errors.append("p15_slot: %s is missing or malformed" % key)
	return data if errors.is_empty() else {}


## Strict inverse of to_dict_checked() followed by validate(); null with errors.
static func decode_p15(data: Variant, errors: Array[String]) -> P15State:
	if typeof(data) != TYPE_DICTIONARY:
		errors.append("p15_slot: expected a dictionary")
		return null
	var d: Dictionary = data
	if d.size() != KEYS.size() or not d.has_all(KEYS):
		errors.append("p15_slot: expected exactly keys %s" % [KEYS])
		return null
	for key in ["format", "profile", "run_id", "scenario", "schema_version", "slot_key", "status"]:
		if typeof(d[key]) != TYPE_STRING:
			errors.append("p15_slot: %s must be a string" % key)
			return null
	if d["format"] != P15_FORMAT or d["schema_version"] != P15_SCHEMA_VERSION or not P15_SLOTS.has(d["scenario"]):
		errors.append("p15_slot: unsupported format, schema version or scenario")
		return null
	var objective_schema := objective_schema_p15(d["scenario"])
	var parts := {}
	var schemas := {
		"calendar": Climate.calendar_schema(), "chronicle": P15ScoreRules.rows_schema(), "crises": CrisisRules.crises_schema(),
		"eligible": Policy.eligible_schema(), "folded": Chronicle.folded_schema(), "legacy": Legacy.block_schema(),
		"memory": Policy.memory_schema(), "objective": objective_schema, "policy": Policy.stances_schema(),
		"political": Politics.values_schema(), "run": RUN_SCHEMA, "score": ScoreRules.block_schema(),
	}
	for key in schemas:
		var value: Variant = Wire.from_wire(d[key], schemas[key], "p15_slot." + key, errors)
		if typeof(value) == TYPE_NIL:
			return null
		parts[key] = value
	var optional := {"crisis": CrisisRules.record_schema(), "policy_record": Policy.record_schema(), "politics": P15PoliticsRules.politics_schema(),
		"previous": objective_schema}
	for key in optional:
		var value: Variant = _from_or_empty(d[key], optional[key], "p15_slot." + key, errors)
		if typeof(value) == TYPE_NIL:
			return null
		parts[key] = value
	var generation_value: Variant = Wire.from_wire(d["generation"], "nat", "p15_slot.generation", errors)
	var total_value: Variant = Wire.from_wire(d["total"], "nat", "p15_slot.total", errors)
	if typeof(generation_value) == TYPE_NIL or typeof(total_value) == TYPE_NIL:
		return null
	var state := P15State.new()
	state.town = P15TownScript.decode_p15(d["town"], errors)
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
## its parts; the last month itself is recomputed by the codec). The debt
## duration of the town and of the last political record agree.
func validate() -> Array[String]:
	var errors: Array[String] = []
	if not P15_SLOTS.has(scenario) or run_id != "p15-" + scenario or slot_key != "normal" or profile != P15_PROFILES[scenario]:
		errors.append("p15_slot: unknown slot, run id or profile")
		return errors
	if town == null or not town is P15TownScript or town.run_id != run_id:
		errors.append("p15_slot: the town does not belong to this slot")
		return errors
	errors.append_array(town.validate())
	errors.append_array(Climate.validate_calendar(calendar))
	if not errors.is_empty():
		return errors
	var view := climate()
	if view.is_empty():
		errors.append("p15_slot: calendar month out of range")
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
	if not (P15_STATUSES[scenario] as Array).has(status) or status != objective["status"]:
		errors.append("p15_slot: status out of range or not the objective's")
		return errors
	var sealed := sealed_months()
	errors.append_array(Legacy.block_errors(legacy_block(), "challenge" if is_challenge() else "normal", sealed))
	if is_challenge() and not Legacy.is_zero_ranks(talents):
		errors.append("p15_slot: the challenge has no talents")
	if not errors.is_empty():
		return errors
	if sealed != town.month - 1 or generation - started != sealed or serial < 1 or serial > SERIAL_MAX or started > generation:
		errors.append("p15_slot: run, months and generations do not fit")
		return errors
	if (sealed == 0) != politics.is_empty() or (sealed == 0) != crisis.is_empty() or (sealed == 0) != policy_record.is_empty() \
			or (sealed == 0) != previous.is_empty():
		errors.append("p15_slot: last-month records do not fit the run")
		return errors
	if sealed > 0 and int(politics["debt_months"]) != int(town.research["debt_months"]):
		errors.append("p15_slot: the debt duration does not match the last month")
		return errors
	if rng.get_draw_count() < sealed or events.get_draw_count() < sealed * CrisisRules.GENERATION_CALLS:
		errors.append("p15_slot: random streams do not match the sealed months")
		return errors
	errors.append_array(P15ScoreRules.validate_rows(chronicle, folded, score, total))
	return errors
