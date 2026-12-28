class_name P16ReplayDiagnostic
extends RefCounted
## In-memory, repeatable P16 Geography replay (no storage access, no UI).
##
## Runs twice and independently through the real P16 resolver and codec:
##   * regional: P16 Normal run 1 (its own region) sealed REGIONAL_MONTHS
##     months by the region-aware strategy (P16Strategy "regional");
##   * regions: for each of the six regions, the first run number that draws
##     it, sealed REGION_MONTHS months by the regional strategy (real, savable
##     slots: the codec checks every region against its run number);
##   * challenge: the Timber Road verified route, which must complete in
##     August 1256;
##   * identity: IDENTITY_MONTHS months of the P15 research player on P15
##     Normal and the same choices on the neutral P16 fixture; the P15 and
##     P16 records, slots, rows and both random streams must be equal once
##     the geography block is removed.
## Every month: the forecast equals the Seal and draws nothing beyond P15's
## (one political roll, one crisis generation); P15's labor, works, research
## and treasury identities hold; the geography identities hold (regional
## output and carry, capacity, availability, crisis severity); the slot
## round-trips through the P16 codec every ROUND_TRIP_EVERY months and at the
## end. The digest covers every P16 Chronicle row, town and score block.
## PINNED_SHA256 records the independently
## observed digest verified by the staging entry-point runs.
const SlotScript := preload("res://domain/p16_state.gd")
const Month := preload("res://domain/p16_month.gd")
const Rules := preload("res://domain/p16_rules.gd")
const P15Rules := preload("res://domain/p15_rules.gd")
const Geo := preload("res://domain/p16_geography.gd")
const Strategy := preload("res://app/p16_strategy.gd")
const Codec := preload("res://persistence/p16_generation_codec.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const P15Slot := preload("res://domain/p15_state.gd")
const P15Month := preload("res://domain/p15_month.gd")
const P15Diagnostic := preload("res://app/p15_replay_diagnostic.gd")
const P15Strategy := preload("res://app/p15_strategy.gd")
const P14Diagnostic := preload("res://app/p14_replay_diagnostic.gd")
const P13Strategy := preload("res://app/p13_strategy.gd")
const P13Slot := preload("res://domain/p13_state.gd")
const CrisisRules := preload("res://domain/p12_crises.gd")
const MarketRules := preload("res://domain/p13_market.gd")
const RngScript := preload("res://domain/deterministic_rng.gd")

const REGIONAL_MONTHS := 60
const REGION_MONTHS := 24
const IDENTITY_MONTHS := 24
const IDENTITY_PLAYER := "research"
const ROUND_TRIP_EVERY := 12
const SERIAL_SEARCH := 512
const PINNED_SHA256 := "429063c2539da46c079c43d996a7d232e0a516e460da0aee9f8385cb749e0947"


## The geography identities of one month (see the header of P16Rules).
@warning_ignore("integer_division")
static func geography_problems(record: Dictionary) -> Array[String]:
	var problems: Array[String] = []
	var g: Dictionary = record["geography"]
	var region := Geo.region(str(g["archetype"]), str(g["trait"]))
	if not Geo.valid_region(region, true) or g["coefficients"] != Geo.coefficients(region):
		problems.append("the geography coefficients do not derive from the region")
		return problems
	for job in P15Rules.JOB_IDS:
		var r: String = P15Rules.P3.JOB_RESOURCES[job]
		var e: Dictionary = g["production"][r]
		var units: int = int(e["base"]) * int(e["pct"]) + int(e["carry_before"])
		if int(e["pct"]) != Geo.production_pct(region, r) or int(e["made"]) != units / 100 or int(e["carry_after"]) != units % 100 \
				or int(record["workforce"]["output"][job]) != int(e["made"]) or int(g["carry_after"][r]) != int(e["carry_after"]):
			problems.append("%s regional output does not follow from its yield and carry" % r)
	var t: Dictionary = g["trade"]
	if int(t["capacity"]) != int(t["capacity_base"]) * Geo.capacity_pct(region) / 100 or int(record["market"]["capacity"]) != int(t["capacity"]) \
			or int(record["market"]["capacity_next"]) != int(t["capacity_next"]):
		problems.append("the regional trade capacity does not follow from the Market capacity")
	for good in Geo.GOODS:
		var a: Dictionary = t["availability"][good]
		if int(a["supply"]) != int(a["supply_base"]) * int(a["supply_pct"]) / 100 or int(a["demand"]) != int(a["demand_base"]) * int(a["demand_pct"]) / 100:
			problems.append("%s availability does not follow from its quote" % good)
		var q: Dictionary = record["works"]["plank_quote"] if good == Rules.PLANKS else record["market"]["quotes"][good]
		if int(q["supply"]) != int(a["supply"]) or int(q["demand"]) != int(a["demand"]):
			problems.append("%s quote is not the regional one" % good)
	var c: Dictionary = g["crisis"]
	if int(c["drought"]["kept"]) != Geo.adjusted_kept(region, "drought", int(c["drought"]["kept_base"])) \
			or int(c["storms"]["kept"]) != Geo.adjusted_kept(region, "storms", int(c["storms"]["kept_base"])) \
			or int(c["epidemic"]["absent"]) != Geo.adjusted_sick(region, int(c["epidemic"]["absent_base"])):
		problems.append("crisis severity does not follow from the region")
	if not c["drought"]["active"] and int(c["drought"]["kept"]) != 100 or not c["storms"]["active"] and int(c["storms"]["kept"]) != 100 \
			or not c["epidemic"]["active"] and int(c["epidemic"]["absent"]) != 0:
		problems.append("the region created a crisis effect without a crisis")
	if int(record["research"]["institutions"]["infirmary"]["before"]) != int(c["epidemic"]["sick"]):
		problems.append("the Infirmary does not work on the regional sickness")
	return problems


static func seal(slot: Variant, plan: Variant, codec: Variant, lines: PackedStringArray, errors: Array[String]) -> Variant:
	var label := "%s %s month %d" % [slot.scenario, Geo.region_key(slot.region()), slot.town.month]
	var frozen: Variant = plan.freeze()
	var draws := [slot.rng.get_draw_count(), slot.events.get_draw_count()]
	var before_text: String = slot.to_text()
	var forecast := Month.project(slot, frozen)
	if not forecast.is_ok() or [slot.rng.get_draw_count(), slot.events.get_draw_count()] != draws or slot.to_text() != before_text:
		errors.append(label + ": the forecast failed, drew or changed the slot: %s" % [forecast.get_errors()])
		return null
	var step := Month.resolve(slot, frozen)
	if not step.is_ok():
		errors.append(label + ": " + "; ".join(PackedStringArray(step.get_errors())))
		return null
	var record: Dictionary = step.get_outcome()["record"]
	if Rules.record_text(forecast.get_record()) != Rules.record_text(record):
		errors.append(label + ": the forecast differs from its Seal")
		return null
	var problems := P15Diagnostic.labor_problems(record)
	problems.append_array(P15Diagnostic.works_problems(record))
	problems.append_array(P15Diagnostic.research_problems(record, slot.town.fixture_inputs))
	problems.append_array(geography_problems(record))
	if not problems.is_empty():
		errors.append(label + ": " + problems[0])
		return null
	var next: Variant = step.get_state()
	if int(next.rng.get_draw_count()) - int(draws[0]) < 1 or int(next.events.get_draw_count()) - int(draws[1]) < CrisisRules.GENERATION_CALLS:
		errors.append(label + ": the Seal did not draw its political roll and crisis generation")
		return null
	if next.region() != slot.region():
		errors.append(label + ": the region changed during the run")
		return null
	var expected := Month.project_politics(slot, record, Month.split(frozen)[1])
	for key in ["unrest_after", "legitimacy_after", "risk_bp", "debt_pressure", "debt_erosion"]:
		if expected.is_empty() or int(expected[key]) != int(next.politics[key]):
			errors.append(label + ": the expected political month differs from the Seal (%s)" % key)
			return null
	if codec != null and (next.sealed_months() % ROUND_TRIP_EVERY == 0 or next.is_finished()):
		var encode_errors: Array[String] = []
		var text: String = codec.encode(next, step.get_outcome(), encode_errors)
		var back: Variant = codec.decode(text) if not text.is_empty() else null
		if back == null or not back.is_valid() or back.get_state().to_text() != next.to_text():
			errors.append("%s does not round-trip: %s %s" % [label, encode_errors, back.get_errors() if back != null else []])
			return null
	lines.append(JSON.stringify(next.chronicle.back(), "", true) + JSON.stringify(next.town.to_dict(), "", true)
		+ JSON.stringify(next.score, "", true) + next.status + str(next.total))
	return next


## The first run number whose region is region (within SERIAL_SEARCH); 0 if none.
static func serial_of(region: Dictionary) -> int:
	for s in range(1, SERIAL_SEARCH + 1):
		if Geo.region_for_run(s) == region:
			return s
	return 0


## A P16 Normal slot of run number serial with the seed variants of P13-P15.
static func normal_slot(serial: int, seed: int, talents: Dictionary) -> Variant:
	var slot: Variant = SlotScript.open_p16("normal", 0, serial, talents)
	if seed != 1250:
		slot.calendar["seed"] = seed
		slot.events = RngScript.from_seed(seed, CrisisRules.EVENT_STREAM)
		slot.rng = RngScript.from_seed(seed, P13Slot.POLITICAL_STREAM)
	return slot


## A P16 Normal run played by strategy name for months; tallies of the region.
static func play_slot(slot: Variant, name: String, months: int, lines: PackedStringArray, errors: Array[String], codec: Variant = null) -> Dictionary:
	var tally := {"made": {"food": 0, "stone": 0, "wood": 0}, "delta": {"food": 0, "stone": 0, "wood": 0}, "bought": 0, "sold": 0, "paid": 0,
		"earned": 0, "capacity_short": 0, "crisis_months": 0, "crisis_harm_delta": 0, "research_points": 0}
	for i in months:
		if slot.is_finished():
			break
		var plan: Variant = Strategy.plan_for(name, slot)
		if plan == null:
			errors.append("%s: no plan" % name)
			return {}
		var ignored: Array[String] = []
		var record: Dictionary = Month.simulate(slot, plan.freeze(), ignored)
		var next: Variant = seal(slot, plan, codec, lines, errors)
		if next == null:
			return {}
		if not record.is_empty():
			var g: Dictionary = record["geography"]
			for r in Geo.RESOURCES:
				tally["made"][r] += int(g["production"][r]["made"])
				tally["delta"][r] += int(g["production"][r]["delta"])
			for r in Rules.STORED:
				tally["bought"] += int(record["ledger"][r]["market_bought"])
				tally["sold"] += int(record["ledger"][r]["market_sold"])
			tally["paid"] += int(record["market"]["paid"])
			tally["earned"] += int(record["market"]["earned"])
			tally["capacity_short"] += maxi(0, int(g["trade"]["capacity_base"]) - int(g["trade"]["capacity"]))
			var c: Dictionary = g["crisis"]
			if c["drought"]["active"] or c["storms"]["active"] or c["epidemic"]["active"]:
				tally["crisis_months"] += 1
			tally["crisis_harm_delta"] += (int(c["drought"]["kept_base"]) - int(c["drought"]["kept"])) + (int(c["storms"]["kept_base"]) - int(c["storms"]["kept"])) \
				+ (int(c["epidemic"]["sick"]) - int(c["epidemic"]["sick_base"]))
			tally["research_points"] += int(record["research"]["work"]["points"])
		slot = next
	return {"status": slot.status, "total": slot.total, "months": slot.sealed_months(), "people": P15Strategy._people(slot),
		"region": Geo.region_key(slot.region()), "serial": slot.serial, "buildings": slot.town.buildings.duplicate(), "tally": tally,
		"coin": slot.town.stocks["coin"]}


static func play(name: String, months: int, serial: int, seed: int, lines: PackedStringArray, errors: Array[String], codec: Variant = null) -> Dictionary:
	return play_slot(normal_slot(serial, seed, Strategy.talents_of(name)), name, months, lines, errors, codec)


## The Timber Road route: Food 9, Stone 8, Wood 8 and Wood and Stone export
## orders (defaults: reserve 20 / 10, limit 12) in June, then June, July
## and August sealed unchanged.
static func challenge_route(lines: PackedStringArray, errors: Array[String]) -> Dictionary:
	var codec := Codec.new("geography")
	var slot: Variant = SlotScript.open_p16("geography", 0, 1, Legacy.empty_ranks())
	var coins := []
	var food := []
	var exported := []
	for i in SlotScript.CHALLENGE_MONTHS:
		var plan: Variant = Month.open_plan(slot, errors)
		if plan == null:
			errors.append("geography: no plan")
			return {}
		if i == 0 and not plan.apply_edits({P15Rules.P3.ASSIGN_PREFIX + "food": 9, P15Rules.P3.ASSIGN_PREFIX + "stone": 8, P15Rules.P3.ASSIGN_PREFIX + "wood": 8,
				MarketRules.choice_id("wood", "side"): "export", MarketRules.choice_id("stone", "side"): "export"}, errors):
			errors.append("geography: the route plan was rejected")
			return {}
		var next: Variant = seal(slot, plan, codec, lines, errors)
		if next == null:
			return {}
		slot = next
		coins.append(slot.town.stocks["coin"])
		food.append(slot.town.stocks["food"])
		exported.append(slot.objective.get("exported", 0))
	return {"status": slot.status, "coins": coins, "food": food, "exported": exported, "months": slot.sealed_months(), "date": slot.month_index()}


## The unchanged plan of the challenge (no route): it must fail in August
## (8 field hands make 17 Food here, 20 in a neutral region).
static func challenge_unchanged(errors: Array[String]) -> Dictionary:
	var slot: Variant = SlotScript.open_p16("geography", 0, 1, Legacy.empty_ranks())
	var food := []
	for i in SlotScript.CHALLENGE_MONTHS:
		if slot.is_finished():
			break
		var plan: Variant = Month.open_plan(slot, errors)
		if plan == null:
			errors.append("geography unchanged: no plan")
			return {}
		var step := Month.resolve(slot, plan.freeze())
		if not step.is_ok():
			errors.append("geography unchanged: " + "; ".join(PackedStringArray(step.get_errors())))
			return {}
		slot = step.get_state()
		food.append(slot.town.stocks["food"])
	return {"status": slot.status, "months": slot.sealed_months(), "food": food}


## The P15 slot and its neutral P16 twin for seed (same seed variants).
static func pair(seed: int, talents: Dictionary) -> Array:
	var p15: Variant = P15Slot.open_p15("normal", 0, 1, talents)
	var p16: Variant = SlotScript.neutral_copy(SlotScript.open_p16("normal", 0, 1, talents))
	for slot in [p15, p16]:
		if seed != 1250:
			slot.calendar["seed"] = seed
			slot.events = RngScript.from_seed(seed, CrisisRules.EVENT_STREAM)
			slot.rng = RngScript.from_seed(seed, P13Slot.POLITICAL_STREAM)
	return [p15, p16]


## One paired month: [P15 after, P16 after, P15 record, P16 record] or []
## with errors; equal once the geography block is removed.
static func identity_step(name: String, p15: Variant, p16: Variant, errors: Array[String]) -> Array:
	var label := "identity %s month %d" % [name, p15.town.month]
	var plan: Variant = P15Strategy.plan_for(name, p15)
	if plan == null:
		errors.append(label + ": no P15 plan")
		return []
	var choices: Dictionary = plan.freeze().get_choices()
	var a := P15Month.resolve(p15, P15Month.freeze(p15, choices))
	var frozen := Month.freeze(p16, choices)
	var draws := [p16.rng.get_draw_count(), p16.events.get_draw_count()]
	var forecast := Month.project(p16, frozen)
	if not forecast.is_ok() or [p16.rng.get_draw_count(), p16.events.get_draw_count()] != draws:
		errors.append(label + ": the P16 forecast failed or drew: %s" % [forecast.get_errors()])
		return []
	var b := Month.resolve(p16, frozen)
	if not a.is_ok() or not b.is_ok():
		errors.append(label + ": a Seal failed: %s %s" % [a.get_errors(), b.get_errors()])
		return []
	var ra: Dictionary = a.get_outcome()["record"]
	var rb: Dictionary = b.get_outcome()["record"]
	if Rules.record_text(forecast.get_record()) != Rules.record_text(rb):
		errors.append(label + ": the P16 forecast differs from its Seal")
		return []
	if JSON.stringify(Rules.strip_wrapper(ra), "", true) != JSON.stringify(Rules.strip_wrapper(rb), "", true):
		errors.append(label + ": the neutral P16 record differs from P15")
		return []
	var next_a: Variant = a.get_state()
	var next_b: Variant = b.get_state()
	if slot_text(next_a) != slot_text(next_b):
		errors.append(label + ": the neutral P16 slot differs from P15")
		return []
	return [next_a, next_b, ra, rb]


## The choices sealed on P15 (record ra, slot next_a) sealed again on the
## neutral P16 slot: [P16 after, P16 record] or [] with errors. The forecast
## draws nothing and equals the Seal; record and slot equal P15's once the
## geography block is removed.
static func neutral_step(label: String, choices: Dictionary, ra: Dictionary, next_a: Variant, p16: Variant, errors: Array[String]) -> Array:
	var frozen := Month.freeze(p16, choices)
	var draws := [p16.rng.get_draw_count(), p16.events.get_draw_count()]
	var forecast := Month.project(p16, frozen)
	if not forecast.is_ok() or [p16.rng.get_draw_count(), p16.events.get_draw_count()] != draws:
		errors.append(label + ": the P16 forecast failed or drew: %s" % [forecast.get_errors()])
		return []
	var b := Month.resolve(p16, frozen)
	if not b.is_ok():
		errors.append(label + ": the P16 Seal failed: %s" % [b.get_errors()])
		return []
	var rb: Dictionary = b.get_outcome()["record"]
	if Rules.record_text(forecast.get_record()) != Rules.record_text(rb):
		errors.append(label + ": the P16 forecast differs from its Seal")
		return []
	if JSON.stringify(Rules.strip_wrapper(ra), "", true) != JSON.stringify(Rules.strip_wrapper(rb), "", true):
		errors.append(label + ": the neutral P16 record differs from P15")
		return []
	var next_b: Variant = b.get_state()
	if slot_text(next_a) != slot_text(next_b):
		errors.append(label + ": the neutral P16 slot differs from P15")
		return []
	return [next_b, rb]


## The four slots of a P13 player (P13 twin, P14, P15, neutral P16) for seed.
static func chain(name: String, seed: int) -> Array:
	var three := P15Diagnostic.triplets(name, seed)
	var p16: Variant = SlotScript.neutral_copy(SlotScript.open_p16("normal", 0, 1, P13Strategy.talents_of(name)))
	if seed != 1250:
		p16.calendar["seed"] = seed
		p16.events = RngScript.from_seed(seed, CrisisRules.EVENT_STREAM)
		p16.rng = RngScript.from_seed(seed, P13Slot.POLITICAL_STREAM)
	return [three[0], three[1], three[2], p16]


## One month of a P13 player through P13 -> P14 -> P15 (P15's own identity
## step) and the same P15 choices on the neutral P16 slot: [P13, P14, P15,
## P16 after, P15 record, P16 record] or [] with errors.
static func chain_step(name: String, twin: Variant, p14: Variant, p15: Variant, p16: Variant, errors: Array[String]) -> Array:
	var label := "identity %s month %d" % [name, p15.town.month]
	var twin_plan: Variant = P13Strategy.plan_for(name, twin)
	if twin_plan == null:
		errors.append(label + ": no P13 plan")
		return []
	var choices := P15Diagnostic.twin_choices(P14Diagnostic.twin_choices(twin_plan, p14), p15)
	var step := P15Diagnostic.identity_step(name, twin, p14, p15, errors)
	if step.is_empty():
		return []
	var neutral := neutral_step(label, choices, step[4], step[2], p16, errors)
	if neutral.is_empty():
		return []
	return [step[0], step[1], step[2], neutral[0], step[4], neutral[1]]


## The P15 research player on P15 Normal against the same choices on the
## neutral P16 fixture: equal once the geography block is removed, every month.
static func identity(months: int, errors: Array[String], name: String = IDENTITY_PLAYER, seed: int = 1250) -> Dictionary:
	var two := pair(seed, P15Strategy.talents_of(name))
	var p15: Variant = two[0]
	var p16: Variant = two[1]
	var compared := 0
	for i in months:
		if p15.is_finished() or p16.is_finished():
			break
		var step := identity_step(name, p15, p16, errors)
		if step.is_empty():
			return {}
		p15 = step[0]
		p16 = step[1]
		compared += 1
	if p15.is_finished() != p16.is_finished() or p15.status != p16.status or int(p15.total) != int(p16.total):
		errors.append("identity %s: the runs end differently" % name)
		return {}
	return {"months": compared, "status": p16.status, "total": p16.total, "survived": p16.score["survived"]}


## The comparable part of a P15 or P16 slot without the geography block: the
## last row, the opening town, score, politics, crises, policies, total,
## status, both random streams and the talent carry.
static func slot_text(slot: Variant) -> String:
	return JSON.stringify(Rules.strip_wrapper([slot.chronicle.back() if not slot.chronicle.is_empty() else {}, slot.town.to_opening(), slot.score,
		slot.political, slot.politics, slot.crises, slot.crisis, slot.policy, slot.memory, slot.eligible, slot.total, slot.status,
		slot.rng.to_dict(), slot.events.to_dict(), slot.carry]), "", true)


static func replay() -> Dictionary:
	var errors: Array[String] = []
	var lines := PackedStringArray()
	var regions := {}
	for region in Geo.all_regions():
		var serial := serial_of(region)
		if serial == 0:
			errors.append("no run number draws %s" % Geo.region_key(region))
			continue
		regions[Geo.region_key(region)] = play("regional", REGION_MONTHS, serial, 1250, lines, errors, Codec.new("normal"))
	var routes := {
		"regional": play("regional", REGIONAL_MONTHS, 1, 1250, lines, errors, Codec.new("normal")),
		"regions": regions,
		"challenge": challenge_route(lines, errors),
		"unchanged": challenge_unchanged(errors),
		"identity": identity(IDENTITY_MONTHS, errors),
	}
	if errors.is_empty() and routes["challenge"].get("status", "") != "complete":
		errors.append("the Timber Road route did not complete (%s)" % routes["challenge"].get("status", "?"))
	if errors.is_empty() and routes["unchanged"].get("status", "") != "failed":
		errors.append("the unchanged Timber Road plan did not fail (%s)" % routes["unchanged"].get("status", "?"))
	var months := int(routes["regional"].get("months", 0)) + int(routes["challenge"].get("months", 0))
	for key in regions:
		months += int(regions[key].get("months", 0))
	return {"complete": errors.is_empty(), "months": months, "sha256": "\n".join(lines).sha256_text(), "routes": routes, "errors": errors}


static func run() -> Dictionary:
	var first := replay()
	var second := replay()
	var agree: bool = first.complete and second.complete and first.sha256 == second.sha256
	var pinned := not PINNED_SHA256.is_empty()
	var errors: Array[String] = []
	errors.append_array(first.errors)
	if not agree and first.complete:
		errors.append("independent replays differ")
	return {
		"ok": agree and (not pinned or first.sha256 == PINNED_SHA256), "complete": first.complete and second.complete, "agree": agree,
		"pinned": pinned, "months": first.months, "sha256": first.sha256, "expected": PINNED_SHA256, "routes": first.routes, "errors": errors,
	}


static func format_status(result: Dictionary) -> String:
	var digest: String = result.sha256
	if not result.complete:
		return "P16 geography replay: FAIL (%s)" % ("; ".join(PackedStringArray(result.errors)) if not (result.errors as Array).is_empty() else "incomplete")
	if not result.agree:
		return "P16 geography replay: FAIL (independent runs differ)"
	if not result.pinned:
		return "P16 geography replay: SELF-MATCH (%s, not pinned)" % digest.left(8)
	if result.ok:
		return "P16 geography replay: MATCH (%s)" % digest.left(8)
	return "P16 geography replay: FAIL (%s, expected %s)" % [digest.left(8), (result.expected as String).left(8)]


static func summary(result: Dictionary) -> Dictionary:
	return {
		"run_kind": "p16_geography", "ok": result.ok, "complete": result.complete, "agree": result.agree, "pinned": result.pinned,
		"months": result.months, "sha256": result.sha256, "expected": result.expected, "routes": result.routes, "errors": result.errors,
		"status": format_status(result),
	}
