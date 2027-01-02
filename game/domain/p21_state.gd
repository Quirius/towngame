class_name P21State
extends "res://domain/p20_state.gd"
## One P21 slot: exactly the P20 slot (calendar, politics, crises, policies,
## run, Chronicle, Legacy snapshot, P12 score, treasury, region, town, cards,
## Ambition and difficulty blocks) plus the Church block (P21Church.
## block_schema), under its own format towngame.p21_slot and run id
## p21-normal, so it never reads, writes or reinterprets a P1-P20 save.
##
## Cards. The card block has the P18 shape with the P21 rules
## (domain/p21_cards.gd): the P18 cards plus the four Church cards, every hand
## replayed with the Church claims of the history before it.
##
## Opening. Exactly P20's open_p20 (region, opening hand, Progression and
## talent snapshot, Ambition tiers, founding gates) with the P21 card rules
## and no Church. The opening milestone is below the Church gate, so its hand
## is P20's.
##
## Generations. One per Seal, one per card commit, one per decision that was
## offered and one per Church subsidy commit:
##   generation - started = sealed months + card commits + ambition commit
##                          + difficulty commit + subsidy commits
## and the town generation counts the same, so a plan frozen before any of
## them is stale.
##
## The Church is canonical:
##   status, Almshouse and Chapter house = the Church cards of the history;
##   founded / controlled = the months of the Church and Open Control cards;
##   the transition = max(0, 2 - months since Open Control);
##   the credibility = the last Church month's, with only the Church cards
##     of the open month applied after it (or the founding value);
##   no Church month yet <=> founded in the open month (treasury 0);
##   the Lord's treasury = the last Chronicle row's closing less the subsidy
##     the last Seal paid (no Church: exactly the closing).
const Church := preload("res://domain/p21_church.gd")
const ChurchCards := preload("res://domain/p21_cards.gd")

const P21_FORMAT := "towngame.p21_slot"
const P21_SCHEMA_VERSION := "1"
const P21_SLOTS := {"normal": "Normal"}
const P21_RUN_ID := "p21-normal"

## P21Church.block_schema().
var church: Dictionary = {}


static func p21_keys() -> Array:
	var keys: Array = p20_keys()
	keys.append("church")
	keys.sort()
	return keys


## Fixed opening of P21 run run_serial at slot generation token: the P20
## opening with the P21 card rules and the empty Church. null when the P20
## opening cannot be drawn or the gates or tiers are impossible.
static func open_p21(token: int, run_serial: int, ranks: Dictionary, progression: Dictionary, unlocked: Dictionary, gates: Dictionary) -> P21State:
	var base := open_p20(token, run_serial, ranks, progression, unlocked, gates)
	if base == null:
		return null
	var state := P21State.new()
	state._copy_p18(base)
	state.ambition = base.ambition.duplicate(true)
	state.difficulty = base.difficulty.duplicate(true)
	state.run_id = P21_RUN_ID
	state.town.run_id = P21_RUN_ID
	state.cards = ChurchCards.open_block(run_serial, state.region(), base.cards["progression"], opening_population())
	if state.cards.is_empty():
		return null
	state.church = Church.empty_block()
	return state


func duplicate_state() -> P6State:
	var copy := P21State.new()
	copy._copy_p18(self)
	copy.ambition = ambition.duplicate(true)
	copy.difficulty = difficulty.duplicate(true)
	copy.church = church.duplicate(true)
	return copy


func church_founded() -> bool:
	return Church.is_founded(church)


func church_controlled() -> bool:
	return Church.is_controlled(church)


## Subsidy commits (one generation each).
func church_commits() -> int:
	return int(church.get("commits", 0))


## The Church claims of the card history.
func church_claims() -> Dictionary:
	return ChurchCards.claims_of(cards.get("history", []))


## The derived progress of the run's Ambition: P19's over the card history
## without the Church entries (civic claims never change a specialization
## tier, so the progress is the same).
func ambition_progress() -> Dictionary:
	return Ambitions.progress_of(ambition, chronicle, int(folded.get("months", 0)), ChurchCards.p18_history(cards.get("history", [])))


