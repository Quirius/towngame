class_name P18State
extends "res://domain/p16_state.gd"
## One P18 slot: the P16 slot fields (calendar, politics, crises, policies,
## run, Chronicle, Legacy snapshot, P12 score block, treasury, region) over a
## P18Town, plus the card block (P18Cards.block_schema: pending offer, queue,
## history, peak, next threshold, Progression snapshot and the card ledger),
## under its own format towngame.p18_slot, so it never reads, writes or
## reinterprets a P1-P16 save.
##
## P18 Normal: exactly the P16 Normal opening (March 1250, the same calendar,
## political stream (42, 54), event stream (1250, 12) and the region
## P16Geography.region_for_run(serial)) with the P18 inputs and the opening
## card offer already drawn, so the opening slot written before anything is
## shown holds both the region and the first hand. Real P18 profile.
##
## Generations. A slot generation advances once per Seal and once per card
## commit (a choice or a reroll):
##   generation - started = sealed months + card commits
## and the town's own generation counts the same, so a plan frozen before a
## card commit is stale. Chronicle rows keep the slot generation of their
## Seal (P10's month-by-month generation rule does not apply to P18 rows).
const P18TownScript := preload("res://domain/p18_town.gd")
const P18R := preload("res://domain/p18_rules.gd")
const Cards := preload("res://domain/p18_cards.gd")
const Prog := preload("res://domain/p18_progression.gd")
const P18P3 := preload("res://domain/p3_rules.gd")

const P18_FORMAT := "towngame.p18_slot"
const P18_SCHEMA_VERSION := "1"
const P18_SLOTS := {"normal": "Normal"}
const P18_RUN_ID := "p18-normal"
const P18_STATUSES: Array[String] = ["active", "overthrown"]
const P18_OPENING_HOMES := 10

## P18Cards.block_schema().
var cards: Dictionary = {}


static func p18_keys() -> Array:
	var keys: Array = KEYS.duplicate()
	keys.append("cards")
	keys.sort()
	return keys


## The population of the fixed opening (T_0, the opening milestone).
static func opening_population() -> int:
	return P18P3.population_total(P15Town.make_p15_opening().population)


static func _normal_ranks(ranks: Dictionary) -> Dictionary:
	var out := Legacy.empty_ranks()
	for t in Legacy.TALENTS:
		out[t] = int(ranks.get(t, 0))
	return out


static func _normal_progression(progression: Dictionary) -> Dictionary:
	var out := Prog.empty_ranks()
	for t in Prog.TALENTS:
		out[t] = int(progression.get(t, 0))
	return out


## Fixed opening of P18 Normal run run_serial at slot generation token with
## the profile's ranks (four P11 talents) and Progression ranks; the opening
## offer is drawn here. null when the offer cannot be drawn (serial out of
## range).
static func open_p18(token: int, run_serial: int, ranks: Dictionary, progression: Dictionary) -> P18State:
	var talents := _normal_ranks(ranks)
	var base := P11State.open_run("normal", token, run_serial, talents)
	var state := P18State.new()
	state._copy_chronicle(base)
	state.profile = base.profile
	state.talents = talents
	state.carry = Legacy.zero_carry()
	state.carry_before = Legacy.zero_carry()
	state.prepared = 0
	state.scenario = "normal"
	state.run_id = P18_RUN_ID
	var region_value := Geo.region_for_run(run_serial)
	state.town = P18TownScript.make_p18_opening(region_value)
	state.town.run_id = state.run_id
	state.town.stocks["food"] += Legacy.start_food(talents)
	state.crises = []
	state.crisis = {}
	state.events = RngScript.from_seed(CrisisRules.EVENT_SEED, CrisisRules.EVENT_STREAM)
	state.score = ScoreRules.empty_block()
	state.objective = {"met": 0, "status": "active"}
	state.cards = Cards.open_block(run_serial, region_value, _normal_progression(progression), opening_population())
	if state.cards.is_empty():
		return null
	return state


func duplicate_state() -> P6State:
	var copy := P18State.new()
	copy._copy_chronicle(self)
	copy.profile = profile
	copy.talents = talents.duplicate()
	copy.carry = carry.duplicate()
	copy.carry_before = carry_before.duplicate()
	copy.prepared = prepared
	copy.score = score.duplicate(true)
	copy.neutral_fixture = false
	copy.cards = cards.duplicate(true)
	return copy


func is_challenge() -> bool:
	return false


func run_name() -> String:
	return run_name_of(slot_key, serial)


func progression() -> Dictionary:
	return (cards.get("progression", Prog.empty_ranks()) as Dictionary).duplicate()


func pending_offer() -> Dictionary:
	return Cards.pending(cards) if not cards.is_empty() else {}


func card_commits() -> int:
	return Cards.commits(cards)


