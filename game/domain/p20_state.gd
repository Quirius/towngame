class_name P20State
extends "res://domain/p19_state.gd"
## One P20 slot: exactly the P19 slot (calendar, politics, crises, policies,
## run, Chronicle, Legacy snapshot, P12 score, treasury, region, town, cards
## and the Ambition block) plus the difficulty block
## (P20Difficulty.block_schema: level, rules and the founding gate snapshot),
## under its own format towngame.p20_slot and run id p20-normal, so it never
## reads, writes or reinterprets a P1-P19 save.
##
## Opening. Exactly P19's open_p19 (region, opening hand, Progression and
## talent snapshot, Ambition tiers) with the founding gates of the verified
## profile:
##   Hard open       the difficulty is pending (its own commit, first);
##   Hard locked     the run is Normal from its opening (no commit, no
##                   choice shown);
##   Ambitions open  the Ambition is pending (P19's commit, after the
##                   difficulty);
##   Ambitions locked  the Ambition is "declined" from its opening with all
##                   Tier I (no commit, no choice shown, no progress).
## The order of a founding is difficulty, region reveal, Ambition, cards.
##
## Generations. One per Seal, one per card commit and one per decision that
## was actually offered:
##   generation - started = sealed months + card commits + ambition commit
##                          + difficulty commit
## and the town generation counts the same, so a plan frozen before any of
## them is stale. A slot with a sealed month, a card commit or a decided
## Ambition has its difficulty decided.
##
## The level is applied by every reader of World Pressure (P20Pressure) and
## by the Seal (P20Month); the Chronicle rows keep the effective pressure of
## their month. The run's final score is P20Difficulty.final_score of its
## total.
const Difficulty := preload("res://domain/p20_difficulty.gd")
const PressureRules := preload("res://domain/p20_pressure.gd")

const P20_FORMAT := "towngame.p20_slot"
const P20_SCHEMA_VERSION := "1"
const P20_SLOTS := {"normal": "Normal"}
const P20_RUN_ID := "p20-normal"

## P20Difficulty.block_schema().
var difficulty: Dictionary = {}


static func p20_keys() -> Array:
	var keys: Array = p19_keys()
	keys.append("difficulty")
	keys.sort()
	return keys


## Fixed opening of P20 run run_serial at slot generation token: the P19
## opening with the ranks, Progression ranks and Ambition tiers, plus the
## founding gates. null when the P19 opening cannot be drawn, the gates are
## impossible, or tiers above I are given while the Ambitions are locked.
static func open_p20(token: int, run_serial: int, ranks: Dictionary, progression: Dictionary, unlocked: Dictionary, gates: Dictionary) -> P20State:
	var gate := Difficulty.normal_gates(gates)
	if gate.is_empty():
		return null
	var tiers := Ambitions.normal_unlocked(unlocked)
	if tiers.is_empty() or (not bool(gate["ambitions"]) and tiers != Ambitions.all_tier_one()):
		return null
	var base := open_p19(token, run_serial, ranks, progression, tiers)
	if base == null:
		return null
	var state := P20State.new()
	state._copy_p18(base)
	state.ambition = base.ambition.duplicate(true)
	state.run_id = P20_RUN_ID
	state.town.run_id = P20_RUN_ID
	if not bool(gate["ambitions"]):
		state.ambition["status"] = "declined"
	state.difficulty = Difficulty.open_block(gate)
	return state


func duplicate_state() -> P6State:
	var copy := P20State.new()
	copy._copy_p18(self)
	copy.ambition = ambition.duplicate(true)
	copy.difficulty = difficulty.duplicate(true)
	return copy


## normal, hard or pending.
func difficulty_level() -> String:
	return str(difficulty.get("level", Difficulty.NORMAL))


## The level the rules apply (pending plays as Normal; nothing can be sealed
## while it is pending).
func applied_level() -> String:
	return Difficulty.applied(difficulty_level())


func is_hard() -> bool:
	return difficulty_level() == Difficulty.HARD


func difficulty_pending() -> bool:
	return Difficulty.is_pending(difficulty)


func difficulty_commits() -> int:
	return 0 if difficulty.is_empty() else Difficulty.commits(difficulty)


## The founding gate snapshot {ambitions, hard}.
func founding_gates() -> Dictionary:
	return (difficulty.get("unlocked", Difficulty.closed_gates()) as Dictionary).duplicate()


func ambitions_open() -> bool:
	return bool(founding_gates().get("ambitions", false))


func hard_open() -> bool:
	return bool(founding_gates().get("hard", false))


