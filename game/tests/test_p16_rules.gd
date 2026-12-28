extends SceneTree
## P16 Starting Geography rules, in memory (no storage, no UI), through the
## real P16 simulation (P16Rules.simulate) and month resolver (P16Month): the
## fixed tables and their bounds (every combination, every trait with an
## advantage and a drawback), the run-number region draw (coverage,
## stability, distribution, its own stream), validation of known archetypes
## and compatible traits, regional output with its carry before Legacy and
## the stores, trade capacity and availability (prices untouched, limits
## still bind), crisis severity only (timing and generation identical to the
## neutral control; Infirmary and Irrigation work once on the regional harm),
## forecast/Seal parity, no score bonus, the neutral identity with P15 and
## the exact Timber Road route.
const Rules := preload("res://domain/p16_rules.gd")
const Geo := preload("res://domain/p16_geography.gd")
const Town := preload("res://domain/p16_town.gd")
const Slot := preload("res://domain/p16_state.gd")
const Month := preload("res://domain/p16_month.gd")
const Strategy := preload("res://app/p16_strategy.gd")
const Replay := preload("res://app/p16_replay_diagnostic.gd")
const Codec := preload("res://persistence/p16_generation_codec.gd")
const P15Slot := preload("res://domain/p15_state.gd")
const P15Month := preload("res://domain/p15_month.gd")
const P15Rules := preload("res://domain/p15_rules.gd")
const P15Diagnostic := preload("res://app/p15_replay_diagnostic.gd")
const Market := preload("res://domain/p13_market.gd")
const PlankMarket := preload("res://domain/p14_market.gd")
const Crises := preload("res://domain/p12_crises.gd")
const ScoreRules := preload("res://domain/p12_score.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const P4 := preload("res://domain/p4_rules.gd")
const P13Strategy := preload("res://app/p13_strategy.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_test_tables()
	_test_generation()
	_test_validation()
	_test_opening()
	_test_production()
	_test_legacy_and_carry()
	_test_trade()
	_test_crisis_severity()
	_test_mitigation()
	_test_no_score_bonus()
	_test_identity()
	_test_challenge()
	_test_long_runs()
	print("test_p16_rules: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + label)


func _eq(actual: Variant, expected: Variant, label: String) -> void:
	_check(typeof(actual) == typeof(expected) and actual == expected, "%s (expected %s, got %s)" % [label, expected, actual])


func _normal(region: Dictionary, talents: Dictionary = {}) -> Variant:
	var serial := Replay.serial_of(region)
	_check(serial > 0, "a run number draws " + Geo.region_key(region))
	return Slot.open_p16("normal", 0, maxi(1, serial), talents if not talents.is_empty() else Legacy.empty_ranks())


func _plan(slot: Variant, edits: Dictionary = {}) -> Variant:
	var errors: Array[String] = []
	var plan: Variant = Month.open_plan(slot, errors)
	if plan != null and not edits.is_empty() and not plan.apply_edits(edits, errors):
		printerr("edits rejected: %s" % [errors])
		return null
	return plan


func _record(slot: Variant, edits: Dictionary = {}) -> Dictionary:
	var plan: Variant = _plan(slot, edits)
	if plan == null:
		return {}
	var errors: Array[String] = []
	var record := Month.simulate(slot, plan.freeze(), errors)
	if record.is_empty():
		printerr("simulate: %s" % [errors])
	return record


## Seals edits on slot; [next slot, record] or [] (a failed check).
func _seal(slot: Variant, edits: Dictionary, label: String) -> Array:
	var plan: Variant = _plan(slot, edits)
	if plan == null:
		_check(false, label + ": the plan is accepted")
		return []
	var frozen: Variant = plan.freeze()
	var forecast := Month.project(slot, frozen)
	var step := Month.resolve(slot, frozen)
	if not step.is_ok() or not forecast.is_ok():
		_check(false, label + ": seals (%s %s)" % [step.get_errors(), forecast.get_errors()])
		return []
	var record: Dictionary = step.get_outcome()["record"]
	_eq(Rules.record_text(forecast.get_record()), Rules.record_text(record), label + ": the forecast is the Seal")
	var problems := P15Diagnostic.labor_problems(record)
	problems.append_array(P15Diagnostic.works_problems(record))
	problems.append_array(P15Diagnostic.research_problems(record, slot.town.fixture_inputs))
	problems.append_array(Replay.geography_problems(record))
	_eq(problems, [] as Array[String], label + ": every P12-P16 identity holds")
	return [step.get_state(), record]


# --- Tables ----------------------------------------------------------------------------

func _test_tables() -> void:
	_eq(Geo.all_regions().size(), 6, "three archetypes with two traits each")
	for a in Geo.ARCHETYPES:
		_check((Geo.TRAITS[a] as Array).size() >= 2, a + ": at least two compatible traits")
	var seen := {}
	for t in Geo.TRAIT:
		_check(not seen.has(t), "traits are unique: " + t)
		seen[t] = true
		var spec: Dictionary = Geo.TRAIT[t]
		var good := 0
		var bad := 0
		for r in spec.get("production", {}):
			if int(spec["production"][r]) > 0:
				good += 1
			elif int(spec["production"][r]) < 0:
				bad += 1
		if int(spec.get("capacity", 0)) > 0:
			good += 1
		elif int(spec.get("capacity", 0)) < 0:
			bad += 1
		for k in spec.get("crisis", {}):
			if int(spec["crisis"][k]) < 0:
				good += 1
			elif int(spec["crisis"][k]) > 0:
				bad += 1
		_check(good >= 1 and bad >= 1, t + ": an advantage and a drawback")
	for region in Geo.all_regions():
		var key := Geo.region_key(region)
		var c := Geo.coefficients(region)
		for r in Geo.RESOURCES:
			_check(int(c["production"][r]) >= 75 and int(c["production"][r]) <= 125, key + ": production bounded")
		_check(int(c["capacity"]) >= 75 and int(c["capacity"]) <= 125, key + ": capacity bounded")
		for g in Geo.GOODS:
			for side in ["supply", "demand"]:
				_check(int(c[side][g]) >= 75 and int(c[side][g]) <= 125, key + ": availability bounded")
		for k in Geo.CRISES:
			_check(int(c["crisis"][k]) >= 75 and int(c["crisis"][k]) <= 125, key + ": crisis bounded")
			for kept in range(1, 101):
				var after := Geo.adjusted_kept(region, k, kept)
				_check(after >= 1 and after <= 100, key + ": kept output stays 1..100")
			_eq(Geo.adjusted_kept(region, k, 100), 100, key + ": no harm without a crisis")
		_eq(Geo.adjusted_sick(region, 0), 0, key + ": no sickness without an epidemic")
		# No combination reaches the safety clamp (the tables are the rule).
		for r in Geo.RESOURCES:
			_eq(int(c["production"][r]), 100 + Geo._delta(region, "production", r), key + ": production not clamped")
		_eq(int(c["capacity"]), 100 + Geo._delta(region, "capacity"), key + ": capacity not clamped")
		var view := Geo.view(region)
		_check(not (view["pros"] as Array).is_empty() and not (view["cons"] as Array).is_empty(), key + ": the reveal shows pros and cons")
	# The named archetype character.
	for t in Geo.TRAITS["plains"]:
		var r := Geo.region("plains", t)
		_check(Geo.production_pct(r, "food") > 100 and Geo.crisis_pct(r, "drought") > 100, "plains: Food advantage, drought vulnerability")
	for t in Geo.TRAITS["uplands"]:
		var r := Geo.region("uplands", t)
		_check(Geo.production_pct(r, "wood") > 100 and Geo.production_pct(r, "stone") > 100 and Geo.capacity_pct(r) < 100,
			"uplands: Wood and Stone advantage, weaker trade")
	for t in Geo.TRAITS["crossroads"]:
		var r := Geo.region("crossroads", t)
		_check(Geo.capacity_pct(r) > 100 and Geo.crisis_pct(r, "storms") > 100, "crossroads: trade access, storm exposure")
	_eq([Geo.production_pct(Geo.region("plains", "rich_soil"), "food"), Geo.crisis_pct(Geo.region("plains", "rich_soil"), "drought")], [125, 125],
		"Rich soil plains: Food +25%, drought harm +25%")
	_eq(Geo.capacity_pct(Geo.region("uplands", "dense_forest")), 80, "Dense forest uplands: trade -20%")
	_eq([Geo.capacity_pct(Geo.region("crossroads", "river_port")), Geo.crisis_pct(Geo.region("crossroads", "river_port"), "epidemic")], [125, 125],
		"River port: trade +25%, epidemic harm +25%")
	var n := Geo.neutral()
	var nc := Geo.coefficients(n)
	for r in Geo.RESOURCES:
		_eq(int(nc["production"][r]), 100, "neutral production exactly 100")
	for k in Geo.CRISES:
		_eq(int(nc["crisis"][k]), 100, "neutral crisis exactly 100")
	for i in range(0, 101):
		_eq(Geo.adjusted_sick(n, i), i, "neutral sickness exact")
		if i >= 1:
			_eq(Geo.adjusted_kept(n, "drought", i), i, "neutral drought exact")
	for amount in [0, 1, 7, 22, 999]:
		_eq(Geo.produce(amount, 100, 0), PackedInt64Array([amount, 0]), "neutral output exact, no carry")
	_eq(Geo.produce(22, 85, 0), PackedInt64Array([18, 70]), "22 Food at 85%: 18 and 70 hundredths carried")
	_eq(Geo.produce(22, 85, 70), PackedInt64Array([19, 40]), "the carry is paid out the next month")
	_eq(Geo.produce(8, 115, 0), PackedInt64Array([9, 20]), "8 Stone at 115%: 9 and 20 hundredths")
	_eq(Geo.produce(-1, 100, 0), PackedInt64Array(), "negative output refused")
	_eq(Geo.produce(1, 100, 100), PackedInt64Array(), "a carry of a whole unit refused")


# --- Generation -----------------------------------------------------------------------

func _test_generation() -> void:
	var counts := {}
	var traits := {}
	for a in Geo.ARCHETYPES:
		counts[a] = 0
	for s in range(1, 601):
		var r := Geo.region_for_run(s)
		_check(Geo.valid_region(r), "run %d draws a valid region" % s)
		_eq(Geo.region_for_run(s), r, "run %d draws the same region again" % s)
		counts[r["archetype"]] += 1
		traits[Geo.region_key(r)] = int(traits.get(Geo.region_key(r), 0)) + 1
	_eq(traits.size(), 6, "every combination is drawn")
	for a in Geo.ARCHETYPES:
		_check(int(counts[a]) >= 160 and int(counts[a]) <= 240, "%s drawn about a third of the time (%d of 600)" % [a, counts[a]])
		var first: int = traits.get(Geo.region_key(Geo.region(a, Geo.TRAITS[a][0])), 0)
		_check(first * 100 >= int(counts[a]) * 35 and first * 100 <= int(counts[a]) * 65, a + ": both traits about equally often")
	# The region has its own stream: the opening's political and event streams are P15's.
	var p15 := P15Slot.open_p15("normal", 0, 1, Legacy.empty_ranks())
	for s in [1, 2, 3, 17]:
		var p16 := Slot.open_p16("normal", 0, s, Legacy.empty_ranks())
		_eq([p16.rng.to_dict(), p16.events.to_dict(), p16.town.rng.to_dict()], [p15.rng.to_dict(), p15.events.to_dict(), p15.town.rng.to_dict()],
			"run %d: the region draws nothing from the monthly streams" % s)
		_eq(p16.region(), Geo.region_for_run(s), "run %d holds its own region" % s)
	_eq(Slot.open_p16("geography", 0, 1, Legacy.empty_ranks()).region(), Geo.region("uplands", "dense_forest"), "the challenge region is fixed")
	_eq(Slot.open_p16("geography", 5, 9, Legacy.empty_ranks()).region(), Geo.region("uplands", "dense_forest"), "for every attempt")


# --- Validation -----------------------------------------------------------------------

func _test_validation() -> void:
	_check(Rules.validate_geography(Rules.default_geography(Geo.region("plains", "rich_soil"))).is_empty(), "a known region is valid")
	_check(not Rules.validate_geography(Rules.default_geography(Geo.region("plains", "river_port"))).is_empty(), "an incompatible trait is refused")
	_check(not Rules.validate_geography(Rules.default_geography(Geo.region("tundra", "rich_soil"))).is_empty(), "an unknown archetype is refused")
	_check(not Rules.validate_geography(Rules.default_geography(Geo.neutral()), false).is_empty(), "the neutral fixture is refused for play")
	var forged := Rules.default_geography(Geo.region("plains", "rich_soil"))
	forged["bonus"] = 99
	_check(not Rules.validate_geography(forged).is_empty(), "a save-supplied coefficient is refused")
	var big := Rules.default_geography(Geo.region("plains", "rich_soil"))
	big["carry"]["food"] = 100
	_check(not Rules.validate_geography(big).is_empty(), "a carry of a whole unit is refused")
	var neutral_carry := Rules.default_geography(Geo.neutral())
	neutral_carry["carry"]["food"] = 5
	_check(not Rules.validate_geography(neutral_carry).is_empty(), "the neutral fixture carries nothing")
	var slot := Slot.open_p16("normal", 0, 1, Legacy.empty_ranks())
	_eq(slot.validate(), [] as Array[String], "the P16 Normal opening is valid")
	var other: Dictionary = Geo.all_regions()[0] if Geo.all_regions()[0] != slot.region() else Geo.all_regions()[1]
	var swapped: Variant = slot.duplicate_state()
	swapped.town.geography = Rules.default_geography(other)
	_check(not swapped.validate().is_empty(), "another region than the run's is refused")
	var neutral := Slot.neutral_copy(slot)
	_eq(neutral.validate(), [] as Array[String], "the neutral fixture validates in memory")
	var errors: Array[String] = []
	_eq(Codec.new("normal").encode(neutral, {}, errors), "", "the neutral fixture is never saved")
	var decoded := Slot.decode_p16(JSON.parse_string(neutral.to_text()), errors)
	_check(decoded == null, "a decoded neutral region is refused")


func _test_opening() -> void:
	var slot := Slot.open_p16("normal", 0, 1, Legacy.empty_ranks())
	var p15 := P15Slot.open_p15("normal", 0, 1, Legacy.empty_ranks())
	_eq(JSON.stringify(slot.town.to_opening(), "", true), JSON.stringify(p15.town.to_opening(), "", true), "the P16 opening town is P15's")
	_eq(slot.town.geo_carry(), Rules.zero_carry(), "no regional carry at the start")
	var c := Slot.open_p16("geography", 0, 1, Legacy.empty_ranks())
	_eq(c.validate(), [] as Array[String], "the Timber Road opening is valid")
	_eq([c.town.stocks, c.town.population, c.town.assignments, c.town.buildings["market"], c.town.trade_capacity()],
		[{"coin": 4, "food": 2, "stone": 10, "wood": 16}, {"adults": 30, "children": 8, "elderly": 2}, {"food": 8, "stone": 4, "wood": 6}, 1, 16],
		"Timber Road: 40 people, 2 Food, one Market, trade 16 (20 less 20%)")


# --- Production -----------------------------------------------------------------------

@warning_ignore("integer_division")
func _test_production() -> void:
	var p15 := P15Slot.open_p15("normal", 0, 1, Legacy.empty_ranks())
	var errors: Array[String] = []
	var p15_record := P15Month.simulate(p15, P15Month.open_plan(p15, errors).freeze(), errors)
	for region in Geo.all_regions():
		var key := Geo.region_key(region)
		var slot: Variant = _normal(region)
		var record := _record(slot)
		if record.is_empty() or p15_record.is_empty():
			_check(false, key + ": month 1 simulates")
			continue
		var g: Dictionary = record["geography"]
		for job in P15Rules.JOB_IDS:
			var base: int = p15_record["workforce"]["output"][job]
			var e: Dictionary = g["production"][job]
			var units: int = base * Geo.production_pct(region, job)
			_eq([e["base"], e["made"], e["carry_after"]], [base, units / 100, units % 100], key + ": %s healthy output scaled once with its carry" % job)
			_eq(int(record["workforce"]["output"][job]), units / 100, key + ": %s regional output is the job output" % job)
			_eq(int(record["ledger"][job]["production"]), units / 100, key + ": %s ledger production (no talents)" % job)
		# Labor allocation, sickness and household rates are P15's.
		_eq([record["workforce"]["effective"], record["needs"]["food"]["required"], record["needs"]["heating"]["required"], record["workforce"]["sick"]],
			[p15_record["workforce"]["effective"], p15_record["needs"]["food"]["required"], p15_record["needs"]["heating"]["required"],
			p15_record["workforce"]["sick"]], key + ": staffing, needs and sickness unchanged")


func _test_legacy_and_carry() -> void:
	var region := Geo.region("plains", "rich_soil")
	var ranks := P13Strategy.talents_of("max_legacy")
	var slot: Variant = _normal(region, ranks)
	var p15 := P15Slot.open_p15("normal", 0, 1, ranks)
	var errors: Array[String] = []
	var p15_record := P15Month.simulate(p15, P15Month.open_plan(p15, errors).freeze(), errors)
	var record := _record(slot)
	if record.is_empty() or p15_record.is_empty():
		_check(false, "Legacy month simulates")
		return
	var mods := Month.modifiers_for(slot, slot.policy)
	for r in P4.LEGACY_RESOURCES:
		var made: int = record["workforce"]["output"][r]
		var bonus := P4.legacy_bonus(made, mods[r + "_bonus_bp"], mods[r + "_carry"])
		_eq(int(record["ledger"][r]["production"]), made + int(bonus[0]), "%s: the talent bonus applies to the regional output" % r)
		_eq(int(record["geography"]["production"][r]["base"]), int(p15_record["workforce"]["output"][r]), "%s: the base before the region is P15's" % r)
	# The carry passes from month to month and is saved with the town.
	var s: Variant = _normal(region)
	for i in 4:
		var step := _seal(s, {}, "carry month %d" % (i + 1))
		if step.is_empty():
			return
		var g: Dictionary = step[1]["geography"]
		_eq(step[0].town.geo_carry(), g["carry_after"], "month %d: the carry after is the town's" % (i + 1))
		_eq(g["carry_before"], s.town.geo_carry(), "month %d: the carry before is the opening's" % (i + 1))
		s = step[0]


# --- Trade ------------------------------------------------------------------------------

@warning_ignore("integer_division")
func _test_trade() -> void:
	var raw_slot := P15Slot.open_p15("normal", 0, 1, Legacy.empty_ranks())
	var raw := P15Month.quotes_for(raw_slot)
	var raw_plank := P15Month.plank_quote_for(raw_slot)
	var import_food := P13Strategy._order("food", "import", 1000, 1000, "high", 0)
	for region in Geo.all_regions():
		var key := Geo.region_key(region)
		var slot: Variant = _normal(region)
		var record := _record(slot, import_food)
		if record.is_empty():
			_check(false, key + ": trade month simulates")
			continue
		var base := 12
		_eq(int(record["market"]["capacity"]), base * Geo.capacity_pct(region) / 100, key + ": regional trade capacity")
		for good in Market.GOODS:
			var q: Dictionary = record["market"]["quotes"][good]
			_eq([q["buy"], q["sell"]], [raw[good]["buy"], raw[good]["sell"]], key + ": %s prices untouched" % good)
			_eq(int(q["supply"]), int(raw[good]["supply"]) * Geo.availability_pct(region, "supply", good) / 100, key + ": %s regional supply" % good)
			_eq(int(q["demand"]), int(raw[good]["demand"]) * Geo.availability_pct(region, "demand", good) / 100, key + ": %s regional demand" % good)
		var pq: Dictionary = record["works"]["plank_quote"]
		_eq([pq["buy"], pq["sell"]], [raw_plank["buy"], raw_plank["sell"]], key + ": Plank prices untouched")
		var e: Dictionary = record["market"]["entries"]["food"]
		var supply: int = record["market"]["quotes"]["food"]["supply"]
		_check(int(e["filled"]) <= supply and int(e["filled"]) <= int(record["market"]["capacity"]), key + ": imports never exceed regional supply or capacity")
		_check(int(e["filled"]) * int(record["market"]["quotes"]["food"]["buy"]) <= (int(record["market"]["budget"]) * 10) + 9,
			key + ": imports stay affordable")
	# Uplands: the remote market's Food supply binds before the capacity.
	var up: Variant = _normal(Geo.region("uplands", "rocky_ridge"))
	var r := _record(up, import_food)
	if not r.is_empty():
		var reasons: Array = r["market"]["entries"]["food"]["reasons"]
		_check(reasons.has("supply") or reasons.has("capacity") or reasons.has("coin"), "uplands: Food imports limited by supply, capacity or Coin")


# --- Crises ---------------------------------------------------------------------------

func _crisis(kind: String, severity: String, index: int) -> Dictionary:
	var span := Crises.duration_range(kind, Crises.pressure(index))
	return {"duration": span[0], "high": span[1], "kind": kind, "low": span[0], "severity": severity, "started": index}


func _with_crises(slot: Variant, kinds: Array) -> Variant:
	var out: Variant = slot.duplicate_state()
	var list := []
	for k in Crises.KINDS:
		if kinds.has(k):
			list.append(_crisis(k, "severe", out.month_index()))
	out.crises = list
	return out


func _test_crisis_severity() -> void:
	for region in Geo.all_regions():
		var key := Geo.region_key(region)
		var slot: Variant = _with_crises(_normal(region), ["drought", "storms", "epidemic"])
		var neutral: Variant = Slot.neutral_copy(slot)
		var a := _seal(slot, {}, key + " crisis")
		var b := _seal(neutral, {}, key + " neutral crisis")
		if a.is_empty() or b.is_empty():
			continue
		var c: Dictionary = a[1]["geography"]["crisis"]
		_eq([c["drought"]["kept_base"], c["storms"]["kept_base"], c["epidemic"]["absent_base"]],
			[slot.base_crisis_modifiers()["food_crisis_pct"], slot.base_crisis_modifiers()["wood_output_pct"], slot.base_crisis_modifiers()["absent_pct"]],
			key + ": the base harm is P12's")
		_eq([c["drought"]["kept"], c["storms"]["kept"], c["epidemic"]["absent"]],
			[Geo.adjusted_kept(region, "drought", int(c["drought"]["kept_base"])), Geo.adjusted_kept(region, "storms", int(c["storms"]["kept_base"])),
			Geo.adjusted_sick(region, int(c["epidemic"]["absent_base"]))], key + ": the regional harm")
		_eq(int(a[1]["workforce"]["sick"]), int(c["epidemic"]["sick"]), key + ": the sick are the regional sick (no Infirmary)")
		# Severity only: the active crises, their timing and both streams are the neutral control's
		# (all three kinds are active, so no new crisis can open in either run).
		_eq([a[0].crises, a[0].events.to_dict(), a[0].rng.to_dict(), a[1]["opening"]["month"]], [b[0].crises, b[0].events.to_dict(), b[0].rng.to_dict(),
			b[1]["opening"]["month"]], key + ": crisis identity, timing and streams equal the neutral control")
		var ended_a: Array = a[0].crisis["ended"]
		var ended_b: Array = b[0].crisis["ended"]
		_eq(ended_a, ended_b, key + ": the same crises end")
		var worse_drought: bool = Geo.crisis_pct(region, "drought") > 100
		var food_a: int = a[1]["geography"]["production"]["food"]["base"]
		var food_b: int = b[1]["geography"]["production"]["food"]["base"]
		if worse_drought:
			_check(food_a <= food_b, key + ": a harsher drought never keeps more food before the yield")
		elif Geo.crisis_pct(region, "drought") < 100:
			_check(food_a >= food_b, key + ": a milder drought never keeps less food before the yield")
		var warnings := Rules.describe_warnings(a[1])
		var events := Rules.describe_events(a[1], slot.town.fixture_inputs)
		var mentioned := false
		for line in warnings + events:
			if str(line).begins_with("Region:"):
				mentioned = true
		_check(mentioned or (Geo.crisis_pct(region, "drought") == 100 and Geo.crisis_pct(region, "storms") == 100 and Geo.crisis_pct(region, "epidemic") == 100),
			key + ": the forecast and report name the regional effect")
	# No crisis: no regional harm at all.
	var calm := _record(_normal(Geo.region("plains", "rich_soil")))
	if not calm.is_empty():
		var c: Dictionary = calm["geography"]["crisis"]
		_eq([c["drought"]["kept"], c["storms"]["kept"], c["epidemic"]["absent"]], [100, 100, 0], "no crisis, no regional harm")


@warning_ignore("integer_division")
func _test_mitigation() -> void:
	# Infirmary (River port: epidemic harm +25%): the relief works on the regional sick, once.
	var port: Variant = _with_crises(_normal(Geo.region("crossroads", "river_port")), ["epidemic"])
	port.town.buildings["infirmary"] = 1
	port.town.works["founded"]["infirmary"] = 1
	_eq(port.validate(), [] as Array[String], "an Infirmary in the River port")
	var step := _seal(port, {}, "river port epidemic")
	if not step.is_empty():
		var inf: Dictionary = step[1]["research"]["institutions"]["infirmary"]
		var c: Dictionary = step[1]["geography"]["crisis"]["epidemic"]
		_eq(int(inf["before"]), int(c["sick"]), "the Infirmary sees the regional sickness")
		_eq(int(inf["relief"]), mini(2, int(inf["before"]) / 2), "the relief is P15's, applied once")
		_eq(int(step[1]["workforce"]["sick"]), int(inf["after"]), "the sick after the Infirmary")
		_check(int(c["sick"]) >= int(c["sick_base"]), "River port: an epidemic sickens at least as many")
	# Irrigation (Rich soil plains: drought harm +25%): the relief works on the regional loss.
	var plains: Variant = _with_crises(_normal(Geo.region("plains", "rich_soil")), ["drought"])
	for kind in ["farm", "irrigation_works"]:
		plains.town.buildings[kind] = 1
		plains.town.works["founded"][kind] = 1
	_eq(plains.validate(), [] as Array[String], "a Farm with Irrigation works in the plains")
	var irr := _seal(plains, {}, "plains drought with irrigation")
	if not irr.is_empty():
		var block: Dictionary = irr[1]["research"]["institutions"]["irrigation"]
		var c: Dictionary = irr[1]["geography"]["crisis"]["drought"]
		_eq(int(block["drought_pct"]), int(c["kept"]), "Irrigation sees the regional drought")
		var staff: int = block["staff"]
		if staff > 0:
			_eq(int(block["relief"]), int(block["loss"]) * mini(staff, int(block["places"])) / (4 * staff), "the relief is P15's, applied once")
		var e: Dictionary = irr[1]["geography"]["production"]["food"]
		_eq(int(e["made"]), (int(e["base"]) * int(e["pct"]) + int(e["carry_before"])) / 100, "the yield applies after the relief")


func _test_no_score_bonus() -> void:
	for region in Geo.all_regions():
		var slot: Variant = _normal(region)
		var step := _seal(slot, {}, Geo.region_key(region) + " score")
		if step.is_empty():
			continue
		var scored := ScoreRules.step(slot.score, step[1], true)
		_eq(step[0].score, scored["block"], Geo.region_key(region) + ": the score is P12's from the record alone")
		_check(not (step[0].chronicle.back() as Dictionary).has("geography"), Geo.region_key(region) + ": the Chronicle row has no regional part")


func _test_identity() -> void:
	for seed in [1250, 1251]:
		var errors: Array[String] = []
		var result := Replay.identity(24, errors, "research", seed)
		_eq(errors, [] as Array[String], "neutral identity with P15 (seed %d)" % seed)
		_eq(int(result.get("months", 0)), 24, "24 paired months compared (seed %d)" % seed)
	var errors: Array[String] = []
	var debt := Replay.identity(12, errors, "debt", 1250)
	_eq(errors, [] as Array[String], "neutral identity with the debt player (arrears and pressure included)")
	_eq(int(debt.get("months", 0)), 12, "12 paired debt months compared")


func _test_challenge() -> void:
	var lines := PackedStringArray()
	var errors: Array[String] = []
	var route := Replay.challenge_route(lines, errors)
	_eq(errors, [] as Array[String], "the Timber Road route seals")
	_eq(route.get("status", ""), "complete", "Timber Road complete")
	_eq(route.get("coins", []), [15, 26, 37], "Coin 4 → 15 → 26 → 37")
	_eq(route.get("food", []), [2, 3, 4], "Food 2 → 2 → 3 → 4 (nine field hands at 85%)")
	_eq(route.get("exported", []), [16, 32, 48], "16 Wood and Stone a month: the regional capacity binds")
	var unchanged := Replay.challenge_unchanged(errors)
	_eq(unchanged.get("status", ""), "failed", "the unchanged plan fails")
	_eq(unchanged.get("food", []), [1, 0, 0], "eight field hands make 17 Food here: short in August")
	# Month 1 in detail.
	var slot := Slot.open_p16("geography", 0, 1, Legacy.empty_ranks())
	var edits := {P15Rules.P3.ASSIGN_PREFIX + "food": 9, P15Rules.P3.ASSIGN_PREFIX + "stone": 8, P15Rules.P3.ASSIGN_PREFIX + "wood": 8,
		Market.choice_id("wood", "side"): "export", Market.choice_id("stone", "side"): "export"}
	var r := _record(slot, edits)
	if not r.is_empty():
		var g: Dictionary = r["geography"]
		_eq([g["production"]["food"]["made"], g["production"]["stone"]["made"], g["production"]["wood"]["made"]], [18, 9, 20],
			"June output: Food 22 → 18, Stone 8 → 9, Wood 16 → 20")
		_eq([r["market"]["capacity"], r["market"]["entries"]["wood"]["filled"], r["market"]["entries"]["stone"]["filled"]], [16, 12, 4],
			"June: 12 Wood then 4 Stone fill the 16 regional capacity")
		_eq([r["market"]["quotes"]["wood"]["demand"], r["market"]["quotes"]["stone"]["demand"], r["market"]["quotes"]["food"]["supply"]], [13, 12, 15],
			"June: Wood buyers 13, Stone buyers 12, Food supply 15")
		_eq(int(r["ledger"]["coin"]["closing"]), 15, "June closes at 15 Coin")


func _test_long_runs() -> void:
	for region in Geo.all_regions():
		var lines := PackedStringArray()
		var errors: Array[String] = []
		var result := Replay.play("regional", 36, Replay.serial_of(region), 1250, lines, errors, Codec.new("normal"))
		_eq(errors, [] as Array[String], Geo.region_key(region) + ": 36 regional months seal and round-trip")
		_check(int(result.get("months", 0)) > 0, Geo.region_key(region) + ": months sealed")
