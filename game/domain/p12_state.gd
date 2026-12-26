class_name P12State
extends "res://domain/p11_state.gd"
## One P12 slot: the P11 slot fields (calendar, politics, crises, policies,
## run, Chronicle, Legacy snapshot) over a P12Town, with the P12 crisis
## stream and the P12 score block. It is a P11State subclass so the shared
## controller and page code can read it; its rules, opening, checks and
## canonical form are P12's own (format towngame.p12_slot), so it never
## reads, writes or reinterprets a P1-P11 save.
##
## Slots (scenario):
##   normal   P12 Normal: March 1250, the P12 town, default policies, Unrest
##            10, Legitimacy 60, the P12 crisis stream; real P12 profile.
##   harvest  Sick harvest challenge (practice, no LP): October 1253, 40
##            people in 10 full homes, immigration closed, an extreme
##            epidemic for three months (October to December, known), new
##            crises off. Goal: seal October, November and December with food
##            and heating fully met and close December with HARVEST_FOOD Food.
##            Verified route: cover the four sick food workers each month
##            (People > Cover sick); unchanged it closes with 32 Food.
const TownScript := preload("res://domain/p12_town.gd")
const CrisisRules := preload("res://domain/p12_crises.gd")
const ScoreRules := preload("res://domain/p12_score.gd")
const TaxRules := preload("res://domain/p12_policy.gd")
const P12R := preload("res://domain/p12_rules.gd")
const Wire := preload("res://domain/p4_wire.gd")

const FORMAT := "towngame.p12_slot"
const SCHEMA_VERSION := "1"
const P12_SLOTS := {"normal": "Normal", "harvest": "Sick harvest"}
const SLOT_PROFILES := {"normal": "normal", "harvest": "challenge"}
const HARVEST_ORIGIN := 1253 * 12 + 9
const HARVEST_MONTHS := 3
const HARVEST_FOOD := 55
const OBJECTIVE_SCHEMA := {"met": "nat", "status": "id"}
const RUN_SCHEMA := {"serial": "nat", "started": "nat"}
const STATUSES := {"normal": ["active", "overthrown"], "harvest": ["active", "complete", "failed", "overthrown"]}
const KEYS := ["calendar", "chronicle", "crises", "crisis", "eligible", "events", "folded", "format", "generation", "legacy", "memory",
	"objective", "policy", "policy_record", "political", "politics", "previous", "profile", "rng", "run", "run_id", "scenario",
	"schema_version", "score", "slot_key", "status", "total", "town"]
const OPTIONAL_KEYS := ["crisis", "policy_record", "politics", "previous"]

var score: Dictionary = {}


## Fixed opening of run run_serial of slot key at slot generation token with
## the profile's ranks (Normal only; the challenge has none).
static func open_p12(key: String, token: int, run_serial: int, ranks: Dictionary) -> P12State:
	var talents: Dictionary = ranks.duplicate() if key == "normal" else Legacy.empty_ranks()
	var base := P11State.open_run(str(SLOT_PROFILES.get(key, "normal")), token, run_serial, talents)
	var state := P12State.new()
	state._copy_chronicle(base)
	state.profile = base.profile
	state.talents = talents
	state.carry = Legacy.zero_carry()
	state.carry_before = Legacy.zero_carry()
	state.prepared = 0
	state.scenario = key
	state.run_id = "p12-" + key
	state.town = TownScript.make_opening()
	state.town.run_id = state.run_id
	state.town.stocks["food"] += Legacy.start_food(talents)
	state.crises = []
	state.crisis = {}
	state.events = RngScript.from_seed(CrisisRules.EVENT_SEED, CrisisRules.EVENT_STREAM)
	state.score = ScoreRules.empty_block()
	state.objective = {"met": 0, "status": "active"}
	if key == "harvest":
		var autumn := Climate.season_index(HARVEST_ORIGIN)
		state.calendar = {"origin": HARVEST_ORIGIN, "seed": 1253, "fixed": [
			{"season": autumn, "outlook": "typical", "months": ["normal", "normal", "normal"]},
			{"season": autumn + 1, "outlook": "typical", "months": ["normal", "normal", "normal"]},
		]}
		state.town.stocks = {"coin": 20, "food": 30, "stone": 10, "wood": 20}
		state.town.population = {"adults": 24, "children": 12, "elderly": 4}
		state.town.housing_units = 10
		state.town.assignments = {"food": 12, "stone": 0, "wood": 6}
		var span := CrisisRules.duration_range("epidemic", CrisisRules.pressure(HARVEST_ORIGIN))
		state.crises = [{"duration": HARVEST_MONTHS, "high": span[1], "kind": "epidemic", "low": span[0], "severity": "extreme",
			"started": HARVEST_ORIGIN}]
		state.political = {"legitimacy": 50, "unrest": 20}
		state.policy = {"immigration": "closed", "rationing": "full", "taxation": "normal"}
		state.memory = Policy.default_memory()
		state.eligible = Policy.open_eligibility(HARVEST_ORIGIN)
	return state