# --- Canonical form --------------------------------------------------------------

func to_dict_checked(errors: Array[String]) -> Dictionary:
	var data := super.to_dict_checked(errors)
	if data.is_empty():
		return {}
	data["format"] = P21_FORMAT
	data["schema_version"] = P21_SCHEMA_VERSION
	var block: Variant = Wire.to_wire(church, Church.block_schema(), "church", errors)
	if typeof(block) == TYPE_NIL:
		errors.append("p21_slot: church is missing or malformed")
		return {}
	data["church"] = block
	return data


## Strict inverse of to_dict_checked() followed by validate(); null with errors.
static func decode_p21(data: Variant, errors: Array[String]) -> P21State:
	if typeof(data) != TYPE_DICTIONARY:
		errors.append("p21_slot: expected a dictionary")
		return null
	var d: Dictionary = data
	var keys := p21_keys()
	if d.size() != keys.size() or not d.has_all(keys):
		errors.append("p21_slot: expected exactly keys %s" % [keys])
		return null
	for key in ["format", "profile", "run_id", "scenario", "schema_version", "slot_key", "status"]:
		if typeof(d[key]) != TYPE_STRING:
			errors.append("p21_slot: %s must be a string" % key)
			return null
	if d["format"] != P21_FORMAT or d["schema_version"] != P21_SCHEMA_VERSION or not P21_SLOTS.has(d["scenario"]):
		errors.append("p21_slot: unsupported format, schema version or scenario")
		return null
	var parts := {}
	var schemas := {
		"ambition": Ambitions.block_schema(), "church": Church.block_schema(), "difficulty": Difficulty.block_schema(),
		"calendar": Climate.calendar_schema(), "cards": Cards.block_schema(), "chronicle": P15ScoreRules.rows_schema(),
		"crises": CrisisRules.crises_schema(), "eligible": Policy.eligible_schema(), "folded": Chronicle.folded_schema(),
		"legacy": Legacy.block_schema(), "memory": Policy.memory_schema(), "objective": OBJECTIVE_SCHEMA, "policy": Policy.stances_schema(),
		"political": Politics.values_schema(), "run": RUN_SCHEMA, "score": ScoreRules.block_schema(),
	}
	for key in schemas:
		var value: Variant = Wire.from_wire(d[key], schemas[key], "p21_slot." + key, errors)
		if typeof(value) == TYPE_NIL:
			return null
		parts[key] = value
	var optional := {"crisis": CrisisRules.record_schema(), "policy_record": Policy.record_schema(), "politics": P15PoliticsRules.politics_schema(),
		"previous": OBJECTIVE_SCHEMA}
	for key in optional:
		var value: Variant = _from_or_empty(d[key], optional[key], "p21_slot." + key, errors)
		if typeof(value) == TYPE_NIL:
			return null
		parts[key] = value
	var generation_value: Variant = Wire.from_wire(d["generation"], "nat", "p21_slot.generation", errors)
	var total_value: Variant = Wire.from_wire(d["total"], "nat", "p21_slot.total", errors)
	if typeof(generation_value) == TYPE_NIL or typeof(total_value) == TYPE_NIL:
		return null
	var state := P21State.new()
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
	state.church = parts["church"]
	var problems := state.validate()
	if not problems.is_empty():
		errors.append_array(problems)
		return null
	return state


# --- Validation ------------------------------------------------------------------

