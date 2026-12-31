class_name P19State
extends "res://domain/p18_state.gd"
## One P19 slot: exactly the P18 slot (calendar, politics, crises, policies,
## run, Chronicle, Legacy snapshot, P12 score, treasury, region, town and the
## card block) plus the ambition block (P19Ambitions.block_schema: status,
## family, tier, the tiers unlocked at founding and the carry of folded rows),
## under its own format towngame.p19_slot and run id p19-normal, so it never
## reads, writes or reinterprets a P1-P18 save.
##
## Opening. Exactly P18's open_p18 (region, opening hand, Progression and
## talent snapshot) with the ambition pending and the founding snapshot of the
## unlocked tiers. The ambition is decided by one commit of its own, before
## the first Seal and before any card commit (P19Month.select).
##
## Generations. One per Seal, one per card commit and one for the decision:
##   generation - started = sealed months + card commits + decided (0 or 1)
## and the town's own generation counts the same, so a plan frozen before the
## decision is stale. A slot with a sealed month or a card commit is decided.
##
## Progress is never stored: it is P19Ambitions.progress_of(ambition,
## chronicle, folded months, card history), a pure function of the canonical
## history; only rows folded out of the Chronicle (after 240 months) leave
## their effect in ambition.carry (zero while nothing is folded).
const Ambitions := preload("res://domain/p19_ambitions.gd")

const P19_FORMAT := "towngame.p19_slot"
const P19_SCHEMA_VERSION := "1"
const P19_SLOTS := {"normal": "Normal"}
const P19_RUN_ID := "p19-normal"

## P19Ambitions.block_schema().
var ambition: Dictionary = {}


static func p19_keys() -> Array:
	var keys: Array = p18_keys()
	keys.append("ambition")
	keys.sort()
	return keys


## Fixed opening of P19 Normal run run_serial at slot generation token: the
## P18 opening with the ranks and Progression ranks, plus the pending
## ambition with the founding unlock snapshot. null when the P18 opening
## cannot be drawn or unlocked is out of range.
static func open_p19(token: int, run_serial: int, ranks: Dictionary, progression: Dictionary, unlocked: Dictionary) -> P19State:
	var unlocks := Ambitions.normal_unlocked(unlocked)
	if unlocks.is_empty():
		return null
	var base := open_p18(token, run_serial, ranks, progression)
	if base == null:
		return null
	var state := P19State.new()
	state._copy_p18(base)
	state.run_id = P19_RUN_ID
	state.town.run_id = P19_RUN_ID
	state.ambition = Ambitions.open_block(unlocks)
	return state


func _copy_p18(other: P18State) -> void:
	_copy_chronicle(other)
	profile = other.profile
	talents = other.talents.duplicate()
	carry = other.carry.duplicate()
	carry_before = other.carry_before.duplicate()
	prepared = other.prepared
	score = other.score.duplicate(true)
	neutral_fixture = false
	cards = other.cards.duplicate(true)


func duplicate_state() -> P6State:
	var copy := P19State.new()
	copy._copy_p18(self)
	copy.ambition = ambition.duplicate(true)
	return copy


func ambition_pending() -> bool:
	return Ambitions.is_pending(ambition)


## 1 once the ambition is decided (chosen or declined), else 0.
func ambition_commits() -> int:
	return 0 if ambition.is_empty() or Ambitions.is_pending(ambition) else 1


## The derived progress of the run's Ambition (zero without one).
func ambition_progress() -> Dictionary:
	return Ambitions.progress_of(ambition, chronicle, int(folded.get("months", 0)), cards.get("history", []))


func ambition_unlocked() -> Dictionary:
	return (ambition.get("unlocked", {}) as Dictionary).duplicate()


# --- Canonical form --------------------------------------------------------------

func to_dict_checked(errors: Array[String]) -> Dictionary:
	var data := super.to_dict_checked(errors)
	if data.is_empty():
		return {}
	data["format"] = P19_FORMAT
	data["schema_version"] = P19_SCHEMA_VERSION
	var block: Variant = Wire.to_wire(ambition, Ambitions.block_schema(), "ambition", errors)
	if typeof(block) == TYPE_NIL:
		errors.append("p19_slot: ambition is missing or malformed")
		return {}
	data["ambition"] = block
	return data