# --- Canonical form --------------------------------------------------------------

func to_dict_checked(errors: Array[String]) -> Dictionary:
	var data := super.to_dict_checked(errors)
	if data.is_empty():
		return {}
	data["format"] = P18_FORMAT
	data["schema_version"] = P18_SCHEMA_VERSION
	var block: Variant = Wire.to_wire(cards, Cards.block_schema(), "cards", errors)
	if typeof(block) == TYPE_NIL:
		errors.append("p18_slot: cards is missing or malformed")
		return {}
	data["cards"] = block
	return data


## Strict inverse of to_dict_checked() followed by validate(); null with errors.
static func decode_p18(data: Variant, errors: Array[String]) -> P18State:
	if typeof(data) != TYPE_DICTIONARY:
		errors.append("p18_slot: expected a dictionary")
		return null
	var d: Dictionary = data
	var keys := p18_keys()
	if d.size() != keys.size() or not d.has_all(keys):
		errors.append("p18_slot: expected exactly keys %s" % [keys])
		return null
	for key in ["format", "profile", "run_id", "scenario", "schema_version", "slot_key", "status"]:
		if typeof(d[key]) != TYPE_STRING:
			errors.append("p18_slot: %s must be a string" % key)
			return null
	if d["format"] != P18_FORMAT or d["schema_version"] != P18_SCHEMA_VERSION or not P18_SLOTS.has(d["scenario"]):
		errors.append("p18_slot: unsupported format, schema version or scenario")
		return null
	var parts := {}
	var schemas := {
		"calendar": Climate.calendar_schema(), "cards": Cards.block_schema(), "chronicle": P15ScoreRules.rows_schema(),
		"crises": CrisisRules.crises_schema(), "eligible": Policy.eligible_schema(), "folded": Chronicle.folded_schema(),
		"legacy": Legacy.block_schema(), "memory": Policy.memory_schema(), "objective": OBJECTIVE_SCHEMA, "policy": Policy.stances_schema(),
		"political": Politics.values_schema(), "run": RUN_SCHEMA, "score": ScoreRules.block_schema(),
	}
	for key in schemas:
		var value: Variant = Wire.from_wire(d[key], schemas[key], "p18_slot." + key, errors)
		if typeof(value) == TYPE_NIL:
			return null
		parts[key] = value
	var optional := {"crisis": CrisisRules.record_schema(), "policy_record": Policy.record_schema(), "politics": P15PoliticsRules.politics_schema(),
		"previous": OBJECTIVE_SCHEMA}
	for key in optional:
		var value: Variant = _from_or_empty(d[key], optional[key], "p18_slot." + key, errors)
		if typeof(value) == TYPE_NIL:
			return null
		parts[key] = value
	var generation_value: Variant = Wire.from_wire(d["generation"], "nat", "p18_slot.generation", errors)
	var total_value: Variant = Wire.from_wire(d["total"], "nat", "p18_slot.total", errors)
	if typeof(generation_value) == TYPE_NIL or typeof(total_value) == TYPE_NIL:
		return null
	var state := P18State.new()
	state.town = P18TownScript.decode_p18(d["town"], errors)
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
	state.cards = parts["cards"]
	var problems := state.validate()
	if not problems.is_empty():
		errors.append_array(problems)
		return null
	return state


# --- Validation ------------------------------------------------------------------

## The peak the Chronicle shows: the opening population and every closing of
## a survived month (folded months through their peak population, which is
## the opening population of each folded month and so the closing of the one
## before it).
func chronicle_peak() -> int:
	var peak := opening_population()
	if int(folded.get("months", 0)) > 0:
		peak = maxi(peak, int(folded["peak_population"]))
	for row in chronicle:
		peak = maxi(peak, int(row["population"]))
		if row["survived"]:
			peak = maxi(peak, int(row["population_after"]))
	return peak


## The offered month of threshold t from the visible rows: 1 + the first town
## month whose survived closing reached t; 0 when no visible row reached it.
func reached_month(t: int) -> int:
	var months: int = folded.get("months", 0)
	for i in chronicle.size():
		var row: Dictionary = chronicle[i]
		if row["survived"] and int(row["population_after"]) >= t:
			return months + i + 2
	return 0