## P20State.validate()'s checks in the same order with the P21 identity, the
## P21 card replay and the P21 generation rule (subsidy commits count), then
## the Church (_church_errors).
func validate() -> Array[String]:
	var errors: Array[String] = []
	if not P21_SLOTS.has(scenario) or run_id != P21_RUN_ID or slot_key != "normal" or profile != "normal" or neutral_fixture:
		errors.append("p21_slot: unknown slot, run id or profile")
		return errors
	if town == null or not town is P18TownScript or town.run_id != run_id:
		errors.append("p21_slot: the town does not belong to this slot")
		return errors
	errors.append_array(Difficulty.validate_block(difficulty))
	errors.append_array(Church.validate_block(church))
	if not errors.is_empty():
		return errors
	var level := applied_level()
	errors.append_array(town.validate())
	errors.append_array(Climate.validate_calendar(calendar))
	if not errors.is_empty():
		return errors
	if town.region() != Geo.region_for_run(serial):
		errors.append("p21_slot: the region %s is not the fixed region of this run" % Geo.region_key(town.region()))
		return errors
	var view := climate()
	if view.is_empty():
		errors.append("p21_slot: calendar month out of range")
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
		errors.append("p21_slot: status out of range or not the objective's")
		return errors
	var sealed := sealed_months()
	errors.append_array(Legacy.block_errors(legacy_block(), "normal", sealed))
	if typeof(Wire.to_wire(cards, Cards.block_schema(), "cards", errors)) == TYPE_NIL or not errors.is_empty():
		return errors
	errors.append_array(Ambitions.validate_block(ambition))
	if not errors.is_empty():
		return errors
	if not ambitions_open() and (str(ambition["status"]) != "declined" or ambition["unlocked"] != Ambitions.all_tier_one()):
		errors.append("p21_slot: the Ambitions were locked when this run was founded")
		return errors
	var commits := Cards.commits(cards)
	var decided := ambition_commits()
	var chosen := difficulty_commits()
	var tended := church_commits()
	var steps := sealed + commits + decided + chosen + tended
	if sealed != town.month - 1 or generation - started != steps or town.generation != steps or serial < 1 or serial > SERIAL_MAX \
			or started > generation:
		errors.append("p21_slot: run, months, card commits, decisions, subsidy commits and generations do not fit")
		return errors
	if difficulty_pending() and (sealed > 0 or commits > 0 or decided > 0 or tended > 0):
		errors.append("p21_slot: the difficulty is decided before the Ambition, the first card and the first Seal")
		return errors
	if ambition_pending() and (sealed > 0 or commits > 0 or tended > 0):
		errors.append("p21_slot: the Ambition is decided before the first card and the first Seal")
		return errors
	var folded_months: int = folded.get("months", 0)
	if folded_months == 0 and ambition["carry"] != Ambitions.zero_progress():
		errors.append("p21_slot: no folded months, so no carried Ambition progress")
		return errors
	if int(ambition["carry"]["months"]) > folded_months:
		errors.append("p21_slot: more carried Ambition months than folded months")
		return errors
	if sealed == 0 and town.geography["carry"] != P16R.zero_carry():
		errors.append("p21_slot: a run opens with no regional carry")
		return errors
	if (sealed == 0) != politics.is_empty() or (sealed == 0) != crisis.is_empty() or (sealed == 0) != policy_record.is_empty() \
			or (sealed == 0) != previous.is_empty():
		errors.append("p21_slot: last-month records do not fit the run")
		return errors
	if sealed > 0 and int(politics["debt_months"]) != int(town.research["debt_months"]):
		errors.append("p21_slot: the debt duration does not match the last month")
		return errors
	if sealed > 0 and int(crisis["pressure_next"]) != Difficulty.pressure_at(level, index):
		errors.append("p21_slot: the crisis record does not hold this run's World Pressure")
		return errors
	if rng.get_draw_count() < sealed or events.get_draw_count() < sealed * CrisisRules.GENERATION_CALLS:
		errors.append("p21_slot: random streams do not match the sealed months")
		return errors
	for row in chronicle:
		if int(row["pressure"]) != Difficulty.pressure_at(level, int(row["index"])):
			errors.append("p21_slot: a Chronicle month does not hold this run's World Pressure")
			return errors
	errors.append_array(P15ScoreRules.validate_rows(chronicle, folded, score, total))
	if not errors.is_empty():
		return errors
	errors.append_array(ChurchCards.validate_block(cards, serial, town.region(), opening_population()))
	if not errors.is_empty():
		return errors
	errors.append_array(_card_effect_errors(sealed))
	if errors.is_empty():
		errors.append_array(_card_month_errors())
	if errors.is_empty():
		errors.append_array(_church_errors(sealed))
	if errors.is_empty() and Ambitions.is_chosen(ambition):
		errors.append_array(Ambitions.progress_errors(ambition_progress(), ambition["family"], int(ambition["tier"]), "p21_slot.ambition"))
	return errors