func duplicate_state() -> P6State:
	var copy := P12State.new()
	copy._copy_chronicle(self)
	copy.profile = profile
	copy.talents = talents.duplicate()
	copy.carry = carry.duplicate()
	copy.carry_before = carry_before.duplicate()
	copy.prepared = prepared
	copy.score = score.duplicate(true)
	return copy


func run_name() -> String:
	return run_name_of(slot_key, serial) if scenario == "normal" else "harvest_run_%06d" % serial


func is_challenge() -> bool:
	return scenario == "harvest"


## Crisis modifiers of the open month (P12Crises); {} out of the calendar.
func crisis_modifiers() -> Dictionary:
	var view := climate()
	return CrisisRules.modifiers(Climate.modifiers(view), crises) if not view.is_empty() else {}


static func allows_new_crises(key: String) -> bool:
	return key == "normal"


## The objective after a sealed month (the challenge only; Normal keeps
## {met 0, status active} until an overthrow).
static func advance_p12_objective(key: String, before: Dictionary, month: Dictionary, record: Dictionary) -> Dictionary:
	var result := before.duplicate(true)
	if before["status"] != "active":
		return result
	if month["overthrown"]:
		result["status"] = "overthrown"
		return result
	if key != "harvest":
		return result
	if int(record["needs"]["food"]["unmet"]) > 0 or int(record["needs"]["heating"]["unmet"]) > 0:
		result["status"] = "failed"
		return result
	result["met"] = int(before["met"]) + 1
	if int(result["met"]) >= HARVEST_MONTHS:
		result["status"] = "complete" if int(record["ledger"]["food"]["closing"]) >= HARVEST_FOOD else "failed"
	return result


# --- Canonical form --------------------------------------------------------------

static func _or_null(value: Dictionary, schema: Dictionary, path: String, errors: Array[String]) -> Variant:
	return null if value.is_empty() else Wire.to_wire(value, schema, path, errors)


## Canonical wire dictionary; {} (with errors) for a malformed slot.
func to_dict_checked(errors: Array[String]) -> Dictionary:
	var data := {
		"calendar": Wire.to_wire(calendar, Climate.calendar_schema(), "calendar", errors),
		"chronicle": Wire.to_wire(chronicle, ScoreRules.rows_schema(), "chronicle", errors),
		"crises": Wire.to_wire(crises, CrisisRules.crises_schema(), "crises", errors),
		"crisis": _or_null(crisis, CrisisRules.record_schema(), "crisis", errors),
		"eligible": Wire.to_wire(eligible, Policy.eligible_schema(), "eligible", errors),
		"events": events.to_dict() if events != null else null,
		"folded": Wire.to_wire(folded, Chronicle.folded_schema(), "folded", errors),
		"format": FORMAT,
		"generation": str(generation),
		"legacy": Wire.to_wire(legacy_block(), Legacy.block_schema(), "legacy", errors),
		"memory": Wire.to_wire(memory, Policy.memory_schema(), "memory", errors),
		"objective": Wire.to_wire(objective, OBJECTIVE_SCHEMA, "objective", errors),
		"policy": Wire.to_wire(policy, Policy.stances_schema(), "policy", errors),
		"policy_record": _or_null(policy_record, Policy.record_schema(), "policy_record", errors),
		"political": Wire.to_wire(political, Politics.values_schema(), "political", errors),
		"politics": _or_null(politics, TaxRules.politics_schema(), "politics", errors),
		"previous": _or_null(previous, OBJECTIVE_SCHEMA, "previous", errors),
		"profile": profile,
		"rng": rng.to_dict() if rng != null else null,
		"run": Wire.to_wire({"serial": serial, "started": started}, RUN_SCHEMA, "run", errors),
		"run_id": run_id,
		"scenario": scenario,
		"schema_version": SCHEMA_VERSION,
		"score": Wire.to_wire(score, ScoreRules.block_schema(), "score", errors),
		"slot_key": slot_key,
		"status": status,
		"total": Wire.to_wire(total, "nat", "total", errors),
		"town": town.to_dict() if town != null else null,
	}
	for key in data:
		if typeof(data[key]) == TYPE_NIL and not OPTIONAL_KEYS.has(key):
			errors.append("p12_slot: %s is missing or malformed" % key)
	return data if errors.is_empty() else {}


func to_text() -> String:
	var errors: Array[String] = []
	var data := to_dict_checked(errors)
	return "" if data.is_empty() else JSON.stringify(data, "", true)