## 1 once the Ambition was decided by its own commit (0 while pending and
## for a run founded with the Ambitions locked).
func ambition_commits() -> int:
	return super.ambition_commits() if ambitions_open() else 0


## The effective World Pressure of the open month.
func world_pressure() -> int:
	return Difficulty.pressure_at(applied_level(), month_index())


## The run's final score: the Chronicle total times the difficulty factor.
func final_score() -> int:
	return Difficulty.final_score(applied_level(), total)


## The P12 crisis modifiers of the open month at the run's level, without the
## region (Normal: exactly P16's).
func base_crisis_modifiers() -> Dictionary:
	if applied_level() == Difficulty.NORMAL:
		return super.base_crisis_modifiers()
	var view := climate()
	return PressureRules.modifiers(applied_level(), Climate.modifiers(view), crises) if not view.is_empty() else {}


# --- Canonical form --------------------------------------------------------------

func to_dict_checked(errors: Array[String]) -> Dictionary:
	var data := super.to_dict_checked(errors)
	if data.is_empty():
		return {}
	data["format"] = P20_FORMAT
	data["schema_version"] = P20_SCHEMA_VERSION
	var block: Variant = Wire.to_wire(difficulty, Difficulty.block_schema(), "difficulty", errors)
	if typeof(block) == TYPE_NIL:
		errors.append("p20_slot: difficulty is missing or malformed")
		return {}
	data["difficulty"] = block
	return data


## Strict inverse of to_dict_checked() followed by validate(); null with errors.
static func decode_p20(data: Variant, errors: Array[String]) -> P20State:
	if typeof(data) != TYPE_DICTIONARY:
		errors.append("p20_slot: expected a dictionary")
		return null
	var d: Dictionary = data
	var keys := p20_keys()
	if d.size() != keys.size() or not d.has_all(keys):
		errors.append("p20_slot: expected exactly keys %s" % [keys])
		return null
	for key in ["format", "profile", "run_id", "scenario", "schema_version", "slot_key", "status"]:
		if typeof(d[key]) != TYPE_STRING:
			errors.append("p20_slot: %s must be a string" % key)
			return null
	if d["format"] != P20_FORMAT or d["schema_version"] != P20_SCHEMA_VERSION or not P20_SLOTS.has(d["scenario"]):
		errors.append("p20_slot: unsupported format, schema version or scenario")
		return null
	var parts := {}
	var schemas := {
		"ambition": Ambitions.block_schema(), "difficulty": Difficulty.block_schema(),
		"calendar": Climate.calendar_schema(), "cards": Cards.block_schema(), "chronicle": P15ScoreRules.rows_schema(),
		"crises": CrisisRules.crises_schema(), "eligible": Policy.eligible_schema(), "folded": Chronicle.folded_schema(),
		"legacy": Legacy.block_schema(), "memory": Policy.memory_schema(), "objective": OBJECTIVE_SCHEMA, "policy": Policy.stances_schema(),
		"political": Politics.values_schema(), "run": RUN_SCHEMA, "score": ScoreRules.block_schema(),
	}
	for key in schemas:
		var value: Variant = Wire.from_wire(d[key], schemas[key], "p20_slot." + key, errors)
		if typeof(value) == TYPE_NIL:
			return null
		parts[key] = value
	var optional := {"crisis": CrisisRules.record_schema(), "policy_record": Policy.record_schema(), "politics": P15PoliticsRules.politics_schema(),
		"previous": OBJECTIVE_SCHEMA}
	for key in optional:
		var value: Variant = _from_or_empty(d[key], optional[key], "p20_slot." + key, errors)
		if typeof(value) == TYPE_NIL:
			return null
		parts[key] = value
	var generation_value: Variant = Wire.from_wire(d["generation"], "nat", "p20_slot.generation", errors)
	var total_value: Variant = Wire.from_wire(d["total"], "nat", "p20_slot.total", errors)
	if typeof(generation_value) == TYPE_NIL or typeof(total_value) == TYPE_NIL:
		return null
	var state := P20State.new()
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
	state.difficulty = parts["difficulty"]
	var problems := state.validate()
	if not problems.is_empty():
		errors.append_array(problems)
		return null
	return state


# --- Validation ------------------------------------------------------------------