## The Church against the card history, the open month, the last Church
## month and the Lord's treasury (see the header).
func _church_errors(sealed: int) -> Array[String]:
	var errors: Array[String] = []
	var history: Array = cards["history"]
	var claims := ChurchCards.claims_of(history)
	var expected := Church.NONE
	if int(claims["church"]) > 0:
		expected = Church.CONTROLLED if int(claims["open_control"]) > 0 else Church.INDEPENDENT
	if str(church["status"]) != expected or bool(church["almshouse"]) != (int(claims["almshouse"]) > 0) \
			or bool(church["chapter_house"]) != (int(claims["chapter_house"]) > 0):
		errors.append("p21_slot: the Church does not follow from the claimed cards")
		return errors
	var last := Church.last_of(church)
	if Church.is_founded(church):
		if int(church["founded"]) != ChurchCards.month_of(history, "church") or int(church["controlled"]) != ChurchCards.month_of(history, "open_control"):
			errors.append("p21_slot: the Church cards were not claimed in the months the Church holds")
			return errors
		var controlled: int = church["controlled"]
		if int(church["transition"]) != (maxi(0, Church.TRANSITION_MONTHS - (int(town.month) - controlled)) if controlled > 0 else 0):
			errors.append("p21_slot: the political transition does not follow from Open Control")
			return errors
		var credibility := Church.CREDIBILITY_START
		var then_status := Church.INDEPENDENT
		var from_index := -1
		if last.is_empty():
			if int(church["founded"]) != int(town.month) or int(church["treasury"]) != 0:
				errors.append("p21_slot: a Church without a sealed month was founded in the open month")
				return errors
		else:
			if int(last["month"]) != int(town.month) - 1:
				errors.append("p21_slot: the last Church month is not the last sealed month")
				return errors
			var was_controlled: bool = controlled > 0 and controlled <= int(last["month"])
			if str(last["status"]) != (Church.CONTROLLED if was_controlled else Church.INDEPENDENT):
				errors.append("p21_slot: the last Church month does not hold the Church's status then")
				return errors
			credibility = int(last["credibility_after"])
			then_status = str(last["status"])
		# The Church cards of the open month after the last Church month (or
		# from the founding), in order.
		for i in history.size():
			var e: Dictionary = history[i]
			var id := str(e["chosen"])
			if not ChurchCards.is_church(id):
				continue
			if not last.is_empty() and int(e["month"]) <= int(last["month"]):
				continue
			if id == "church":
				from_index = i
				credibility = Church.CREDIBILITY_START
				then_status = Church.INDEPENDENT
			elif id == "chapter_house":
				credibility = maxi(credibility, mini(Church.ceiling_of(then_status, true), credibility + Church.CHAPTER_CREDIBILITY_GAIN))
			elif id == "open_control":
				then_status = Church.CONTROLLED
				credibility = maxi(0, credibility - Church.CONTROL_CREDIBILITY_LOSS)
		if last.is_empty() and from_index < 0:
			errors.append("p21_slot: a founded Church without its founding card")
			return errors
		if int(church["credibility"]) != credibility:
			errors.append("p21_slot: the Church's credibility does not follow from its last month and cards")
			return errors
	if sealed > 0 and not chronicle.is_empty():
		var closing := int(chronicle.back()["treasury"]["closing"])
		var paid := int(last.get("subsidy", 0)) if not last.is_empty() else 0
		if not last.is_empty() and int(last["lord_closing"]) != closing:
			errors.append("p21_slot: the last Church month does not hold the Lord's closing treasury")
			return errors
		if int(town.stocks["coin"]) != closing - paid:
			errors.append("p21_slot: the Lord's treasury is not the last closing less the Church subsidy paid")
			return errors
	return errors