static func _from_or_empty(data: Variant, schema: Dictionary, path: String, errors: Array[String]) -> Variant:
	if typeof(data) == TYPE_NIL:
		return {}
	return Wire.from_wire(data, schema, path, errors)


## Strict inverse of to_dict_checked() followed by validate(); null with errors.
static func decode_dict(data: Variant, errors: Array[String]) -> P12State:
	if typeof(data) != TYPE_DICTIONARY:
		errors.append("p12_slot: expected a dictionary")
		return null
	var d: Dictionary = data
	if d.size() != KEYS.size() or not d.has_all(KEYS):
		errors.append("p12_slot: expected exactly keys %s" % [KEYS])
		return null
	for key in ["format", "profile", "run_id", "scenario", "schema_version", "slot_key", "status"]:
		if typeof(d[key]) != TYPE_STRING:
			errors.append("p12_slot: %s must be a string" % key)
			return null
	if d["format"] != FORMAT or d["schema_version"] != SCHEMA_VERSION:
		errors.append("p12_slot: unsupported format or schema version")
		return null
	var parts := {}
	var schemas := {
		"calendar": Climate.calendar_schema(), "chronicle": ScoreRules.rows_schema(), "crises": CrisisRules.crises_schema(),
		"eligible": Policy.eligible_schema(), "folded": Chronicle.folded_schema(), "legacy": Legacy.block_schema(),
		"memory": Policy.memory_schema(), "objective": OBJECTIVE_SCHEMA, "policy": Policy.stances_schema(),
		"political": Politics.values_schema(), "run": RUN_SCHEMA, "score": ScoreRules.block_schema(),
	}
	for key in schemas:
		var value: Variant = Wire.from_wire(d[key], schemas[key], "p12_slot." + key, errors)
		if typeof(value) == TYPE_NIL:
			return null
		parts[key] = value
	var optional := {"crisis": CrisisRules.record_schema(), "policy_record": Policy.record_schema(), "politics": TaxRules.politics_schema(),
		"previous": OBJECTIVE_SCHEMA}
	for key in optional:
		var value: Variant = _from_or_empty(d[key], optional[key], "p12_slot." + key, errors)
		if typeof(value) == TYPE_NIL:
			return null
		parts[key] = value
	var generation_value: Variant = Wire.from_wire(d["generation"], "nat", "p12_slot.generation", errors)
	var total_value: Variant = Wire.from_wire(d["total"], "nat", "p12_slot.total", errors)
	if typeof(generation_value) == TYPE_NIL or typeof(total_value) == TYPE_NIL:
		return null
	var state := P12State.new()
	state.town = TownScript.decode_dict(d["town"], errors)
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
	if not P12_SLOTS.has(scenario) or run_id != "p12-" + scenario or slot_key != "normal" or profile != SLOT_PROFILES[scenario]:
		errors.append("p12_slot: unknown slot, run id or profile")
		return errors
	if town == null or not town is TownScript or town.run_id != run_id:
		errors.append("p12_slot: the town does not belong to this slot")
		return errors
	errors.append_array(town.validate())
	errors.append_array(Climate.validate_calendar(calendar))
	if not errors.is_empty():
		return errors
	var view := climate()
	if view.is_empty():
		errors.append("p12_slot: calendar month out of range")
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
	if not (STATUSES[scenario] as Array).has(status) or status != objective["status"]:
		errors.append("p12_slot: status out of range or not the objective's")
		return errors
	var sealed := sealed_months()
	errors.append_array(Legacy.block_errors(legacy_block(), "challenge" if is_challenge() else "normal", sealed))
	if is_challenge() and not Legacy.is_zero_ranks(talents):
		errors.append("p12_slot: the challenge has no talents")
	if not errors.is_empty():
		return errors
	if sealed != town.month - 1 or generation - started != sealed or serial < 1 or serial > SERIAL_MAX or started > generation:
		errors.append("p12_slot: run, months and generations do not fit")
		return errors
	if (sealed == 0) != politics.is_empty() or (sealed == 0) != crisis.is_empty() or (sealed == 0) != policy_record.is_empty() \
			or (sealed == 0) != previous.is_empty():
		errors.append("p12_slot: last-month records do not fit the run")
		return errors
	# One political roll and one crisis generation per sealed month (a bounded
	# draw may reject and redraw, so these are lower bounds; the codec replays
	# the exact streams).
	if rng.get_draw_count() < sealed or events.get_draw_count() < sealed * CrisisRules.GENERATION_CALLS:
		errors.append("p12_slot: random streams do not match the sealed months")
		return errors
	errors.append_array(ScoreRules.validate_rows(chronicle, folded, score, total))
	return errors