## P19State.validate()'s checks in the same order with the P20 identity, the
## active crises at the run's level, and the P20 generation rule; then the
## difficulty block (its own form, decided first), the Ambition block of the
## founding gates (locked: declined with all Tier I), the effective pressure
## of every visible Chronicle row, and the Ambition's derived progress.
func validate() -> Array[String]:
	var errors: Array[String] = []
	if not P20_SLOTS.has(scenario) or run_id != P20_RUN_ID or slot_key != "normal" or profile != "normal" or neutral_fixture:
		errors.append("p20_slot: unknown slot, run id or profile")
		return errors
	if town == null or not town is P18TownScript or town.run_id != run_id:
		errors.append("p20_slot: the town does not belong to this slot")
		return errors
	errors.append_array(Difficulty.validate_block(difficulty))
	if not errors.is_empty():
		return errors
	var level := applied_level()
	errors.append_array(town.validate())
	errors.append_array(Climate.validate_calendar(calendar))
	if not errors.is_empty():
		return errors
	if town.region() != Geo.region_for_run(serial):
		errors.append("p20_slot: the region %s is not the fixed region of this run" % Geo.region_key(town.region()))
		return errors
	var view := climate()
	if view.is_empty():
		errors.append("p20_slot: calendar month out of range")
		return errors
	var index := month_index()
	errors.append_array(PressureRules.validate_active(level, crises, index))
	errors.append_array(Politics.validate_values(political))
	errors.append_array(Policy.validate_stances(policy))
	errors.append_array(Policy.validate_memory(memory))
	errors.append_array(Policy.validate_eligible(eligible, index, calendar["origin"]))
	errors.append_array(ScoreRules.validate_block(score))
	if not errors.is_empty():
		return errors
	if not P18_STATUSES.has(status) or status != objective["status"]:
		errors.append("p20_slot: status out of range or not the objective's")
		return errors
	var sealed := sealed_months()
	errors.append_array(Legacy.block_errors(legacy_block(), "normal", sealed))
	if typeof(Wire.to_wire(cards, Cards.block_schema(), "cards", errors)) == TYPE_NIL or not errors.is_empty():
		return errors
	errors.append_array(Ambitions.validate_block(ambition))
	if not errors.is_empty():
		return errors
	if not ambitions_open() and (str(ambition["status"]) != "declined" or ambition["unlocked"] != Ambitions.all_tier_one()):
		errors.append("p20_slot: the Ambitions were locked when this run was founded")
		return errors
	var commits := Cards.commits(cards)
	var decided := ambition_commits()
	var chosen := difficulty_commits()
	var steps := sealed + commits + decided + chosen
	if sealed != town.month - 1 or generation - started != steps or town.generation != steps or serial < 1 or serial > SERIAL_MAX \
			or started > generation:
		errors.append("p20_slot: run, months, card commits, decisions and generations do not fit")
		return errors
	if difficulty_pending() and (sealed > 0 or commits > 0 or decided > 0):
		errors.append("p20_slot: the difficulty is decided before the Ambition, the first card and the first Seal")
		return errors
	if ambition_pending() and (sealed > 0 or commits > 0):
		errors.append("p20_slot: the Ambition is decided before the first card and the first Seal")
		return errors
	var folded_months: int = folded.get("months", 0)
	if folded_months == 0 and ambition["carry"] != Ambitions.zero_progress():
		errors.append("p20_slot: no folded months, so no carried Ambition progress")
		return errors
	if int(ambition["carry"]["months"]) > folded_months:
		errors.append("p20_slot: more carried Ambition months than folded months")
		return errors
	if sealed == 0 and town.geography["carry"] != P16R.zero_carry():
		errors.append("p20_slot: a run opens with no regional carry")
		return errors
	if (sealed == 0) != politics.is_empty() or (sealed == 0) != crisis.is_empty() or (sealed == 0) != policy_record.is_empty() \
			or (sealed == 0) != previous.is_empty():
		errors.append("p20_slot: last-month records do not fit the run")
		return errors
	if sealed > 0 and int(politics["debt_months"]) != int(town.research["debt_months"]):
		errors.append("p20_slot: the debt duration does not match the last month")
		return errors
	if sealed > 0 and int(crisis["pressure_next"]) != Difficulty.pressure_at(level, index):
		errors.append("p20_slot: the crisis record does not hold this run's World Pressure")
		return errors
	if rng.get_draw_count() < sealed or events.get_draw_count() < sealed * CrisisRules.GENERATION_CALLS:
		errors.append("p20_slot: random streams do not match the sealed months")
		return errors
	for row in chronicle:
		if int(row["pressure"]) != Difficulty.pressure_at(level, int(row["index"])):
			errors.append("p20_slot: a Chronicle month does not hold this run's World Pressure")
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
		errors.append_array(Ambitions.progress_errors(ambition_progress(), ambition["family"], int(ambition["tier"]), "p20_slot.ambition"))
	return errors