## Internal consistency of a slot: P16's checks with the P18 identity and
## generation rule, then the card block replayed from the run and its effects
## on the town (buildings, founded buildings, inputs), the peak from the
## Chronicle and the month of every milestone offer.
func validate() -> Array[String]:
	var errors: Array[String] = []
	if not P18_SLOTS.has(scenario) or run_id != P18_RUN_ID or slot_key != "normal" or profile != "normal" or neutral_fixture:
		errors.append("p18_slot: unknown slot, run id or profile")
		return errors
	if town == null or not town is P18TownScript or town.run_id != run_id:
		errors.append("p18_slot: the town does not belong to this slot")
		return errors
	errors.append_array(town.validate())
	errors.append_array(Climate.validate_calendar(calendar))
	if not errors.is_empty():
		return errors
	if town.region() != Geo.region_for_run(serial):
		errors.append("p18_slot: the region %s is not the fixed region of this run" % Geo.region_key(town.region()))
		return errors
	var view := climate()
	if view.is_empty():
		errors.append("p18_slot: calendar month out of range")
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
	if not P18_STATUSES.has(status) or status != objective["status"]:
		errors.append("p18_slot: status out of range or not the objective's")
		return errors
	var sealed := sealed_months()
	errors.append_array(Legacy.block_errors(legacy_block(), "normal", sealed))
	if typeof(Wire.to_wire(cards, Cards.block_schema(), "cards", errors)) == TYPE_NIL or not errors.is_empty():
		return errors
	var commits := Cards.commits(cards)
	if sealed != town.month - 1 or generation - started != sealed + commits or town.generation != sealed + commits or serial < 1 \
			or serial > SERIAL_MAX or started > generation:
		errors.append("p18_slot: run, months, card commits and generations do not fit")
		return errors
	if sealed == 0 and town.geography["carry"] != P16R.zero_carry():
		errors.append("p18_slot: a run opens with no regional carry")
		return errors
	if (sealed == 0) != politics.is_empty() or (sealed == 0) != crisis.is_empty() or (sealed == 0) != policy_record.is_empty() \
			or (sealed == 0) != previous.is_empty():
		errors.append("p18_slot: last-month records do not fit the run")
		return errors
	if sealed > 0 and int(politics["debt_months"]) != int(town.research["debt_months"]):
		errors.append("p18_slot: the debt duration does not match the last month")
		return errors
	if rng.get_draw_count() < sealed or events.get_draw_count() < sealed * CrisisRules.GENERATION_CALLS:
		errors.append("p18_slot: random streams do not match the sealed months")
		return errors
	errors.append_array(P15ScoreRules.validate_rows(chronicle, folded, score, total))
	if not errors.is_empty():
		return errors
	errors.append_array(Cards.validate_block(cards, serial, town.region(), opening_population()))
	if not errors.is_empty():
		return errors
	errors.append_array(_card_effect_errors(sealed))
	if errors.is_empty():
		errors.append_array(_card_month_errors())
	return errors


## The ledger in the town: every building counter is the opening's (none)
## plus the claimed cards, the inputs are the claimed technologies', and
## before the first Seal the homes are the opening's plus the Cottage rows.
func _card_effect_errors(sealed: int) -> Array[String]:
	var errors: Array[String] = []
	var ledger: Dictionary = cards["ledger"]
	for kind in P15R.PROJECT_KIND_IDS:
		if int(town.buildings[kind]) != int((ledger["built"] as Dictionary).get(kind, 0)):
			errors.append("p18_slot: %d %s but the cards claimed %d" % [town.buildings[kind], kind, (ledger["built"] as Dictionary).get(kind, 0)])
			return errors
	if not Cards.same(town.fixture_inputs, P18R.inputs_for(ledger["technologies"])):
		errors.append("p18_slot: the town's inputs are not the claimed technologies'")
		return errors
	if sealed == 0 and int(town.housing_units) != P18_OPENING_HOMES + int(ledger["homes"]):
		errors.append("p18_slot: the opening homes do not match the claimed cards")
	return errors


## The peak is the Chronicle's; a pending offer belongs to the open month
## and a finished run has none; every milestone offer came in the month after
## the survived Seal that first reached it (exact while no month is folded).
func _card_month_errors() -> Array[String]:
	var errors: Array[String] = []
	if int(cards["peak"]) != chronicle_peak():
		errors.append("p18_slot: the milestone peak %d is not the Chronicle's %d" % [cards["peak"], chronicle_peak()])
		return errors
	var offer := Cards.pending(cards)
	if not offer.is_empty() and (is_finished() or int(offer["month"]) != town.month):
		errors.append("p18_slot: a pending milestone card belongs to the open month of an active run")
		return errors
	var months: int = folded.get("months", 0)
	var entries: Array = (cards["history"] as Array).duplicate()
	if not offer.is_empty():
		entries.append(offer)
	for e in entries:
		var month: int = e["month"]
		if month > town.month:
			errors.append("p18_slot: a milestone card offered after the open month")
			return errors
		if int(e["index"]) == 0:
			continue
		var expected := reached_month(int(e["threshold"]))
		var wrong: bool = month != expected if months == 0 else (month > expected if expected > 0 else month > months + 1)
		if wrong:
			errors.append("p18_slot: milestone %d was offered in month %d, not after the Seal that reached it" % [e["threshold"], month])
			return errors
	return errors