## Strict inverse of to_dict_checked() followed by validate(); null with errors.
static func decode_p19(data: Variant, errors: Array[String]) -> P19State:
	if typeof(data) != TYPE_DICTIONARY:
		errors.append("p19_slot: expected a dictionary")
		return null
	var d: Dictionary = data
	var keys := p19_keys()
	if d.size() != keys.size() or not d.has_all(keys):
		errors.append("p19_slot: expected exactly keys %s" % [keys])
		return null
	for key in ["format", "profile", "run_id", "scenario", "schema_version", "slot_key", "status"]:
		if typeof(d[key]) != TYPE_STRING:
			errors.append("p19_slot: %s must be a string" % key)
			return null
	if d["format"] != P19_FORMAT or d["schema_version"] != P19_SCHEMA_VERSION or not P19_SLOTS.has(d["scenario"]):
		errors.append("p19_slot: unsupported format, schema version or scenario")
		return null
	var parts := {}
	var schemas := {
		"ambition": Ambitions.block_schema(),
		"calendar": Climate.calendar_schema(), "cards": Cards.block_schema(), "chronicle": P15ScoreRules.rows_schema(),
		"crises": CrisisRules.crises_schema(), "eligible": Policy.eligible_schema(), "folded": Chronicle.folded_schema(),
		"legacy": Legacy.block_schema(), "memory": Policy.memory_schema(), "objective": OBJECTIVE_SCHEMA, "policy": Policy.stances_schema(),
		"political": Politics.values_schema(), "run": RUN_SCHEMA, "score": ScoreRules.block_schema(),
	}
	for key in schemas:
		var value: Variant = Wire.from_wire(d[key], schemas[key], "p19_slot." + key, errors)
		if typeof(value) == TYPE_NIL:
			return null
		parts[key] = value
	var optional := {"crisis": CrisisRules.record_schema(), "policy_record": Policy.record_schema(), "politics": P15PoliticsRules.politics_schema(),
		"previous": OBJECTIVE_SCHEMA}
	for key in optional:
		var value: Variant = _from_or_empty(d[key], optional[key], "p19_slot." + key, errors)
		if typeof(value) == TYPE_NIL:
			return null
		parts[key] = value
	var generation_value: Variant = Wire.from_wire(d["generation"], "nat", "p19_slot.generation", errors)
	var total_value: Variant = Wire.from_wire(d["total"], "nat", "p19_slot.total", errors)
	if typeof(generation_value) == TYPE_NIL or typeof(total_value) == TYPE_NIL:
		return null
	var state := P19State.new()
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
	state.ambition = parts["ambition"]
	var problems := state.validate()
	if not problems.is_empty():
		errors.append_array(problems)
		return null
	return state


# --- Validation ------------------------------------------------------------------

## P18State.validate()'s checks in the same order with the P19 identity and
## the P19 generation rule (the decision is one more commit), then the
## ambition block: its own form, decided once anything happened, and its
## carry only after rows were folded.
func validate() -> Array[String]:
	var errors: Array[String] = []
	if not P19_SLOTS.has(scenario) or run_id != P19_RUN_ID or slot_key != "normal" or profile != "normal" or neutral_fixture:
		errors.append("p19_slot: unknown slot, run id or profile")
		return errors
	if town == null or not town is P18TownScript or town.run_id != run_id:
		errors.append("p19_slot: the town does not belong to this slot")
		return errors
	errors.append_array(town.validate())
	errors.append_array(Climate.validate_calendar(calendar))
	if not errors.is_empty():
		return errors
	if town.region() != Geo.region_for_run(serial):
		errors.append("p19_slot: the region %s is not the fixed region of this run" % Geo.region_key(town.region()))
		return errors
	var view := climate()
	if view.is_empty():
		errors.append("p19_slot: calendar month out of range")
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
		errors.append("p19_slot: status out of range or not the objective's")
		return errors
	var sealed := sealed_months()
	errors.append_array(Legacy.block_errors(legacy_block(), "normal", sealed))
	if typeof(Wire.to_wire(cards, Cards.block_schema(), "cards", errors)) == TYPE_NIL or not errors.is_empty():
		return errors
	errors.append_array(Ambitions.validate_block(ambition))
	if not errors.is_empty():
		return errors
	var commits := Cards.commits(cards)
	var decided := ambition_commits()
	if sealed != town.month - 1 or generation - started != sealed + commits + decided or town.generation != sealed + commits + decided \
			or serial < 1 or serial > SERIAL_MAX or started > generation:
		errors.append("p19_slot: run, months, card commits, decision and generations do not fit")
		return errors
	if decided == 0 and (sealed > 0 or commits > 0):
		errors.append("p19_slot: the Ambition is decided before the first card and the first Seal")
		return errors
	var folded_months: int = folded.get("months", 0)
	if folded_months == 0 and ambition["carry"] != Ambitions.zero_progress():
		errors.append("p19_slot: no folded months, so no carried Ambition progress")
		return errors
	if int(ambition["carry"]["months"]) > folded_months:
		errors.append("p19_slot: more carried Ambition months than folded months")
		return errors
	if sealed == 0 and town.geography["carry"] != P16R.zero_carry():
		errors.append("p19_slot: a run opens with no regional carry")
		return errors
	if (sealed == 0) != politics.is_empty() or (sealed == 0) != crisis.is_empty() or (sealed == 0) != policy_record.is_empty() \
			or (sealed == 0) != previous.is_empty():
		errors.append("p19_slot: last-month records do not fit the run")
		return errors
	if sealed > 0 and int(politics["debt_months"]) != int(town.research["debt_months"]):
		errors.append("p19_slot: the debt duration does not match the last month")
		return errors
	if rng.get_draw_count() < sealed or events.get_draw_count() < sealed * CrisisRules.GENERATION_CALLS:
		errors.append("p19_slot: random streams do not match the sealed months")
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
	if errors.is_empty() and Ambitions.is_chosen(ambition):
		errors.append_array(Ambitions.progress_errors(ambition_progress(), ambition["family"], int(ambition["tier"]), "p19_slot.ambition"))
	return errors
